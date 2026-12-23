package tests

import "../dvui"
import "core:testing"

@(private = "file")
Popup_Test :: struct {
	using wt: Widget_Test,
	open:     bool,
	centered: bool,
	wide:     bool,
	close:    bool, // Call menu_close.
	outside:  dvui.Widget_Data,
	inside:   dvui.Widget_Data, // Zero when the popup was not shown.
	item:     dvui.Widget_Data,
	submenu:  dvui.Widget_Data,
	clicks:   [enum{Outside, Inside, Item}]int,
}

@(private = "file", deferred_in = popup_test_end)
popup_test_begin :: proc(pt: ^Popup_Test, t: ^testing.T, content_scale: f32 = 1) {
	widget_test_init(pt, t, content_scale)
	pt.backend.pixel_size = {600, 400}
	pt.backend.window_size = {600, 400}
}

@(private = "file")
popup_test_end :: proc(pt: ^Popup_Test, t: ^testing.T, content_scale: f32) {
	widget_test_end(pt, t, content_scale)
}

@(private = "file")
popup_frame :: proc(wt: ^Widget_Test) {
	pt := container_of(wt, Popup_Test, "wt")
	pt.inside, pt.item, pt.submenu = {}, {}, {}
	if dvui.button("Outside", opts = {rect = dvui.Rect{20, 20, 0, 0}, data_out = &pt.outside}) {
		pt.clicks[.Outside] += 1
		pt.open = true
	}
	init: dvui.Popup_Init
	if !pt.centered do init.from = dvui.widget_rect_scale(&pt.outside, .Border).r
	if dvui.popup(&pt.open, init) {
		if dvui.menu({dir = .Horizontal}) {
			if dvui.submenu("Submenu", opts = {data_out = &pt.submenu}) {
				if dvui.menu_item("Item", opts = {data_out = &pt.item}) do pt.clicks[.Item] += 1
			}
		}
		if dvui.button("Inside", opts = {data_out = &pt.inside}) do pt.clicks[.Inside] += 1
		if pt.wide do dvui.spacer({min_size_content = dvui.Size{300, 1000}})
		if pt.close do dvui.menu_close()
	}
}

@(test)
test_popup :: proc(t: ^testing.T) {
	pt: Popup_Test
	popup_test_begin(&pt, t)
	settle(&pt, popup_frame)
	testing.expect_value(t, pt.inside.id, 0)
	mouse_click(&pt, pt.outside)
	settle(&pt, popup_frame)
	testing.expect(t, pt.inside.id != 0)
	r := pt.window.subwindows[1].rect
	button := dvui.widget_rect_scale(&pt.outside, .Border).r
	testing.expect_value(t, dvui.rect_top_left(r), dvui.rect_bottom_left(button))

	// Widgets inside work and do not close it.
	mouse_click(&pt, pt.inside)
	settle(&pt, popup_frame)
	testing.expect_value(t, pt.clicks[.Inside], 1)
	testing.expect_value(t, pt.window.focused, pt.inside.id)
	// Releasing over a button without pressing it is not a click.
	dvui.window_add_mouse_button(&pt.window, .Left, .Press, dvui.rect_top_left(r) + {2, 2})
	mouse_button(&pt, pt.inside, .Release)
	settle(&pt, popup_frame)
	testing.expect_value(t, pt.clicks[.Inside], 1)

	// The click outside only closes it.
	mouse_click(&pt, pt.outside)
	settle(&pt, popup_frame)
	testing.expect(t, !pt.open)
	testing.expect_value(t, len(pt.window.subwindows), 1)
	testing.expect_value(t, pt.clicks[.Outside], 1)
	testing.expect_value(t, pt.window.focused, pt.outside.id)

	// Keyboard.
	press_key(&pt, .Enter)
	settle(&pt, popup_frame)
	press_key(&pt, .Tab)
	settle(&pt, popup_frame)
	testing.expect_value(t, pt.window.focused, pt.submenu.id)
	press_key(&pt, .Tab)
	settle(&pt, popup_frame)
	testing.expect_value(t, pt.window.focused, pt.inside.id)
	press_key(&pt, .Tab)
	settle(&pt, popup_frame)
	press_key(&pt, .Escape)
	settle(&pt, popup_frame)
	testing.expect(t, !pt.open)
	testing.expect_value(t, pt.window.focused, pt.outside.id)

	// Closed by the application.
	pt.open = true
	settle(&pt, popup_frame)
	pt.close = true
	settle(&pt, popup_frame)
	testing.expect(t, !pt.open)
	testing.expect_value(t, pt.window.focused, pt.outside.id)
}

@(test)
test_popup_with_menu :: proc(t: ^testing.T) {
	pt: Popup_Test
	popup_test_begin(&pt, t)
	pt.open = true
	settle(&pt, popup_frame)
	mouse_click(&pt, pt.submenu)
	settle(&pt, popup_frame)
	testing.expect(t, pt.item.id != 0)
	mouse_click(&pt, pt.item)
	settle(&pt, popup_frame)
	testing.expect_value(t, pt.clicks[.Item], 1)
	testing.expect(t, pt.open && pt.item.id == 0)
	mouse_click(&pt, pt.submenu)
	settle(&pt, popup_frame)
	press_key(&pt, .Escape)
	settle(&pt, popup_frame)
	testing.expect(t, pt.open && pt.item.id == 0)
	press_key(&pt, .Escape)
	settle(&pt, popup_frame)
	testing.expect(t, !pt.open)
}

@(test)
test_popup_position :: proc(t: ^testing.T) {
	for scale in ([?]f32{1, 1.5}) {
		pt: Popup_Test
		popup_test_begin(&pt, t, scale)
		pt.open, pt.centered = true, true
		settle(&pt, popup_frame)
		testing.expect(t, pt.inside.id != 0)
		center := dvui.rect_center(pt.window.subwindows[1].rect)
		testing.expect(t, abs(center.x - 300) <= 1 && abs(center.y - 200) <= 1)
		// It fits into the window and can be scrolled.
		pt.wide = true
		settle(&pt, popup_frame)
		r := pt.window.subwindows[1].rect
		testing.expect_value(t, r.y, 0)
		testing.expect(t, abs(r.h - 400) < 0.01)
		testing.expect(t, abs(dvui.rect_center(r).x - 300) <= 1)
		testing.expect(t, r.w >= 310 * scale)
	}
}
