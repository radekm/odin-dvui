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
	if !dvui_sdl3.init_window(&backend, {title = "Shapes", size = {720, 600}}) do os.exit(1)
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
	ACCENT :: dvui.Color{0x35, 0x84, 0xe4, 0xff}

	window := dvui.window_rect_scale()
	dvui.rect_fill(window.r, {}, {0xf4, 0xf4, 0xf6, 0xff})

	// Boxes with a shadow, background and border.
	corner_styles := []dvui.Corner_Rect {
		dvui.CORNER_RECT_SQUARE,
		dvui.corner_rect_all(12, .Round),
		dvui.corner_rect_all(12, .Chamfer),
		{tl = {.Nudge, 16, 0}, tr = dvui.CORNER_SQUARE, br = {.Nudge, 16, 0}, bl = dvui.CORNER_SQUARE},
		{tl = {.Angular, 24, 8}, tr = {.Round, 30, 0}, br = {.Angular, 24, 8}, bl = dvui.CORNER_SQUARE},
	}
	for corners, i in corner_styles {
		rs := dvui.rect_to_rect_scale(window, {24 + f32(i) * 138, 24, 120, 72})
		physical := dvui.corner_rect_to_physical(corners, rs.s)
		dvui.render_box_shadow(rs, corners, {offset = dvui.Point{2, 4}, fade = 12, alpha = 0.35})
		dvui.rect_fill(rs.r, physical, dvui.WHITE, fade = 1)
		dvui.rect_stroke(dvui.rect_inset_all(rs.r, rs.s / 2), physical, ACCENT, rs.s)
	}

	// Joins and ends of strokes.
	Style :: struct {
		join:    dvui.Path_Join,
		end_cap: dvui.Path_End_Cap,
	}
	for style, i in ([]Style{{.Miter, .None}, {.Round, .Round}, {.Bevel, .Square}}) {
		path: dvui.Path
		for p in ([]dvui.Point{{0, 80}, {40, 0}, {80, 80}, {120, 40}}) {
			dvui.path_add_point(&path, dvui.point_to_physical(window, p + {40 + f32(i) * 170, 140}))
		}
		dvui.path_stroke({path}, DARK, 16 * window.s, join = style.join, end_cap = style.end_cap)
		dvui.path_stroke({path}, dvui.WHITE, window.s)
	}

	// Curves.
	curve: dvui.Path
	dvui.path_add_cubic(
		&curve,
		dvui.point_to_physical(window, {550, 220}),
		dvui.point_to_physical(window, {590, 60}),
		dvui.point_to_physical(window, {630, 300}),
		dvui.point_to_physical(window, {690, 140}),
	)
	dvui.path_stroke({curve}, ACCENT, 4 * window.s, end_cap = .Round)

	// Texture rendered from triangles.
	target := dvui.target_create(64, 64)
	defer dvui.texture_destroy(dvui.Texture(target))
	previous_target := dvui.render_target_set({texture = target})
	previous_clip := dvui.clip_get()
	dvui.clip_set({0, 0, 64, 64})
	for i in 0 ..< 64 {
		x, y := f32(i % 8), f32(i / 8)
		color := dvui.hsv_to_color({x * 45, 1 - y / 10, 1, 1}) if (i % 8 + i / 8) % 2 == 0 else DARK
		dvui.rect_fill({x * 8, y * 8, 8, 8}, {}, color)
	}
	dvui.clip_set(previous_clip)
	dvui.render_target_set(previous_target)

	texture := dvui.Texture(target)
	dvui.render_texture(texture, dvui.rect_to_rect_scale(window, {40, 300, 120, 120}))
	round := dvui.corner_rect_all(60, .Round)
	dvui.render_texture(texture, dvui.rect_to_rect_scale(window, {200, 300, 120, 120}), corners = round, fade = 1)
	dvui.render_texture(
		texture,
		dvui.rect_to_rect_scale(window, {375, 315, 90, 90}),
		rotation = math.PI / 6,
		color_mod = {0xff, 0xff, 0xff, 0xa0},
		fade = 1,
	)

	// Clipped and translucent discs.
	previous_clip = dvui.clip(dvui.rect_to_physical(window, {520, 300, 160, 120}))
	previous_alpha := dvui.alpha(0.5)
	for color, i in ([]dvui.Color{dvui.RED, dvui.GREEN, dvui.BLUE}) {
		disc: dvui.Path
		dvui.path_add_point(&disc, dvui.point_to_physical(window, {550 + f32(i) * 50, 330 + f32(i % 2) * 50}))
		dvui.path_stroke({disc}, color, 90 * window.s, end_cap = .Round)
	}
	dvui.alpha_set(previous_alpha)
	dvui.clip_set(previous_clip)

	// Concave shapes. The rule decides what is a hole.
	for rule, i in dvui.Path_Fill_Rule {
		star: dvui.Path
		for j in 0 ..< 5 {
			sin, cos := math.sincos(f32(j) * 2 * math.TAU / 5 - math.PI / 2)
			dvui.path_add_point(&star, dvui.point_to_physical(window, {90 + f32(i) * 140 + 60 * cos, 520 + 60 * sin}))
		}
		dvui.path_fill({star}, ACCENT, rule, fade = 1)
	}

	// Gear with a hole.
	gear, hole: dvui.Path
	for i in 0 ..< 48 {
		radius: f32 = 60 if i % 4 < 2 else 46
		sin, cos := math.sincos(f32(i) * math.TAU / 48)
		dvui.path_add_point(&gear, dvui.point_to_physical(window, {370 + radius * cos, 515 + radius * sin}))
	}
	center := dvui.point_to_physical(window, {370, 515})
	dvui.path_add_arc(&hole, center, 20 * window.s, math.TAU, 0)
	colors := dvui.Gradient{stops = {{ACCENT, 0}, {DARK, 1}}}
	dvui.path_fill({gear, hole}, &colors, .Even_Odd, fade = 1)

	// A translucent stroke has the same color where it crosses itself.
	loop: dvui.Path
	dvui.path_add_cubic(
		&loop,
		dvui.point_to_physical(window, {490, 555}),
		dvui.point_to_physical(window, {900, 440}),
		dvui.point_to_physical(window, {280, 440}),
		dvui.point_to_physical(window, {690, 555}),
	)
	dvui.path_stroke({loop}, {0xe4, 0x35, 0x60, 0x80}, 18 * window.s, end_cap = .Round)
}
