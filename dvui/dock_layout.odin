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
	nodes: [dynamic]Dock_Node,
}

// Group of panels when it has some, otherwise a split.
Dock_Node :: struct {
	panels:   [dynamic]string, // Names. Memory belongs to the layout.
	active:   int, // Index of the panel which is shown.
	vertical: bool, // The first part of the split is above the second one.
	ratio:    f32, // Part of the space, from 0 to 1, which belongs to the first part.
}

Dock_Place :: enum {
	Tab, // In the same group, as the last tab.
	Left,
	Right,
	Top,
	Bottom,
}

dock_destroy :: proc(layout: ^Dock_Layout) {
	for node in layout.nodes do dock_node_free(node)
	delete(layout.nodes)
	layout^ = {}
}

// Adds the panel next to another one and shows it. When it is already in the layout, it is moved.
//
// When next_to is empty or it is not in the layout, the panel goes next to all others, and with Tab into the first
// group. Size is a part of the divided space for the panel, from 0 to 1. It is not used with Tab.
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
	next_to := next_to
	if from, _ := dock_find(layout, panel); from != -1 && next_to == panel {
		group := layout.nodes[from].panels
		if place == .Tab || len(group) == 1 {
			_ = dock_show(layout, panel)
			return
		}
		next_to = group[0] if group[0] != panel else group[1]
	}

	if layout.nodes.allocator.procedure == nil do layout.nodes.allocator = context.allocator
	allocator := layout.nodes.allocator
	// The given name can be the one which is freed by dock_remove.
	name := strings.clone(panel, allocator)
	dock_remove(layout, panel)

	target, _ := dock_find(layout, next_to)
	if place == .Tab && len(layout.nodes) > 0 {
		if target == -1 do for node, i in layout.nodes do if len(node.panels) > 0 {
			target = i
			break
		}
		group := &layout.nodes[target]
		append(&group.panels, strings.clone(name, group.panels.allocator))
		group.active = len(group.panels) - 1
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
	target = max(target, 0)
	end := target
	for missing := 1; missing > 0; end += 1 do missing += -1 if len(layout.nodes[end].panels) > 0 else 1
	is_first := place == .Left || place == .Top
	ratio := clamp(size, 0, 1) if size == size else 0.5
	inject_at(&layout.nodes, target if is_first else end, group)
	split := Dock_Node {
		vertical = place == .Top || place == .Bottom,
		ratio    = ratio if is_first else 1 - ratio,
	}
	inject_at(&layout.nodes, target, split)
}

// Does nothing when the panel is not in the layout. Space of an empty group goes to its neighbor.
dock_remove :: proc(layout: ^Dock_Layout, panel: string) {
	at, index := dock_find(layout, panel)
	if at == -1 do return
	group := &layout.nodes[at]
	delete(group.panels[index], group.panels.allocator)
	ordered_remove(&group.panels, index)
	if index <= group.active && group.active > 0 do group.active -= 1
	if len(group.panels) > 0 do return

	dock_node_free(group^)
	ordered_remove(&layout.nodes, at)
	// The split around it is the closest one before it which misses some part.
	parts := 0
	#reverse for node, i in layout.nodes[:at] {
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

// Makes the panel the active one in its group. Returns false when it is not in the layout.
dock_show :: proc(layout: ^Dock_Layout, panel: string) -> bool {
	at, index := dock_find(layout, panel)
	if at == -1 do return false
	layout.nodes[at].active = index
	return true
}

@(require_results)
dock_contains :: proc(layout: ^Dock_Layout, panel: string) -> bool {
	at, _ := dock_find(layout, panel)
	return at != -1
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
	for node in layout.nodes[end:] do dock_node_free(node)
	resize(&layout.nodes, end)

	is_group := make([]bool, end, context.temp_allocator)
	for &node, i in layout.nodes {
		is_group[i] = len(node.panels) > 0
		if !is_group[i] {
			node.ratio = clamp(node.ratio, 0, 1) if node.ratio == node.ratio else 0.5
			continue
		}
		active := clamp(node.active, 0, len(node.panels) - 1)
		count := 0
		for name, j in node.panels {
			allowed, found := names[name]
			if !found && panels == nil do allowed = .Yes
			if allowed != .Yes {
				if j < node.active do active -= 1
				delete(name, node.panels.allocator)
				continue
			}
			names[name] = .Used
			node.panels[count] = name
			count += 1
		}
		resize(&node.panels, count)
		node.active = clamp(active, 0, max(0, count - 1))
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
			dock_node_free(node)
			continue
		}
		layout.nodes[count] = node
		count += 1
	}
	resize(&layout.nodes, count)
}

// Returns the index of the group and the index of the panel in it, or -1.
@(private)
dock_find :: proc(layout: ^Dock_Layout, panel: string) -> (group, index: int) {
	for node, i in layout.nodes {
		if j, ok := slice.linear_search(node.panels[:], panel); ok do return i, j
	}
	return -1, -1
}

@(private = "file")
dock_node_free :: proc(node: Dock_Node) {
	for name in node.panels do delete(name, node.panels.allocator)
	delete(node.panels)
}
