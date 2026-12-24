package tests

import "../dvui"
import dvui_sdl3 "../dvui/sdl3"
import "core:testing"
import sdl "vendor:sdl3"

// SDL is global and tests run in parallel, so everything which needs it is in this test.
@(test)
test_sdl3 :: proc(t: ^testing.T) {
	sdl.SetHint(sdl.HINT_VIDEO_DRIVER, "dummy")
	sdl.SetHint(sdl.HINT_RENDER_DRIVER, "software")
	if !testing.expect(t, sdl.Init({.VIDEO})) do return
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !testing.expect(t, dvui_sdl3.init_window(&backend, {title = "Test", size = {64, 64}})) do return
	defer dvui_sdl3.destroy(&backend)
	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)
	window.scroll_speed = 10

	id := sdl.GetWindowID(backend.window)
	add :: proc(backend: ^dvui_sdl3.Backend, window: ^dvui.Window, event: sdl.Event) {
		event := event
		dvui_sdl3.add_event(backend, window, &event)
	}
	add(&backend, &window, {key = {type = .KEY_DOWN, windowID = id, key = sdl.K_F14, mod = {.LSHIFT}, down = true}})
	add(&backend, &window, {key = {type = .KEY_UP, windowID = id, key = sdl.K_KP_9}})
	// Another window.
	add(&backend, &window, {key = {type = .KEY_DOWN, windowID = id + 1, key = sdl.K_A, down = true}})
	add(&backend, &window, {motion = {type = .MOUSE_MOTION, windowID = id, x = 10, y = 20}})
	add(&backend, &window, {wheel = {type = .MOUSE_WHEEL, windowID = id, x = 1, y = 2}})
	// Fingers have different slots.
	add(&backend, &window, {tfinger = {type = .FINGER_DOWN, windowID = id, fingerID = 7, x = 0.5, y = 0.25}})
	add(&backend, &window, {tfinger = {type = .FINGER_DOWN, windowID = id, fingerID = 8, x = 0.5, y = 0.25}})
	add(&backend, &window, {tfinger = {type = .FINGER_CANCELED, windowID = id, fingerID = 7}})
	add(&backend, &window, {tfinger = {type = .FINGER_MOTION, windowID = id, fingerID = 7}})
	add(&backend, &window, {tfinger = {type = .FINGER_MOTION, windowID = id, fingerID = 8, x = 1, y = 1}})
	backend.mouse_is_finger = true
	mouse := sdl.MouseButtonEvent{type = .MOUSE_BUTTON_DOWN, windowID = id, button = sdl.BUTTON_LEFT, down = true}
	add(&backend, &window, {button = mouse})
	add(&backend, &window, {motion = {type = .MOUSE_MOTION, windowID = id, state = {.LEFT}, x = 1, y = 2}})
	add(&backend, &window, {motion = {type = .MOUSE_MOTION, windowID = id, x = 3, y = 4}})
	add(&backend, &window, {tfinger = {type = .FINGER_MOTION, windowID = id, fingerID = 8, x = 1, y = 1}})
	add(&backend, &window, {text = {type = .TEXT_INPUT, windowID = id, text = "kůň"}})
	add(&backend, &window, {edit = {type = .TEXT_EDITING, windowID = id, text = "kůň", start = 2, length = 1}})
	add(&backend, &window, {edit = {type = .TEXT_EDITING, windowID = id, text = "kůň", start = -1, length = -1}})

	// The error comes before the backend returns.
	sdl.SetHint(sdl.HINT_FILE_DIALOG_DRIVER, "none")
	if !testing.expect(t, dvui.window_begin(&window)) do return
	{
		errors: int
		context.logger = count_errors(&errors)
		open := true
		filters := []dvui.File_Filter{{"Images", "png;jpg"}}
		_, response := dvui.file_dialog(&open, .Open, {title = "Title", path = "/", filters = filters})
		testing.expect_value(t, response, dvui.Dialog_Response.Cancel)
		testing.expect_value(t, errors, 1)
	}
	defer dvui.window_end(&window)

	expected := [?]dvui.Event_Kind {
		dvui.Key_Event{.F14, .Down, {.Left_Shift}},
		dvui.Key_Event{.Kp_9, .Up, {}},
		dvui.Mouse_Event{.Motion, .None, {}, {10, 20}, {11, 21}},
		dvui.Wheel_Event{.Horizontal, {}, {10, 20}, 10},
		dvui.Wheel_Event{.Vertical, {}, {10, 20}, -20},
		dvui.Mouse_Event{.Focus, .Touch_0, {}, {32, 16}, {}},
		dvui.Mouse_Event{.Press, .Touch_0, {}, {32, 16}, {}},
		dvui.Mouse_Event{.Focus, .Touch_1, {}, {32, 16}, {}},
		dvui.Mouse_Event{.Press, .Touch_1, {}, {32, 16}, {}},
		dvui.Mouse_Event{.Release, .Touch_0, {}, {-1, -1}, {}},
		dvui.Mouse_Event{.Motion, .Touch_1, {}, {64, 64}, {32, 48}},
		dvui.Mouse_Event{.Focus, .Touch_9, {}, {0, 0}, {}},
		dvui.Mouse_Event{.Press, .Touch_9, {}, {0, 0}, {}},
		dvui.Mouse_Event{.Motion, .Touch_9, {}, {1, 2}, {1, 2}},
		dvui.Mouse_Event{.Motion, .None, {}, {3, 4}, {-7, -16}},
		dvui.Mouse_Event{.Motion, .Touch_1, {}, {64, 64}, {}},
		dvui.Text_Event{text = "kůň"},
		dvui.Text_Event{"kůň", true, {3, 5}},
		dvui.Text_Event{"kůň", true, {5, 5}},
		dvui.Mouse_Event{.Position, .Touch_1, {}, {64, 64}, {}},
	}
	if testing.expect_value(t, len(dvui.events()), len(expected)) {
		for e, i in dvui.events() do testing.expect_value(t, e.kind, expected[i])
	}
	testing.expect_value(t, dvui.window_rect_scale(), dvui.Rect_Scale{{0, 0, 64, 64}, 1})
	testing.expect(t, dvui.clipboard_set("kůň"))
	testing.expect_value(t, dvui.clipboard_get(), "kůň")
	if window.backend.primary_set != nil {
		testing.expect(t, window.backend.primary_set(&backend, "žere"))
		testing.expect_value(t, window.backend.primary_get(&backend, context.temp_allocator), "žere")
	}

	testing.expect(t, !sdl.TextInputActive(backend.window))
	window.backend.text_input_set(&backend, dvui.Text_Input{id = 5, cursor = {10, 20, 1, 15}})
	testing.expect(t, sdl.TextInputActive(backend.window))
	area: sdl.Rect
	testing.expect(t, sdl.GetTextInputArea(backend.window, &area, nil))
	testing.expect_value(t, area, sdl.Rect{10, 20, 1, 15})
	window.backend.text_input_set(&backend, nil)
	testing.expect(t, !sdl.TextInputActive(backend.window))

	target, target_ok := dvui.target_create(16, 16)
	testing.expect(t, target_ok)
	defer dvui.texture_destroy(dvui.Texture(target))
	pixels := []dvui.Color_PMA{{255, 0, 0, 255}, {0, 255, 0, 255}, {0, 0, 255, 255}, {128, 128, 128, 128}}
	texture, texture_ok := dvui.texture_create(pixels, 2, 2, .Nearest)
	testing.expect(t, texture_ok)
	defer dvui.texture_destroy(texture)

	previous := dvui.render_target_set({target, {100, 100}})
	dvui.clip_set({100, 100, 16, 12})

	// The triangle covers the whole target except the part which is clipped.
	triangles := make_triangle({100, 100}, 32)
	dvui.triangles_uv_from_rect(triangles, {100, 100, 16, 16})
	dvui.render_triangles(triangles, texture)
	// Half transparent white over the top left quarter.
	dvui.clip_set({100, 100, 4, 4})
	dvui.triangles_color(triangles, {255, 255, 255, 128})
	dvui.render_triangles(triangles)
	dvui.render_target_set(previous)

	result, read_ok := dvui.target_read(target, context.temp_allocator)
	if !testing.expect(t, read_ok) do return
	expect_pixel(t, result[2 * 16 + 2], {255, 128, 128, 255})
	expect_pixel(t, result[5 * 16 + 5], {255, 0, 0, 255})
	expect_pixel(t, result[5 * 16 + 12], {0, 255, 0, 255})
	expect_pixel(t, result[10 * 16 + 5], {0, 0, 255, 255})
	expect_pixel(t, result[10 * 16 + 12], {128, 128, 128, 128})
	expect_pixel(t, result[14 * 16 + 5], {})

	// Only the updated part of the texture changes and only in triangles drawn later.
	previous = dvui.render_target_set({target, {100, 100}})
	dvui.clip_set({100, 100, 16, 16})
	for &v in triangles.vertices do v.col = {255, 255, 255, 255}
	testing.expect(t, dvui.target_clear(target))
	dvui.render_triangles(triangles, texture)
	blue := dvui.Color_PMA{0, 0, 255, 255}
	testing.expect(t, dvui.texture_update(texture, {blue, blue, blue, blue}, {1, 0}, [2]int{2, 1}))
	dvui.clip_set({100, 100, 16, 4})
	dvui.render_triangles(triangles, texture)
	dvui.render_target_set(previous)
	result, read_ok = dvui.target_read(target, context.temp_allocator)
	testing.expect(t, read_ok)
	expect_pixel(t, result[2 * 16 + 5], {255, 0, 0, 255})
	expect_pixel(t, result[2 * 16 + 12], blue)
	expect_pixel(t, result[5 * 16 + 12], {0, 255, 0, 255})
	expect_pixel(t, result[10 * 16 + 5], blue)

	// Translucent texture over opaque blue.
	gray := dvui.Color_PMA{128, 128, 128, 128}
	testing.expect(t, dvui.texture_update(texture, {gray, gray, {}, {}}))
	previous = dvui.render_target_set({target, {100, 100}})
	dvui.clip_set({100, 100, 16, 16})
	dvui.rect_fill({100, 100, 16, 16}, {}, dvui.BLUE)
	dvui.triangles_color(triangles, {255, 0, 0, 128})
	dvui.render_triangles(triangles, texture)
	dvui.render_target_set(previous)
	result, read_ok = dvui.target_read(target, context.temp_allocator)
	testing.expect(t, read_ok)
	expect_pixel(t, result[2 * 16 + 2], {64, 0, 191, 255})
	expect_pixel(t, result[10 * 16 + 2], blue)

	// The gradient covers only the middle and continues with its first and last color.
	testing.expect(t, dvui.target_clear(target))
	previous = dvui.render_target_set({target, {100, 100}})
	gradient := dvui.Gradient {
		stops  = {{dvui.RED, 0}, {dvui.BLUE, 1}},
		anchor = dvui.Rect_Physical{100, 104, 16, 8},
	}
	dvui.rect_fill({100, 100, 16, 16}, {}, &gradient)
	dvui.render_target_set(previous)
	result, read_ok = dvui.target_read(target, context.temp_allocator)
	testing.expect(t, read_ok)
	expect_pixel(t, result[1 * 16 + 5], {255, 0, 0, 255})
	expect_pixel(t, result[6 * 16 + 5], {175, 0, 80, 255})
	expect_pixel(t, result[14 * 16 + 5], {0, 0, 255, 255})

	testing.expect(t, dvui.target_clear(target))
	result, read_ok = dvui.target_read(target, context.temp_allocator)
	testing.expect(t, read_ok)
	expect_pixel(t, result[5 * 16 + 5], {})
}

expect_pixel :: proc(t: ^testing.T, actual, expected: dvui.Color_PMA, loc := #caller_location) {
	for i in 0 ..< 4 {
		testing.expectf(t, abs(int(actual[i]) - int(expected[i])) <= 2, "%v is not %v", actual, expected, loc = loc)
	}
}
