package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:math"
import "core:os"
import "core:reflect"
import "core:time"
import sdl "vendor:sdl3"

LANDSCAPE :: #load("landscape.jpg")
PLANT :: #load("plant.png")
WAVES_SIZE :: 64

wood := dvui.Ninepatch {
	source        = #load("wood.png", []byte),
	edge          = {3, 3, 3, 3},
	interpolation = .Nearest,
}
wood_hover := dvui.Ninepatch {
	source        = #load("wood_hover.png", []byte),
	edge          = {3, 3, 3, 3},
	interpolation = .Nearest,
}
wood_press := dvui.Ninepatch {
	source        = #load("wood_press.png", []byte),
	edge          = {3, 3, 3, 3},
	interpolation = .Nearest,
}

State :: struct {
	window:    dvui.Window,
	shrink:    dvui.Image_Shrink,
	flip:      bool,
	roundness: f32, // From 0 to 1.
	rotation:  f32, // The same.
	waves:     [WAVES_SIZE * WAVES_SIZE]dvui.Color,
	animate:   bool,
	phase:     f32,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Images", size = {640, 480}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		shrink    = .Cover,
		roundness = 0.3,
		animate   = true,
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
		if dvui.box({dir = .Horizontal}) {
			if dvui.radio_group() do for shrink in dvui.Image_Shrink {
				name := reflect.enum_string(shrink)
				if dvui.radio(state.shrink == shrink, name, opts = {id_extra = int(shrink)}) do state.shrink = shrink
			}
			dvui.checkbox(&state.flip, "Flip")
		}
		if dvui.box({dir = .Horizontal}, {expand = .Horizontal}) {
			dvui.label("Corners", opts = {gravity_y = 0.5})
			dvui.slider(&state.roundness, opts = {min_size_content = dvui.Size{120, 20}, gravity_y = 0.5})
			dvui.label("Rotation", opts = {gravity_y = 0.5})
			dvui.slider(&state.rotation, opts = {min_size_content = dvui.Size{120, 20}, gravity_y = 0.5})
		}

		if dvui.box({dir = .Horizontal}, {margin = dvui.Rect{0, 8, 0, 8}}) {
			// Small images with sharp pixels.
			for interpolation in dvui.Texture_Interpolation {
				opts := dvui.Options {
					id_extra         = int(interpolation),
					min_size_content = dvui.Size{h = 96},
					margin           = dvui.Rect{0, 0, 8, 0},
				}
				dvui.image(PLANT, {interpolation = interpolation}, opts)
			}

			// Pixels made by the program.
			if state.animate {
				state.phase = math.mod(state.phase + f32(time.duration_seconds(state.window.frame_delta)), math.TAU)
				dvui.refresh()
			}
			for &color, i in state.waves {
				x, y := f32(i % WAVES_SIZE), f32(i / WAVES_SIZE)
				wave := math.sin(math.hypot(x - 32, y - 32) / 4 - 3 * state.phase)
				color = dvui.color_lerp({0x1c, 0x4e, 0x8a, 0xff}, dvui.AQUA, wave / 2 + 0.5)
			}
			opts := dvui.Options {
				min_size_content = dvui.Size{96, 96},
				corners          = dvui.corner_rect_all(48, .Round),
			}
			invalidation := dvui.Image_Invalidation.Always if state.animate else .Content
			dvui.image(
				dvui.Image_Pixels{state.waves[:], WAVES_SIZE, WAVES_SIZE},
				{invalidation = invalidation},
				opts,
			)
			dvui.checkbox(&state.animate, "Animate", opts = {gravity_y = 0.5})

			// The image has its own background and transparent corners.
			wooden := dvui.Options {
				gravity_y       = 0.5,
				background      = false,
				color_text      = dvui.WHITE,
				ninepatch_fill  = &wood,
				ninepatch_hover = &wood_hover,
				ninepatch_press = &wood_press,
			}
			if dvui.button("Reset", opts = wooden) do state.roundness, state.rotation = 0.3, 0
		}

		// The rest of the window. The image has its own box because gravity between 0 and 1 places it over other
		// widgets in the same box.
		if dvui.box({}, {expand = .Both}) {
			opts := dvui.Options {
				// Other values of shrink only make the image smaller, so do not enlarge it without keeping its ratio.
				expand    = .Both if state.shrink == .Cover || state.shrink == .Both else .Ratio,
				gravity_x = 0.5,
				gravity_y = 0.5,
				corners   = dvui.corner_rect_all(80 * state.roundness, .Round),
				rotation  = state.rotation * math.TAU,
			}
			init := dvui.Image_Init {
				shrink = state.shrink,
			}
			if state.flip do init.uv = dvui.Rect{1, 0, -1, 1}
			dvui.image(LANDSCAPE, init, opts)
		}
	}
}
