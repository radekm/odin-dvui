package tests

import "../dvui"
import "core:math"
import "core:testing"

STOPS :: []dvui.Gradient_Stop{{dvui.RED, 0}, {dvui.LIME, 0.5}, {dvui.BLUE, 1}}

@(test)
test_gradient_color :: proc(t: ^testing.T) {
	Case :: struct {
		shape:    dvui.Gradient_Shape,
		pos:      dvui.Point_Physical,
		expected: dvui.Color,
	}
	bounds := dvui.Rect_Physical{100, 200, 80, 40}
	points := []dvui.Gradient_Point{{dvui.RED, {0, 0}}, {dvui.BLUE, {1, 1}}}
	cases := []Case {
		{{}, {100, 200}, dvui.RED},
		{{}, {170, 220}, dvui.LIME},
		{{}, {100, 240}, dvui.BLUE},
		{{}, {100, 500}, dvui.BLUE},
		{{}, {0, 0}, dvui.RED},
		// From the right to the left.
		{dvui.Gradient_Linear{math.PI / 2}, {180, 210}, dvui.RED},
		{dvui.Gradient_Linear{math.PI / 2}, {100, 230}, dvui.BLUE},
		{dvui.Gradient_Radial{}, {140, 220}, dvui.RED},
		{dvui.Gradient_Radial{}, {100, 200}, dvui.BLUE},
		{dvui.Gradient_Radial{size = .Closest_Side}, {120, 220}, dvui.LIME},
		{dvui.Gradient_Radial{size = .Closest_Side}, {140, 210}, dvui.LIME},
		{dvui.Gradient_Radial{size = .Closest_Side, circle = true}, {130, 220}, dvui.LIME},
		{dvui.Gradient_Radial{size = .Closest_Side, rotation = math.PI / 2}, {140, 240}, dvui.LIME},
		{dvui.Gradient_Radial{size = .Farthest_Side, center = [2]f32{0, 0}}, {140, 200}, dvui.LIME},
		{dvui.Gradient_Radial{size = .Closest_Side, focus = [2]f32{0.25, 0.5}}, {120, 220}, dvui.RED},
		{dvui.Gradient_Radial{size = .Closest_Side, focus = [2]f32{0.25, 0.5}}, {110, 220}, dvui.LIME},
		{dvui.Gradient_Scattered{points}, {100, 200}, dvui.RED},
		{dvui.Gradient_Scattered{points}, {140, 220}, {127, 0, 127, 255}},
	}
	for c in cases {
		g := dvui.Gradient {
			stops = STOPS,
			shape = c.shape,
		}
		color := dvui.gradient_color(&g, bounds, c.pos)
		for i in 0 ..< 4 {
			testing.expectf(t, abs(int(color[i]) - int(c.expected[i])) <= 2, "%v is %v", c, color)
		}
		testing.expect_value(t, dvui.paint_color(&g), dvui.RED)
	}

	anchored := dvui.Gradient {
		stops  = STOPS,
		anchor = dvui.Rect_Physical{0, 0, 10, 10},
	}
	testing.expect_value(t, dvui.gradient_color(&anchored, bounds, {0, 5}), dvui.LIME)
	// Two stops at the same place make a sharp edge.
	sharp := dvui.Gradient {
		stops = {{dvui.RED, 0.5}, {dvui.BLUE, 0.5}},
	}
	testing.expect_value(t, dvui.gradient_color(&sharp, {0, 0, 10, 10}, {0, 4.9}), dvui.RED)
	testing.expect_value(t, dvui.gradient_color(&sharp, {0, 0, 10, 10}, {0, 5.1}), dvui.BLUE)
	testing.expect_value(t, dvui.gradient_color(&sharp, {}, {}), dvui.RED)
}

// Textures contain the same colors as gradient_color, except for small differences around the center of an ellipse.
@(test)
test_gradient_texture :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	run_frame(&wt, proc(wt: ^Widget_Test) {
		shapes := [?]dvui.Gradient_Shape {
			dvui.Gradient_Linear{0.5},
			dvui.Gradient_Radial{rotation = 0.3},
			dvui.Gradient_Radial{focus = [2]f32{0.4, 0.3}},
			dvui.Gradient_Scattered{{{dvui.RED, {0, 0.2}}, {dvui.BLUE, {1, 0.5}}, {dvui.LIME, {0.5, 1}}}},
		}
		r := dvui.Rect_Physical{20, 10, 100, 50}
		for shape in shapes {
			g := dvui.Gradient {
				stops = STOPS,
				shape = shape,
			}
			vertices: [25]dvui.Vertex
			for &v, i in vertices do v.pos = {r.x + f32(i % 5) * r.w / 4, r.y + f32(i / 5) * r.h / 4}
			texture, ok := dvui.gradient_apply(&g, {vertices = vertices[:]}, r)
			if !testing.expect(wt.t, ok) do continue
			pixels := wt.backend.textures[texture.handle]
			for v in vertices {
				// Same as linear interpolation of the texture.
				at := v.uv * {f32(texture.width), f32(texture.height)} - 0.5
				mixed: [4]f32
				for i in 0 ..< 4 {
					corner := [2]f32{f32(i % 2), f32(i / 2)}
					weights := 1 - linear_abs(at - floor(at) - corner)
					x := clamp(int(math.floor(at.x) + corner.x), 0, texture.width - 1)
					y := clamp(int(math.floor(at.y) + corner.y), 0, texture.height - 1)
					c := pixels[y * texture.width + x]
					mixed += weights.x * weights.y * [4]f32{f32(c.r), f32(c.g), f32(c.b), f32(c.a)}
				}
				expected := dvui.gradient_color(&g, r, v.pos)
				for i in 0 ..< 4 {
					close := abs(mixed[i] - f32(expected[i])) <= 12
					testing.expectf(wt.t, close, "%v: %v is not %v", shape, mixed, expected)
				}
			}
		}
	})

	floor :: proc(v: [2]f32) -> [2]f32 {return {math.floor(v.x), math.floor(v.y)}}
	linear_abs :: proc(v: [2]f32) -> [2]f32 {return {abs(v.x), abs(v.y)}}
}

@(test)
test_gradient_cache :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if wt.hidden do return
		// Different positions and opacity share the texture.
		g := dvui.Gradient {
			stops = STOPS,
		}
		dvui.rect_fill({0, 0, 10, 10}, {}, &g)
		previous := dvui.alpha(0.5)
		g.shape = dvui.Gradient_Linear{1}
		dvui.rect_fill({20, 0, 30, 10}, {}, &g)
		dvui.alpha_set(previous)
		calls := wt.backend.draw_calls
		testing.expect_value(wt.t, calls[0].texture, calls[1].texture)
		testing.expect_value(wt.t, calls[1].vertices[0].col, dvui.Color_PMA(127))
		dvui.rect_stroke({20, 20, 10, 10}, {}, &g, 1, after = true)
		if wt.count > 0 {
			g.stops = {{dvui.RED, 0}}
			dvui.rect_fill({20, 0, 30, 10}, {}, &g)
		}
	}
	run_frame(&wt, frame)
	testing.expect_value(t, wt.backend.draw_calls[2].texture, wt.backend.draw_calls[0].texture)
	testing.expect_value(t, len(wt.backend.textures), 1)
	wt.count = 1
	run_frame(&wt, frame)
	testing.expect_value(t, len(wt.backend.textures), 2)
	wt.count = 0
	run_frame(&wt, frame)
	run_frame(&wt, frame)
	testing.expect_value(t, len(wt.backend.textures), 1)
	wt.hidden = true
	run_frame(&wt, frame)
	run_frame(&wt, frame)
	testing.expect_value(t, len(wt.backend.textures), 0)

	// A gradient without colors is transparent.
	errors: int
	context.logger = count_errors(&errors)
	run_frame(&wt, proc(wt: ^Widget_Test) {
		g: dvui.Gradient
		dvui.rect_fill({0, 0, 10, 10}, {}, &g)
		testing.expect_value(wt.t, dvui.paint_color(&g), dvui.TRANSPARENT)
	})
	testing.expect_value(t, errors, 1)
}

@(test)
test_gradient_in_options :: proc(t: ^testing.T) {
	theme := dvui.theme_adwaita_light
	a, b: dvui.Gradient
	a.stops = STOPS
	o := dvui.Options {
		theme      = &theme,
		color_fill = &a,
	}
	testing.expect_value(t, dvui.options_paint(o, .Fill), &a)
	testing.expect_value(t, dvui.options_paint(o, .Fill_Hover), &a)
	testing.expect_value(t, dvui.options_color(o, .Fill_Press), dvui.RED)
	testing.expect_value(t, dvui.options_paint(o, .Text), theme.text)
	o.color_fill_hover = &b
	testing.expect_value(t, dvui.options_paint(o, .Fill_Hover), &b)

	testing.expect_value(t, dvui.paint_lerp(&a, &b, 0.4), &a)
	testing.expect_value(t, dvui.paint_lerp(dvui.RED, &b, 0.6), &b)
	testing.expect_value(t, dvui.paint_lerp(dvui.RED, dvui.BLUE, 0.4), dvui.color_lerp(dvui.RED, dvui.BLUE, 0.4))
}

@(test)
test_gradient_text :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	run_frame(&wt, proc(wt: ^Widget_Test) {
		g := dvui.Gradient {
			stops = {{dvui.RED, 0}, {dvui.BLUE, 1}},
		}
		dvui.label("MM\nMM", opts = {color_text = &g, padding = dvui.Rect{}})
		// The gradient covers both lines.
		calls := wt.backend.draw_calls
		first, second := calls[0].vertices[0].col, calls[1].vertices[2].col
		testing.expect(wt.t, first.r > 200 && first.b < 60)
		testing.expect(wt.t, second.b > 200 && second.r < 60)
		testing.expect(wt.t, g.anchor == nil)
	})
}
