package tests

import "../dvui"
import dvui_testing "../dvui/testing"
import "core:math"
import "core:testing"

// Right triangle with legs of the given size.
make_triangle :: proc(top_left: dvui.Point_Physical, size: f32) -> dvui.Triangles {
	vertices := make([]dvui.Vertex, 3, context.temp_allocator)
	vertices[0] = {pos = top_left, col = {255, 255, 255, 255}}
	vertices[1] = {pos = top_left + {0, size}, col = {255, 255, 255, 255}}
	vertices[2] = {pos = top_left + {size, 0}, col = {255, 255, 255, 255}}
	indices := make([]dvui.Vertex_Index, 3, context.temp_allocator)
	indices[1], indices[2] = 1, 2
	return dvui.triangles_make(vertices, indices)
}

@(test)
test_triangles :: proc(t: ^testing.T) {
	triangles := make_triangle({10, 20}, 100)
	testing.expect_value(t, triangles.bounds, dvui.Rect_Physical{10, 20, 100, 100})

	dvui.triangles_color(triangles, {255, 0, 0, 128})
	testing.expect_value(t, triangles.vertices[2].col, dvui.Color_PMA{128, 0, 0, 128})

	dvui.triangles_uv_from_rect(triangles, triangles.bounds, {0.5, 0, 0.5, 1})
	testing.expect_value(t, triangles.vertices[0].uv, [2]f32{0.5, 0})
	testing.expect_value(t, triangles.vertices[1].uv, [2]f32{0.5, 1})
	testing.expect_value(t, triangles.vertices[2].uv, [2]f32{1, 0})

	dvui.triangles_rotate(&triangles, {10, 20}, math.PI / 2)
	p := triangles.vertices[2].pos
	testing.expect(t, abs(p.x - 10) < 0.001 && abs(p.y - 120) < 0.001)
	testing.expect(t, abs(triangles.bounds.x + 90) < 0.001 && abs(triangles.bounds.y - 20) < 0.001)
}

@(test)
test_render_clipping :: proc(t: ^testing.T) {
	backend: dvui_testing.Backend
	dvui_testing.init(&backend, 200, 100)
	defer dvui_testing.destroy(&backend)
	window: dvui.Window
	dvui.window_init(&window, dvui_testing.backend(&backend))
	defer dvui.window_destroy(&window)

	testing.expect(t, dvui.window_begin(&window))
	testing.expect_value(t, dvui.clip_get(), dvui.Rect_Physical{0, 0, 200, 100})

	// Outside of the window.
	dvui.render_triangles(make_triangle({200, 0}, 10))
	testing.expect_value(t, len(backend.draw_calls), 0)

	// The window itself does not need clipping.
	dvui.render_triangles(make_triangle({150, 50}, 100))
	testing.expect_value(t, len(backend.draw_calls), 1)
	testing.expect_value(t, backend.draw_calls[0].clip, nil)

	previous := dvui.clip({10.5, 10.5, 20, 20})
	testing.expect_value(t, previous, dvui.Rect_Physical{0, 0, 200, 100})
	dvui.render_triangles(make_triangle({12, 12}, 5))
	dvui.render_triangles(make_triangle({0, 0}, 50))
	dvui.render_triangles(make_triangle({40, 0}, 50))
	testing.expect_value(t, len(backend.draw_calls), 3)
	testing.expect_value(t, backend.draw_calls[1].clip, nil)
	testing.expect_value(t, backend.draw_calls[2].clip, dvui.Rect_Physical{10, 10, 21, 21})

	// Nested clipping can only shrink.
	_ = dvui.clip({20, 0, 1000, 1000})
	testing.expect_value(t, dvui.clip_get(), dvui.Rect_Physical{20, 10.5, 10.5, 20})
	dvui.clip_set(previous)
	dvui.window_end(&window)
	testing.expect_value(t, backend.frame_count, 1)
}

@(test)
test_render_target :: proc(t: ^testing.T) {
	backend: dvui_testing.Backend
	dvui_testing.init(&backend, 200, 100)
	defer dvui_testing.destroy(&backend)
	window: dvui.Window
	dvui.window_init(&window, dvui_testing.backend(&backend))
	defer dvui.window_destroy(&window)

	testing.expect(t, dvui.window_begin(&window))
	target, ok := dvui.target_create(20, 20)
	testing.expect(t, ok)

	previous := dvui.render_target_set({target, {50, 50}})
	triangles := make_triangle({60, 60}, 100)
	dvui.render_triangles(triangles)
	dvui.render_triangles(make_triangle({0, 0}, 40))
	dvui.render_target_set(previous)
	testing.expect_value(t, len(backend.draw_calls), 1)
	testing.expect_value(t, backend.draw_calls[0].target, target)
	testing.expect_value(t, backend.draw_calls[0].vertices[0].pos, dvui.Point_Physical{10, 10})
	testing.expect_value(t, triangles.vertices[0].pos, dvui.Point_Physical{60, 60})

	dvui.render_triangles(triangles, dvui.Texture(target))
	testing.expect_value(t, backend.draw_calls[1].target, nil)
	testing.expect_value(t, backend.draw_calls[1].texture, dvui.Texture(target))

	// The texture exists until the end of the frame.
	dvui.texture_destroy(dvui.Texture(target))
	testing.expect_value(t, len(backend.textures), 1)
	dvui.window_end(&window)
	testing.expect_value(t, len(backend.textures), 0)
}

// Strokes with after are drawn over everything else in the texture, before the texture can be used.
@(test)
test_render_target_after :: proc(t: ^testing.T) {
	backend: dvui_testing.Backend
	dvui_testing.init(&backend, 200, 100)
	defer dvui_testing.destroy(&backend)
	window: dvui.Window
	dvui.window_init(&window, dvui_testing.backend(&backend))
	defer dvui.window_destroy(&window)

	stroke :: proc(x: f32) {
		dvui.rect_stroke({x, 5, 10, 10}, {}, dvui.RED, 1, after = true)
	}
	expect_calls :: proc(t: ^testing.T, backend: ^dvui_testing.Backend, targets: ..Maybe(dvui.Texture_Target)) {
		if !testing.expect_value(t, len(backend.draw_calls), len(targets)) do return
		for call, i in backend.draw_calls do testing.expect_value(t, call.target, targets[i])
		testing.expect_value(t, backend.target, nil)
	}

	testing.expect(t, dvui.window_begin(&window))
	outer, inner := dvui.target_create(20, 20), dvui.target_create(20, 20)
	stroke(50)
	previous := dvui.render_target_set({texture = outer})
	stroke(5)
	dvui.render_triangles(make_triangle({0, 0}, 10))
	outer_target := dvui.render_target_set({texture = inner})
	stroke(5)
	dvui.render_target_set(outer_target)
	previous_clip := dvui.clip({0, 0, 15, 15})
	previous_alpha := dvui.alpha(0.5)
	dvui.render_target_set(previous)
	testing.expect_value(t, dvui.clip_get(), dvui.Rect_Physical{0, 0, 15, 15})
	testing.expect_value(t, window.alpha, 0.5)
	dvui.clip_set(previous_clip)
	dvui.alpha_set(previous_alpha)
	dvui.render_triangles(make_triangle({0, 0}, 10), dvui.Texture(outer))
	dvui.window_end(&window)
	// Rendering into outer ends for the first time when inner is set.
	expect_calls(t, &backend, outer, outer, inner, nil, nil)

	// The application can forget to return to the screen.
	testing.expect(t, dvui.window_begin(&window))
	stroke(50)
	dvui.render_target_set({texture = outer})
	stroke(5)
	dvui.window_end(&window)
	expect_calls(t, &backend, outer, nil)

	// Inside of a subwindow.
	for _ in 0 ..< 2 {
		testing.expect(t, dvui.window_begin(&window))
		if dvui.floating_widget({}, {rect = dvui.Rect{0, 0, 50, 50}}) {
			stroke(20)
			previous = dvui.render_target_set({texture = inner})
			stroke(5)
			dvui.render_target_set(previous)
			dvui.render_triangles(make_triangle({0, 0}, 10), dvui.Texture(inner))
		}
		dvui.window_end(&window)
	}
	expect_calls(t, &backend, inner, nil, nil)
}

@(test)
test_nested_windows :: proc(t: ^testing.T) {
	backends: [2]dvui_testing.Backend
	windows: [2]dvui.Window
	for &w, i in windows {
		dvui_testing.init(&backends[i], 100, 100)
		dvui.window_init(&w, dvui_testing.backend(&backends[i]))
	}
	defer for &w, i in windows {
		dvui.window_destroy(&w)
		dvui_testing.destroy(&backends[i])
	}
	backends[1].pixel_size = {200, 200}
	backends[1].content_scale = 1.5

	testing.expect(t, dvui.window_begin(&windows[0]))
	testing.expect_value(t, dvui.window_rect_scale(), dvui.Rect_Scale{{0, 0, 100, 100}, 1})
	testing.expect(t, dvui.window_begin(&windows[1]))
	testing.expect_value(t, dvui.window_rect_scale(), dvui.Rect_Scale{{0, 0, 200, 200}, 3})
	dvui.window_end(&windows[1])
	testing.expect_value(t, dvui.current_window(), &windows[0])
	dvui.window_end(&windows[0])
}
