package tests

import "../dvui"
import "core:math/rand"
import "core:slice"
import "core:testing"
import "core:time"

@(private = "file")
Node :: struct {
	number:   int, // Used as id_extra.
	branch:   bool,
	expanded: bool,
	disabled: bool,
	fixed:    bool, // Without drag_value.
	children: [dynamic]^Node,
	outer:    ^Node,
	wd:       dvui.Widget_Data, // Zero when the row was not made.
	clicked:  int,
}

@(private = "file")
Drop :: dvui.Tree_Drop(^Node)

@(private = "file")
Drop_Test :: struct {
	using wt:     Widget_Test,
	root:         Node,
	nodes:        [dynamic]^Node, // Index is the number.
	only_into:    bool,
	scrolled:     bool, // The tree is in a small scroll_area.
	tree_wd:      dvui.Widget_Data,
	drop:         Maybe(Drop), // The last one.
	drops:        int,
	dragged:      ^Node,
	outside:      dvui.Widget_Data, // Target and source outside of the tree.
	outside_node: Node,
	on_outside:   ^Node,
	number:       dvui.Widget_Data, // Source with a different type.
}

@(private = "file")
drop_test_begin :: proc(dt: ^Drop_Test, t: ^testing.T) {
	widget_test_init(dt, t)
	dt.backend.pixel_size, dt.backend.window_size = {300, 1500}, {300, 1500}
	dt.nodes = make([dynamic]^Node, context.temp_allocator)
	append(&dt.nodes, &dt.root)
	dt.root.children = make([dynamic]^Node, context.temp_allocator)
	dt.root.branch, dt.root.expanded = true, true
}

@(private = "file")
add_node :: proc(dt: ^Drop_Test, outer: ^Node, branch := false, expanded := false) -> ^Node {
	n := new(Node, context.temp_allocator)
	n^ = {
		number   = len(dt.nodes),
		branch   = branch,
		expanded = expanded,
		outer    = outer,
		children = make([dynamic]^Node, context.temp_allocator),
	}
	append(&dt.nodes, n)
	append(&outer.children, n)
	return n
}

@(private = "file")
drop_frame :: proc(wt: ^Widget_Test) {
	rows :: proc(dt: ^Drop_Test, outer: ^Node) {
		for n in outer.children {
			opts := dvui.Options{id_extra = n.number, data_out = &n.wd}
			value: any
			if !n.fixed do value = dt.nodes[n.number]
			if !n.branch {
				if dvui.tree_leaf("Leaf", {disabled = n.disabled, drag_value = value}, opts) do n.clicked += 1
				continue
			}
			init := dvui.Tree_Branch_Init{expanded = &n.expanded, disabled = n.disabled, drag_value = value}
			if dvui.tree_branch("Branch", init, opts) do rows(dt, n)
		}
	}
	tree :: proc(dt: ^Drop_Test) {
		if dvui.tree({}, {data_out = &dt.tree_wd, expand = .Horizontal, min_size_content = dvui.Size{0, 20}}) {
			rows(dt, &dt.root)
			if drop, ok := dvui.tree_drop(^Node, dt.only_into); ok {
				dt.drop = drop
				dt.drops += 1
			}
		}
	}
	dt := container_of(wt, Drop_Test, "wt")
	for n in dt.nodes do n.wd = {}
	if dt.scrolled {
		size := dvui.Size{200, 100}
		if dvui.scroll_area({info = &dt.scroll}, {min_size_content = size, max_size_content = size}) do tree(dt)
	} else {
		tree(dt)
	}
	dvui.spacer({data_out = &dt.outside, min_size_content = dvui.Size{30, 30}})
	_ = dvui.drag_source(&dt.outside_node)
	if n, ok := dvui.drop_target(^Node); ok do dt.on_outside = n
	dvui.spacer({data_out = &dt.number, min_size_content = dvui.Size{30, 30}})
	_ = dvui.drag_source(1)
	dt.dragged = dvui.dragged(^Node) or_else nil
}

// Waits also for the end of animations. It takes less time than expanding under the pointer.
@(private = "file")
drop_settle :: proc(dt: ^Drop_Test, loc := #caller_location) {
	for _ in 0 ..< 12 {
		dt.backend.now += 30 * time.Millisecond
		if !run_frame(dt, drop_frame) do return
	}
}

@(private = "file")
center :: proc(wd: dvui.Widget_Data) -> dvui.Point_Physical {
	return dvui.rect_center(wd.rect_scale.r)
}

// Position in the row, from 0 to 1.
@(private = "file")
at :: proc(n: ^Node, y: f32) -> dvui.Point_Physical {
	r := n.wd.rect_scale.r
	return {r.x + 40, r.y + r.h * y}
}

@(private = "file")
drag_to :: proc(dt: ^Drop_Test, from, to: dvui.Point_Physical) {
	dt.drop, dt.drops, dt.on_outside = nil, 0, nil
	dvui.window_add_mouse_button(&dt.window, .Left, .Press, from)
	drop_settle(dt)
	dvui.window_add_mouse_motion(&dt.window, to)
	drop_settle(dt)
	testing.expect_value(dt.t, dt.drops, 0)
}

@(private = "file")
release :: proc(dt: ^Drop_Test, pos: dvui.Point_Physical) {
	dvui.window_add_mouse_button(&dt.window, .Left, .Release, pos)
	drop_settle(dt)
	testing.expect_value(dt.t, dt.dragged, nil)
}

// Drags the node, drops it at the position and compares the result. The data do not change.
@(private = "file")
expect_drop :: proc(
	dt: ^Drop_Test,
	n: ^Node,
	pos: dvui.Point_Physical,
	expected: Maybe(Drop),
	loc := #caller_location,
) {
	drag_to(dt, at(n, 0.5), pos)
	testing.expect_value(dt.t, dt.dragged, n, loc)
	release(dt, pos)
	testing.expect_value(dt.t, dt.drops, 1 if expected != nil else 0, loc)
	actual, ok := dt.drop.?
	if !ok || expected == nil do return
	wanted := expected.?
	testing.expect_value(dt.t, actual.value, wanted.value, loc)
	testing.expect_value(dt.t, actual.target.? or_else nil, wanted.target.? or_else nil, loc)
	testing.expect_value(dt.t, actual.place, wanted.place, loc)
}

// Rows with their numbers:
//
//     1 expanded
//         2
//         3 expanded
//             4
//             5
//     6 collapsed
//         7
//     8
@(private = "file")
add_nodes :: proc(dt: ^Drop_Test) {
	first := add_node(dt, &dt.root, true, true)
	add_node(dt, first)
	inner := add_node(dt, first, true, true)
	add_node(dt, inner)
	add_node(dt, inner)
	collapsed := add_node(dt, &dt.root, true)
	add_node(dt, collapsed)
	add_node(dt, &dt.root)
}

@(test)
test_tree_drop_places :: proc(t: ^testing.T) {
	dt: Drop_Test
	drop_test_begin(&dt, t)
	defer widget_test_end(&dt, t, 1)
	add_nodes(&dt)
	drop_settle(&dt)
	n := dt.nodes

	expect_drop(&dt, n[8], at(n[2], 0.4), Drop{n[8], n[2], .Before})
	expect_drop(&dt, n[8], at(n[2], 0.6), Drop{n[8], n[2], .After})
	expect_drop(&dt, n[8], at(n[6], 0.1), Drop{n[8], n[6], .Before})
	expect_drop(&dt, n[8], at(n[6], 0.5), Drop{n[8], n[6], .Into})
	expect_drop(&dt, n[2], at(n[6], 0.9), Drop{n[2], n[6], .After})
	expect_drop(&dt, n[8], at(n[1], 0.5), Drop{n[8], n[1], .Into})
	// Below an expanded branch is its first child.
	expect_drop(&dt, n[8], at(n[1], 0.9), Drop{n[8], n[2], .Before})

	// The last row in branches. Going to the left chooses an outer one.
	pos := at(n[5], 0.9)
	expect_drop(&dt, n[8], pos, Drop{n[8], n[5], .After})
	pos.x = n[5].wd.rect_scale.r.x - 2
	expect_drop(&dt, n[8], pos, Drop{n[8], n[3], .After})
	pos.x = n[3].wd.rect_scale.r.x - 2
	expect_drop(&dt, n[8], pos, Drop{n[8], n[1], .After})
	// It works also over the dragged row.
	expect_drop(&dt, n[5], pos, Drop{n[5], n[1], .After})
	// There is another row in the branch.
	pos.y = at(n[4], 0.9).y
	expect_drop(&dt, n[8], pos, Drop{n[8], n[4], .After})

	// Below all rows.
	tree := dt.tree_wd.rect_scale.r
	bottom := dvui.Point_Physical{tree.x + 100, tree.y + tree.h - 1}
	expect_drop(&dt, n[4], bottom, Drop{n[4], n[8], .After})

	// Nothing would change.
	expect_drop(&dt, n[8], at(n[8], 0.2), nil)
	expect_drop(&dt, n[8], at(n[6], 0.9), nil)
	expect_drop(&dt, n[2], at(n[3], 0.1), nil)
	expect_drop(&dt, n[2], at(n[1], 0.9), nil)
	// A branch cannot be moved into itself.
	expect_drop(&dt, n[1], at(n[2], 0.2), nil)
	expect_drop(&dt, n[1], at(n[3], 0.5), nil)
	// Outside of the tree.
	expect_drop(&dt, n[8], {250, 1400}, nil)

	// Rows which cannot be targets.
	n[6].disabled, n[2].fixed = true, true
	drop_settle(&dt)
	expect_drop(&dt, n[8], at(n[6], 0.4), Drop{n[8], n[6], .Before})
	expect_drop(&dt, n[8], at(n[2], 0.4), nil)
	drag_to(&dt, at(n[6], 0.5), at(n[4], 0.5))
	testing.expect_value(t, dt.dragged, nil)
	release(&dt, at(n[4], 0.5))
	drag_to(&dt, at(n[2], 0.5), at(n[4], 0.5))
	testing.expect_value(t, dt.dragged, nil)
	release(&dt, at(n[4], 0.5))
	testing.expect_value(t, dt.drops, 0)

	// Nothing was clicked, but clicking still works.
	testing.expect_value(t, n[8].clicked, 0)
	mouse_click(&dt, n[8].wd)
	drop_settle(&dt)
	testing.expect_value(t, n[8].clicked, 1)
}

@(test)
test_tree_drop_only_into :: proc(t: ^testing.T) {
	dt: Drop_Test
	drop_test_begin(&dt, t)
	defer widget_test_end(&dt, t, 1)
	dt.only_into = true
	add_nodes(&dt)
	drop_settle(&dt)
	n := dt.nodes
	expect_drop(&dt, n[8], at(n[6], 0.05), Drop{n[8], n[6], .Into})
	expect_drop(&dt, n[8], at(n[4], 0.5), Drop{n[8], n[3], .Into})
	expect_drop(&dt, n[4], at(n[8], 0.5), Drop{n[4], nil, .Into})
	// They already are there.
	expect_drop(&dt, n[4], at(n[5], 0.5), nil)
	expect_drop(&dt, n[4], at(n[3], 0.5), nil)
	expect_drop(&dt, n[6], at(n[8], 0.5), nil)
	expect_drop(&dt, n[1], at(n[3], 0.5), nil)
}

@(test)
test_tree_drop_outside :: proc(t: ^testing.T) {
	dt: Drop_Test
	drop_test_begin(&dt, t)
	defer widget_test_end(&dt, t, 1)
	drop_settle(&dt)

	// The empty tree.
	inside := center(dt.tree_wd)
	drag_to(&dt, center(dt.outside), inside)
	release(&dt, inside)
	testing.expect_value(t, dt.drops, 1)
	testing.expect_value(t, dt.drop.?.value, &dt.outside_node)
	testing.expect_value(t, dt.drop.?.target, nil)
	testing.expect_value(t, dt.drop.?.place, dvui.Tree_Place.Into)
	drag_to(&dt, center(dt.number), inside)
	release(&dt, inside)
	testing.expect_value(t, dt.drops, 0)

	add_nodes(&dt)
	drop_settle(&dt)
	n := dt.nodes
	drag_to(&dt, center(dt.outside), at(n[2], 0.2))
	release(&dt, at(n[2], 0.2))
	testing.expect_value(t, dt.drops, 1)
	testing.expect_value(t, dt.drop.?.target.? or_else nil, n[2])
	expect_drop(&dt, n[6], center(dt.outside), nil)
	testing.expect_value(t, dt.on_outside, n[6])
}

@(test)
test_tree_drop_expands :: proc(t: ^testing.T) {
	dt: Drop_Test
	drop_test_begin(&dt, t)
	defer widget_test_end(&dt, t, 1)
	add_nodes(&dt)
	drop_settle(&dt)
	n := dt.nodes
	wait :: proc(dt: ^Drop_Test, duration: time.Duration) {
		dt.backend.now += duration
		_ = run_frame(dt, drop_frame)
	}
	from, over := at(n[8], 0.5), at(n[6], 0.5)
	dvui.window_add_mouse_button(&dt.window, .Left, .Press, from)
	wait(&dt, 0)
	dvui.window_add_mouse_motion(&dt.window, over)
	wait(&dt, 0)
	wait(&dt, 0)
	// Leaving the branch starts again.
	wait(&dt, 400 * time.Millisecond)
	dvui.window_add_mouse_motion(&dt.window, at(n[4], 0.5))
	wait(&dt, 0)
	wait(&dt, 0)
	dvui.window_add_mouse_motion(&dt.window, over)
	wait(&dt, 0)
	wait(&dt, 400 * time.Millisecond)
	testing.expect(t, !n[6].expanded)
	// The window wakes up by itself.
	assert(dvui.window_begin(&dt.window))
	drop_frame(&dt)
	remaining := dvui.window_end(&dt.window).? or_else time.Hour
	testing.expectf(t, remaining <= 101 * time.Millisecond, "Waits for %v", remaining)
	wait(&dt, 101 * time.Millisecond)
	drop_settle(&dt)
	testing.expect(t, n[6].expanded)
	testing.expect(t, n[7].wd.id != 0)
	release(&dt, at(n[7], 0.2))
	testing.expect_value(t, dt.drop.?.target.? or_else nil, n[7])
	testing.expect_value(t, dt.drop.?.place, dvui.Tree_Place.Before)
}

// The variable with the state exists only until the end of the branch.
@(test)
test_tree_drop_expands_local :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.tree() {
			dvui.tree_leaf("Leaf", {drag_value = 1}, {data_out = &wt.wds[0]})
			expanded := wt.hidden
			init := dvui.Tree_Branch_Init {
				expanded   = &expanded,
				drag_value = 2,
			}
			if dvui.tree_branch("Branch", init, {data_out = &wt.wds[1]}) do dvui.tree_leaf("Inside")
			wt.hidden = expanded
			// The memory contains something else now.
			expanded = true
			_ = dvui.tree_drop(int)
		}
	}
	settle(&wt, frame)
	dvui.window_add_mouse_button(&wt.window, .Left, .Press, center(wt.wds[0]))
	dvui.window_add_mouse_motion(&wt.window, center(wt.wds[1]))
	for _ in 0 ..< 10 {
		testing.expect(t, !wt.hidden)
		_ = run_frame(&wt, frame)
	}
	wt.backend.now += 501 * time.Millisecond
	for _ in 0 ..< 3 do _ = run_frame(&wt, frame)
	testing.expect(t, wt.hidden)
}

@(test)
test_tree_drop_finger :: proc(t: ^testing.T) {
	dt: Drop_Test
	drop_test_begin(&dt, t)
	defer widget_test_end(&dt, t, 1)
	add_nodes(&dt)
	drop_settle(&dt)
	n := dt.nodes
	for held in ([?]bool{false, true}) {
		dt.drops = 0
		dvui.window_add_mouse_button(&dt.window, .Touch_0, .Press, at(n[8], 0.5))
		_ = run_frame(&dt, drop_frame)
		if held do dt.backend.now += time.Second
		_ = run_frame(&dt, drop_frame)
		testing.expect_value(t, dt.dragged, n[8] if held else nil)
		dvui.window_add_mouse_motion(&dt.window, at(n[2], 0.2), .Touch_0)
		_ = run_frame(&dt, drop_frame)
		dvui.window_add_mouse_button(&dt.window, .Touch_0, .Release, at(n[2], 0.2))
		drop_settle(&dt)
		testing.expect_value(t, dt.drops, 1 if held else 0)
		testing.expect_value(t, n[8].clicked, 0)
	}
}

@(test)
test_tree_drop_scrolls :: proc(t: ^testing.T) {
	dt: Drop_Test
	drop_test_begin(&dt, t)
	defer widget_test_end(&dt, t, 1)
	dt.scrolled = true
	for _ in 0 ..< 20 do add_node(&dt, &dt.root)
	drop_settle(&dt)
	n := dt.nodes
	pos := dvui.Point_Physical{50, 95}
	drag_to(&dt, at(n[1], 0.5), pos)
	for _ in 0 ..< 200 do drop_settle(&dt)
	testing.expect_value(t, dt.scroll.offset.y, dvui.scroll_max(dt.scroll, .Vertical))
	// The source is no longer visible.
	release(&dt, pos)
	target := dt.drop.?.target.? or_else nil
	testing.expectf(t, target.number >= 18, "Dropped at %v", target.number)
}

@(test)
test_tree_drop_error :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors := 0
	context.logger = count_errors(&errors)
	frame :: proc(_: ^Widget_Test) {
		if dvui.box() do _ = dvui.tree_drop(int)
	}
	settle(&wt, frame)
	testing.expect(t, errors > 0)
}

// Moves random nodes to random positions and checks where they are shown then.
@(test)
test_tree_drop_random :: proc(t: ^testing.T) {
	visible_rows :: proc(outer: ^Node, skipped: ^Node, rows: ^[dynamic]^Node) {
		for n in outer.children {
			if n == skipped do continue
			append(rows, n)
			if n.branch && n.expanded do visible_rows(n, skipped, rows)
		}
	}
	index_of :: proc(n: ^Node) -> int {
		index, _ := slice.linear_search(n.outer.children[:], n)
		return index
	}
	drops := 0
	TESTS :: #config(TREE_DROP_TESTS, 20)
	for _ in 0 ..< TESTS {
		dt: Drop_Test
		drop_test_begin(&dt, t)
		defer widget_test_end(&dt, t, 1)
		for _ in 0 ..< 14 {
			outer := rand.choice(dt.nodes[:])
			for !outer.branch do outer = outer.outer
			n := add_node(&dt, outer, rand.int_max(2) == 0, rand.int_max(3) > 0)
			n.disabled = rand.int_max(8) == 0
		}
		drop_settle(&dt)
		for _ in 0 ..< 30 {
			rows := make([dynamic]^Node, context.temp_allocator)
			visible_rows(&dt.root, nil, &rows)
			source := rand.choice(rows[:])
			if source.disabled do continue
			over := rand.choice(rows[:]).wd.rect_scale.r
			// Not exactly at the edge between two places.
			pos := dvui.Point_Physical{rand.float32_range(0, 80), over.y + over.h * (f32(rand.int_max(10)) + 0.3) / 10}
			others := make([dynamic]^Node, context.temp_allocator)
			visible_rows(&dt.root, source, &others)
			// Where it should be among visible rows.
			expected := 0
			for n in others do if center(n.wd).y < pos.y do expected += 1

			drag_to(&dt, at(source, 0.5), pos)
			release(&dt, pos)
			drop, ok := dt.drop.?
			if !ok do continue
			drops += 1
			testing.expect_value(t, drop.value, source)
			target := drop.target.?
			for outer := target; outer != nil; outer = outer.outer do testing.expect(t, outer != source)

			previous_outer, previous_index := source.outer, index_of(source)
			ordered_remove(&source.outer.children, previous_index)
			if drop.place == .Into {
				testing.expect(t, target.branch && !target.disabled)
				testing.expect(t, dvui.rect_contains(target.wd.rect_scale.r, {150, pos.y}))
				source.outer = target
				append(&target.children, source)
			} else {
				if drop.place == .After && target.wd.rect_scale.r.x > pos.x && target.outer != &dt.root {
					testing.expect(t, index_of(target) + 1 < len(target.outer.children))
				}
				source.outer = target.outer
				inject_at(&target.outer.children, index_of(target) + (1 if drop.place == .After else 0), source)
				testing.expect(t, source.outer != previous_outer || index_of(source) != previous_index)
				clear(&rows)
				visible_rows(&dt.root, nil, &rows)
				actual, _ := slice.linear_search(rows[:], source)
				testing.expect_value(t, actual, expected)
			}
			drop_settle(&dt)
			if testing.failed(t) do return
		}
	}
	testing.expectf(t, drops > TESTS * 8, "Only %v drops", drops)
}
