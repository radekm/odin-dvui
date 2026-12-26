package tests

import "../dvui"
import "base:runtime"
import "core:math/rand"
import "core:slice"
import "core:strings"
import "core:testing"
import "core:time"
import "core:unicode/utf8"

Entry_Test :: struct {
	using wt:   Widget_Test,
	builder:    strings.Builder,
	entry_init: dvui.Text_Entry_Init,
	selection:  dvui.Text_Selection,
	options:    dvui.Options,
	wd:         dvui.Widget_Data,
	m:          dvui.Size, // Size of one character. All of them have the same width.
	line_h:     f32,
	changes:    int,
	enters:     int,
}

// The entry is the first widget and there is a button below it.
entry_frame :: proc(wt: ^Widget_Test) {
	et := container_of(wt, Entry_Test, "wt")
	// Returning from the space outside of the content takes some time.
	et.backend.now += 20 * time.Millisecond
	font := dvui.font_make(dvui.FONT_FAMILY_MONO)
	et.m = dvui.font_size_m(font, 1, 1)
	et.line_h = dvui.font_line_height(font)
	et.entry_init.selection = &et.selection
	o := dvui.Options{font = font, data_out = &et.wd, margin = dvui.Rect{}}
	changed, enter := dvui.text_entry(&et.builder, et.entry_init, dvui.options_override(o, et.options))
	if changed do et.changes += 1
	if enter do et.enters += 1
	if dvui.button("Button", opts = {data_out = &et.wds[0]}) do et.count += 1
}

// The entry gets focus with the cursor at its end.
@(deferred_in = entry_test_end)
entry_test_begin :: proc(et: ^Entry_Test, t: ^testing.T, text := "") {
	widget_test_init(et, t)
	strings.write_string(&et.builder, text)
	settle(et, entry_frame)
	entry_key(et, .Tab)
	et.selection = {len(text), len(text), .After}
	settle(et, entry_frame)
	et.changes = 0
}

entry_test_end :: proc(et: ^Entry_Test, t: ^testing.T, _: string) {
	widget_test_end(et, t, 1)
	strings.builder_destroy(&et.builder)
}

entry_key :: proc(et: ^Entry_Test, key: dvui.Key, mods: dvui.Mods = {}) {
	dvui.window_add_key(&et.window, key, .Down, mods)
	dvui.window_add_key(&et.window, key, .Up, mods)
}

// Finishes frames and compares the text. The cursor is marked by | and the anchor of a selection by [.
expect_entry :: proc(et: ^Entry_Test, expected: string, loc := #caller_location) {
	settle(et, entry_frame, loc)
	text := strings.to_string(et.builder)
	s := et.selection
	actual: string
	context.allocator = context.temp_allocator
	if s.anchor == s.cursor {
		actual = strings.concatenate({text[:s.cursor], "|", text[s.cursor:]})
	} else if s.anchor < s.cursor {
		actual = strings.concatenate({text[:s.anchor], "[", text[s.anchor:s.cursor], "|", text[s.cursor:]})
	} else {
		actual = strings.concatenate({text[:s.cursor], "|", text[s.cursor:s.anchor], "[", text[s.anchor:]})
	}
	testing.expect_value(et.t, actual, expected, loc)
}

entry_point :: proc(et: ^Entry_Test, column, line: int) -> dvui.Point_Physical {
	return {7 + f32(column) * et.m.w, 7 + (f32(line) + 0.5) * et.line_h}
}

when ODIN_OS == .Darwin {
	LINE_START :: dvui.Key.Left
	LINE_END :: dvui.Key.Right
	LINE_MODS :: dvui.Mods{.Left_Command}
} else {
	LINE_START :: dvui.Key.Home
	LINE_END :: dvui.Key.End
	LINE_MODS :: dvui.Mods{}
}
DELETE_LINE :: dvui.Mods{.Left_Command} when ODIN_OS == .Darwin else dvui.Mods{.Left_Control, .Left_Shift}

@(test)
test_text_entry_writing :: proc(t: ^testing.T) {
	et: Entry_Test
	entry_test_begin(&et, t)
	// The key itself does not write anything.
	entry_key(&et, .K)
	dvui.window_add_text(&et.window, "kůň")
	expect_entry(&et, "kůň|")
	testing.expect_value(t, et.changes, 1)
	entry_key(&et, .Left)
	dvui.window_add_text(&et.window, "x")
	expect_entry(&et, "kůx|ň")
	entry_key(&et, .Backspace)
	entry_key(&et, .Backspace)
	expect_entry(&et, "k|ň")
	entry_key(&et, .Delete)
	expect_entry(&et, "k|")
	entry_key(&et, .Delete)
	changes := et.changes
	expect_entry(&et, "k|")
	testing.expect_value(t, et.changes, changes)

	// Written text replaces the selection.
	dvui.window_add_text(&et.window, "lm")
	entry_key(&et, .Left, SHIFT)
	entry_key(&et, .Left, SHIFT)
	expect_entry(&et, "k|lm[")
	dvui.window_add_text(&et.window, "o")
	expect_entry(&et, "ko|")
	entry_key(&et, .A, COMMAND)
	entry_key(&et, .Backspace)
	expect_entry(&et, "|")

	// The application changes the text.
	strings.write_string(&et.builder, "ů")
	et.selection = {1, max(int), .After}
	expect_entry(&et, "ů|")
	strings.builder_reset(&et.builder)
	changes = et.changes
	expect_entry(&et, "|")
	testing.expect_value(t, et.changes, changes)
}

// Everything happens in one frame, so the order of events matters.
@(test)
test_text_entry_order :: proc(t: ^testing.T) {
	et: Entry_Test
	et.entry_init.multiline = true
	entry_test_begin(&et, t, "aaaa\nbbbb")
	entry_key(&et, .Up)
	dvui.window_add_text(&et.window, "x")
	entry_key(&et, .Enter)
	dvui.window_add_text(&et.window, "y")
	entry_key(&et, LINE_START, LINE_MODS)
	dvui.window_add_text(&et.window, "z")
	entry_key(&et, .Down)
	testing.expect(t, dvui.window_begin(&et.window))
	entry_frame(&et)
	dvui.window_end(&et.window)
	expect_entry(&et, "aaaax\nzy\nb|bbb")

	// Text after Tab belongs to the next widget.
	entry_key(&et, .Tab)
	dvui.window_add_text(&et.window, "n")
	entry_key(&et, .Enter)
	expect_entry(&et, "aaaax\nzy\nb|bbb")
	testing.expect_value(t, et.count, 1)
	testing.expect_value(t, et.window.focused, et.wds[0].id)
	dvui.window_add_key(&et.window, .Tab, .Down, SHIFT)
	dvui.window_add_key(&et.window, .Tab, .Up)
	settle(&et, entry_frame)
	dvui.window_add_text(&et.window, "n")
	expect_entry(&et, "aaaax\nzy\nbn|bbb")

	// The mouse and the keyboard.
	dvui.window_add_mouse_button(&et.window, .Left, .Press, entry_point(&et, 2, 0))
	dvui.window_add_mouse_button(&et.window, .Left, .Release, entry_point(&et, 2, 0))
	dvui.window_add_text(&et.window, "m")
	expect_entry(&et, "aam|aax\nzy\nbnbbb")

	// A finger only moves the cursor.
	for line in 0 ..< 2 {
		dvui.window_add_mouse_button(&et.window, .Touch_0, .Press, entry_point(&et, 1, line))
		dvui.window_add_mouse_button(&et.window, .Touch_0, .Release, entry_point(&et, 1, line))
	}
	expect_entry(&et, "aamaax\nz|y\nbnbbb")
}

@(test)
test_text_entry_keys :: proc(t: ^testing.T) {
	et: Entry_Test
	entry_test_begin(&et, t, "one two.three")
	entry_key(&et, .Backspace, WORD)
	expect_entry(&et, "one two.|")
	entry_key(&et, .Left, WORD)
	expect_entry(&et, "one |two.")
	entry_key(&et, .Delete, WORD)
	expect_entry(&et, "one |.")
	entry_key(&et, .Backspace, DELETE_LINE)
	expect_entry(&et, "|.")
	entry_key(&et, .Delete, DELETE_LINE)
	expect_entry(&et, "|")

	// Arrows leave the selection at its sides.
	dvui.window_add_text(&et.window, "abcd")
	entry_key(&et, .Left)
	entry_key(&et, .Left, SHIFT)
	entry_key(&et, .Left, SHIFT)
	expect_entry(&et, "a|bc[d")
	entry_key(&et, .Right)
	expect_entry(&et, "abc|d")
	entry_key(&et, .Left, SHIFT)
	entry_key(&et, .Left)
	expect_entry(&et, "ab|cd")
	entry_key(&et, LINE_START, LINE_MODS)
	expect_entry(&et, "|abcd")
	entry_key(&et, LINE_END, LINE_MODS + SHIFT)
	expect_entry(&et, "[abcd|")

	testing.expect_value(t, et.enters, 0)
	dvui.window_add_key(&et.window, .Enter, .Down)
	dvui.window_add_key(&et.window, .Enter, .Repeat)
	expect_entry(&et, "[abcd|")
	testing.expect_value(t, et.enters, 1)

	// Shortcuts after the widget do not see its keys.
	entry_key(&et, .D)
	entry_key(&et, .Escape)
	testing.expect(t, dvui.window_begin(&et.window))
	entry_frame(&et)
	for e in dvui.events() {
		if key, ok := e.kind.(dvui.Key_Event); ok do testing.expect_value(t, e.handled, key.key == .D)
	}
	dvui.window_end(&et.window)

	// Focus moves out of a single line.
	entry_key(&et, .Down)
	settle(&et, entry_frame)
	testing.expect_value(t, et.window.focused, et.wds[0].id)
}

set_clipboard :: proc(et: ^Entry_Test, text: string) {
	delete(et.backend.clipboard, et.backend.draw_calls.allocator)
	et.backend.clipboard = strings.clone(text, et.backend.draw_calls.allocator)
}

@(test)
test_text_entry_clipboard :: proc(t: ^testing.T) {
	et: Entry_Test
	entry_test_begin(&et, t, "abcd")
	entry_key(&et, .Left, SHIFT)
	entry_key(&et, .Left, SHIFT)
	entry_key(&et, .X, COMMAND)
	expect_entry(&et, "ab|")
	testing.expect_value(t, et.backend.clipboard, "cd")
	testing.expect_value(t, et.backend.primary, "")
	entry_key(&et, .V, COMMAND)
	entry_key(&et, .V, COMMAND)
	expect_entry(&et, "abcdcd|")
	entry_key(&et, .A, COMMAND)
	entry_key(&et, .C, COMMAND)
	expect_entry(&et, "[abcdcd|")
	testing.expect_value(t, et.backend.clipboard, "abcdcd")
	testing.expect_value(t, et.backend.primary, "abcdcd")

	set_clipboard(&et, "1\r\n2\n")
	entry_key(&et, .V, COMMAND)
	expect_entry(&et, "12|")
	et.entry_init.multiline = true
	entry_key(&et, .V, COMMAND)
	expect_entry(&et, "121\n2\n|")

	// An empty clipboard does not delete the selection.
	set_clipboard(&et, "")
	entry_key(&et, .A, COMMAND)
	entry_key(&et, .V, COMMAND)
	expect_entry(&et, "[121\n2\n|")

	// The middle button pastes the last selected text to the place under the mouse.
	testing.expect_value(t, et.backend.primary, "121\n2\n")
	et.entry_init.multiline = false
	strings.builder_reset(&et.builder)
	strings.write_string(&et.builder, "abcd")
	settle(&et, entry_frame)
	dvui.window_add_mouse_button(&et.window, .Middle, .Press, entry_point(&et, 1, 0))
	dvui.window_add_mouse_button(&et.window, .Middle, .Release, entry_point(&et, 1, 0))
	expect_entry(&et, "a1212|bcd")

	// The text is copied after the mouse is released.
	dvui.window_add_mouse_button(&et.window, .Left, .Press, entry_point(&et, 1, 0))
	dvui.window_add_mouse_motion(&et.window, entry_point(&et, 3, 0))
	expect_entry(&et, "a[12|12bcd")
	testing.expect_value(t, et.backend.primary, "121\n2\n")
	dvui.window_add_mouse_button(&et.window, .Left, .Release, entry_point(&et, 3, 0))
	expect_entry(&et, "a[12|12bcd")
	testing.expect_value(t, et.backend.primary, "12")
}

@(test)
test_text_entry_limit :: proc(t: ^testing.T) {
	et: Entry_Test
	et.entry_init.limit = 4
	entry_test_begin(&et, t)
	dvui.window_add_text(&et.window, "abců")
	expect_entry(&et, "abc|")
	dvui.window_add_text(&et.window, "ďx")
	expect_entry(&et, "abc|")
	dvui.window_add_text(&et.window, "de")
	expect_entry(&et, "abcd|")
	entry_key(&et, .Left, SHIFT)
	entry_key(&et, .Left, SHIFT)
	dvui.window_add_text(&et.window, "ůx")
	expect_entry(&et, "abů|")

	// The application is not limited, but the user can only delete.
	strings.write_string(&et.builder, "123")
	entry_key(&et, .Backspace)
	dvui.window_add_text(&et.window, "x")
	expect_entry(&et, "ab|123")

	// Buffer with a fixed size.
	strings.builder_destroy(&et.builder)
	buffer: [5]u8
	et.builder = strings.builder_from_bytes(buffer[:])
	et.entry_init.limit = 0
	dvui.window_add_text(&et.window, "abcdů")
	expect_entry(&et, "abcd|")
	dvui.window_add_text(&et.window, "ef")
	expect_entry(&et, "abcde|")
	testing.expect_value(t, string(buffer[:]), "abcde")
	et.builder = {}
}

@(private = "file")
entry_set :: proc(et: ^Entry_Test, value: string) -> (changed: bool) {
	assert(dvui.window_begin(&et.window))
	entry_frame(et)
	changed = dvui.text_entry_set(&et.wd, &et.builder, value)
	dvui.window_end(&et.window)
	return
}

@(test)
test_text_entry_set_selection :: proc(t: ^testing.T) {
	et: Entry_Test
	entry_test_begin(&et, t, "1")
	entry_set(&et, "Prague")
	dvui.window_add_text(&et.window, "!")
	expect_entry(&et, "Prague!|")
	entry_key(&et, .Z, COMMAND)
	expect_entry(&et, "Prague|")
	entry_key(&et, .Z, COMMAND)
	expect_entry(&et, "1|")
}

@(test)
test_text_entry_set_limits :: proc(t: ^testing.T) {
	et: Entry_Test
	entry_test_begin(&et, t, "1")
	testing.expect(t, entry_set(&et, "a\r\nb"))
	expect_entry(&et, "ab|")
	testing.expect(t, !entry_set(&et, "a\nb"))
	et.entry_init.multiline = true
	testing.expect(t, entry_set(&et, "a\r\nb"))
	expect_entry(&et, "a\nb|")

	et.entry_init.allowed_characters = "0123ř"
	testing.expect(t, !entry_set(&et, "xyz"))
	expect_entry(&et, "a\nb|")
	et.entry_init.limit = 4
	testing.expect(t, entry_set(&et, "1x23řř"))
	expect_entry(&et, "123|")
	testing.expect(t, entry_set(&et, ""))
	expect_entry(&et, "|")
	et.entry_init.allowed_characters = ""
	testing.expect(t, entry_set(&et, "abcdef"))
	expect_entry(&et, "abcd|")
}

// The buffer grows and moves before it is known that the character does not fit.
@(test)
test_text_entry_moved_buffer :: proc(t: ^testing.T) {
	// The old memory is overwritten after moving.
	Memory :: struct {
		blocks: [2][8]u8,
		used:   int,
	}
	allocate :: proc(
		data: rawptr,
		mode: runtime.Allocator_Mode,
		size, _: int,
		old: rawptr,
		old_size: int,
		_ := #caller_location,
	) -> (
		[]u8,
		runtime.Allocator_Error,
	) {
		m := (^Memory)(data)
		#partial switch mode {
		case .Alloc, .Alloc_Non_Zeroed, .Resize, .Resize_Non_Zeroed:
			block := m.blocks[m.used][:size]
			m.used += 1
			old_bytes := ([^]u8)(old)[:old_size]
			copy(block, old_bytes)
			slice.fill(old_bytes, 'W')
			return block, nil
		}
		return nil, nil
	}
	memory: Memory
	et: Entry_Test
	et.builder = strings.builder_make(0, 4, {allocate, &memory})
	et.entry_init.limit = 5
	entry_test_begin(&et, t, "iiii")
	dvui.window_add_text(&et.window, "ů")
	run_frame(&et, entry_frame)
	testing.expect_value(t, memory.used, 2)
	drawn := make([dynamic]dvui.Vertex, context.temp_allocator)
	for call in et.backend.draw_calls do append(&drawn, ..call.vertices)
	expect_entry(&et, "iiii|")
	expected := make([dynamic]dvui.Vertex, context.temp_allocator)
	for call in et.backend.draw_calls do append(&expected, ..call.vertices)
	testing.expect(t, slice.equal(drawn[:], expected[:]))
	testing.expect_value(t, et.changes, 0)
}

@(test)
test_text_entry_password :: proc(t: ^testing.T) {
	et: Entry_Test
	et.entry_init.password_char = '•'
	entry_test_begin(&et, t, "kůň žere")
	entry_key(&et, .A, COMMAND)
	entry_key(&et, .C, COMMAND)
	entry_key(&et, .X, COMMAND)
	expect_entry(&et, "[kůň žere|")
	testing.expect_value(t, et.backend.clipboard, "")
	testing.expect_value(t, et.backend.primary, "")

	dvui.window_add_mouse_button(&et.window, .Left, .Press, entry_point(&et, 2, 0))
	dvui.window_add_mouse_button(&et.window, .Left, .Release, entry_point(&et, 2, 0))
	expect_entry(&et, "ků|ň žere")
	dvui.window_add_text(&et.window, "č")
	entry_key(&et, .Delete)
	expect_entry(&et, "kůč| žere")
	// Words would tell something about the password.
	entry_key(&et, .Right, WORD)
	expect_entry(&et, "kůč žere|")
	entry_key(&et, .Left)
	entry_key(&et, .Backspace, WORD)
	expect_entry(&et, "|e")
	input, ok := et.backend.text_input.?
	testing.expect(t, ok && input.password)
}

@(test)
test_text_entry_composition :: proc(t: ^testing.T) {
	et: Entry_Test
	entry_test_begin(&et, t, "ab")
	input, ok := et.backend.text_input.?
	testing.expect(t, ok)
	testing.expect_value(t, input.id, et.wd.id)
	expect_near(t, input.cursor.x, 7 + 2 * et.m.w)
	entry_key(&et, .Left, SHIFT)
	entry_key(&et, .Left_Shift)
	expect_entry(&et, "a|b[")

	// Composed text replaces the selection, but it is not in the text.
	dvui.window_add_composition(&et.window, "ˇx", {2, 2})
	expect_entry(&et, "a|")
	input, _ = et.backend.text_input.?
	expect_near(t, input.cursor.x, 7 + 2 * et.m.w)
	dvui.window_add_composition(&et.window, "ˇx", {3, 3})
	expect_entry(&et, "a|")
	input, _ = et.backend.text_input.?
	expect_near(t, input.cursor.x, 7 + 3 * et.m.w)
	dvui.window_add_composition(&et.window, "", {})
	expect_entry(&et, "a|")
	input, _ = et.backend.text_input.?
	expect_near(t, input.cursor.x, 7 + et.m.w)
	dvui.window_add_composition(&et.window, "ˇ", {0, 100})
	dvui.window_add_text(&et.window, "ř")
	expect_entry(&et, "ař|")
	input, _ = et.backend.text_input.?
	expect_near(t, input.cursor.x, 7 + 2 * et.m.w)

	// The same with a password.
	et.entry_init.password_char = '•'
	dvui.window_add_composition(&et.window, "ˇˇ", {2, 2})
	settle(&et, entry_frame)
	input, _ = et.backend.text_input.?
	expect_near(t, input.cursor.x, 7 + 3 * et.m.w)

	// Clicking cancels it.
	dvui.window_add_mouse_button(&et.window, .Left, .Press, entry_point(&et, 0, 0))
	dvui.window_add_mouse_button(&et.window, .Left, .Release, entry_point(&et, 0, 0))
	run_frame(&et, entry_frame)
	input, _ = et.backend.text_input.?
	testing.expect(t, input.reset)
	expect_entry(&et, "|ař")
	input, _ = et.backend.text_input.?
	testing.expect(t, !input.reset)
	expect_near(t, input.cursor.x, 7)

	entry_key(&et, .Tab)
	settle(&et, entry_frame)
	testing.expect(t, et.backend.text_input == nil)
}

@(test)
test_text_entry_size :: proc(t: ^testing.T) {
	et: Entry_Test
	entry_test_begin(&et, t)
	testing.expect_value(t, dvui.rect_size(et.wd.rect), dvui.Size{14 * et.m.w + 14, et.m.h + 14})
	long := strings.repeat("x", 50, context.temp_allocator)
	dvui.window_add_text(&et.window, long)
	settle(&et, entry_frame)
	testing.expect_value(t, dvui.rect_size(et.wd.rect), dvui.Size{14 * et.m.w + 14, et.m.h + 14})

	// Multiline text makes the widget higher up to its limit.
	et.entry_init.multiline = true
	et.entry_init.break_lines = true
	strings.builder_reset(&et.builder)
	strings.write_string(&et.builder, "1\n2")
	settle(&et, entry_frame)
	expect_near(t, et.wd.rect.w, 14 * et.m.w + 14)
	expect_near(t, et.wd.rect.h, et.line_h + et.m.h + 14, 0.5)
	et.options.max_size_content = dvui.Size{dvui.UNLIMITED, 30}
	strings.write_string(&et.builder, "\n3\n4\n5\n6")
	settle(&et, entry_frame)
	expect_near(t, et.wd.rect.h, 44)
	et.options.min_size_content = dvui.Size{100, 0}
	settle(&et, entry_frame)
	expect_near(t, et.wd.rect.w, 114)
}

// The cursor must be always visible.
@(test)
test_text_entry_scrolling :: proc(t: ^testing.T) {
	et: Entry_Test
	entry_test_begin(&et, t)
	expect_visible :: proc(et: ^Entry_Test, loc := #caller_location) {
		settle(et, entry_frame, loc)
		input := et.backend.text_input.?
		c := input.cursor
		inside := c.x >= 6.9 && c.x <= et.wd.rect.w - 6.9 && c.y >= 6.5 && c.y + c.h <= et.wd.rect.h - 6.5
		testing.expectf(et.t, inside, "%v is not inside of %v", c, et.wd.rect, loc = loc)
	}
	for _ in 0 ..< 30 {
		dvui.window_add_text(&et.window, "x")
		expect_visible(&et)
	}
	input := et.backend.text_input.?
	expect_near(t, input.cursor.x, et.wd.rect.w - 7)
	for _ in 0 ..< 10 {
		entry_key(&et, .Backspace)
		expect_visible(&et)
	}
	entry_key(&et, LINE_START, LINE_MODS)
	expect_visible(&et)
	input = et.backend.text_input.?
	expect_near(t, input.cursor.x, 7)

	et.entry_init.multiline = true
	et.options.max_size_content = dvui.Size{dvui.UNLIMITED, 40}
	for i in 0 ..< 60 {
		switch i % 4 {
		case 0, 1:
			entry_key(&et, .Enter)
		case 2:
			dvui.window_add_text(&et.window, "some words which are long")
		case 3:
			entry_key(&et, .Up)
		}
		expect_visible(&et)
	}
	et.entry_init.break_lines = true
	settle(&et, entry_frame)
	for _ in 0 ..< 30 {
		dvui.window_add_text(&et.window, "words ")
		expect_visible(&et)
	}
}

rune_position :: proc(text: string, index: int) -> int {
	offset := utf8.rune_offset(text, index)
	return offset if offset != -1 else len(text)
}

// Compares random editing with a simple model.
@(test)
test_text_entry_random :: proc(t: ^testing.T) {
	inserted := [?]string{"a", " ", "ů", "€x", "\n", "a b", "😀"}
	for scenario in 0 ..< 60 {
		rand.reset(u64(scenario))
		et: Entry_Test
		et.entry_init.multiline = scenario % 2 == 0
		et.entry_init.break_lines = scenario % 4 == 0
		if scenario % 5 == 0 do et.entry_init.password_char = '•' if scenario % 10 == 0 else '*'
		if !et.entry_init.multiline do et.entry_init.limit = 20
		entry_test_begin(&et, t)
		runes := make([dynamic]rune, context.temp_allocator)
		anchor, cursor := 0, 0
		for _ in 0 ..< 40 {
			// More events in one frame.
			for _ in 0 ..< rand.int_max(4) {
				start, end := min(anchor, cursor), max(anchor, cursor)
				switch rand.int_max(8) {
				case 0, 1, 2, 3:
					text := rand.choice(inserted[:])
					dvui.window_add_text(&et.window, text)
					if text == "\n" && !et.entry_init.multiline do text = ""
					size := 0
					for r, i in runes do if i < start || i >= end do size += utf8.rune_size(r)
					remove_range(&runes, start, end)
					for r in text {
						size += utf8.rune_size(r)
						if et.entry_init.limit > 0 && size > et.entry_init.limit do break
						inject_at(&runes, start, r)
						start += 1
					}
					anchor, cursor = start, start
				case 4:
					entry_key(&et, .Backspace)
					if start == end do start = max(0, start - 1)
					remove_range(&runes, start, end)
					anchor, cursor = start, start
				case 5:
					entry_key(&et, .Delete)
					if start == end do end = min(len(runes), end + 1)
					remove_range(&runes, start, end)
					anchor, cursor = start, start
				case 6:
					entry_key(&et, .Left)
					cursor = max(0, cursor - 1) if start == end else start
					anchor = cursor
				case 7:
					mods := SHIFT if rand.int_max(2) == 0 else dvui.Mods{}
					entry_key(&et, .Right, mods)
					if mods == {} && start != end {
						cursor = end
					} else {
						cursor = min(len(runes), cursor + 1)
					}
					if mods == {} do anchor = cursor
				}
			}
			settle(&et, entry_frame)
			expected := utf8.runes_to_string(runes[:], context.temp_allocator)
			testing.expect_value(t, strings.to_string(et.builder), expected)
			ok := testing.expect_value(t, et.selection.cursor, rune_position(expected, cursor))
			ok &= testing.expect_value(t, et.selection.anchor, rune_position(expected, anchor))
			if !ok do return
		}
	}
}

@(test)
test_text_entry_undo :: proc(t: ^testing.T) {
	et: Entry_Test
	et.entry_init.multiline = true
	entry_test_begin(&et, t, "12")
	write :: proc(et: ^Entry_Test, text: string) {
		for r in text {
			dvui.window_add_text(&et.window, utf8.runes_to_string({r}, context.temp_allocator))
			settle(et, entry_frame)
		}
	}
	undo :: proc(et: ^Entry_Test) {entry_key(et, .Z, COMMAND)}
	redo :: proc(et: ^Entry_Test) {entry_key(et, .Z, COMMAND + SHIFT)}

	undo(&et)
	redo(&et)
	expect_entry(&et, "12|")
	testing.expect_value(t, et.changes, 0)
	// Each word is one step.
	write(&et, "kůň  žere")
	undo(&et)
	expect_entry(&et, "12kůň  |")
	undo(&et)
	expect_entry(&et, "12|")
	redo(&et)
	expect_entry(&et, "12kůň  |")
	redo(&et)
	redo(&et)
	expect_entry(&et, "12kůň  žere|")
	undo(&et)
	// A new change forgets what was undone and starts a new step.
	write(&et, " x")
	redo(&et)
	expect_entry(&et, "12kůň   x|")
	undo(&et)
	expect_entry(&et, "12kůň   |")
	undo(&et)
	expect_entry(&et, "12kůň  |")

	// Deleted characters are joined, other deletions are not. The selection returns.
	for _ in 0 ..< 3 do entry_key(&et, .Backspace)
	entry_key(&et, .Left)
	entry_key(&et, .Delete)
	entry_key(&et, .Left, SHIFT)
	entry_key(&et, .Left, SHIFT)
	entry_key(&et, .Backspace)
	expect_entry(&et, "1|")
	undo(&et)
	expect_entry(&et, "1|2k[")
	undo(&et)
	expect_entry(&et, "12k|ů")
	undo(&et)
	expect_entry(&et, "12kůň  |")
	redo(&et)
	expect_entry(&et, "12ků|")
	entry_key(&et, .Backspace, WORD)
	expect_entry(&et, "|")
	undo(&et)
	expect_entry(&et, "12ků|")

	// Composed text replaces the selection in one step. More undos in one frame.
	entry_key(&et, .Left, SHIFT)
	entry_key(&et, .Left_Shift)
	dvui.window_add_composition(&et.window, "ˇ", {2, 2})
	settle(&et, entry_frame)
	dvui.window_add_text(&et.window, "č")
	expect_entry(&et, "12kč|")
	undo(&et)
	expect_entry(&et, "12k|ů[")
	undo(&et)
	undo(&et)
	undo(&et)
	undo(&et)
	expect_entry(&et, "12|")

	// The application changes the text, so older steps are not valid.
	write(&et, "a")
	strings.write_string(&et.builder, "b")
	undo(&et)
	redo(&et)
	expect_entry(&et, "12a|b")

	// The old text does not fit.
	entry_key(&et, .A, COMMAND)
	entry_key(&et, .Delete)
	settle(&et, entry_frame)
	et.entry_init.limit = 2
	undo(&et)
	settle(&et, entry_frame)
	testing.expect_value(t, strings.to_string(et.builder), "12")
	redo(&et)
	settle(&et, entry_frame)
	testing.expect_value(t, strings.to_string(et.builder), "12")

	// Passwords are not remembered.
	et.entry_init = {password_char = '*'}
	entry_key(&et, .End)
	write(&et, "3")
	undo(&et)
	settle(&et, entry_frame)
	testing.expect_value(t, strings.to_string(et.builder), "123")
	testing.expect_value(t, len(et.window.text_histories), 0)
}

// Undoing everything returns the original text and redoing everything the last one, even with random steps back.
@(test)
test_text_entry_undo_random :: proc(t: ^testing.T) {
	ORIGINAL :: "one ů\ntwo"
	inserted := [?]string{"a", " ", "ů", "\n", "a b"}
	for scenario in 0 ..< 40 {
		rand.reset(u64(scenario))
		et: Entry_Test
		et.entry_init.multiline = true
		entry_test_begin(&et, t, ORIGINAL)
		for _ in 0 ..< 60 {
			shift := SHIFT if rand.int_max(2) == 0 else dvui.Mods{}
			switch rand.int_max(9) {
			case 0, 1, 2:
				dvui.window_add_text(&et.window, rand.choice(inserted[:]))
			case 3:
				entry_key(&et, .Backspace)
			case 4:
				entry_key(&et, .Delete)
			case 5:
				entry_key(&et, .Backspace, WORD)
			case 6:
				entry_key(&et, .Left, shift)
			case 7:
				entry_key(&et, .Up, shift)
			case 8:
				entry_key(&et, .Z, COMMAND + shift)
			}
			if rand.int_max(3) == 0 do settle(&et, entry_frame)
		}
		for _ in 0 ..< 60 do entry_key(&et, .Z, COMMAND + SHIFT)
		settle(&et, entry_frame)
		last := strings.clone(strings.to_string(et.builder), context.temp_allocator)
		for _ in 0 ..< 60 do entry_key(&et, .Z, COMMAND)
		settle(&et, entry_frame)
		testing.expect_value(t, strings.to_string(et.builder), ORIGINAL)
		for _ in 0 ..< 60 do entry_key(&et, .Z, COMMAND + SHIFT)
		settle(&et, entry_frame)
		testing.expect_value(t, strings.to_string(et.builder), last)
	}
}

@(test)
test_text_entry_undo_size :: proc(t: ^testing.T) {
	et: Entry_Test
	entry_test_begin(&et, t)
	// All steps are too large, but the last one is always kept.
	text := strings.repeat("x", 400_000)
	defer delete(text)
	set_clipboard(&et, text)
	for _ in 0 ..< 3 do entry_key(&et, .V, COMMAND)
	entry_key(&et, .A, COMMAND)
	entry_key(&et, .Delete)
	settle(&et, entry_frame)
	testing.expect_value(t, len(et.builder.buf), 0)
	for _ in 0 ..< 5 do entry_key(&et, .Z, COMMAND)
	settle(&et, entry_frame)
	testing.expect_value(t, len(et.builder.buf), 1_200_000)
}

// Shortcuts of the application can be processed after the entry, but writing must not start them.
@(test)
test_text_entry_shortcuts :: proc(t: ^testing.T) {
	et: Entry_Test
	entry_test_begin(&et, t)
	frame :: proc(wt: ^Widget_Test) {
		entry_frame(wt)
		wt.count = 0
		for e in dvui.events() {
			key, is_key := e.kind.(dvui.Key_Event)
			if is_key && key.action != .Up && !e.handled do wt.count += 1
		}
	}
	Case :: struct {
		key:  dvui.Key,
		mods: dvui.Mods,
		left: bool,
	}
	cases := [?]Case {
		{.S, {}, false},
		{.S, SHIFT, false},
		{.S, {.Left_Control}, true},
		{.S, {.Right_Command, .Left_Shift}, true},
		{.S, {.Right_Alt}, false},
		// The right Alt on Windows.
		{.S, {.Left_Control, .Right_Alt}, false},
		{.F5, {}, true},
		{.F4, {.Left_Alt}, true},
		{.C, COMMAND, false},
		{.Left, COMMAND, false},
	}
	for c in cases do for action in ([]dvui.Key_Action{.Down, .Repeat}) {
		dvui.window_add_key(&et.window, c.key, action, c.mods)
		run_frame(&et, frame)
		testing.expectf(t, et.count == int(c.left), "%v %v", c, action)
	}
}

// The entry grows one frame after a new line is written. The text must not move or disappear meanwhile.
@(test)
test_text_entry_new_line_does_not_move_text :: proc(t: ^testing.T) {
	Line_Test :: struct {
		using wt: Widget_Test,
		builder:  strings.Builder,
	}
	lt: Line_Test
	widget_test_begin(&lt, t)
	defer strings.builder_destroy(&lt.builder)
	frame :: proc(wt: ^Widget_Test) {
		lt := container_of(wt, Line_Test, "wt")
		init := dvui.Text_Entry_Init {
			multiline   = true,
			break_lines = true,
		}
		dvui.text_entry(&lt.builder, init, {data_out = &lt.wds[0]})
	}
	first_letter :: proc(lt: ^Line_Test) -> (pos: Maybe(dvui.Point_Physical)) {
		for call in lt.backend.draw_calls do if call.texture != nil do return call.vertices[0].pos
		return
	}
	settle(&lt, frame)
	press_key(&lt, .Tab)
	settle(&lt, frame)
	dvui.window_add_text(&lt.window, "abc")
	settle(&lt, frame)
	expected := first_letter(&lt)
	testing.expect(t, expected != nil)
	height := lt.wds[0].rect.h
	for _ in 0 ..< 2 {
		press_key(&lt, .Enter)
		for _ in 0 ..< 5 {
			run_frame(&lt, frame)
			testing.expect_value(t, first_letter(&lt), expected)
		}
	}
	testing.expect(t, lt.wds[0].rect.h > height)
}
