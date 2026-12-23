package tests

import "../dvui"
import dvui_testing "../dvui/testing"
import "core:log"
import "core:math"
import "core:math/linalg"
import "core:math/rand"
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

@(test)
test_fill :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator

	// Concave shape. The point is between its arms.
	arrow := make_path({10, 10}, {50, 90}, {90, 10}, {50, 40})
	for fade in ([]f32{0, 1}) {
		triangles := dvui.path_fill_triangles({arrow}, dvui.WHITE, fade = fade)
		expect_coverage(t, triangles, {50.1, 60.1}, 1)
		expect_coverage(t, triangles, {20.1, 20.1}, 1)
		expect_coverage(t, triangles, {50.1, 20.1}, 0)
	}

	// Holes depend on the rule and direction.
	outer := make_path({0, 0}, {0, 100}, {100, 100}, {100, 0})
	same := make_path({30, 30}, {30, 70}, {70, 70}, {70, 30})
	opposite := make_path({30, 30}, {70, 30}, {70, 70}, {30, 70})
	Case :: struct {
		inner: dvui.Path,
		rule:  dvui.Path_Fill_Rule,
		hole:  bool,
	}
	for c in ([]Case{{same, .Nonzero, false}, {opposite, .Nonzero, true}, {same, .Even_Odd, true}}) {
		triangles := dvui.path_fill_triangles({outer, c.inner}, dvui.WHITE, c.rule, fade = 1)
		testing.expect_value(t, triangles.bounds, dvui.Rect_Physical{-0.5, -0.5, 101, 101})
		expect_coverage(t, triangles, {15.2, 50.1}, 1)
		expect_coverage(t, triangles, {50.1, 50.2}, 0 if c.hole else 1)
		expect_coverage(t, triangles, {30.25, 50.1}, 0.25 if c.hole else 1)
	}

	// The middle of a five-pointed star is covered twice.
	star := make_path()
	for i in 0 ..< 5 {
		sin, cos := math.sincos(f32(i) * 2 * math.TAU / 5)
		dvui.path_add_point(&star, {50 + 40 * cos, 50 + 40 * sin})
	}
	expect_coverage(t, dvui.path_fill_triangles({star}, dvui.WHITE, .Nonzero), {50.1, 50.2}, 1)
	expect_coverage(t, dvui.path_fill_triangles({star}, dvui.WHITE, .Even_Odd), {50.1, 50.2}, 0)

	// Far from the origin.
	far := make_path({100_000, 10}, {100_040, 90}, {100_080, 10}, {100_040, 40})
	expect_coverage(t, dvui.path_fill_triangles({far}, dvui.WHITE), {100_040.1, 60.1}, 1)

	testing.expect_value(t, len(dvui.path_fill_triangles({}, dvui.WHITE).indices), 0)
	testing.expect_value(t, len(dvui.path_fill_triangles({{}, make_path({1, 1})}, dvui.WHITE, fade = 1).indices), 0)
	testing.expect_value(t, len(dvui.path_fill_triangles({make_path({1, 1}, {9, 9})}, dvui.WHITE).indices), 0)
}

// Compares coverage of random shapes with the number of edges crossed by a line from each sample.
@(test)
test_fill_random :: proc(t: ^testing.T) {
	context.random_generator = rand.default_random_generator()
	rand.reset(1)
	for _ in 0 ..< 500 {
		free_all(context.temp_allocator)
		paths := make([]dvui.Path, 1 + rand.int_max(3), context.temp_allocator)
		for &path in paths {
			path = make_path()
			for _ in 0 ..< 3 + rand.int_max(8) {
				// Whole numbers often make points and edges on each other.
				p := dvui.Point_Physical{rand.float32_range(0, 100), rand.float32_range(0, 100)}
				if rand.int_max(2) == 0 do p = {math.floor(p.x / 10) * 10, math.floor(p.y / 10) * 10}
				dvui.path_add_point(&path, p)
			}
		}
		rule := rand.choice_enum(dvui.Path_Fill_Rule)
		fade := f32(rand.int_max(2))
		triangles := dvui.path_fill_triangles(paths, dvui.WHITE, rule, fade, context.temp_allocator)
		samples: for _ in 0 ..< 50 {
			p := dvui.Point_Physical{rand.float32_range(-5, 105), rand.float32_range(-5, 105)}
			winding: int
			for path in paths {
				a := path.segments[len(path.segments) - 1].(dvui.Path_Line).end
				for i in 0 ..= len(path.segments) {
					b := path.start.? if i == 0 else path.segments[i - 1].(dvui.Path_Line).end
					defer a = b
					// Skip samples near edges.
					along: f32
					if a != b do along = clamp(linalg.dot(p - a, b - a) / linalg.length2(b - a), 0, 1)
					if linalg.length(a + along * (b - a) - p) < 1 do continue samples
					side := linalg.cross(b - a, p - a)
					if a.y <= p.y && b.y > p.y && side > 0 do winding += 1
					if b.y <= p.y && a.y > p.y && side < 0 do winding -= 1
				}
			}
			filled := winding != 0 if rule == .Nonzero else winding % 2 != 0
			expect_coverage(t, triangles, p, 1 if filled else 0)
		}
	}
}

@(test)
test_fill_limits :: proc(t: ^testing.T) {
	// Logged errors would fail the test.
	context.logger = log.nil_logger()
	context.allocator = context.temp_allocator
	huge := make_path({0, 0}, {50_000, 100}, {100_000, 0}, {50_000, 50})
	testing.expect_value(t, len(dvui.path_fill_triangles({huge}, dvui.WHITE).indices), 0)
	// Every line crosses almost all others.
	complex := make_path()
	for i in 0 ..< 5000 do dvui.path_add_point(&complex, {f32(i % 2) * 1000, f32(i * 7919 % 5000) / 5})
	testing.expect_value(t, len(dvui.path_fill_triangles({complex}, dvui.WHITE).indices), 0)
	infinite := make_path({0, 0}, {10, 0}, {10, math.INF_F32}, {0, 10})
	testing.expect_value(t, len(dvui.path_fill_triangles({infinite}, dvui.WHITE).indices), 0)
}

@(test)
test_translucent_stroke :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	HALF :: dvui.Color{255, 255, 255, 128}
	cross := []dvui.Path{make_path({10, 50}, {90, 50}), make_path({50, 10}, {50, 90})}
	triangles := dvui.path_stroke_triangles(cross, HALF, 10)
	expect_coverage(t, triangles, {50.1, 50.2}, 0.5)
	expect_coverage(t, triangles, {20.1, 50.2}, 0.5)
	expect_coverage(t, triangles, {20.1, 20.2}, 0)

	for join in dvui.Path_Join {
		for cap in dvui.Path_End_Cap {
			loop := make_path({20, 20}, {80, 80}, {80, 20}, {20, 80})
			triangles = dvui.path_stroke_triangles({loop}, HALF, 10, end_cap = cap, join = join)
			expect_coverage(t, triangles, {50.1, 50.2}, 0.5)
			expect_coverage(t, triangles, {80.1, 50.2}, 0.5)
			expect_coverage(t, triangles, {65.1, 50.2}, 0)
			expect_coverage(t, triangles, {17.5, 17.4}, 0 if cap == .None else 0.5)
			triangles = dvui.path_stroke_triangles({loop}, HALF, 10, closed = true, join = join)
			expect_coverage(t, triangles, {20.1, 50.2}, 0.5)
		}
	}
}

@(test)
test_elliptical_arc :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	// Half of an ellipse. The radius is too small, so it grows.
	for clockwise in ([]bool{false, true}) {
		path := make_path()
		dvui.path_add_elliptical_arc(&path, {10, 50}, {4, 2}, {90, 50}, clockwise = clockwise)
		triangles := dvui.path_fill_triangles({path}, dvui.WHITE)
		expect_coverage(t, triangles, {50.1, 31.2}, 1 if clockwise else 0)
		expect_coverage(t, triangles, {50.1, 29.2}, 0)
		expect_coverage(t, triangles, {50.1, 68.8}, 0 if clockwise else 1)
	}
	// The larger part of a circle.
	path := make_path()
	dvui.path_add_elliptical_arc(&path, {50, 50}, {20, 20}, {70, 70}, large_arc = true, clockwise = true)
	triangles := dvui.path_fill_triangles({path}, dvui.WHITE)
	expect_coverage(t, triangles, {70.1, 50.2}, 1)
	expect_coverage(t, triangles, {88.5, 50.2}, 1)
	expect_coverage(t, triangles, {52.1, 67.2}, 0)
}

@(test)
test_path_quadratic :: proc(t: ^testing.T) {
	path := make_path({10, 50})
	dvui.path_add_quadratic(&path, {20, 50}, {60, -30}, {100, 50})
	triangles := dvui.path_fill_convex_triangles(path, dvui.WHITE, allocator = context.temp_allocator)
	// The highest point of the curve is in the middle between the control point and the line below it.
	expect_near(t, triangles.bounds.y, 10, 0.5)
	expect_near(t, triangles.bounds.x, 10)
	expect_near(t, triangles.bounds.w, 90)
}
