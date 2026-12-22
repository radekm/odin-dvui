package tests

import "../dvui"
import dvui_testing "../dvui/testing"
import "core:testing"

@(test)
test_builtin_themes :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	for theme, i in dvui.builtin_themes {
		wt.window.theme = theme^
		for other in dvui.builtin_themes[:i] do testing.expect(t, theme.name != other.name)
		testing.expect(t, theme.corner.style != .Theme)
		for font in ([?]dvui.Font{theme.font_body, theme.font_heading, theme.font_title, theme.font_mono}) {
			testing.expect(t, font.size > 0 && font.line_height_factor > 0)
			testing.expect(t, font.family == dvui.FONT_FAMILY_DEFAULT || font.family == dvui.FONT_FAMILY_MONO)
		}
		run_frame(&wt, proc(_: ^Widget_Test) {
			dvui.button("A")
			checked := true
			dvui.checkbox(&checked, "B")
		})
	}
}

@(test)
test_system_theme :: proc(t: ^testing.T) {
	backend: dvui_testing.Backend
	dvui_testing.init(&backend, 200, 100)
	defer dvui_testing.destroy(&backend)
	backend.prefers_dark = true
	window: dvui.Window
	dvui.window_init(&window, dvui_testing.backend(&backend))
	defer dvui.window_destroy(&window)
	testing.expect_value(t, window.theme.name, "Adwaita Dark")
	for prefers_dark in ([?]Maybe(bool){false, nil}) {
		backend.prefers_dark = prefers_dark
		testing.expect_value(t, dvui.theme_system(&window).name, "Adwaita Light")
	}
}

@(test)
test_selection_color :: proc(t: ^testing.T) {
	theme := dvui.theme_dracula
	testing.expect_value(t, dvui.theme_selection_color(&theme), dvui.Color{0x93, 0x51, 0x7e, 0xbf})
	theme.text_select = dvui.LIME
	testing.expect_value(t, dvui.theme_selection_color(&theme), dvui.Color{0, 0xff, 0, 0xbf})
	theme.styles[.Highlight].fill = nil
	theme.text_select = nil
	testing.expect_value(t, dvui.theme_selection_color(&theme).rgb, theme.fill.rgb)
}
