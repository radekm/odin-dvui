package dvui

import "base:runtime"
@(require) import "core:mem"

// How far from the edge of a scroll_area dragging scrolls it.
@(private)
DRAG_SCROLL_EDGE :: 20

// Value which the user drags between widgets. There is only one at a time.
@(private)
Drag :: struct {
	type:    typeid, // Nil when the user does not drag anything.
	bytes:   [dynamic]u8, // Copy of the value.
	source:  Id, // Widget from which it is dragged. It does not have to exist anymore.
	pointer: int, // Index in pointers of Window.
	over:    bool, // Some target under the pointer has accepted it in this frame.
	dropped: bool, // The application already has the value and could have freed memory to which it points.
}

// Captures the pointer instead of the source, so dragging continues also when the source disappears. No widget has it.
@(private = "file")
DRAG_CAPTURE :: max(Id)

// Lets the user drag the previous widget in the same parent. The value can be dropped on widgets with drop_target
// for the same type:
//
//     dvui.label(file.name)
//     if dvui.drag_source(file) {
//         if dvui.drag_image() do dvui.label(file.name)
//     }
//
// - The value is copied when dragging starts. Memory to which it points must exist until its end.
// - The previous widget can be also a button, it is not clicked after dragging. Widgets inside of the previous one
//   work normally and the user cannot drag by them.
// - A finger must be held first, because its movement scrolls.
// - Returns whether the user drags this widget.
drag_source :: proc(value: $T, disabled := false, loc := #caller_location) -> (dragging: bool) {
	value := value
	child, ok := parent_get().last_child.?
	if !ok {
		parents_error(parent_get(), "Dragging has no widget before it. Parents:")
		return false
	}
	return drag_source_raw(T, mem.ptr_to_bytes(&value), child.id, child.rect, disabled)
}

@(private)
drag_source_raw :: proc(type: typeid, value: []u8, id: Id, area: Rect_Physical, disabled := false) -> bool {
	w := current_window()
	if w.drag.type != nil do return w.drag.source == id && !w.drag.dropped
	if disabled do return false

	button := Mouse_Button.None
	for &e in events() {
		if !event_match(&e, id, area) do continue
		ev := e.kind.(Mouse_Event) or_continue
		#partial switch ev.action {
		case .Press:
			if ev.button != .Left do break
			e.handled = true
			mouse_capture_rect(id, area, &e)
		case .Motion:
			if e.target != id || button_is_touch(ev.button) || w.pointers[0].capture_button != .Left do break
			e.handled = true
			if mouse_dragged(&e) do button = .Left
		case .Release:
			// Buttons have already handled it.
			if e.target != id || ev.button != .Left do break
			e.handled = true
			mouse_release(&e)
		case .Position:
			cursor_set(.Move)
		}
		if button != .None do break
	}
	if button == .None {
		if _, held := finger_held(id, area); !held do return false
		for pointer in w.pointers do if pointer.captured_by == id do button = pointer.capture_button
	}

	drag := &w.drag
	drag.type = type
	resize(&drag.bytes, len(value))
	copy(drag.bytes[:], value)
	drag.source = id
	drag.pointer = pointer_index(button)
	w.pointers[drag.pointer].captured_by = DRAG_CAPTURE
	for &e in events() {
		ev := e.kind.(Mouse_Event) or_continue
		if !e.handled && pointer_index(ev.button) == drag.pointer do e.target = DRAG_CAPTURE
	}
	// Widgets before this one do not know about it yet.
	refresh()
	return true
}

// Value which the user is dragging now. It is not ok when it has a different type. Useful for showing where it can be
// dropped. After the user has dropped it, it is no longer dragged.
@(require_results)
dragged :: proc($T: typeid) -> (value: T, ok: bool) #optional_ok {
	if current_window().drag.dropped do return
	return drag_value(T)
}

// Like dragged, but it works also for the target on which the value was dropped.
@(private)
drag_value :: proc($T: typeid) -> (value: T, ok: bool) #optional_ok {
	drag := &current_window().drag
	if drag.type != T do return
	mem.copy(&value, raw_data(drag.bytes), size_of(T))
	return value, true
}

// Lets the user drop values of the given type on the previous widget in the same parent. Returns the value once when it
// was dropped:
//
//     dvui.label(folder.name)
//     if file, ok := dvui.drop_target(File); ok do move_file(file, folder)
//
// - The widget is highlighted when the user would drop the value on it.
// - Targets can be nested, the inner one has priority. Widgets with one target can accept more types by more calls.
// - Areas around are scrolled when the user drags to their edge.
// - Set disabled when the widget does not accept the current value, see dragged.
@(require_results)
drop_target :: proc($T: typeid, disabled := false, loc := #caller_location) -> (value: T, dropped: bool) #optional_ok {
	if !drop_target_raw(T, disabled, loc) do return
	return drag_value(T)
}

@(private)
drop_target_raw :: proc(type: typeid, disabled: bool, loc: runtime.Source_Code_Location) -> (dropped: bool) {
	child, ok := parent_get().last_child.?
	if !ok {
		parents_error(parent_get(), "Target of dragging has no widget before it. Parents:")
		return
	}
	if disabled || !drag_is_over(type, child.rect) do return
	if drag_dropped() do return true
	drag_draw_target(child.rect, child.corners)
	return
}

// Whether the user drags a value of the given type over the area. Only the first target in each frame gets it.
@(private)
drag_is_over :: proc(type: typeid, area: Rect_Physical) -> bool {
	w := current_window()
	drag := &w.drag
	if drag.type != type || type == nil || drag.over do return false
	pos := w.pointers[drag.pointer].pos
	if subwindow_at(w, pos) != w.current_subwindow do return false
	visible := rect_intersect(area, input_clip_get())
	if rect_empty(visible) || !rect_contains(visible, pos) do return false
	drag.over = true
	return true
}

// Whether the user has released the dragged value. Otherwise it scrolls areas around. Call it after drag_is_over.
@(private)
drag_dropped :: proc() -> bool {
	if drag_released() do return true
	w := current_window()
	everything := rect_outset_all(w.rect_pixels, 1e6)
	scroll_drag(w.pointers[w.drag.pointer].pos, everything, DRAG_SCROLL_EDGE)
	return false
}

// Whether the user has released the dragged value anywhere. It then does not get to other widgets.
@(private)
drag_released :: proc() -> bool {
	w := current_window()
	pointer := &w.pointers[w.drag.pointer]
	for &e in events() {
		ev := e.kind.(Mouse_Event) or_continue
		if e.handled || e.target != DRAG_CAPTURE || ev.action != .Release do continue
		if ev.button != pointer.capture_button do continue
		e.handled = true
		mouse_release(&e)
		w.drag.dropped = true
		return true
	}
	return false
}

@(private)
drag_draw_target :: proc(area: Rect_Physical, corners: Corner_Rect_Physical) {
	color := options_theme(parent_get().options).focus
	thickness := 2 * current_window().natural_scale
	rect_fill(area, corners, color_opacity(color, 0.2), fade = 1)
	rect_stroke(rect_inset_all(area, thickness / 2), corners, color, thickness)
}

// Shows its children next to the mouse or finger when the user drags a value. It can be anywhere between other
// widgets, but usually it is in the block of drag_source.
@(require_results)
@(deferred_in_out = drag_image_end_of_block)
drag_image :: proc(opts: Options = {}, loc := #caller_location) -> (shown: bool) {
	return drag_image_begin(opts, loc) != nil
}

@(private)
drag_image_end_of_block :: proc(_: Options, loc: runtime.Source_Code_Location, shown: bool) {
	if !shown do return
	if wd := parent_find(&floating_widget_procs, loc); wd != nil {
		floating_widget_end(container_of(wd, Floating_Widget, "wd"))
	}
}

// Like drag_image, but it must be ended by floating_widget_end unless the result is nil.
@(require_results)
drag_image_begin :: proc(opts: Options = {}, loc := #caller_location) -> ^Floating_Widget {
	w := current_window()
	if w.drag.type == nil || w.drag.dropped do return nil
	defaults := Options {
		name       = "Drag_Image",
		style      = .Content,
		border     = rect_all(1),
		corners    = CORNER_RECT_DEFAULT,
		background = true,
	}
	distance := 12 * w.rect_scale.s
	from := w.pointers[w.drag.pointer].pos + {distance, distance}
	gravity := Gravity{1, 1}
	if w.drag.pointer != 0 {
		// The finger would cover it elsewhere.
		from = w.pointers[w.drag.pointer].pos - {0, 2 * distance}
		gravity = {0.5, 0}
	}
	init := Floating_Widget_Init {
		from         = from,
		from_gravity = gravity,
		ignore_mouse = true,
		raisable     = true,
	}
	return floating_widget_begin(init, options_override(defaults, opts), loc)
}

@(private)
drag_image_label :: proc(text: string, tvg: []byte, icon_init: Icon_Init = {}) {
	if drag_image() {
		if box({dir = .Horizontal}) {
			if tvg != nil do icon(tvg, icon_init, {gravity_y = 0.5})
			label(text, opts = {gravity_y = 0.5})
		}
	}
}

// Ends dragging when its pointer was released. Called at the end of the frame after all widgets.
@(private)
drag_update :: proc(w: ^Window) {
	if w.drag.type == nil do return
	pointer := &w.pointers[w.drag.pointer]
	if pointer.captured_by == DRAG_CAPTURE {
		pointer.capture_seen = true
		w.cursor = .Move
		return
	}
	w.drag.type, w.drag.dropped = nil, false
	refresh()
}
