package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:math"
import "core:os"
import sdl "vendor:sdl3"

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Text", size = {720, 480}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	for {
		if dvui.window_begin(&window) {
			draw()
			dvui.window_end(&window)
		}

		event: sdl.Event
		if !sdl.WaitEvent(&event) {
			log.errorf("Cannot wait for events: %v", sdl.GetError())
			os.exit(1)
		}
		for {
			if event.type == .QUIT do return
			if !sdl.PollEvent(&event) do break
		}
	}
}

draw :: proc() {
	DARK :: dvui.Color{0x30, 0x34, 0x40, 0xff}
	PANGRAM :: "Příliš žluťoučký kůň úpěl ďábelské ódy."

	window := dvui.window_rect_scale()
	dvui.rect_fill(window.r, {}, {0xf4, 0xf4, 0xf6, 0xff})

	// Families, weights and styles.
	y: f32 = 20
	for family in ([]string{dvui.FONT_FAMILY_DEFAULT, dvui.FONT_FAMILY_MONO}) {
		for style in dvui.Font_Style {
			for weight in dvui.Font_Weight {
				font := dvui.font_make(family, weight = weight, style = style)
				size := dvui.font_text_size(font, PANGRAM)
				dvui.render_text(font, PANGRAM, dvui.rect_to_rect_scale(window, {24, y, size.w, size.h}), DARK)
				y += dvui.font_line_height(font)
			}
		}
	}

	// Sizes.
	y = 20
	for size in ([]f32{7, 9, 11, 14, 20, 28}) {
		font := dvui.font_make(size = size)
		text_size := dvui.font_text_size(font, "Sizes AVATAR")
		rs := dvui.rect_to_rect_scale(window, {410, y, text_size.w, text_size.h})
		dvui.render_text(font, "Sizes AVATAR", rs, DARK)
		y += dvui.font_line_height(font)
	}

	// Underline, strike, letter spacing, background and selection.
	font := dvui.font_make(size = 12)
	decorated := font
	decorated.underline = 0.1
	dvui.render_text(decorated, "Underline", dvui.rect_to_rect_scale(window, {24, 230, 100, 20}), DARK)
	decorated = font
	decorated.strike = 0.1
	dvui.render_text(decorated, "Strike", dvui.rect_to_rect_scale(window, {124, 230, 100, 20}), DARK)
	decorated = font
	decorated.letter_spacing = 0.4
	dvui.render_text(decorated, "Spacing", dvui.rect_to_rect_scale(window, {200, 230, 100, 20}), DARK)
	dvui.render_text(
		font,
		"Background",
		dvui.rect_to_rect_scale(window, {24, 262, 100, 20}),
		dvui.WHITE,
		background = dvui.TEAL,
	)
	dvui.render_text(
		font,
		"Selected part of text",
		dvui.rect_to_rect_scale(window, {124, 262, 200, 20}),
		DARK,
		selection = {9, 13},
		selection_color = {0x99, 0xc1, 0xf1, 0xff},
	)

	// Lines are broken where the text reaches max_width.
	TEXT :: "Measuring finds how many characters fit into the given width. This is not a layout of whole words yet."
	r := dvui.Rect{24, 310, 200, 130}
	outline := dvui.rect_to_physical(window, dvui.rect_outset_all(r, 6))
	dvui.rect_stroke(outline, dvui.corner_rect_to_physical(dvui.corner_rect_all(5, .Round), window.s), dvui.SILVER, 1)
	font = dvui.font_make()
	for rest := TEXT; len(rest) > 0; {
		size, end, _ := dvui.font_text_size_line(font, rest, r.w)
		if end == 0 do break
		dvui.render_text(font, rest[:end], dvui.rect_to_rect_scale(window, {r.x, r.y, r.w, size.h}), DARK)
		rest = rest[end:]
		r.y += dvui.font_line_height(font)
	}

	// Rotation.
	for i in 0 ..< 8 {
		color := dvui.hsv_to_color({f32(i) * 45, 0.8, 0.7, 1})
		rs := dvui.rect_to_rect_scale(window, {540, 340, 150, 20})
		dvui.render_text(font, "      Rotated text", rs, color, rotation = f32(i) * math.PI / 4)
	}
}
