package tests

import "../dvui"
import "core:math/rand"
import "core:testing"

@(private = "file")
Child :: struct {
	size:   dvui.Size,
	expand: dvui.Expand,
	g:      dvui.Gravity,
	span:   Maybe(int),
}

@(private = "file")
Layout_Test :: struct {
	using wt: Widget_Test,
	cols:     int,
	size:     Maybe(dvui.Size), // Of the content. Nil means the minimal size.
	children: []Child,
	made:     [32]dvui.Widget_Data,
	layout:   dvui.Widget_Data,
}

@(private = "file")
layout_frame :: proc(wt: ^Widget_Test) {
	lt := container_of(wt, Layout_Test, "wt")
	opts := dvui.Options {
		padding  = dvui.rect_all(5),
		data_out = &lt.layout,
	}
	if size, ok := lt.size.?; ok do opts.rect = dvui.Rect{0, 0, size.w + 10, size.h + 10}
	if dvui.grid_layout({cols = lt.cols}, opts) {
		for child, i in lt.children {
			if span, ok := child.span.?; ok do dvui.grid_layout_span(span)
			o := dvui.Options {
				id_extra         = i,
				min_size_content = child.size,
				expand           = child.expand,
				gravity_x        = child.g.x,
				gravity_y        = child.g.y,
				data_out         = &lt.made[i],
			}
			dvui.spacer(o)
		}
	}
}

@(private = "file")
expect_rects :: proc(lt: ^Layout_Test, rects: ..dvui.Rect, loc := #caller_location) {
	settle(lt, layout_frame, loc)
	for r, i in rects {
		testing.expectf(lt.t, lt.made[i].rect == r, "Child %v: %v instead of %v", i, lt.made[i].rect, r, loc = loc)
	}
}

@(private = "file")
layout_min_size :: proc(lt: ^Layout_Test) -> dvui.Size {
	return lt.window.ids.states[lt.layout.id].min_size.? or_else {}
}

@(test)
test_grid_layout_cells :: proc(t: ^testing.T) {
	lt: Layout_Test
	widget_test_begin(&lt, t)
	lt.cols = 2
	lt.children = {
		{size = {30, 10}, g = {1, 0.5}},
		{size = {40, 20}},
		{size = {50, 10}},
		{},
		{size = {10, 5}, expand = .Vertical},
		{size = {20, 8}, g = {0.5, 1}},
	}
	expect_rects(
		&lt,
		{20, 5, 30, 10},
		{50, 0, 40, 20},
		{0, 20, 50, 10},
		{50, 20, 0, 0},
		{0, 30, 10, 8},
		{60, 30, 20, 8},
	)
	testing.expect_value(t, layout_min_size(&lt), dvui.Size{100, 48})
	testing.expect_value(t, lt.made[1].rect_scale.r, dvui.Rect_Physical{55, 5, 40, 20})

	// All in one column.
	lt.cols = 0
	expect_rects(&lt, {20, 0, 30, 10}, {0, 10, 40, 20}, {0, 30, 50, 10}, {0, 40, 0, 0}, {0, 40, 10, 5}, {15, 45, 20, 8})

	// Removed children make the layout smaller again.
	lt.cols = 3
	lt.children = lt.children[:2]
	expect_rects(&lt, {0, 5, 30, 10}, {30, 0, 40, 20})
	testing.expect_value(t, layout_min_size(&lt), dvui.Size{80, 30})
	lt.children = {}
	settle(&lt, layout_frame)
	testing.expect_value(t, layout_min_size(&lt), dvui.Size{10, 10})
}

@(test)
test_grid_layout_expand :: proc(t: ^testing.T) {
	lt: Layout_Test
	widget_test_begin(&lt, t)
	lt.cols = 3
	lt.children = {
		{size = {20, 10}},
		{size = {10, 10}, expand = .Horizontal},
		{size = {30, 10}, expand = .Horizontal},
		{size = {5, 20}, g = {1, 1}},
		{size = {5, 10}, expand = .Both},
	}
	// The remaining 40 are divided 1:3 and 30 go to the second row.
	lt.size = dvui.Size{100, 60}
	expect_rects(&lt, {0, 0, 20, 10}, {20, 0, 20, 10}, {40, 0, 60, 10}, {15, 40, 5, 20}, {20, 10, 20, 50})
	testing.expect_value(t, layout_min_size(&lt), dvui.Size{70, 40})

	// Expanded columns and rows get smaller first.
	lt.size = dvui.Size{40, 20}
	expect_rects(&lt, {0, 0, 20, 10}, {20, 0, 5, 10}, {25, 0, 15, 10}, {15, 10, 5, 10}, {20, 10, 5, 10})
	lt.size = dvui.Size{10, 5}
	expect_rects(&lt, {0, 0, 10, 5}, {10, 0, 0, 5}, {10, 0, 0, 5}, {5, 5, 5, 0}, {10, 5, 0, 0})

	// Empty columns share the space equally.
	lt.children = {{expand = .Horizontal}, {size = {20, 10}}, {expand = .Horizontal}}
	lt.size = dvui.Size{100, 10}
	expect_rects(&lt, {0, 0, 40, 0}, {40, 0, 20, 10}, {60, 0, 40, 0})

	// Without expanded ones the space stays at the end. Too narrow columns keep their ratio.
	lt.children = {{size = {20, 10}}, {size = {40, 10}}, {size = {20, 10}}, {size = {20, 10}}}
	lt.size = dvui.Size{100, 100}
	expect_rects(&lt, {0, 0, 20, 10}, {20, 0, 40, 10}, {60, 0, 20, 10}, {0, 10, 20, 10})
	lt.size = dvui.Size{40, 15}
	expect_rects(&lt, {0, 0, 10, 10}, {10, 0, 20, 10}, {30, 0, 10, 10}, {0, 10, 10, 5})
}

@(test)
test_grid_layout_span :: proc(t: ^testing.T) {
	lt: Layout_Test
	widget_test_begin(&lt, t)
	lt.cols = 3
	lt.children = {
		{size = {10, 10}, span = 0, expand = .Horizontal},
		{size = {20, 10}},
		{size = {30, 10}, span = 0, g = {1, 0}},
		{size = {30, 10}},
		{size = {10, 10}},
		{size = {10, 10}, span = 2}, // Does not fit, so it is in a new row.
		{size = {15, 10}},
		{size = {10, 10}, span = 100},
	}
	// The third child needs 30 in columns of 10 and 15.
	expect_rects(
		&lt,
		{0, 0, 60, 10},
		{0, 10, 20, 10},
		{30, 10, 30, 10},
		{0, 20, 30, 10},
		{30, 20, 10, 10},
		{0, 30, 10, 10},
		{40, 30, 15, 10},
		{0, 40, 10, 10},
	)
	testing.expect_value(t, layout_min_size(&lt), dvui.Size{70, 60})

	// The space needed by a wide child is added to the expanded column. When it is not available, other columns stay.
	lt.cols = 2
	lt.children = {
		{size = {10, 10}, expand = .Horizontal},
		{size = {20, 10}},
		{size = {90, 10}, span = 2},
		{size = {50, 10}, span = 0},
	}
	expect_rects(&lt, {0, 0, 70, 10}, {70, 0, 20, 10}, {0, 10, 90, 10}, {0, 20, 50, 10})
	lt.size = dvui.Size{40, 30}
	expect_rects(&lt, {0, 0, 20, 10}, {20, 0, 20, 10}, {0, 10, 40, 10}, {0, 20, 40, 10})
	testing.expect_value(t, layout_min_size(&lt), dvui.Size{100, 40})

	// The same when the wide child is not in the expanded column.
	lt.cols = 3
	lt.children = {
		{size = {10, 10}, expand = .Horizontal},
		{size = {20, 10}},
		{size = {20, 10}},
		{},
		{size = {60, 10}, span = 2},
	}
	lt.size = dvui.Size{65, 20}
	expect_rects(&lt, {0, 0, 5, 10}, {5, 0, 20, 10}, {25, 0, 20, 10}, {0, 10, 0, 0}, {5, 10, 60, 10})
	lt.size = dvui.Size{50, 20}
	expect_rects(&lt, {0, 0, 0, 10}, {0, 0, 20, 10}, {20, 0, 20, 10}, {0, 10, 0, 0}, {0, 10, 50, 10})
}

// Broken lines change the height of the row, so also places of the following ones.
@(test)
test_grid_layout_text :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.grid_layout({cols = 2}, {expand = .Horizontal}) {
			dvui.label("Name", opts = {data_out = &wt.wds[0]})
			if dvui.virtual_parent() {
				// Children of widgets without layout are cells too.
				if dvui.text_layout({}, {expand = .Horizontal, data_out = &wt.wds[1]}) {
					dvui.text_add("This text is too long for the window, so it is broken into more lines.")
				}
				dvui.grid_layout_span()
			}
			dvui.label("Below", opts = {data_out = &wt.wds[2]})
		}
	}
	settle(&wt, frame)
	label, text, below := wt.wds[0].rect, wt.wds[1].rect, wt.wds[2].rect
	testing.expect_value(t, label.x, 0)
	testing.expect_value(t, text.x, label.w)
	testing.expect(t, abs(text.x + text.w - 200) < 0.01)
	testing.expect(t, text.h > 2 * label.h)
	testing.expect_value(t, below.x, 0)
	testing.expect_value(t, below.y, text.h)
}

@(test)
test_grid_layout_wrong_span :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors: int
	context.logger = count_errors(&errors)
	run_frame(&wt, proc(wt: ^Widget_Test) {
		if dvui.grid_layout({cols = 2}) {
			if dvui.box() do dvui.grid_layout_span()
		}
	})
	testing.expect(t, errors > 0)
}

@(test)
test_grid_layout_random :: proc(t: ^testing.T) {
	SCENARIOS :: #config(GRID_LAYOUT_SCENARIOS, 200)
	lt: Layout_Test
	widget_test_begin(&lt, t)
	lt.backend.pixel_size, lt.backend.window_size = {1000, 1000}, {1000, 1000}
	children: [32]Child
	for _ in 0 ..< SCENARIOS {
		lt.cols = rand.int_range(1, 6)
		lt.children = children[:rand.int_range(0, len(children) + 1)]
		for &c in lt.children {
			c = {
				// Rounding errors of sizes close to zero are multiplied by .Ratio.
				size   = {rand.float32_range(1, 40), rand.float32_range(1, 20)},
				expand = rand.choice_enum(dvui.Expand),
				g      = {rand.float32(), rand.float32()},
			}
			if rand.int_max(4) == 0 do c.span = rand.int_range(0, 7)
		}
		lt.size = nil
		if rand.int_max(3) > 0 do lt.size = dvui.Size{rand.float32_range(1, 300), rand.float32_range(1, 300)}
		settle(&lt, layout_frame)

		size := lt.size.? or_else dvui.Size{layout_min_size(&lt).w - 10, layout_min_size(&lt).h - 10}
		enough := lt.size == nil || (size.w + 10 >= layout_min_size(&lt).w && size.h + 10 >= layout_min_size(&lt).h)
		for c, i in lt.children {
			r := lt.made[i].rect
			inside := r.x >= -0.02 && r.y >= -0.02 && r.x + r.w <= size.w + 0.02 && r.y + r.h <= size.h + 0.02
			testing.expectf(t, inside, "%v is not in %v", r, size)
			if enough {
				testing.expectf(t, r.w >= c.size.w - 0.02 && r.h >= c.size.h - 0.02, "%v is smaller than %v", r, c.size)
			}
			for other in lt.made[:i] {
				o := dvui.rect_intersect(r, other.rect)
				testing.expectf(t, o.w <= 0.02 || o.h <= 0.02, "%v and %v overlap", r, other.rect)
			}
		}
	}
}
