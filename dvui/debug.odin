package dvui

import "base:runtime"
import "core:fmt"
import "core:log"
import "core:math"
import "core:mem/virtual"
import "core:strings"
import "core:time"

// Tools for finding out why GUI looks or behaves in some way. Set open to show a window with them:
//
//     dvui.checkbox(&window.debug.open, "Debug window")
//
// The window shows information about one widget, which is also highlighted in red. It works also for widgets in windows
// made by os_window, but not for its own widgets.
Debug :: struct {
	// The application and the user can change the following fields at any time.
	open:                   bool,
	popped:                 bool, // The debug window is a window of the operating system.
	show_frame_times:       bool, // Another window with a graph. It does not need the first one.
	frame_times_popped:     bool,
	edit_options:           bool, // Another window for changing Options of the target. It needs the first one.
	edit_options_popped:    bool,
	follow:                 Debug_Follow, // How the inspected widget changes. Works only when the window is open.
	target:                 Debug_Target, // The inspected widget.
	// They write to context.logger with the level Debug, also when the window is not open.
	log_events:             bool, // Which widget handled each event.
	log_refresh:            bool, // Why the next frame is needed.

	rect, frame_times_rect: Rect,
	options_rect:           Rect,
	options_page:           Debug_Options_Page,
	edited_color:           Color_Kind, // Shown in the color picker.
	active:                 bool, // Widgets must report themselves in this frame.
	showing:                bool, // Widgets which are being made belong to the debug window.
	picking_done:           bool, // The user finished picking, so follow changes at the end of the frame.
	window_count:           int, // How many windows were made by os_window since the beginning.
	found:                  [dynamic]Debug_Widget, // Under the mouse in this frame.
	seen:                   Maybe(Debug_Widget), // The target in this frame.
	widgets:                [dynamic]Debug_Widget, // The last ones under the mouse. A parent is before its children.
	info:                   Maybe(Debug_Widget), // The target when it was shown for the last time.
	strings:                strings.Intern, // Names of widgets and fonts, which must exist longer than the originals.
	frame_times:            [400]f64, // In milliseconds, without drawing of subwindows. The oldest one is at frame_count.
	frame_count:            int,
}

Debug_Follow :: enum {
	None,
	Focus, // The widget with keyboard focus.
	// The innermost widget under the mouse. The click or Escape which ends it is hidden from widgets.
	Mouse_Until_Click,
	Mouse_Until_Escape,
}

// Windows have their own IDs of widgets.
Debug_Target :: struct {
	window: int, // The field number in Window.
	id:     Id, // Zero means no widget.
}

@(private)
Debug_Widget :: struct {
	target:     Debug_Target,
	parent:     Id,
	loc:        runtime.Source_Code_Location,
	// Without pointers to data of the application. The name is never empty. Colors and font are always set.
	options:    Options,
	min_size:   Size,
	rect:       Rect,
	rect_scale: Rect_Scale,
}

// Prepares the frame.
@(private)
debug_reset :: proc(w: ^Window) {
	if w.number == 0 {
		// Conversions tell the compiler that storing pointers is intended. They are used only during the frame.
		w.inspector = (^Debug)(rawptr(&w.debug))
		d := &w.debug
		if !d.open && (d.follow == .Mouse_Until_Click || d.follow == .Mouse_Until_Escape) do d.follow = .None
		d.active = d.open || d.log_events || d.log_refresh
		d.found = make([dynamic]Debug_Widget, virtual.arena_allocator((^virtual.Arena)(rawptr(&w.arena))))
		d.seen = nil
	}
	d := w.inspector
	w.subwindows[0].debug = d.showing
	w.picking = d.follow if d.open else .None
	d.picking_done ||= w.picked
	w.picked = false
	w.last_registered = 0
	w.edited_id = 0
	// The widget finds its edit again after it was hidden.
	for e in w.option_edits do ids_keep(&w.ids, e.id)
	if (d.log_events || d.log_refresh) && !d.showing {
		log.debugf("Frame of window %v, %v after the previous one", w.number, w.frame_delta, location = w.loc)
	}
}

// Called when a widget is shown and the debugging is active.
@(private)
debug_register :: proc(wd: ^Widget_Data) {
	w := current_window()
	d := w.inspector
	w.last_registered = wd.id
	name := wd.options.name if wd.options.name != "" else "Widget"
	if d.log_events || d.log_refresh do if state := &w.ids.states[wd.id]; state != nil do state.name = name
	if !d.open do return

	target := Debug_Target{w.number, wd.id}
	under_mouse: bool
	if w.picking == .Mouse_Until_Click || w.picking == .Mouse_Until_Escape {
		pos := w.pointers[pointer_index(w.last_pointer)].pos
		under_mouse = rect_contains(wd.rect_scale.r, pos) && rect_contains(input_clip_get(), pos)
		under_mouse &&= subwindow_at(w, pos) == w.current_subwindow
	}
	// Each window has its own focus, so only the active one matters.
	if w.picking == .Focus && w.focused == wd.id && w.active do d.target = target
	if !under_mouse && d.target != target do return

	info := Debug_Widget {
		target     = target,
		parent     = wd.parent.id,
		loc        = wd.loc,
		options    = wd.options,
		min_size   = size_max(wd.min_size, min_size_get(wd.id).? or_else {}),
		rect       = wd.rect,
		rect_scale = wd.rect_scale,
	}
	o := &info.options
	o.name, _ = strings.intern_get(&d.strings, name)
	font := options_font(wd.options)
	font.family, _ = strings.intern_get(&d.strings, font.family)
	o.font = font
	for kind in Color_Kind do option_paint(o, kind)^ = options_color(wd.options, kind)
	o.tag, o.data_out, o.theme = "", nil, nil
	o.ninepatch_fill, o.ninepatch_hover, o.ninepatch_press = nil, nil, nil
	if under_mouse do append(&d.found, info)
	if d.target == target {
		d.seen = info
		error_outline(wd.rect_scale.r)
	}
}

// Whether a request for another frame should be logged now.
@(private)
debug_logs_refresh :: proc(w: ^Window) -> bool {
	return w.inspector.log_refresh && !w.inspector.showing
}

// Describes a widget from this frame for the log.
@(private)
debug_widget_text :: proc(w: ^Window, id: Id) -> string {
	// The window itself is not registered.
	if id == w.id || id == 0 do return debug_text("Window", w.id, w.loc.file_path, w.loc.line)
	state := w.ids.states[id]
	return debug_text(state.name if state.name != "" else "Widget", id, state.key.file, state.key.line)
}

// Logs what happened to events of the frame.
@(private)
debug_log_events :: proc(w: ^Window) {
	if w.inspector.showing do return
	for &e in w.events {
		text: string
		switch ev in e.kind {
		case Mouse_Event:
			// It comes in every frame.
			if ev.action == .Position do continue
			text = fmt.aprintf("Mouse %v %v at %v", ev.action, ev.button, ev.pos, allocator = frame_allocator())
		case Wheel_Event:
			text = fmt.aprintf("Wheel %v %v at %v", ev.dir, ev.amount, ev.pos, allocator = frame_allocator())
		case Key_Event:
			text = fmt.aprintf("Key %v %v %v", ev.action, ev.key, ev.mods, allocator = frame_allocator())
		case Text_Event:
			// It can be a password.
			kind := "Composed text" if ev.composing else "Text"
			text = fmt.aprintf("%v with %v bytes", kind, len(ev.text), allocator = frame_allocator())
		}
		subwindow := w.focused_subwindow
		if e.target != 0 {
			subwindow = subwindow_of(w, e.target)
		} else if e.subwindow != 0 {
			for s in w.subwindows do if s.id == e.subwindow do subwindow = s
		}
		if subwindow.debug do continue
		if e.handled {
			id := e.matched_by if e.matched_by != 0 else e.target
			log.debugf("%v was handled by %v", text, debug_widget_text(w, id), location = w.loc)
		} else {
			log.debugf("%v was not handled", text, location = w.loc)
		}
	}
}

// Ends inspecting of the frame and shows the debug window and the graph.
@(private)
debug_show :: proc(w: ^Window) {
	d := &w.debug
	frame_duration := max(w.backend.now(w.backend.data) - w.frame_time, 0)
	d.frame_times[d.frame_count % len(d.frame_times)] = time.duration_milliseconds(frame_duration)
	d.frame_count += 1

	if len(d.found) > 0 {
		clear(&d.widgets)
		append(&d.widgets, ..d.found[:])
		last := d.found[len(d.found) - 1]
		// It will be highlighted in the next frame. Do not log it as a request of the application.
		w.refresh_requested ||= last.target != d.target
		d.target, d.seen = last.target, last
	}
	if d.seen != nil do d.info = d.seen
	if d.picking_done {
		d.picking_done = false
		if d.follow != .Focus do d.follow = .None
		w.refresh_requested = true
	}

	d.showing = true
	defer d.showing = false
	if d.show_frame_times do debug_show_frame_times(d)
	if !d.open do return
	if d.edit_options do debug_show_options(w)

	init := Pop_Window_Init {
		title  = "Debug",
		open   = &d.open,
		popped = &d.popped,
		rect   = &d.rect,
	}
	window := debug_window_begin(w, init, {380, 480})
	if window == nil do return
	defer pop_window_end(window)
	scroll := scroll_area_begin(opts = {expand = .Both, background = false})
	defer scroll_area_end(scroll)

	center := Options{gravity_y = 0.5}
	if box({dir = .Horizontal}) {
		checkbox(&w.mouse_is_finger, "Simulate touch", opts = center)
		tooltip("The left button of the mouse works as a finger")
		checkbox(&w.reduce_motion, "Reduce motion", opts = center)
		tooltip("Animations end in the next frame, timers are not affected")
	}
	if box({dir = .Horizontal}) {
		checkbox(&d.log_events, "Log events", opts = center)
		tooltip("Writes to the logger which widget handled each event")
		checkbox(&d.log_refresh, "Log refresh", opts = center)
		tooltip("Writes to the logger why the next frame is needed")
		if button("Frame times", opts = center) do d.show_frame_times = !d.show_frame_times
	}
	separator({expand = .Horizontal, margin = Rect{0, 4, 0, 4}})

	if box({dir = .Horizontal}) {
		picks := [?]struct {
			follow:     Debug_Follow,
			text, stop: string,
		} {
			{.Mouse_Until_Click, "Pick until click", "Stop (or click)"},
			{.Mouse_Until_Escape, "Pick until Escape", "Stop (or Escape)"},
		}
		for pick, i in picks {
			active := d.follow == pick.follow
			if button(pick.stop if active else pick.text, opts = {id_extra = i, gravity_y = 0.5}) {
				d.follow = .None if active else pick.follow
			}
			tooltip("Selects the widget under the mouse", opts = {id_extra = i})
		}
	}
	info, known := d.info.?
	known &&= info.target == d.target && d.target.id != 0
	if box({dir = .Horizontal}) {
		label("Widget ID", opts = center)
		if text_entry_number((^u64)(&d.target.id), opts = {gravity_y = 0.5, min_size_content = Size{70, 0}}) {
			refresh()
		}
		// The ID of the window is not in any widget.
		has_parent := known && info.parent != w.id
		if button("Parent", {disabled = !has_parent, grayed = !has_parent}, center) do d.target.id = info.parent
		follow_focus := d.follow == .Focus
		if checkbox(&follow_focus, "Follow focus", opts = center) do d.follow = .Focus if follow_focus else .None
	}
	if button("Edit options") {
		d.edit_options = true
		refresh()
	}
	if text_layout({}, {expand = .Horizontal}) {
		if known {
			o := info.options
			text_addf("%v %v", o.name, info.target.id)
			if info.target.window != 0 do text_addf(" in window %v", info.target.window)
			if d.seen == nil do text_add(", not shown now")
			text_addf("\n%v:%v\n", info.loc.file_path, info.loc.line)
			text_addf("min size %v\n", debug_numbers(info.min_size.w, info.min_size.h))
			text_addf("expand %v", o.expand.? or_else .None)
			text_addf(", gravity %v\n", debug_numbers(o.gravity_x.? or_else 0, o.gravity_y.? or_else 0))
			text_addf("margin %v\n", debug_rect(o.margin.? or_else {}))
			text_addf("border %v\n", debug_rect(o.border.? or_else {}))
			text_addf("padding %v\n", debug_rect(o.padding.? or_else {}))
			text_addf("rect in the parent %v\n", debug_rect(info.rect))
			text_addf("rect in pixels %v", debug_rect(info.rect_scale.r))
			text_addf(", scale %v", math.round(f64(info.rect_scale.s) * 1000) / 1000)
		} else if d.target.id != 0 {
			text_add("The widget is not shown.")
		} else {
			text_add("No widget is selected.")
		}
	}
	if len(d.widgets) == 0 do return
	if tree({}, {expand = .Horizontal}) {
		for item, i in d.widgets {
			text := debug_text(item.options.name, item.target.id, item.loc.file_path, item.loc.line)
			if tree_leaf(text, {selected = item.target == d.target}, {id_extra = i}) do d.target = item.target
		}
	}
}

// A window of the debug window. The result is nil when it is not shown.
@(private)
debug_window_begin :: proc(w: ^Window, init: Pop_Window_Init, size: Size, loc := #caller_location) -> ^Pop_Window {
	r := Rect{0, 0, size.w, size.h}
	if !init.popped^ do r.w, r.h = min(r.w, w.rect.w), min(r.h, w.rect.h)
	window := pop_window_begin(init, {rect = r}, loc)
	if window == nil || window.floating == nil do return window
	// Otherwise modal subwindows would make it useless.
	below := false
	for s in w.subwindows {
		below ||= s.id == window.floating.id
		if below && s.modal && !s.debug {
			subwindow_raise(window.floating.id)
			break
		}
	}
	return window
}

@(private = "file")
debug_show_frame_times :: proc(d: ^Debug) {
	init := Pop_Window_Init {
		title  = "Frame times",
		open   = &d.show_frame_times,
		popped = &d.frame_times_popped,
		rect   = &d.frame_times_rect,
	}
	if pop_window(init, {rect = Rect{0, 0, 420, 240}}) {
		count := min(d.frame_count, len(d.frame_times))
		xs, ys := make([]f64, count, frame_allocator()), make([]f64, count, frame_allocator())
		sum, highest: f64
		for i in 0 ..< count {
			xs[i] = f64(i - count + 1)
			ys[i] = d.frame_times[(d.frame_count - count + i) % len(d.frame_times)]
			sum += ys[i]
			highest = max(highest, ys[i])
		}
		labelf("Last %.2f ms, average %.2f ms, highest %.2f ms", ys[count - 1], sum / f64(count), highest)
		tooltip("From window_begin to window_end without drawing of subwindows and without the debug window")
		// Small differences would look important without the limit.
		y := Plot_Axis{name = "ms", min = 0, max = max(highest, 5), gridlines = true}
		x := Plot_Axis{min = 1 - len(d.frame_times), max = 0}
		if plot({x = x, y = y, hover = true}, {expand = .Both}) do plot_points(xs, ys)
	}
}

@(private)
debug_text :: proc(name: string, id: Id, file: string, line: i32) -> string {
	short_file := file[strings.last_index_any(file, "/\\") + 1:]
	return fmt.aprintf("%v %v (%v:%v)", name, id, short_file, line, allocator = frame_allocator())
}

// Numbers in the same form as in the code.
@(private = "file")
debug_numbers :: proc(numbers: ..f32) -> string {
	b := strings.builder_make(frame_allocator())
	strings.write_byte(&b, '{')
	for number, i in numbers {
		if i > 0 do strings.write_string(&b, ", ")
		fmt.sbprint(&b, math.round(f64(number) * 100) / 100)
	}
	strings.write_byte(&b, '}')
	return strings.to_string(b)
}

@(private = "file")
debug_rect :: proc(r: Rect_Generic($P)) -> string {
	return debug_numbers(r.x, r.y, r.w, r.h)
}
