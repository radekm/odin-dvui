package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:c"
import "core:fmt"
import "core:log"
import "core:math/linalg"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

// Simple game drawn by SDL. GUI is only in floating widgets over it.
Game :: struct {
	player:        [2]f32, // Everything is in pixels.
	speed:         f32, // Pixels per second.
	directions:    [Direction]bool, // Pressed keys.
	name:          strings.Builder,
	dots:          [dynamic]Dot,
	brush:         f32,
	painting:      bool,
	show_settings: bool,
}

Direction :: enum {
	Left,
	Right,
	Up,
	Down,
}

Dot :: struct {
	pos:  [2]f32,
	size: f32,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) do fail("initialize SDL")
	defer sdl.Quit()

	// The application makes the window and its renderer itself.
	sdl.SetHint(sdl.HINT_IME_IMPLEMENTED_UI, "composition")
	sdl_window: ^sdl.Window
	renderer: ^sdl.Renderer
	flags := sdl.WindowFlags{.RESIZABLE, .HIGH_PIXEL_DENSITY}
	if !sdl.CreateWindowAndRenderer("Overlay", 800, 600, flags, &sdl_window, &renderer) do fail("create a window")
	defer sdl.DestroyWindow(sdl_window)
	defer sdl.DestroyRenderer(renderer)
	sdl.SetRenderVSync(renderer, 1)
	// GUI changes it only when the mouse is over it.
	crosshair := sdl.CreateSystemCursor(.CROSSHAIR)
	defer sdl.DestroyCursor(crosshair)
	_ = sdl.SetCursor(crosshair)

	backend: dvui_sdl3.Backend
	dvui_sdl3.init(&backend, sdl_window, renderer)
	defer dvui_sdl3.destroy(&backend)
	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	game := Game {
		player = {400, 300},
		speed  = 300,
		brush  = 12,
		name   = strings.builder_make(),
	}
	strings.write_string(&game.name, "Player")
	defer strings.builder_destroy(&game.name)
	defer delete(game.dots)

	previous_time := sdl.GetTicksNS()
	for {
		event: sdl.Event
		for sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			gui_had_keyboard := dvui.window_has_keyboard(&window)
			// The game must not react to events which belong to GUI.
			if dvui_sdl3.add_event(&backend, &window, &event) do continue
			// The click only returned keyboard focus to the game, so do not paint.
			is_click := event.type == .MOUSE_BUTTON_DOWN && event.button.button == sdl.BUTTON_LEFT
			if gui_had_keyboard && is_click do continue
			_ = sdl.ConvertEventToRenderCoordinates(renderer, &event)
			process_event(&game, event)
		}

		time := sdl.GetTicksNS()
		update(&game, f32(time - previous_time) / 1e9)
		previous_time = time

		draw(&game, renderer)
		if dvui.window_begin(&window) {
			gui(&game)
			dvui.window_end(&window)
		}
		sdl.RenderPresent(renderer)
	}
}

fail :: proc(action: string) {
	log.errorf("Cannot %v: %v", action, sdl.GetError())
	os.exit(1)
}

process_event :: proc(game: ^Game, event: sdl.Event) {
	#partial switch event.type {
	case .KEY_DOWN, .KEY_UP:
		#partial switch event.key.scancode {
		case .A:
			game.directions[.Left] = event.key.down
		case .D:
			game.directions[.Right] = event.key.down
		case .W:
			game.directions[.Up] = event.key.down
		case .S:
			game.directions[.Down] = event.key.down
		}
	case .MOUSE_BUTTON_DOWN, .MOUSE_BUTTON_UP:
		if event.button.button != sdl.BUTTON_LEFT do break
		game.painting = event.button.down
		if game.painting do append(&game.dots, Dot{{event.button.x, event.button.y}, game.brush})
	case .MOUSE_MOTION:
		if game.painting do append(&game.dots, Dot{{event.motion.x, event.motion.y}, game.brush})
	case .MOUSE_WHEEL:
		game.brush = clamp(game.brush + event.wheel.y, 2, 60)
	}
}

update :: proc(game: ^Game, seconds: f32) {
	direction: [2]f32
	if game.directions[.Left] do direction.x -= 1
	if game.directions[.Right] do direction.x += 1
	if game.directions[.Up] do direction.y -= 1
	if game.directions[.Down] do direction.y += 1
	game.player += linalg.normalize0(direction) * game.speed * seconds
}

draw :: proc(game: ^Game, renderer: ^sdl.Renderer) {
	// GUI changes the color and blending of the renderer.
	sdl.SetRenderDrawBlendMode(renderer, sdl.BLENDMODE_NONE)
	sdl.SetRenderDrawColor(renderer, 24, 32, 48, 255)
	sdl.RenderClear(renderer)

	fill_square :: proc(renderer: ^sdl.Renderer, center: [2]f32, size: f32) {
		sdl.RenderFillRect(renderer, &sdl.FRect{center.x - size / 2, center.y - size / 2, size, size})
	}
	sdl.SetRenderDrawColor(renderer, 90, 130, 180, 255)
	for dot in game.dots do fill_square(renderer, dot.pos, dot.size)
	sdl.SetRenderDrawColor(renderer, 240, 180, 60, 255)
	fill_square(renderer, game.player, 32)

	sdl.SetRenderDrawColor(renderer, 255, 255, 255, 255)
	name := fmt.ctprint(strings.to_string(game.name))
	sdl.RenderDebugText(renderer, game.player.x - f32(len(name)) * 4, game.player.y - 32, name)
	h: c.int
	sdl.GetRenderOutputSize(renderer, nil, &h)
	help := fmt.ctprintf("WASD moves the player, dragging paints, the wheel changes the brush: %.0f", game.brush)
	sdl.RenderDebugText(renderer, 10, f32(h) - 18, help)
	free_all(context.temp_allocator)
}

gui :: proc(game: ^Game) {
	bar := dvui.Options {
		rect       = dvui.Rect{10, 10, 0, 0},
		background = true,
		style      = .Window,
		corners    = dvui.corner_rect_all(5, .Round),
		padding    = dvui.rect_all(4),
	}
	if dvui.floating_widget({}, bar) {
		if dvui.box({dir = .Horizontal}) {
			settings := dvui.button("Settings")
			clear_dots := dvui.button("Clear")
			if settings do game.show_settings = !game.show_settings
			if clear_dots do clear(&game.dots)
			// Buttons take keyboard focus. Return it to the game, so the player can still be moved.
			if settings || clear_dots do dvui.subwindow_focus(dvui.current_window().id)
		}
	}
	if !game.show_settings do return

	if dvui.floating_window({}, {rect = dvui.Rect{10, 70, 260, 0}}) {
		dvui.window_header("Settings", &game.show_settings)
		if dvui.box({}, {expand = .Horizontal, padding = dvui.rect_all(6)}) {
			dvui.label("Name")
			dvui.text_entry(&game.name, opts = {expand = .Horizontal})
			dvui.slider_entry(&game.speed, "Speed %.0f", {min = 50, max = 1000}, {expand = .Horizontal})
			dvui.slider_entry(&game.brush, "Brush %.0f", {min = 2, max = 60}, {expand = .Horizontal})
		}
	}
}
