package dvui

import "core:math/linalg"

// Widget which can be reached by Tab and arrows.
Tab_Stop :: struct {
	id:        Id,
	subwindow: Id,
	order:     int,
	rect:      Rect_Physical,
}

@(private)
Tab_Direction :: enum {
	Forward,
	Backward,
}

// ID of the widget with keyboard focus. Zero means none.
@(require_results)
focused_id :: proc() -> Id {
	return current_window().focused
}

// Gives keyboard focus to the widget and its subwindow and scrolls to it. With zero ID no widget will have focus.
//
// When it is a reaction to an event, pass it as after. Next events from the keyboard then go to the new widget.
focus_set :: proc(id: Id, after: ^Event = nil) {
	w := current_window()
	w.scroll_to_focused = false
	if w.focused == id do return
	s := w.focused_subwindow if id == 0 else subwindow_of(id)
	s.focused = id
	focus_change(w, s, after)
	w.scroll_to_focused = id != 0

	// When Tab cannot continue from the widget, let it start near the mouse. Prefer widgets to the left.
	s.tab_restart = {}
	for stop in w.previous_tab_stops do if stop.id == id do return
	mouse := w.pointers[pointer_index(w.last_pointer)].pos
	closest: f32
	found: Id
	found_left := false
	for stop in w.previous_tab_stops {
		if stop.subwindow != s.id do continue
		d := mouse - rect_top_left(stop.rect)
		distance := linalg.length2(d)
		left := d.x >= 0 && d.y <= d.x && d.y >= -0.1 * d.x
		if found_left && !left do continue
		if found == 0 || left != found_left || distance < closest {
			found = stop.id
			closest = distance
			found_left = left
		}
	}
	s.tab_restart = {.Forward = found, .Backward = found}
}

// Makes the widget reachable by Tab and arrows. Pass tab_index from Options of the widget.
tab_index_set :: proc(wd: ^Widget_Data) {
	order := wd.options.tab_index.? or_else max(int)
	if order == 0 do return
	w := current_window()
	append(&w.tab_stops, Tab_Stop{wd.id, w.current_subwindow.id, order, wd.rect_scale.r})
}

// Moves focus to the next widget in the same subwindow as Tab does. After the last widget no widget has focus.
// See focus_set for the meaning of after.
focus_next :: proc(after: ^Event = nil) {
	focus_step(after, .Forward)
}

// Moves focus to the previous widget as Shift+Tab does. See focus_next.
focus_prev :: proc(after: ^Event = nil) {
	focus_step(after, .Backward)
}

// Whether b comes after a in the direction of the movement. Both are indices.
@(private = "file")
tab_stop_is_after :: proc(stops: []Tab_Stop, a, b: int, direction: Tab_Direction) -> bool {
	a, b := a, b
	if direction == .Backward do a, b = b, a
	return stops[b].order > stops[a].order || (stops[b].order == stops[a].order && b > a)
}

// When the focused widget can no longer be reached, for example because it was hidden or disabled, lets Tab continue
// from its neighbors. Call it at the end of the frame.
@(private)
tab_restart_update :: proc(w: ^Window) {
	index_of :: proc(stops: []Tab_Stop, id: Id) -> int {
		if id != 0 do for stop, i in stops do if stop.id == id do return i
		return -1
	}
	stops := w.previous_tab_stops[:]
	for s in w.subwindows {
		if s.focused != 0 && index_of(w.tab_stops[:], s.focused) != -1 do continue
		lost := index_of(stops, s.focused)
		for &restart, direction in s.tab_restart {
			// The place where Tab should have started can disappear too.
			from := lost if lost != -1 else index_of(stops, restart)
			if from == -1 || (lost == -1 && index_of(w.tab_stops[:], restart) != -1) do continue
			best := -1
			for stop, i in stops {
				if stop.subwindow != s.id || !tab_stop_is_after(stops, from, i, direction) do continue
				if best != -1 && !tab_stop_is_after(stops, i, best, direction) do continue
				if w.ids.states[stop.id].used && index_of(w.tab_stops[:], stop.id) != -1 do best = i
			}
			restart = stops[best].id if best != -1 else 0
		}
	}
}

@(private = "file")
focus_step :: proc(after: ^Event, direction: Tab_Direction) {
	// The user saw widgets from the previous frame.
	w := current_window()
	s := w.focused_subwindow
	stops := w.previous_tab_stops[:]
	current := -1
	restart := -1
	for stop, i in stops {
		if stop.id == w.focused do current = i
		if stop.id == s.tab_restart[direction] do restart = i
	}

	best := -1
	if current == -1 && restart != -1 {
		best = restart
	} else {
		for stop, i in stops {
			if stop.subwindow != s.id do continue
			if current != -1 && !tab_stop_is_after(stops, current, i, direction) do continue
			if best == -1 || tab_stop_is_after(stops, i, best, direction) do best = i
		}
	}
	focus_set(stops[best].id if best != -1 else 0, after)
	s.tab_restart = {}
}

// Moves focus to the closest widget in the same subwindow in the direction, which must have length 1. When no widget
// has focus, it starts from the opposite edge of the subwindow. See focus_set for the meaning of after.
focus_direction :: proc(direction: Point_Physical, after: ^Event = nil) {
	w := current_window()
	start_rect := w.focused_subwindow.rect
	side := -direction
	for stop in w.previous_tab_stops {
		if stop.id == w.focused do start_rect, side = stop.rect, direction
	}
	start := rect_center(start_rect)
	// Approximately where the direction leaves the starting rect.
	edge := start + max(start_rect.w, start_rect.h) / 2 * side
	edge = linalg.clamp(edge, rect_top_left(start_rect), rect_bottom_right(start_rect))
	if side == -direction do start = edge

	best: Id
	best_score := max(f32)
	stops: for stop in w.previous_tab_stops {
		if stop.id == w.focused || stop.subwindow != w.focused_subwindow.id do continue
		r := stop.rect
		corners := [?]Point_Physical{rect_top_left(r), rect_top_right(r), rect_bottom_left(r), rect_bottom_right(r)}
		for corner in corners do if linalg.dot(direction, corner - start) <= 0 do continue stops

		center := rect_center(r) - start
		along := linalg.dot(direction, center)
		if along < linalg.dot(direction, edge - start) do continue
		across := linalg.length(center - along * direction)
		// Widgets are usually in rows. When moving horizontally, stay in the row. When moving vertically, going to
		// the next row is more important than the horizontal position.
		horizontal := abs(direction.x)
		weight := 0.1 + horizontal / 0.71
		if horizontal > 0.71 do weight = 1.1 + 100 * (horizontal - 0.71) / (1 - 0.71)
		score := along + across * weight
		if score < best_score do best, best_score = stop.id, score
	}
	if best != 0 do focus_set(best, after)
}
