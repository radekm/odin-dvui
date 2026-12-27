package tests

import "../dvui"
import "core:math/rand"
import "core:strings"
import "core:testing"
import "core:time"

when ODIN_OS == .Darwin {
	COMMAND :: dvui.Mods{.Left_Command}
	WORD :: dvui.Mods{.Left_Alt}
} else {
	COMMAND :: dvui.Mods{.Left_Control}
	WORD :: dvui.Mods{.Left_Control}
}
SHIFT :: dvui.Mods{.Left_Shift}

Text_Test :: struct {
	using wt:   Widget_Test,
	selection:  dvui.Text_Selection,
	text_init:  dvui.Text_Layout_Init,
	options:    dvui.Options,
	wd:         dvui.Widget_Data,
	m:          dvui.Size, // Size of one character. All of them have the same width.
	line_h:     f32,
	lines:      [32][2]int, // Where each line starts and ends, including the newline.
	line_count: int,
	corner:     dvui.Size,
	corner_x:   f32, // Gravity.
	link:       string, // Shown after text.
	clicks:     int,
	hovered:    bool,
}

text_frame :: proc(wt: ^Widget_Test) {
	tt := container_of(wt, Text_Test, "wt")
	font := dvui.font_make(dvui.FONT_FAMILY_MONO)
	tt.m = dvui.font_size_m(font, 1, 1)
	tt.line_h = dvui.font_line_height(font)
	tt.text_init.selection = &tt.selection
	o := dvui.Options {
		font     = font,
		data_out = &tt.wd,
		expand   = .Both if tt.options.rect == nil else .None,
	}
	tl := dvui.text_layout_begin(tt.text_init, dvui.options_override(o, tt.options))
	if tt.corner != {} do dvui.spacer({min_size_content = tt.corner, gravity_x = tt.corner_x})
	// The text does not have to exist until the end.
	text := strings.clone(tt.text)
	dvui.text_add(text)
	delete(text)
	if tt.link != "" {
		if dvui.text_click(tt.link) do tt.clicks += 1
		_, tt.hovered = dvui.text_hover("!")
	}
	dvui.text_layout_end(tl)
	tt.line_count = len(tl.lines)
	for line, i in tl.lines[:min(len(tl.lines), len(tt.lines))] {
		tt.lines[i] = {line.start, tl.lines[i + 1].start if i + 1 < len(tl.lines) else len(tl.text)}
	}
}

// Position of a boundary between characters.
text_point :: proc(tt: ^Text_Test, column, line: int) -> dvui.Point_Physical {
	return {6 + f32(column) * tt.m.w, 6 + (f32(line) + 0.5) * tt.line_h}
}

text_press :: proc(tt: ^Text_Test, column, line: int, action := dvui.Mouse_Action.Press) {
	dvui.window_add_mouse_button(&tt.window, .Left, action, text_point(tt, column, line))
}

expect_selected :: proc(tt: ^Text_Test, anchor, cursor: int, loc := #caller_location) {
	settle(tt, text_frame, loc)
	testing.expect_value(tt.t, tt.selection.anchor, anchor, loc)
	testing.expect_value(tt.t, tt.selection.cursor, cursor, loc)
}

@(test)
test_text_layout_lines :: proc(t: ^testing.T) {
	tt: Text_Test
	widget_test_begin(&tt, t)
	expect_lines :: proc(tt: ^Text_Test, text: string, lines: ..string, loc := #caller_location) {
		tt.text = text
		settle(tt, text_frame, loc)
		if !testing.expect_value(tt.t, tt.line_count, len(lines), loc) do return
		for line, i in lines do testing.expect_value(tt.t, text[tt.lines[i][0]:tt.lines[i][1]], line, loc)
	}

	expect_lines(&tt, "", "")
	expect_lines(&tt, "a\n\nb\n", "a\n", "\n", "b\n", "")
	// 14 characters fit into a line.
	tt.options = {
		rect   = dvui.Rect{0, 0, 14 * tt.m.w + 12, 90},
	}
	expect_lines(&tt, "aaaa bbbb cccc dddd", "aaaa bbbb cccc ", "dddd")
	expect_lines(&tt, "aaaa bbbb ccccc", "aaaa bbbb ", "ccccc")
	expect_lines(&tt, "aaaaaaaaaaaaaaaaaa b", "aaaaaaaaaaaaaa", "aaaa b")
	expect_lines(&tt, "ěščřžýáíéúůťďňó ř", "ěščřžýáíéúůťďň", "ó ř")
	tt.text_init.no_break_lines = true
	expect_lines(&tt, "aaaa bbbb ccccc\nd", "aaaa bbbb ccccc\n", "d")
	tt.text_init.no_break_lines = false
	// Too narrow for breaking on spaces, or even for a single character.
	tt.options.rect = dvui.Rect{0, 0, 5 * tt.m.w + 12, 90}
	expect_lines(&tt, "aaa bbbb", "aaa b", "bbb")
	tt.options.rect = dvui.Rect{0, 0, 14, 90}
	expect_lines(&tt, "aěb", "a", "ě", "b")
}

@(test)
test_text_layout_primary :: proc(t: ^testing.T) {
	tt: Text_Test
	widget_test_begin(&tt, t)
	tt.text = "aaaa bbbb"
	// Only the user changes it, not the application.
	tt.selection = {0, 2, .After}
	settle(&tt, text_frame)
	testing.expect_value(t, tt.backend.primary, "")
	text_press(&tt, 0, 0)
	dvui.window_add_mouse_motion(&tt.window, text_point(&tt, 6, 0))
	expect_selected(&tt, 0, 6)
	testing.expect_value(t, tt.backend.primary, "")
	text_press(&tt, 6, 0, .Release)
	expect_selected(&tt, 0, 6)
	testing.expect_value(t, tt.backend.primary, "aaaa b")
	dvui.window_add_key(&tt.window, .Left, .Down, SHIFT)
	expect_selected(&tt, 0, 5)
	testing.expect_value(t, tt.backend.primary, "aaaa ")
}

@(test)
test_text_layout_size :: proc(t: ^testing.T) {
	tt: Text_Test
	widget_test_begin(&tt, t)
	tt.options = {
		expand = dvui.Expand.Horizontal,
	}
	tt.text = "aaaa bbbb"
	settle(&tt, text_frame)
	testing.expect_value(t, tt.wd.rect.h, tt.m.h + 12)
	tt.text = "aaaa bbbb\n"
	settle(&tt, text_frame)
	expect_near(t, tt.wd.rect.h, tt.m.h + tt.line_h + 12, 0.5)

	// The widget is as wide as its text.
	tt.options.expand = dvui.Expand.None
	settle(&tt, text_frame)
	expect_near(t, tt.wd.rect.w, 9 * tt.m.w + 12)

	// The text is next to the corner and then below it.
	tt.corner = {50, 30}
	settle(&tt, text_frame)
	expect_near(t, tt.wd.rect.w, 9 * tt.m.w + 44 + 12)
	tt.corner_x = 1
	settle(&tt, text_frame)
	expect_near(t, tt.wd.rect.w, 9 * tt.m.w + 50 + 12)
	tt.text = ""
	tt.corner.h = 40
	settle(&tt, text_frame)
	testing.expect_value(t, tt.wd.rect.h, 40)
	tt.corner.h = 30

	tt.options.rect = dvui.Rect{0, 0, 14 * tt.m.w + 12 + 50, 90}
	tt.text = "aaaa bbbb cccc dddd eeee ffff gggg hhhh"
	for x in ([?]f32{0, 1}) {
		tt.corner_x = x
		settle(&tt, text_frame)
		testing.expect_value(t, tt.lines[0], [2]int{0, 15})
		testing.expect_value(t, tt.lines[1], [2]int{15, 30})
		testing.expect_value(t, tt.lines[tt.line_count - 1][0], 30)
	}
}

@(test)
test_text_layout_mouse :: proc(t: ^testing.T) {
	tt: Text_Test
	widget_test_begin(&tt, t)
	tt.text = "one two-three\nfour"
	settle(&tt, text_frame)

	dvui.window_add_mouse_motion(&tt.window, text_point(&tt, 5, 0))
	text_press(&tt, 5, 0)
	expect_selected(&tt, 5, 5)
	testing.expect_value(t, tt.window.focused, tt.wd.id)
	testing.expect_value(t, tt.backend.cursor, dvui.Cursor.Text)

	// Small movements do nothing.
	dvui.window_add_mouse_motion(&tt.window, text_point(&tt, 5, 0) + {3, 0})
	expect_selected(&tt, 5, 5)
	dvui.window_add_mouse_motion(&tt.window, text_point(&tt, 9, 0))
	expect_selected(&tt, 5, 9)
	dvui.window_add_mouse_motion(&tt.window, text_point(&tt, 2, 0))
	expect_selected(&tt, 5, 2)
	dvui.window_add_mouse_motion(&tt.window, {500, 500})
	expect_selected(&tt, 5, 18)
	text_press(&tt, 2, 1, .Release)
	expect_selected(&tt, 5, 16)
	dvui.window_add_mouse_motion(&tt.window, text_point(&tt, 0, 0))
	expect_selected(&tt, 5, 16)

	// After the end of a line.
	tt.backend.now += time.Second
	text_press(&tt, 16, 0)
	text_press(&tt, 16, 0, .Release)
	expect_selected(&tt, 13, 13)

	// Everything in one frame.
	tt.backend.now += time.Second
	text_press(&tt, 1, 0)
	dvui.window_add_mouse_motion(&tt.window, text_point(&tt, 3, 0))
	text_press(&tt, 3, 0, .Release)
	expect_selected(&tt, 1, 3)

	// Shift extends the selection.
	tt.backend.now += time.Second
	dvui.window_add_key(&tt.window, .Left_Shift, .Down, SHIFT)
	text_press(&tt, 6, 0)
	text_press(&tt, 6, 0, .Release)
	dvui.window_add_key(&tt.window, .Left_Shift, .Up)
	expect_selected(&tt, 1, 6)
}

@(test)
test_text_layout_more_clicks :: proc(t: ^testing.T) {
	tt: Text_Test
	widget_test_begin(&tt, t)
	tt.text = "one two-three\nfour"
	settle(&tt, text_frame)
	click :: proc(tt: ^Text_Test, column, line: int) {
		text_press(tt, column, line)
		text_press(tt, column, line, .Release)
	}

	click(&tt, 5, 0)
	settle(&tt, text_frame)
	click(&tt, 5, 0)
	expect_selected(&tt, 4, 7)
	click(&tt, 5, 0)
	expect_selected(&tt, 0, 13)
	click(&tt, 5, 0)
	expect_selected(&tt, 5, 5)
	// Too late for a double click.
	tt.backend.now += time.Second
	click(&tt, 5, 0)
	expect_selected(&tt, 5, 5)

	// Dragging selects whole words in both directions.
	text_press(&tt, 5, 0)
	expect_selected(&tt, 4, 7)
	dvui.window_add_mouse_motion(&tt.window, text_point(&tt, 9, 0))
	expect_selected(&tt, 4, 13)
	dvui.window_add_mouse_motion(&tt.window, text_point(&tt, 1, 0))
	expect_selected(&tt, 7, 0)
	text_press(&tt, 1, 0, .Release)
	expect_selected(&tt, 7, 0)
}

@(test)
test_text_layout_keys :: proc(t: ^testing.T) {
	tt: Text_Test
	widget_test_begin(&tt, t)
	tt.text = "aaaa bbbb\nř\ncccc dddd"
	settle(&tt, text_frame)
	press_key(&tt, .Right, SHIFT)
	expect_selected(&tt, 0, 0)
	text_press(&tt, 6, 0)
	text_press(&tt, 6, 0, .Release)
	expect_selected(&tt, 6, 6)

	press_key(&tt, .Right)
	expect_selected(&tt, 6, 6)
	press_key(&tt, .Right, SHIFT)
	press_key(&tt, .Right, SHIFT)
	expect_selected(&tt, 6, 8)
	// The horizontal position is remembered in the short line.
	press_key(&tt, .Down, SHIFT)
	expect_selected(&tt, 6, 12)
	press_key(&tt, .Down, SHIFT)
	expect_selected(&tt, 6, 21)
	press_key(&tt, .Down, SHIFT)
	expect_selected(&tt, 6, 22)
	press_key(&tt, .Left, SHIFT + WORD)
	expect_selected(&tt, 6, 18)
	press_key(&tt, .Left, SHIFT + WORD)
	press_key(&tt, .Left, SHIFT + WORD)
	expect_selected(&tt, 6, 10)
	press_key(&tt, .Right, SHIFT)
	expect_selected(&tt, 6, 12)
	press_key(&tt, .Left, SHIFT)
	expect_selected(&tt, 6, 10)
	press_key(&tt, .Right, SHIFT + WORD)
	press_key(&tt, .Right, SHIFT + WORD)
	expect_selected(&tt, 6, 17)

	press_key(&tt, .Up, SHIFT + COMMAND if ODIN_OS == .Darwin else SHIFT)
	when ODIN_OS != .Darwin {
		expect_selected(&tt, 6, 12)
		press_key(&tt, .Home, SHIFT)
		expect_selected(&tt, 6, 10)
		press_key(&tt, .End, SHIFT)
		expect_selected(&tt, 6, 12)
		press_key(&tt, .End, SHIFT + COMMAND)
		expect_selected(&tt, 6, 22)
		press_key(&tt, .Home, SHIFT + COMMAND)
	}
	expect_selected(&tt, 6, 0)

	press_key(&tt, .C, COMMAND)
	settle(&tt, text_frame)
	testing.expect_value(t, tt.backend.clipboard, "aaaa b")
	press_key(&tt, .A, COMMAND)
	press_key(&tt, .C, COMMAND)
	expect_selected(&tt, 0, 22)
	testing.expect_value(t, tt.backend.clipboard, tt.text)
	// Nothing is copied without a selection.
	tt.selection = {}
	press_key(&tt, .C, COMMAND)
	settle(&tt, text_frame)
	testing.expect_value(t, tt.backend.clipboard, tt.text)

	// The selection stays inside of the text.
	tt.selection = {11, max(int), .After}
	expect_selected(&tt, 12, 22)
	tt.text = "a"
	expect_selected(&tt, 1, 1)
}

// The cursor between two parts of a broken line can be in both of them.
@(test)
test_text_layout_affinity :: proc(t: ^testing.T) {
	tt: Text_Test
	widget_test_begin(&tt, t)
	settle(&tt, text_frame)
	tt.options = {
		rect = dvui.Rect{0, 0, 14 * tt.m.w + 12, 90},
		// Lets the mouse reach the end of the line.
		border = dvui.Rect{0, 0, 10, 0},
		margin = dvui.Rect{0, 0, -10, 0},
	}
	tt.text = "aaaa bbbb cccc dddd eeee"
	settle(&tt, text_frame)

	text_press(&tt, 15, 0)
	text_press(&tt, 15, 0, .Release)
	expect_selected(&tt, 15, 15)
	testing.expect_value(t, tt.selection.affinity, dvui.Text_Affinity.Before)
	press_key(&tt, .Down, SHIFT)
	expect_selected(&tt, 15, 24)
	// The second click selects the last word before the space.
	text_press(&tt, 15, 0)
	text_press(&tt, 15, 0, .Release)
	expect_selected(&tt, 10, 14)
	text_press(&tt, 15, 0)
	text_press(&tt, 15, 0, .Release)
	expect_selected(&tt, 0, 15)

	tt.backend.now += time.Second
	text_press(&tt, 0, 1)
	text_press(&tt, 0, 1, .Release)
	expect_selected(&tt, 15, 15)
	testing.expect_value(t, tt.selection.affinity, dvui.Text_Affinity.After)
	press_key(&tt, .Up, SHIFT)
	expect_selected(&tt, 15, 0)
	when ODIN_OS != .Darwin {
		press_key(&tt, .End, SHIFT)
		press_key(&tt, .End, SHIFT)
		expect_selected(&tt, 15, 15)
		testing.expect_value(t, tt.selection.affinity, dvui.Text_Affinity.Before)
		press_key(&tt, .Home, SHIFT)
		expect_selected(&tt, 15, 0)
	}
}

@(test)
test_text_layout_click :: proc(t: ^testing.T) {
	tt: Text_Test
	widget_test_begin(&tt, t)
	tt.text = "one "
	tt.link = "two"
	settle(&tt, text_frame)

	dvui.window_add_mouse_motion(&tt.window, text_point(&tt, 5, 0))
	settle(&tt, text_frame)
	testing.expect_value(t, tt.backend.cursor, dvui.Cursor.Hand)
	testing.expect(t, !tt.hovered)
	text_press(&tt, 5, 0)
	settle(&tt, text_frame)
	testing.expect_value(t, tt.clicks, 0)
	text_press(&tt, 5, 0, .Release)
	settle(&tt, text_frame)
	testing.expect_value(t, tt.clicks, 1)

	text_press(&tt, 1, 0)
	text_press(&tt, 1, 0, .Release)
	settle(&tt, text_frame)
	testing.expect_value(t, tt.clicks, 1)
	// Dragging does not click.
	text_press(&tt, 1, 0)
	dvui.window_add_mouse_motion(&tt.window, text_point(&tt, 5, 0))
	text_press(&tt, 5, 0, .Release)
	settle(&tt, text_frame)
	testing.expect_value(t, tt.clicks, 1)
	dvui.window_add_mouse_motion(&tt.window, text_point(&tt, 7, 0) + {2, 0})
	settle(&tt, text_frame)
	testing.expect(t, tt.hovered)
	testing.expect_value(t, tt.backend.cursor, dvui.Cursor.Text)

	// Fingers click too and cancel the selection.
	dvui.window_add_mouse_button(&tt.window, .Touch_0, .Press, text_point(&tt, 5, 0))
	dvui.window_add_mouse_button(&tt.window, .Touch_0, .Release, text_point(&tt, 5, 0))
	settle(&tt, text_frame)
	testing.expect_value(t, tt.clicks, 2)
	testing.expect_value(t, tt.selection.anchor, tt.selection.cursor)
}

@(test)
test_text_link :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.text_layout({}, {data_out = &wt.wds[0]}) {
			dvui.text_link("https://example.com", "link")
		}
	}
	settle(&wt, frame)
	for button in ([?]dvui.Mouse_Button{.Left, .Middle, .Right}) {
		mouse_button(&wt, wt.wds[0], .Press, button)
		mouse_button(&wt, wt.wds[0], .Release, button)
		settle(&wt, frame)
	}
	testing.expect_value(t, len(wt.backend.opened_urls), 2)
	for url in wt.backend.opened_urls do testing.expect_value(t, url, "https://example.com")
}

// Texts with different fonts are on the same baseline and clicking works where the text is.
@(test)
test_text_layout_baseline :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.text_layout({}, {data_out = &wt.wds[0]}) {
			if dvui.text_click("I", {color_text = dvui.RED}) do wt.count += 1
			dvui.text_add("I", {color_text = dvui.BLUE, font = dvui.font_make(size = 30)})
		}
	}
	bottom_of :: proc(wt: ^Widget_Test, color: dvui.Color_PMA) -> (bottom: f32) {
		for call in wt.backend.draw_calls {
			for v in call.vertices do if v.col == color do bottom = max(bottom, v.pos.y)
		}
		return
	}
	settle(&wt, frame)
	bottom := bottom_of(&wt, {255, 0, 0, 255})
	testing.expect(t, bottom > 30)
	testing.expect_value(t, bottom_of(&wt, {0, 0, 255, 255}), bottom)
	pos := dvui.Point_Physical{8, bottom - 5}
	dvui.window_add_mouse_button(&wt.window, .Left, .Press, pos)
	dvui.window_add_mouse_button(&wt.window, .Left, .Release, pos)
	settle(&wt, frame)
	testing.expect_value(t, wt.count, 1)
}

@(test)
test_text_layout_errors :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors: int
	{
		context.logger = count_errors(&errors)
		testing.expect(t, dvui.window_begin(&wt.window))
		dvui.text_add("a")
		testing.expect_value(t, errors, 1)
		if dvui.text_layout() {
			dvui.text_add("a")
			dvui.spacer()
			testing.expect(t, errors > 1)
		}
		dvui.window_end(&wt.window)
	}
}

// Dragging outside of the scroll area scrolls it and selects what appeared. Selecting by the keyboard scrolls too.
@(test)
test_text_layout_scrolling :: proc(t: ^testing.T) {
	tt: Text_Test
	widget_test_begin(&tt, t)
	frame :: proc(wt: ^Widget_Test) {
		wt.init.info = &wt.scroll
		if dvui.scroll_area(wt.init, {expand = .Both}) do text_frame(wt)
	}
	tt.text = strings.repeat("a\n", 40)
	defer delete(tt.text)
	settle(&tt, frame)
	text_press(&tt, 0, 0)
	dvui.window_add_mouse_motion(&tt.window, {10, 200})
	previous: int
	for _ in 0 ..< 10 {
		tt.backend.now += 20 * time.Millisecond
		testing.expect(t, run_frame(&tt, frame))
	}
	expect_near(t, f32(tt.scroll.offset.y), 40, 1)
	testing.expect(t, tt.selection.cursor > 10)
	for tt.scroll.offset.y < dvui.scroll_max(tt.scroll) {
		tt.backend.now += 20 * time.Millisecond
		testing.expect(t, run_frame(&tt, frame))
		testing.expect(t, tt.selection.cursor >= previous)
		previous = tt.selection.cursor
	}
	settle(&tt, frame)
	testing.expect_value(t, tt.selection.cursor, 80)
	text_press(&tt, 0, 0, .Release)
	settle(&tt, frame)

	tt.selection = {80, 80, .After}
	press_key(&tt, .Home if ODIN_OS != .Darwin else .Up, SHIFT + COMMAND)
	settle(&tt, frame)
	testing.expect_value(t, tt.selection.cursor, 0)
	testing.expect_value(t, tt.scroll.offset.y, 0)
}

// Whatever the user does, the selection must stay valid and all text must be in some line.
@(test)
test_text_layout_random :: proc(t: ^testing.T) {
	context.random_generator = rand.default_random_generator()
	rand.reset(9)
	tt: Text_Test
	widget_test_begin(&tt, t)
	PIECES := [?]string{"a", "ř", " ", "  ", "\n", "word", "-", "\t", "\r\n", "€uro", "\xff", "long_long_long_long"}
	KEYS := [?]dvui.Key{.Left, .Right, .Up, .Down, .Home, .End}
	for _ in 0 ..< 300 {
		b: strings.Builder
		for _ in 0 ..< rand.int_max(30) do strings.write_string(&b, rand.choice(PIECES[:]))
		tt.text = strings.to_string(b)
		tt.link = rand.choice([]string{"", "link", "two words"})
		tt.text_init.no_break_lines = rand.int_max(4) == 0
		tt.corner = {rand.float32() * 150, rand.float32() * 60} if rand.int_max(2) == 0 else {}
		tt.corner_x = f32(rand.int_max(2))
		tt.options.rect = dvui.Rect{0, 0, rand.float32() * 200, 100}
		for _ in 0 ..< 10 {
			pos := dvui.Point_Physical{rand.float32() * 220 - 10, rand.float32() * 120 - 10}
			switch rand.int_max(4) {
			case 0:
				dvui.window_add_mouse_button(&tt.window, .Left, .Press, pos)
			case 1:
				dvui.window_add_mouse_button(&tt.window, .Left, .Release, pos)
			case 2:
				dvui.window_add_mouse_motion(&tt.window, pos)
			case 3:
				press_key(&tt, rand.choice(KEYS[:]), SHIFT + (WORD if rand.int_max(2) == 0 else {}))
			}
			run_frame(&tt, text_frame)
			length := len(tt.text) + (len(tt.link) + 1 if tt.link != "" else 0)
			for pos in ([?]int{tt.selection.anchor, tt.selection.cursor}) {
				testing.expect(t, pos >= 0 && pos <= length)
				testing.expect(t, pos >= len(tt.text) || tt.text[pos] & 0xc0 != 0x80)
			}
			end := 0
			for line in tt.lines[:min(tt.line_count, len(tt.lines))] {
				testing.expect_value(t, line[0], end)
				end = line[1]
			}
			testing.expect(t, end == length || tt.line_count > len(tt.lines))
		}
		delete(b.buf)
	}
}

// The gradient exists only during the call which adds the text.
@(test)
test_text_local_gradient :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.text_layout() {
			stops := [2]dvui.Gradient_Stop{{dvui.RED, 0}, {dvui.RED, 1}}
			gradient := dvui.Gradient {
				stops = stops[:],
			}
			dvui.text_add("Text", {color_text = &gradient, color_fill = &gradient})
			stops = {{dvui.BLUE, 0}, {dvui.BLUE, 1}}
			gradient = {}
		}
	}
	settle(&wt, frame)
	red := 0
	for call in wt.backend.draw_calls {
		for v in call.vertices do if v.col == dvui.color_to_pma(dvui.RED) do red += 1
	}
	// The background and four letters.
	testing.expectf(t, red >= 5 * 4, "Only %v vertices are red", red)
}

@(test)
test_text_addf :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	settle(&wt, proc(wt: ^Widget_Test) {
		if dvui.text_layout() {
			dvui.text_addf("%v of ", 5)
			dvui.text_addf("%03d", 10)
		}
	})
	for _, c in wt.window.text_layouts do testing.expect_value(t, string(c.text[:]), "5 of 010")
}

@(test)
test_text_no_events :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		b := dvui.button_begin()
		if dvui.text_layout({no_events = true}) do dvui.text_add("Text")
		dvui.button_end(b)
		if b.clicked do wt.count += 1
		wt.wds[0] = b.wd
	}
	settle(&wt, frame)
	pos := dvui.rect_center(dvui.widget_rect_scale(&wt.wds[0], .Border).r)
	dvui.window_add_mouse_motion(&wt.window, pos)
	dvui.window_add_mouse_button(&wt.window, .Left, .Press, pos)
	dvui.window_add_mouse_button(&wt.window, .Left, .Release, pos)
	settle(&wt, frame)
	testing.expect_value(t, wt.window.focused, wt.wds[0].id)
	testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Hand)
}
