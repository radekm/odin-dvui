package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:os"
import "core:reflect"
import "core:time"
import sdl "vendor:sdl3"

State :: struct {
	window:  dvui.Window,
	theme:   ^dvui.Theme, // Nil means to follow the operating system.
	checked: bool,
	size:    int,
	value:   f32,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Themes", size = {600, 380}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		checked = true,
		value   = 0.4,
	}
	dvui.window_init(&state.window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&state.window)

	for {
		// The change of settings in the operating system is an event, so it also starts a frame.
		state.window.theme = state.theme^ if state.theme != nil else dvui.theme_system(&state.window)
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
	if dvui.box({dir = .Horizontal}, page) {
		if dvui.box({}, {margin = dvui.Rect{0, 0, 10, 0}}) {
			if dvui.radio_group() {
				if dvui.radio(state.theme == nil, "System") do state.theme = nil
				for theme, i in dvui.builtin_themes {
					if dvui.radio(state.theme == theme, theme.name, opts = {id_extra = i}) do state.theme = theme
				}
			}
		}
		panel := dvui.Options {
			expand     = .Both,
			border     = dvui.rect_all(1),
			corners    = dvui.CORNER_RECT_DEFAULT,
			background = true,
			padding    = dvui.rect_all(12),
		}
		if dvui.box({}, panel) do preview(state)
	}
}

preview :: proc(state: ^State) {
	theme := &state.window.theme
	dvui.label("Title", opts = {font = theme.font_title})
	dvui.label("Heading", opts = {font = theme.font_heading})
	dvui.label("Text in the body font")
	dvui.label("Text in the monospaced font", opts = {font = theme.font_mono})
	if dvui.box({dir = .Horizontal}) {
		for style in ([?]dvui.Style{.Content, .Window, .Control, .Highlight, .Err}) {
			opts := dvui.Options {
				id_extra = int(style),
				style    = style,
				border   = dvui.rect_all(1),
			}
			dvui.button(reflect.enum_string(style), opts = opts)
		}
	}
	if dvui.box({dir = .Horizontal}) {
		dvui.checkbox(&state.checked, "Checkbox")
		if dvui.radio_group() do for name, i in ([?]string{"One", "Two"}) {
			if dvui.radio(state.size == i, name, opts = {id_extra = i}) do state.size = i
		}
	}
	dvui.slider(&state.value, opts = {expand = .Horizontal})
	dvui.progress(state.value, opts = {expand = .Horizontal})
}
