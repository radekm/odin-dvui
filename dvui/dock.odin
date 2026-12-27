package dvui

import "base:runtime"
import "core:log"
import "core:mem"
import "core:slice"
import "core:strings"

Dock_Init :: struct {
	// Describes panels which the application has. Others are removed from the layout. Nil allows any panel, its title is
	// then its name and the user can close it.
	panels:        []Dock_Panel,
	changed:       ^bool, // Set to true when the user changes the layout.
	group:         Options, // For the box around tabs and the content of each group.
	tab:           Options, // For each tab.
	handle_size:   Maybe(f32), // Thickness of the handle between groups. The default is 4.
	handle_margin: Maybe(f32), // Space between the handle and each group. The default is 4.
}

Dock_Panel :: struct {
	name:     string, // Must be different from names of others. It is stored in the layout.
	title:    string, // Empty means the name.
	icon:     []byte, // In the TinyVG format. Nil means none.
	no_close: bool, // The tab does not have a cross.
	// Without it, closing the tab removes the panel from the layout. When it is given, it is only set to false. The
	// application can then for example ask about saving and call dock_remove later.
	open:     ^bool,
}

Dock_Widget :: struct {
	using wd:           Widget_Data,
	init:               Dock_Init,
	layout:             ^Dock_Layout,
	// The layout can change during the frame, but groups stay as they were at its beginning.
	groups:             []Dock_Group,
	next:               int, // Index of the group which will be made as the next one.
	panel:              ^Box_Widget, // Content of the panel which is being made.
	window:             ^Floating_Window, // Around that panel. Nil when it is not floating.
	header:             Rect, // Space for dock_header in coordinates of children.
	child_rect:         Maybe(Rect), // Of the child which is being made.
	previous_clip_rect: Rect_Physical,
	previous_alpha:     f32, // Only for the floating window.
	handle_thickness:   f32,
	handle_gap:         f32, // Between groups. Includes the handle.
	state:              ^Dock_State,
	dragged:            int, // Number of the panel which the user drags. Zero means none.
	target:             Maybe(Dock_Target), // Where the dragged panel would be after dropping it.
}

@(private)
Dock_State :: struct {
	last_number: int, // The last used one for id_extra.
	highest:     int, // Number of the highest floating group.
	tabs_height: f32, // From the last made group. The first frame of a new group uses it, so the panel does not jump.
	focus:       int, // Number of the panel whose tab should get keyboard focus. Zero means none.
	grab:        Point_Physical, // From the corner of the floating window to the pointer which drags its only panel.
}

@(private)
Dock_Target :: struct {
	place:   Dock_Place,
	next_to: string,
}

// Value during dragging of a tab.
@(private)
Dock_Drag :: struct {
	dock:  Id,
	panel: int, // Its number.
}

@(private)
Dock_Group :: struct {
	number:     int, // For id_extra.
	floating:   bool,
	// In coordinates of children, or in logical units of the whole operating system window when it is floating.
	rect:       Rect,
	active:     int,
	panels:     []Dock_Group_Panel,
	// The following fields are known after the group was made.
	window:     Id, // Only when it is floating.
	shown_rect: Rect, // The same as rect, but the user can change it. Only when it is floating.
	area:       Rect_Physical, // Border of the group.
	tabs:       Rect_Physical, // The whole row with tabs.
}

@(private)
Dock_Group_Panel :: struct {
	using info: Dock_Panel,
	state:      ^Dock_Panel_State,
	tab:        Rect_Physical, // Known after the group was made.
}

// Its key in stored data is the name of the panel, so widgets keep their IDs wherever the panel is moved.
@(private)
Dock_Panel_State :: struct {
	number:      int, // For id_extra.
	group:       int, // Number of the group from the previous frame.
	header:      Size, // Of dock_header from the previous frame.
	header_used: bool, // In this frame.
}

@(private)
dock_procs := Widget_Procs {
	rect_for = proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
		d := container_of(widget, Dock_Widget, "wd")
		if r, ok := d.child_rect.?; ok do return r
		parents_error(d, "Widgets in dock must be inside of the loop over dock_panels. Parents:")
		return place_in(rect_just_size(widget_rect(d, .Content)), min_size, expand, gravity)
	},
	min_size_for_child = proc(_: ^Widget_Data, _: Size) {},
}

// Panels in groups with tabs. The user can change sizes of groups, choose panels, close them and move them by dragging
// their tabs:
//
//     if dvui.dock(&layout, opts = {expand = .Both}) {
//         for panel in dvui.dock_panels() {
//             switch panel {
//             case "files":
//                 file_list()
//             case "editor":
//                 editor()
//             }
//         }
//     }
//
// Its size does not depend on panels, so expand it or set its size.
@(require_results)
@(deferred_in = dock_end_of_block)
dock :: proc(layout: ^Dock_Layout, init: Dock_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = dock_begin(layout, init, opts, loc)
	return true
}

@(private)
dock_end_of_block :: proc(_: ^Dock_Layout, _: Dock_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&dock_procs, loc); wd != nil do dock_end(container_of(wd, Dock_Widget, "wd"))
}

// Like dock, but it must be ended by dock_end.
@(require_results)
dock_begin :: proc(
	layout: ^Dock_Layout,
	init: Dock_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Dock_Widget {
	dock_repair(layout, init.panels)
	d := new(Dock_Widget, frame_allocator())
	d.wd = widget_init(options_override({name = "Dock"}, opts), &dock_procs, loc)
	d.init = init
	d.layout = layout
	widget_register(d)
	widget_draw_background(d)
	parent_set(d)

	d.handle_thickness = max(0, init.handle_size.? or_else 4)
	d.handle_gap = d.handle_thickness + 2 * max(0, init.handle_margin.? or_else 4)
	d.state = data_get_ptr_default(d.id, "_dock", Dock_State{})
	// Docks inside of each other can be dragged only separately.
	if value, ok := dragged(Dock_Drag); ok && value.dock == d.id do d.dragged = value.panel
	infos := make(map[string]Dock_Panel, frame_allocator())
	for p in init.panels do infos[p.name] = p
	groups := make([dynamic]Dock_Group, frame_allocator())
	group_numbers := make(map[int]struct {}, frame_allocator())
	content := widget_rect_scale(d, .Content)
	// Space for the following nodes. The next one is at the end.
	rects := make([dynamic]Rect, frame_allocator())
	append(&rects, rect_just_size(widget_rect(d, .Content)))
	for i in 0 ..< len(layout.nodes) + len(layout.floating) {
		g: Dock_Group
		names: []string
		if i < len(layout.nodes) {
			node := &layout.nodes[i]
			g.rect = pop(&rects)
			if len(node.panels) == 0 {
				first, second := dock_split(d, node, i, g.rect, content)
				append(&rects, second, first)
				continue
			}
			g.active, names = node.active, node.panels[:]
		} else {
			floating := &layout.floating[i - len(layout.nodes)]
			g.floating, g.rect, g.active, names = true, floating.rect, floating.active, floating.panels[:]
		}

		g.panels = make([]Dock_Group_Panel, len(names), frame_allocator())
		for &p, j in g.panels {
			name := strings.clone(names[j], frame_allocator())
			p.info = infos[name]
			p.name = name
			if p.title == "" do p.title = name
			key := strings.concatenate({"_dock_panel:", name}, frame_allocator())
			p.state = data_get_ptr_default(d.id, key, Dock_Panel_State{})
			if p.state.number == 0 {
				d.state.last_number += 1
				p.state.number = d.state.last_number
			}
			// The group keeps its tabs when others are added or removed.
			if g.number == 0 && p.state.group not_in group_numbers do g.number = p.state.group
		}
		if g.number == 0 {
			d.state.last_number += 1
			g.number = d.state.last_number
		}
		group_numbers[g.number] = {}
		for p in g.panels do p.state.group = g.number
		append(&groups, g)
	}
	d.groups = groups[:]
	return d
}

dock_end :: proc(d: ^Dock_Widget) {
	// When the loop was left by break, the remaining panels are empty.
	for _ in dock_next(d) {}
	// Remember which group was moved over others by the user.
	w := current_window()
	search: #reverse for s in w.subwindows {
		for g, i in d.groups {
			if !g.floating || g.window != s.id do continue
			d.state.highest = g.number
			place := dock_find(d.layout, g.panels[0].name)
			if i < len(d.groups) - 1 && place.floating != -1 {
				slice.rotate_left(d.layout.floating[place.floating:], 1)
				if d.init.changed != nil do d.init.changed^ = true
			}
			break search
		}
	}

	if d.dragged != 0 {
		dock_drag_over(d)
		if drag_released() do dock_drop(d)
	}
	widget_finish(d)
	parent_reset(d)
}

// Iterates over names of panels which are shown, one from each group. Widgets made in the loop are placed into the panel
// below each other. They keep their state when the panel is moved elsewhere in the layout.
@(require_results)
dock_panels :: proc(loc := #caller_location) -> (panel: string, ok: bool) {
	d := dock_around(loc)
	if d == nil do return
	return dock_next(d)
}

// Widgets in the block are placed next to each other at the end of the row with tabs. Call it directly in the loop over
// dock_panels, at most once for each panel:
//
//     for panel in dvui.dock_panels() {
//         if dvui.dock_header() {
//             if dvui.button("Clear") do clear(panel)
//         }
//         ...
//     }
@(require_results)
@(deferred_in_out = dock_header_end_of_block)
dock_header :: proc(opts: Options = {}, loc := #caller_location) -> (ok: bool) {
	d := dock_around(loc)
	if d == nil do return
	if d.panel == nil || parent_get() != &d.panel.wd {
		parents_error(parent_get(), "Header is not directly in the loop over dock_panels. Parents:")
		return
	}
	state := dock_active_panel(d).state
	// It looks as a continuation of tabs.
	defaults := Options {
		name       = "Dock_Header",
		background = true,
		style      = .Window,
	}
	o := options_override(defaults, opts)
	o.id_extra = state.number
	o.rect = nil
	parent_set(d)
	d.child_rect = d.header
	clip_set(rect_intersect(d.previous_clip_rect, screen_rect_scale(d, d.header).r))
	b := box_begin({dir = .Horizontal}, o, loc)
	d.child_rect = nil
	dock_host(d, b)
	tabs_draw_line(b, false)
	return true
}

@(private)
dock_header_end_of_block :: proc(_: Options, loc: runtime.Source_Code_Location, ok: bool) {
	if !ok do return
	wd := parent_find(&box_procs, loc)
	if wd == nil do return
	b := container_of(wd, Box_Widget, "wd")
	box_end(b)
	d := container_of(b.parent, Dock_Widget, "wd")
	state := dock_active_panel(d).state
	if state.header != b.min_size do refresh()
	state.header = b.min_size
	state.header_used = true
	parent_set(d.panel)
	clip_set(rect_intersect(d.previous_clip_rect, widget_rect_scale(d.panel, .Background).r))
}

@(private = "file")
dock_around :: proc(loc: runtime.Source_Code_Location) -> ^Dock_Widget {
	for wd := parent_get(); wd != nil; wd = wd.parent {
		if wd.procs == &dock_procs do return container_of(wd, Dock_Widget, "wd")
	}
	log.error("There is no dock around", location = loc)
	return nil
}

// Panel of the last started group.
@(private = "file")
dock_active_panel :: proc(d: ^Dock_Widget) -> ^Dock_Group_Panel {
	g := d.groups[d.next - 1]
	return &g.panels[g.active]
}

// Makes the handle between two parts of the space and returns their rects.
@(private = "file")
dock_split :: proc(
	d: ^Dock_Widget,
	node: ^Dock_Node,
	index: int,
	r: Rect,
	content: Rect_Scale,
) -> (
	first, second: Rect,
) {
	axis := 1 if node.vertical else 0
	start, size, across := r.x, r.w, r.h
	if node.vertical do start, size, across = r.y, r.h, r.w
	thickness := d.handle_thickness
	gap := min(d.handle_gap, size)
	handle_rect :: proc(node: ^Dock_Node, r: Rect, size, gap: f32) -> Rect {
		offset := (size - gap) * node.ratio
		return {r.x, r.y + offset, r.w, gap} if node.vertical else {r.x + offset, r.y, gap, r.h}
	}

	d.child_rect = handle_rect(node, r, size, gap)
	handle := widget_init({name = "Dock_Handle", id_extra = index})
	d.child_rect = nil
	widget_register(&handle)
	// Between the start of the handle and the place where the user holds it.
	grab_offset := data_get_ptr_default(handle.id, "_grab_offset", f32(0))
	hovered := false
	for &e in events() {
		if !event_match(&e, &handle) do continue
		ev := e.kind.(Mouse_Event) or_continue
		pos := point_from_physical(content, ev.pos)[axis] - start
		switch ev.action {
		case .Focus:
			// Dragging the handle does not take focus from widgets in panels.
			e.handled = true
		case .Press:
			if !button_is_primary(ev.button) do break
			e.handled = true
			mouse_capture(&handle, &e)
			grab_offset^ = pos - (size - gap) * node.ratio
		case .Release:
			if !button_is_primary(ev.button) || e.target != handle.id do break
			e.handled = true
			mouse_release(&e)
		case .Motion:
			if e.target != handle.id do break
			e.handled = true
			if size <= gap do break
			ratio := clamp((pos - grab_offset^) / (size - gap), 0, 1)
			if ratio == node.ratio do break
			node.ratio = ratio
			if d.init.changed != nil do d.init.changed^ = true
		case .Position:
			hovered = true
			cursor_set(.Resize_N_S if node.vertical else .Resize_W_E)
		}
	}

	h := handle_rect(node, r, size, gap)
	first, second = r, r
	if node.vertical {
		first.h = h.y - r.y
		second.y = h.y + h.h
		second.h = max(0, r.y + r.h - second.y)
	} else {
		first.w = h.x - r.x
		second.x = h.x + h.w
		second.w = max(0, r.x + r.w - second.x)
	}
	if (hovered || mouse_captured(handle.id)) && widget_visible(&handle) {
		LENGTH :: 0.2
		bar := Rect{h.x + (gap - thickness) / 2, r.y + across * (1 - LENGTH) / 2, thickness, across * LENGTH}
		if node.vertical {
			bar = {r.x + across * (1 - LENGTH) / 2, h.y + (gap - thickness) / 2, across * LENGTH, thickness}
		}
		pane_handle_draw(rect_to_rect_scale(content, bar), d.options)
	}
	widget_finish(&handle)
	return
}

// Ends the current panel and starts the next one.
@(private = "file")
dock_next :: proc(d: ^Dock_Widget) -> (panel: string, ok: bool) {
	if d.panel != nil {
		// Without the header its space belongs to tabs.
		state := dock_active_panel(d).state
		if !state.header_used && state.header != {} {
			state.header = {}
			refresh()
		}
		clip_set(d.previous_clip_rect)
		box_end(d.panel)
		d.panel = nil
		if d.window != nil {
			parent_set(d.window)
			g := &d.groups[d.next - 1]
			moved := len(g.panels) == 1 && g.panels[0].state.number == d.dragged
			if d.dragged != 0 do dock_drag_over(d, g)
			floating_window_end(d.window)
			d.window = nil
			alpha_set(d.previous_alpha)
			place := dock_find(d.layout, g.panels[0].name)
			if place.floating != -1 && (moved || g.shown_rect != g.rect) {
				rect := &d.layout.floating[place.floating].rect
				chosen_by_user := rect.x != 0 || rect.y != 0
				if rect^ != g.shown_rect && chosen_by_user && d.init.changed != nil do d.init.changed^ = true
				rect^ = g.shown_rect
			}
		}
	}
	if d.next == len(d.groups) do return
	w := current_window()
	g := &d.groups[d.next]
	d.next += 1
	active := dock_active_panel(d)

	group_opts := options_override({name = "Dock_Group"}, d.init.group)
	group_opts.id_extra = g.number
	group_opts.rect = nil
	group: ^Box_Widget
	alone := g.floating && len(g.panels) == 1
	moved := alone && g.panels[0].state.number == d.dragged
	if g.floating {
		if moved {
			// Dragging the only tab moves the whole window.
			pos := point_from_physical(w.rect_scale, w.pointers[w.drag.pointer].pos - d.state.grab)
			g.rect.x, g.rect.y = pos.x, pos.y
		}
		d.previous_alpha = alpha(0.7 if moved else 1)
		if !rect_empty(w.rect) do g.rect.w, g.rect.h = min(g.rect.w, w.rect.w), min(g.rect.h, w.rect.h)
		// Position zero means that the window will be centered.
		if g.rect.x != 0 || g.rect.y != 0 do g.rect = floating_window_keep_visible(g.rect)
		g.shown_rect = g.rect
		focused := w.focused_subwindow
		d.window = floating_window_begin({rect = &g.shown_rect}, group_opts)
		// As with other places, moving a panel there does not change keyboard focus.
		if min_size_get(d.window.id) == nil && w.focused_subwindow != focused do focus_change(w, focused)
		group = &d.window.box
		g.window = d.window.id
		// Places for dropping are under it.
		if moved do w.current_subwindow.ignore_mouse = true
		if g.number == d.groups[len(d.groups) - 1].number && g.number != d.state.highest {
			// Closing the highest group must not move another one over windows of the application.
			for other in d.groups do if other.floating && other.number == d.state.highest {
				subwindow_raise(g.window)
				break
			}
		}
	} else {
		d.child_rect = g.rect
		group = box_begin({}, group_opts)
		d.child_rect = nil
	}
	g.area = widget_rect_scale(group, .Border).r

	header := active.state.header
	active.state.header_used = false
	// The user can always move the window by this space.
	grip := f32(24 if g.floating else 0)
	tabs_opts := Options {
		expand           = .Horizontal,
		margin           = Rect{0, 0, header.w + grip, 0},
		min_size_content = Size{0, header.h if min_size_get(group.id) != nil else max(header.h, d.state.tabs_height)},
	}
	t := tabs_begin({}, tabs_opts)
	for &p, i in g.panels {
		open := true
		init: Tab_Init
		if !p.no_close do init.open = p.open if p.open != nil else &open
		tab_opts := options_override({id_extra = p.state.number}, d.init.tab)
		tab_opts.id_extra = p.state.number
		item := tab_begin(i == g.active, init, tab_opts)
		if p.icon != nil {
			icon(p.icon, opts = options_override(item.content_options, {margin = Rect{0, 0, 4, 0}, gravity_y = 0.5}))
		}
		label(p.title, opts = options_override(item.content_options, {gravity_y = 0.5}))
		chosen := tab_end(item)
		p.tab = widget_rect_scale(item, .Border).r
		if d.state.focus == p.state.number {
			d.state.focus = 0
			focus_set(item.id)
		}

		value := Dock_Drag{d.id, p.state.number}
		if open && drag_source_raw(Dock_Drag, mem.ptr_to_bytes(&value), item.id, p.tab) && d.dragged == 0 {
			d.dragged = p.state.number
			pointer := w.pointers[w.drag.pointer]
			d.state.grab = {24, 12} * w.rect_scale.s
			if alone {
				start := pointer.hold_pos if button_is_touch(pointer.capture_button) else pointer.press_pos
				d.state.grab = start - rect_top_left(group.rect_scale.r)
			}
		}
		if d.dragged == p.state.number && !alone do drag_image_label(p.title, p.icon)

		if !open do dock_remove(d.layout, p.name)
		else if !chosen || i == g.active || !dock_show(d.layout, p.name) do continue
		// The layout is shown in the next frame.
		refresh()
		if d.init.changed != nil do d.init.changed^ = true
	}
	strip := t.scroll.outer.rect_scale.r
	d.state.tabs_height = t.scroll.outer.rect.h
	g.tabs = strip
	g.tabs.x, g.tabs.w = g.area.x, g.area.w
	if d.dragged != 0 {
		pos := w.pointers[w.drag.pointer].pos
		if rect_contains(strip, pos) && subwindow_at(w, pos) == w.current_subwindow {
			scroll_drag(pos, rect_outset(strip, Rect_Physical{1e6, 0, 1e6, 0}), DRAG_SCROLL_EDGE)
		}
	}
	tabs_end(t)

	// The panel is not a child of the group, because it would get a different ID after moving to another one.
	content := widget_rect_scale(d, .Content)
	inside := widget_rect_scale(group, .Content)
	d.header = rect_from_physical(content, strip)
	d.header.x += d.header.w - header.w
	d.header.w = header.w
	below: Rect
	if g.floating {
		below = rect_from_physical(content, rect_to_physical(inside, group.remaining))
		grip_rect := rect_from_physical(inside, strip)
		grip_rect.x += grip_rect.w - header.w - grip
		grip_rect.w = grip
		space: Widget_Data
		spacer({rect = grip_rect, data_out = &space})
		tabs_draw_line(&space, false)
		d.window.drag_area = g.tabs
		parent_set(d)
	} else {
		below = rect_offset(group.remaining, rect_top_left(widget_rect(group, .Content)))
		box_end(group)
	}
	d.child_rect = below
	d.panel = box_begin({}, {name = "Dock_Panel", id_extra = active.state.number})
	d.child_rect = nil
	dock_host(d, d.panel)
	d.previous_clip_rect = clip(widget_rect_scale(d.panel, .Background).r)
	return active.name, true
}

// Makes the widget a child of dock which is in the current subwindow, although dock can be in another one. It also
// moves keyboard focus which is inside of the widget there.
@(private = "file")
dock_host :: proc(d: ^Dock_Widget, wd: ^Widget_Data) {
	w := current_window()
	wd.subwindow = d.window != nil
	state := &w.ids.states[wd.id]
	state.subwindow = d.window.id if d.window != nil else 0
	for s in w.subwindows {
		focused := s.focused
		if focused == 0 || !id_is_inside(focused, wd.id) || subwindow_of(w, focused) == s do continue
		to := w.current_subwindow
		to.focused = focused
		s.focused = 0
		if s == w.focused_subwindow || to == w.focused_subwindow do focus_change(w, to)
		break
	}
}

// Finds where the dragged panel would be after dropping it and shows it. Floating is the group whose window is being
// made, nil means all other groups.
@(private = "file")
dock_drag_over :: proc(d: ^Dock_Widget, floating: ^Dock_Group = nil) {
	w := current_window()
	content := widget_rect_scale(d, .Content)
	scale := content.s
	area := floating.area if floating != nil else content.r
	if !drag_is_over(Dock_Drag, area) do return
	pos := w.pointers[w.drag.pointer].pos

	g := floating
	docked := 0
	for &other in d.groups {
		if other.floating do continue
		docked += 1
		// The space with the handle belongs to the closest group.
		if floating == nil && rect_contains(rect_outset_all(other.area, d.handle_gap / 2 * scale), pos) do g = &other
	}
	if floating == nil && docked == 0 {
		d.target = Dock_Target{.Tab, ""}
		drag_draw_target(area, {})
		return
	}
	if g == nil do return

	// How far the pointer is from edges of r relative to limits. The closest edge is a place for the panel.
	closest_edge :: proc(r: Rect_Physical, pos: Point_Physical, left, right, top, bottom: f32) -> (Dock_Place, bool) {
		distances := [?]f32 {
			(pos.x - r.x) / left,
			(r.x + r.w - pos.x) / right,
			(pos.y - r.y) / top,
			(r.y + r.h - pos.y) / bottom,
		}
		places := [?]Dock_Place{.Left, .Right, .Top, .Bottom}
		index, _ := slice.min_index(distances[:])
		return places[index], distances[index] < 1
	}
	half :: proc(r: Rect_Physical, place: Dock_Place) -> Rect_Physical {
		r := r
		if place == .Left || place == .Right do r.w /= 2
		else do r.h /= 2
		if place == .Right do r.x += r.w
		if place == .Bottom do r.y += r.h
		return r
	}

	// With one group its own edges do the same. The top edge is thinner, because there are tabs.
	EDGE :: 12
	if floating == nil && docked > 1 {
		if place, ok := closest_edge(area, pos, EDGE * scale, EDGE * scale, EDGE / 2 * scale, EDGE * scale); ok {
			d.target = Dock_Target{place, ""}
			drag_draw_target(half(area, place), {})
			return
		}
	}

	own := false
	other_panel := ""
	for p in g.panels {
		if p.state.number == d.dragged do own = true
		else do other_panel = p.name
	}
	if rect_contains(g.tabs, pos) {
		target := Dock_Target{.Tab, other_panel if other_panel != "" else g.panels[0].name}
		x := g.tabs.x
		for p in g.panels {
			if pos.x < rect_center(p.tab).x {
				target = {.Tab_Before, p.name}
				x = p.tab.x
				break
			}
			x = p.tab.x + p.tab.w
		}
		d.target = target
		thickness := 3 * scale
		x = clamp(x - thickness / 2, g.tabs.x, max(g.tabs.x, g.tabs.x + g.tabs.w - thickness))
		rect_fill({x, g.tabs.y, thickness, g.tabs.h}, {}, options_theme(d.options).focus)
		return
	}

	inside := g.area
	inside.y = g.tabs.y + g.tabs.h
	inside.h = max(0, g.area.y + g.area.h - inside.y)
	// Neither a floating group nor a single panel can be divided.
	if floating == nil && other_panel != "" {
		x, y := min(inside.w * 0.3, 40 * scale), min(inside.h * 0.3, 40 * scale)
		if place, ok := closest_edge(inside, pos, x, x, y, y); ok {
			d.target = Dock_Target{place, other_panel}
			drag_draw_target(half(g.area, place), {})
			return
		}
	}
	// A panel dropped into its own group starts to float.
	if own do return
	d.target = Dock_Target{.Tab, other_panel}
	drag_draw_target(g.area, {})
}

// The user has dropped the dragged panel.
@(private = "file")
dock_drop :: proc(d: ^Dock_Widget) {
	w := current_window()
	group: ^Dock_Group
	panel: ^Dock_Group_Panel
	for &g in d.groups do for &p in g.panels do if p.state.number == d.dragged do group, panel = &g, &p
	// The application could have removed it.
	if panel == nil || !dock_contains(d.layout, panel.name) do return
	refresh()

	target, over := d.target.?
	if !over {
		// Dragging has already moved the window.
		if group.floating && len(group.panels) == 1 do return
		size := rect_size(group.rect) if group.floating else DOCK_FLOATING_SIZE
		pos := point_from_physical(w.rect_scale, w.pointers[w.drag.pointer].pos - d.state.grab)
		dock_float(d.layout, panel.name, rect_from_point_size(pos, size))
	} else {
		// When the panel would stay where it is, do not change sizes of groups.
		allocator := frame_allocator()
		moved: Dock_Layout
		moved.nodes = slice.clone_to_dynamic(d.layout.nodes[:], allocator)
		moved.floating = slice.clone_to_dynamic(d.layout.floating[:], allocator)
		clone_names :: proc(names: ^[dynamic]string, allocator: runtime.Allocator) {
			names^ = slice.clone_to_dynamic(names[:], allocator)
			for &name in names do name = strings.clone(name, allocator)
		}
		for &node in moved.nodes do clone_names(&node.panels, allocator)
		for &other in moved.floating do clone_names(&other.panels, allocator)
		dock_add(&moved, panel.name, target.place, target.next_to)
		same := len(moved.nodes) == len(d.layout.nodes) && len(moved.floating) == len(d.layout.floating)
		if same do for node, i in moved.nodes {
			before := d.layout.nodes[i]
			same &&= slice.equal(node.panels[:], before.panels[:])
			same &&= len(node.panels) > 0 || node.vertical == before.vertical
		}
		// Without a change in nodes the panel can only stay in its floating group.
		if place := dock_find(d.layout, panel.name); same && place.floating != -1 {
			same = slice.equal(dock_find(&moved, panel.name).panels[:], place.panels[:])
		}
		if same && group.panels[group.active].name == panel.name do return
		if same do _ = dock_show(d.layout, panel.name)
		else do dock_add(d.layout, panel.name, target.place, target.next_to)
	}
	// Other panels in the previous group keep its number, so their tabs do not flicker.
	if len(group.panels) > 1 do panel.state.group = 0
	d.state.focus = d.dragged
	if d.init.changed != nil do d.init.changed^ = true
}
