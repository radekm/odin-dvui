package dvui

import "base:runtime"
import "core:log"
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
	header:             Rect, // Space for dock_header in coordinates of children.
	child_rect:         Maybe(Rect), // Of the child which is being made.
	previous_clip_rect: Rect_Physical,
}

@(private)
Dock_Group :: struct {
	number: int, // For id_extra.
	rect:   Rect, // In coordinates of children.
	active: int,
	panels: []Dock_Group_Panel,
}

@(private)
Dock_Group_Panel :: struct {
	using info: Dock_Panel,
	state:      ^Dock_Panel_State,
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

// Panels in groups with tabs. The user can change sizes of groups, choose panels and close them:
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

	infos := make(map[string]Dock_Panel, frame_allocator())
	for p in init.panels do infos[p.name] = p
	last_number := data_get_ptr_default(d.id, "_dock", 0)
	groups := make([dynamic]Dock_Group, frame_allocator())
	group_numbers := make(map[int]struct {}, frame_allocator())
	content := widget_rect_scale(d, .Content)
	// Space for the following nodes. The next one is at the end.
	rects := make([dynamic]Rect, frame_allocator())
	append(&rects, rect_just_size(widget_rect(d, .Content)))
	for &node, node_index in layout.nodes {
		r := pop(&rects)
		if len(node.panels) == 0 {
			first, second := dock_split(d, &node, node_index, r, content)
			append(&rects, second, first)
			continue
		}

		g := Dock_Group {
			rect   = r,
			active = node.active,
		}
		g.panels = make([]Dock_Group_Panel, len(node.panels), frame_allocator())
		for &p, i in g.panels {
			name := strings.clone(node.panels[i], frame_allocator())
			p.info = infos[name]
			p.name = name
			if p.title == "" do p.title = name
			key := strings.concatenate({"_dock_panel:", name}, frame_allocator())
			p.state = data_get_ptr_default(d.id, key, Dock_Panel_State{})
			if p.state.number == 0 {
				last_number^ += 1
				p.state.number = last_number^
			}
			// The group keeps its tabs when others are added or removed.
			if g.number == 0 && p.state.group not_in group_numbers do g.number = p.state.group
		}
		if g.number == 0 {
			last_number^ += 1
			g.number = last_number^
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
	thickness := max(0, d.init.handle_size.? or_else 4)
	gap := min(thickness + 2 * max(0, d.init.handle_margin.? or_else 4), size)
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
	}
	if d.next == len(d.groups) do return
	g := d.groups[d.next]
	d.next += 1
	active := dock_active_panel(d)

	group_opts := options_override({name = "Dock_Group"}, d.init.group)
	group_opts.id_extra = g.number
	group_opts.rect = nil
	d.child_rect = g.rect
	group := box_begin({}, group_opts)
	d.child_rect = nil
	header := active.state.header
	active.state.header_used = false
	tabs_opts := Options {
		expand           = .Horizontal,
		margin           = Rect{0, 0, header.w, 0},
		min_size_content = Size{0, header.h},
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
		if !open do dock_remove(d.layout, p.name)
		else if !chosen || i == g.active || !dock_show(d.layout, p.name) do continue
		// The layout is shown in the next frame.
		refresh()
		if d.init.changed != nil do d.init.changed^ = true
	}
	tabs_end(t)

	// The panel is not a child of the group, because it would get a different ID after moving to another one.
	area := widget_rect(group, .Content)
	d.header = rect_from_physical(widget_rect_scale(d, .Content), t.scroll.outer.rect_scale.r)
	d.header.x += d.header.w - header.w
	d.header.w = header.w
	below := rect_offset(group.remaining, rect_top_left(area))
	box_end(group)
	d.child_rect = below
	d.panel = box_begin({}, {name = "Dock_Panel", id_extra = active.state.number})
	d.child_rect = nil
	d.previous_clip_rect = clip(widget_rect_scale(d.panel, .Background).r)
	return active.name, true
}
