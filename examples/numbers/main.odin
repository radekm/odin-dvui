package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:os"
import "core:time"
import sdl "vendor:sdl3"

State :: struct {
	count:      u8,
	ratio:      f64,
	color:      dvui.Color,
	zoom:       f32,
	size:       int,
	distance:   f32,
	position:   [3]f32,
	has_limits: bool,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Numbers", size = {480, 440}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	state := State {
		count      = 5,
		ratio      = 0.25,
		color      = {0x35, 0x84, 0xe4, 0xff},
		zoom       = 1,
		size       = 16,
		has_limits = true,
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
	page := dvui.Options {
		expand     = .Both,
		background = true,
		style      = .Window,
		padding    = dvui.rect_all(10),
	}
	middle := dvui.Options {
		gravity_y = 0.5,
	}
	if dvui.box({}, page) {
		if dvui.group_box("Writing", {expand = .Horizontal}) {
			status: dvui.Text_Entry_Status
			if dvui.box({dir = .Horizontal}) {
				dvui.label("Count", opts = {gravity_y = 0.5, min_size_content = dvui.Size{40, 0}})
				dvui.text_entry_number(&state.count, {min = 1, max = 100, show_min_max = true, status_out = &status})
				dvui.labelf("%v, stored %v", status, state.count, opts = middle)
			}
			if dvui.box({dir = .Horizontal}) {
				dvui.label("Ratio", opts = {gravity_y = 0.5, min_size_content = dvui.Size{40, 0}})
				dvui.text_entry_number(&state.ratio, {placeholder = "Any number", status_out = &status})
				dvui.labelf("%v, stored %v", status, state.ratio, opts = middle)
			}
			if dvui.box({dir = .Horizontal}) {
				dvui.label("Color", opts = {gravity_y = 0.5, min_size_content = dvui.Size{40, 0}})
				dvui.text_entry_color(&state.color, {status_out = &status})
				swatch := dvui.Options {
					gravity_y        = 0.5,
					min_size_content = dvui.Size{20, 20},
					border           = dvui.rect_all(1),
					background       = true,
					color_fill       = state.color,
				}
				dvui.spacer(swatch)
				dvui.labelf("%v", status, opts = middle)
			}
		}

		if dvui.group_box("Dragging", {expand = .Horizontal}) {
			dvui.label("Press Enter, click with Ctrl or tap by a finger to write.")
			wide := dvui.Options {
				expand = .Horizontal,
			}
			dvui.slider_entry(&state.zoom, "Zoom %.2f", {min = 0.1, max = 2, interval = 0.01}, wide)
			dvui.slider_entry(&state.size, "Size %d px", {min = 8, max = 72}, wide)
			dvui.slider_entry(&state.distance, "Distance %.1f, without a maximum", {min = 0}, wide)
			if dvui.box({dir = .Horizontal}, wide) {
				init: dvui.Slider_Entry_Init
				if state.has_limits do init.min, init.max = -1, 1
				for &value, i in state.position {
					dvui.slider_entry(&value, "%.2f", init, {id_extra = i, expand = .Horizontal})
				}
			}
			dvui.checkbox(&state.has_limits, "Position has limits")
		}
	}
}
