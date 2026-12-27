package dvui

import "core:log"
import "core:slice"

// Part of the operating system window which is over other parts. The whole operating system window is the lowest one.
//
// Subwindows are drawn at the end of the frame, so they can be created anywhere between other widgets. Each one has
// its own keyboard focus, and Tab and arrows do not leave it.
Subwindow :: struct {
	id:           Id, // Of the widget which made it.
	rect:         Rect_Physical, // Where it gets events from the mouse.
	using init:   Subwindow_Init,
	above:        Id, // Stays right above this subwindow. Zero means that it can be raised.
	used:         bool, // In this frame.
	debug:        bool, // Belongs to the debug window, which does not inspect itself.
	focused:      Id, // Gets keyboard focus together with the subwindow. Zero means none.
	focus_order:  int, // Higher for subwindows which got keyboard focus later. Zero means never.
	// Where Tab and Shift+Tab start when no widget has focus. Zero means the first or last widget.
	tab_restart:  [Tab_Direction]Id,
	render:       [dynamic]Render_Command, // Not used by the lowest subwindow, which is drawn immediately.
	render_after: [dynamic]Render_Command, // Drawn over everything else in the subwindow.
}

Subwindow_Init :: struct {
	// Widgets in lower subwindows do not get events from the mouse, even outside of this subwindow.
	modal:        bool,
	// The mouse and fingers go through to lower subwindows. For example for an image which follows the mouse.
	ignore_mouse: bool,
	// It starts over all other subwindows and subwindow_raise can move it there again. Otherwise it is always right
	// above the subwindow in which it was made.
	raisable:     bool,
}

// What subwindow_end returns to.
Subwindow_Previous :: struct {
	subwindow:     ^Subwindow,
	clip_rect:     Rect_Physical,
	input_rect:    Rect_Physical,
	render_target: Render_Target,
	tab_group:     int,
	focus_group:   ^Focus_Group_Widget,
}

// Puts a widget and its children into a new subwindow. Call it instead of widget_register and end it by subwindow_end
// after widget_finish and parent_reset.
//
// The widget must have rect in its options. Its position is relative to the operating system window, but its unit
// is a logical unit of the parent. Modal subwindows get keyboard focus when they appear.
@(require_results)
subwindow_begin :: proc(wd: ^Widget_Data, init: Subwindow_Init = {}) -> (previous: Subwindow_Previous) {
	assert(wd.options.rect != nil, "The subwindow must have rect in its options", wd.loc)
	w := current_window()
	previous = {
		subwindow     = w.current_subwindow,
		clip_rect     = w.clip_rect,
		input_rect    = w.input_rect,
		render_target = render_target_set({}),
		tab_group     = w.tab_group,
		focus_group   = w.focus_group,
	}
	// Tab and arrows do not leave the subwindow.
	w.tab_group = -1
	w.focus_group = nil

	s: ^Subwindow
	for other in w.subwindows do if other.id == wd.id do s = other
	added := s == nil
	if added {
		allocator := w.subwindows.allocator
		s = new(Subwindow, allocator)
		s.id = wd.id
		s.render.allocator = allocator
		s.render_after.allocator = allocator
		index := len(w.subwindows)
		if !init.raisable {
			// After others which are directly or indirectly above the same one.
			index, _ = slice.linear_search(w.subwindows[:], previous.subwindow)
			index += 1
			for index < len(w.subwindows) {
				above := w.subwindows[index].above
				for above != 0 && above != previous.subwindow.id {
					next: Id
					for other in w.subwindows do if other.id == above do next = other.above
					above = next
				}
				if above == 0 do break
				index += 1
			}
		}
		inject_at(&w.subwindows, index, s)
	}
	s.init = init
	s.above = 0 if init.raisable else previous.subwindow.id
	s.used = true
	s.debug = w.inspector.showing

	w.current_subwindow = s
	clip_set(w.rect_pixels)
	w.input_rect = w.rect_pixels
	wd.subwindow = true
	widget_register(wd, scroll_when_focused = false)
	s.rect = widget_rect_scale(wd, .Border).r
	if added && init.modal do focus_change(w, s)
	return
}

subwindow_end :: proc(previous: Subwindow_Previous) {
	w := current_window()
	w.current_subwindow = previous.subwindow
	w.tab_group = previous.tab_group
	w.focus_group = previous.focus_group
	clip_set(previous.clip_rect)
	w.input_rect = previous.input_rect
	render_target_set(previous.render_target)
}

// Moves the subwindow over all others together with subwindows which stay above it. Does nothing when it is not
// raisable.
subwindow_raise :: proc(id: Id, loc := #caller_location) {
	subwindows := current_window().subwindows[:]
	for s, start in subwindows {
		if s.id != id do continue
		if !s.raisable do return
		end := start + 1
		for end < len(subwindows) && !subwindows[end].raisable do end += 1
		if end == len(subwindows) do return
		slice.rotate_left(subwindows[start:], end - start)
		refresh()
		return
	}
	log.errorf("Subwindow %v does not exist", id, location = loc)
}

// Gives keyboard focus to the widget which had it last in the subwindow. See focus_set for the meaning of after.
subwindow_focus :: proc(id: Id, after: ^Event = nil, loc := #caller_location) {
	w := current_window()
	for s in w.subwindows {
		if s.id != id do continue
		if s != w.focused_subwindow do focus_change(w, s, after)
		return
	}
	log.errorf("Subwindow %v does not exist", id, location = loc)
}

// Moves keyboard focus to the subwindow and its focused widget. It can be called outside of a frame.
@(private)
focus_change :: proc(w: ^Window, s: ^Subwindow, after: ^Event = nil) {
	w.focus_count += 1
	s.focus_order = w.focus_count
	w.focused_subwindow = s
	w.focused = s.focused
	if w.in_frame do refresh()
	if after == nil do return
	for &e in w.events[after.index + 1:] {
		#partial switch _ in e.kind {
		case Key_Event, Text_Event:
			e.target = s.focused
		}
	}
}

// Finds the subwindow of a widget. The widget does not have to be shown in this frame yet.
@(private)
subwindow_of :: proc(w: ^Window, id: Id) -> ^Subwindow {
	for id := id; id != 0; {
		state := w.ids.states[id]
		for s in w.subwindows do if s.id == id || s.id == state.subwindow do return s
		id = state.key.parent
	}
	return w.subwindows[0]
}

// Finds the subwindow which gets events from the mouse at pos.
@(private)
subwindow_at :: proc(w: ^Window, pos: Point_Physical) -> ^Subwindow {
	#reverse for s in w.subwindows {
		if s.ignore_mouse do continue
		if s.modal || (!rect_empty(s.rect) && rect_contains(s.rect, pos)) do return s
	}
	return w.subwindows[0]
}

// Removes subwindows which were not shown in this frame. Keyboard focus returns to the subwindow which had it before.
@(private)
subwindows_remove_unused :: proc(w: ^Window) {
	for i := len(w.subwindows) - 1; i > 0; i -= 1 {
		s := w.subwindows[i]
		if s.used {
			s.used = false
			continue
		}
		ordered_remove(&w.subwindows, i)
		if s == w.focused_subwindow do w.focused_subwindow = nil
		subwindow_free(s, w.subwindows.allocator)
		// Widgets below it can be under the mouse now.
		refresh()
	}
	if w.focused_subwindow != nil do return
	last := w.subwindows[0]
	for s in w.subwindows do if s.focus_order > last.focus_order do last = s
	focus_change(w, last)
}

@(private)
subwindow_free :: proc(s: ^Subwindow, allocator := context.allocator) {
	delete(s.render)
	delete(s.render_after)
	free(s, allocator)
}
