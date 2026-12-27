package dvui

import "base:runtime"
import "core:log"
import "core:slice"
import "core:strings"

// How panels in dock are divided. The application owns it and the user changes it. Zero value has no panels:
//
//     layout: dvui.Dock_Layout
//     dvui.dock_add(&layout, "editor")
//     dvui.dock_add(&layout, "files", .Left, size = 0.2)
//     dvui.dock_add(&layout, "console", .Bottom, "editor", 0.3)
//
// It has only plain values, so core:encoding/json or a similar package can save it and load it. A damaged layout does
// no harm, because dock repairs it.
Dock_Layout :: struct {
	// Tree of splits. Each split is followed by all nodes of its first part and then by all nodes of the second one.
	nodes:    [dynamic]Dock_Node,
	floating: [dynamic]Dock_Floating, // From the lowest one to the highest one.
}

// Group of panels when it has some, otherwise a split.
Dock_Node :: struct {
	panels:   [dynamic]string, // Names. Memory belongs to the layout.
	active:   int, // Index of the panel which is shown.
	vertical: bool, // The first part of the split is above the second one.
	ratio:    f32, // Part of the space, from 0 to 1, which belongs to the first part.
}

// Group of panels in its own floating window.
Dock_Floating :: struct {
	panels: [dynamic]string, // Names. Memory belongs to the layout.
	active: int, // Index of the panel which is shown.
	// In logical units of the whole operating system window. Zero width or height means the default one. When both x and
	// y are zero, the window is centered.
	rect:   Rect,
}

Dock_Place :: enum {
	Tab, // In the same group, as the last tab.
	Tab_Before, // In the same group, right before the other panel.
	Left,
	Right,
	Top,
	Bottom,
}

dock_destroy :: proc(layout: ^Dock_Layout) {
	for node in layout.nodes do dock_names_free(node.panels)
	for group in layout.floating do dock_names_free(group.panels)
	delete(layout.nodes)
	delete(layout.floating)
	layout^ = {}
}

// Adds the panel next to another one and shows it. When it is already in the layout, it is moved.
//
// When next_to is empty or it is not in the layout, the panel goes next to all others, and with Tab or Tab_Before into
// the first group. Size is a part of the divided space for the panel, from 0 to 1. It is not used for tabs.
//
// A floating group cannot be divided, so with other places than tabs the panel goes next to all which are not floating.
dock_add :: proc(
	layout: ^Dock_Layout,
	panel: string,
	place := Dock_Place.Tab,
	next_to := "",
	size: f32 = 0.5,
	loc := #caller_location,
) {
	if panel == "" {
		log.error("Panel must have a name", location = loc)
		return
	}
	is_tab := place == .Tab || place == .Tab_Before
	next_to := next_to
	if own := dock_find(layout, panel); own.panels != nil && next_to == panel {
		if is_tab || (len(own.panels) == 1 && own.node != -1) {
			_ = dock_show(layout, panel)
			return
		}
		// The only panel of a floating group has nothing next to it, and dock_remove frees its name.
		next_to = "" if len(own.panels) == 1 else own.panels[0 if own.index != 0 else len(own.panels) - 1]
	}

	if layout.nodes.allocator.procedure == nil do layout.nodes.allocator = context.allocator
	allocator := layout.nodes.allocator
	// The given name can be the one which is freed by dock_remove.
	name := strings.clone(panel, allocator)
	dock_remove(layout, panel)

	target := dock_find(layout, next_to)
	if is_tab && (target.panels != nil || len(layout.nodes) > 0) {
		if target.panels == nil {
			for &node in layout.nodes do if len(node.panels) > 0 {
				target.panels, target.active = &node.panels, &node.active
				break
			}
			target.index = len(target.panels)
		} else if place == .Tab {
			target.index = len(target.panels)
		}
		inject_at(target.panels, target.index, strings.clone(name, target.panels.allocator))
		_ = dock_show(layout, name)
		delete(name, allocator)
		return
	}

	group: Dock_Node
	group.panels.allocator = allocator
	append(&group.panels, name)
	if len(layout.nodes) == 0 {
		append(&layout.nodes, group)
		return
	}
	start := max(target.node, 0)
	end := start
	for missing := 1; missing > 0; end += 1 do missing += -1 if len(layout.nodes[end].panels) > 0 else 1
	is_first := place == .Left || place == .Top
	ratio := clamp(size, 0, 1) if size == size else 0.5
	inject_at(&layout.nodes, start if is_first else end, group)
	split := Dock_Node {
		vertical = place == .Top || place == .Bottom,
		ratio    = ratio if is_first else 1 - ratio,
	}
	inject_at(&layout.nodes, start, split)
}

// Shows the panel in its own floating window over others. When it is already in the layout, it is moved. See
// Dock_Floating for the meaning of rect.
dock_float :: proc(layout: ^Dock_Layout, panel: string, rect: Rect = {}, loc := #caller_location) {
	if panel == "" {
		log.error("Panel must have a name", location = loc)
		return
	}
	if layout.floating.allocator.procedure == nil do layout.floating.allocator = context.allocator
	group := Dock_Floating {
		rect = rect,
	}
	group.panels.allocator = layout.floating.allocator
	append(&group.panels, strings.clone(panel, group.panels.allocator))
	dock_remove(layout, panel)
	append(&layout.floating, group)
}

// Does nothing when the panel is not in the layout. Space of an empty group goes to its neighbor.
dock_remove :: proc(layout: ^Dock_Layout, panel: string) {
	found := dock_find(layout, panel)
	if found.panels == nil do return
	delete(found.panels[found.index], found.panels.allocator)
	ordered_remove(found.panels, found.index)
	if found.index <= found.active^ && found.active^ > 0 do found.active^ -= 1
	if len(found.panels) > 0 do return

	delete(found.panels^)
	if found.floating != -1 {
		ordered_remove(&layout.floating, found.floating)
		return
	}
	ordered_remove(&layout.nodes, found.node)
	// The split around it is the closest one before it which misses some part.
	parts := 0
	#reverse for node, i in layout.nodes[:found.node] {
		if len(node.panels) > 0 {
			parts += 1
		} else if parts >= 2 {
			parts -= 1
		} else {
			ordered_remove(&layout.nodes, i)
			break
		}
	}
}

// Makes the panel the active one in its group and moves a floating group over others. Returns false when the panel is
// not in the layout.
dock_show :: proc(layout: ^Dock_Layout, panel: string) -> bool {
	found := dock_find(layout, panel)
	if found.panels == nil do return false
	found.active^ = found.index
	if found.floating != -1 do slice.rotate_left(layout.floating[found.floating:], 1)
	return true
}

@(require_results)
dock_contains :: proc(layout: ^Dock_Layout, panel: string) -> bool {
	return dock_find(layout, panel).panels != nil
}

// Makes a layout from a damaged file valid. It also removes panels which are not among the given ones, nil allows all
// of them. The widget does it in every frame, so call it only to use the layout before that, for example to find
// whether something was loaded.
dock_repair :: proc(layout: ^Dock_Layout, panels: []Dock_Panel = nil) {
	runtime.DEFAULT_TEMP_ALLOCATOR_TEMP_GUARD(ignore = layout.nodes.allocator == context.temp_allocator)
	Allowed :: enum {
		No,
		Yes,
		Used, // It is already in the layout.
	}
	names := make(map[string]Allowed, context.temp_allocator)
	for p in panels do names[p.name] = .Yes
	names[""] = .No

	// Nodes after the end of the tree cannot be shown.
	end := 0
	for missing := 1; missing > 0 && end < len(layout.nodes); end += 1 {
		missing += -1 if len(layout.nodes[end].panels) > 0 else 1
	}
	for node in layout.nodes[end:] do dock_names_free(node.panels)
	resize(&layout.nodes, end)

	repair_group :: proc(names: ^map[string]Allowed, allow_all: bool, panels: ^[dynamic]string, active: ^int) {
		new_active := clamp(active^, 0, len(panels) - 1)
		count := 0
		for name, i in panels {
			allowed, found := names[name]
			if !found && allow_all do allowed = .Yes
			if allowed != .Yes {
				if i < active^ do new_active -= 1
				delete(name, panels.allocator)
				continue
			}
			names[name] = .Used
			panels[count] = name
			count += 1
		}
		resize(panels, count)
		active^ = clamp(new_active, 0, max(0, count - 1))
	}
	is_group := make([]bool, end, context.temp_allocator)
	for &node, i in layout.nodes {
		is_group[i] = len(node.panels) > 0
		if is_group[i] do repair_group(&names, panels == nil, &node.panels, &node.active)
		else do node.ratio = clamp(node.ratio, 0, 1) if node.ratio == node.ratio else 0.5
	}

	// Parts of a split are after it, so from the end they are known before it.
	keep := make([]bool, end, context.temp_allocator)
	parts := make([dynamic]bool, context.temp_allocator) // Whether they have some panel.
	#reverse for node, i in layout.nodes {
		if is_group[i] {
			keep[i] = len(node.panels) > 0
			append(&parts, keep[i])
			continue
		}
		first := pop_safe(&parts) or_else false
		second := pop_safe(&parts) or_else false
		keep[i] = first && second
		append(&parts, first || second)
	}
	count := 0
	for node, i in layout.nodes {
		if !keep[i] {
			dock_names_free(node.panels)
			continue
		}
		layout.nodes[count] = node
		count += 1
	}
	resize(&layout.nodes, count)

	count = 0
	for &group in layout.floating {
		repair_group(&names, panels == nil, &group.panels, &group.active)
		if len(group.panels) == 0 {
			delete(group.panels)
			continue
		}
		r := &group.rect
		// The comparison is false for NaN.
		for v in ([4]f32{r.x, r.y, r.w, r.h}) do if !(abs(v) <= 1e6) {
			r^ = {}
			break
		}
		r.w = max(r.w, FLOATING_WINDOW_MIN_SIZE.w) if r.w > 0 else DOCK_FLOATING_SIZE.w
		r.h = max(r.h, FLOATING_WINDOW_MIN_SIZE.h) if r.h > 0 else DOCK_FLOATING_SIZE.h
		layout.floating[count] = group
		count += 1
	}
	resize(&layout.floating, count)
}

@(private)
DOCK_FLOATING_SIZE :: Size{300, 200}

@(private)
Dock_Found :: struct {
	panels:         ^[dynamic]string, // All in the same group. Nil when the panel was not found.
	active:         ^int, // Of the group.
	index:          int, // Of the panel in the group.
	node, floating: int, // Index of the group in one of the arrays, the other one is -1.
}

@(private)
dock_find :: proc(layout: ^Dock_Layout, panel: string) -> Dock_Found {
	for &node, i in layout.nodes {
		if j, ok := slice.linear_search(node.panels[:], panel); ok do return {&node.panels, &node.active, j, i, -1}
	}
	for &group, i in layout.floating {
		if j, ok := slice.linear_search(group.panels[:], panel); ok do return {&group.panels, &group.active, j, -1, i}
	}
	return {node = -1, floating = -1}
}

@(private = "file")
dock_names_free :: proc(names: [dynamic]string) {
	for name in names do delete(name, names.allocator)
	delete(names)
}
