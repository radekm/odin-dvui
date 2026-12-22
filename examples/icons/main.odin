package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:math"
import "core:os"
import "core:time"
import sdl "vendor:sdl3"

CHECK :: #load("check.tvg")
GEAR :: #load("gear.tvg")
HEART :: #load("heart.tvg")
LANDSCAPE :: #load("landscape.tvg")
PLAY :: #load("play.tvg")
SEARCH :: #load("search.tvg")
TRASH :: #load("trash.tvg")

State :: struct {
	window:  dvui.Window,
	message: string,
	size:    f32, // From 0 to 1.
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Icons", size = {560, 420}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		message = "Click a button with an icon.",
		size    = 0.4,
	}
	dvui.window_init(&state.window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&state.window)

	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&state.window) {
			frame(&state)
			wait = dvui.window_end(&state.window)
		}

		event: sdl.Event
		for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			dvui_sdl3.add_event(&backend, &state.window, &event)
		}
	}
}

frame :: proc(state: ^State) {
	page := dvui.Options {
		expand     = .Both,
		background = true,
		style      = .Window,
		padding    = dvui.rect_all(10),
	}
	if dvui.box({}, page) {
		dvui.label(state.message)
		dvui.separator({expand = .Horizontal, margin = dvui.Rect{0, 4, 0, 4}})

		if dvui.box({dir = .Horizontal}) {
			if dvui.button_icon(PLAY) do state.message = "Nothing to play."
			if dvui.button_icon(SEARCH) do state.message = "Nothing was found."
			if dvui.button_icon(GEAR) do state.message = "There are no settings."
			red := dvui.Options{color_text = dvui.Color{0xe0, 0x1b, 0x24, 0xff}}
			if dvui.button_icon(HEART, opts = red) do state.message = "Thank you."
			if dvui.button_label_and_icon("Search", SEARCH) do state.message = "Nothing was found."
			if dvui.button_label_and_icon("Delete", TRASH, {icon_first = true}, {style = .Err}) {
				state.message = "Nothing was deleted."
			}
			if dvui.button_label_and_icon("Disabled", CHECK, {button = {grayed = true, disabled = true}}) {
				state.message = "This cannot happen."
			}
		}

		// An icon without size is as high as the text next to it.
		if dvui.box({dir = .Horizontal}) {
			dvui.icon(CHECK, opts = {gravity_y = 0.5, color_text = dvui.Color{0x26, 0xa2, 0x69, 0xff}})
			dvui.label("The icon has the size of the text.", opts = {gravity_y = 0.5})
		}

		if dvui.box({dir = .Horizontal}, {expand = .Horizontal}) {
			dvui.label("Size", opts = {gravity_y = 0.5})
			dvui.slider(&state.size, opts = {expand = .Horizontal, gravity_y = 0.5})
		}
		if dvui.box({dir = .Horizontal}) {
			height := math.lerp(f32(10), f32(130), state.size)
			opts := dvui.Options {
				margin           = dvui.rect_all(4),
				gravity_y        = 0.5,
				min_size_content = dvui.Size{h = height},
			}
			dvui.icon(LANDSCAPE, {original_colors = true}, opts)
			fire := dvui.Gradient{stops = {{dvui.YELLOW, 0}, {dvui.RED, 1}}}
			dvui.icon(HEART, {fill_color = &fire}, opts)
			dvui.icon(SEARCH, {stroke_width = 1}, opts)
			opts.rotation = math.PI / 8
			dvui.icon(GEAR, opts = opts)
		}
	}
}
