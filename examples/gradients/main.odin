package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:math"
import "core:os"
import "core:reflect"
import "core:time"
import sdl "vendor:sdl3"

Kind :: enum {
	Linear,
	Radial,
	Scattered,
}

State :: struct {
	window:  dvui.Window,
	kind:    Kind,
	angle:   f32, // From 0 to 1, which is the whole circle.
	circle:  bool,
	size:    dvui.Gradient_Size,
	message: string,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Gradients", size = {600, 440}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		message = "Gradients can be used instead of colors.",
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
		rainbow := dvui.Gradient {
			stops = {
				{{0xe0, 0x1b, 0x24, 0xff}, 0},
				{{0xff, 0x78, 0x00, 0xff}, 0.25},
				{{0x2e, 0xa0, 0x43, 0xff}, 0.5},
				{{0x1c, 0x71, 0xd8, 0xff}, 0.75},
				{{0x91, 0x41, 0xac, 0xff}, 1},
			},
			shape = dvui.Gradient_Linear{-math.PI / 2},
		}
		title := dvui.Options {
			font       = dvui.font_make(size = 20, weight = .Bold),
			color_text = &rainbow,
		}
		dvui.label(state.message, opts = title)
		buttons(state)
		settings(state)
		preview(state, &rainbow)
	}
}

buttons :: proc(state: ^State) {
	normal := dvui.Gradient {
		stops = {{{0x62, 0xa0, 0xea, 0xff}, 0}, {{0x1a, 0x5f, 0xb4, 0xff}, 1}},
	}
	// Without it the button would not react to hovering.
	hover := dvui.Gradient {
		stops = {{{0x99, 0xc1, 0xf1, 0xff}, 0}, {{0x1c, 0x71, 0xd8, 0xff}, 1}},
	}
	press := dvui.Gradient {
		stops = {{{0x1a, 0x5f, 0xb4, 0xff}, 0}, {{0x35, 0x84, 0xe4, 0xff}, 1}},
	}
	opts := dvui.Options {
		color_fill       = &normal,
		color_fill_hover = &hover,
		color_fill_press = &press,
		color_text       = dvui.WHITE,
	}
	if dvui.box({dir = .Horizontal}) {
		if dvui.button("Raised button", opts = opts) do state.message = "The first button was clicked."

		// Both buttons are parts of one gradient.
		wide := normal
		wide.shape = dvui.Gradient_Linear{-math.PI / 2}
		wide.anchor = dvui.widget_rect_scale(dvui.parent_get(), .Content).r
		opts.color_fill = &wide
		opts.color_fill_hover = nil
		opts.color_fill_press = nil
		for text, i in ([?]string{"Shared", "gradient"}) {
			opts.id_extra = i
			dvui.button(text, opts = opts)
		}
	}
}

settings :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		if dvui.radio_group() do for kind in Kind {
			if dvui.radio(state.kind == kind, reflect.enum_string(kind), opts = {id_extra = int(kind)}) do state.kind = kind
		}
		if state.kind != .Scattered {
			dvui.label("Angle", opts = {gravity_y = 0.5})
			dvui.slider(&state.angle, opts = {min_size_content = dvui.Size{120, 20}, gravity_y = 0.5})
			dvui.labelf("%.0f°", state.angle * 360, opts = {gravity_y = 0.5})
		}
	}
	if state.kind != .Radial do return
	if dvui.box({dir = .Horizontal}) {
		dvui.checkbox(&state.circle, "Circle")
		if dvui.radio_group() do for size in dvui.Gradient_Size {
			if dvui.radio(state.size == size, reflect.enum_string(size), opts = {id_extra = int(size)}) do state.size = size
		}
	}
}

preview :: proc(state: ^State, rainbow: ^dvui.Gradient) {
	g := dvui.Gradient {
		stops = {{{0xf9, 0xf0, 0x6b, 0xff}, 0}, {{0xe6, 0x61, 0x00, 0xff}, 0.5}, {{0x61, 0x35, 0x83, 0xff}, 1}},
	}
	switch state.kind {
	case .Linear:
		g.shape = dvui.Gradient_Linear{state.angle * math.TAU}
	case .Radial:
		g.shape = dvui.Gradient_Radial {
			size     = state.size,
			circle   = state.circle,
			rotation = state.angle * math.TAU,
		}
	case .Scattered:
		points := [?]dvui.Gradient_Point {
			{{0xf9, 0xf0, 0x6b, 0xff}, {0.2, 0.3}},
			{{0xe6, 0x61, 0x00, 0xff}, {0.8, 0.2}},
			{{0x61, 0x35, 0x83, 0xff}, {0.6, 0.9}},
		}
		draw_preview(&{shape = dvui.Gradient_Scattered{points[:]}}, rainbow)
		return
	}
	draw_preview(&g, rainbow)
}

draw_preview :: proc(fill, border: ^dvui.Gradient) {
	dvui.spacer(
		{
			expand = .Both,
			margin = dvui.rect_all(6),
			border = dvui.rect_all(2),
			corners = dvui.corner_rect_all(8),
			background = true,
			color_fill = fill,
			color_border = border,
		},
	)
}
