package tests

import "../dvui"
import "core:fmt"
import "core:sync"
import "core:testing"
import "core:thread"
import "core:time"

@(private = "file")
Dialog_Test :: struct {
	using wt:  Widget_Test,
	open:      bool,
	message:   string,
	settings:  dvui.Dialog_Init,
	responses: [dynamic]dvui.Dialog_Response,
}

@(private = "file", deferred_in = dialog_test_end)
dialog_test_begin :: proc(dt: ^Dialog_Test, t: ^testing.T) {
	widget_test_init(dt, t)
	dt.backend.pixel_size = {600, 400}
	dt.backend.window_size = {600, 400}
	dt.message = "Really?"
	dt.window.button_order = .Cancel_Ok
}

@(private = "file")
dialog_test_end :: proc(dt: ^Dialog_Test, t: ^testing.T) {
	widget_test_end(dt, t, 1)
	delete(dt.responses)
}

@(private = "file")
dialog_frame :: proc(wt: ^Widget_Test) {
	dt := container_of(wt, Dialog_Test, "wt")
	if dvui.button("Below", opts = {data_out = &dt.wds[0]}) do dt.count += 1
	response := dvui.dialog(&dt.open, "Title", dt.message, dt.settings)
	if response != .None do append(&dt.responses, response)
}

@(private = "file")
top_rect :: proc(wt: ^Widget_Test) -> dvui.Rect_Physical {
	return wt.window.subwindows[len(wt.window.subwindows) - 1].rect
}

@(private = "file")
click_at :: proc(wt: ^Widget_Test, pos: dvui.Point_Physical) {
	dvui.window_add_mouse_motion(&wt.window, pos)
	dvui.window_add_mouse_button(&wt.window, .Left, .Press, pos)
	dvui.window_add_mouse_button(&wt.window, .Left, .Release, pos)
}

// The last button is in the bottom right corner.
@(private = "file")
click_last_button :: proc(wt: ^Widget_Test) {
	r := top_rect(wt)
	click_at(wt, {r.x + r.w - 25, r.y + r.h - 25})
}

@(test)
test_dialog_responses :: proc(t: ^testing.T) {
	Action :: enum {
		Last_Button,
		Header,
		Enter,
		Tab_Enter,
		Escape,
		Escape_After_Click,
	}
	expected := [dvui.Button_Order][Action]dvui.Dialog_Response {
		.Cancel_Ok = {
			.Last_Button = .Ok,
			.Header = .Cancel,
			.Enter = .Ok,
			.Tab_Enter = .None, // Not checked.
			.Escape = .Cancel,
			.Escape_After_Click = .Cancel,
		},
		.Ok_Cancel = {
			.Last_Button = .Cancel,
			.Header = .Cancel,
			.Enter = .Ok,
			.Tab_Enter = .Cancel,
			.Escape = .Cancel,
			.Escape_After_Click = .Cancel,
		},
	}
	for not_modal in ([?]bool{false, true}) {
		dt: Dialog_Test
		dialog_test_begin(&dt, t)
		dt.settings = {
			cancel    = "Cancel",
			not_modal = not_modal,
		}
		settle(&dt, dialog_frame)
		press_key(&dt, .Tab)
		settle(&dt, dialog_frame)
		below := dt.window.focused
		testing.expect_value(t, below, dt.wds[0].id)
		for actions, order in expected {
			dt.window.button_order = order
			for response, action in actions {
				if response == .None do continue
				clear(&dt.responses)
				dt.open = true
				settle(&dt, dialog_frame)
				testing.expect(t, dt.window.focused != below)
				r := top_rect(&dt)
				switch action {
				case .Last_Button:
					click_last_button(&dt)
				case .Header:
					x := r.x + 16 if order == .Cancel_Ok else r.x + r.w - 16
					click_at(&dt, {x, r.y + 16})
				case .Enter:
					press_key(&dt, .Enter)
				case .Tab_Enter:
					press_key(&dt, .Tab)
					run_frame(&dt, dialog_frame)
					press_key(&dt, .Enter)
				case .Escape:
					press_key(&dt, .Escape)
				case .Escape_After_Click:
					click_at(&dt, {r.x + 10, r.y + r.h - 10})
					settle(&dt, dialog_frame)
					testing.expect_value(t, dt.window.focused, 0)
					press_key(&dt, .Escape)
				}
				settle(&dt, dialog_frame)
				testing.expectf(
					t,
					len(dt.responses) == 1 && dt.responses[0] == response,
					"%v %v: %v",
					order,
					action,
					dt.responses,
				)
				testing.expect(t, !dt.open)
				testing.expect_value(t, len(dt.window.subwindows), 1)
				testing.expect_value(t, dt.window.focused, below)
			}
		}
		testing.expect_value(t, dt.count, 0)
	}
}

@(test)
test_dialog_default_button :: proc(t: ^testing.T) {
	dt: Dialog_Test
	dialog_test_begin(&dt, t)
	dt.settings = {
		cancel         = "Cancel",
		default_button = .Cancel,
	}
	dt.open = true
	settle(&dt, dialog_frame)
	press_key(&dt, .Enter)
	settle(&dt, dialog_frame)
	testing.expect_value(t, len(dt.responses), 1)
	testing.expect_value(t, dt.responses[0], dvui.Dialog_Response.Cancel)

	dt.settings.default_button = .None
	dt.open = true
	settle(&dt, dialog_frame)
	press_key(&dt, .Enter)
	settle(&dt, dialog_frame)
	testing.expect(t, dt.open)
	testing.expect_value(t, len(dt.responses), 1)
}

// Escape and clicks belong to the widget below when the dialog does not have focus.
@(test)
test_dialog_not_modal :: proc(t: ^testing.T) {
	for not_modal in ([?]bool{false, true}) {
		dt: Dialog_Test
		dialog_test_begin(&dt, t)
		dt.settings.not_modal = not_modal
		dt.open = true
		settle(&dt, dialog_frame)
		mouse_click(&dt, dt.wds[0])
		settle(&dt, dialog_frame)
		testing.expect_value(t, dt.count, 1 if not_modal else 0)
		press_key(&dt, .Escape)
		settle(&dt, dialog_frame)
		testing.expect_value(t, dt.open, not_modal)
	}
}

@(test)
test_dialog_long_message :: proc(t: ^testing.T) {
	dt: Dialog_Test
	dialog_test_begin(&dt, t)
	dt.message = "This message is so long that it cannot be in one line. It must be broken into more of them."
	dt.open = true
	settle(&dt, dialog_frame)
	r := top_rect(&dt)
	testing.expect(t, r.w > 390 && r.w <= 410)
	testing.expect(t, r.h > 110 && r.h < 150)
	testing.expect_value(t, dvui.rect_center(r), dvui.Point_Physical{300, 200})
}

@(private = "file")
Added_Test :: struct {
	using dt: Dialog_Test,
	add:      int,
	from:     dvui.Widget_Data,
}

@(private = "file")
added_frame :: proc(wt: ^Widget_Test) {
	at := container_of(container_of(wt, Dialog_Test, "wt"), Added_Test, "dt")
	closed :: proc(response: dvui.Dialog_Response, user_data: rawptr) {
		at := (^Added_Test)(user_data)
		append(&at.responses, response)
		// The follow-up dialog.
		if response == .Ok do dvui.dialog_add("Next", "Next", {on_close = closed, user_data = at})
	}
	if dvui.floating_window({}, {rect = dvui.Rect{300, 200, 200, 100}, data_out = &at.from}) {
		for _ in 0 ..< at.add {
			// The dialog must have its own copy.
			text := [?]u8{'A', 'B', 'C'}
			message := string(text[:])
			dvui.dialog_add(message, message, {cancel = message, on_close = closed, user_data = at})
			text = {}
		}
	}
	at.add = 0
}

@(test)
test_dialog_add :: proc(t: ^testing.T) {
	at: Added_Test
	dialog_test_begin(&at, t)
	settle(&at, added_frame)
	at.add = 2
	settle(&at, added_frame)
	testing.expect_value(t, len(at.window.subwindows), 4)
	// Both are around the window, but not exactly over each other.
	first, second := at.window.subwindows[2].rect, at.window.subwindows[3].rect
	center := dvui.rect_center(first)
	testing.expect(t, abs(center.x - 400) <= 1 && abs(center.y - 250) <= 1)
	testing.expect(t, first != second)

	press_key(&at, .Escape)
	settle(&at, added_frame)
	testing.expect_value(t, len(at.responses), 1)
	testing.expect_value(t, len(at.window.subwindows), 3)
	press_key(&at, .Enter)
	settle(&at, added_frame)
	testing.expect_value(t, len(at.responses), 2)
	testing.expect_value(t, len(at.window.subwindows), 3)
	press_key(&at, .Escape)
	settle(&at, added_frame)
	testing.expect_value(t, len(at.window.subwindows), 2)
	testing.expect_value(t, len(at.responses), 3)
	for response, i in ([?]dvui.Dialog_Response{.Cancel, .Ok, .Cancel}) {
		testing.expect_value(t, at.responses[i], response)
	}

	// The window is destroyed with a shown dialog and also with one which was not shown yet.
	at.add = 1
	settle(&at, added_frame)
	dvui.dialog_add("Last", "Last", {window = &at.window})
	testing.expect_value(t, at.backend.wake_count, 1)
}

@(private = "file")
Toast_Test :: struct {
	using wt: Widget_Test,
	message:  string, // Added in the next frame.
	settings: dvui.Toast_Init,
	windowed: bool, // Uses the floating window as the area.
}

@(private = "file")
toast_frame :: proc(wt: ^Widget_Test) {
	tt := container_of(wt, Toast_Test, "wt")
	if dvui.button("Below", opts = {rect = dvui.Rect{0, 0, 600, 400}, data_out = &tt.wds[0]}) do tt.count += 1
	if !tt.hidden {
		if dvui.floating_window({}, {rect = dvui.Rect{300, 100, 200, 200}, data_out = &tt.wds[1]}) do dvui.label("A")
	}
	if tt.windowed do tt.settings.area = tt.wds[1].id
	if tt.message != "" do dvui.toast(tt.message, tt.settings)
	tt.message = ""
}

@(private = "file", deferred_in = toast_test_end)
toast_test_begin :: proc(tt: ^Toast_Test, t: ^testing.T) {
	widget_test_init(tt, t)
	tt.backend.pixel_size = {600, 400}
	tt.backend.window_size = {600, 400}
	settle(tt, toast_frame)
	mouse_button(tt, tt.wds[1], .Press)
	mouse_button(tt, tt.wds[1], .Release)
	settle(tt, toast_frame)
}

@(private = "file")
toast_test_end :: proc(tt: ^Toast_Test, t: ^testing.T) {
	widget_test_end(tt, t, 1)
}

// Lets time go while something is animated. Returns how long the window wants to wait then.
@(private = "file")
toast_animate :: proc(wt: ^Widget_Test, frame := toast_frame) -> (wait: Maybe(time.Duration)) {
	for _ in 0 ..< 100 {
		wt.backend.now += 20 * time.Millisecond
		assert(dvui.window_begin(&wt.window))
		frame(wt)
		wait = dvui.window_end(&wt.window)
		if wait != time.Duration(0) do return
	}
	testing.fail_now(wt.t, "Frames do not settle")
}

@(test)
test_toast_time :: proc(t: ^testing.T) {
	tt: Toast_Test
	toast_test_begin(&tt, t)

	tt.message = "Saved"
	wait := toast_animate(&tt).? or_else 0
	testing.expect(t, wait > 4 * time.Second && wait <= 5 * time.Second)
	testing.expect_value(t, len(tt.window.subwindows), 3)
	center := dvui.rect_center(top_rect(&tt))
	testing.expect(t, abs(center.x - 300) <= 1 && abs(center.y - 280) <= 1)
	one := top_rect(&tt).h

	// The same message only starts measuring time again.
	tt.backend.now += 4 * time.Second
	tt.message = "Saved"
	wait = toast_animate(&tt).? or_else 0
	testing.expect(t, wait > 4 * time.Second && wait <= 5 * time.Second)
	testing.expect_value(t, top_rect(&tt).h, one)
	tt.message = "Loaded"
	toast_animate(&tt)
	testing.expect_value(t, top_rect(&tt).h, 2 * one)

	// Nothing is left after them and the last frame does not wait for anything.
	tt.backend.now += 5 * time.Second
	testing.expect_value(t, toast_animate(&tt), nil)
	testing.expect_value(t, len(tt.window.subwindows), 2)

	tt.settings.duration = time.Second
	tt.message = "Saved"
	wait = toast_animate(&tt).? or_else 0
	testing.expect(t, wait > 0 && wait < time.Second)

	// While it is disappearing, the same message is a new toast.
	tt.backend.now += time.Second
	run_frame(&tt, toast_frame)
	tt.backend.now += 100 * time.Millisecond
	tt.message = "Saved"
	run_frame(&tt, toast_frame)
	run_frame(&tt, toast_frame)
	run_frame(&tt, toast_frame)
	testing.expect_value(t, top_rect(&tt).h, 2 * one)
	wait = toast_animate(&tt).? or_else 0
	testing.expect(t, wait > 0)
	testing.expect_value(t, top_rect(&tt).h, one)
}

@(test)
test_toast_click :: proc(t: ^testing.T) {
	tt: Toast_Test
	toast_test_begin(&tt, t)
	press_key(&tt, .Tab)
	settle(&tt, toast_frame)
	focused, subwindow := tt.window.focused, tt.window.focused_subwindow

	tt.settings.until_click = true
	tt.message = "Click"
	testing.expect_value(t, toast_animate(&tt), nil)
	tt.backend.now += time.Hour
	testing.expect_value(t, toast_animate(&tt), nil)
	testing.expect_value(t, len(tt.window.subwindows), 3)

	// Moving the window to the front does not cover the toast.
	dvui.window_add_mouse_button(&tt.window, .Left, .Press, {320, 120})
	dvui.window_add_mouse_button(&tt.window, .Left, .Release, {320, 120})
	toast_animate(&tt)
	testing.expect(t, tt.window.subwindows[2].id != tt.wds[1].id)

	click_at(&tt, dvui.rect_center(top_rect(&tt)))
	testing.expect_value(t, toast_animate(&tt), nil)
	testing.expect_value(t, len(tt.window.subwindows), 2)
	testing.expect_value(t, tt.count, 0)
	testing.expect_value(t, tt.window.focused, focused)
	testing.expect_value(t, tt.window.focused_subwindow, subwindow)
}

@(test)
test_toast_area :: proc(t: ^testing.T) {
	tt: Toast_Test
	toast_test_begin(&tt, t)
	tt.windowed = true
	tt.settings.until_click = true
	tt.message = "Here"
	toast_animate(&tt)
	center := dvui.rect_center(top_rect(&tt))
	testing.expect(t, abs(center.x - 400) <= 1 && abs(center.y - 240) <= 1)

	// The window disappears, but the message is not lost.
	tt.hidden = true
	toast_animate(&tt)
	testing.expect_value(t, len(tt.window.subwindows), 2)
	r := top_rect(&tt)
	center = dvui.rect_center(r)
	testing.expect(t, abs(center.x - 300) <= 1 && abs(center.y - 280) <= 1)

	tt.message = "Here"
	toast_animate(&tt)
	testing.expect_value(t, top_rect(&tt), r)
	testing.expect_value(t, len(tt.window.toasts.shown), 1)
}

@(test)
test_toasts_show :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		box := dvui.box_begin({}, {rect = dvui.Rect{100, 0, 60, 60}})
		if wt.count == 0 {
			dvui.toast("A", {area = box.id})
			// The application chose another place for toasts of the whole window.
			dvui.toast("B")
		}
		dvui.toasts_show(box.id, dvui.widget_rect_scale(box, .Content).r)
		dvui.box_end(box)
		dvui.toasts_show(dvui.current_window().id, {0, 0, 60, 60})
		wt.count += 1
	}
	for _ in 0 ..< 60 {
		wt.backend.now += 20 * time.Millisecond
		run_frame(&wt, frame)
	}
	testing.expect_value(t, len(wt.window.subwindows), 3)
	for s, i in wt.window.subwindows {
		if i == 0 do continue
		center := dvui.rect_center(s.rect)
		testing.expect(t, abs(center.x - 30) <= 1 || abs(center.x - 130) <= 1)
		testing.expect(t, abs(center.y - 42) <= 1)
	}
}

@(test)
test_dialogs_from_threads :: proc(t: ^testing.T) {
	THREADS :: 4
	COUNT :: 50
	Shared :: struct {
		window: ^dvui.Window,
		done:   int, // Accessed atomically.
		closed: int,
	}
	add :: proc(data: rawptr) {
		shared := (^Shared)(data)
		for i in 0 ..< COUNT {
			closed :: proc(_: dvui.Dialog_Response, user_data: rawptr) {
				(^Shared)(user_data).closed += 1
			}
			buffer: [32]u8
			text := fmt.bprintf(buffer[:], "Message %v", i)
			dvui.dialog_add(text, text, {window = shared.window, on_close = closed, user_data = shared})
			dvui.toast(text, {window = shared.window, duration = time.Millisecond})
		}
		sync.atomic_add(&shared.done, 1)
	}
	wt: Widget_Test
	widget_test_begin(&wt, t)
	shared := Shared {
		window = &wt.window,
	}
	threads: [THREADS]^thread.Thread
	for &th in threads do th = thread.create_and_start_with_data(&shared, add)
	frame :: proc(_: ^Widget_Test) {}
	for frames := 0; shared.closed < THREADS * COUNT; frames += 1 {
		if sync.atomic_load(&shared.done) == THREADS && frames > 100_000 do break
		wt.backend.now += time.Millisecond
		press_key(&wt, .Escape)
		run_frame(&wt, frame)
	}
	for th in threads do thread.destroy(th)
	testing.expect_value(t, shared.closed, THREADS * COUNT)
	testing.expect_value(t, wt.backend.wake_count, 2 * THREADS * COUNT)
	for _ in 0 ..< 200 {
		wt.backend.now += 20 * time.Millisecond
		run_frame(&wt, frame)
	}
	testing.expect_value(t, len(wt.window.toasts.shown), 0)
	testing.expect_value(t, len(wt.window.subwindows), 1)
	testing.expect(t, !run_frame(&wt, frame))
}
