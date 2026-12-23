package tests

import "../dvui"
import "core:slice"
import "core:strings"
import "core:testing"

@(test)
test_disabled :: proc(t: ^testing.T) {
	Disabled_Test :: struct {
		using wt: Widget_Test,
		disabled: bool,
		checked:  bool,
		fraction: f32,
		number:   int,
		color:    dvui.Color,
		builder:  strings.Builder,
		status:   dvui.Text_Entry_Status,
	}
	dt := Disabled_Test {
		fraction = 0.5,
		number   = 5,
		color    = dvui.RED,
	}
	widget_test_begin(&dt, t)
	defer strings.builder_destroy(&dt.builder)
	strings.write_string(&dt.builder, "text")
	// Each widget is alone in its frame.
	frame :: proc(wt: ^Widget_Test) {
		dt := container_of(wt, Disabled_Test, "wt")
		o := dvui.Options{data_out = &wt.wds[0], id_extra = wt.count, rect = dvui.Rect{10, 10, 100, 40}}
		disabled := dt.disabled
		switch wt.count {
		case 0:
			if dvui.button("A", {disabled = disabled}, o) do wt.hidden = true
		case 1:
			dvui.checkbox(&dt.checked, "A", {disabled = disabled}, o)
		case 2:
			if dvui.radio(true, "A", {disabled = disabled}, o) do wt.hidden = true
		case 3:
			dvui.slider(&dt.fraction, {disabled = disabled}, o)
		case 4:
			dvui.slider_entry(&dt.number, "", {min = 0, max = 10, disabled = disabled}, o)
		case 5:
			dvui.text_entry(&dt.builder, {disabled = disabled}, o)
		case 6:
			dvui.text_entry_number(&dt.number, {disabled = disabled, status_out = &dt.status}, o)
		case 7:
			dvui.text_entry_color(&dt.color, {disabled = disabled}, o)
		case 8:
			if dvui.label_click("A", {disabled = disabled}, o) do wt.hidden = true
		case 9:
			dvui.link("https://example.com", "A", {disabled = disabled}, o)
		}
	}
	drawn :: proc(dt: ^Disabled_Test) -> []dvui.Color_PMA {
		colors := make([dynamic]dvui.Color_PMA, context.temp_allocator)
		for call in dt.backend.draw_calls do for v in call.vertices do append(&colors, v.col)
		return colors[:]
	}
	for i in 0 ..< 10 {
		dt.count = i
		dt.disabled = false
		settle(&dt, frame)
		enabled := drawn(&dt)
		dt.disabled = true
		settle(&dt, frame)
		testing.expectf(t, !slice.equal(drawn(&dt), enabled), "widget %v is not grayed", i)

		mouse_button(&dt, dt.wds[0], .Press)
		run_frame(&dt, frame)
		mouse_button(&dt, dt.wds[0], .Release)
		press_key(&dt, .Tab)
		press_key(&dt, .Enter)
		dvui.window_add_text(&dt.window, "1")
		settle(&dt, frame)
		testing.expectf(t, dt.window.focused == 0, "widget %v has focus", i)
		testing.expect_value(t, dt.window.pointers[0].captured_by, 0)
		testing.expect_value(t, dt.backend.cursor, dvui.Cursor.Arrow)

		// It loses keys also when it was disabled later.
		mouse_move(&dt, {})
		dt.disabled = false
		settle(&dt, frame)
		press_key(&dt, .Tab)
		settle(&dt, frame)
		testing.expectf(t, dt.window.focused == dt.wds[0].id, "widget %v does not have focus", i)
		dt.disabled = true
		settle(&dt, frame)
		press_key(&dt, .Enter)
		press_key(&dt, .Right)
		press_key(&dt, .Backspace)
		dvui.window_add_text(&dt.window, "1")
		settle(&dt, frame)
		testing.expect_value(t, dt.backend.text_input, nil)
	}
	testing.expect(t, !dt.hidden && !dt.checked)
	testing.expect_value(t, len(dt.backend.opened_urls), 0)
	testing.expect_value(t, dt.fraction, 0.5)
	testing.expect_value(t, dt.number, 5)
	testing.expect_value(t, dt.color, dvui.RED)
	testing.expect_value(t, strings.to_string(dt.builder), "text")

	// Disabling cancels writing into a slider.
	dt.count, dt.disabled = 4, false
	settle(&dt, frame)
	press_key(&dt, .Tab)
	settle(&dt, frame)
	press_key(&dt, .Enter)
	settle(&dt, frame)
	testing.expect(t, dt.backend.text_input != nil)
	dvui.window_add_text(&dt.window, "8")
	dt.disabled = true
	settle(&dt, frame)
	dt.disabled = false
	settle(&dt, frame)
	testing.expect_value(t, dt.backend.text_input, nil)
	testing.expect_value(t, dt.number, 5)
}
