package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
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
	if !dvui_sdl3.init_window(&backend, {title = "Odin DVUI", size = {800, 600}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	for {
		if dvui.window_begin(&window) {
			r := dvui.window_rect_scale().r
			vertices := []dvui.Vertex {
				{pos = {r.w / 2, r.h * 0.1}, col = dvui.color_to_pma(dvui.RED)},
				{pos = {r.w * 0.1, r.h * 0.9}, col = dvui.color_to_pma(dvui.LIME)},
				{pos = {r.w * 0.9, r.h * 0.9}, col = dvui.color_to_pma(dvui.BLUE)},
			}
			dvui.render_triangles(dvui.triangles_make(vertices, {0, 1, 2}))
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
