package tests

import "../dvui"
import "core:math"
import "core:math/rand"
import "core:slice"
import "core:testing"

@(private = "file")
Grid_Test :: struct {
	using wt:    Widget_Test,
	grid:        dvui.Grid_Init,
	opts:        dvui.Options,
	rows:        int, // How many of them exist.
	headers:     int,
	all:         bool, // Make also cells which are not visible.
	by_columns:  bool, // Order in which cells are made.
	auto_size:   Maybe(dvui.Grid_Auto_Size), // For one frame.
	header_size: dvui.Size,
	expand:      [30]bool,
	fixed:       [30]bool,
	widths:      [30]f32,
	heights:     map[int]f32, // For all cells in a row. The default is 20.
	made:        [2]int, // Rows in the last frame.
	made_cols:   [2]int,
	cells:       map[[2]int]dvui.Widget_Data, // From the last frame, by the column and row.
	header_wds:  [30]dvui.Widget_Data,
	grid_wd:     dvui.Widget_Data,
}

@(private = "file", deferred_in = grid_test_end)
grid_test_begin :: proc(gt: ^Grid_Test, t: ^testing.T, cols, rows: int) {
	widget_test_init(gt, t)
	gt.grid = {
		cols = cols,
		rows = rows,
	}
	gt.rows = rows
	gt.headers = cols
	gt.header_size = {30, 15}
	gt.widths = 40
	gt.opts.border = dvui.Rect{}
}

@(private = "file")
grid_test_end :: proc(gt: ^Grid_Test, t: ^testing.T, _, _: int) {
	delete(gt.cells)
	delete(gt.heights)
	widget_test_end(gt, t, 1)
}

// The test window is 200x100.
@(private = "file")
grid_frame :: proc(wt: ^Widget_Test) {
	gt := container_of(wt, Grid_Test, "wt")
	clear(&gt.cells)
	gt.grid.info = &gt.scroll
	o := dvui.Options{expand = .Both, data_out = &gt.grid_wd}
	if dvui.grid(gt.grid, dvui.options_override(o, gt.opts)) {
		which, auto_size := gt.auto_size.?
		if auto_size && gt.headers == 0 do dvui.grid_auto_size(which)
		for col in 0 ..< gt.headers {
			if dvui.grid_header(col, {fixed = gt.fixed[col]}, {data_out = &gt.header_wds[col]}) {
				dvui.spacer({min_size_content = gt.header_size})
				if auto_size && col == 0 do dvui.grid_auto_size(which)
			}
		}
		gt.made, gt.made_cols = {0, gt.rows}, {0, gt.grid.cols.? or_else 3}
		if !gt.all {
			gt.made[0], gt.made[1] = dvui.grid_rows()
			gt.made_cols[0], gt.made_cols[1] = dvui.grid_cols()
		}
		cell :: proc(gt: ^Grid_Test, col, row: int) {
			wd: dvui.Widget_Data
			o := dvui.Options {
				expand   = .Horizontal if gt.expand[col] else .None,
				data_out = &wd,
			}
			if dvui.grid_cell(col, row, opts = o) {
				size := dvui.Size{gt.widths[col], 20}
				if h, ok := gt.heights[row]; ok do size.h = h
				dvui.spacer({min_size_content = size})
			}
			gt.cells[{col, row}] = wd
		}
		if gt.by_columns {
			for col in gt.made_cols[0] ..< gt.made_cols[1] do for row in gt.made[0] ..< gt.made[1] do cell(gt, col, row)
		} else {
			for row in gt.made[0] ..< gt.made[1] do for col in gt.made_cols[0] ..< gt.made_cols[1] do cell(gt, col, row)
		}
	}
	gt.auto_size = nil
}

@(private = "file")
grid_settle :: proc(gt: ^Grid_Test, loc := #caller_location) {
	for _ in 0 ..< 30 {
		// Returning from the place outside of the content takes some time.
		gt.backend.now += 100_000_000
		if !run_frame(gt, grid_frame) do return
	}
	testing.fail_now(gt.t, "Frames do not settle", loc)
}

@(test)
test_grid_layout :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 3, 1000)
	gt.widths[1], gt.widths[2] = 80, 10
	gt.heights[1] = 35
	grid_settle(&gt)
	testing.expect_value(t, gt.scroll.virtual_size, dvui.Scroll_Size{150, 20 * 1000 + 15})
	testing.expect_value(t, gt.scroll.viewport_size, dvui.Size{190, 85})
	// The last column is as wide as its header.
	testing.expect_value(t, gt.header_wds[2].rect_scale.r, dvui.Rect_Physical{120, 0, 30, 15})
	testing.expect_value(t, gt.cells[{1, 1}].rect_scale.r, dvui.Rect_Physical{40, 35, 80, 35})
	testing.expect_value(t, gt.cells[{2, 2}].rect_scale.r, dvui.Rect_Physical{120, 70, 30, 20})
	testing.expect_value(t, gt.made, [2]int{0, 5})

	// Cells of a row are next to each other and one row more is made at both sides.
	gt.scroll.offset.y = 10_005
	run_frame(&gt, grid_frame)
	testing.expect_value(t, gt.made, [2]int{498, 505})
	testing.expect_value(t, gt.cells[{0, 499}].rect_scale.r, dvui.Rect_Physical{0, 5, 40, 20})
	testing.expect_value(t, gt.header_wds[0].rect_scale.r.y, 0)

	// The end.
	gt.scroll.offset.y = max(f64)
	run_frame(&gt, grid_frame)
	testing.expect_value(t, gt.made[1], 1000)
	testing.expect_value(t, gt.cells[{0, 999}].rect_scale.r, dvui.Rect_Physical{0, 80, 40, 20})

	// Fewer rows are visible immediately.
	gt.grid.rows, gt.rows = 3, 3
	run_frame(&gt, grid_frame)
	testing.expect_value(t, gt.cells[{0, 0}].rect_scale.r.y, 15)
	gt.grid.rows, gt.rows = 0, 0
	grid_settle(&gt)
	testing.expect_value(t, gt.made, [2]int{0, 0})
	testing.expect_value(t, gt.scroll.virtual_size.h, 0)
}

@(test)
test_grid_own_size :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 2, 2)
	gt.opts.expand = .None
	gt.opts.border = dvui.rect_all(1)
	grid_settle(&gt)
	testing.expect_value(t, gt.grid_wd.rect, dvui.Rect{0, 0, 82, 57})
	gt.grid.rows, gt.rows = 100, 100
	gt.opts.max_size_content = dvui.Size{dvui.UNLIMITED, 60}
	grid_settle(&gt)
	testing.expect_value(t, gt.grid_wd.rect.h, 62)
	testing.expect_value(t, gt.scroll.viewport_size.h, 45)
}

@(test)
test_grid_sizes :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 2, 100)
	grid_settle(&gt)

	// Columns keep their width and rows can only grow.
	gt.widths[0] = 70
	gt.heights[1], gt.heights[2] = 50, 10
	grid_settle(&gt)
	testing.expect_value(t, gt.cells[{0, 1}].rect.w, 40)
	testing.expect_value(t, gt.cells[{0, 1}].rect.h, 50)
	testing.expect_value(t, gt.cells[{0, 2}].rect.h, 20)
	gt.heights[1] = 30
	gt.auto_size = .Cols
	grid_settle(&gt)
	testing.expect_value(t, gt.cells[{1, 1}].rect.x, 70)
	testing.expect_value(t, gt.cells[{0, 1}].rect.h, 50)
	gt.widths[0] = 20
	gt.auto_size = .Rows
	grid_settle(&gt)
	testing.expect_value(t, gt.cells[{1, 1}].rect.x, 70)
	testing.expect_value(t, gt.cells[{0, 1}].rect.h, 30)
	testing.expect_value(t, gt.cells[{0, 2}].rect.h, 10)
	testing.expect_value(t, gt.scroll.virtual_size.h, 2000)

	// The header too.
	gt.header_size.h = 40
	grid_settle(&gt)
	testing.expect_value(t, gt.scroll.viewport_size.h, 60)
	gt.header_size.h = 5
	grid_settle(&gt)
	testing.expect_value(t, gt.scroll.viewport_size.h, 60)
	gt.auto_size = .Both
	grid_settle(&gt)
	testing.expect_value(t, gt.scroll.viewport_size.h, 94)
	testing.expect_value(t, gt.cells[{1, 1}].rect.x, 30)
	gt.headers = 0
	grid_settle(&gt)
	testing.expect_value(t, gt.scroll.viewport_size.h, 100)

	// The common height changes for all rows.
	for row in 0 ..< 100 do gt.heights[row] = 25
	gt.auto_size = .Both
	grid_settle(&gt)
	testing.expect_value(t, gt.scroll.virtual_size.h, 2500)
}

// Columns get their width when they have some cells and when they are visible.
@(test)
test_grid_late_content :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 30, 0)
	grid_settle(&gt)
	testing.expect_value(t, gt.header_wds[1].rect.x, 30)
	gt.grid.rows, gt.rows = 500, 500
	gt.widths[0] = 60
	for i in 0 ..< 500 do gt.heights[i] = 11
	grid_settle(&gt)
	testing.expect_value(t, gt.header_wds[1].rect.x, 60)
	testing.expect_value(t, gt.scroll.virtual_size.h, 5500)

	// All columns have a header, but only visible ones have cells.
	gt.scroll.offset.x = 30 * 10
	grid_settle(&gt)
	first := gt.made_cols[0]
	testing.expect(t, first > 5)
	testing.expect_value(t, gt.cells[{first, 0}].rect.w, 40)
	// Sizes on the left do not move the visible content.
	previous := gt.cells[{first, 0}].rect_scale.r.x
	gt.widths[first - 2] = 90
	dvui.scroll_by(&gt.scroll, -35, .Horizontal)
	grid_settle(&gt)
	testing.expect(t, gt.made_cols[0] <= first - 1)
	testing.expect_value(t, gt.cells[{first, 0}].rect_scale.r.x, previous + 35)
}

@(test)
test_grid_rows_keep_position :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 2, 1000)
	grid_settle(&gt)
	for row in 0 ..< 1000 do if row % 3 == 0 do gt.heights[row] = 45
	gt.scroll.offset.y = 5000
	grid_settle(&gt)
	for _ in 0 ..< 200 {
		// The first visible row moves only by the scrolled distance.
		row := gt.made[0] + 1
		y := gt.cells[{0, row}].rect_scale.r.y
		dvui.scroll_by(&gt.scroll, -7)
		run_frame(&gt, grid_frame)
		testing.expect_value(t, gt.cells[{0, row}].rect_scale.r.y, y + 7)
		grid_settle(&gt)
		testing.expect_value(t, gt.cells[{0, row}].rect_scale.r.y, y + 7)
	}

	// The end stays visible.
	dvui.scroll_to(&gt.scroll, max(f64))
	grid_settle(&gt)
	testing.expect_value(t, gt.cells[{0, 999}].rect_scale.r, dvui.Rect_Physical{0, 55, 40, 45})
	gt.heights[998] = 77
	grid_settle(&gt)
	testing.expect_value(t, gt.cells[{0, 999}].rect_scale.r.y, 55)
}

// All positions in f32 would have a step of 16 units.
@(test)
test_grid_many_rows :: proc(t: ^testing.T) {
	ROWS :: 10_000_000
	gt: Grid_Test
	grid_test_begin(&gt, t, 2, ROWS)
	for i in 0 ..< 30 do gt.heights[i] = 21
	grid_settle(&gt)
	for i in ROWS - 30 ..< ROWS do gt.heights[i] = 21
	for fraction in ([?]f32{0.3, 0.77, 0.9, 1}) {
		dvui.scroll_to_fraction(&gt.scroll, fraction)
		for i in gt.made[0] - 20 ..< gt.made[1] + 20 do gt.heights[i] = 21
		grid_settle(&gt)
		for i in gt.made[0] ..< gt.made[1] do gt.heights[i] = 21
		grid_settle(&gt)
		for row in gt.made[0] ..< gt.made[1] - 1 {
			a, b := gt.cells[{0, row}].rect_scale.r, gt.cells[{0, row + 1}].rect_scale.r
			expect_near(t, b.y, a.y + 21, 0.001)
		}
	}
	testing.expect_value(t, gt.made[1], ROWS)
	testing.expect_value(t, gt.cells[{0, ROWS - 1}].rect_scale.r.y, 79)
	// Slow scrolling is not lost.
	gt.window.scroll_speed = 1
	for i in 1 ..= 8 {
		wheel(&gt, {50, 50}, -0.25)
		run_frame(&gt, grid_frame)
		run_frame(&gt, grid_frame)
		testing.expect_value(t, gt.cells[{0, ROWS - 1}].rect_scale.r.y, 79 + 0.25 * f32(i))
	}
}

@(test)
test_grid_scroll_header :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 10, 100)
	grid_settle(&gt)
	expect_same :: proc(gt: ^Grid_Test, loc := #caller_location) {
		col := gt.made_cols[0] + 1
		cell, header := gt.cells[{col, gt.made[0]}], gt.header_wds[col]
		testing.expect_value(gt.t, header.rect_scale.r.x, cell.rect_scale.r.x, loc)
		testing.expect_value(gt.t, header.rect_scale.r.w, cell.rect_scale.r.w, loc)
	}
	// Vertical wheel over the header moves rows, horizontal moves both.
	gt.window.scroll_speed = 30
	wheel(&gt, {50, 5}, 1)
	wheel(&gt, {50, 5}, 2, .Horizontal)
	run_frame(&gt, grid_frame)
	testing.expect_value(t, gt.scroll.offset, [2]f64{60, 30})
	testing.expect_value(t, gt.scroll.user_scroll, dvui.Point{60, 30})
	expect_same(&gt)
	run_frame(&gt, grid_frame)
	testing.expect_value(t, gt.header_wds[2].rect_scale.r.x, 20)
	expect_same(&gt)
	wheel(&gt, {50, 50}, 100, .Horizontal)
	run_frame(&gt, grid_frame)
	expect_same(&gt)
	grid_settle(&gt)
	expect_same(&gt)
	testing.expect_value(t, gt.scroll.offset.x, 210)

	// Without a cursor keys scroll after clicking on cells and on headers.
	gt.grid.cursor_mode = .None
	for y in ([?]f32{50, 5}) {
		dvui.window_add_mouse_button(&gt.window, .Left, .Press, {50, y})
		dvui.window_add_mouse_button(&gt.window, .Left, .Release, {50, y})
		run_frame(&gt, grid_frame)
		previous := gt.scroll.offset
		press_key(&gt, .Page_Down)
		press_key(&gt, .Left)
		run_frame(&gt, grid_frame)
		testing.expect_value(t, gt.scroll.offset, previous + {-20, f64(gt.scroll.viewport_size.h)})
		grid_settle(&gt)
		expect_same(&gt)
	}
}

@(test)
test_grid_finger :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 10, 100)
	grid_settle(&gt)
	for y in ([?]f32{5, 50}) {
		dvui.window_add_mouse_button(&gt.window, .Touch_0, .Press, {150, y})
		run_frame(&gt, grid_frame)
		previous := gt.scroll.offset.x
		dvui.window_add_mouse_motion(&gt.window, {110, y}, .Touch_0)
		run_frame(&gt, grid_frame)
		testing.expect_value(t, gt.scroll.offset.x, previous + 40)
		run_frame(&gt, grid_frame)
		testing.expect_value(t, gt.header_wds[5].rect_scale.r.x, 200 - f32(gt.scroll.offset.x))
		// Outside of the content and back.
		dvui.window_add_mouse_motion(&gt.window, {500, y}, .Touch_0)
		run_frame(&gt, grid_frame)
		testing.expect_value(t, gt.scroll.offset.x, -20)
		dvui.window_add_mouse_button(&gt.window, .Touch_0, .Release, {500, y})
		grid_settle(&gt)
		testing.expect_value(t, gt.scroll.offset.x, 0)
	}
}

@(test)
test_grid_counted :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 3, 50)
	gt.grid = {}
	gt.all = true
	grid_settle(&gt)
	testing.expect_value(t, gt.scroll.virtual_size, dvui.Scroll_Size{120, 1000})
	gt.rows = 2
	gt.headers = 1
	grid_settle(&gt)
	testing.expect_value(t, gt.scroll.virtual_size, dvui.Scroll_Size{120, 40})
	gt.rows = 0
	grid_settle(&gt)
	testing.expect_value(t, gt.scroll.virtual_size, dvui.Scroll_Size{40, 0})

	count: int
	context.logger = count_errors(&count)
	gt.all = false
	run_frame(&gt, grid_frame)
	testing.expect(t, count > 0)
}

@(test)
test_grid_zoom :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 3, 50)
	gt.window.zoom = 1.5
	grid_settle(&gt)
	for zoom in ([?]f32{1, 0.7, 1.3}) {
		gt.window.zoom = zoom
		grid_settle(&gt)
		for _, wd in gt.cells {
			r := wd.rect_scale.r
			testing.expect(t, r.w >= 40 * zoom - 0.02 && r.w < 40 * zoom + 1)
			testing.expect(t, abs(r.w - math.round(r.w)) < 0.01 && abs(r.y - math.round(r.y)) < 0.01)
		}
	}
}

@(private = "file")
KEYED_ROWS :: 4

// Stored values move with their row.
@(test)
test_grid_keys :: proc(t: ^testing.T) {
	Keys_Test :: struct {
		using wt: Widget_Test,
		keys:     [KEYED_ROWS]int,
		ids:      map[[2]int]dvui.Id, // By the column and key.
		grouped:  bool,
	}
	kt: Keys_Test
	widget_test_begin(&kt, t)
	defer delete(kt.ids)
	frame :: proc(wt: ^Widget_Test) {
		kt := container_of(wt, Keys_Test, "wt")
		cells :: proc(kt: ^Keys_Test, row: int) {
			for col in 0 ..< 2 {
				key := kt.keys[row]
				if dvui.grid_cell(col, row, {key = key}) {
					id := dvui.id_get()
					if previous, ok := kt.ids[{col, key}]; ok do testing.expect_value(kt.t, id, previous)
					kt.ids[{col, key}] = id
					_ = dvui.data_get_ptr_default(id, "value", key)
					dvui.label("A")
				}
			}
		}
		if dvui.grid({cols = 2, rows = KEYED_ROWS}, {expand = .Both}) {
			first, last := dvui.grid_rows()
			for row in first ..< last {
				// Cells can be wrapped.
				if kt.grouped {
					if dvui.virtual_parent({id_extra = kt.keys[row]}) do cells(kt, row)
				} else {
					cells(kt, row)
				}
			}
		}
	}
	for grouped in ([?]bool{false, true}) {
		kt.grouped = grouped
		clear(&kt.ids)
		// These would collide if the key and the column were packed into one number.
		kt.keys = {1 << 32, 0, -1, min(int)}
		for _ in 0 ..< 10 {
			run_frame(&kt, frame)
			rand.shuffle(kt.keys[:])
		}
		testing.expect_value(t, len(kt.ids), 8)
		all: [dynamic]dvui.Id
		defer delete(all)
		for _, id in kt.ids {
			testing.expect(t, !slice.contains(all[:], id))
			append(&all, id)
		}
	}

	count: int
	context.logger = count_errors(&count)
	kt.keys = 5
	clear(&kt.ids)
	kt.t = &testing.T{}
	run_frame(&kt, frame)
	testing.expect(t, count > 0)
}

// The Tab key reaches all cells and the mouse and tooltips work in them.
@(test)
test_grid_widgets_in_cells :: proc(t: ^testing.T) {
	Cells_Test :: struct {
		using wt: Widget_Test,
		focused:  [2]int,
		clicked:  [2]int,
		tooltip:  bool,
	}
	ct: Cells_Test
	widget_test_begin(&ct, t)
	frame :: proc(wt: ^Widget_Test) {
		ct := container_of(wt, Cells_Test, "wt")
		ct.tooltip = false
		if dvui.grid({cols = 2, rows = 40, info = &wt.scroll}, {expand = .Both}) {
			for col in 0 ..< 2 {
				if dvui.grid_header(col) do dvui.label("Header")
			}
			first, last := dvui.grid_rows()
			for row in first ..< last {
				for col in 0 ..< 2 {
					if dvui.grid_cell(col, row) {
						wd: dvui.Widget_Data
						if dvui.button("Button", opts = {data_out = &wd}) do ct.clicked = {col, row}
						if dvui.focused_id() == wd.id do ct.focused = {col, row}
					}
					if col != 1 || row != 0 do continue
					if dvui.floating_tooltip() {
						ct.tooltip = true
						dvui.label("Tooltip")
					}
				}
			}
		}
	}
	settle(&ct, frame)
	for i in 0 ..< 80 {
		dvui.window_add_key(&ct.window, .Tab, .Down)
		settle(&ct, frame)
		testing.expect_value(t, ct.focused, [2]int{i % 2, i / 2})
	}
	for i := 78; i >= 0; i -= 1 {
		dvui.window_add_key(&ct.window, .Tab, .Down, {.Left_Shift})
		settle(&ct, frame)
		testing.expect_value(t, ct.focused, [2]int{i % 2, i / 2})
	}
	dvui.window_add_mouse_motion(&ct.window, {100, 50})
	dvui.window_add_mouse_button(&ct.window, .Left, .Press, {100, 50})
	dvui.window_add_mouse_button(&ct.window, .Left, .Release, {100, 50})
	settle(&ct, frame)
	testing.expect_value(t, ct.clicked, [2]int{1, 0})
	testing.expect(t, !ct.tooltip)
	for pos in ([?]dvui.Point_Physical{{100, 95}, {100, 50}}) {
		dvui.window_add_mouse_motion(&ct.window, pos)
		run_frame(&ct, frame)
	}
	ct.backend.now += 2_000_000_000
	for _ in 0 ..< 5 do run_frame(&ct, frame)
	testing.expect(t, ct.tooltip)
}

@(private = "file")
expect_widths :: proc(gt: ^Grid_Test, widths: ..f32, loc := #caller_location) {
	x := -f32(gt.scroll.offset.x)
	for w, i in widths {
		testing.expect_value(gt.t, gt.header_wds[i].rect_scale.r, dvui.Rect_Physical{x, 0, w, 15}, loc)
		x += w
	}
}

// Presses the right edge of the header and moves it.
@(private = "file")
grid_drag :: proc(gt: ^Grid_Test, col: int, by: f32, release := true, button := dvui.Mouse_Button.Left) {
	r := gt.header_wds[col].rect_scale.r
	pos := dvui.Point_Physical{r.x + r.w - 1, 5}
	dvui.window_add_mouse_button(&gt.window, button, .Press, pos)
	grid_drag_to(gt, pos.x + by, release, button)
}

@(private = "file")
grid_drag_to :: proc(gt: ^Grid_Test, x: f32, release := false, button := dvui.Mouse_Button.Left) {
	dvui.window_add_mouse_motion(&gt.window, {x, 50}, .None if button == .Left else button)
	if release do dvui.window_add_mouse_button(&gt.window, button, .Release, {x, 50})
	grid_settle(gt)
}

@(test)
test_grid_expand :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 3, 3)
	gt.widths[1] = 60
	grid_settle(&gt)
	expect_widths(&gt, 40, 60, 40)
	gt.expand[1] = true
	grid_settle(&gt)
	expect_widths(&gt, 40, 120, 40)
	testing.expect_value(t, gt.scroll.virtual_size.w, 200)
	// The bar takes some space.
	gt.rows, gt.grid.rows = 100, 100
	grid_settle(&gt)
	expect_widths(&gt, 40, 110, 40)
	// The ratio of widths is kept.
	gt.expand[0] = true
	grid_settle(&gt)
	expect_widths(&gt, 60, 90, 40)
	testing.expect_value(t, gt.cells[{1, 2}].rect_scale.r, dvui.Rect_Physical{60, 55, 90, 20})
	// Whole pixels.
	gt.widths[0] = 47
	gt.auto_size = .Cols
	grid_settle(&gt)
	expect_widths(&gt, 66, 84, 40)
	// There is nothing to share.
	gt.widths[2] = 150
	gt.auto_size = .Cols
	grid_settle(&gt)
	expect_widths(&gt, 47, 60, 150)
	testing.expect_value(t, gt.scroll.virtual_size.w, 257)

	// A grid which is not expanded has its natural size.
	gt.opts.expand = .None
	gt.rows, gt.grid.rows = 2, 2
	gt.widths[2] = 20
	gt.auto_size = .Both
	grid_settle(&gt)
	testing.expect_value(t, gt.grid_wd.rect, dvui.Rect{0, 0, 137, 55})
}

@(test)
test_grid_shrink :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 3, 3)
	gt.grid.shrink = true
	gt.widths = 100
	gt.fixed[0] = true
	grid_settle(&gt)
	expect_widths(&gt, 100, 50, 50)
	testing.expect_value(t, gt.scroll.virtual_size.w, 200)
	testing.expect_value(t, gt.scroll.viewport_size.h, 85)
	// A narrow column keeps the smallest width and leaves less for others.
	gt.widths[1], gt.widths[2] = 1000, 32
	gt.fixed[0] = false
	gt.auto_size = .Cols
	grid_settle(&gt)
	expect_widths(&gt, 18, 176, 6)
	// Even the smallest widths do not fit.
	gt.fixed[0], gt.widths[0] = true, 195
	gt.auto_size = .Cols
	grid_settle(&gt)
	expect_widths(&gt, 195, 6, 6)
	testing.expect_value(t, gt.scroll.viewport_size.h, 75)
	// Nothing changes when columns fit.
	gt.widths = 40
	gt.auto_size = .Cols
	grid_settle(&gt)
	expect_widths(&gt, 40, 40, 40)
}

// Columns made wider by the user leave their space first.
@(test)
test_grid_shrink_wide :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 3, 3)
	grid_settle(&gt)
	grid_drag(&gt, 0, 100)
	grid_drag(&gt, 1, 40)
	grid_settle(&gt)
	expect_widths(&gt, 140, 80, 40)
	gt.grid.shrink = true
	grid_settle(&gt)
	// 80 of 140 units above the content remain.
	expect_widths(&gt, 97, 63, 40)
	resize :: proc(gt: ^Grid_Test, width: f32) {
		gt.backend.pixel_size.w, gt.backend.window_size.w = width, width
		grid_settle(gt)
	}
	resize(&gt, 120)
	expect_widths(&gt, 40, 40, 40)
	resize(&gt, 60)
	expect_widths(&gt, 20, 20, 20)
	// Pressing the edge without moving does not change anything.
	grid_drag(&gt, 0, 0)
	resize(&gt, 300)
	expect_widths(&gt, 140, 80, 40)

	// A column which is narrower than its content does not get wider.
	grid_drag(&gt, 2, -30)
	resize(&gt, 130)
	expect_widths(&gt, 69, 51, 10)
	resize(&gt, 45)
	expect_widths(&gt, 20, 19, 6)

	// The user can still make a column wide at the expense of others, until the space changes.
	gt.auto_size = .Cols
	resize(&gt, 120)
	grid_drag(&gt, 0, 30)
	expect_widths(&gt, 70, 10, 40)
	resize(&gt, 100)
	expect_widths(&gt, 50, 10, 40)
	// Zoom keeps widths of the user, but the content is found out again.
	gt.widths[0] = 60
	resize(&gt, 200)
	gt.window.zoom = 1.25
	grid_settle(&gt)
	gt.window.zoom = 1
	grid_settle(&gt)
	expect_widths(&gt, 70, 10, 40)
	resize(&gt, 112)
	expect_widths(&gt, 62, 10, 40)
}

@(test)
test_grid_resize :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 3, 3)
	grid_settle(&gt)
	grid_drag(&gt, 0, 25)
	expect_widths(&gt, 65, 40, 40)
	// The edge can be grabbed also from the next header, and by a finger.
	dvui.window_add_mouse_motion(&gt.window, {67, 5})
	grid_settle(&gt)
	testing.expect_value(t, gt.backend.cursor, dvui.Cursor.Resize_W_E)
	dvui.window_add_mouse_button(&gt.window, .Touch_0, .Press, {67, 5})
	grid_drag_to(&gt, 57, true, .Touch_0)
	expect_widths(&gt, 55, 40, 40)
	testing.expect_value(t, gt.scroll.offset, [2]f64{})
	dvui.window_add_mouse_motion(&gt.window, {30, 5})
	grid_settle(&gt)
	testing.expect_value(t, gt.backend.cursor, dvui.Cursor.Arrow)

	// The smallest width. The edge returns under the mouse.
	grid_drag(&gt, 1, -500, false)
	expect_widths(&gt, 55, 6, 40)
	grid_drag_to(&gt, 104)
	expect_widths(&gt, 55, 50, 40)
	// Without a button nothing changes.
	grid_drag_to(&gt, 114, true)
	grid_drag_to(&gt, 150)
	expect_widths(&gt, 55, 60, 40)
	gt.fixed[1] = true
	grid_settle(&gt)
	grid_drag(&gt, 1, 10)
	expect_widths(&gt, 55, 60, 40)

	// Content does not change the width, but automatic size does.
	gt.widths[0] = 80
	grid_settle(&gt)
	expect_widths(&gt, 55, 60, 40)
	gt.auto_size = .Cols
	grid_settle(&gt)
	expect_widths(&gt, 80, 40, 40)

	// Everything in one frame.
	dvui.window_add_mouse_button(&gt.window, .Left, .Press, {80, 5})
	dvui.window_add_mouse_button(&gt.window, .Left, .Release, {60, 5})
	grid_settle(&gt)
	expect_widths(&gt, 60, 40, 40)
	// The width survives other zoom, automatic ones are found out again.
	gt.window.zoom = 1.3
	grid_settle(&gt)
	testing.expect_value(t, gt.header_wds[0].rect_scale.r.w, 78)
	gt.window.zoom = 1
	grid_settle(&gt)
	expect_widths(&gt, 60, 40, 40)

	// The header disappears during dragging.
	grid_drag(&gt, 0, 10, false)
	gt.headers = 0
	grid_settle(&gt)
	gt.headers = 3
	grid_drag_to(&gt, 150)
	expect_widths(&gt, 70, 40, 40)
}

// Columns at the end of the scrolled content.
@(test)
test_grid_resize_scrolled :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 10, 3)
	gt.all = true
	grid_settle(&gt)
	dvui.scroll_to(&gt.scroll, max(f64), .Horizontal)
	grid_settle(&gt)
	x := gt.header_wds[8].rect_scale.r.x
	testing.expect_value(t, x, 120)
	for by in ([?]f32{30, 10, -20, -30}) {
		grid_drag(&gt, 8, by, false)
		testing.expect_value(t, gt.header_wds[8].rect_scale.r, dvui.Rect_Physical{x, 0, 40 + by, 15})
		// Return to the original width.
		grid_drag_to(&gt, x + 39, true)
	}
	grid_drag(&gt, 9, -20, false)
	testing.expect_value(t, gt.header_wds[9].rect_scale.r, dvui.Rect_Physical{160, 0, 20, 15})
	// The empty space disappears after releasing.
	grid_drag_to(&gt, 179, true)
	testing.expect_value(t, gt.header_wds[9].rect_scale.r, dvui.Rect_Physical{180, 0, 20, 15})
}

// Columns which fill the whole width.
@(test)
test_grid_resize_filled :: proc(t: ^testing.T) {
	gt: Grid_Test
	grid_test_begin(&gt, t, 4, 3)
	gt.expand[1] = true
	grid_settle(&gt)
	expect_widths(&gt, 40, 80, 40, 40)
	// The expanded column changes first.
	grid_drag(&gt, 0, 20, false)
	expect_widths(&gt, 60, 60, 40, 40)
	// It cannot be smaller than its content, so the rest overflows.
	r := gt.header_wds[0].rect_scale.r
	grid_drag_to(&gt, r.w - 1 + 50)
	expect_widths(&gt, 110, 40, 40, 40)
	grid_drag_to(&gt, 39, true)
	expect_widths(&gt, 40, 80, 40, 40)
	// Without an expanded column after the edge it is the next one.
	grid_drag(&gt, 1, 15)
	expect_widths(&gt, 40, 95, 25, 40)
	grid_drag(&gt, 1, 500)
	expect_widths(&gt, 40, 148, 6, 6)
	grid_drag(&gt, 1, -500)
	expect_widths(&gt, 40, 6, 148, 6)
	// The last edge is at the end of the grid.
	grid_drag(&gt, 3, -50)
	expect_widths(&gt, 40, 6, 148, 6)

	// The expanded column still uses the available space.
	gt.auto_size = .Cols
	grid_settle(&gt)
	grid_drag(&gt, 2, 10)
	expect_widths(&gt, 40, 80, 50, 30)
	gt.rows, gt.grid.rows = 100, 100
	grid_settle(&gt)
	expect_widths(&gt, 40, 70, 50, 30)

	// The same with shrinking.
	gt.rows, gt.grid.rows = 3, 3
	gt.expand = false
	gt.grid.shrink = true
	gt.widths = 100
	gt.auto_size = .Both
	grid_settle(&gt)
	expect_widths(&gt, 50, 50, 50, 50)
	grid_drag(&gt, 1, 20)
	expect_widths(&gt, 50, 70, 30, 50)
	grid_drag(&gt, 0, -20)
	expect_widths(&gt, 30, 90, 30, 50)
	grid_drag(&gt, 0, 500)
	expect_widths(&gt, 182, 6, 6, 6)
}

@(test)
test_grid_resize_random :: proc(t: ^testing.T) {
	SCENARIOS :: #config(GRID_SCENARIOS, 100)
	for _ in 0 ..< SCENARIOS {
		gt: Grid_Test
		cols := 1 + rand.int_max(6)
		grid_test_begin(&gt, t, cols, rand.choice([]int{3, 100}))
		gt.all = true
		gt.grid.shrink = rand.int_max(2) == 0
		gt.window.zoom = rand.choice([]f32{1, 1, 0.8, 1.37})
		for &e in gt.expand do e = rand.int_max(3) == 0
		for &f in gt.fixed do f = rand.int_max(4) == 0
		for &w in gt.widths do w = f32(rand.int_max(120))
		grid_settle(&gt)
		for _ in 0 ..< 10 {
			widths :: proc(gt: ^Grid_Test, cols: int) -> (result: [6]f32, total: f32) {
				for i in 0 ..< cols {
					result[i] = gt.header_wds[i].rect_scale.r.w
					total += result[i]
				}
				return
			}
			scale := gt.header_wds[0].rect_scale.s
			before, total := widths(&gt, cols)
			viewport := gt.scroll.viewport_size.w * scale
			col := rand.int_max(cols)
			r := gt.header_wds[col].rect_scale.r
			if r.x + r.w < 2 || r.x + r.w > viewport do continue
			grid_drag(&gt, col, 0, false)
			start := r.x + r.w - 1
			for _ in 0 ..< 4 {
				by := math.round(rand.float32_range(-100, 100))
				grid_drag_to(&gt, start + by)
				after, total_after := widths(&gt, cols)
				for i in 0 ..< col do expect_near(t, after[i], before[i], 0.01)
				for i in 0 ..< cols {
					testing.expect(t, after[i] > 6 * scale - 1)
					if i != col && gt.fixed[i] && !gt.expand[i] do expect_near(t, after[i], before[i], 0.01)
				}
				if gt.fixed[col] do expect_near(t, after[col], before[col], 0.01)
				// The edge is under the mouse, or something prevents it.
				moved := after[col] - before[col]
				if abs(moved - by) > 1 do testing.expect(t, by < 0 ? moved >= by - 1 : moved <= by + 1)
				any_expanded := false
				for e in gt.expand[:cols] do any_expanded ||= e
				if any_expanded do testing.expect(t, total_after > gt.scroll.viewport_size.w * scale - 1.01)
				if gt.grid.shrink && total <= viewport do testing.expect(t, total_after <= viewport + 0.01)
			}
			grid_drag_to(&gt, start)
			after, _ := widths(&gt, cols)
			for i in 0 ..< cols do expect_near(t, after[i], before[i], 0.01)
			grid_drag_to(&gt, start + math.round(rand.float32_range(-50, 50)), true)

			// Nothing depends on earlier sizes of the window.
			after, _ = widths(&gt, cols)
			gt.backend.pixel_size.w, gt.backend.window_size.w = 90, 90
			grid_settle(&gt)
			gt.backend.pixel_size.w, gt.backend.window_size.w = 200, 200
			grid_settle(&gt)
			again, _ := widths(&gt, cols)
			for i in 0 ..< cols do expect_near(t, again[i], after[i], 0.01)
		}
	}
}

@(test)
test_grid_sort_button :: proc(t: ^testing.T) {
	Sort_Test :: struct {
		using wt: Widget_Test,
		sort:     dvui.Grid_Sort,
		tall:     int,
		row_wds:  [3]dvui.Widget_Data,
	}
	st: Sort_Test
	widget_test_begin(&st, t)
	frame :: proc(wt: ^Widget_Test) {
		st := container_of(wt, Sort_Test, "wt")
		if dvui.grid({cols = 2, rows = 3}, {expand = .Both}) {
			for col in 0 ..< 2 {
				if dvui.grid_header(col, opts = {data_out = &st.wds[col]}) {
					if dvui.grid_sort_button("Name", &st.sort, opts = {data_out = &st.wds[2 + col]}) {
						st.count += 1
						st.tall = 2 - st.tall
					}
				}
			}
			first, last := dvui.grid_rows()
			for row in first ..< last {
				if dvui.grid_cell(0, row, opts = {data_out = &st.row_wds[row]}) {
					dvui.spacer({min_size_content = {10, 30 if row == st.tall else 15}})
				}
			}
		}
	}
	settle(&st, frame)
	testing.expect_value(t, st.sort.col, nil)
	// The button fills the header.
	testing.expect_value(t, st.wds[2].rect_scale.r, st.wds[0].rect_scale.r)
	width := st.wds[0].rect.w
	expected := [?]dvui.Grid_Sort{{1, false}, {1, true}, {1, false}, {0, false}, {0, true}, {1, false}}
	for sort, i in expected {
		pos := dvui.rect_center(st.wds[sort.col.?].rect_scale.r)
		dvui.window_add_mouse_button(&st.window, .Left, .Press, pos)
		dvui.window_add_mouse_button(&st.window, .Left, .Release, pos)
		settle(&st, frame)
		testing.expect_value(t, st.sort, sort)
		testing.expect_value(t, st.count, i + 1)
		// The arrow does not change the width and rows have right heights.
		testing.expect_value(t, st.wds[0].rect.w, width)
		for wd, row in st.row_wds do testing.expect_value(t, wd.rect.h, 30 if row == st.tall else 15)
	}
	// Dragging the edge does not sort.
	r := st.wds[0].rect_scale.r
	dvui.window_add_mouse_button(&st.window, .Left, .Press, {r.w - 2, 5})
	dvui.window_add_mouse_button(&st.window, .Left, .Release, {r.w - 2, 5})
	settle(&st, frame)
	testing.expect_value(t, st.count, len(expected))
}

// Rows get lower when a column with text gets wider.
@(test)
test_grid_resize_wrapped_text :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.grid({cols = 1, rows = 2, shrink = true}, {expand = .Both}) {
			if dvui.grid_header(0, opts = {data_out = &wt.wds[0]}) do dvui.label("A")
			for row in 0 ..< 2 {
				if dvui.grid_cell(0, row, opts = {expand = .Horizontal, data_out = &wt.wds[1 + row]}) {
					if dvui.text_layout({}, {expand = .Horizontal, data_out = &wt.wds[3 + row]}) {
						dvui.text_add("Several words which do not fit in a narrow column")
					}
				}
			}
		}
	}
	heights: [3]f32
	for width, i in ([?]f32{200, 120, 200}) {
		wt.backend.pixel_size.w, wt.backend.window_size.w = width, width
		for _ in 0 ..< 20 {
			wt.backend.now += 100_000_000
			if !run_frame(&wt, frame) do break
		}
		testing.expect(t, !run_frame(&wt, frame))
		heights[i] = wt.wds[1].rect.h
		testing.expect(t, abs(heights[i] - wt.wds[3].rect.h) < 1)
	}
	testing.expect(t, heights[1] > heights[0])
	testing.expect_value(t, heights[2], heights[0])
}

// Text broken into lines needs the final width to know its height.
@(test)
test_grid_wrapped_text :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.grid({cols = 2, rows = 30, info = &wt.scroll}, {expand = .Both}) {
			first, last := dvui.grid_rows()
			for row in first ..< last {
				o := dvui.Options{max_size_content = dvui.Size{120, dvui.UNLIMITED}, data_out = &wt.wds[0]}
				if dvui.grid_cell(0, row, opts = o) {
					if dvui.text_layout({}, {expand = .Horizontal, data_out = &wt.wds[1]}) {
						for _ in 0 ..< 1 + row % 4 * 5 do dvui.text_add("Some words ")
					}
				}
				testing.expect(wt.t, wt.wds[1].rect.h <= wt.wds[0].rect.h)
				if dvui.grid_cell(1, row) do dvui.label("A")
			}
		}
	}
	for offset in ([?]f32{0, 300, 1000, 0}) {
		wt.scroll.offset.y = f64(offset)
		for _ in 0 ..< 10 {
			wt.backend.now += 100_000_000
			if !run_frame(&wt, frame) do break
		}
		testing.expect(t, !run_frame(&wt, frame))
		testing.expect_value(t, wt.wds[0].rect.w, 120)
	}
}

@(test)
test_grid_misused :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.box({}, {id_extra = wt.count}) {
			switch wt.count {
			case 0:
				if dvui.grid_cell(0, 0) do dvui.label("A")
				if dvui.grid_header(0) do dvui.label("A")
				dvui.grid_auto_size()
				_, _ = dvui.grid_rows()
				_, _ = dvui.grid_cols()
			case 1:
				if dvui.grid({cols = 2, rows = 2}) {
					if dvui.grid_cell(0, 0) do dvui.label("A")
					if dvui.grid_header(0) do dvui.label("A")
				}
			case 2:
				if dvui.grid({cols = 2, rows = 2}) {
					if dvui.grid_cell(2, 0) do dvui.label("A")
				}
			case 3:
				if dvui.grid({cols = 2, rows = 2}) {
					if dvui.grid_cell(-1, -1) do dvui.label("A")
					if dvui.grid_header(5) do dvui.label("A")
				}
			case 4:
				if dvui.grid({cols = 2, rows = 2}) do dvui.label("A")
			case 5:
				if dvui.grid({cols = 2, rows = 2}) {
					if dvui.virtual_parent() {
						if dvui.grid_header(0) do dvui.label("A")
						if dvui.grid_cell(0, 0) do dvui.label("A")
						if dvui.grid_cell(1, 1) do dvui.label("A")
					}
				}
			case 6:
				if dvui.grid({cols = 2, rows = 2}) {
					if dvui.grid_cell(0, 0) {
						if dvui.grid_cell(1, 1) do dvui.label("A")
					}
				}
			case 7:
				if dvui.grid({cols = 2, rows = 2}) {
					_ = dvui.grid_cell_begin(0, 0)
				}
			case 8:
				if dvui.grid({cols = 2, rows = 2}) {
					sort: dvui.Grid_Sort
					if dvui.grid_cell(0, 0) do dvui.grid_sort_button("A", &sort)
				}
			case 9:
				_, _ = dvui.grid_activated()
				_, _ = dvui.grid_hovered()
			case 10:
				if dvui.grid({cols = 2, rows = 2}) {
					_, _ = dvui.grid_activated()
					if dvui.grid_cell(0, 0) do dvui.label("A")
				}
			}
		}
		dvui.label("After")
	}
	for i in 0 ..< 11 {
		count: int
		context.logger = count_errors(&count)
		wt.count = i
		for _ in 0 ..< 3 do run_frame(&wt, frame)
		testing.expectf(t, count > 0, "No error %v", i)
	}
}

// Compared with a simple model where the height of each row is stored.
@(test)
test_grid_random :: proc(t: ^testing.T) {
	SCENARIOS :: #config(GRID_SCENARIOS, 30)
	for _ in 0 ..< SCENARIOS {
		gt: Grid_Test
		grid_test_begin(&gt, t, 1 + rand.int_max(6), rand.int_max(200))
		gt.by_columns = rand.int_max(2) == 0
		grid_settle(&gt)
		for _ in 0 ..< 30 {
			switch rand.int_max(6) {
			case 0:
				gt.rows = rand.int_max(200)
				gt.grid.rows = gt.rows
			case 1:
				for _ in 0 ..< 5 do gt.heights[rand.int_max(200)] = f32(5 + rand.int_max(60))
			case 2:
				gt.widths[rand.int_max(6)] = f32(rand.int_max(100))
				gt.auto_size = dvui.Grid_Auto_Size(rand.int_max(3))
			case 3:
				dvui.scroll_to_fraction(&gt.scroll, rand.float32())
			case 4:
				cols := 1 + rand.int_max(6)
				gt.grid.cols, gt.headers = cols, cols
			case 5:
				gt.all = !gt.all
			}
			grid_settle(&gt)
			for _, wd in gt.cells do testing.expect_value(t, wd.duplicate, false)
			y := gt.header_wds[0].rect_scale.r.h
			visible_end := y
			for row in gt.made[0] ..< gt.made[1] {
				a := gt.cells[{0, row}].rect_scale.r
				needed := gt.heights[row] or_else 20
				testing.expect(t, a.h >= needed)
				for col in 0 ..< gt.made_cols[1] do testing.expect_value(t, gt.cells[{col, row}].rect_scale.r.y, a.y)
				if row > gt.made[0] {
					before := gt.cells[{0, row - 1}].rect_scale.r
					testing.expect(t, abs(before.y + before.h - a.y) < 0.01)
				}
				visible_end = a.y + a.h
			}
			if gt.rows > 0 {
				testing.expect(t, gt.made[0] == 0 || gt.cells[{0, gt.made[0]}].rect_scale.r.y <= y)
				testing.expect(t, gt.made[1] == gt.rows || visible_end >= y + gt.scroll.viewport_size.h)
				if gt.made[1] == gt.rows {
					testing.expect(t, gt.scroll.offset.y == 0 || visible_end >= y + gt.scroll.viewport_size.h - 0.01)
				}
			}
		}
	}
}

@(test)
test_grid_header_arrows :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		o := dvui.Options{margin = dvui.Rect{}, padding = dvui.Rect{}, min_size_content = dvui.Size{80, 15}}
		o.data_out = &wt.wds[0]
		dvui.button("Before", opts = o)
		if dvui.grid({cols = 5, rows = 0, info = &wt.scroll}, {expand = .Horizontal, border = dvui.Rect{}}) {
			for col in 0 ..< 5 {
				o.data_out = &wt.wds[1 + col]
				if dvui.grid_header(col) do dvui.button("Header", opts = o)
			}
		}
		o.data_out = &wt.wds[6]
		dvui.button("After", opts = o)
	}
	settle(&wt, frame)
	testing.expect_value(t, key_focus(&wt, frame, .Tab), 0)
	testing.expect_value(t, key_focus(&wt, frame, .Tab), 1)
	for i in 2 ..= 5 do testing.expect_value(t, key_focus(&wt, frame, .Right), i)
	// Cells scroll with headers.
	testing.expect_value(t, wt.scroll.offset.x, 200)
	testing.expect_value(t, key_focus(&wt, frame, .Right), 5)
	testing.expect_value(t, key_focus(&wt, frame, .Left), 4)
	// Then to the content.
	testing.expect_value(t, key_focus(&wt, frame, .Tab), -1)
	testing.expect_value(t, key_focus(&wt, frame, .Tab), 6)
	testing.expect_value(t, key_focus(&wt, frame, .Tab, {.Left_Shift}), -1)
	testing.expect_value(t, key_focus(&wt, frame, .Tab, {.Left_Shift}), 4)
	testing.expect_value(t, key_focus(&wt, frame, .Tab, {.Left_Shift}), 0)
}
