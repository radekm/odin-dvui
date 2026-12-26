package tests

import "../dvui"
import "core:fmt"
import "core:log"
import "core:strings"
import "core:testing"
import "core:time"

@(private = "file")
Debug_Test :: struct {
	using wt:    Widget_Test,
	entry:       strings.Builder,
	modal:       bool,
	os_window:   bool,
	child_count: int,
}

@(private = "file")
debug_frame :: proc(wt: ^Widget_Test) {
	dt := container_of(wt, Debug_Test, "wt")
	name := fmt.aprintf("Page %v", 1, allocator = dvui.frame_allocator())
	if dvui.box({}, {name = name, data_out = &dt.wds[0]}) {
		if dvui.button("Button", opts = {data_out = &dt.wds[1]}) do dt.count += 1
		dvui.text_entry(&dt.entry, opts = {data_out = &dt.wds[2]})
	}
	if dt.modal {
		if dvui.floating_window({modal = true}, {rect = dvui.Rect{0, 300, 100, 100}, data_out = &dt.wds[3]}) {
			dvui.label("Modal")
		}
	}
	if dt.os_window {
		if dvui.os_window({size = {300, 200}}) {
			if dvui.button("Child", opts = {data_out = &dt.wds[4]}) do dt.child_count += 1
		}
	}
}

@(private = "file", deferred_in = debug_test_end)
debug_test_begin :: proc(dt: ^Debug_Test, t: ^testing.T) {
	widget_test_init(dt, t)
	dt.backend.pixel_size, dt.backend.window_size = {800, 600}, {800, 600}
	dt.entry = strings.builder_make()
	settle(dt, debug_frame)
}

@(private = "file")
debug_test_end :: proc(dt: ^Debug_Test, t: ^testing.T) {
	strings.builder_destroy(&dt.entry)
	widget_test_end(dt, t, 1)
}

@(private = "file")
center_of :: proc(wd: dvui.Widget_Data) -> dvui.Point_Physical {
	r := wd.rect_scale.r
	return {r.x + r.w / 2, r.y + r.h / 2}
}

@(private = "file")
click_at :: proc(w: ^dvui.Window, pos: dvui.Point_Physical) -> (pressed_gui, released_gui: bool) {
	dvui.window_add_mouse_motion(w, pos)
	pressed_gui = dvui.window_add_mouse_button(w, .Left, .Press, pos)
	released_gui = dvui.window_add_mouse_button(w, .Left, .Release, pos)
	return
}

@(test)
test_debug_pick :: proc(t: ^testing.T) {
	dt: Debug_Test
	debug_test_begin(&dt, t)
	w := &dt.window
	d := &w.debug
	pos := center_of(dt.wds[1])

	// Nothing is picked without the window.
	d.follow = .Mouse_Until_Click
	click_at(w, pos)
	settle(&dt, debug_frame)
	testing.expect_value(t, dt.count, 1)
	testing.expect_value(t, d.follow, dvui.Debug_Follow.None)
	testing.expect_value(t, len(w.subwindows), 1)

	d.open = true
	settle(&dt, debug_frame)
	testing.expect_value(t, len(w.subwindows), 2)
	testing.expect_value(t, d.target.id, 0)
	d.follow = .Mouse_Until_Click
	dvui.window_add_mouse_motion(w, pos)
	settle(&dt, debug_frame)
	testing.expect_value(t, d.follow, dvui.Debug_Follow.Mouse_Until_Click)
	// The page, the button and its label.
	if !testing.expect_value(t, len(d.widgets), 3) do return
	testing.expect_value(t, d.widgets[0].options.name, "Page 1")
	testing.expect_value(t, d.widgets[1].options.name, "Button")
	testing.expect_value(t, d.widgets[1].target, dvui.Debug_Target{0, dt.wds[1].id})
	testing.expect_value(t, d.widgets[1].loc.line, dt.wds[1].loc.line)
	testing.expect_value(t, d.widgets[2].parent, dt.wds[1].id)
	testing.expect_value(t, d.target, d.widgets[2].target)

	// The debug window works during picking and does not inspect itself.
	for s in w.subwindows do if s.debug do click_at(w, {s.rect.x + s.rect.w / 2, s.rect.y + s.rect.h - 20})
	settle(&dt, debug_frame)
	testing.expect_value(t, d.follow, dvui.Debug_Follow.Mouse_Until_Click)
	testing.expect_value(t, len(d.widgets), 3)

	// The click only ends picking.
	pressed, released := click_at(w, center_of(dt.wds[2]))
	testing.expect(t, pressed && released)
	settle(&dt, debug_frame)
	testing.expect_value(t, d.follow, dvui.Debug_Follow.None)
	testing.expect(t, w.focused != dt.wds[2].id)
	testing.expect_value(t, d.widgets[1].target.id, dt.wds[2].id)
	click_at(w, pos)
	settle(&dt, debug_frame)
	testing.expect_value(t, dt.count, 2)
	testing.expect_value(t, d.widgets[1].target.id, dt.wds[2].id)

	// Clicks work until Escape is pressed. Widgets do not get it, but they get the next one.
	d.follow = .Mouse_Until_Escape
	settle(&dt, debug_frame)
	click_at(w, pos)
	settle(&dt, debug_frame)
	testing.expect_value(t, dt.count, 3)
	testing.expect(t, dvui.window_add_key(w, .Escape, .Down))
	testing.expect_value(t, len(w.events), 0)
	settle(&dt, debug_frame)
	testing.expect(t, dvui.window_add_key(w, .Escape, .Up))
	testing.expect_value(t, d.follow, dvui.Debug_Follow.None)
	testing.expect_value(t, d.widgets[1].target.id, dt.wds[1].id)
	settle(&dt, debug_frame)
	dvui.window_add_key(w, .Escape, .Down)
	testing.expect_value(t, len(w.events), 1)

	// Information stays after the widget disappears.
	settle(&dt, proc(_: ^Widget_Test) {})
	testing.expect_value(t, d.info.?.target, d.target)
	testing.expect(t, d.seen == nil)
}

@(test)
test_debug_highlight :: proc(t: ^testing.T) {
	dt: Debug_Test
	debug_test_begin(&dt, t)
	d := &dt.window.debug
	is_red :: proc(dt: ^Debug_Test) -> bool {
		settle(dt, debug_frame)
		for call in dt.backend.draw_calls do for v in call.vertices do if v.col == {255, 0, 0, 255} do return true
		return false
	}
	d.target.id = dt.wds[2].id
	testing.expect(t, !is_red(&dt))
	d.open = true
	testing.expect(t, is_red(&dt))
	d.target.id = 123456
	testing.expect(t, !is_red(&dt))
	d.follow = .Focus
	click_at(&dt.window, center_of(dt.wds[2]))
	testing.expect(t, is_red(&dt))
	testing.expect_value(t, d.target.id, dt.wds[2].id)
	// Focus in the debug window does not matter.
	for s in dt.window.subwindows do if s.debug do click_at(&dt.window, {s.rect.x + 100, s.rect.y + s.rect.h - 20})
	testing.expect(t, is_red(&dt))
	testing.expect_value(t, d.target.id, dt.wds[2].id)
}

@(test)
test_debug_modal :: proc(t: ^testing.T) {
	dt: Debug_Test
	debug_test_begin(&dt, t)
	w := &dt.window
	w.debug.open = true
	settle(&dt, debug_frame)
	dt.modal = true
	settle(&dt, debug_frame)
	if !testing.expect_value(t, len(w.subwindows), 3) do return
	testing.expect(t, w.subwindows[1].modal && w.subwindows[2].debug)
	w.debug.follow = .Mouse_Until_Click
	settle(&dt, debug_frame)
	click_at(w, center_of(dt.wds[3]))
	settle(&dt, debug_frame)
	if testing.expect(t, len(w.debug.widgets) > 0) {
		testing.expect_value(t, w.debug.widgets[0].target.id, dt.wds[3].id)
	}
}

// Windows have the same IDs.
@(test)
test_debug_os_window :: proc(t: ^testing.T) {
	dt: Debug_Test
	debug_test_begin(&dt, t)
	w := &dt.window
	d := &w.debug
	dt.os_window = true
	d.open, d.popped, d.show_frame_times, d.frame_times_popped = true, true, true, true
	settle(&dt, debug_frame)
	if !testing.expect_value(t, len(w.os_windows), 3) do return
	testing.expect_value(t, len(w.subwindows), 1)
	child := &w.os_windows[0].window
	testing.expect_value(t, child.number, 1)
	d.follow = .Mouse_Until_Click
	settle(&dt, debug_frame)
	click_at(child, center_of(dt.wds[4]))
	settle(&dt, debug_frame)
	testing.expect_value(t, dt.child_count, 0)
	testing.expect_value(t, d.follow, dvui.Debug_Follow.None)
	if testing.expect_value(t, len(d.widgets), 3) {
		testing.expect_value(t, d.widgets[1].target, dvui.Debug_Target{1, dt.wds[4].id})
	}
	testing.expect_value(t, d.info.?.target, d.target)
	click_at(child, center_of(dt.wds[4]))
	settle(&dt, debug_frame)
	testing.expect_value(t, dt.child_count, 1)

	for o in w.os_windows[1:] do dvui.window_add_close(&o.window)
	settle(&dt, debug_frame)
	testing.expect(t, !d.open && !d.show_frame_times)
	testing.expect_value(t, len(w.os_windows), 1)
}

@(test)
test_debug_log :: proc(t: ^testing.T) {
	logs: strings.Builder
	defer strings.builder_destroy(&logs)
	dt: Debug_Test
	debug_test_begin(&dt, t)
	w := &dt.window
	d := &w.debug
	// Only frames use it, because failures are logged too.
	logger := log.Logger {
		proc(data: rawptr, _: log.Level, text: string, _: log.Options, loc := #caller_location) {
			fmt.sbprintln((^strings.Builder)(data), text)
		},
		&logs,
		.Debug,
		{},
	}
	logged_frames :: proc(dt: ^Debug_Test, logger: log.Logger, frame := debug_frame, count := 3) {
		context.logger = logger
		for _ in 0 ..< count do run_frame(dt, frame)
	}
	click_at(w, center_of(dt.wds[1]))
	logged_frames(&dt, logger)
	testing.expect_value(t, strings.to_string(logs), "")

	expect_log :: proc(t: ^testing.T, logs: ^strings.Builder, text: string, count := 1, loc := #caller_location) {
		found := strings.count(strings.to_string(logs^), text)
		testing.expectf(t, found == count, "%q is %v times in:\n%v", text, found, strings.to_string(logs^), loc = loc)
	}
	d.log_events = true
	click_at(w, center_of(dt.wds[1]))
	logged_frames(&dt, logger, count = 1)
	button := fmt.tprintf("was handled by Button %v (debug_test.odin:%v)\n", dt.wds[1].id, dt.wds[1].loc.line)
	expect_log(t, &logs, button, 3)
	expect_log(t, &logs, "Mouse Press Left")
	expect_log(t, &logs, "Position", 0)
	expect_log(t, &logs, "Refresh", 0)
	expect_log(t, &logs, "Frame of window 0")

	strings.builder_reset(&logs)
	dvui.window_add_key(w, .F5, .Down)
	dvui.window_add_key(w, .Tab, .Down)
	logged_frames(&dt, logger, count = 1)
	expect_log(t, &logs, "Key Down F5 Mods{} was not handled")
	expect_log(t, &logs, "was handled by Window 1")
	strings.builder_reset(&logs)
	dvui.window_add_text(w, "secret")
	logged_frames(&dt, logger)
	testing.expect_value(t, strings.to_string(dt.entry), "secret")
	expect_log(t, &logs, "secret", 0)
	expect_log(t, &logs, "Text with 6 bytes was handled by Text_Entry")

	strings.builder_reset(&logs)
	d.log_events, d.log_refresh = false, true
	frame :: proc(wt: ^Widget_Test) {
		debug_frame(wt)
		if wt.hidden {
			dvui.refresh()
			dvui.timer_start(dvui.id_get(), time.Second)
			wt.hidden = false
		}
	}
	dt.hidden = true
	logged_frames(&dt, logger, frame)
	expect_log(t, &logs, "Refresh, the last shown widget is ")
	expect_log(t, &logs, "Animation \"_timer\" needs a frame in 1.0", 2)

	// Events of the debug window are not logged.
	d.open, d.log_events, d.log_refresh = true, true, false
	dt.backend.now += time.Minute
	logged_frames(&dt, logger)
	strings.builder_reset(&logs)
	for s in w.subwindows do if s.debug do click_at(w, {s.rect.x + 100, s.rect.y + s.rect.h - 20})
	dvui.window_add_key(w, .F5, .Down)
	logged_frames(&dt, logger)
	expect_log(t, &logs, "Mouse", 0)
}

@(test)
test_debug_frame_times :: proc(t: ^testing.T) {
	dt: Debug_Test
	debug_test_begin(&dt, t)
	d := &dt.window.debug
	d.show_frame_times = true
	frame :: proc(wt: ^Widget_Test) {
		debug_frame(wt)
		wt.backend.now += 3 * time.Millisecond
	}
	for _ in 0 ..< 2 * len(d.frame_times) do run_frame(&dt, frame)
	for v in d.frame_times do if !testing.expect_value(t, v, 3) do break
	testing.expect_value(t, len(dt.window.subwindows), 2)
}
