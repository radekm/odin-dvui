package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:os"
import "core:time"
import sdl "vendor:sdl3"

State :: struct {
	color:    dvui.Color,
	sliders:  dvui.Color_Picker_Sliders,
	vertical: bool,
	alpha:    bool,
	no_hex:   bool,
	disabled: bool,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Colors", size = {480, 480}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	state := State {
		color = {0x35, 0x84, 0xe4, 0xff},
	}
	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&window) {
			frame(&state)
			wait = dvui.window_end(&window)
		}

		event: sdl.Event
		for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			dvui_sdl3.add_event(&backend, &window, &event)
		}
	}
}

frame :: proc(state: ^State) {
	if dvui.scroll_area({}, {expand = .Both, style = .Window}) {
		if dvui.group_box("Color picker", {expand = .Horizontal}) {
			if dvui.box({dir = .Horizontal}) {
				dvui.label("Sliders", opts = {gravity_y = 0.5})
				dvui.dropdown_enum(&state.sliders)
				dvui.checkbox(&state.alpha, "Alpha", opts = {gravity_y = 0.5})
			}
			if dvui.box({dir = .Horizontal}) {
				dvui.checkbox(&state.vertical, "Vertical")
				dvui.checkbox(&state.no_hex, "Without the field")
				dvui.checkbox(&state.disabled, "Disabled")
			}
			init := dvui.Color_Picker_Init {
				vertical = state.vertical,
				sliders  = state.sliders,
				alpha    = state.alpha,
				no_hex   = state.no_hex,
				disabled = state.disabled,
			}
			dvui.color_picker(&state.color, init)
		}

		if dvui.group_box("The same color", {expand = .Horizontal}) {
			if dvui.box({dir = .Horizontal}) {
				dvui.color_picker(&state.color, {sliders = .None, no_hex = true})
				swatch := dvui.Options {
					margin           = dvui.rect_all(2),
					min_size_content = dvui.Size{100, 0},
					expand           = .Vertical,
					border           = dvui.rect_all(1),
					background       = true,
					color_fill       = state.color,
				}
				dvui.spacer(swatch)
				if dvui.box() {
					if dvui.button("Black") do state.color = dvui.BLACK
					if dvui.button("Gray") do state.color = dvui.GRAY
					if dvui.button("Orange") do state.color = {0xff, 0x78, 0x00, 0xff}
				}
			}
		}
	}
}
