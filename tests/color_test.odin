package tests

import "../dvui"
import "core:testing"

@(test)
test_hsv :: proc(t: ^testing.T) {
	cases := []struct {
		hsv:   dvui.HSV,
		color: dvui.Color,
	} {
		{{0, 0, 0, 1}, dvui.BLACK},
		{{0, 0, 1, 1}, dvui.WHITE},
		{{0, 0, 0.75, 1}, {0xbf, 0xbf, 0xbf, 0xff}},
		{{0, 0, 0.5, 1}, dvui.GRAY},
		{{0, 1, 1, 1}, dvui.RED},
		{{60, 1, 1, 1}, dvui.YELLOW},
		{{120, 1, 1, 1}, dvui.LIME},
		{{180, 1, 1, 1}, dvui.CYAN},
		{{240, 1, 1, 1}, dvui.BLUE},
		{{300, 1, 1, 1}, dvui.MAGENTA},
		{{0, 1, 0.5, 1}, dvui.MAROON},
		{{60, 1, 0.5, 1}, dvui.OLIVE},
		{{120, 1, 0.5, 1}, dvui.GREEN},
		{{180, 1, 0.5, 1}, dvui.TEAL},
		{{240, 1, 0.5, 1}, dvui.NAVY},
		{{300, 1, 0.5, 1}, dvui.PURPLE},
	}
	for c in cases {
		testing.expect_value(t, dvui.hsv_to_color(c.hsv), c.color)
		testing.expect_value(t, dvui.hsv_to_color(dvui.color_to_hsv(c.color)), c.color)
	}

	// Hue does not matter without saturation.
	testing.expect_value(t, dvui.hsv_to_color({123, 0, 1, 1}), dvui.WHITE)
	testing.expect_value(t, dvui.hsv_to_color({360, 0, 1, 1}), dvui.MAGENTA)
	testing.expect_value(t, dvui.color_to_hsv({255, 0, 255, 0}), dvui.HSV{300, 1, 1, 0})
}

// Expected values were computed by DVUI.
@(test)
test_hsluv :: proc(t: ^testing.T) {
	accent := dvui.Color{0x35, 0x84, 0xe4, 0xff}
	testing.expect_value(t, dvui.color_lighten(accent, 12), dvui.Color{115, 163, 245, 255})
	testing.expect_value(t, dvui.color_lighten(accent, -20), dvui.Color{30, 82, 146, 255})
	testing.expect_value(t, dvui.color_lighten(accent, 100), dvui.Color{255, 255, 255, 255})
	testing.expect_value(t, dvui.color_lighten(accent, -100), dvui.Color{0, 0, 0, 255})
	testing.expect_value(t, dvui.color_lighten(dvui.RED, 10), dvui.Color{255, 103, 103, 255})
	testing.expect_value(t, dvui.color_lighten({0x80, 0x80, 0x80, 0x7f}, 10), dvui.Color{154, 154, 154, 127})
	testing.expect_value(t, dvui.hsluv_to_color({0, 0, 82, 100}), dvui.Color{204, 204, 204, 255})
	testing.expect_value(t, dvui.hsluv_to_color({250, 100, 50, 50}), dvui.Color{0, 122, 209, 127})
}

@(test)
test_color_mixing :: proc(t: ^testing.T) {
	a := dvui.Color{0, 100, 200, 255}
	b := dvui.Color{255, 100, 101, 0}
	testing.expect_value(t, dvui.color_lerp(a, b, 0), a)
	testing.expect_value(t, dvui.color_lerp(a, b, 1), b)
	testing.expect_value(t, dvui.color_lerp(a, b, 0.5), dvui.Color{127, 100, 151, 127})
	testing.expect_value(t, dvui.color_average(a, b), dvui.Color{127, 100, 150, 127})
	testing.expect_value(t, dvui.color_opacity(a, 0.5), dvui.Color{0, 100, 200, 127})
	testing.expect_value(t, dvui.color_opacity(a, 2), a)
	testing.expect_value(t, dvui.color_opacity(a, -1), dvui.Color{0, 100, 200, 0})
}

@(test)
test_color_pma :: proc(t: ^testing.T) {
	testing.expect_value(t, dvui.color_to_pma({255, 100, 0, 128}), dvui.Color_PMA{128, 50, 0, 128})
	testing.expect_value(t, dvui.color_to_pma({1, 2, 3, 255}), dvui.Color_PMA{1, 2, 3, 255})
	testing.expect_value(t, dvui.color_to_pma({1, 2, 3, 0}), dvui.Color_PMA{})
	testing.expect_value(t, dvui.color_from_pma({128, 50, 0, 128}), dvui.Color{255, 99, 0, 128})
	testing.expect_value(t, dvui.color_from_pma({}), dvui.Color{})
	testing.expect_value(t, dvui.color_from_pma({200, 0, 0, 100}), dvui.Color{255, 0, 0, 100})
	testing.expect_value(
		t,
		dvui.color_pma_multiply({255, 128, 0, 255}, {100, 100, 100, 128}),
		dvui.Color_PMA{100, 50, 0, 128},
	)

	pixels := [2]dvui.Color{{255, 0, 0, 128}, {1, 2, 3, 255}}
	pma := dvui.colors_to_pma(pixels[:])
	testing.expect_value(t, pma[0], dvui.Color_PMA{128, 0, 0, 128})
	testing.expect_value(t, pma[1], dvui.Color_PMA{1, 2, 3, 255})
	dvui.colors_from_pma(pma)
	testing.expect_value(t, pixels, [2]dvui.Color{{255, 0, 0, 128}, {1, 2, 3, 255}})
}

@(test)
test_color_hex :: proc(t: ^testing.T) {
	testing.expect_value(t, dvui.color_to_hex({0x01, 0x02, 0x03, 0x04}), "#010203")
	testing.expect_value(t, dvui.color_to_hex({0xa1, 0xa2, 0xa3, 0xff}), "#a1a2a3")

	cases := []struct {
		hex:   string,
		color: dvui.Color,
	} {
		{"123", {0x11, 0x22, 0x33, 0xff}},
		{"#123", {0x11, 0x22, 0x33, 0xff}},
		{"1234", {0x11, 0x22, 0x33, 0x44}},
		{"#1234", {0x11, 0x22, 0x33, 0x44}},
		{"fff", dvui.WHITE},
		{"a1a2a3", {0xa1, 0xa2, 0xa3, 0xff}},
		{"#A1A2A3", {0xa1, 0xa2, 0xa3, 0xff}},
		{"a1a2a3a4", {0xa1, 0xa2, 0xa3, 0xa4}},
		{"#A1A2A3A4", {0xa1, 0xa2, 0xa3, 0xa4}},
	}
	for c in cases {
		color, ok := dvui.color_from_hex(c.hex)
		testing.expect_value(t, color, c.color)
		testing.expect(t, ok)
	}

	for hex in ([]string{"", "#", "#12", "12345", "XXX", "##123", "a1a2a3a4a5", "+12"}) {
		color, ok := dvui.color_from_hex(hex)
		testing.expect_value(t, color, dvui.MAGENTA)
		testing.expect(t, !ok)
	}
}
