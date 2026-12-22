package tests

import "../dvui"
import dvui_testing "../dvui/testing"
import "core:log"
import "core:math"
import "core:math/linalg"
import "core:testing"

// Path whose memory does not depend on any window.
make_path :: proc(points: ..dvui.Point_Physical) -> dvui.Path {
	path := dvui.Path {
		segments = make([dynamic]dvui.Path_Segment, context.temp_allocator),
	}
	for p in points do dvui.path_add_point(&path, p)
	return path
}

// Sum of alpha from all triangles which contain p.
coverage_at :: proc(triangles: dvui.Triangles, p: dvui.Point_Physical) -> (coverage: f32) {
	for i := 0; i < len(triangles.indices); i += 3 {
		a := triangles.vertices[triangles.indices[i]]
		b := triangles.vertices[triangles.indices[i + 1]]
		c := triangles.vertices[triangles.indices[i + 2]]
		area := linalg.cross(b.pos - a.pos, c.pos - a.pos)
		if area == 0 do continue
		wa := linalg.cross(b.pos - p, c.pos - p) / area
		wb := linalg.cross(c.pos - p, a.pos - p) / area
		wc := 1 - wa - wb
		if wa < 0 || wb < 0 || wc < 0 do continue
		coverage += (wa * f32(a.col.a) + wb * f32(b.col.a) + wc * f32(c.col.a)) / 255
	}
	return
}

expect_coverage :: proc(
	t: ^testing.T,
	triangles: dvui.Triangles,
	p: dvui.Point_Physical,
	expected: f32,
	loc := #caller_location,
) {
	actual := coverage_at(triangles, p)
	testing.expectf(t, abs(actual - expected) < 0.01, "coverage at %v is %v, not %v", p, actual, expected, loc = loc)
}

@(test)
test_path_add_rect :: proc(t: ^testing.T) {
	r := dvui.Rect_Physical{10, 20, 100, 60}

	expect_points :: proc(
		t: ^testing.T,
		r: dvui.Rect_Physical,
		corners: dvui.Corner_Rect_Physical,
		expected: []dvui.Point_Physical,
		loc := #caller_location,
	) {
		path := make_path()
		dvui.path_add_rect(&path, r, corners)
		testing.expect_value(t, path.start, expected[0], loc = loc)
		if !testing.expect_value(t, len(path.segments), len(expected) - 1, loc = loc) do return
		for segment, i in path.segments {
			testing.expect_value(t, segment.(dvui.Path_Line).end, expected[i + 1], loc = loc)
		}
	}
	all :: proc(style: dvui.Corner_Style, x, y: f32) -> dvui.Corner_Rect_Physical {
		c := dvui.Corner_Physical{style, x, y}
		return {c, c, c, c}
	}

	expect_points(t, r, {}, {{10, 20}, {10, 80}, {110, 80}, {110, 20}})
	expect_points(t, r, all(.Nudge, 5, 3), {{15, 23}, {15, 77}, {105, 77}, {105, 23}})
	expect_points(
		t,
		r,
		all(.Angular, 5, 3),
		{{15, 20}, {10, 23}, {10, 77}, {15, 80}, {105, 80}, {110, 77}, {110, 23}, {105, 20}},
	)
	// The size is limited to a half of the shorter side, so points on the left and right sides merge.
	expect_points(t, r, all(.Chamfer, 50, 50), {{40, 20}, {10, 50}, {40, 80}, {80, 80}, {110, 50}, {80, 20}})
}

@(test)
test_fill_convex :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	path := make_path({10, 20}, {110, 20}, {110, 80}, {10, 80})

	triangles := dvui.path_fill_convex_triangles(path, dvui.WHITE)
	testing.expect_value(t, triangles.bounds, dvui.Rect_Physical{10, 20, 100, 60})
	expect_coverage(t, triangles, {10.1, 50}, 1)
	expect_coverage(t, triangles, {9.9, 50}, 0)

	// The fade is centered on the edge.
	triangles = dvui.path_fill_convex_triangles(path, dvui.WHITE, fade = 1)
	testing.expect_value(t, triangles.bounds, dvui.Rect_Physical{9.5, 19.5, 101, 61})
	expect_coverage(t, triangles, {60, 50.1}, 1)
	expect_coverage(t, triangles, {10, 50.1}, 0.5)
	expect_coverage(t, triangles, {9.75, 50}, 0.25)

	// Wide fade is outside.
	triangles = dvui.path_fill_convex_triangles(path, dvui.WHITE, fade = 10)
	testing.expect_value(t, triangles.bounds, dvui.Rect_Physical{0.5, 10.5, 119, 79})

	circle := make_path()
	dvui.path_add_rect(&circle, {0, 0, 80, 80}, {{.Round, 40, 0}, {.Round, 40, 0}, {.Round, 40, 0}, {.Round, 40, 0}})
	triangles = dvui.path_fill_convex_triangles(circle, dvui.WHITE)
	for i in 0 ..< 32 {
		sin, cos := math.sincos(f32(i) * math.TAU / 32 + 0.01)
		expect_coverage(t, triangles, {40 + 39.4 * cos, 40 + 39.4 * sin}, 1)
		expect_coverage(t, triangles, {40 + 40.1 * cos, 40 + 40.1 * sin}, 0)
	}

	testing.expect_value(t, len(dvui.path_fill_convex_triangles({}, dvui.WHITE).indices), 0)
	testing.expect_value(t, len(dvui.path_fill_convex_triangles(make_path({1, 1}, {5, 5}), dvui.WHITE).indices), 0)
}

@(test)
test_stroke :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	line := make_path({20, 50}, {80, 50})

	triangles := dvui.path_stroke_triangles({line}, dvui.WHITE, 10)
	testing.expect_value(t, triangles.bounds, dvui.Rect_Physical{19.5, 44.5, 61, 11})
	expect_coverage(t, triangles, {50.1, 50.1}, 1)
	expect_coverage(t, triangles, {50.1, 45.01}, 0.5)
	triangles = dvui.path_stroke_triangles({line}, dvui.WHITE, 10, end_cap = .Square, fade = 0)
	testing.expect_value(t, triangles.bounds, dvui.Rect_Physical{15, 45, 70, 10})

	// A thin line is not narrower but more transparent.
	triangles = dvui.path_stroke_triangles({line}, dvui.WHITE, 0.25)
	expect_coverage(t, triangles, {50.1, 50.25}, 0.24)

	// Corner between two perpendicular lines.
	corner := make_path({20, 20}, {80, 20}, {80, 80})
	outside, near: dvui.Point_Physical = {84.3, 15.6}, {83.1, 16.8}
	triangles = dvui.path_stroke_triangles({corner}, dvui.WHITE, 10, join = .Miter, fade = 0)
	expect_coverage(t, triangles, outside, 1)
	triangles = dvui.path_stroke_triangles({corner}, dvui.WHITE, 10, join = .Round, fade = 0)
	expect_coverage(t, triangles, outside, 0)
	expect_coverage(t, triangles, near, 1)
	triangles = dvui.path_stroke_triangles({corner}, dvui.WHITE, 10, join = .Bevel, fade = 0)
	expect_coverage(t, triangles, near, 0)

	// Closed stroke covers all sides and leaves the center empty.
	square := make_path({20, 20}, {20, 80}, {80, 80}, {80, 20})
	triangles = dvui.path_stroke_triangles({square}, dvui.WHITE, 4, closed = true)
	testing.expect_value(t, triangles.bounds, dvui.Rect_Physical{17.5, 17.5, 65, 65})
	expect_coverage(t, triangles, {50.1, 20.1}, 1)
	expect_coverage(t, triangles, {50.1, 50.1}, 0)

	// A single point is a disc. It is left out when there is another path.
	point := make_path({50, 50})
	triangles = dvui.path_stroke_triangles({point}, dvui.WHITE, 20, fade = 0)
	expect_coverage(t, triangles, {58.7, 50.3}, 1)
	expect_coverage(t, triangles, {58.7, 58.7}, 0)
	testing.expect_value(
		t,
		len(dvui.path_stroke_triangles({point, line}, dvui.WHITE, 5).indices),
		len(dvui.path_stroke_triangles({line}, dvui.WHITE, 5).indices),
	)
}

@(test)
test_path_not_finite :: proc(t: ^testing.T) {
	// The logged error would fail the test.
	context.logger = log.nil_logger()
	context.allocator = context.temp_allocator
	path := make_path({0, 0}, {10, 0}, {10, math.INF_F32}, {0, 10})
	testing.expect_value(t, len(dvui.path_fill_convex_triangles(path, dvui.WHITE).indices), 0)
	path = make_path({0, 0}, {10, 0}, {math.nan_f32(), 10}, {0, 10})
	testing.expect_value(t, len(dvui.path_stroke_triangles({path}, dvui.WHITE, 1).indices), 0)
}

@(test)
test_render_shapes :: proc(t: ^testing.T) {
	backend: dvui_testing.Backend
	dvui_testing.init(&backend, 200, 100)
	defer dvui_testing.destroy(&backend)
	window: dvui.Window
	dvui.window_init(&window, dvui_testing.backend(&backend))
	defer dvui.window_destroy(&window)
	testing.expect(t, dvui.window_begin(&window))
	defer dvui.window_end(&window)

	previous := dvui.alpha(0.5)
	dvui.rect_fill({10, 10, 50, 50}, {}, dvui.RED)
	testing.expect_value(t, backend.draw_calls[0].vertices[0].col, dvui.Color_PMA{127, 0, 0, 127})
	dvui.alpha_set(previous)

	// Shadow is moved and shrunk in logical units.
	rs := dvui.Rect_Scale{{50, 20, 40, 40}, 2}
	dvui.render_box_shadow(rs, {}, {shrink = 2, offset = dvui.Point{0, 3}, fade = 0})
	shadow := backend.draw_calls[1]
	bounds := dvui.triangles_make(shadow.vertices, shadow.indices).bounds
	testing.expect_value(t, bounds, dvui.Rect_Physical{54, 30, 32, 32})
	testing.expect_value(t, shadow.vertices[0].col, dvui.Color_PMA{0, 0, 0, 127})

	texture := dvui.texture_create({{}, {}, {}, {}}, 2, 2)
	defer dvui.texture_destroy(texture)
	rs.r.x += 0.4
	dvui.render_texture(texture, rs, uv = {0, 0.5, 1, 0.5}, background = dvui.BLUE)
	testing.expect_value(t, len(backend.draw_calls), 4)
	testing.expect_value(t, backend.draw_calls[2].texture, nil)
	testing.expect_value(t, backend.draw_calls[2].vertices[0].col, dvui.Color_PMA{0, 0, 255, 255})
	testing.expect_value(t, backend.draw_calls[3].texture, texture)
	white := dvui.Color_PMA{255, 255, 255, 255}
	testing.expect_value(t, backend.draw_calls[3].vertices[0], dvui.Vertex{{50, 20}, white, {0, 0.5}})
	testing.expect_value(t, backend.draw_calls[3].vertices[2], dvui.Vertex{{90, 60}, white, {1, 1}})
}
