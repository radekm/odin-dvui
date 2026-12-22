package main

import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

main :: proc() {
	if !sdl.Init({.VIDEO}) {
		fmt.eprintln("Cannot initialize SDL:", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	window: ^sdl.Window
	renderer: ^sdl.Renderer
	if !sdl.CreateWindowAndRenderer("Odin DVUI", 800, 600, {.RESIZABLE, .HIGH_PIXEL_DENSITY}, &window, &renderer) {
		fmt.eprintln("Cannot create window:", sdl.GetError())
		os.exit(1)
	}
	defer sdl.DestroyWindow(window)
	defer sdl.DestroyRenderer(renderer)

	for {
		sdl.SetRenderDrawColor(renderer, 255, 255, 255, 255)
		sdl.RenderClear(renderer)
		sdl.RenderPresent(renderer)

		event: sdl.Event
		if !sdl.WaitEvent(&event) {
			fmt.eprintln("Cannot wait for events:", sdl.GetError())
			os.exit(1)
		}
		if event.type == .QUIT do return
	}
}
