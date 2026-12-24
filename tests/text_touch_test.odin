package tests

import "../dvui"
import "core:math/rand"
import "core:strings"
import "core:testing"
import "core:time"

@(private = "file")
touch :: proc(
	wt: ^Widget_Test,
	action: dvui.Mouse_Action,
	pos: dvui.Point_Physical,
	button := dvui.Mouse_Button.Touch_0,
) {
	if action == .Motion do dvui.window_add_mouse_motion(&wt.window, pos, button)
	else do dvui.window_add_mouse_button(&wt.window, button, action, pos)
}

// Handles move by whole frames, so everything is processed separately.
@(private = "file")
run_frames :: proc(wt: ^Widget_Test, frame: proc(_: ^Widget_Test)) {
	for _ in 0 ..< 4 do run_frame(wt, frame)
}

@(private = "file")
tap :: proc(wt: ^Widget_Test, frame: proc(_: ^Widget_Test), pos: dvui.Point_Physical) {
	touch(wt, .Press, pos)
	run_frames(wt, frame)
	touch(wt, .Release, pos)
	run_frames(wt, frame)
}

@(private = "file")
hold :: proc(wt: ^Widget_Test, frame: proc(_: ^Widget_Test), pos: dvui.Point_Physical) {
	touch(wt, .Press, pos)
	run_frames(wt, frame)
	wt.backend.now += 600 * time.Millisecond
	run_frames(wt, frame)
}

// Rects of shown subwindows over the main one. Only handles have the size 36x36.
@(private = "file")
floating_rects :: proc(wt: ^Widget_Test) -> (handles: [dynamic]dvui.Rect_Physical, menu: Maybe(dvui.Rect_Physical)) {
	handles.allocator = context.temp_allocator
	for s in wt.window.subwindows[1:] {
		if dvui.rect_empty(s.rect) do continue
		if s.rect.w == 36 && s.rect.h == 36 do append(&handles, s.rect)
		else do menu = s.rect
	}
	return
}

@(private = "file")
expect_floating :: proc(wt: ^Widget_Test, handle_count: int, has_menu: bool, loc := #caller_location) {
	handles, menu := floating_rects(wt)
	testing.expect_value(wt.t, len(handles), handle_count, loc)
	testing.expect_value(wt.t, menu != nil, has_menu, loc)
}

// Center of the button in the menu, which has count buttons.
@(private = "file")
menu_button :: proc(wt: ^Widget_Test, index, count: int, loc := #caller_location) -> dvui.Point_Physical {
	_, menu := floating_rects(wt)
	r, ok := menu.?
	testing.expect(wt.t, ok, "The menu is not shown", loc = loc)
	testing.expect_value(wt.t, r.w, f32(count) * 36 + 2, loc)
	return {r.x + 1 + 36 * (f32(index) + 0.5), r.y + r.h / 2}
}

@(private = "file")
entry_begin :: proc(et: ^Entry_Test, t: ^testing.T, text: string) {
	widget_test_init(et, t)
	et.backend.pixel_size, et.backend.window_size = {400, 300}, {400, 300}
	et.options.rect = dvui.Rect{100, 100, 200, 0}
	strings.write_string(&et.builder, text)
	settle(et, entry_frame)
}

@(private = "file")
entry_pos :: proc(column: f32, et: ^Entry_Test) -> dvui.Point_Physical {
	return {107 + column * et.m.w, 107 + et.line_h / 2}
}

@(test)
test_touch_entry :: proc(t: ^testing.T) {
	et: Entry_Test
	entry_begin(&et, t, "one two three")
	defer entry_test_end(&et, t, "")

	// Tapping only moves the cursor.
	tap(&et, entry_frame, entry_pos(5, &et))
	expect_entry(&et, "one t|wo three")
	expect_floating(&et, 1, false)
	handles, _ := floating_rects(&et)
	testing.expect_value(t, handles[0].x, entry_pos(5, &et).x - 18)
	testing.expect(t, abs(handles[0].y - 107 - et.line_h) < 5)

	// Tapping the handle shows and hides the menu.
	tap(&et, entry_frame, dvui.rect_center(handles[0]))
	expect_floating(&et, 1, true)
	tap(&et, entry_frame, dvui.rect_center(handles[0]))
	expect_floating(&et, 1, false)

	// The handle moves with the finger and the cursor stays above it.
	finger := dvui.rect_center(handles[0]) + {4, 5}
	touch(&et, .Press, finger)
	run_frames(&et, entry_frame)
	touch(&et, .Motion, finger + {3 * et.m.w, 0})
	expect_entry(&et, "one two |three")
	touch(&et, .Motion, finger + {-2 * et.m.w, 90})
	expect_entry(&et, "one| two three")
	touch(&et, .Release, finger + {-2 * et.m.w, 90})
	expect_entry(&et, "one| two three")
	expect_floating(&et, 1, false)

	// Holding selects a word. The menu waits for the end of the touch.
	hold(&et, entry_frame, entry_pos(5.2, &et))
	expect_entry(&et, "one [two| three")
	expect_floating(&et, 2, false)
	touch(&et, .Release, entry_pos(5.2, &et))
	expect_entry(&et, "one [two| three")
	expect_floating(&et, 2, true)
	testing.expect_value(t, et.window.focused, et.wd.id)

	// Copy hides the menu, but the selection stays.
	tap(&et, entry_frame, menu_button(&et, 1, 4))
	testing.expect_value(t, et.backend.clipboard, "two")
	expect_entry(&et, "one [two| three")
	expect_floating(&et, 2, false)
	testing.expect_value(t, et.window.focused, et.wd.id)

	// Both ends can be moved, also over each other.
	handles, _ = floating_rects(&et)
	finger = dvui.rect_center(handles[1])
	touch(&et, .Press, finger)
	run_frames(&et, entry_frame)
	touch(&et, .Motion, finger + {-3 * et.m.w, 0})
	expect_entry(&et, "one [two| three") // Something must stay selected.
	touch(&et, .Motion, finger + {-7 * et.m.w, 0})
	expect_entry(&et, "|one [two three")
	touch(&et, .Release, finger + {-7 * et.m.w, 0})
	expect_entry(&et, "|one [two three")
	expect_floating(&et, 2, true)

	tap(&et, entry_frame, menu_button(&et, 0, 4))
	expect_entry(&et, "|two three")
	testing.expect_value(t, et.backend.clipboard, "one ")
	expect_floating(&et, 1, false)
	handles, _ = floating_rects(&et)
	tap(&et, entry_frame, dvui.rect_center(handles[0]))
	tap(&et, entry_frame, menu_button(&et, 0, 2)) // Paste
	expect_entry(&et, "one |two three")

	handles, _ = floating_rects(&et)
	tap(&et, entry_frame, dvui.rect_center(handles[0]))
	tap(&et, entry_frame, menu_button(&et, 1, 2)) // Select all
	expect_entry(&et, "[one two three|")
	tap(&et, entry_frame, menu_button(&et, 2, 3)) // Everything is selected, so only three buttons are left.
	expect_entry(&et, "one |")
	entry_key(&et, .Z, COMMAND)
	expect_entry(&et, "[one two three|")
	// Handles are only for fingers.
	expect_floating(&et, 0, false)

	tap(&et, entry_frame, entry_pos(2, &et))
	expect_floating(&et, 1, false)
	dvui.window_add_text(&et.window, "x")
	expect_entry(&et, "onx|e two three")
	expect_floating(&et, 0, false)

	// The handle disappears together with focus.
	tap(&et, entry_frame, entry_pos(2, &et))
	expect_floating(&et, 1, false)
	tap(&et, entry_frame, {390, 290})
	expect_floating(&et, 0, false)
	entry_key(&et, .Tab)
	run_frames(&et, entry_frame)
	testing.expect_value(t, et.window.focused, et.wd.id)
	expect_floating(&et, 0, false)
}

@(test)
test_touch_entry_special :: proc(t: ^testing.T) {
	{
		// Nothing can be copied from a password.
		et: Entry_Test
		entry_begin(&et, t, "secret word")
		defer entry_test_end(&et, t, "")
		et.entry_init.password_char = '*'
		hold(&et, entry_frame, entry_pos(2, &et))
		touch(&et, .Release, entry_pos(2, &et))
		run_frames(&et, entry_frame)
		_ = menu_button(&et, 0, 2) // Paste and Select all.
		testing.expect_value(t, et.backend.primary, "")
	}
	{
		// There is nothing to select, but the user can paste.
		et: Entry_Test
		entry_begin(&et, t, "")
		defer entry_test_end(&et, t, "")
		et.entry_init.placeholder = "placeholder"
		tap(&et, entry_frame, entry_pos(2, &et))
		expect_floating(&et, 0, false)
		hold(&et, entry_frame, entry_pos(2, &et))
		touch(&et, .Release, entry_pos(2, &et))
		run_frames(&et, entry_frame)
		et.backend.clipboard = strings.clone("abc")
		tap(&et, entry_frame, menu_button(&et, 0, 1))
		expect_entry(&et, "abc|")
	}
	{
		et: Entry_Test
		entry_begin(&et, t, "text")
		defer entry_test_end(&et, t, "")
		et.entry_init.disabled = true
		hold(&et, entry_frame, entry_pos(2, &et))
		touch(&et, .Release, entry_pos(2, &et))
		expect_entry(&et, "|text")
		expect_floating(&et, 0, false)
	}
}

// Handles and the menu do not leave the window.
@(test)
test_touch_edges :: proc(t: ^testing.T) {
	for bottom in ([?]bool{false, true}) {
		et: Entry_Test
		entry_begin(&et, t, "word")
		defer entry_test_end(&et, t, "")
		y: f32 = 270 if bottom else 0
		et.options.rect = dvui.Rect{0, y, 200, 0}
		run_frames(&et, entry_frame)
		pos := dvui.Point_Physical{7 + et.m.w, y + 7 + et.line_h / 2}
		hold(&et, entry_frame, pos)
		touch(&et, .Release, pos)
		expect_entry(&et, "[word|")
		handles, menu := floating_rects(&et)
		testing.expect_value(t, len(handles), 2)
		append(&handles, menu.? or_else {})
		line := dvui.Rect_Physical{7, y + 7, 4 * et.m.w, et.line_h * 0.8}
		for r, i in handles {
			testing.expect_value(t, dvui.rect_intersect(r, et.window.rect_pixels), r)
			testing.expect(t, dvui.rect_empty(dvui.rect_intersect(r, line)))
			if i < 2 do testing.expect(t, dvui.rect_empty(dvui.rect_intersect(r, handles[2])))
		}
	}
}

@(test)
test_touch_layout :: proc(t: ^testing.T) {
	tt: Text_Test
	widget_test_begin(&tt, t)
	tt.backend.pixel_size, tt.backend.window_size = {400, 300}, {400, 300}
	tt.text = "one two\nthree four"
	settle(&tt, text_frame)

	tap(&tt, text_frame, text_point(&tt, 1, 0))
	expect_floating(&tt, 0, false)
	hold(&tt, text_frame, text_point(&tt, 5, 0))
	testing.expect_value(t, tt.selection, dvui.Text_Selection{4, 7, .After})

	// The same touch can continue by selecting more words.
	touch(&tt, .Motion, text_point(&tt, 2, 1))
	run_frames(&tt, text_frame)
	testing.expect_value(t, tt.selection, dvui.Text_Selection{4, 13, .After})
	expect_floating(&tt, 2, false)
	touch(&tt, .Release, text_point(&tt, 2, 1))
	run_frames(&tt, text_frame)
	expect_floating(&tt, 2, true)
	testing.expect_value(t, tt.backend.primary, "two\nthree")
	tap(&tt, text_frame, menu_button(&tt, 0, 2))
	testing.expect_value(t, tt.backend.clipboard, "two\nthree")

	// Tapping the text ends it.
	tap(&tt, text_frame, text_point(&tt, 1, 0))
	expect_floating(&tt, 0, false)
	testing.expect_value(t, tt.selection.anchor, tt.selection.cursor)

	// The mouse does not show handles.
	hold(&tt, text_frame, text_point(&tt, 1, 0))
	touch(&tt, .Release, text_point(&tt, 1, 0))
	run_frames(&tt, text_frame)
	expect_floating(&tt, 2, true)
	text_press(&tt, 0, 0)
	text_press(&tt, 0, 0, .Release)
	run_frames(&tt, text_frame)
	expect_floating(&tt, 0, false)
}

// Timers for holding a finger are separate from the timer of the application and disappear with the widget.
@(test)
test_touch_timer :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if wt.hidden do return
		if dvui.text_layout(opts = {data_out = &wt.wds[0]}) do dvui.text_add("text")
	}
	start_timer :: proc(wt: ^Widget_Test) {
		frame(wt)
		dvui.timer_start(wt.wds[0].id, time.Second)
	}
	expect_timer :: proc(wt: ^Widget_Test) {
		frame(wt)
		testing.expect(wt.t, dvui.timer_get(wt.wds[0].id) != nil)
	}
	settle(&wt, frame)
	run_frame(&wt, start_timer)
	id := wt.wds[0].id
	mouse_click(&wt, wt.wds[0])
	run_frame(&wt, expect_timer)
	mouse_button(&wt, wt.wds[0], .Press, .Touch_0)
	run_frame(&wt, expect_timer)
	testing.expect_value(t, len(wt.window.animations), 2)

	// The timer of the application keeps the ID, but the other timer is lost.
	wt.hidden = true
	run_frame(&wt, frame)
	run_frame(&wt, frame)
	testing.expect_value(t, len(wt.window.animations), 1)
	wt.hidden = false
	run_frame(&wt, expect_timer)
	testing.expect_value(t, wt.wds[0].id, id)
	testing.expect_value(t, len(wt.window.animations), 1)
}

@(private = "file")
Touch_Scroll_Test :: struct {
	using wt:   Widget_Test,
	selection:  dvui.Text_Selection,
	menu_open:  bool,
	menu_first: bool,
}

@(private = "file")
touch_scroll_frame :: proc(wt: ^Widget_Test) {
	st := container_of(wt, Touch_Scroll_Test, "wt")
	st.backend.now += 20 * time.Millisecond
	st.menu_open = false
	menu :: proc(st: ^Touch_Scroll_Test) {
		if dvui.context_menu() {
			dvui.menu_item("Item")
			st.menu_open = true
		}
	}
	if dvui.box({}, {expand = .Both}) {
		if st.menu_first do menu(st)
		if dvui.scroll_area({info = &st.scroll}, {rect = dvui.Rect{100, 50, 200, 100}}) {
			if dvui.text_layout({selection = &st.selection}, {expand = .Horizontal}) {
				for i in 0 ..< 50 do dvui.text_addf("line %v\n", i)
			}
		}
		if !st.menu_first do menu(st)
	}
}

@(test)
test_touch_scrolling :: proc(t: ^testing.T) {
	st: Touch_Scroll_Test
	widget_test_begin(&st, t)
	st.backend.pixel_size, st.backend.window_size = {400, 300}, {400, 300}
	run_frames(&st, touch_scroll_frame)

	// Holding the text selects it and the context menu around it opens only elsewhere.
	for menu_first in ([?]bool{false, true}) {
		st.menu_first = menu_first
		st.selection = {}
		run_frames(&st, touch_scroll_frame)
		hold(&st, touch_scroll_frame, {112, 65})
		testing.expect(t, st.selection.anchor != st.selection.cursor)
		testing.expect(t, !st.menu_open)
		touch(&st, .Release, {112, 65})
		run_frames(&st, touch_scroll_frame)
		testing.expect(t, !st.menu_open)
	}
	expect_floating(&st, 2, true)

	// Dragging a handle under the area scrolls it.
	handles, _ := floating_rects(&st)
	finger := dvui.rect_center(handles[1])
	touch(&st, .Press, finger)
	run_frames(&st, touch_scroll_frame)
	touch(&st, .Motion, {150, 290})
	for _ in 0 ..< 60 do run_frame(&st, touch_scroll_frame)
	testing.expect(t, st.scroll.offset.y > 100)
	testing.expect_value(t, st.selection.anchor, 0)
	testing.expect(t, st.selection.cursor > 50)
	touch(&st, .Release, {150, 290})
	run_frames(&st, touch_scroll_frame)
	// The beginning is not visible.
	expect_floating(&st, 1, true)

	// Moving over the text still scrolls and keeps the selection.
	offset, selection := st.scroll.offset.y, st.selection
	touch(&st, .Press, {250, 100})
	run_frames(&st, touch_scroll_frame)
	touch(&st, .Motion, {250, 90})
	touch(&st, .Motion, {250, 60})
	touch(&st, .Release, {250, 60})
	run_frames(&st, touch_scroll_frame)
	testing.expect(t, st.scroll.offset.y > offset)
	testing.expect_value(t, st.selection, selection)

	hold(&st, touch_scroll_frame, {350, 250})
	testing.expect(t, st.menu_open)
	expect_floating(&st, 0, true)
}

@(test)
test_touch_random :: proc(t: ^testing.T) {
	for _ in 0 ..< 60 {
		et: Entry_Test
		entry_begin(&et, t, "žluťoučký kůň úpěl\nďábelské ódy")
		defer entry_test_end(&et, t, "")
		et.entry_init.multiline = true
		et.entry_init.password_char = '•' if rand.int_max(4) == 0 else 0
		et.options.max_size_content = dvui.Size{200, 60}
		down: [2]bool
		pos: [2]dvui.Point_Physical
		for _ in 0 ..< 150 {
			i := rand.int_max(2)
			button := dvui.Mouse_Button(int(dvui.Mouse_Button.Touch_0) + i)
			switch rand.int_max(5) {
			case 0:
				if down[i] do break
				pos[i] = {90 + rand.float32() * 220, 40 + rand.float32() * 200}
				handles, _ := floating_rects(&et)
				if len(handles) > 0 && rand.int_max(2) == 0 do pos[i] = dvui.rect_center(rand.choice(handles[:]))
				touch(&et, .Press, pos[i], button)
				down[i] = true
			case 1:
				if !down[i] do break
				touch(&et, .Release, pos[i], button)
				down[i] = false
			case 2, 3:
				if !down[i] do break
				pos[i] += {rand.float32() * 60 - 30, rand.float32() * 60 - 30}
				touch(&et, .Motion, pos[i], button)
			case 4:
				if rand.int_max(4) == 0 do dvui.window_add_text(&et.window, "ř")
				else do et.backend.now += 300 * time.Millisecond
			}
			run_frame(&et, entry_frame)
			text := strings.to_string(et.builder)
			for p in ([?]int{et.selection.anchor, et.selection.cursor}) {
				testing.expect(t, p >= 0 && p <= len(text))
				testing.expect(t, p == len(text) || text[p] & 0xc0 != 0x80)
			}
		}
		for i in 0 ..< 2 do touch(&et, .Release, pos[i], dvui.Mouse_Button(int(dvui.Mouse_Button.Touch_0) + i))
		tap(&et, entry_frame, {390, 290})
		// Scrolling started by a finger continues for some time.
		for _ in 0 ..< 200 do run_frame(&et, entry_frame)
		settle(&et, entry_frame)
		testing.expect_value(t, len(et.window.subwindows), 1)
	}
}
