package tests

import "../dvui"
import "core:math/rand"
import "core:strings"
import "core:testing"

// All cells are 50x20. The viewport is 190x70, below it are the horizontal bar and a button.
@(private = "file")
Cursor_Test :: struct {
	using wt:       Widget_Test,
	mode:           dvui.Grid_Cursor_Mode,
	cursor:         dvui.Grid_Pos,
	cols, rows:     int,
	buttons:        proc(col, row: int) -> int, // How many of them are in the cell. -1 means that the cell is missing.
	call_activated: bool,
	by_columns:     bool,
	// Output.
	activated:      Maybe(dvui.Grid_Pos), // The last one.
	hovered:        Maybe(dvui.Grid_Pos), // From the last frame.
	clicks:         int, // On buttons.
	unused:         int, // Pressed keys which were left by the grid.
	focused:        Maybe([3]int), // Column, row and number of the button in the last frame.
	in_content:     bool, // The grid itself has focus.
	cell:           Maybe(dvui.Widget_Data), // At the cursor.
}

@(private = "file", deferred_in = cursor_test_end)
cursor_test_begin :: proc(ct: ^Cursor_Test, t: ^testing.T, cols, rows: int) {
	widget_test_init(ct, t)
	ct.cols, ct.rows = cols, rows
	ct.call_activated = true
	ct.buttons = proc(_, _: int) -> int {return 0}
}

@(private = "file")
cursor_test_end :: proc(ct: ^Cursor_Test, t: ^testing.T, _, _: int) {
	widget_test_end(ct, t, 1)
}

@(private = "file")
cursor_frame :: proc(wt: ^Widget_Test) {
	ct := container_of(wt, Cursor_Test, "wt")
	ct.focused, ct.hovered, ct.cell = nil, nil, nil
	button := dvui.Options {
		margin           = dvui.Rect{},
		padding          = dvui.Rect{},
		min_size_content = dvui.Size{25, 10},
		max_size_content = dvui.Size{25, 10},
		gravity_y        = 1,
	}
	button.data_out = &wt.wds[1]
	dvui.button("", opts = button)
	init := dvui.Grid_Init {
		cols        = ct.cols,
		rows        = ct.rows,
		info        = &ct.scroll,
		cursor      = &ct.cursor,
		cursor_mode = ct.mode,
	}
	wd: dvui.Widget_Data
	if dvui.grid(init, {expand = .Both, border = dvui.Rect{}, tag = "grid", data_out = &wd}) {
		first, last := dvui.grid_rows()
		first_col, last_col := dvui.grid_cols()
		cell :: proc(ct: ^Cursor_Test, col, row: int, o: dvui.Options) {
			count := ct.buttons(col, row)
			if count == -1 do return
			wd: dvui.Widget_Data
			if dvui.grid_cell(col, row, opts = {data_out = &wd}) {
				if ct.cursor == {col, row} do ct.cell = wd
				dvui.spacer({min_size_content = dvui.Size{50, 20}, rect = dvui.Rect{0, 0, 50, 20}})
				if dvui.box({dir = .Horizontal}, {min_size_content = dvui.Size{50, 20}}) {
					for i in 0 ..< count {
						o := o
						o.id_extra, o.data_out = i, &wd
						if dvui.button("", opts = o) do ct.clicks += 1
						if dvui.focused_id() == wd.id do ct.focused = [3]int{col, row, i}
					}
				}
			}
		}
		o := button
		o.gravity_y = 0
		if ct.by_columns {
			for col in first_col ..< last_col do for row in first ..< last do cell(ct, col, row, o)
		} else {
			for row in first ..< last do for col in first_col ..< last_col do cell(ct, col, row, o)
		}
		if pos, ok := dvui.grid_hovered(); ok do ct.hovered = pos
		if ct.call_activated do if pos, ok := dvui.grid_activated(); ok do ct.activated = pos
	}
	for e in dvui.events() {
		ev, is_key := e.kind.(dvui.Key_Event)
		if is_key && ev.action == .Down && !e.handled do ct.unused += 1
	}
	ct.in_content = ct.focused == nil && dvui.focused_id() != 0 && dvui.focused_id() != wt.wds[1].id
}

@(private = "file")
cursor_settle :: proc(ct: ^Cursor_Test, loc := #caller_location) {
	for _ in 0 ..< 30 {
		ct.backend.now += 100_000_000
		if !run_frame(ct, cursor_frame) {
			// Output is from a frame which is already settled.
			run_frame(ct, cursor_frame)
			return
		}
	}
	testing.fail_now(ct.t, "Frames do not settle", loc)
}

@(private = "file")
expect_key :: proc(ct: ^Cursor_Test, key: dvui.Key, mods: dvui.Mods, cursor: dvui.Grid_Pos, loc := #caller_location) {
	press_key(ct, key, mods)
	cursor_settle(ct, loc)
	testing.expect_value(ct.t, ct.cursor, cursor, loc)
	expect_shown(ct, loc)
}

@(private = "file")
expect_shown :: proc(ct: ^Cursor_Test, loc := #caller_location) {
	// Without the cell its place is not known.
	cell, ok := ct.cell.?
	if !ok do return
	r := cell.rect_scale.r
	testing.expect(ct.t, r.y >= 10 && r.y + r.h <= 10 + ct.scroll.viewport_size.h, "Row is not visible", loc = loc)
	if ct.mode == .Row do return
	testing.expect(ct.t, r.x >= 0 && r.x + r.w <= ct.scroll.viewport_size.w, "Column is not visible", loc = loc)
}

@(private = "file")
click :: proc(ct: ^Cursor_Test, pos: dvui.Point_Physical, button := dvui.Mouse_Button.Left) {
	dvui.window_add_mouse_motion(&ct.window, pos, button if button != .Left else .None)
	dvui.window_add_mouse_button(&ct.window, button, .Press, pos)
	dvui.window_add_mouse_button(&ct.window, button, .Release, pos)
}

@(test)
test_grid_cursor_keys :: proc(t: ^testing.T) {
	ROWS :: 1_000_000
	ct: Cursor_Test
	cursor_test_begin(&ct, t, 10, ROWS)
	cursor_settle(&ct)
	testing.expect_value(t, ct.scroll.viewport_size, dvui.Size{190, 80})
	control :: dvui.Mods{.Left_Control}
	expect_key(&ct, .Tab, {}, {0, 0})
	expect_key(&ct, .Tab, {}, {0, 0})
	testing.expect(t, ct.in_content)
	expect_key(&ct, .Up, {}, {0, 0})
	expect_key(&ct, .Left, {}, {0, 0})
	expect_key(&ct, .Right, {}, {1, 0})
	expect_key(&ct, .Down, {.Left_Shift}, {1, 1})
	expect_key(&ct, .Page_Down, {}, {1, 5})
	expect_key(&ct, .Page_Down, {}, {1, 9})
	expect_key(&ct, .Page_Up, {}, {1, 5})
	expect_key(&ct, .Page_Up, {}, {1, 1})
	expect_key(&ct, .Page_Up, {}, {1, 0})
	when ODIN_OS != .Darwin {
		expect_key(&ct, .End, {}, {9, 0})
		expect_key(&ct, .End, control, {9, ROWS - 1})
		expect_key(&ct, .Down, {}, {9, ROWS - 1})
		expect_key(&ct, .Page_Down, {}, {9, ROWS - 1})
		expect_key(&ct, .Home, {}, {0, ROWS - 1})
		expect_key(&ct, .Home, control, {0, 0})
	}
	// Tab goes to the next row and never leaves the grid in the middle.
	ct.cursor = {9, 500}
	expect_key(&ct, .Tab, {}, {0, 501})
	expect_key(&ct, .Tab, {.Left_Shift}, {9, 500})
	// More keys in one frame.
	for _ in 0 ..< 3 do press_key(&ct, .Down)
	expect_key(&ct, .Left, {}, {8, 503})
	// Other modifiers belong to the application.
	ct.unused = 0
	expect_key(&ct, .Down, {.Left_Alt}, {8, 503})
	testing.expect_value(t, ct.unused, 1)

	expect_key(&ct, .Enter, {}, {8, 503})
	testing.expect_value(t, ct.activated, dvui.Grid_Pos{8, 503})
	testing.expect_value(t, ct.unused, 1)
	ct.call_activated, ct.activated = false, nil
	expect_key(&ct, .Enter, {}, {8, 503})
	testing.expect_value(t, ct.unused, 2)

	// Scrolling does not move the cursor, but the next key returns to it.
	dvui.scroll_to(&ct.scroll, 5000)
	cursor_settle(&ct)
	testing.expect_value(t, ct.scroll.offset.y, 5000)
	testing.expect_value(t, ct.cursor, dvui.Grid_Pos{8, 503})
	expect_key(&ct, .Up, {}, {8, 502})

	// Tab leaves the grid after the last cell and Control+Tab from anywhere.
	expect_key(&ct, .Tab, control, {8, 502})
	testing.expect_value(t, ct.window.focused, 0)
	expect_key(&ct, .Tab, {}, {8, 502})
	testing.expect_value(t, ct.window.focused, ct.wds[1].id)
	ct.cursor = {9, ROWS - 1}
	expect_key(&ct, .Tab, {}, {9, ROWS - 1})
	testing.expect(t, ct.in_content)
	press_key(&ct, .Tab)
	cursor_settle(&ct)
	testing.expect_value(t, ct.window.focused, 0)
	ct.cursor = {}
	press_key(&ct, .Tab, {.Left_Shift})
	expect_key(&ct, .Tab, {.Left_Shift}, {0, 0})
	testing.expect_value(t, ct.window.focused, ct.wds[1].id)
}

@(test)
test_grid_cursor_from_application :: proc(t: ^testing.T) {
	ct: Cursor_Test
	cursor_test_begin(&ct, t, 10, 1000)
	ct.buttons = proc(_, _: int) -> int {return 1}
	// Also in the first frame and when the sizes are not known yet.
	ct.cursor = {8, 700}
	cursor_settle(&ct)
	expect_shown(&ct)
	testing.expect_value(t, ct.window.focused, 0)
	press_key(&ct, .Tab)
	expect_key(&ct, .Tab, {}, {8, 700})
	testing.expect_value(t, ct.focused, [3]int{8, 700, 0})

	// Focus moves with it.
	ct.cursor = {1, 3}
	cursor_settle(&ct)
	expect_shown(&ct)
	testing.expect_value(t, ct.focused, [3]int{1, 3, 0})

	// Rows with the cursor were removed.
	ct.rows = 2
	cursor_settle(&ct)
	testing.expect_value(t, ct.cursor, dvui.Grid_Pos{1, 1})
	testing.expect_value(t, ct.focused, [3]int{1, 1, 0})
	ct.rows = 0
	cursor_settle(&ct)
	testing.expect_value(t, ct.cursor, dvui.Grid_Pos{1, 0})
	testing.expect(t, ct.in_content)
	ct.rows = 10
	cursor_settle(&ct)
	testing.expect_value(t, ct.focused, [3]int{1, 0, 0})

	// Focus can be set by the application.
	dvui.window_add_key(&ct.window, .Tab, .Down, {.Left_Control})
	cursor_settle(&ct)
	testing.expect_value(t, ct.window.focused, 0)
	focus_frame :: proc(wt: ^Widget_Test) {
		cursor_frame(wt)
		dvui.focus_set(dvui.tag_get("grid").id)
	}
	run_frame(&ct, focus_frame)
	cursor_settle(&ct)
	testing.expect_value(t, ct.focused, [3]int{1, 0, 0})
}

@(test)
test_grid_cursor_mouse :: proc(t: ^testing.T) {
	ct: Cursor_Test
	cursor_test_begin(&ct, t, 10, 100)
	// Cells with a button have also empty space.
	ct.buttons = proc(col, _: int) -> int {return 1 if col == 2 else 0}
	cursor_settle(&ct)
	click(&ct, {60, 35})
	cursor_settle(&ct)
	testing.expect_value(t, ct.activated, dvui.Grid_Pos{1, 1})
	testing.expect_value(t, ct.cursor, dvui.Grid_Pos{1, 1})
	testing.expect_value(t, ct.hovered, dvui.Grid_Pos{1, 1})
	testing.expect(t, ct.in_content)

	// The button is used instead of the cell, but the cursor comes too.
	ct.activated = nil
	click(&ct, {110, 55})
	cursor_settle(&ct)
	testing.expect_value(t, ct.clicks, 1)
	testing.expect_value(t, ct.activated, nil)
	testing.expect_value(t, ct.cursor, dvui.Grid_Pos{2, 2})
	testing.expect_value(t, ct.focused, [3]int{2, 2, 0})
	testing.expect_value(t, ct.hovered, dvui.Grid_Pos{2, 2})
	// Focus goes to the button also from the empty space next to it.
	click(&ct, {140, 35})
	cursor_settle(&ct)
	testing.expect_value(t, ct.activated, dvui.Grid_Pos{2, 1})
	testing.expect_value(t, ct.focused, [3]int{2, 1, 0})
	testing.expect_value(t, ct.clicks, 1)

	// The mouse was released over another cell.
	ct.activated = nil
	dvui.window_add_mouse_button(&ct.window, .Left, .Press, {10, 15})
	cursor_settle(&ct)
	testing.expect_value(t, ct.cursor, dvui.Grid_Pos{0, 0})
	dvui.window_add_mouse_button(&ct.window, .Left, .Release, {10, 35})
	cursor_settle(&ct)
	testing.expect_value(t, ct.activated, nil)
	testing.expect_value(t, ct.cursor, dvui.Grid_Pos{0, 0})

	// A partially visible cell is shown after a click and nothing is under rows.
	ct.scroll.offset.y = 10
	click(&ct, {10, 15})
	cursor_settle(&ct)
	testing.expect_value(t, ct.activated, dvui.Grid_Pos{0, 0})
	testing.expect_value(t, ct.scroll.offset.y, 0)
	ct.rows, ct.activated = 2, nil
	ct.cursor = {1, 1}
	click(&ct, {10, 60})
	cursor_settle(&ct)
	testing.expect_value(t, ct.activated, nil)
	testing.expect_value(t, ct.hovered, nil)
	testing.expect_value(t, ct.cursor, dvui.Grid_Pos{1, 1})
	dvui.window_add_mouse_motion(&ct.window, {10, 5})
	cursor_settle(&ct)
	testing.expect_value(t, ct.hovered, nil)
}

@(test)
test_grid_cursor_finger :: proc(t: ^testing.T) {
	ct: Cursor_Test
	cursor_test_begin(&ct, t, 10, 100)
	ct.buttons = proc(col, _: int) -> int {return 1 if col == 2 else 0}
	cursor_settle(&ct)
	click(&ct, {60, 35}, .Touch_0)
	cursor_settle(&ct)
	testing.expect_value(t, ct.activated, dvui.Grid_Pos{1, 1})
	testing.expect_value(t, ct.cursor, dvui.Grid_Pos{1, 1})
	testing.expect_value(t, ct.hovered, nil)

	// Scrolling, also when it returns back or starts over a button.
	ct.activated = nil
	for x, i in ([?]f32{60, 110}) {
		dvui.window_add_mouse_button(&ct.window, .Touch_0, .Press, {x, 75})
		run_frame(&ct, cursor_frame)
		for y in ([?]f32{65, 55, 45}) {
			dvui.window_add_mouse_motion(&ct.window, {x, y}, .Touch_0)
			run_frame(&ct, cursor_frame)
		}
		testing.expect(t, ct.scroll.offset.y >= 20)
		dvui.window_add_mouse_motion(&ct.window, {x, 75}, .Touch_0)
		dvui.window_add_mouse_button(&ct.window, .Touch_0, .Release, {x, 75})
		cursor_settle(&ct)
		testing.expect_value(t, ct.activated, nil)
		testing.expect_value(t, ct.clicks, 0)
		// The button takes focus immediately.
		testing.expect_value(t, ct.cursor, dvui.Grid_Pos{1, 1} if i == 0 else dvui.Grid_Pos{2, 3})
	}
}

@(test)
test_grid_cursor_rows :: proc(t: ^testing.T) {
	for by_columns in ([?]bool{false, true}) {
		ct: Cursor_Test
		cursor_test_begin(&ct, t, 10, 100)
		ct.mode = .Row
		ct.by_columns = by_columns
		ct.buttons = proc(col, row: int) -> int {return 1 if (col == 0 || col == 2) && row > 0 else 0}
		cursor_settle(&ct)
		press_key(&ct, .Tab)
		expect_key(&ct, .Tab, {}, {0, 0})
		testing.expect(t, ct.in_content)
		expect_key(&ct, .Down, {}, {0, 1})
		testing.expect(t, ct.in_content)
		expect_key(&ct, .Enter, {}, {0, 1})
		testing.expect_value(t, ct.activated, dvui.Grid_Pos{0, 1})
		// Other arrows scroll.
		expect_key(&ct, .Right, {}, {0, 1})
		testing.expect_value(t, ct.scroll.offset.x, 20)

		expect_key(&ct, .Tab, {}, {0, 1})
		testing.expect_value(t, ct.focused, [3]int{0, 1, 0})
		expect_key(&ct, .Space, {}, {0, 1})
		testing.expect_value(t, ct.clicks, 1)
		expect_key(&ct, .Tab, {}, {2, 1})
		testing.expect_value(t, ct.focused, [3]int{2, 1, 0})
		expect_key(&ct, .Tab, {.Left_Shift}, {0, 1})
		testing.expect_value(t, ct.focused, [3]int{0, 1, 0})
		expect_key(&ct, .Tab, {.Left_Shift}, {0, 1})
		testing.expect(t, ct.in_content)
		press_key(&ct, .Tab)
		press_key(&ct, .Tab)
		cursor_settle(&ct)
		press_key(&ct, .Tab)
		cursor_settle(&ct)
		testing.expect_value(t, ct.window.focused, 0)
		press_key(&ct, .Tab, {.Left_Shift})
		press_key(&ct, .Tab, {.Left_Shift})
		cursor_settle(&ct)
		testing.expect_value(t, ct.window.focused, ct.wds[1].id)

		// The focused button is scrolled away.
		press_key(&ct, .Tab)
		cursor_settle(&ct)
		press_key(&ct, .Tab)
		cursor_settle(&ct)
		testing.expect_value(t, ct.focused.?.y, 1)
		dvui.scroll_to(&ct.scroll, 1000)
		cursor_settle(&ct)
		testing.expect(t, ct.in_content)
		testing.expect_value(t, ct.scroll.offset.y, 1000)
		row := ct.cursor.row
		expect_key(&ct, .Page_Down, {}, {ct.cursor.col, row + 4})
		expect_key(&ct, .End, {}, {ct.cursor.col, 99})
		expect_key(&ct, .Home, {}, {ct.cursor.col, 0})
	}
}

// Compared with a simple model. Some cells are missing and others have up to two buttons.
@(test)
test_grid_cursor_random :: proc(t: ^testing.T) {
	SCENARIOS :: #config(GRID_CURSOR_SCENARIOS, 20)
	buttons :: proc(col, row: int) -> int {return (col * 7 + row * 5 + col * row) % 4 - 1}
	for _ in 0 ..< SCENARIOS {
		ct: Cursor_Test
		cols, rows := 1 + rand.int_max(8), 1 + rand.int_max(30)
		cursor_test_begin(&ct, t, cols, rows)
		ct.buttons = buttons
		ct.by_columns = rand.int_max(2) == 0
		cursor_settle(&ct)
		press_key(&ct, .Tab)
		cursor_settle(&ct)
		press_key(&ct, .Tab)
		cursor_settle(&ct)
		cell, button := 0, 0
		for _ in 0 ..< 60 {
			previous := cell
			col, row := cell % cols, cell / cols
			switch rand.int_max(7) {
			case 0:
				press_key(&ct, .Left)
				col = max(0, col - 1)
			case 1:
				press_key(&ct, .Right)
				col = min(cols - 1, col + 1)
			case 2:
				press_key(&ct, .Up)
				row = max(0, row - 1)
			case 3:
				press_key(&ct, .Down)
				row = min(rows - 1, row + 1)
			case 4:
				if button + 1 < buttons(col, row) {
					button += 1
				} else if cell + 1 < cols * rows {
					col, row = (cell + 1) % cols, (cell + 1) / cols
				} else {
					continue
				}
				press_key(&ct, .Tab)
			case 5:
				if button > 0 {
					button -= 1
				} else if cell > 0 {
					col, row = (cell - 1) % cols, (cell - 1) / cols
					press_key(&ct, .Tab, {.Left_Shift})
					cell = row * cols + col
					previous = cell
					button = max(0, buttons(col, row) - 1)
					break
				} else {
					continue
				}
				press_key(&ct, .Tab, {.Left_Shift})
			case 6:
				// Scrolling away and back must not move the cursor or fight with the user.
				dvui.scroll_to_fraction(&ct.scroll, rand.float32())
				offset := ct.scroll.offset
				cursor_settle(&ct)
				testing.expect_value(t, ct.scroll.offset, offset)
				testing.expect_value(t, ct.cursor, dvui.Grid_Pos{col, row})
				ct.cursor = {rand.int_max(cols), rand.int_max(rows)}
				if ct.cursor == {col, row} do ct.cursor = {0, 0} if cell != 0 else {cols - 1, rows - 1}
				cursor_settle(&ct)
				col, row = ct.cursor.col, ct.cursor.row
				previous = -1
				button = 0
				if focused, ok := ct.focused.?; ok do button = focused.z // Either end of the cell.
			}
			cell = row * cols + col
			if cell != previous && previous != -1 do button = 0
			cursor_settle(&ct)
			testing.expect_value(t, ct.cursor, dvui.Grid_Pos{col, row})
			expect_shown(&ct)
			focused: Maybe([3]int)
			if buttons(col, row) > 0 do focused = [3]int{col, row, button}
			testing.expect_value(t, ct.focused, focused)
			testing.expect_value(t, ct.in_content, focused == nil)
			if testing.failed(t) do return
		}
	}
}

@(test)
test_grid_cursor_missing_cell :: proc(t: ^testing.T) {
	ct: Cursor_Test
	cursor_test_begin(&ct, t, 3, 3)
	ct.buttons = proc(col, row: int) -> int {return -1 if col == 1 && row == 1 else 0}
	cursor_settle(&ct)
	ct.cursor = {1, 1}
	is_drawn :: proc(ct: ^Cursor_Test) -> bool {
		for call in ct.backend.draw_calls {
			low, high := dvui.Point_Physical(max(f32)), dvui.Point_Physical(min(f32))
			for v in call.vertices {
				low = {min(low.x, v.pos.x), min(low.y, v.pos.y)}
				high = {max(high.x, v.pos.x), max(high.y, v.pos.y)}
			}
			if low == {50, 30} && high == {100, 50} do return true
		}
		return false
	}
	cursor_settle(&ct)
	testing.expect(t, !is_drawn(&ct))
	press_key(&ct, .Tab)
	expect_key(&ct, .Tab, {}, {1, 1})
	testing.expect(t, is_drawn(&ct))
}

// Keys which text_entry does not need move the cursor.
@(test)
test_grid_cursor_text_entry :: proc(t: ^testing.T) {
	Entry_Test :: struct {
		using wt: Widget_Test,
		texts:    [2]strings.Builder,
	}
	et: Entry_Test
	widget_test_begin(&et, t)
	defer for &text in et.texts do strings.builder_destroy(&text)
	frame :: proc(wt: ^Widget_Test) {
		et := container_of(wt, Entry_Test, "wt")
		if dvui.grid({cols = 2, rows = 1}) {
			for col in 0 ..< 2 {
				if dvui.grid_cell(col, 0) {
					dvui.text_entry(&et.texts[col], opts = {data_out = &et.wds[col]})
				}
			}
		}
	}
	settle(&et, frame)
	press_key(&et, .Tab)
	settle(&et, frame)
	testing.expect_value(t, et.window.focused, et.wds[0].id)
	// There is no other row, so writing continues after the arrow.
	for text in ([?]string{"a", "b"}) {
		dvui.window_add_text(&et.window, text)
		press_key(&et, .Down)
	}
	settle(&et, frame)
	testing.expect_value(t, strings.to_string(et.texts[0]), "ab")
	press_key(&et, .Tab)
	settle(&et, frame)
	testing.expect_value(t, et.window.focused, et.wds[1].id)
	press_key(&et, .Tab, {.Left_Shift})
	settle(&et, frame)
	testing.expect_value(t, et.window.focused, et.wds[0].id)
	press_key(&et, .Tab, {.Left_Control})
	settle(&et, frame)
	testing.expect_value(t, et.window.focused, 0)
}
