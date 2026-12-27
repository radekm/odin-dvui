package dvui

import "base:runtime"
import "core:log"
import "core:math"
import "core:mem/virtual"
import "core:strings"
import "core:time"

// State of GUI in one operating system window. Must not be moved during a frame.
Window :: struct {
	using wd:           Widget_Data, // Parent of all widgets.
	backend:            Backend,
	arena:              virtual.Arena, // Freed at the end of each frame.
	render_arena:       virtual.Arena, // The same, but only for rendering which is done at the end of the frame.
	previous_window:    ^Window,

	// Size of the window. Updated at the beginning of each frame.
	rect_pixels:        Rect_Physical,
	// Number of pixels in one natural unit.
	natural_scale:      f32,
	// Number of natural units in one logical unit. Includes zoom.
	content_scale:      f32,

	// Time of the current frame from an unspecified point in the past. It is always higher than in the previous frame.
	frame_time:         time.Duration,
	// Since the previous frame, including waiting for events.
	frame_delta:        time.Duration,

	// The following fields are reset at the beginning of each frame.
	clip_rect:          Rect_Physical,
	input_rect:         Rect_Physical, // Widgets react to the mouse only inside. Smaller than the window in pictures.
	alpha:              f32,
	render_target:      Render_Target,
	layout:             Basic_Layout,
	current_parent:     ^Widget_Data,
	current_subwindow:  ^Subwindow, // New widgets are added to it.
	tab_group:          int, // Index in tab_stops of the group to which new ones are added. -1 means none.
	focus_group:        ^Focus_Group_Widget, // To which new widgets are added. Nil means none.
	refresh_requested:  bool,
	in_frame:           bool,
	cursor:             Maybe(Cursor), // Nil means an arrow.
	text_input:         Maybe(Text_Input),

	// Makes everything larger or smaller. The application and the user can change it, it is limited to 0.3 to 5.
	zoom:               f32,
	// Rounds positions of textures and glyphs to whole pixels, so they stay sharp.
	snap_to_pixels:     bool,
	// Moves some pairs of letters closer to each other.
	kerning:            bool,
	theme:              Theme,
	keybinds:           Keybinds,
	// How long colors change when the mouse comes over a widget and when a widget gets keyboard focus.
	fade_duration:      time.Duration,
	scroll_speed:       f32, // Logical units for one tick of the mouse wheel.
	hold_duration:      time.Duration, // How long the user must hold a finger to open context_menu, show a tooltip or select a word.
	tooltip_delay:      time.Duration, // How long the mouse must be over a widget to show its tooltip.
	// Also says on which side windows have the closing button.
	button_order:       Button_Order,
	// Animations are done in the next frame and repeated ones do not move. Does not affect timers.
	reduce_motion:      bool,
	// Set it to try an application without a touch screen. The pressed left button then works as the last finger and
	// nothing reacts to the mouse without it. The wheel does not work.
	mouse_is_finger:    bool,
	debug:              Debug, // Only the one in the main window is used, windows made by os_window share it.

	events:             [dynamic]Event, // Added between frames and removed at the end of the frame.
	postponed_events:   [dynamic]Event, // They will be the first ones in the next frame. Their texts are owned.
	mods:               Mods, // From the last keyboard event.
	gui_keys:           [Key]bool, // Keys pressed while they belonged to GUI, see window_has_keyboard.
	pointers:           [POINTER_COUNT]Pointer,
	active:             bool, // The operating system window gets events from the keyboard. Updated by window_begin.
	last_pointer:       Mouse_Button, // Which one moved or was pressed as the last one.
	finger_simulated:   bool, // The left button was pressed as a finger, so it must be released as a finger too.
	drag:               Drag,
	subwindows:         [dynamic]^Subwindow, // From the lowest one, which is the whole window.
	focused_subwindow:  ^Subwindow,
	focus_count:        int, // How many times keyboard focus has changed.
	focused:            Id, // Widget with keyboard focus. Zero means none. The same as in focused_subwindow.
	scroll_to_focused:  bool, // The focused widget should be scrolled into view when it is shown.
	tab_stops:          [dynamic]Tab_Stop,
	previous_tab_stops: [dynamic]Tab_Stop, // From the previous frame.

	tooltip_shown:      bool, // Some tooltip was shown in this frame.
	// Before this time tooltips appear without the delay, because the mouse has just left another one.
	tooltip_soon_until: time.Duration,

	ids:                Ids,
	data:               Data,
	animations:         map[Data_Key]Animation, // Includes timers.
	tags:               map[string]Tag,
	fonts:              Fonts,
	gradients:          map[string]Gradient_Texture,
	icons:              map[Icon_Key]Icon_Data,
	images:             map[Image_Key]^Image_Data,
	text_histories:     map[Id]^Text_History,
	text_layouts:       map[Id]^Text_Layout_Cache,
	destroyed_textures: [dynamic]Texture,
	dialogs:            Dialogs,
	toasts:             Toasts,
	file_dialogs:       map[Id]^File_Dialog_Request,
	os_windows:         [dynamic]^Os_Window, // Made in this window.
	close_requested:    bool, // The user clicked on the closing button. Only for windows made by os_window.

	number:             int, // Zero for the main window. Others are numbered as they were made by os_window.
	inspector:          ^Debug, // Of the main window. Valid only during a frame.
	picking:            Debug_Follow, // Copied from the inspector, because events come outside of frames.
	picked:             bool, // The user finished picking of a widget since the last frame.
	picking_buttons:    Mouse_Buttons, // Pressed by the user to finish it, so their release is ignored too.
	last_registered:    Id, // The last shown widget. Only for logging.
	option_edits:       [dynamic]Option_Edit, // Made by the user in the debug window.
	edited_id:          Id, // The next widget, when its options already contain its edit. See options_edited.
}

// Order of buttons in dialogs from the left.
Button_Order :: enum {
	Cancel_Ok,
	Ok_Cancel,
}

@(private = "file", thread_local)
g_current_window: ^Window

@(private = "file")
g_window_procs := Widget_Procs {
	rect_for = proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
		w := container_of(widget, Window, "wd")
		return basic_layout_rect_for(&w.layout, w.rect, min_size, expand, gravity)
	},
	// The window does not change its size according to widgets.
	min_size_for_child = proc(_: ^Widget_Data, _: Size) {},
}

window_init :: proc(w: ^Window, backend: Backend, allocator := context.allocator, loc := #caller_location) {
	w^ = {
		backend            = backend,
		zoom               = 1,
		snap_to_pixels     = true,
		kerning            = true,
		keybinds           = KEYBINDS_DEFAULT,
		fade_duration      = 120 * time.Millisecond,
		scroll_speed       = 40 when ODIN_OS == .Darwin else 80,
		hold_duration      = 500 * time.Millisecond,
		tooltip_delay      = 500 * time.Millisecond,
		button_order       = .Ok_Cancel when ODIN_OS == .Windows else .Cancel_Ok,
		frame_time         = backend.now(backend.data),
		events             = make([dynamic]Event, allocator),
		postponed_events   = make([dynamic]Event, allocator),
		subwindows         = make([dynamic]^Subwindow, allocator),
		tab_stops          = make([dynamic]Tab_Stop, allocator),
		previous_tab_stops = make([dynamic]Tab_Stop, allocator),
		destroyed_textures = make([dynamic]Texture, allocator),
	}
	w.theme = theme_system(w)
	w.pointers[0].pos = OUTSIDE_OF_WINDOW
	w.wd = {
		id      = 1,
		procs   = &g_window_procs,
		options = {name = "Window"},
		loc     = loc,
	}
	w.focused_subwindow = new(Subwindow, allocator)
	w.focused_subwindow.id = w.id
	w.focused_subwindow.render_after.allocator = allocator
	append(&w.subwindows, w.focused_subwindow)
	w.ids = {
		by_key = make(map[Id_Key]Id, allocator),
		states = make(map[Id]Id_State, allocator),
		last   = w.id,
	}
	w.tags = make(map[string]Tag, allocator)
	w.animations = make(map[Data_Key]Animation, allocator)
	w.gradients = make(map[string]Gradient_Texture, allocator)
	w.icons = make(map[Icon_Key]Icon_Data, allocator)
	w.images = make(map[Image_Key]^Image_Data, allocator)
	w.text_histories = make(map[Id]^Text_History, allocator)
	w.text_layouts = make(map[Id]^Text_Layout_Cache, allocator)
	w.file_dialogs = make(map[Id]^File_Dialog_Request, allocator)
	w.os_windows = make([dynamic]^Os_Window, allocator)
	w.drag.bytes = make([dynamic]u8, allocator)
	w.data = {
		values    = make(map[Data_Key]Data_Value, allocator),
		trash     = make([dynamic][]u8, allocator),
		allocator = allocator,
	}
	// Other threads use them too and the given allocator does not have to be safe for it.
	shared := runtime.heap_allocator()
	w.dialogs.added = make([dynamic]Dialog, shared)
	w.dialogs.shown = make([dynamic]Dialog, shared)
	w.toasts.added = make([dynamic]Toast, shared)
	w.toasts.shown = make([dynamic]Toast, shared)
	w.debug.widgets = make([dynamic]Debug_Widget, allocator)
	w.debug.strings = {
		allocator = allocator,
		entries   = make(map[string]^strings.Intern_Entry, allocator),
	}
	w.option_edits = make([dynamic]Option_Edit, allocator)
	fonts_init(w, allocator)
}

// Call it before the backend is destroyed.
window_destroy :: proc(w: ^Window) {
	for o in w.os_windows do os_window_destroy(o, w.os_windows.allocator)
	delete(w.os_windows)
	dialogs_destroy(&w.dialogs)
	toasts_destroy(&w.toasts)
	for _, r in w.file_dialogs do file_dialog_abandon(r)
	delete(w.file_dialogs)
	delete(w.debug.widgets)
	strings.intern_destroy(&w.debug.strings)
	delete(w.option_edits)
	fonts_destroy(w)
	for key, g in w.gradients {
		w.backend.texture_destroy(w.backend.data, g.texture)
		delete(key, w.gradients.allocator)
	}
	delete(w.gradients)
	for _, &icon in w.icons do icon_data_destroy(&icon, w.icons.allocator)
	delete(w.icons)
	for _, data in w.images {
		if data.texture.handle != nil do w.backend.texture_destroy(w.backend.data, data.texture)
		image_data_free(data, w.images.allocator)
	}
	delete(w.images)
	for _, h in w.text_histories do text_history_free(h)
	delete(w.text_histories)
	for _, c in w.text_layouts do text_layout_cache_free(c)
	delete(w.text_layouts)
	data_destroy(&w.data)
	delete(w.drag.bytes)
	for name in w.tags do delete(name, w.tags.allocator)
	delete(w.tags)
	for key in w.animations do delete(key.name, w.animations.allocator)
	delete(w.animations)
	delete(w.ids.by_key)
	delete(w.ids.states)
	for s in w.subwindows do subwindow_free(s, w.subwindows.allocator)
	delete(w.subwindows)
	delete(w.events)
	delete(w.postponed_events)
	delete(w.tab_stops)
	delete(w.previous_tab_stops)
	delete(w.destroyed_textures)
	virtual.arena_destroy(&w.arena)
	virtual.arena_destroy(&w.render_arena)
	w^ = {}
}

// Starts a frame. When the result is false, skip the frame and do not call window_end. Events are forgotten then.
//
// Frames of different windows can be nested.
@(require_results)
window_begin :: proc(w: ^Window) -> bool {
	if !w.backend.begin(w.backend.data) {
		events_forget(w)
		return false
	}

	pixel_size := w.backend.pixel_size(w.backend.data)
	window_size := w.backend.window_size(w.backend.data)
	w.rect_pixels = {0, 0, pixel_size.w, pixel_size.h}
	w.natural_scale = pixel_size.w / window_size.w if pixel_size.w > 0 && window_size.w > 0 else 1
	w.zoom = clamp(w.zoom, 0.3, 5)
	w.content_scale = w.backend.content_scale(w.backend.data) * w.zoom
	w.active = w.backend.is_active(w.backend.data)
	w.clip_rect = w.rect_pixels
	w.input_rect = w.rect_pixels
	w.alpha = 1
	w.render_target = {}

	previous_time := w.frame_time
	w.frame_time = max(w.backend.now(w.backend.data), previous_time + 1)
	w.frame_delta = w.frame_time - previous_time

	debug_reset(w)
	data_reset(&w.data, &w.ids)
	animations_reset(w, previous_time)
	ids_reset(&w.ids)
	tags_reset(&w.tags)
	fonts_reset(&w.fonts)
	gradients_reset(w)
	icons_reset(w)
	images_reset(w)
	text_histories_reset(w)
	text_layouts_reset(w)
	toasts_reset(w)
	file_dialogs_reset(w)
	if w.tooltip_shown do w.tooltip_soon_until = w.frame_time + 300 * time.Millisecond
	w.tooltip_shown = false
	w.refresh_requested = false
	w.cursor = nil
	w.drag.over = false
	w.text_input = nil
	w.layout = {}
	w.last_child = nil
	w.current_parent = &w.wd
	w.current_subwindow = w.subwindows[0]
	w.current_subwindow.rect = w.rect_pixels
	w.tab_group = -1
	w.focus_group = nil
	w.rect_scale = {w.rect_pixels, w.natural_scale * w.content_scale}
	// Avoid sizes like 753.60004.
	w.rect.w = math.round(w.rect_pixels.w / w.rect_scale.s * 100) / 100
	w.rect.h = math.round(w.rect_pixels.h / w.rect_scale.s * 100) / 100

	pointer := &w.pointers[pointer_index(w.last_pointer)]
	pos := pointer.pos
	// Widgets which do not react should not look hovered.
	if pointer.captured_by == 0 && file_dialog_is_shown(w) do pos = OUTSIDE_OF_WINDOW
	// The finger no longer touches the screen.
	if button_is_touch(w.last_pointer) && pointer.buttons == {} do pos = OUTSIDE_OF_WINDOW
	event_add(w, Mouse_Event{.Position, w.last_pointer, w.mods, pos, {}}, pointer.captured_by, subwindow_at(w, pos))
	w.tab_stops, w.previous_tab_stops = w.previous_tab_stops, w.tab_stops
	clear(&w.tab_stops)
	w.in_frame = true

	w.previous_window = g_current_window
	// The conversion tells the compiler that storing the pointer is intended. It is removed by window_end.
	g_current_window = (^Window)(rawptr(w))
	return true
}

// Shows the frame on the screen. Returns how long to wait before the next frame when no event comes.
// Nil means to wait only for events.
window_end :: proc(w: ^Window) -> (wait: Maybe(time.Duration)) {
	assert(g_current_window == w, "window_end does not match window_begin")
	parent_reset(w)
	w.current_subwindow = w.subwindows[0]
	parent_set(w)
	dialogs_show(w)
	for &t in w.toasts.shown do t.moved ||= !t.drawn
	toasts_show(w.id, w.rect_pixels)
	if w.number == 0 do debug_show(w)
	parent_reset(w)

	for &e in w.events {
		if e.handled do continue
		e.matched_by = w.id
		#partial switch ev in e.kind {
		case Mouse_Event:
			// The user clicked on something that does not want focus.
			if ev.action == .Focus && e.subwindow == w.id do focus_set(0, &e)
			// The widget stopped processing events, for example because it was disabled. Other widgets would never get
			// events of this pointer.
			pointer := &w.pointers[pointer_index(ev.button)]
			if ev.action == .Release && ev.button == pointer.capture_button && e.target == pointer.captured_by {
				pointer.captured_by = 0
				refresh()
			}
		case Key_Event:
			if ev.action == .Up do break
			e.handled = true
			if keybind_match(ev, .Next_Widget) {
				focus_next(&e)
			} else if keybind_match(ev, .Prev_Widget) {
				focus_prev(&e)
			} else if keybind_match(ev, .Zoom_In) || keybind_match(ev, .Zoom_Out) {
				// Round it to tenths, so rounding errors do not collect.
				w.zoom = math.round(w.zoom * 10 + (1 if keybind_match(ev, .Zoom_In) else -1)) / 10
				refresh()
			} else if direction, is_arrow := arrow_direction(ev); is_arrow {
				focus_direction(direction, &e)
			} else {
				e.handled = false
			}
		}
	}
	if w.inspector.log_events do debug_log_events(w)
	clear(&w.events)
	tab_restart_update(w)
	drag_update(w)
	for &pointer in w.pointers {
		if !pointer.capture_seen do pointer.captured_by = 0
		pointer.capture_seen = false
		pointer.hold_missed = pointer.holding && w.frame_time - pointer.hold_start >= w.hold_duration
	}

	// The application did not return to the screen.
	if w.render_target.texture != nil do render_target_set({})
	for s in w.subwindows {
		render_commands(s.render[:])
		render_commands(s.render_after[:])
		clear(&s.render)
		clear(&s.render_after)
	}
	subwindows_remove_unused(w)

	w.backend.cursor_set(w.backend.data, w.cursor.? or_else .Arrow, window_has_mouse(w))
	w.backend.text_input_set(w.backend.data, w.text_input)
	w.backend.present(w.backend.data)
	for texture in w.destroyed_textures do w.backend.texture_destroy(w.backend.data, texture)
	clear(&w.destroyed_textures)
	virtual.arena_free_all(&w.arena)
	virtual.arena_free_all(&w.render_arena)
	g_current_window = w.previous_window
	w.in_frame = false
	for e in w.postponed_events {
		kind := e.kind
		if text, is_text := &kind.(Text_Event); is_text {
			owned := text.text
			text.text = strings.clone(owned, virtual.arena_allocator(&w.arena))
			delete(owned, w.postponed_events.allocator)
		}
		event_add(w, kind, e.target)
	}
	clear(&w.postponed_events)
	os_windows_remove_unused(w)
	if w.refresh_requested do return time.Duration(0)
	next_animation: Data_Key
	for key, a in w.animations {
		if a.end <= w.frame_time do continue
		left := max(a.start - w.backend.now(w.backend.data), 0)
		if left < (wait.? or_else max(time.Duration)) do wait, next_animation = left, key
	}
	if next_animation.id != 0 && debug_logs_refresh(w) && !subwindow_of(w, next_animation.id).debug {
		key := w.ids.states[next_animation.id].key
		loc := runtime.Source_Code_Location{file_path = key.file, line = key.line, column = key.column}
		log.debugf("Animation %q needs a frame in %v", next_animation.name, wait.?, location = loc)
	}
	for t in w.toasts.shown {
		if t.closing || t.init.until_click do continue
		left := max(t.end - w.backend.now(w.backend.data), 0)
		wait = min(wait.? or_else left, left)
	}
	for o in w.os_windows {
		next := o.next.? or_continue
		left := max(next - w.backend.now(w.backend.data), 0)
		wait = min(wait.? or_else left, left)
	}
	return
}

// Requests another frame without waiting for an event.
refresh :: proc(loc := #caller_location) {
	w := current_window()
	w.refresh_requested = true
	if debug_logs_refresh(w) {
		log.debugf("Refresh, the last shown widget is %v", debug_widget_text(w, w.last_registered), location = loc)
	}
}

// Like refresh, but it can be called outside of a frame and from any thread. For example when a background job
// is done. The window must exist during the call.
window_wake :: proc(w: ^Window) {
	w.backend.wake(w.backend.data)
}

// Copies text to the clipboard of the operating system.
clipboard_set :: proc(text: string) -> bool {
	w := current_window()
	return w.backend.clipboard_set(w.backend.data, text)
}

// Text from the clipboard of the operating system. It is valid until the end of the frame.
@(require_results)
clipboard_get :: proc() -> string {
	w := current_window()
	return w.backend.clipboard_get(w.backend.data, frame_allocator())
}

// Window whose frame is running in this thread.
@(require_results)
current_window :: proc(loc := #caller_location) -> ^Window {
	assert(g_current_window != nil, "Only valid between window_begin and window_end", loc)
	return g_current_window
}

// Memory from this allocator is freed at the end of the frame.
@(require_results)
frame_allocator :: proc() -> runtime.Allocator {
	return virtual.arena_allocator(&current_window().arena)
}

// Converts logical units of the whole window to pixels.
@(require_results)
window_rect_scale :: proc() -> Rect_Scale {
	return current_window().rect_scale
}
