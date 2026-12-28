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

	test_sdl3_overlay(t)
	test_sdl3_os_windows(t)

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
	window.mouse_is_finger = true
	mouse := sdl.MouseButtonEvent{type = .MOUSE_BUTTON_DOWN, windowID = id, button = sdl.BUTTON_LEFT, down = true}
	add(&backend, &window, {button = mouse})
	add(&backend, &window, {motion = {type = .MOUSE_MOTION, windowID = id, state = {.LEFT}, x = 1, y = 2}})
	mouse.type, mouse.down = .MOUSE_BUTTON_UP, false
	add(&backend, &window, {button = mouse})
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
		dvui.Mouse_Event{.Release, .Touch_9, {}, {0, 0}, {}},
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

	// Half transparent white target over opaque blue.
	over, over_ok := dvui.target_create(16, 16)
	testing.expect(t, over_ok)
	defer dvui.texture_destroy(dvui.Texture(over))
	previous = dvui.render_target_set({over, {100, 100}})
	dvui.rect_fill({100, 100, 16, 16}, {}, dvui.Color{255, 255, 255, 128})
	dvui.render_target_set({target, {100, 100}})
	dvui.rect_fill({100, 100, 16, 16}, {}, dvui.BLUE)
	dvui.render_texture(dvui.Texture(over), {{100, 100, 16, 16}, 1})
	dvui.render_target_set(previous)
	result, read_ok = dvui.target_read(target, context.temp_allocator)
	testing.expect(t, read_ok)
	expect_pixel(t, result[5 * 16 + 5], {128, 128, 255, 255})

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

// GUI in a window made by the application.
@(private = "file")
test_sdl3_overlay :: proc(t: ^testing.T) {
	sdl_window: ^sdl.Window
	renderer: ^sdl.Renderer
	if !testing.expect(t, sdl.CreateWindowAndRenderer("Test", 64, 64, {}, &sdl_window, &renderer)) do return
	defer sdl.DestroyWindow(sdl_window)
	defer sdl.DestroyRenderer(renderer)
	surface := sdl.CreateSurface(8, 8, .RGBA32)
	defer sdl.DestroySurface(surface)
	cursors: [2]^sdl.Cursor
	for &cursor in cursors do cursor = sdl.CreateColorCursor(surface, 0, 0)
	defer for cursor in cursors do sdl.DestroyCursor(cursor)

	backend: dvui_sdl3.Backend
	dvui_sdl3.init(&backend, sdl_window, renderer)
	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))

	// Events from a finger and events of the mouse which SDL makes from it.
	id := sdl.GetWindowID(sdl_window)
	touch :: proc(b: ^dvui_sdl3.Backend, w: ^dvui.Window, id: sdl.WindowID, pos: f32, down: bool) -> [2]bool {
		mouse, finger: sdl.Event
		mouse.button = {
			type     = .MOUSE_BUTTON_DOWN if down else .MOUSE_BUTTON_UP,
			windowID = id,
			which    = sdl.TOUCH_MOUSEID,
			button   = sdl.BUTTON_LEFT,
			down     = down,
			x        = pos * 64,
			y        = pos * 64,
		}
		finger.tfinger = {type = .FINGER_DOWN if down else .FINGER_UP, windowID = id, fingerID = 7, x = pos, y = pos}
		return {dvui_sdl3.add_event(b, w, &mouse), dvui_sdl3.add_event(b, w, &finger)}
	}
	for _ in 0 ..< 3 {
		if !testing.expect(t, dvui.window_begin(&window)) do return
		if dvui.floating_widget({}, {rect = dvui.Rect{0, 0, 32, 32}}) do dvui.spacer()
		dvui.window_end(&window)
	}
	testing.expect_value(t, touch(&backend, &window, id, 0.25, true), [2]bool{true, true})
	testing.expect_value(t, touch(&backend, &window, id, 0.75, false), [2]bool{true, true})
	testing.expect_value(t, touch(&backend, &window, id, 0.75, true), [2]bool{false, false})
	testing.expect_value(t, touch(&backend, &window, id, 0.25, false), [2]bool{false, false})

	mouse :: proc(b: ^dvui_sdl3.Backend, w: ^dvui.Window, id: sdl.WindowID, type: sdl.EventType) -> bool {
		event: sdl.Event
		if type == .MOUSE_MOTION do event.motion = {type = type, windowID = id, x = 1, y = 1}
		else do event.button = {type = type, windowID = id, button = 1, down = type == .MOUSE_BUTTON_DOWN, x = 1, y = 1}
		return dvui_sdl3.add_event(b, w, &event)
	}
	testing.expect(t, mouse(&backend, &window, id, .MOUSE_MOTION))
	testing.expect(t, mouse(&backend, &window, id, .MOUSE_BUTTON_DOWN))
	testing.expect(t, sdl.SetWindowRelativeMouseMode(sdl_window, true))
	testing.expect(t, mouse(&backend, &window, id, .MOUSE_BUTTON_UP))
	testing.expect(t, !mouse(&backend, &window, id, .MOUSE_MOTION))
	testing.expect(t, !dvui.window_has_mouse(&window))
	testing.expect(t, !mouse(&backend, &window, id, .MOUSE_BUTTON_DOWN))
	testing.expect(t, sdl.SetWindowRelativeMouseMode(sdl_window, false))
	testing.expect(t, !mouse(&backend, &window, id, .MOUSE_BUTTON_UP))
	testing.expect(t, mouse(&backend, &window, id, .MOUSE_MOTION))

	// The dummy driver moves the mouse immediately.
	sdl.WarpMouseInWindow(sdl_window, 1, 1)
	if !testing.expect(t, sdl.GetMouseFocus() == sdl_window) do return
	expect_cursor :: proc(t: ^testing.T, cursor: ^sdl.Cursor, visible: bool, loc := #caller_location) {
		testing.expect_value(t, sdl.GetCursor(), cursor, loc)
		testing.expect_value(t, sdl.CursorVisible(), visible, loc)
	}
	set :: proc(b: ^dvui_sdl3.Backend, gui: bool, cursor := dvui.Cursor.Arrow) {
		dvui_sdl3.backend(b).cursor_set(b, cursor, gui)
	}
	gui_cursor := sdl.GetDefaultCursor()
	testing.expect(t, sdl.SetCursor(cursors[0]) && sdl.HideCursor())
	set(&backend, false)
	expect_cursor(t, cursors[0], false)
	for _ in 0 ..< 2 {
		set(&backend, true)
		expect_cursor(t, gui_cursor, true)
	}
	set(&backend, false)
	expect_cursor(t, cursors[0], false)

	// The application changes its cursor while GUI has the mouse.
	set(&backend, true)
	testing.expect(t, sdl.SetCursor(cursors[1]))
	set(&backend, true)
	expect_cursor(t, gui_cursor, true)
	testing.expect(t, sdl.SetCursor(cursors[0]))
	set(&backend, false)
	expect_cursor(t, cursors[0], false)
	testing.expect(t, sdl.ShowCursor())
	set(&backend, true, .Hidden)
	testing.expect(t, !sdl.CursorVisible())
	dvui.window_destroy(&window)
	dvui_sdl3.destroy(&backend)
	expect_cursor(t, cursors[0], true)
}

// Windows made by os_window.
@(private = "file")
test_sdl3_os_windows :: proc(t: ^testing.T) {
	poll_quit :: proc() -> (count: int) {
		event: sdl.Event
		for sdl.PollEvent(&event) do if event.type == .QUIT do count += 1
		return
	}
	add_close :: proc(b: ^dvui_sdl3.Backend, w: ^dvui.Window, target: ^sdl.Window) -> bool {
		event := sdl.Event{window = {type = .WINDOW_CLOSE_REQUESTED, windowID = sdl.GetWindowID(target)}}
		return dvui_sdl3.add_event(b, w, &event)
	}
	State :: struct {
		open:  [2]bool,
		title: string,
	}
	frame :: proc(t: ^testing.T, w: ^dvui.Window, state: ^State) {
		if !testing.expect(t, dvui.window_begin(w)) do return
		outer := dvui.Os_Window_Init {
			title    = state.title,
			open     = &state.open[0],
			size     = {100, 80},
			min_size = dvui.Size{50, 40},
		}
		if state.open[0] {
			if dvui.os_window(outer) {
				if state.open[1] {
					if dvui.os_window({title = "Inner", open = &state.open[1]}) do dvui.label("Label")
				}
			}
		}
		dvui.window_end(w)
	}

	sdl_window: ^sdl.Window
	renderer: ^sdl.Renderer
	if !testing.expect(t, sdl.CreateWindowAndRenderer("Test", 64, 64, {}, &sdl_window, &renderer)) do return
	defer sdl.DestroyWindow(sdl_window)
	defer sdl.DestroyRenderer(renderer)
	backend: dvui_sdl3.Backend
	dvui_sdl3.init(&backend, sdl_window, renderer)
	defer dvui_sdl3.destroy(&backend)
	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	state := State{true, "Žluťoučký"}
	for _ in 0 ..< 3 do frame(t, &window, &state)
	if !testing.expect_value(t, len(window.os_windows), 1) do return
	outer := window.os_windows[0]
	if !testing.expect_value(t, len(outer.window.os_windows), 1) do return
	inner := outer.window.os_windows[0]
	outer_backend := (^dvui_sdl3.Backend)(outer.window.backend.data)
	inner_backend := (^dvui_sdl3.Backend)(inner.window.backend.data)
	testing.expect_value(t, string(sdl.GetWindowTitle(outer_backend.window)), "Žluťoučký")
	state.title = "Other"
	frame(t, &window, &state)
	testing.expect_value(t, string(sdl.GetWindowTitle(outer_backend.window)), "Other")
	testing.expect_value(t, outer.window.rect_pixels, dvui.Rect_Physical{0, 0, 100, 80})
	min_size: [2]i32
	testing.expect(t, sdl.GetWindowMinimumSize(outer_backend.window, &min_size.x, &min_size.y))
	testing.expect_value(t, min_size, [2]i32{50, 40})

	// Events belong only to their window and never to the application.
	key: sdl.Event
	key.key = {type = .KEY_DOWN, windowID = sdl.GetWindowID(inner_backend.window), key = sdl.K_A, down = true}
	testing.expect(t, dvui_sdl3.add_event(&backend, &window, &key))
	testing.expect_value(t, len(inner.window.events), 1)
	testing.expect_value(t, len(outer.window.events) + len(window.events), 0)
	key.key.windowID = sdl.GetWindowID(sdl_window)
	testing.expect(t, !dvui_sdl3.add_event(&backend, &window, &key))
	testing.expect_value(t, len(inner.window.events), 1)
	testing.expect_value(t, len(window.events), 1)
	frame(t, &window, &state)

	// The cursor of the application returns after the mouse leaves a window of GUI.
	surface := sdl.CreateSurface(8, 8, .RGBA32)
	defer sdl.DestroySurface(surface)
	app_cursor := sdl.CreateColorCursor(surface, 0, 0)
	defer sdl.DestroyCursor(app_cursor)
	testing.expect(t, sdl.SetCursor(app_cursor))
	// The dummy driver moves the mouse to a window which appears.
	mouse_to :: proc(window: ^sdl.Window) -> bool {
		return sdl.HideWindow(window) && sdl.ShowWindow(window) && sdl.GetMouseFocus() == window
	}
	for i in 0 ..< 2 {
		testing.expect(t, mouse_to(outer_backend.window))
		dvui.window_add_mouse_motion(&outer.window, {1, 1})
		frame(t, &window, &state)
		testing.expect(t, sdl.GetCursor() != app_cursor)
		testing.expect(t, outer.window.active && !window.active)
		if i == 1 do state.open = false
		frame(t, &window, &state)
		testing.expect(t, mouse_to(sdl_window))
		frame(t, &window, &state)
		testing.expect(t, window.active)
		testing.expect(t, sdl.GetCursor() == app_cursor)
	}
	testing.expect_value(t, len(window.os_windows), 0)

	// Closing the main window quits also when others are open, but only when all of them belong to it.
	state.open = true
	frame(t, &window, &state)
	inner_backend = (^dvui_sdl3.Backend)(window.os_windows[0].window.os_windows[0].window.backend.data)
	poll_quit()
	testing.expect(t, add_close(&backend, &window, inner_backend.window))
	testing.expect_value(t, poll_quit(), 0)
	frame(t, &window, &state)
	testing.expect_value(t, state.open, [2]bool{true, false})
	testing.expect(t, !add_close(&backend, &window, sdl_window))
	testing.expect_value(t, poll_quit(), 1)
	other := sdl.CreateWindow("Other", 64, 64, {})
	testing.expect(t, !add_close(&backend, &window, sdl_window))
	testing.expect_value(t, poll_quit(), 0)
	sdl.DestroyWindow(other)
	state.open = false
	for _ in 0 ..< 2 do frame(t, &window, &state)
	poll_quit()
	add_close(&backend, &window, sdl_window)
	testing.expect_value(t, poll_quit(), 0) // SDL sends it.
}

expect_pixel :: proc(t: ^testing.T, actual, expected: dvui.Color_PMA, loc := #caller_location) {
	for i in 0 ..< 4 {
		testing.expectf(t, abs(int(actual[i]) - int(expected[i])) <= 2, "%v is not %v", actual, expected, loc = loc)
	}
}
