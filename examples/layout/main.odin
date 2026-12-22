package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:math"
import "core:os"
import "core:time"
import sdl "vendor:sdl3"

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Layout", size = {760, 520}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&window) {
			frame()
			wait = dvui.window_end(&window)
		}

		event: sdl.Event
		for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			dvui_sdl3.add_event(&backend, &window, &event)
		}
	}
}

frame :: proc() {
	theme := &dvui.current_window().theme
	page := dvui.Options {
		expand     = .Both,
		background = true,
		style      = .Window,
		padding    = dvui.rect_all(10),
	}
	if dvui.box({}, page) {
		if dvui.box({dir = .Horizontal}, {expand = .Horizontal}) {
			dvui.label("Layout", opts = {font = theme.font_title})
			r := dvui.window_rect_scale().r
			dvui.labelf("%v x %v pixels", r.w, r.h, opts = {gravity_x = 1, gravity_y = 0.5})
		}
		dvui.separator({expand = .Horizontal, margin = dvui.Rect{0, 4, 0, 8}})

		// Two columns with the same width.
		if dvui.box({dir = .Horizontal, equal_space = true}, {expand = .Both}) {
			if dvui.box({}, {expand = .Both}) {
				packing()
				expanding()
				gravity()
			}
			if dvui.box({}, {expand = .Both}) {
				labels()
				styles()
			}
		}
	}
}

// White box with a heading. It must be ended by dvui.box_end. Thanks to loc each call makes a different box.
@(require_results)
panel :: proc(title: string, expand := dvui.Expand.Horizontal, loc := #caller_location) -> ^dvui.Box_Widget {
	opts := dvui.Options {
		expand     = expand,
		margin     = dvui.rect_all(4),
		border     = dvui.rect_all(1),
		padding    = dvui.rect_all(6),
		background = true,
		corners    = dvui.CORNER_RECT_DEFAULT,
		box_shadow = dvui.Box_Shadow{fade = 6, alpha = 0.2},
	}
	box := dvui.box_begin({}, opts, loc)
	dvui.label(title, opts = {font = dvui.current_window().theme.font_heading})
	return box
}

tile :: proc(text: string, opts: dvui.Options, loc := #caller_location) {
	defaults := dvui.Options {
		margin     = dvui.rect_all(2),
		border     = dvui.rect_all(1),
		background = true,
		style      = .Control,
		corners    = dvui.CORNER_RECT_DEFAULT,
	}
	dvui.label(text, {align = {0.5, 0.5}}, dvui.options_override(defaults, opts), loc)
}

packing :: proc() {
	box := panel("Packing from both ends")
	defer dvui.box_end(box)

	if dvui.box({dir = .Horizontal}, {expand = .Horizontal}) {
		for i in 0 ..< 3 do tile("start", {id_extra = i})
		tile("end", {gravity_x = 1})
	}
}

expanding :: proc() {
	box := panel("Dividing the remaining space")
	defer dvui.box_end(box)

	if dvui.box({dir = .Horizontal}, {expand = .Horizontal}) {
		tile("fixed", {})
		tile("expanded", {expand = .Horizontal})
		tile("expanded too", {expand = .Horizontal})
	}
	if dvui.box({dir = .Horizontal, equal_space = true}, {expand = .Horizontal}) {
		tile("equal", {expand = .Horizontal})
		tile("space", {expand = .Horizontal})
		tile("for everyone", {expand = .Horizontal})
	}
}

gravity :: proc() {
	box := panel("Gravity", .Both)
	defer dvui.box_end(box)

	// Children with both gravities between 0 and 1 are not packed.
	if dvui.box({}, {expand = .Both}) {
		for y in 0 ..< 3 {
			for x in 0 ..< 3 {
				g := [2]f32{f32(x), f32(y)} * 0.4 + 0.1
				tile("tile", {id_extra = 3 * y + x, gravity_x = g.x, gravity_y = g.y})
			}
		}
	}
}

labels :: proc() {
	box := panel("Labels")
	defer dvui.box_end(box)

	if dvui.box({dir = .Horizontal}, {expand = .Horizontal}) {
		dvui.label("Žluťoučký kůň\nmore lines\ncentered", {align = {0.5, 0}})
		dvui.separator({expand = .Vertical})
		dvui.label("monospaced\nfont", opts = {font = dvui.current_window().theme.font_mono})
		dvui.label("Rotated", opts = {rotation = -math.PI / 6, gravity_y = 0.5})
	}
	dvui.label(
		"This line is too long for its label, so its end is replaced",
		opts = {max_size_content = dvui.Size{180, dvui.UNLIMITED}},
	)
}

styles :: proc() {
	box := panel("Styles from the theme", .Both)
	defer dvui.box_end(box)

	for style in dvui.Style {
		if style >= .App_1 do break
		dvui.labelf(
			"%v",
			style,
			opts = {
				id_extra = int(style),
				expand = .Horizontal,
				margin = dvui.rect_all(2),
				border = dvui.rect_all(1),
				background = true,
				style = style,
				corners = dvui.corner_rect_all(3 * f32(style), .Round),
			},
		)
	}
	dvui.spacer({expand = .Both})
	dvui.label("The spacer above takes the remaining space.", opts = {gravity_x = 0.5})
}
