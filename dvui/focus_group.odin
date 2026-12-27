package dvui

import "base:runtime"

Focus_Group_Init :: struct {
	// Arrows in this direction go through widgets in the order of their tab_index and other arrows are ignored.
	// Nil means that all arrows go to the closest widget in their direction.
	dir:  Maybe(Direction),
	wrap: bool, // After the last widget continue with the first one. Used only with dir.
}

Focus_Group_Widget :: struct {
	using wd: Widget_Data,
	init:     Focus_Group_Init,
	radio:    bool, // Made by radio_group or tabs.
	stop:     int, // Index in tab_stops of Window. -1 when it is inside of another group.
	entry:    Id, // Where Tab goes from the outside.
	chosen:   Id, // Radio button chosen by an arrow in the previous frame.
	active:   Id, // Radio button which is chosen now.
	tabs:     ^Tabs_Widget, // Nil when it is not made by tabs.
}

@(private)
Focus_Group_State :: struct {
	entry, chosen: Id,
}

@(private)
focus_group_procs := Widget_Procs {
	rect_for           = pass_rect_for,
	screen_rect_scale  = pass_screen_rect_scale,
	min_size_for_child = pass_min_size_for_child,
}

// Tab goes to the whole group as if it was one widget. Arrows then move focus inside of it:
//
//     if dvui.focus_group({dir = .Horizontal}) {
//         for tool, i in tools do if dvui.button(tool.name, opts = {id_extra = i}) do use(tool)
//     }
//
// - Tab returns to the widget which had focus last.
// - It does no layout, its children are placed as if they were directly in its parent. Only id_extra, name, tag,
//   data_out and tab_index are used from options.
// - A group inside of another one does nothing.
@(require_results)
@(deferred_in = focus_group_end_of_block)
focus_group :: proc(init: Focus_Group_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = focus_group_begin(init, opts, loc)
	return true
}

// Like focus_group for radio buttons. Arrows also choose the button, so radio returns true. Tab goes to the chosen one.
@(require_results)
@(deferred_in = focus_group_end_of_block)
radio_group :: proc(init: Focus_Group_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = radio_group_begin(init, opts, loc)
	return true
}

@(private)
focus_group_end_of_block :: proc(_: Focus_Group_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&focus_group_procs, loc); wd != nil {
		focus_group_end(container_of(wd, Focus_Group_Widget, "wd"))
	}
}

// Like radio_group, but it must be ended by focus_group_end.
@(require_results)
radio_group_begin :: proc(
	init: Focus_Group_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Focus_Group_Widget {
	g := focus_group_begin(init, options_override({name = "Radio_Group"}, opts), loc)
	g.radio = true
	return g
}

// Like focus_group, but it must be ended by focus_group_end.
@(require_results)
focus_group_begin :: proc(
	init: Focus_Group_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Focus_Group_Widget {
	opts := opts
	opts = options_edited(opts, loc)
	w := current_window()
	options := Options {
		id_extra  = opts.id_extra,
		name      = opts.name if opts.name != "" else "Focus_Group",
		tag       = opts.tag,
		data_out  = opts.data_out,
		tab_index = opts.tab_index,
		rect      = children_area(parent_get()),
	}
	g := new(Focus_Group_Widget, frame_allocator())
	g.wd = widget_init(options, &focus_group_procs, loc)
	g.init = init
	g.stop = -1
	widget_register(g, scroll_when_focused = false)
	if w.focus_group == nil {
		tab_group_begin(.Focus_Group, g.id, options.tab_index)
		g.stop = w.tab_group
		w.focus_group = g
		state := data_get(g.id, "_focus_group", Focus_Group_State)
		g.entry, g.chosen = state.entry, state.chosen
	}
	parent_set(g)
	return g
}

focus_group_end :: proc(g: ^Focus_Group_Widget) {
	widget_finish(g)
	parent_reset(g)
	if g.stop == -1 do return
	w := current_window()
	w.focus_group = nil
	w.tab_group = w.tab_stops[g.stop].group

	// The user saw widgets from the previous frame.
	stops := w.previous_tab_stops[:]
	group := tab_stop_index(stops, g.id)
	chosen: Id
	for &e in events() {
		ev, is_key := e.kind.(Key_Event)
		if !is_key || e.handled || ev.action == .Up || group == -1 || !focus_is_inside(g, e.target) do continue
		direction := arrow_direction(ev) or_continue
		dir, in_order := g.init.dir.?
		if in_order && (dir == .Horizontal) != (direction.x != 0) do continue
		e.handled = true
		previous := w.focused
		if in_order {
			tab_direction := Tab_Direction.Forward if direction.x + direction.y > 0 else .Backward
			from := tab_stop_index(stops, w.focused)
			if from != -1 && stops[from].focus_group != group do from = -1
			next := tab_stop_find(stops, w.current_subwindow.id, from, group, tab_direction)
			if next == -1 && g.init.wrap do next = tab_stop_find(stops, w.current_subwindow.id, -1, group, tab_direction)
			if next != -1 do focus_set(stops[next].id, &e)
		} else {
			focus_direction(direction, &e, g.id)
		}
		if w.focused != previous do chosen = w.focused
	}

	if g.radio && chosen != 0 do g.entry = chosen
	else if g.radio && g.active != 0 do g.entry = g.active
	else if w.focused != g.id && focus_is_inside(g, w.focused) do g.entry = w.focused
	data_set(g.id, "_focus_group", Focus_Group_State{g.entry, chosen})
}

// Every widget which can be chosen in radio_group calls it. Returns whether it was clicked or chosen by an arrow.
@(private)
radio_group_choose :: proc(id: Id, active, clicked: bool) -> (chosen: bool) {
	chosen = clicked
	group := current_window().focus_group
	if group == nil || !group.radio do return
	if group.chosen == id && !clicked {
		chosen = true
		refresh()
	}
	if active || chosen do group.active = id
	return
}
