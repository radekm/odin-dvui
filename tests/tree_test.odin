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
	children: [dynamic]^Node,
	outer:    ^Node,
	expanded: bool, // What the test expects.
	disabled: bool,
	own:      bool, // Expanding is held in the application.
	value:    bool,
	wd:       dvui.Widget_Data, // Zero when the row was not made.
	clicked:  int,
}

@(private = "file")
Tree_Test :: struct {
	using wt: Widget_Test,
	root:     Node,
	nodes:    [dynamic]^Node, // Index is the number. Nil means a removed one.
	settings: dvui.Tree_Init,
	before:   dvui.Widget_Data,
	after:    dvui.Widget_Data,
	tree_wd:  dvui.Widget_Data,
}

@(private = "file")
tree_test_begin :: proc(tt: ^Tree_Test, t: ^testing.T) {
	widget_test_init(tt, t)
	tt.backend.pixel_size, tt.backend.window_size = {300, 3000}, {300, 3000}
	tt.nodes = make([dynamic]^Node, context.temp_allocator)
	append(&tt.nodes, &tt.root)
	tt.root.children = make([dynamic]^Node, context.temp_allocator)
	tt.root.expanded = true
}

@(private = "file")
add_node :: proc(tt: ^Tree_Test, outer: ^Node, branch: bool) -> ^Node {
	n := new(Node, context.temp_allocator)
	n^ = {
		number   = len(tt.nodes),
		branch   = branch,
		outer    = outer,
		children = make([dynamic]^Node, context.temp_allocator),
	}
	append(&tt.nodes, n)
	append(&outer.children, n)
	return n
}

@(private = "file")
tree_frame :: proc(wt: ^Widget_Test) {
	rows :: proc(tt: ^Tree_Test, outer: ^Node) {
		for n in outer.children {
			opts := dvui.Options{id_extra = n.number, data_out = &n.wd}
			if !n.branch {
				if dvui.tree_leaf("Leaf", {disabled = n.disabled}, opts) do n.clicked += 1
			} else if dvui.tree_branch("Branch", {expanded = &n.value if n.own else nil, disabled = n.disabled}, opts) {
				rows(tt, n)
			}
		}
	}
	tt := container_of(wt, Tree_Test, "wt")
	for n in tt.nodes do if n != nil do n.wd = {}
	if dvui.box() {
		dvui.button("Before", opts = {data_out = &tt.before})
		if !tt.hidden {
			if dvui.tree(tt.settings, {data_out = &tt.tree_wd}) do rows(tt, &tt.root)
		}
		dvui.button("After", opts = {data_out = &tt.after})
	}
}

// Waits also for the end of animations.
@(private = "file")
tree_settle :: proc(tt: ^Tree_Test, loc := #caller_location) {
	for _ in 0 ..< 20 {
		tt.backend.now += 40 * time.Millisecond
		if !run_frame(tt, tree_frame) do return
	}
	testing.fail_now(tt.t, "Frames do not settle", loc)
}

@(private = "file")
tree_key :: proc(tt: ^Tree_Test, key: dvui.Key, mods: dvui.Mods = {}, loc := #caller_location) {
	press_key(tt, key, mods)
	tree_settle(tt, loc)
}

@(private = "file")
tree_click :: proc(tt: ^Tree_Test, n: ^Node, loc := #caller_location) {
	mouse_click(tt, n.wd)
	tree_settle(tt, loc)
}

// Rows which should be shown, from the top.
@(private = "file")
expected_rows :: proc(outer: ^Node, rows: ^[dynamic]^Node) {
	for n in outer.children {
		append(rows, n)
		if n.branch && n.expanded do expected_rows(n, rows)
	}
}

@(private = "file")
expect_tree :: proc(tt: ^Tree_Test, focused: ^Node, loc := #caller_location) {
	rows := make([dynamic]^Node, context.temp_allocator)
	expected_rows(&tt.root, &rows)
	bottom := tt.tree_wd.rect_scale.r.y
	for n in tt.nodes[1:] {
		if n == nil do continue
		testing.expectf(
			tt.t,
			(n.wd.id != 0) == slice.contains(rows[:], n),
			"Row %v is shown: %v",
			n.number,
			n.wd.id != 0,
			loc = loc,
		)
	}
	for n in rows {
		r := n.wd.rect_scale.r
		testing.expect_value(tt.t, r.y, bottom, loc)
		testing.expect(tt.t, r.h > 10, loc = loc)
		bottom = r.y + r.h
		x := tt.tree_wd.rect_scale.r.x
		for outer := n.outer; outer != &tt.root; outer = outer.outer do x += 10
		testing.expect_value(tt.t, r.x, x, loc)
		testing.expect_value(tt.t, r.x + r.w, tt.tree_wd.rect_scale.r.x + tt.tree_wd.rect_scale.r.w, loc)
	}
	testing.expect_value(tt.t, tt.after.rect_scale.r.y, bottom, loc)
	actual := 0
	for n in rows do if n.wd.id == tt.window.focused do actual = n.number
	testing.expect_value(tt.t, actual, focused.number if focused != nil else 0, loc)
}

@(test)
test_tree_mouse :: proc(t: ^testing.T) {
	tt: Tree_Test
	tree_test_begin(&tt, t)
	defer widget_test_end(&tt, t, 1)
	a := add_node(&tt, &tt.root, true)
	b := add_node(&tt, a, true)
	leaf := add_node(&tt, b, false)
	last := add_node(&tt, &tt.root, false)
	tree_settle(&tt)
	expect_tree(&tt, nil)

	tree_click(&tt, a)
	a.expanded = true
	expect_tree(&tt, a)
	tree_click(&tt, b)
	b.expanded = true
	expect_tree(&tt, b)
	tree_click(&tt, leaf)
	expect_tree(&tt, leaf)
	testing.expect_value(t, leaf.clicked, 1)
	tree_click(&tt, last)
	testing.expect_value(t, last.clicked, 1)

	// The inner branch stays expanded inside of the collapsed one for any time.
	tree_click(&tt, a)
	a.expanded = false
	expect_tree(&tt, a)
	for _ in 0 ..< 5 do _ = run_frame(&tt, tree_frame)
	tree_click(&tt, a)
	a.expanded = true
	expect_tree(&tt, a)

	// Hiding the whole tree forgets it.
	tt.hidden = true
	tree_settle(&tt)
	tree_settle(&tt)
	tt.hidden = false
	tree_settle(&tt)
	a.expanded, b.expanded = false, false
	expect_tree(&tt, nil)

	// Disabled rows ignore everything.
	a.disabled, last.disabled = true, true
	tree_settle(&tt)
	tree_click(&tt, a)
	tree_click(&tt, last)
	expect_tree(&tt, nil)
	testing.expect_value(t, last.clicked, 1)
}

@(test)
test_tree_keyboard :: proc(t: ^testing.T) {
	tt: Tree_Test
	tree_test_begin(&tt, t)
	defer widget_test_end(&tt, t, 1)
	first := add_node(&tt, &tt.root, false)
	a := add_node(&tt, &tt.root, true)
	disabled := add_node(&tt, a, true)
	b := add_node(&tt, a, true)
	leaf := add_node(&tt, b, false)
	empty := add_node(&tt, &tt.root, true)
	disabled.disabled = true
	tree_settle(&tt)

	// The whole tree is one stop for Tab.
	tree_key(&tt, .Tab)
	tree_key(&tt, .Tab)
	expect_tree(&tt, first)
	tree_key(&tt, .Right)
	tree_key(&tt, .Left)
	expect_tree(&tt, first)
	tree_key(&tt, .Down)
	expect_tree(&tt, a)
	tree_key(&tt, .Right, {.Left_Control})
	expect_tree(&tt, a)
	tree_key(&tt, .Right)
	a.expanded = true
	expect_tree(&tt, a)
	// The disabled row is skipped.
	tree_key(&tt, .Right)
	expect_tree(&tt, b)
	tree_key(&tt, .Enter)
	b.expanded = true
	expect_tree(&tt, b)
	tree_key(&tt, .Right)
	expect_tree(&tt, leaf)
	tree_key(&tt, .Space)
	testing.expect_value(t, leaf.clicked, 1)
	tree_key(&tt, .Tab)
	testing.expect_value(t, tt.window.focused, tt.after.id)
	tree_key(&tt, .Tab, {.Left_Shift})
	expect_tree(&tt, leaf)
	tree_key(&tt, .Left)
	expect_tree(&tt, b)
	tree_key(&tt, .Left)
	b.expanded = false
	expect_tree(&tt, b)
	tree_key(&tt, .Left)
	expect_tree(&tt, a)
	tree_key(&tt, .Left)
	a.expanded = false
	tree_key(&tt, .Left)
	expect_tree(&tt, first)

	// There is nowhere to go in an empty branch.
	tree_click(&tt, empty)
	empty.expanded = true
	tree_key(&tt, .Right)
	expect_tree(&tt, empty)

	// The branch around can be disabled too.
	a.own, a.value, a.expanded, a.disabled = true, true, true, true
	tree_settle(&tt)
	tree_click(&tt, b)
	b.expanded = true
	tree_key(&tt, .Left)
	b.expanded = false
	tree_key(&tt, .Left)
	expect_tree(&tt, first)
}

@(test)
test_tree_own_variable :: proc(t: ^testing.T) {
	tt: Tree_Test
	tree_test_begin(&tt, t)
	defer widget_test_end(&tt, t, 1)
	a := add_node(&tt, &tt.root, true)
	b := add_node(&tt, a, true)
	leaf := add_node(&tt, b, false)
	a.own, a.value, a.expanded = true, true, true
	b.own, b.value, b.expanded = true, true, true
	tree_settle(&tt)
	expect_tree(&tt, nil)
	tree_click(&tt, b)
	testing.expect_value(t, b.value, false)
	tree_click(&tt, b)
	tree_click(&tt, leaf)
	// Focus does not disappear with the leaf.
	a.value, a.expanded = false, false
	tree_settle(&tt)
	expect_tree(&tt, a)
	// Focus outside of the branch stays.
	mouse_click(&tt, tt.after)
	tree_settle(&tt)
	a.value, a.expanded = true, true
	tree_settle(&tt)
	a.value, a.expanded = false, false
	tree_settle(&tt)
	testing.expect_value(t, tt.window.focused, tt.after.id)
}

@(test)
test_tree_animation :: proc(t: ^testing.T) {
	tt: Tree_Test
	tree_test_begin(&tt, t)
	defer widget_test_end(&tt, t, 1)
	a := add_node(&tt, &tt.root, true)
	b := add_node(&tt, a, true)
	add_node(&tt, b, false)
	a.own, a.value = true, true
	b.own, b.value = true, true
	tt.settings.duration = 200 * time.Millisecond
	// Branches which are expanded from the beginning are not animated.
	for _ in 0 ..< 10 do if !run_frame(&tt, tree_frame) do break
	testing.expect_value(t, len(tt.window.animations), 0)
	top := a.wd.rect_scale.r.y + a.wd.rect_scale.r.h
	height := tt.after.rect_scale.r.y - top

	frame_at :: proc(tt: ^Tree_Test, step: time.Duration, top: f32) -> f32 {
		tt.backend.now += step
		// The first frame changes sizes and the second one uses them.
		_ = run_frame(tt, tree_frame)
		_ = run_frame(tt, tree_frame)
		return tt.after.rect_scale.r.y - top
	}
	near :: proc(t: ^testing.T, actual, expected: f32, loc := #caller_location) {
		testing.expectf(t, abs(actual - expected) < 0.01, "%v instead of %v", actual, expected, loc = loc)
	}
	// Collapsing takes a half of the time.
	a.value = false
	near(t, frame_at(&tt, 0, top), height)
	near(t, frame_at(&tt, 50 * time.Millisecond, top), height * 0.25)
	// Expanding continues from the current height.
	a.value = true
	near(t, frame_at(&tt, 0, top), height * 0.25)
	near(t, frame_at(&tt, 100 * time.Millisecond, top), height * (0.25 + 0.75 * 0.75))
	near(t, frame_at(&tt, 100 * time.Millisecond, top), height)
	a.value = false
	_ = frame_at(&tt, 0, top)
	// Time of frames always increases, so the end is a bit later.
	near(t, frame_at(&tt, 101 * time.Millisecond, top), 0)
	testing.expect_value(t, b.wd.id, 0)

	// Expanding right after the last frame of collapsing starts from zero.
	a.value = true
	tree_settle(&tt)
	a.value = false
	_ = run_frame(&tt, tree_frame)
	tt.backend.now += 101 * time.Millisecond
	_ = run_frame(&tt, tree_frame)
	testing.expect(t, b.wd.id != 0)
	a.value = true
	near(t, frame_at(&tt, 0, top), 0)
	near(t, frame_at(&tt, 100 * time.Millisecond, top), height * 0.75)

	// The inner branch is not animated together with the outer one.
	tree_settle(&tt)
	a.value = false
	tree_settle(&tt)
	b.value = false
	a.value = true
	_ = run_frame(&tt, tree_frame)
	testing.expect_value(t, len(tt.window.animations), 1)
}

@(test)
test_tree_forgets_removed_branches :: proc(t: ^testing.T) {
	tt: Tree_Test
	tree_test_begin(&tt, t)
	defer widget_test_end(&tt, t, 1)
	a := add_node(&tt, &tt.root, true)
	tree_settle(&tt)
	tree_click(&tt, a)
	tree_settle(&tt)
	count, ids := len(tt.window.data.values), len(tt.window.ids.states)
	for _ in 0 ..< 5 {
		b := add_node(&tt, a, true)
		c := add_node(&tt, b, true)
		add_node(&tt, c, true)
		tree_settle(&tt)
		tree_click(&tt, b)
		tree_click(&tt, c)
		tree_click(&tt, b)
		clear(&a.children)
		tt.nodes[b.number], tt.nodes[c.number], tt.nodes[c.number + 1] = nil, nil, nil
		tree_settle(&tt)
		tree_click(&tt, a)
		tree_click(&tt, a)
		for _ in 0 ..< 3 do _ = run_frame(&tt, tree_frame)
	}
	testing.expect_value(t, len(tt.window.data.values), count)
	testing.expect_value(t, len(tt.window.ids.states), ids)
}

@(test)
test_tree_widgets_in_rows :: proc(t: ^testing.T) {
	Rows_Test :: struct {
		using wt:        Widget_Test,
		checked, inside: bool,
		clicked, leaf:   int,
		no_content:      bool,
	}
	rt: Rows_Test
	widget_test_begin(&rt, t)
	frame :: proc(wt: ^Widget_Test) {
		rt := container_of(wt, Rows_Test, "wt")
		rt.inside = false
		if dvui.tree() {
			b := dvui.tree_branch_begin({default_expanded = true}, {data_out = &wt.wds[0]})
			dvui.checkbox(&rt.checked, "", opts = {data_out = &wt.wds[1]})
			// The application does not have to ask for the content.
			if !rt.no_content && dvui.tree_branch_content(b, {margin = dvui.Rect{x = 30}}) {
				rt.inside = true
				row := dvui.tree_leaf_begin(opts = {data_out = &wt.wds[2]})
				if dvui.button("Button", opts = {data_out = &wt.wds[3]}) do wt.count += 1
				if dvui.tree_leaf_end(row) do rt.leaf += 1
			}
			dvui.tree_branch_end(b)
			if b.clicked do rt.clicked += 1
		}
	}
	rows_settle :: proc(rt: ^Rows_Test, frame: proc(wt: ^Widget_Test)) {
		for _ in 0 ..< 5 {
			rt.backend.now += 40 * time.Millisecond
			_ = run_frame(rt, frame)
		}
	}
	rows_settle(&rt, frame)
	testing.expect_value(t, rt.wds[2].rect_scale.r.x, 30)
	mouse_click(&rt, rt.wds[1])
	rows_settle(&rt, frame)
	mouse_click(&rt, rt.wds[3])
	rows_settle(&rt, frame)
	testing.expect(t, rt.checked && rt.inside)
	testing.expect_value(t, rt.count, 1)
	testing.expect_value(t, rt.clicked + rt.leaf, 0)

	left :: proc(wd: dvui.Widget_Data) -> dvui.Point_Physical {
		return {wd.rect_scale.r.x + 3, wd.rect_scale.r.y + wd.rect_scale.r.h / 2}
	}
	for i in ([?]int{2, 0}) {
		dvui.window_add_mouse_button(&rt.window, .Left, .Press, left(rt.wds[i]))
		dvui.window_add_mouse_button(&rt.window, .Left, .Release, left(rt.wds[i]))
		rows_settle(&rt, frame)
	}
	testing.expect_value(t, rt.leaf, 1)
	testing.expect_value(t, rt.clicked, 1)
	testing.expect(t, !rt.inside)
	rt.no_content = true
	press_key(&rt, .Enter)
	rows_settle(&rt, frame)
	testing.expect_value(t, rt.clicked, 2)
	rt.no_content = false
	rows_settle(&rt, frame)
	testing.expect(t, rt.inside)
}

@(test)
test_tree_look :: proc(t: ^testing.T) {
	Look_Test :: struct {
		using wt: Widget_Test,
		settings: dvui.Tree_Init,
		no_arrow: bool,
		selected: bool,
		content:  [2]dvui.Widget_Data,
		arrow:    [2]dvui.Widget_Data,
	}
	lt: Look_Test
	widget_test_begin(&lt, t)
	frame :: proc(wt: ^Widget_Test) {
		ICON :: #load("../examples/icons/check.tvg")
		lt := container_of(wt, Look_Test, "wt")
		if dvui.tree(lt.settings, {expand = .Horizontal}) {
			b := dvui.tree_branch_begin({no_arrow = lt.no_arrow, icon = ICON}, {data_out = &wt.wds[0]})
			dvui.label("Branch", opts = {data_out = &lt.content[0]})
			lt.arrow[0] = b.row.arrow
			dvui.tree_branch_end(b)
			row := dvui.tree_leaf_begin({icon = ICON, selected = lt.selected}, {data_out = &wt.wds[1]})
			dvui.label("Leaf", opts = {data_out = &lt.content[1]})
			lt.arrow[1] = row.arrow
			dvui.tree_leaf_end(row)
		}
	}
	vertex_count :: proc(lt: ^Look_Test) -> (count: int) {
		for call in lt.backend.draw_calls do count += len(call.vertices)
		return
	}
	settle(&lt, frame)
	size := lt.arrow[0].rect_scale.r.h
	// Content of leaves is aligned with branches. The row has padding 4 and the icon has a margin 6.
	for i in 0 ..< 2 {
		testing.expect_value(t, lt.arrow[i].rect_scale.r.x, 4)
		testing.expect_value(t, lt.content[i].rect_scale.r.x, 4 + 2 * size + 6)
	}
	// The background is visible only under the mouse or when the row is selected.
	plain := vertex_count(&lt)
	dvui.window_add_mouse_motion(&lt.window, dvui.rect_center(lt.wds[1].rect_scale.r))
	settle(&lt, frame)
	testing.expect(t, vertex_count(&lt) > plain)
	dvui.window_add_mouse_motion(&lt.window, {100, 95})
	settle(&lt, frame)
	testing.expect_value(t, vertex_count(&lt), plain)
	lt.selected = true
	settle(&lt, frame)
	testing.expect(t, vertex_count(&lt) > plain)
	lt.selected = false
	// The space for a missing arrow stays.
	lt.no_arrow = true
	settle(&lt, frame)
	testing.expect(t, vertex_count(&lt) < plain)
	testing.expect_value(t, lt.content[0].rect_scale.r.x, 4 + 2 * size + 6)

	lt.no_arrow = false
	lt.settings.buttons = true
	settle(&lt, frame)
	testing.expect(t, vertex_count(&lt) > plain)
	// The row has margin 1 and padding 6.
	testing.expect_value(t, lt.arrow[0].rect_scale.r.x + lt.arrow[0].rect_scale.r.w, 200 - 7)
	testing.expect_value(t, lt.arrow[1].id, 0)
	for i in 0 ..< 2 do testing.expect_value(t, lt.content[i].rect_scale.r.x, 7 + size + 6)
}

@(test)
test_tree_row_outside_of_tree :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors: int
	context.logger = count_errors(&errors)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.box() {
			if dvui.tree_branch("Branch", {default_expanded = true}) {
				if dvui.tree_leaf("Leaf", opts = {data_out = &wt.wds[0]}) do wt.count += 1
			}
		}
	}
	settle(&wt, frame)
	testing.expect(t, errors > 0)
	previous := errors
	mouse_click(&wt, wt.wds[0])
	press_key(&wt, .Left)
	settle(&wt, frame)
	testing.expect_value(t, errors, previous)
	testing.expect_value(t, wt.count, 1)
}

// Compares random clicks, keys and changes of the tree with a simple model.
@(test)
test_tree_random :: proc(t: ^testing.T) {
	for _ in 0 ..< #config(TREE_TESTS, 40) {
		tt: Tree_Test
		tree_test_begin(&tt, t)
		defer widget_test_end(&tt, t, 1)
		for _ in 0 ..< 12 {
			outer := rand.choice(tt.nodes[:])
			if outer != &tt.root && !outer.branch do outer = &tt.root
			n := add_node(&tt, outer, rand.int_max(3) > 0)
			n.disabled = rand.int_max(6) == 0
			n.own = rand.int_max(3) == 0
		}
		tree_settle(&tt)
		focused: ^Node
		for _ in 0 ..< 40 {
			rows := make([dynamic]^Node, context.temp_allocator)
			expected_rows(&tt.root, &rows)
			enabled := make([dynamic]^Node, context.temp_allocator)
			for n in rows do if !n.disabled do append(&enabled, n)
			index, _ := slice.linear_search(enabled[:], focused)
			action := rand.int_max(10)
			switch action {
			case 0, 1, 2:
				if len(rows) == 0 do break
				n := rand.choice(rows[:])
				tree_click(&tt, n)
				if n.disabled {
					// Clicking on nothing removes focus.
					focused = nil
				} else {
					focused = n
					if n.branch do n.expanded = !n.expanded
				}
			case 3, 4:
				if focused == nil do break
				tree_key(&tt, .Down if action == 3 else .Up)
				focused = enabled[clamp(index + (1 if action == 3 else -1), 0, len(enabled) - 1)]
			case 5:
				if focused == nil do break
				tree_key(&tt, .Right)
				if !focused.branch do break
				if !focused.expanded {
					focused.expanded = true
				} else if index + 1 < len(enabled) {
					for outer := enabled[index + 1].outer; outer != nil; outer = outer.outer {
						if outer != focused do continue
						focused = enabled[index + 1]
						break
					}
				}
			case 6:
				if focused == nil do break
				tree_key(&tt, .Left)
				if focused.branch && focused.expanded {
					focused.expanded = false
					break
				}
				outer := focused.outer
				for outer.disabled do outer = outer.outer
				focused = outer if outer != &tt.root else enabled[0]
			case 7:
				// The application changes its variable.
				n := rand.choice(tt.nodes[1:])
				if n == nil || !n.own || !n.branch do break
				n.value = !n.value
				n.expanded = n.value
				tree_settle(&tt)
				if n.expanded || focused == nil || n.disabled do break
				for outer := focused.outer; outer != nil; outer = outer.outer {
					if outer == n && slice.contains(rows[:], n) do focused = n
				}
				// It is hidden and nothing else got focus.
				rows = make([dynamic]^Node, context.temp_allocator)
				expected_rows(&tt.root, &rows)
				if !slice.contains(rows[:], focused) do focused = nil
			case 8:
				if len(tt.nodes) > 40 do break
				outer := rand.choice(tt.nodes[:])
				if outer == nil || (outer != &tt.root && !outer.branch) do break
				add_node(&tt, outer, rand.int_max(3) > 0)
				tree_settle(&tt)
			case 9:
				n := rand.choice(tt.nodes[1:])
				if n == nil || n == focused do break
				contains_focus := false
				for outer := focused; outer != nil; outer = outer.outer do contains_focus ||= outer == n
				if contains_focus do break
				remove :: proc(tt: ^Tree_Test, n: ^Node) {
					for child in n.children do remove(tt, child)
					tt.nodes[n.number] = nil
				}
				remove(&tt, n)
				i, _ := slice.linear_search(n.outer.children[:], n)
				ordered_remove(&n.outer.children, i)
				tree_settle(&tt)
			}
			// A disabled branch can lose the focused row.
			if focused != nil && focused.wd.id == 0 do focused = nil
			expect_tree(&tt, focused)
			if testing.failed(t) {
				testing.expect_value(t, action, -1)
				return
			}
		}
	}
}
