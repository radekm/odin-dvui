package tests

import "../dvui"
import "core:testing"

@(private = "file")
IN_APP :: dvui.Point_Physical{150, 80}

@(private = "file")
IN_GUI :: dvui.Point_Physical{25, 25}

// The application has the whole window except a floating widget with a button.
@(private = "file")
overlay_frame :: proc(wt: ^Widget_Test) {
	if wt.hidden do return
	if dvui.floating_widget({}, {rect = dvui.Rect{10, 10, 60, 60}}) {
		if dvui.button("Button", opts = {expand = .Both}) do wt.count += 1
	}
}

@(test)
test_overlay_mouse :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	w := &wt.window
	settle(&wt, overlay_frame)
	motion, button, wheel :: dvui.window_add_mouse_motion, dvui.window_add_mouse_button, dvui.window_add_mouse_wheel

	testing.expect(t, !motion(w, IN_APP))
	testing.expect(t, !wheel(w, .Vertical, 1))
	run_frame(&wt, overlay_frame)
	testing.expect(t, !wt.backend.cursor_is_gui)
	testing.expect(t, motion(w, IN_GUI))
	testing.expect(t, wheel(w, .Vertical, 1))
	run_frame(&wt, overlay_frame)
	testing.expect(t, wt.backend.cursor_is_gui)
	testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Hand)

	// Dragging belongs to where it started until all buttons are released.
	testing.expect(t, button(w, .Left, .Press, IN_GUI))
	testing.expect(t, motion(w, IN_APP))
	run_frame(&wt, overlay_frame)
	testing.expect(t, wt.backend.cursor_is_gui)
	testing.expect(t, button(w, .Right, .Press, IN_APP))
	testing.expect(t, button(w, .Left, .Release, IN_APP))
	testing.expect(t, motion(w, IN_APP))
	testing.expect(t, button(w, .Right, .Release, IN_APP))
	testing.expect(t, !motion(w, IN_APP))
	testing.expect(t, !button(w, .Left, .Press, IN_APP))
	testing.expect(t, !motion(w, IN_GUI))
	run_frame(&wt, overlay_frame)
	testing.expect(t, !wt.backend.cursor_is_gui)
	testing.expect(t, !button(w, .Left, .Release, IN_GUI))
	testing.expect(t, motion(w, IN_GUI))
	settle(&wt, overlay_frame)
	testing.expect_value(t, wt.count, 0)

	// It was pressed before GUI knew about it.
	testing.expect(t, !button(w, .Left, .Release, IN_GUI))

	// Each finger is separate from the mouse.
	testing.expect(t, !button(w, .Touch_0, .Press, IN_APP))
	testing.expect(t, button(w, .Touch_1, .Press, IN_GUI))
	testing.expect(t, !motion(w, IN_GUI, .Touch_0))
	testing.expect(t, motion(w, IN_APP, .Touch_1))
	testing.expect(t, dvui.window_has_mouse(w) && !dvui.window_has_mouse(w, .Touch_0))
	testing.expect(t, !button(w, .Touch_0, .Release, IN_GUI))
	testing.expect(t, button(w, .Touch_1, .Release, IN_APP))
	settle(&wt, overlay_frame)

	// The widget disappears before the release.
	testing.expect(t, button(w, .Left, .Press, IN_GUI))
	run_frame(&wt, overlay_frame)
	wt.hidden = true
	settle(&wt, overlay_frame)
	testing.expect(t, button(w, .Left, .Release, IN_GUI))
	testing.expect(t, !motion(w, IN_GUI))
}

@(test)
test_overlay_keyboard :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	w := &wt.window
	settle(&wt, overlay_frame)
	key :: dvui.window_add_key

	// A new floating widget does not take keyboard focus.
	testing.expect(t, !key(w, .A, .Down))
	testing.expect(t, !dvui.window_add_text(w, "a"))
	testing.expect(t, !dvui.window_add_composition(w, "a", {}))
	dvui.window_add_mouse_button(w, .Left, .Press, IN_GUI)
	dvui.window_add_mouse_button(w, .Left, .Release, IN_GUI)
	settle(&wt, overlay_frame)
	testing.expect_value(t, wt.count, 1)

	// The application gets the release of its key.
	testing.expect(t, key(w, .A, .Repeat))
	testing.expect(t, !key(w, .A, .Up))
	testing.expect(t, !key(w, .Unknown, .Up))
	testing.expect(t, dvui.window_add_text(w, "a"))
	testing.expect(t, dvui.window_add_composition(w, "a", {}))
	testing.expect(t, key(w, .Escape, .Down))
	testing.expect(t, key(w, .B, .Down))
	testing.expect(t, key(w, .Unknown, .Down))

	// Clicking on the application returns focus to it immediately.
	testing.expect(t, !dvui.window_add_mouse_button(w, .Left, .Press, IN_APP))
	testing.expect(t, !dvui.window_has_keyboard(w))
	testing.expect(t, key(w, .Escape, .Repeat))
	testing.expect(t, key(w, .Escape, .Up))
	testing.expect(t, !key(w, .Escape, .Up))
	testing.expect(t, !key(w, .Unknown, .Up))
	// Its release was lost.
	testing.expect(t, !key(w, .B, .Down))
	testing.expect(t, !key(w, .B, .Up))
	testing.expect(t, !dvui.window_add_mouse_button(w, .Left, .Release, IN_APP))
}

@(test)
test_overlay_modal :: proc(t: ^testing.T) {
	frame :: proc(wt: ^Widget_Test) {
		open := !wt.hidden
		_ = dvui.dialog(&open, "Title", "Message")
	}
	wt: Widget_Test
	widget_test_begin(&wt, t)
	w := &wt.window
	testing.expect(t, !dvui.window_add_mouse_motion(w, IN_APP))
	testing.expect(t, !dvui.window_add_mouse_button(w, .Left, .Press, IN_APP))
	testing.expect(t, !dvui.window_add_key(w, .A, .Down))
	settle(&wt, frame)

	// The dialog covers everything, but the application must get what it started.
	testing.expect(t, dvui.window_covers(w, {1, 1}))
	testing.expect(t, !dvui.window_add_mouse_motion(w, IN_APP))
	testing.expect(t, !dvui.window_add_mouse_button(w, .Left, .Release, IN_APP))
	testing.expect(t, !dvui.window_add_key(w, .A, .Up))
	testing.expect(t, dvui.window_add_mouse_motion(w, IN_APP))
	testing.expect(t, dvui.window_add_key(w, .A, .Down))
	testing.expect(t, dvui.window_add_key(w, .A, .Up))

	wt.hidden = true
	settle(&wt, frame)
	testing.expect(t, !dvui.window_has_mouse(w))
	testing.expect(t, !dvui.window_has_keyboard(w))
}
