package dvui

import "core:log"
import "core:math/linalg"

// Widget which can be reached by Tab and arrows, or a group of them. A group is always before its content.
Tab_Stop :: struct {
	kind:        Tab_Stop_Kind,
	id:          Id, // Zero for tab_index_group.
	subwindow:   Id,
	order:       int,
	rect:        Rect_Physical, // Only for widgets.
	group:       int, // Index of the closest group in which it is. -1 means none.
	focus_group: int, // Index of focus_group in which it is. -1 means none.
	has_widgets: bool, // Only for focus_group.
}

Tab_Stop_Kind :: enum {
	Widget,
	Group, // Made by tab_index_group.
	Focus_Group,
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

// Whether the widget should show that it has keyboard focus. It should not when the user writes into another window of
// the operating system, although focus stays in the widget.
@(require_results)
focus_is_shown :: proc(id: Id) -> bool {
	w := current_window()
	return w.focused == id && w.active
}

// Gives keyboard focus to the widget and its subwindow and scrolls to it. With zero ID no widget will have focus.
//
// When it is a reaction to an event, pass it as after. Next events from the keyboard then go to the new widget.
focus_set :: proc(id: Id, after: ^Event = nil) {
	w := current_window()
	w.scroll_to_focused = false
	if w.focused == id do return
	s := w.focused_subwindow if id == 0 else subwindow_of(w, id)
	s.focused = id
	focus_change(w, s, after)
	w.scroll_to_focused = id != 0

	// When Tab cannot continue from the widget, let it start near the mouse. Prefer widgets to the left.
	s.tab_restart = {}
	if tab_stop_index(w.previous_tab_stops[:], id) != -1 do return
	mouse := w.pointers[pointer_index(w.last_pointer)].pos
	closest: f32
	found: Id
	found_left := false
	for stop in w.previous_tab_stops {
		if stop.kind != .Widget || stop.subwindow != s.id do continue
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
	focus_group := -1
	if w.tab_group != -1 {
		group := w.tab_stops[w.tab_group]
		if group.kind == .Group && group.order == 0 do return
	}
	if w.focus_group != nil {
		focus_group = w.focus_group.stop
		w.tab_stops[focus_group].has_widgets = true
	}
	stop := Tab_Stop {
		id          = wd.id,
		subwindow   = w.current_subwindow.id,
		order       = order,
		rect        = wd.rect_scale.r,
		group       = w.tab_group,
		focus_group = focus_group,
	}
	append(&w.tab_stops, stop)
}

// Widgets in the block are next to each other in the order for Tab:
//
//     if dvui.tab_index_group(1) {
//         dvui.button("Second", opts = {tab_index = 2})
//         dvui.button("First", opts = {tab_index = 1})
//     }
//
// Their tab_index orders them only inside of the group. The parameter orders the whole group among widgets around it
// and has the same meaning as tab_index in Options. It is not a widget, so it does not change the layout.
@(require_results)
@(deferred_none = tab_index_group_end)
tab_index_group :: proc(tab_index: Maybe(int) = nil) -> bool {
	tab_index_group_begin(tab_index)
	return true
}

// Like tab_index_group, but it must be ended by tab_index_group_end.
tab_index_group_begin :: proc(tab_index: Maybe(int) = nil) {
	tab_group_begin(.Group, 0, tab_index)
}

tab_index_group_end :: proc() {
	w := current_window()
	if w.tab_group == -1 || w.tab_stops[w.tab_group].kind != .Group {
		log.error("There is no tab_index_group to end")
		return
	}
	w.tab_group = w.tab_stops[w.tab_group].group
}

@(private)
tab_group_begin :: proc(kind: Tab_Stop_Kind, id: Id, tab_index: Maybe(int)) {
	w := current_window()
	stop := Tab_Stop {
		kind        = kind,
		id          = id,
		subwindow   = w.current_subwindow.id,
		order       = tab_index.? or_else max(int),
		group       = w.tab_group,
		focus_group = w.focus_group.stop if w.focus_group != nil else -1,
	}
	if w.tab_group != -1 {
		group := w.tab_stops[w.tab_group]
		if group.kind == .Group && group.order == 0 do stop.order = 0
	}
	w.tab_group = len(w.tab_stops)
	append(&w.tab_stops, stop)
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

// Returns -1 when nothing with the ID can get focus.
@(private)
tab_stop_index :: proc(stops: []Tab_Stop, id: Id) -> int {
	if id == 0 do return -1
	for stop, i in stops do if stop.id == id && (stop.kind == .Widget || stop.has_widgets) do return i
	return -1
}

// Compares the order of two stops in the direction.
@(private)
tab_stop_is_after :: proc(stops: []Tab_Stop, a, b: int, direction: Tab_Direction) -> bool {
	a, b := a, b
	if direction == .Backward do a, b = b, a
	// Compare the outermost groups which are different. A group has a lower index than its content.
	for stops[a].group != stops[b].group {
		if stops[a].group > stops[b].group do a = stops[a].group
		else do b = stops[b].group
	}
	return stops[b].order > stops[a].order || (stops[b].order == stops[a].order && b > a)
}

// Finds the closest stop after from, or the first one when from is -1. Returns -1 when there is none.
//
// It goes through widgets in one focus group. When focus_group is -1, it goes through widgets outside of focus groups
// and each focus group is one stop. With shown it skips stops which are not in it.
@(private)
tab_stop_find :: proc(
	stops: []Tab_Stop,
	subwindow: Id,
	from, focus_group: int,
	direction: Tab_Direction,
	shown: []Tab_Stop = nil,
) -> int {
	best := -1
	for stop, i in stops {
		if stop.subwindow != subwindow || stop.focus_group != focus_group || stop.kind == .Group do continue
		if stop.kind == .Focus_Group && (stop.order == 0 || !stop.has_widgets) do continue
		if from != -1 && !tab_stop_is_after(stops, from, i, direction) do continue
		if best != -1 && !tab_stop_is_after(stops, i, best, direction) do continue
		if shown != nil && tab_stop_index(shown, stop.id) == -1 do continue
		best = i
	}
	return best
}

// When the focused widget can no longer be reached, for example because it was hidden or disabled, lets Tab continue
// from its neighbors. Call it at the end of the frame.
@(private)
tab_restart_update :: proc(w: ^Window) {
	stops, shown := w.previous_tab_stops[:], w.tab_stops[:]
	for s in w.subwindows {
		if tab_stop_index(shown, s.focused) != -1 do continue
		lost := tab_stop_index(stops, s.focused)
		for &restart, direction in s.tab_restart {
			// The place where Tab should have started can disappear too.
			from := lost if lost != -1 else tab_stop_index(stops, restart)
			if from == -1 || (lost == -1 && tab_stop_index(shown, restart) != -1) do continue
			group := stops[from].focus_group
			next := tab_stop_find(stops, s.id, from, group, direction, shown)
			if next == -1 && group != -1 do next = tab_stop_find(stops, s.id, group, -1, direction, shown)
			restart = stops[next].id if next != -1 else 0
		}
	}
}

@(private = "file")
focus_step :: proc(after: ^Event, direction: Tab_Direction) {
	// The user saw widgets from the previous frame.
	w := current_window()
	s := w.focused_subwindow
	stops := w.previous_tab_stops[:]
	current := tab_stop_index(stops, w.focused)
	next := -1
	if current == -1 do next = tab_stop_index(stops, s.tab_restart[direction])
	// Tab leaves the whole focus group.
	if current != -1 && stops[current].focus_group != -1 do current = stops[current].focus_group
	if next == -1 do next = tab_stop_find(stops, s.id, current, -1, direction)
	if next != -1 && stops[next].kind == .Focus_Group {
		state := data_get(stops[next].id, "_focus_group", Focus_Group_State)
		entry := tab_stop_index(stops, state.entry)
		if entry == -1 || stops[entry].focus_group != next do entry = tab_stop_find(stops, s.id, -1, next, .Forward)
		next = entry
	}
	focus_set(stops[next].id if next != -1 else 0, after)
	s.tab_restart = {}
}

// Moves focus to the closest widget in the same subwindow in the direction, which must have length 1. When no widget
// has focus, it starts from the opposite edge of the subwindow. See focus_set for the meaning of after.
//
// With ID of a focus_group it considers only widgets in it.
focus_direction :: proc(direction: Point_Physical, after: ^Event = nil, group: Id = 0) {
	w := current_window()
	start_rect := w.focused_subwindow.rect
	side := -direction
	for stop in w.previous_tab_stops {
		if stop.kind == .Widget && stop.id == w.focused do start_rect, side = stop.rect, direction
	}
	start := rect_center(start_rect)
	// Approximately where the direction leaves the starting rect.
	edge := start + max(start_rect.w, start_rect.h) / 2 * side
	edge = linalg.clamp(edge, rect_top_left(start_rect), rect_bottom_right(start_rect))
	if side == -direction do start = edge

	best: Id
	best_score := max(f32)
	stops: for stop in w.previous_tab_stops {
		if stop.kind != .Widget || stop.id == w.focused || stop.subwindow != w.focused_subwindow.id do continue
		if group != 0 && (stop.focus_group == -1 || w.previous_tab_stops[stop.focus_group].id != group) do continue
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

// Direction of an arrow without modifiers other than Shift.
@(private)
arrow_direction :: proc(e: Key_Event) -> (direction: Point_Physical, ok: bool) {
	if !(e.mods <= {.Left_Shift, .Right_Shift}) do return
	#partial switch e.key {
	case .Left:
		return {-1, 0}, true
	case .Right:
		return {1, 0}, true
	case .Up:
		return {0, -1}, true
	case .Down:
		return {0, 1}, true
	}
	return
}

// Whether keys pressed by the user go to the widget or to its descendant in the same subwindow. Call it while
// the subwindow of the widget is current.
@(private)
focus_is_inside :: proc(wd: ^Widget_Data, focused: Id) -> bool {
	w := current_window()
	if subwindow_of(w, focused) != w.current_subwindow do return false
	return id_is_inside(focused, wd.id)
}
