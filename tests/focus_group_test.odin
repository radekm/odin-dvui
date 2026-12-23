package tests

import "../dvui"
import "core:math/rand"
import "core:slice"
import "core:testing"

// Presses the key in its own frame and returns the index of the focused widget. -1 means none.
@(private = "file")
key_focus :: proc(wt: ^Widget_Test, frame: proc(wt: ^Widget_Test), key: dvui.Key, mods: dvui.Mods = {}) -> int {
	press_key(wt, key, mods)
	settle(wt, frame)
	for wd, i in wt.wds do if wd.id != 0 && wd.id == wt.window.focused do return i
	return -1
}

@(private = "file")
small_button :: proc(wt: ^Widget_Test, i: int, tab_index: Maybe(int) = nil) {
	o := dvui.Options {
		id_extra         = i,
		tab_index        = tab_index,
		margin           = dvui.Rect{},
		border           = dvui.Rect{},
		padding          = dvui.Rect{},
		min_size_content = dvui.Size{20, 10},
		max_size_content = dvui.Size{20, 10},
		data_out         = &wt.wds[i],
	}
	if dvui.button("", opts = o) do wt.count += 1
}

// Compares the order for Tab with an order found by sorting each group separately.
@(test)
test_tab_index_group :: proc(t: ^testing.T) {
	Node :: struct {
		id_extra, order: int,
		is_group:        bool,
		children:        []Node,
	}
	Order_Test :: struct {
		using wt: Widget_Test,
		root:     []Node,
		ids:      [64]dvui.Id,
	}
	make_nodes :: proc(count: ^int, depth: int) -> []Node {
		nodes := make([]Node, rand.int_max(5), context.temp_allocator)
		for &node in nodes {
			node.order = rand.int_max(4)
			if depth < 3 && rand.int_max(3) == 0 {
				node.is_group = true
				node.children = make_nodes(count, depth + 1)
			} else {
				node.id_extra = count^
				count^ += 1
			}
		}
		return nodes
	}
	show :: proc(ot: ^Order_Test, nodes: []Node) {
		for node in nodes {
			// The highest order is the same as not setting it.
			order: Maybe(int) = node.order if node.order < 3 else nil
			if !node.is_group {
				wd: dvui.Widget_Data
				dvui.button("", opts = {id_extra = node.id_extra, tab_index = order, data_out = &wd})
				ot.ids[node.id_extra] = wd.id
			} else if dvui.tab_index_group(order) {
				show(ot, node.children)
			}
		}
	}
	find_order :: proc(nodes: []Node, expected: ^[dynamic]int) {
		sorted := slice.clone(nodes, context.temp_allocator)
		slice.stable_sort_by(sorted, proc(a, b: Node) -> bool {return a.order < b.order})
		for node in sorted {
			if node.order == 0 do continue
			if node.is_group do find_order(node.children, expected)
			else do append(expected, node.id_extra)
		}
	}
	frame :: proc(wt: ^Widget_Test) {
		ot := container_of(wt, Order_Test, "wt")
		if dvui.box() do show(ot, ot.root)
	}

	for _ in 0 ..< 200 {
		ot: Order_Test
		widget_test_begin(&ot, t)
		count: int
		for count == 0 || count > len(ot.ids) {
			count = 0
			ot.root = make_nodes(&count, 0)
		}
		expected := make([dynamic]int, context.temp_allocator)
		find_order(ot.root, &expected)
		settle(&ot, frame)
		for backward in ([?]bool{false, true}) {
			for _, i in expected {
				press_key(&ot, .Tab, {.Left_Shift} if backward else {})
				run_frame(&ot, frame)
				index := expected[len(expected) - 1 - i if backward else i]
				if !testing.expect_value(t, ot.window.focused, ot.ids[index]) do return
			}
			press_key(&ot, .Tab, {.Left_Shift} if backward else {})
			run_frame(&ot, frame)
			testing.expect_value(t, ot.window.focused, 0)
		}
	}
}

@(test)
test_focus_group_in_order :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	// The order in the group is 2, 1, 3, 4 and button 5 is skipped.
	frame :: proc(wt: ^Widget_Test) {
		if dvui.box({dir = .Horizontal}) {
			small_button(wt, 0)
			if dvui.focus_group({dir = .Horizontal, wrap = wt.hidden}) {
				small_button(wt, 1)
				small_button(wt, 2, 1)
				small_button(wt, 3)
				small_button(wt, 4)
				small_button(wt, 5, 0)
			}
			small_button(wt, 6)
		}
	}
	settle(&wt, frame)
	// The group does no layout.
	for i in 0 ..< 7 do testing.expect_value(t, wt.wds[i].rect, dvui.Rect{f32(i) * 20, 0, 20, 10})
	for i in 0 ..< 7 do testing.expect_value(t, wt.wds[i].rect_scale.r, dvui.Rect_Physical{f32(i) * 20, 0, 20, 10})

	Step :: struct {
		key:      dvui.Key,
		mods:     dvui.Mods,
		expected: int,
	}
	shift := dvui.Mods{.Left_Shift}
	steps := [?]Step {
		{.Tab, {}, 0},
		{.Tab, {}, 2},
		{.Left, {}, 2},
		{.Right, {}, 1},
		{.Right, {.Left_Control}, 1},
		{.Right, {}, 3},
		{.Tab, {}, 6},
		// It returns to the last one from both sides.
		{.Tab, shift, 3},
		{.Tab, shift, 0},
		{.Tab, {}, 3},
		{.Right, {}, 4},
		{.Right, {}, 4},
		{.Tab, {}, 6},
		{.Tab, {}, -1},
		{.Tab, shift, 6},
	}
	for step, i in steps {
		index := key_focus(&wt, frame, step.key, step.mods)
		testing.expectf(t, index == step.expected, "step %v: %v instead of %v", i, index, step.expected)
	}

	wt.hidden = true
	testing.expect_value(t, key_focus(&wt, frame, .Tab, shift), 4)
	testing.expect_value(t, key_focus(&wt, frame, .Right), 2)
	testing.expect_value(t, key_focus(&wt, frame, .Left), 4)

	// More keys in one frame.
	press_key(&wt, .Left)
	press_key(&wt, .Left)
	press_key(&wt, .Tab)
	testing.expect_value(t, key_focus(&wt, frame, .Tab, shift), 1)
	// A click also changes where Tab returns.
	mouse_click(&wt, wt.wds[3])
	testing.expect_value(t, key_focus(&wt, frame, .Tab), 6)
	testing.expect_value(t, key_focus(&wt, frame, .Tab, shift), 3)
	testing.expect_value(t, wt.count, 1)
}

@(test)
test_focus_group_directions :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	// The group is in the first two rows.
	frame :: proc(wt: ^Widget_Test) {
		if dvui.focus_group() {
			for row in 0 ..< 2 {
				if dvui.box({dir = .Horizontal}, {id_extra = row}) {
					for column in 0 ..< 3 do small_button(wt, 3 * row + column)
				}
			}
		}
		small_button(wt, 6)
	}
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[6].rect, dvui.Rect{0, 20, 20, 10})
	testing.expect_value(t, key_focus(&wt, frame, .Tab), 0)
	testing.expect_value(t, key_focus(&wt, frame, .Right), 1)
	testing.expect_value(t, key_focus(&wt, frame, .Down), 4)
	testing.expect_value(t, key_focus(&wt, frame, .Left), 3)
	// It does not leave the group.
	testing.expect_value(t, key_focus(&wt, frame, .Down), 3)
	testing.expect_value(t, key_focus(&wt, frame, .Tab), 6)
	testing.expect_value(t, key_focus(&wt, frame, .Up), 3)
}

@(test)
test_focus_group_changes :: proc(t: ^testing.T) {
	Change_Test :: struct {
		using wt: Widget_Test,
		missing:  bit_set[0 ..< 8],
	}
	ct: Change_Test
	widget_test_begin(&ct, t)
	frame :: proc(wt: ^Widget_Test) {
		ct := container_of(wt, Change_Test, "wt")
		wt.wds = {}
		if dvui.box({dir = .Horizontal}) {
			small_button(wt, 0)
			if dvui.focus_group({dir = .Horizontal}) {
				for i in 1 ..< 5 do if i not_in ct.missing do small_button(wt, i)
			}
			small_button(wt, 5)
		}
	}
	shift := dvui.Mods{.Left_Shift}
	Case :: struct {
		missing:  bit_set[0 ..< 8],
		mods:     dvui.Mods,
		expected: int,
	}
	// Button 3 has focus.
	cases := [?]Case {
		{{3}, {}, 4},
		{{3}, shift, 2},
		{{3, 4}, {}, 5},
		{{1, 2, 3}, shift, 0},
		{{1, 2, 3, 4}, {}, 5},
		{{1, 2, 3, 4}, shift, 0},
	}
	for c in cases {
		ct.missing = {}
		settle(&ct, frame)
		mouse_click(&ct, ct.wds[3])
		settle(&ct, frame)
		testing.expect_value(t, ct.window.focused, ct.wds[3].id)
		ct.missing = c.missing
		settle(&ct, frame)
		index := key_focus(&ct, frame, .Tab, c.mods)
		testing.expectf(t, index == c.expected, "%v: %v", c, index)
	}

	// An empty group is skipped.
	ct.missing = {1, 2, 3, 4}
	dvui.window_add_mouse_leave(&ct.window)
	mouse_click(&ct, ct.wds[0])
	testing.expect_value(t, key_focus(&ct, frame, .Tab), 5)
	// The widget to which Tab would return is missing.
	ct.missing = {}
	settle(&ct, frame)
	mouse_click(&ct, ct.wds[3])
	testing.expect_value(t, key_focus(&ct, frame, .Tab), 5)
	ct.missing = {3}
	settle(&ct, frame)
	testing.expect_value(t, key_focus(&ct, frame, .Tab, shift), 1)
}

@(test)
test_focus_group_nested :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.focus_group({dir = .Vertical}) {
			small_button(wt, 0)
			if dvui.focus_group({dir = .Horizontal}) {
				small_button(wt, 1)
			}
			// Subwindows have their own order.
			if dvui.floating_widget({}, {rect = dvui.Rect{100, 0, 50, 100}}) {
				small_button(wt, 2)
				small_button(wt, 3)
				if dvui.focus_group({dir = .Vertical}) {
					small_button(wt, 4)
					small_button(wt, 5)
				}
			}
			if dvui.tab_index_group(0) {
				small_button(wt, 6)
			}
			small_button(wt, 7)
		}
	}
	settle(&wt, frame)
	testing.expect_value(t, key_focus(&wt, frame, .Tab), 0)
	testing.expect_value(t, key_focus(&wt, frame, .Down), 1)
	testing.expect_value(t, key_focus(&wt, frame, .Down), 7)
	testing.expect_value(t, key_focus(&wt, frame, .Tab), -1)

	mouse_click(&wt, wt.wds[2])
	settle(&wt, frame)
	testing.expect_value(t, key_focus(&wt, frame, .Tab), 3)
	testing.expect_value(t, key_focus(&wt, frame, .Tab), 4)
	testing.expect_value(t, key_focus(&wt, frame, .Down), 5)
	testing.expect_value(t, key_focus(&wt, frame, .Down), 5)
	testing.expect_value(t, key_focus(&wt, frame, .Tab), -1)
}

@(test)
test_focus_group_skipped :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		small_button(wt, 0)
		if dvui.focus_group({dir = .Vertical}, {tab_index = 0}) {
			small_button(wt, 1)
			small_button(wt, 2)
		}
		small_button(wt, 3)
	}
	settle(&wt, frame)
	testing.expect_value(t, key_focus(&wt, frame, .Tab), 0)
	testing.expect_value(t, key_focus(&wt, frame, .Tab), 3)
	// Arrows work after a click.
	mouse_click(&wt, wt.wds[1])
	testing.expect_value(t, key_focus(&wt, frame, .Down), 2)
}

@(test)
test_radio_group :: proc(t: ^testing.T) {
	Radio_Test :: struct {
		using wt: Widget_Test,
		chosen:   int,
		disabled: int,
	}
	rt := Radio_Test {
		chosen   = 2,
		disabled = -1,
	}
	widget_test_begin(&rt, t)
	frame :: proc(wt: ^Widget_Test) {
		rt := container_of(wt, Radio_Test, "wt")
		small_button(wt, 0)
		if dvui.radio_group() {
			for i in 1 ..< 5 {
				o := dvui.Options{id_extra = i, padding = dvui.Rect{}, data_out = &wt.wds[i]}
				if dvui.radio(rt.chosen == i, "", {disabled = rt.disabled == i}, o) {
					rt.chosen = i
					wt.count += 1
				}
			}
		}
	}
	settle(&rt, frame)
	testing.expect_value(t, key_focus(&rt, frame, .Tab), 0)
	// Tab goes to the chosen one and does not choose anything.
	testing.expect_value(t, key_focus(&rt, frame, .Tab), 2)
	testing.expect_value(t, rt.count, 0)
	testing.expect_value(t, key_focus(&rt, frame, .Down), 3)
	testing.expect_value(t, rt.chosen, 3)
	testing.expect_value(t, rt.count, 1)
	testing.expect_value(t, key_focus(&rt, frame, .Up), 2)
	testing.expect_value(t, rt.chosen, 2)
	testing.expect_value(t, rt.count, 2)

	// The disabled one is skipped and nothing happens after the last one.
	rt.disabled = 3
	settle(&rt, frame)
	testing.expect_value(t, key_focus(&rt, frame, .Down), 4)
	testing.expect_value(t, key_focus(&rt, frame, .Down), 4)
	testing.expect_value(t, rt.chosen, 4)
	testing.expect_value(t, rt.count, 3)

	// Only the last one is chosen when there are more keys in one frame.
	rt.disabled = -1
	settle(&rt, frame)
	press_key(&rt, .Up)
	testing.expect_value(t, key_focus(&rt, frame, .Up), 2)
	testing.expect_value(t, rt.chosen, 2)
	testing.expect_value(t, rt.count, 4)

	// Tab after the arrow in the same frame.
	press_key(&rt, .Down)
	testing.expect_value(t, key_focus(&rt, frame, .Tab), -1)
	testing.expect_value(t, rt.chosen, 3)
	// The application chose another one.
	rt.chosen = 1
	settle(&rt, frame)
	testing.expect_value(t, key_focus(&rt, frame, .Tab, {.Left_Shift}), 1)

	// When nothing is chosen, Tab goes to the last one with focus.
	rt.chosen = 0
	settle(&rt, frame)
	testing.expect_value(t, key_focus(&rt, frame, .Tab), -1)
	testing.expect_value(t, key_focus(&rt, frame, .Tab, {.Left_Shift}), 1)
	testing.expect_value(t, rt.chosen, 0)
	testing.expect_value(t, key_focus(&rt, frame, .Space), 1)
	testing.expect_value(t, rt.chosen, 1)
}

@(test)
test_tab_index_group_errors :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors: int
	context.logger = count_errors(&errors)
	settle(&wt, proc(wt: ^Widget_Test) {
		if wt.count == 0 do dvui.tab_index_group_end()
		wt.count += 1
		// Forgetting the end does not affect widgets after the outer group.
		if dvui.focus_group() do dvui.tab_index_group_begin()
		testing.expect_value(wt.t, wt.window.tab_group, -1)
	})
	testing.expect_value(t, errors, 1)
}
