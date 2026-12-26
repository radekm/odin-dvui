package dvui

import "base:runtime"
import "core:log"
import "core:time"

Os_Window_Init :: struct {
	title:    string, // It can be different in each frame.
	// The closing button of the window changes it to false. Without it the button does nothing.
	open:     ^bool,
	// The following sizes are in logical units and only the first frame uses them.
	size:     Size, // Zero width is 640 and zero height is 480.
	min_size: Maybe(Size),
	max_size: Maybe(Size),
}

Os_Window :: struct {
	id:       Id, // In the window in which it was made.
	window:   Window,
	box:      ^Box_Widget, // Contains all children. Valid only during the frame.
	used:     bool, // In this frame of the window in which it was made.
	failed:   bool, // The backend could not create it. The field window is zero then.
	reported: bool, // The error about the same ID was logged.
	fonts:    u32, // Fonts of the parent window with lower IDs were already added.
	next:     Maybe(time.Duration), // When it needs the next frame. Nil means to wait only for events.
}

// Another window of the operating system. It exists as long as it is called in each frame:
//
//     if show_log {
//         if dvui.os_window({title = "Log", open = &show_log, size = {400, 300}}) {
//             dvui.label("Started")
//         }
//     }
//
// - Children are in a vertical box which fills the window. Options belong to it, only id_extra belongs to the window.
// - The main loop does not change, because the window in which it was made passes events to it.
// - It has its own Window, so for example keyboard focus, tags, dialogs and zoom are separate. Theme, keybinds and
//   other settings are copied from the window in which it was made at the beginning of each frame.
// - Children are still made in the frame in which open changes to false. The application can return it to true to keep
//   the window.
// - When the window cannot be created, the reason is logged, the result is false and open changes to false.
@(require_results)
@(deferred_in_out = os_window_end_of_block)
os_window :: proc(init: Os_Window_Init = {}, opts: Options = {}, loc := #caller_location) -> (shown: bool) {
	return os_window_begin(init, opts, loc) != nil
}

@(private)
os_window_end_of_block :: proc(_: Os_Window_Init, _: Options, loc: runtime.Source_Code_Location, shown: bool) {
	if !shown do return
	w := current_window()
	assert(w.loc == loc, "os_window contains another window which was not ended", loc)
	os_window_end(container_of(w, Os_Window, "window"))
}

// Like os_window, but it must be ended by os_window_end unless the result is nil.
@(require_results)
os_window_begin :: proc(init: Os_Window_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Os_Window {
	w := current_window(loc)
	id := id_get(opts.id_extra, loc)
	o: ^Os_Window
	for other in w.os_windows do if other.id == id do o = other
	if o == nil {
		allocator := w.os_windows.allocator
		o = new(Os_Window, allocator)
		o.id = id
		append(&w.os_windows, o)
		init := init
		if init.size.w == 0 do init.size.w = 640
		if init.size.h == 0 do init.size.h = 480
		backend: Backend
		if w.backend.window_create == nil {
			log.error("The backend does not support more windows", location = loc)
		} else {
			created: bool
			backend, created = w.backend.window_create(w.backend.data, init)
			if !created do log.error("Cannot create a window of the operating system", location = loc)
		}
		if backend.data == nil {
			o.failed = true
			if init.open != nil do init.open^ = false
			refresh()
		} else {
			window_init(&o.window, backend, allocator, loc)
			w.inspector.window_count += 1
			o.window.number = w.inspector.window_count
			o.window.zoom = w.zoom
			o.fonts = o.window.fonts.next_id
		}
	} else if o.used {
		if !o.reported do log.error("More windows have the same ID, set id_extra in their options", location = loc)
		o.reported = true
		return nil
	}
	o.used = true
	if o.failed do return nil

	child := &o.window
	child.theme = w.theme
	child.keybinds = w.keybinds
	child.snap_to_pixels = w.snap_to_pixels
	child.kerning = w.kerning
	child.fade_duration = w.fade_duration
	child.scroll_speed = w.scroll_speed
	child.hold_duration = w.hold_duration
	child.tooltip_delay = w.tooltip_delay
	child.button_order = w.button_order
	child.reduce_motion = w.reduce_motion
	child.mouse_is_finger = w.mouse_is_finger
	child.inspector = w.inspector
	if o.fonts != w.fonts.next_id {
		for s in w.fonts.sources {
			if !s.substitute && s.font.id >= o.fonts do font_add(child, s.family, s.font.data, s.weight, s.style)
		}
		o.fonts = w.fonts.next_id
	}
	if child.close_requested {
		child.close_requested = false
		if init.open != nil {
			init.open^ = false
			refresh()
		}
	}
	child.backend.title_set(child.backend.data, init.title)

	o.next = nil
	if !window_begin(child) do return nil
	defaults := Options {
		name       = "Os_Window",
		expand     = .Both,
		background = true,
		style      = .Window,
	}
	options := options_override(defaults, opts)
	options.id_extra = 0
	o.box = box_begin({}, options, loc)
	return o
}

os_window_end :: proc(o: ^Os_Window) {
	box_end(o.box)
	o.box = nil
	wait, limited := window_end(&o.window).?
	backend := o.window.backend
	o.next = backend.now(backend.data) + wait if limited else nil
}

// Destroys windows which were not made in this frame.
@(private)
os_windows_remove_unused :: proc(w: ^Window) {
	for i := len(w.os_windows) - 1; i >= 0; i -= 1 {
		o := w.os_windows[i]
		if o.used {
			o.used = false
			continue
		}
		ordered_remove(&w.os_windows, i)
		os_window_destroy(o, w.os_windows.allocator)
	}
}

@(private)
os_window_destroy :: proc(o: ^Os_Window, allocator: runtime.Allocator) {
	if !o.failed {
		backend := o.window.backend
		window_destroy(&o.window)
		backend.window_destroy(backend.data)
	}
	free(o, allocator)
}
