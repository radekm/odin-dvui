package tests

import "../dvui"
import "core:math/rand"
import "core:slice"
import "core:testing"

@(private = "file")
COLS :: 3

// All cells are 50x20 and there is an empty space on the right. Ten rows fit into the window.
@(private = "file")
Selection_Test :: struct {
	using wt:        Widget_Test,
	mode:            dvui.Grid_Cursor_Mode,
	cursor:          dvui.Grid_Pos,
	selected:        [dynamic]bool,
	button_col:      int,
	activated_first: bool, // grid_activated is called before grid_selection_changed.
	auto_size:       bool,
	activated:       Maybe(dvui.Grid_Pos), // The last one.
	unused:          int, // Pressed keys which were left by the grid.
}

@(private = "file", deferred_in = selection_test_end)
selection_test_begin :: proc(st: ^Selection_Test, t: ^testing.T, rows: int) {
	widget_test_init(st, t)
	st.backend.pixel_size, st.backend.window_size = {200, 200}, {200, 200}
	st.button_col = -1
	st.mode = .Row
	st.selected = make([dynamic]bool, rows)
	selection_settle(st)
}

@(private = "file")
selection_test_end :: proc(st: ^Selection_Test, t: ^testing.T, _: int) {
	delete(st.selected)
	widget_test_end(st, t, 1)
}

@(private = "file")
selection_frame :: proc(wt: ^Widget_Test) {
	st := container_of(wt, Selection_Test, "wt")
	init := dvui.Grid_Init {
		cols        = COLS,
		rows        = len(st.selected),
		info        = &st.scroll,
		cursor      = &st.cursor,
		cursor_mode = st.mode,
		select_rows = true,
	}
	if dvui.grid(init, {expand = .Both, border = dvui.Rect{}}) {
		if st.auto_size do dvui.grid_auto_size(.Rows)
		st.auto_size = false
		first, last := dvui.grid_rows()
		for row in first ..< last {
			for col in 0 ..< COLS {
				if dvui.grid_cell(col, row, {selected = st.selected[row]}) {
					size := dvui.Size{50, 20}
					o := dvui.Options {
						margin           = dvui.Rect{},
						padding          = dvui.Rect{},
						min_size_content = size,
						max_size_content = size,
					}
					if col == st.button_col do dvui.button("", opts = o)
					else do dvui.spacer(o)
				}
			}
		}
		if st.activated_first do if pos, ok := dvui.grid_activated(); ok do st.activated = pos
		if changes, ok := dvui.grid_selection_changed(); ok {
			for &selected, row in st.selected do selected = dvui.grid_selection_apply(changes, row, selected)
		}
		if !st.activated_first do if pos, ok := dvui.grid_activated(); ok do st.activated = pos
	}
	for e in dvui.events() {
		ev, is_key := e.kind.(dvui.Key_Event)
		if is_key && ev.action == .Down && !e.handled do st.unused += 1
	}
}

@(private = "file")
selection_settle :: proc(st: ^Selection_Test, delay: i64 = 1_000_000_000, loc := #caller_location) {
	st.backend.now += auto_cast delay
	for _ in 0 ..< 30 {
		if !run_frame(st, selection_frame) do return
		st.backend.now += 10_000_000
	}
	testing.fail_now(st.t, "Frames do not settle", loc)
}

@(private = "file")
expect_selected :: proc(st: ^Selection_Test, rows: ..int, loc := #caller_location) {
	for selected, row in st.selected {
		testing.expectf(st.t, selected == slice.contains(rows, row), "Row %v is wrong", row, loc = loc)
	}
}

@(private = "file")
click_row :: proc(
	st: ^Selection_Test,
	row: int,
	mods: dvui.Mods = {},
	x: f32 = 10,
	button := dvui.Mouse_Button.Left,
	delay: i64 = 1_000_000_000,
	loc := #caller_location,
) {
	pos := dvui.Point_Physical{x, f32(row * 20 + 10) - f32(st.scroll.offset.y)}
	st.window.mods = mods
	if button == .Left do dvui.window_add_mouse_motion(&st.window, pos)
	dvui.window_add_mouse_button(&st.window, button, .Press, pos)
	dvui.window_add_mouse_button(&st.window, button, .Release, pos)
	st.window.mods = {}
	selection_settle(st, delay, loc)
}

@(private = "file")
selection_key :: proc(st: ^Selection_Test, key: dvui.Key, mods: dvui.Mods = {}, loc := #caller_location) {
	press_key(st, key, mods)
	selection_settle(st, loc = loc)
}

@(private = "file")
SHIFT :: dvui.Mods{.Left_Shift}

@(private = "file")
CONTROL :: dvui.Mods{.Right_Control}

@(private = "file")
COMMAND :: dvui.Mods{.Left_Command} when ODIN_OS == .Darwin else dvui.Mods{.Left_Control}

@(test)
test_grid_selection_mouse :: proc(t: ^testing.T) {
	st: Selection_Test
	selection_test_begin(&st, t, 8)
	click_row(&st, 2)
	expect_selected(&st, 2)
	click_row(&st, 4)
	expect_selected(&st, 4)
	click_row(&st, 1, COMMAND)
	expect_selected(&st, 1, 4)
	// The range starts at the last row clicked without Shift.
	click_row(&st, 3, SHIFT)
	expect_selected(&st, 1, 2, 3)
	click_row(&st, 0, SHIFT)
	expect_selected(&st, 0, 1)
	click_row(&st, 5, COMMAND)
	click_row(&st, 7, SHIFT + COMMAND)
	expect_selected(&st, 0, 1, 5, 6, 7)
	click_row(&st, 6, COMMAND)
	expect_selected(&st, 0, 1, 5, 7)
	testing.expect_value(t, st.cursor.row, 6)
	testing.expect_value(t, st.activated, nil)
	// The mouse selects when it is pressed.
	dvui.window_add_mouse_button(&st.window, .Left, .Press, {10, 50})
	selection_settle(&st)
	expect_selected(&st, 2)
	dvui.window_add_mouse_button(&st.window, .Left, .Release, {10, 150})
	selection_settle(&st)
	expect_selected(&st, 2)

	// Empty space.
	click_row(&st, 3, COMMAND, x = 170)
	expect_selected(&st, 2)
	click_row(&st, 3, x = 170)
	expect_selected(&st)
	testing.expect_value(t, st.cursor.row, 2)
	click_row(&st, 4, SHIFT)
	expect_selected(&st, 2, 3, 4)
	click_row(&st, 9)
	expect_selected(&st)

	// Two clicks in one frame.
	for row in ([?]f32{1, 3}) {
		st.window.mods = COMMAND
		dvui.window_add_mouse_button(&st.window, .Left, .Press, {10, row * 20 + 10})
		dvui.window_add_mouse_button(&st.window, .Left, .Release, {10, row * 20 + 10})
	}
	selection_settle(&st)
	st.window.mods = {}
	expect_selected(&st, 1, 3)
	// Widgets in cells do not change it.
	st.button_col = 1
	selection_settle(&st)
	click_row(&st, 5, x = 60)
	expect_selected(&st, 1, 3)
	testing.expect_value(t, st.cursor, dvui.Grid_Pos{1, 5})
}

@(test)
test_grid_selection_finger :: proc(t: ^testing.T) {
	st: Selection_Test
	selection_test_begin(&st, t, 30)
	click_row(&st, 2, button = .Touch_0)
	expect_selected(&st, 2)
	// Scrolling does not select.
	dvui.window_add_mouse_button(&st.window, .Touch_0, .Press, {10, 150})
	for y in ([?]f32{140, 120, 100}) {
		dvui.window_add_mouse_motion(&st.window, {10, y}, .Touch_0)
		run_frame(&st, selection_frame)
	}
	dvui.window_add_mouse_button(&st.window, .Touch_0, .Release, {10, 100})
	for _ in 0 ..< 50 {
		st.backend.now += 100_000_000
		run_frame(&st, selection_frame)
	}
	testing.expect(t, st.scroll.offset.y > 0)
	expect_selected(&st, 2)
	st.scroll = {}
	selection_settle(&st)
	click_row(&st, 3, button = .Touch_0, delay = 100_000_000)
	testing.expect_value(t, st.activated, nil)
	click_row(&st, 3, button = .Touch_0, delay = 100_000_000)
	testing.expect_value(t, st.activated, dvui.Grid_Pos{0, 3})
	expect_selected(&st, 3)
}

@(test)
test_grid_selection_activated :: proc(t: ^testing.T) {
	SHORT :: 100_000_000
	for activated_first in ([?]bool{false, true}) {
		st: Selection_Test
		selection_test_begin(&st, t, 30)
		st.activated_first = activated_first
		click_row(&st, 1)
		click_row(&st, 1)
		testing.expect_value(t, st.activated, nil)
		selection_settle(&st)
		click_row(&st, 2, delay = SHORT)
		click_row(&st, 3, delay = SHORT)
		testing.expect_value(t, st.activated, nil)
		click_row(&st, 3, delay = SHORT)
		testing.expect_value(t, st.activated, dvui.Grid_Pos{0, 3})
		// The third click is not another double click.
		st.activated = nil
		click_row(&st, 3, delay = SHORT)
		testing.expect_value(t, st.activated, nil)
		selection_settle(&st)
		click_row(&st, 3, COMMAND, delay = SHORT)
		click_row(&st, 3, delay = SHORT)
		testing.expect_value(t, st.activated, nil)
		selection_settle(&st)

		// The first click shows the whole row, so the mouse is then over the next one.
		st.scroll.offset.y = 15
		selection_settle(&st)
		dvui.window_add_mouse_motion(&st.window, {10, 2})
		for _ in 0 ..< 2 {
			dvui.window_add_mouse_button(&st.window, .Left, .Press, {10, 192})
			dvui.window_add_mouse_button(&st.window, .Left, .Release, {10, 192})
			selection_settle(&st, SHORT)
		}
		testing.expect_value(t, st.scroll.offset.y, 20)
		testing.expect_value(t, st.activated, dvui.Grid_Pos{0, 10})
		expect_selected(&st, 10)

		st.activated, st.unused = nil, 0
		selection_key(&st, .Enter)
		testing.expect_value(t, st.activated, dvui.Grid_Pos{0, 10})
		testing.expect_value(t, st.unused, 0)
		expect_selected(&st, 10)
	}
}

@(test)
test_grid_selection_keys :: proc(t: ^testing.T) {
	for mode in ([?]dvui.Grid_Cursor_Mode{.Cell, .Row}) {
		st: Selection_Test
		selection_test_begin(&st, t, 8)
		st.mode = mode
		// Focus itself does not select anything.
		selection_key(&st, .Tab)
		expect_selected(&st)
		selection_key(&st, .Down)
		expect_selected(&st, 1)
		selection_key(&st, .Down, SHIFT)
		selection_key(&st, .Down, SHIFT)
		expect_selected(&st, 1, 2, 3)
		selection_key(&st, .Right)
		selection_key(&st, .Left)
		expect_selected(&st, 1, 2, 3)
		st.unused = 0
		selection_key(&st, .Up, SHIFT)
		expect_selected(&st, 1, 2)

		// Rows which are not next to each other.
		selection_key(&st, .Down, CONTROL)
		selection_key(&st, .Down, CONTROL)
		expect_selected(&st, 1, 2)
		testing.expect_value(t, st.cursor.row, 4)
		selection_key(&st, .Space)
		expect_selected(&st, 1, 2, 4)
		selection_key(&st, .Down, SHIFT + CONTROL)
		expect_selected(&st, 1, 2, 4, 5)
		selection_key(&st, .Space, CONTROL)
		expect_selected(&st, 1, 2, 4)
		testing.expect_value(t, st.activated, nil)
		selection_key(&st, .Up, CONTROL)
		selection_key(&st, .Up, CONTROL)
		selection_key(&st, .Space, SHIFT)
		expect_selected(&st, 3, 4, 5)

		when ODIN_OS != .Darwin {
			selection_key(&st, .Home, CONTROL + SHIFT)
			expect_selected(&st, 0, 1, 2, 3, 4, 5)
			selection_key(&st, .End, CONTROL)
			expect_selected(&st, 7)
		}
		selection_key(&st, .A, COMMAND)
		expect_selected(&st, 0, 1, 2, 3, 4, 5, 6, 7)
		// Also when the cursor cannot move.
		st.cursor.row = 7
		selection_settle(&st)
		selection_key(&st, .Down)
		expect_selected(&st, 7)
		testing.expect_value(t, st.unused, 0)

		// The range starts at the cursor when it was moved by the application or when the order has changed.
		st.cursor.row = 3
		selection_settle(&st)
		expect_selected(&st, 7)
		selection_key(&st, .Down, SHIFT)
		expect_selected(&st, 3, 4)
		st.auto_size = true
		selection_settle(&st)
		selection_key(&st, .Down, SHIFT)
		expect_selected(&st, 4, 5)
		// The beginning of the range does not exist.
		selection_key(&st, .Down)
		resize(&st.selected, 3)
		selection_settle(&st)
		selection_key(&st, .Up, SHIFT)
		expect_selected(&st, 1, 2)
		clear(&st.selected)
		selection_settle(&st)
		selection_key(&st, .A, COMMAND)
	}
}

// Compared with a simple model. Some events come in the same frame.
@(test)
test_grid_selection_random :: proc(t: ^testing.T) {
	SCENARIOS :: #config(GRID_SELECTION_SCENARIOS, 20)
	for _ in 0 ..< SCENARIOS {
		st: Selection_Test
		rows := 1 + rand.int_max(9)
		selection_test_begin(&st, t, rows)
		selection_key(&st, .Tab)
		expected := make([]bool, rows, context.temp_allocator)
		cursor, anchor := 0, -1
		for _ in 0 ..< 60 {
			extend, control := rand.int_max(3) == 0, rand.int_max(3) == 0
			mods: dvui.Mods
			if extend do mods += SHIFT
			row := cursor
			toggle, only_cursor := control, false
			switch rand.int_max(4) {
			case 0:
				if control do mods += COMMAND
				row = rand.int_max(rows)
				pos := dvui.Point_Physical{10, f32(row * 20 + 10)}
				st.window.mods = mods
				dvui.window_add_mouse_button(&st.window, .Left, .Press, pos)
				dvui.window_add_mouse_button(&st.window, .Left, .Release, pos)
				st.window.mods = {}
			case 1, 2:
				if control do mods += CONTROL
				down := rand.int_max(2) == 0
				row = clamp(cursor + (1 if down else -1), 0, rows - 1)
				press_key(&st, .Down if down else .Up, mods)
				only_cursor = control && !extend
			case 3:
				if control do mods += CONTROL
				press_key(&st, .Space, mods)
				toggle = !extend
				control = false
			}
			if !only_cursor {
				first, last := row, row
				if anchor == -1 do anchor = cursor
				if extend do first, last = min(anchor, row), max(anchor, row)
				else do anchor = row
				for &selected, i in expected {
					inside := i >= first && i <= last
					if extend do selected = inside || (control && selected)
					else if !toggle do selected = inside
					else if inside do selected = !selected
				}
			}
			cursor = row
			if rand.int_max(3) == 0 do continue
			selection_settle(&st)
			testing.expect_value(t, st.cursor.row, cursor)
			testing.expect(t, slice.equal(st.selected[:], expected))
			if testing.failed(t) do return
		}
	}
}

@(test)
test_grid_selection_drawing :: proc(t: ^testing.T) {
	st: Selection_Test
	selection_test_begin(&st, t, 5)
	// Whether something with exactly this place is drawn.
	is_drawn :: proc(st: ^Selection_Test, r: dvui.Rect_Physical) -> bool {
		for call in st.backend.draw_calls {
			low, high := dvui.Point_Physical(max(f32)), dvui.Point_Physical(min(f32))
			for v in call.vertices {
				low = {min(low.x, v.pos.x), min(low.y, v.pos.y)}
				high = {max(high.x, v.pos.x), max(high.y, v.pos.y)}
			}
			if low == {r.x, r.y} && high == {r.x + r.w, r.y + r.h} do return true
		}
		return false
	}
	testing.expect(t, !is_drawn(&st, {50, 40, 50, 20}))
	st.selected[2] = true
	selection_settle(&st)
	for x in 0 ..< COLS do testing.expect(t, is_drawn(&st, {f32(x) * 50, 40, 50, 20}))
	// The cursor is not a selection.
	selection_key(&st, .Tab)
	testing.expect(t, !is_drawn(&st, {0, 0, 50, 20}))
}
