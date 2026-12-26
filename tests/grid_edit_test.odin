package tests

import "../dvui"
import "core:fmt"
import "core:math/rand"
import "core:slice"
import "core:strings"
import "core:testing"

@(private = "file")
EDIT_ROWS :: 30

@(private = "file")
Edit_Column :: enum {
	Name,
	Digits, // No other characters are allowed.
	Button, // Cannot be edited.
	Entry, // Ordinary text_entry.
	Note, // Multiline.
}

@(private = "file")
Edit_Test :: struct {
	using wt:    Widget_Test,
	mode:        dvui.Grid_Cursor_Mode,
	select_rows: bool,
	cursor:      dvui.Grid_Pos,
	texts:       [EDIT_ROWS][Edit_Column]string,
	order:       [EDIT_ROWS]int, // Which row of texts is shown.
	entry:       strings.Builder,
	reject:      bool, // Do not store changes.
	button:      bool, // Also next to the name.
	only_texts:  bool, // Other columns are empty.
	// Output.
	changes:     int,
	clicks:      int,
	activated:   Maybe(dvui.Grid_Pos), // The last one.
	unused:      int, // Pressed keys which were left by the grid.
	cells:       map[dvui.Grid_Pos]dvui.Widget_Data, // From the last frame.
}

@(private = "file", deferred_in = edit_test_end)
edit_test_begin :: proc(et: ^Edit_Test, t: ^testing.T) {
	widget_test_init(et, t)
	et.backend.pixel_size, et.backend.window_size = {600, 200}, {600, 200}
	for &row, i in et.texts {
		et.order[i] = i
		row[.Name] = strings.clone(fmt.tprintf("name %v", i))
		row[.Digits] = strings.clone(fmt.tprint(i * 10))
		row[.Note] = strings.clone("note")
	}
	edit_settle(et)
}

@(private = "file")
edit_test_end :: proc(et: ^Edit_Test, t: ^testing.T) {
	for row in et.texts do for text in row do delete(text)
	strings.builder_destroy(&et.entry)
	delete(et.cells)
	widget_test_end(et, t, 1)
}

@(private = "file")
edit_frame :: proc(wt: ^Widget_Test) {
	et := container_of(wt, Edit_Test, "wt")
	clear(&et.cells)
	init := dvui.Grid_Init {
		cols        = len(Edit_Column),
		rows        = EDIT_ROWS,
		info        = &et.scroll,
		cursor      = &et.cursor,
		cursor_mode = et.mode,
		select_rows = et.select_rows,
	}
	wd: dvui.Widget_Data
	if dvui.grid(init, {expand = .Both, tag = "grid"}) {
		first, last := dvui.grid_rows()
		for row in first ..< last {
			key := et.order[row]
			for col in Edit_Column {
				o := dvui.Options{data_out = &wd}
				if col == .Note do o.max_size_content = dvui.Size{60, dvui.UNLIMITED}
				if dvui.grid_cell(int(col), row, {key = key}, o) {
					et.cells[{int(col), row}] = wd
					text := &et.texts[key][col]
					switch col {
					case .Name, .Digits, .Note:
						init := dvui.Grid_Edit_Init {
							multiline          = col == .Note,
							allowed_characters = "0123456789" if col == .Digits else "",
						}
						if dvui.box({dir = .Horizontal}, {expand = .Both}) {
							if col == .Name && et.button do if dvui.button("") do et.clicks += 1
							if new_text, ok := dvui.grid_editable(text^, init); ok {
								et.changes += 1
								if !et.reject {
									delete(text^)
									text^ = strings.clone(new_text)
								}
							}
						}
					case .Button:
						if !et.only_texts do if dvui.button("") do et.clicks += 1
					case .Entry:
						if row == 0 && !et.only_texts do dvui.text_entry(&et.entry)
					}
				}
			}
		}
		if pos, ok := dvui.grid_activated(); ok do et.activated = pos
		if et.select_rows do _, _ = dvui.grid_selection_changed()
	}
	for e in dvui.events() {
		ev, is_key := e.kind.(dvui.Key_Event)
		if is_key && ev.action == .Down && !e.handled do et.unused += 1
	}
}

@(private = "file")
edit_settle :: proc(et: ^Edit_Test, loc := #caller_location) {
	for _ in 0 ..< 100 {
		et.backend.now += 1_000_000_000
		if !run_frame(et, edit_frame) do return
	}
	testing.fail_now(et.t, "Frames do not settle", loc)
}

@(private = "file")
edit_key :: proc(et: ^Edit_Test, key: dvui.Key, mods: dvui.Mods = {}, loc := #caller_location) {
	press_key(et, key, mods)
	edit_settle(et, loc)
}

@(private = "file")
edit_write :: proc(et: ^Edit_Test, text: string, loc := #caller_location) {
	// Text comes only when it is requested.
	testing.expect(et.t, et.backend.text_input != nil, "Nobody wants text", loc = loc)
	dvui.window_add_text(&et.window, text)
	edit_settle(et, loc)
}

@(private = "file")
edit_click :: proc(et: ^Edit_Test, pos: dvui.Grid_Pos, button := dvui.Mouse_Button.Left, loc := #caller_location) {
	r := et.cells[pos].rect_scale.r
	center := dvui.Point_Physical{r.x + r.w / 2, r.y + r.h / 2}
	dvui.window_add_mouse_motion(&et.window, center, button if button != .Left else .None)
	for action in ([?]dvui.Mouse_Action{.Press, .Release}) {
		dvui.window_add_mouse_button(&et.window, button, action, center)
		// A finger must not be held.
		if button == .Left || action == .Release do edit_settle(et, loc)
	}
}

@(private = "file")
expect_edit :: proc(
	et: ^Edit_Test,
	row: int,
	col: Edit_Column,
	text: string,
	cursor: dvui.Grid_Pos,
	changes: int,
	loc := #caller_location,
) {
	testing.expect_value(et.t, et.texts[row][col], text, loc)
	testing.expect_value(et.t, et.cursor, cursor, loc)
	testing.expect_value(et.t, et.changes, changes, loc)
}

@(private = "file")
SHIFT :: dvui.Mods{.Left_Shift}

@(private = "file")
COMMAND :: dvui.Mods{.Left_Command} when ODIN_OS == .Darwin else dvui.Mods{.Left_Control}

@(test)
test_grid_editable_keys :: proc(t: ^testing.T) {
	et: Edit_Test
	edit_test_begin(&et, t)
	testing.expect_value(t, et.backend.text_input, nil)
	edit_key(&et, .Tab)
	// Enter edits the text from its end and then it goes to the next row.
	edit_key(&et, .Enter)
	edit_write(&et, "!")
	expect_edit(&et, 0, .Name, "name 0", {0, 0}, 0)
	edit_key(&et, .Enter)
	expect_edit(&et, 0, .Name, "name 0!", {0, 1}, 1)
	testing.expect_value(t, et.activated, nil)
	// Writing replaces the text.
	edit_write(&et, "a")
	edit_write(&et, "b")
	edit_key(&et, .Enter, SHIFT)
	expect_edit(&et, 1, .Name, "ab", {0, 0}, 2)
	// Escape returns the original text.
	edit_key(&et, .F2)
	edit_write(&et, "?")
	edit_key(&et, .Escape)
	expect_edit(&et, 0, .Name, "name 0!", {0, 0}, 2)
	// The same text is not a change.
	edit_key(&et, .Enter)
	edit_write(&et, "?")
	edit_key(&et, .Backspace)
	edit_key(&et, .Enter)
	expect_edit(&et, 0, .Name, "name 0!", {0, 1}, 2)

	// Keys which are not needed for a single line move the cursor and confirm the text.
	edit_write(&et, "x")
	edit_key(&et, .Left)
	edit_write(&et, "w")
	edit_key(&et, .Down)
	expect_edit(&et, 1, .Name, "wx", {0, 2}, 3)
	edit_write(&et, "y")
	edit_key(&et, .Tab)
	expect_edit(&et, 2, .Name, "y", {1, 2}, 4)
	edit_write(&et, "7")
	edit_key(&et, .Tab, SHIFT)
	expect_edit(&et, 2, .Digits, "7", {0, 2}, 5)

	// Delete does not start editing.
	edit_key(&et, .Delete)
	expect_edit(&et, 2, .Name, "", {0, 2}, 6)
	edit_key(&et, .Backspace)
	expect_edit(&et, 2, .Name, "", {0, 2}, 6)
	edit_key(&et, .Down)
	expect_edit(&et, 2, .Name, "", {0, 3}, 6)

	// The space bar and characters which are not allowed do nothing.
	edit_key(&et, .Right)
	press_key(&et, .Space)
	edit_write(&et, " ")
	edit_write(&et, "x")
	edit_key(&et, .Right)
	expect_edit(&et, 3, .Digits, "30", {2, 3}, 6)
	testing.expect_value(t, et.backend.text_input, nil)
	testing.expect_value(t, et.activated, nil)

	// Shortcuts of the application do not react to writing.
	et.unused = 0
	edit_key(&et, .Left)
	press_key(&et, .A)
	press_key(&et, .N5)
	edit_write(&et, "5")
	press_key(&et, .N5)
	edit_write(&et, "5")
	testing.expect_value(t, et.unused, 0)
	edit_key(&et, .F5)
	testing.expect_value(t, et.unused, 1)
	// Control with Tab leaves the grid.
	edit_key(&et, .Tab, {.Left_Control})
	expect_edit(&et, 3, .Digits, "55", {1, 3}, 7)
	testing.expect_value(t, et.window.focused, 0)

	// The application does not have to accept the text.
	et.reject = true
	edit_key(&et, .Tab)
	edit_write(&et, "6")
	edit_key(&et, .Enter)
	expect_edit(&et, 3, .Digits, "55", {1, 4}, 8)
}

@(test)
test_grid_editable_multiline :: proc(t: ^testing.T) {
	et: Edit_Test
	edit_test_begin(&et, t)
	et.cursor = {int(Edit_Column.Note), 1}
	edit_key(&et, .Tab)
	// The held key which started editing does not write or finish it.
	dvui.window_add_key(&et.window, .Enter, .Down)
	edit_settle(&et)
	dvui.window_add_key(&et.window, .Enter, .Repeat)
	edit_settle(&et)
	dvui.window_add_key(&et.window, .Enter, .Up)
	edit_key(&et, .Enter, COMMAND)
	edit_write(&et, "b")
	edit_key(&et, .Up)
	edit_write(&et, "a")
	edit_key(&et, .Enter)
	expect_edit(&et, 1, .Note, "naote\nb", {4, 2}, 1)
	testing.expect(t, et.cells[{4, 1}].rect.h > et.cells[{4, 2}].rect.h, "The row did not get higher")
}

@(test)
test_grid_editable_mouse :: proc(t: ^testing.T) {
	et: Edit_Test
	edit_test_begin(&et, t)
	edit_click(&et, {0, 1})
	edit_write(&et, "!")
	// Clicking on another cell confirms the text and starts editing there.
	edit_click(&et, {1, 2})
	expect_edit(&et, 1, .Name, "name 1!", {1, 2}, 1)
	edit_write(&et, "5")
	edit_click(&et, {2, 0})
	expect_edit(&et, 2, .Digits, "205", {2, 0}, 2)
	testing.expect_value(t, et.clicks, 1)
	testing.expect_value(t, et.activated, nil)
	// Clicking into the edited text only moves the cursor.
	edit_click(&et, {0, 2})
	edit_write(&et, "!")
	edit_click(&et, {0, 2})
	edit_write(&et, "?")
	edit_key(&et, .Enter)
	testing.expect_value(t, et.changes, 3)
	testing.expect_value(t, len(et.texts[2][.Name]), len("name 2!?"))
	// A tap edits too, but writing cannot be started after it.
	edit_click(&et, {2, 0}, .Touch_0)
	edit_key(&et, .Left)
	testing.expect_value(t, et.backend.text_input, nil)
	edit_click(&et, {0, 3}, .Touch_0)
	edit_write(&et, "!")
	edit_key(&et, .Enter)
	expect_edit(&et, 3, .Name, "name 3!", {0, 4}, 4)

	// With selection of rows it needs a double click.
	et.select_rows = true
	et.backend.now += 10_000_000_000
	edit_click(&et, {0, 1})
	testing.expect(t, et.window.focused != 0)
	edit_key(&et, .Escape)
	edit_key(&et, .Down)
	testing.expect_value(t, et.cursor, dvui.Grid_Pos{0, 2})
	r := et.cells[{0, 3}].rect_scale.r
	for _ in 0 ..< 2 {
		dvui.window_add_mouse_button(&et.window, .Left, .Press, {r.x + 5, r.y + 5})
		dvui.window_add_mouse_button(&et.window, .Left, .Release, {r.x + 5, r.y + 5})
	}
	edit_settle(&et)
	edit_write(&et, "!")
	edit_key(&et, .Enter)
	expect_edit(&et, 3, .Name, "name 3!!", {0, 4}, 5)
}

@(test)
test_grid_editable_rows :: proc(t: ^testing.T) {
	et: Edit_Test
	edit_test_begin(&et, t)
	et.mode = .Row
	et.cursor = {2, 1}
	edit_key(&et, .Tab)
	// Enter is for the whole row.
	testing.expect_value(t, et.backend.text_input, nil)
	edit_key(&et, .Tab, SHIFT)
	edit_key(&et, .Tab)
	edit_key(&et, .Enter)
	testing.expect_value(t, et.activated, dvui.Grid_Pos{2, 1})
	edit_key(&et, .Delete)
	// The first cell which can be edited.
	edit_key(&et, .F2)
	edit_write(&et, "!")
	edit_key(&et, .Enter)
	expect_edit(&et, 1, .Name, "name 1!", {0, 1}, 1)
	// Clicks belong to cells.
	edit_click(&et, {1, 2})
	edit_write(&et, "1")
	edit_key(&et, .Enter)
	expect_edit(&et, 2, .Digits, "201", {1, 2}, 2)
	edit_key(&et, .F2)
	edit_write(&et, "2")
	edit_key(&et, .Down)
	expect_edit(&et, 2, .Digits, "2012", {1, 3}, 3)

	// Nothing can be edited without a cursor.
	et.mode = .None
	et.activated = nil
	edit_click(&et, {0, 2})
	testing.expect_value(t, et.backend.text_input, nil)
	testing.expect_value(t, et.activated, nil)
}

@(test)
test_grid_editable_scroll :: proc(t: ^testing.T) {
	et: Edit_Test
	edit_test_begin(&et, t)
	edit_key(&et, .Tab)
	edit_write(&et, "a")
	// The cell is not made any more, but the text is not lost.
	dvui.scroll_to(&et.scroll, max(f64))
	edit_settle(&et)
	expect_edit(&et, 0, .Name, "a", {0, 0}, 1)
	testing.expect_value(t, et.scroll.offset.y, dvui.scroll_max(et.scroll, .Vertical))
	testing.expect(t, {0, 0} not_in et.cells)
	// Writing returns to it.
	edit_write(&et, "b")
	testing.expect_value(t, et.scroll.offset.y, 0)
	edit_write(&et, "c")
	dvui.window_add_mouse_motion(&et.window, {10, 100})
	dvui.window_add_mouse_wheel(&et.window, .Vertical, 5)
	edit_settle(&et)
	expect_edit(&et, 0, .Name, "bc", {0, 0}, 2)
	testing.expect(t, et.scroll.offset.y > 0)
	edit_key(&et, .Enter)
	edit_write(&et, "d")
	edit_key(&et, .Enter)
	expect_edit(&et, 0, .Name, "bcd", {0, 1}, 3)

	// Editing stays in the row which moved.
	edit_write(&et, "e")
	slice.swap(et.order[:], 1, 3)
	edit_settle(&et)
	edit_write(&et, "f")
	edit_key(&et, .Enter)
	expect_edit(&et, 1, .Name, "ef", {0, 4}, 4)
}

@(test)
test_grid_editable_composition :: proc(t: ^testing.T) {
	et: Edit_Test
	edit_test_begin(&et, t)
	edit_key(&et, .Tab)
	before := et.backend.text_input.?
	// For example a dead key.
	dvui.window_add_composition(&et.window, "ˇ", {2, 2})
	for _ in 0 ..< 3 {
		run_frame(&et, edit_frame)
		// The operating system must not cancel it.
		input := et.backend.text_input.?
		testing.expect_value(t, input.id, before.id)
		testing.expect_value(t, input.multiline, before.multiline)
		testing.expect(t, !input.reset)
	}
	dvui.window_add_composition(&et.window, "", {})
	edit_write(&et, "ď")
	edit_key(&et, .Enter)
	expect_edit(&et, 0, .Name, "ď", {0, 1}, 1)
}

// Tab from any text_entry in a cell goes to the next cell.
@(test)
test_grid_text_entry_tab :: proc(t: ^testing.T) {
	et: Edit_Test
	edit_test_begin(&et, t)
	et.cursor = {int(Edit_Column.Entry), 0}
	edit_key(&et, .Tab)
	dvui.window_add_text(&et.window, "a")
	press_key(&et, .Tab)
	dvui.window_add_text(&et.window, "b")
	press_key(&et, .Tab)
	edit_settle(&et)
	testing.expect_value(t, strings.to_string(et.entry), "a")
	expect_edit(&et, 0, .Note, "b", {0, 1}, 1)

	// Another widget in the cell is before the next cell.
	et.button = true
	edit_settle(&et)
	et.cursor = {0, 2}
	edit_settle(&et)
	edit_key(&et, .F2)
	edit_write(&et, "!")
	edit_key(&et, .Tab)
	edit_key(&et, .Space)
	expect_edit(&et, 2, .Name, "name 2!", {0, 2}, 2)
	testing.expect_value(t, et.clicks, 1)
	edit_key(&et, .Tab)
	testing.expect_value(t, et.cursor, dvui.Grid_Pos{1, 2})
}

// The result does not depend on how many events come in one frame.
@(test)
test_grid_editable_random :: proc(t: ^testing.T) {
	context.random_generator = rand.default_random_generator()
	keys := [?]dvui.Key {
		.Enter, .Tab, .Escape, .Delete, .Backspace, .F2, .Left, .Right, .Up, .Down, .Page_Down, .Page_Up,
	}
	for seed in 0 ..< 60 {
		slow, fast: Edit_Test
		edit_test_begin(&slow, t)
		edit_test_begin(&fast, t)
		for et in ([?]^Edit_Test{&slow, &fast}) {
			rand.reset(u64(seed))
			// Other widgets lose events which come in the same frame as their focus.
			et.only_texts = true
			edit_key(et, .Tab)
			for _ in 0 ..< 40 {
				if rand.float32() < 0.4 {
					dvui.window_add_text(&et.window, fmt.tprint(rand.int_max(100)))
				} else {
					key := rand.choice(keys[:])
					press_key(et, key, SHIFT if rand.float32() < 0.2 && key == .Enter else {})
				}
				// Both must use the same random numbers.
				if rand.float32() < 0.1 || et == &slow do edit_settle(et)
			}
			edit_settle(et)
			edit_key(et, .Tab, {.Left_Control})
		}
		testing.expectf(t, slow.cursor == fast.cursor, "Seed %v: %v and %v", seed, slow.cursor, fast.cursor)
		for row, i in slow.texts {
			for text, col in row {
				testing.expectf(t, text == fast.texts[i][col], "Seed %v, %v %v: %q and %q", seed, i, col, text, fast.texts[i][col])
			}
		}
		testing.expect_value(t, strings.to_string(slow.entry), strings.to_string(fast.entry))
	}
}
