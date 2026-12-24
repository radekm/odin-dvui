package tests

import "../dvui"
import dvui_testing "../dvui/testing"
import "core:log"
import "core:slice"
import "core:strings"
import "core:testing"

BLACK :: dvui.BLACK

Test_Window :: struct {
	backend: dvui_testing.Backend,
	window:  dvui.Window,
}

@(deferred_in = test_window_end)
test_window_begin :: proc(tw: ^Test_Window, content_scale: f32 = 1) {
	dvui_testing.init(&tw.backend, 1000, 1000)
	tw.backend.content_scale = content_scale
	dvui.window_init(&tw.window, dvui_testing.backend(&tw.backend))
	assert(dvui.window_begin(&tw.window))
}

test_window_end :: proc(tw: ^Test_Window, _: f32) {
	dvui.window_end(&tw.window)
	dvui.window_destroy(&tw.window)
	assert(len(tw.backend.textures) == 0)
	dvui_testing.destroy(&tw.backend)
}

expect_near :: proc(t: ^testing.T, actual, expected: f32, tolerance: f32 = 0.01, loc := #caller_location) {
	testing.expectf(t, abs(actual - expected) <= tolerance, "%v is not %v", actual, expected, loc = loc)
}

// Roboto has ascent 1900, descent -500 and the letter M is 1456 units high.
@(test)
test_font_size :: proc(t: ^testing.T) {
	tw: Test_Window
	test_window_begin(&tw)

	font := dvui.font_make()
	size, end, ascent := dvui.font_text_size_line(font, "M")
	testing.expect_value(t, size.w, 12) // Advance is 1788 units.
	testing.expect_value(t, size.h, 17) // Rounded up from 2400 / 1456 * 10.
	testing.expect_value(t, end, 1)
	testing.expect_value(t, ascent, 13)
	expect_near(t, dvui.font_line_height(font), size.h * 1.2)
	testing.expect_value(t, dvui.font_text_size(font, ""), dvui.Size{0, size.h})

	// The size is rounded down to whole pixels.
	font.size = 10.9
	testing.expect_value(t, dvui.font_text_size(font, "M"), size)
	font.size = 0
	testing.expect_value(t, dvui.font_text_size(font, "M"), dvui.Size{})

	// Without snapping it is precise.
	tw.window.snap_to_pixels = false
	font.size = 10.9
	size = dvui.font_text_size(font, "M")
	expect_near(t, size.w, 1788.0 / 1456 * 10.9)
	expect_near(t, size.h, 2400.0 / 1456 * 10.9)
}

@(test)
test_font_height_with_descenders :: proc(t: ^testing.T) {
	tw: Test_Window
	test_window_begin(&tw)

	for family in ([]string{dvui.FONT_FAMILY_DEFAULT, dvui.FONT_FAMILY_MONO}) {
		for size in 6 ..= 60 {
			font := dvui.font_make(family = family, size = f32(size))
			expected := dvui.font_text_size(font, "M").h
			actual := dvui.font_text_size(font, "gjpqy").h
			testing.expectf(t, actual == expected, "%v %v: %v is not %v", family, size, actual, expected)
		}
	}
}

@(test)
test_font_text_size_lines :: proc(t: ^testing.T) {
	tw: Test_Window
	test_window_begin(&tw)

	font := dvui.font_make()
	size, end, _ := dvui.font_text_size_line(font, "ab\ncd")
	testing.expect_value(t, end, 3)
	testing.expect_value(t, size, dvui.font_text_size(font, "ab"))

	height := dvui.font_text_height(font)
	wide := dvui.font_text_size(font, "wide line").w
	size = dvui.font_text_size(font, "a\nwide line\nb")
	testing.expect_value(t, size.w, wide)
	expect_near(t, size.h, height + 2 * dvui.font_line_height(font))
	font.line_height_factor = 0.8
	expect_near(t, dvui.font_text_size(font, "a\nb").h, 2 * 0.8 * height)

	// Kerning.
	font.size = 50
	kerned := dvui.font_text_size(font, "AV").w
	separate := dvui.font_text_size(font, "A").w + dvui.font_text_size(font, "V").w
	testing.expect(t, kerned < separate)
	size, _, _ = dvui.font_text_size_line(font, "AV", kerning = false)
	testing.expect_value(t, size.w, separate)

	// Letter spacing is added after each character.
	font.letter_spacing = 0.1
	size, _, _ = dvui.font_text_size_line(font, "AV", kerning = false)
	testing.expect_value(t, size.w, separate + 10)
}

@(test)
test_font_tab :: proc(t: ^testing.T) {
	tw: Test_Window
	test_window_begin(&tw)
	font := dvui.font_make()
	testing.expect_value(t, dvui.font_text_size(font, "\t").w, dvui.font_text_size(font, "    ").w)
}

@(test)
test_font_max_width :: proc(t: ^testing.T) {
	text := "Příliš žluťoučký kůň"
	for scale in ([]f32{1, 1.1, 1.25, 1.3, 1.5, 1.75, 2, 3}) {
		for snap in ([]bool{true, false}) {
			tw: Test_Window
			test_window_begin(&tw, scale)
			tw.window.snap_to_pixels = snap

			font := dvui.font_make()
			for _, i in text {
				if i == 0 do continue
				size := dvui.font_text_size(font, text[:i])
				fit, end, _ := dvui.font_text_size_line(font, text, size.w)
				testing.expect_value(t, end, i)
				testing.expect_value(t, fit, size)
			}
		}
	}

	tw: Test_Window
	test_window_begin(&tw)
	font := dvui.font_make()
	m := dvui.font_text_size(font, "M").w
	ends := [dvui.Text_End][3]int {
		.Before  = {0, 0, 1},
		.Nearest = {0, 1, 1},
	}
	for stop in dvui.Text_End {
		for width, i in ([]f32{0.4, 0.6, 1.4}) {
			_, end, _ := dvui.font_text_size_line(font, "MMM", m * width, stop)
			testing.expect_value(t, end, ends[stop][i])
		}
	}
}

@(test)
test_render_text :: proc(t: ^testing.T) {
	// The letter j extends to the left of its start. Invalid byte becomes the replacement character.
	for text in ([]string{"AVATAR To", "jaj", "ěščř", "a\xffb"}) {
		for snap in ([]bool{true, false}) {
			tw: Test_Window
			test_window_begin(&tw, 1.3)
			tw.window.snap_to_pixels = snap

			font := dvui.font_make(size = 30.5)
			size := dvui.font_text_size(font, text)
			rs := dvui.rect_to_rect_scale(dvui.window_rect_scale(), {10, 20, size.w, size.h})
			dvui.render_text(font, text, rs, BLACK)
			if !testing.expect_value(t, len(tw.backend.draw_calls), 1) do continue
			call := tw.backend.draw_calls[0]
			testing.expect_value(t, call.texture, tw.window.fonts.atlas)

			// The text has its measured size. The replacement character is higher than the line.
			bounds := dvui.triangles_make(call.vertices, call.indices).bounds
			tolerance: f32 = 0.51 if snap else 0.01
			testing.expect(t, bounds.x >= rs.r.x - tolerance)
			testing.expect(t, bounds.x + bounds.w <= rs.r.x + rs.r.w + tolerance)
			testing.expect(t, bounds.h <= rs.r.h + tolerance)
			if text == "jaj" do expect_near(t, bounds.x, rs.r.x, tolerance)

			if snap {
				for v in call.vertices {
					testing.expect_value(t, v.pos, dvui.Point_Physical{f32(int(v.pos.x)), f32(int(v.pos.y))})
				}
			}
		}
	}
}

@(test)
test_render_text_decorations :: proc(t: ^testing.T) {
	tw: Test_Window
	test_window_begin(&tw)
	rect_of :: proc(call: dvui_testing.Draw_Call) -> dvui.Rect_Physical {
		return dvui.triangles_make(call.vertices, call.indices).bounds
	}

	font := dvui.font_make(size = 20, underline = 0.1, strike = 0.2)
	rs := dvui.Rect_Scale{{100, 200, 300, 50}, 1}
	dvui.render_text(font, "MMM", rs, BLACK, background = dvui.WHITE, selection = {1, 2}, selection_color = dvui.RED)
	calls := tw.backend.draw_calls[:]
	if !testing.expect_value(t, len(calls), 5) do return
	background, selection, underline, strike := rect_of(calls[0]), rect_of(calls[1]), rect_of(calls[2]), rect_of(calls[3])
	text := rect_of(calls[4])
	m := dvui.font_text_size(font, "M")

	testing.expect_value(t, dvui.rect_top_left(background), dvui.Point_Physical{100, 200})
	expect_near(t, background.x + background.w, text.x + text.w)
	expect_near(t, background.h, dvui.font_line_height(font))
	expect_near(t, selection.x, 100 + m.w)
	expect_near(t, selection.w, m.w)
	// Baseline is at 200 + 26.
	expect_near(t, text.y + text.h, 226)
	expect_near(t, underline.y, 230)
	expect_near(t, underline.h, 2)
	expect_near(t, strike.y, 214)
	expect_near(t, strike.h, 4)

	// Opacity applies once.
	dvui_testing.clear_draw_calls(&tw.backend)
	dvui.alpha_set(0.5)
	dvui.render_text(font, "M", rs, BLACK)
	for call in tw.backend.draw_calls do testing.expect_value(t, call.vertices[0].col, dvui.Color_PMA{0, 0, 0, 127})

	// Outside of clipping.
	dvui_testing.clear_draw_calls(&tw.backend)
	dvui.clip_set({0, 0, 50, 50})
	dvui.render_text(font, "M", rs, BLACK)
	testing.expect_value(t, len(tw.backend.draw_calls), 0)
}

@(test)
test_font_add :: proc(t: ^testing.T) {
	REGULAR :: #load("../dvui/fonts/Roboto-Regular.ttf")
	MONO :: #load("../dvui/fonts/RobotoMono-Regular.ttf")
	tw: Test_Window
	test_window_begin(&tw)
	w := &tw.window
	roboto := dvui.font_make(size = 20)
	mono := dvui.font_make(dvui.FONT_FAMILY_MONO, size = 20)
	custom := dvui.font_make("Custom", size = 20)

	// A missing family is replaced by the default one with the same weight.
	testing.expect_value(t, dvui.font_text_size(custom, "Bold"), dvui.font_text_size(roboto, "Bold"))
	roboto.weight, custom.weight = .Bold, .Bold
	testing.expect_value(t, dvui.font_text_size(custom, "Bold"), dvui.font_text_size(roboto, "Bold"))

	// Imitated bold is wider but not taller.
	testing.expect(t, dvui.font_add(w, "Custom", REGULAR))
	bold := dvui.font_text_size(custom, "Bold")
	custom.weight = .Normal
	regular := dvui.font_text_size(custom, "Bold")
	testing.expect_value(t, bold, dvui.Size{regular.w + 4, regular.h})

	// Its vertical lines are thicker by one pixel.
	coverage: [dvui.Font_Weight]int
	for weight, i in dvui.Font_Weight {
		custom.weight = weight
		dvui.render_text(custom, "l", {{0, 0, 100, 100}, 1}, BLACK)
		for pixel in glyph_pixels(tw.backend.draw_calls[i], &tw.backend) do coverage[weight] += int(pixel.a)
	}
	height := 1536.0 / 1456 * 20
	added := f64(coverage[.Bold] - coverage[.Normal]) / 255
	testing.expectf(t, abs(added - height) < 2, "%v is not %v", added, height)

	// Replacing a font.
	custom.weight = .Normal
	testing.expect(t, dvui.font_add(w, "Custom", MONO))
	testing.expect_value(t, dvui.font_text_size(custom, "Bold"), dvui.font_text_size(mono, "Bold"))

	// Failure keeps the previous font.
	context.logger = log.nil_logger()
	testing.expect(t, !dvui.font_add(w, "Custom", {1, 2, 3}))
	testing.expect_value(t, dvui.font_text_size(custom, "Bold"), dvui.font_text_size(mono, "Bold"))
}

// Copies pixels of all glyphs from the atlas texture.
glyph_pixels :: proc(call: dvui_testing.Draw_Call, backend: ^dvui_testing.Backend) -> []dvui.Color_PMA {
	texture := call.texture.?
	pixels := make([dynamic]dvui.Color_PMA, context.temp_allocator)
	for i := 0; i < len(call.vertices); i += 4 {
		first, last := call.vertices[i].uv, call.vertices[i + 2].uv
		left, right := int(first.x * f32(texture.width) + 0.5), int(last.x * f32(texture.width) + 0.5)
		top, bottom := int(first.y * f32(texture.height) + 0.5), int(last.y * f32(texture.height) + 0.5)
		for y in top ..< bottom {
			append(&pixels, ..backend.textures[texture.handle][y * texture.width:][left:right])
		}
	}
	return pixels[:]
}

@(test)
test_font_atlas :: proc(t: ^testing.T) {
	LETTERS :: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
	tw: Test_Window
	test_window_begin(&tw)
	rs := dvui.Rect_Scale{{0, 0, 1000, 1000}, 1}

	small := dvui.font_make(size = 20)
	dvui.render_text(small, "ab", rs, BLACK)
	first_atlas := tw.window.fonts.atlas
	expected := slice.clone(glyph_pixels(tw.backend.draw_calls[0], &tw.backend))
	defer delete(expected)
	dvui.render_text(small, "cd", rs, BLACK)
	testing.expect_value(t, tw.window.fonts.atlas, first_atlas)

	// The atlas grows to its maximum. Then it is compacted, which moves glyphs. Texts must have correct pixels all
	// the time.
	big := dvui.font_make(size = 300)
	compacted := false
	for i in 0 ..< 10 {
		big.size += 1
		dvui.render_text(big, LETTERS, rs, BLACK)
		call := tw.backend.draw_calls[len(tw.backend.draw_calls) - 1]
		compacted ||= tw.window.fonts.cache.last_compact > 0

		fresh: Test_Window
		dvui_testing.init(&fresh.backend, 1000, 1000)
		dvui.window_init(&fresh.window, dvui_testing.backend(&fresh.backend))
		testing.expect(t, dvui.window_begin(&fresh.window))
		dvui.render_text(big, LETTERS, rs, BLACK)
		actual := glyph_pixels(call, &tw.backend)
		same := slice.equal(actual, glyph_pixels(fresh.backend.draw_calls[0], &fresh.backend))
		testing.expectf(t, same, "Pixels are different in step %v", i)
		dvui.window_end(&fresh.window)
		dvui.window_destroy(&fresh.window)
		dvui_testing.destroy(&fresh.backend)
		free_all(context.temp_allocator)
	}
	testing.expect(t, compacted)
	testing.expect(t, tw.window.fonts.atlas != first_atlas)

	dvui.render_text(small, "ab", rs, BLACK)
	call := tw.backend.draw_calls[len(tw.backend.draw_calls) - 1]
	testing.expect(t, slice.equal(glyph_pixels(call, &tw.backend), expected))
}

@(test)
test_font_glyphs_are_forgotten :: proc(t: ^testing.T) {
	tw: Test_Window
	test_window_begin(&tw)
	w := &tw.window
	glyphs := &w.fonts.cache.glyphs
	rs := dvui.Rect_Scale{{0, 0, 1000, 1000}, 1}
	next_frame :: proc(w: ^dvui.Window) {
		dvui.window_end(w)
		assert(dvui.window_begin(w))
	}

	// Many sizes, for example when the size of text is animated.
	largest: int
	for i in 0 ..< 1000 {
		_ = dvui.font_text_size(dvui.font_make(size = f32(10 + i)), "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
		dvui.render_text(dvui.font_make(), "abc", rs, BLACK)
		largest = max(largest, len(glyphs))
		next_frame(w)
	}
	testing.expectf(t, largest <= 10_100, "%v glyphs", largest)

	// Glyphs of a replaced font.
	roboto := #load("../dvui/fonts/Roboto-Regular.ttf")
	custom := dvui.font_make("Custom")
	dvui.font_add(w, "Custom", roboto)
	dvui.render_text(custom, "abc", rs, BLACK)
	count := len(glyphs)
	for _ in 0 ..< 3 {
		dvui.font_add(w, "Custom", roboto)
		testing.expect_value(t, len(glyphs), count - 3)
		dvui.render_text(custom, "abc", rs, BLACK)
		testing.expect_value(t, len(glyphs), count)
	}
}

@(test)
test_font_kerning_is_forgotten :: proc(t: ^testing.T) {
	tw: Test_Window
	test_window_begin(&tw)
	w := &tw.window
	pair_count :: proc(w: ^dvui.Window) -> (count: int) {
		for source in w.fonts.sources do count += len(source.font.kerning)
		return
	}
	next_frame :: proc(w: ^dvui.Window) {
		dvui.window_end(w)
		assert(dvui.window_begin(w))
	}

	expected := dvui.font_text_size(dvui.font_make(), "AVATAR To")
	next_frame(w)
	testing.expect(t, pair_count(w) > 0)

	// All pairs of Latin and Cyrillic letters.
	b := strings.builder_make()
	defer strings.builder_destroy(&b)
	for first in rune(0x21) ..= 0x44f {
		if first > 0x17f && first < 0x410 do continue
		strings.builder_reset(&b)
		for second in rune(0x21) ..= 0x44f {
			if second > 0x17f && second < 0x410 do continue
			strings.write_rune(&b, first)
			strings.write_rune(&b, second)
		}
		_ = dvui.font_text_size(dvui.font_make(), strings.to_string(b))
	}
	testing.expect(t, pair_count(w) > 100_000)
	next_frame(w)
	testing.expect_value(t, pair_count(w), 0)
	testing.expect_value(t, dvui.font_text_size(dvui.font_make(), "AVATAR To"), expected)
}
