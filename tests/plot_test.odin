package tests

import "../dvui"
import "base:runtime"
import "core:fmt"
import "core:math"
import "core:math/rand"
import "core:reflect"
import "core:slice"
import "core:strings"
import "core:testing"

@(private = "file")
LINE :: dvui.Color{1, 2, 3, 255}

@(private = "file")
BAR :: dvui.Color{4, 5, 6, 255}

@(private = "file")
Plot_Test :: struct {
	using wt: Widget_Test,
	plot:     dvui.Plot_Init,
	name:     string,
	points:   [][2]f64,
	bars:     [][4]f64,
	// From the last frame. The plot is in a subwindow, because its rendering is deferred and can be examined.
	texts:    [dynamic]string,
	places:   [dynamic]dvui.Rect_Physical, // Of texts.
	tip:      string, // Shown for hover.
	vertices: [dynamic]dvui.Vertex,
}

@(private = "file")
plot_frame :: proc(wt: ^Widget_Test) {
	pt := container_of(wt, Plot_Test, "wt")
	clear(&pt.texts)
	clear(&pt.places)
	clear(&pt.vertices)
	pt.tip = ""
	if dvui.floating_widget({}, {rect = dvui.Rect{0, 0, 200, 100}}) {
		if dvui.plot(pt.plot, {expand = .Both, padding = dvui.Rect{}}) {
			if pt.points != nil do dvui.plot_line(pt.name, LINE, 2)
			for p in pt.points do dvui.plot_point(p.x, p.y)
			if pt.bars != nil do dvui.plot_bars(pt.name, BAR)
			for b in pt.bars do dvui.plot_bar(b.x, b.y, b.z, b.w)
		}
		w := dvui.current_window()
		for s in w.subwindows {
			for command in s.render {
				// Its type is private.
				content := reflect.get_union_variant(command.content)
				if text, ok := reflect.struct_field_value_by_name(content, "text").(string); ok {
					text = strings.clone(text, context.temp_allocator)
					if s == w.current_subwindow {
						append(&pt.texts, text)
						append(&pt.places, reflect.struct_field_value_by_name(content, "rs").(dvui.Rect_Scale).r)
					} else {
						pt.tip = fmt.tprintf("%v|%v", pt.tip, text) if pt.tip != "" else text
					}
				} else if s == w.current_subwindow {
					triangles := reflect.struct_field_value_by_name(content, "triangles").(dvui.Triangles)
					append(&pt.vertices, ..triangles.vertices)
				}
			}
		}
	}
}

@(private = "file")
@(deferred_in = plot_test_end)
plot_test_begin :: proc(pt: ^Plot_Test, t: ^testing.T) {
	widget_test_init(pt, t)
	pt.texts.allocator = context.temp_allocator
	pt.places.allocator = context.temp_allocator
	pt.vertices.allocator = context.temp_allocator
}

@(private = "file")
plot_test_end :: proc(pt: ^Plot_Test, t: ^testing.T) {
	widget_test_end(pt, t, 1)
}

// Vertices with full opacity, so without the fade.
@(private = "file")
bounds :: proc(pt: ^Plot_Test, color: dvui.Color) -> dvui.Rect_Physical {
	lo, hi := dvui.Point_Physical(math.INF_F32), dvui.Point_Physical(math.NEG_INF_F32)
	for v in pt.vertices {
		if v.col != dvui.color_to_pma(color) do continue
		lo = {min(lo.x, v.pos.x), min(lo.y, v.pos.y)}
		hi = {max(hi.x, v.pos.x), max(hi.y, v.pos.y)}
	}
	return dvui.rect_from_points(lo, hi)
}

@(test)
test_plot_ticks :: proc(t: ^testing.T) {
	Case :: struct {
		axis: dvui.Plot_Axis,
		want: string,
	}
	custom := []f64{-1, 0.5, 2.25, 11}
	kilo :: proc(value: f64, allocator: runtime.Allocator) -> string {
		return fmt.aprintf("%vk", value / 1000, allocator = allocator)
	}
	cases := []Case {
		{{min = 0, max = 10}, "0 2 4 6 8 10"},
		{{min = 0, max = 1}, "0.0 0.2 0.4 0.6 0.8 1.0"},
		{{min = -0.03, max = 0.07}, "-0.02 0.00 0.02 0.04 0.06"},
		{{min = 0.3, max = 0.9, tick_count = 6}, "0.3 0.4 0.5 0.6 0.7 0.8 0.9"},
		{{min = 0, max = 9, tick_count = 1}, "0"},
		{{min = 10, max = 0, tick_count = 2}, "0 5 10"},
		{{min = 0, max = 1e9, tick_count = 2}, "0 5e8 1e9"},
		{{min = 0, max = 1.5e8, tick_count = 3}, "0 5e7 1e8 1.5e8"},
		{{min = 0, max = 2e-7, tick_count = 2}, "0 1e-7 2e-7"},
		{{min = 1.7e9, max = 1.7e9 + 100, tick_count = 2}, "1700000000 1700000050 1700000100"},
		{{min = 5, max = 5, tick_count = 2}, "4 5 6"},
		{{min = 0, max = 10, ticks = custom}, "0.5 2.25"},
		{{min = 0, max = 10, ticks = {}, tick_count = 1}, "0 10"},
		{{min = 0, max = 2000, tick_count = 2, format = kilo}, "0k 1k 2k"},
		{{min = 0, max = 10, no_ticks = true}, ""},
		{{min = 1, max = 1000, logarithmic = true}, "1 10 100 1000"},
		{{min = 0.5, max = 200, logarithmic = true, subticks = true}, "1 10 100"},
		{{min = 1e-6, max = 1e8, logarithmic = true, tick_count = 2}, "1e-6 10 1e8"},
		{{min = 2, max = 8, logarithmic = true, tick_count = 3}, "2 4 6 8"},
		{{min = 1, max = 16, logarithmic = true, log_base = 2, tick_count = 4}, "1 2 4 8 16"},
		{{min = 1048576, max = 2097152, logarithmic = true, log_base = 2}, "1048576 2097152"},
		// Such a minimum cannot be used.
		{{min = 0, max = 10, logarithmic = true}, "5 6 7 8 9 10"},
	}
	for c in cases {
		pt: Plot_Test
		plot_test_begin(&pt, t)
		pt.plot = {
			x = c.axis,
			y = {no_ticks = true},
		}
		pt.points = {{5, 0}}
		settle(&pt, plot_frame)
		text := strings.join(pt.texts[:], " ", context.temp_allocator)
		testing.expectf(t, text == c.want, "%v %v: %q instead of %q", c.axis.min, c.axis.max, text, c.want)
	}
}

@(test)
test_plot_range_follows_data :: proc(t: ^testing.T) {
	pt: Plot_Test
	plot_test_begin(&pt, t)
	pt.plot.y.no_ticks = true
	pt.plot.x.tick_count = 2
	expect_ticks :: proc(pt: ^Plot_Test, want: string, loc := #caller_location) {
		settle(pt, plot_frame)
		testing.expect_value(pt.t, strings.join(pt.texts[:], " ", context.temp_allocator), want, loc)
	}
	expect_ticks(&pt, "0 5 10")
	pt.points = {{0, 0}, {4, 1}}
	expect_ticks(&pt, "0 2 4")
	pt.bars = {{4, 0, 6, 1}}
	expect_ticks(&pt, "0 5 10")
	pt.points = {{-10, 0}, {-20, math.nan_f64()}}
	expect_ticks(&pt, "-10 0 10")
	pt.bars = nil
	expect_ticks(&pt, "-11 -10 -9")
	// Everything is before the minimum.
	pt.plot.x.min = 0
	expect_ticks(&pt, "0.0 0.5 1.0")
}

@(test)
test_plot_places :: proc(t: ^testing.T) {
	pt: Plot_Test
	plot_test_begin(&pt, t)
	pt.plot = {
		x = {no_ticks = true, min = 0, max = 10},
		y = {no_ticks = true, min = 0, max = 10},
	}
	pt.bars = {{1, 0, 2, 5}, {3, 8, 1, -2}, {8, 5, 1000, 1000}}
	settle(&pt, plot_frame)
	testing.expect_value(t, bounds(&pt, BAR), dvui.Rect_Physical{20, 0, 180, 100})
	pt.bars = pt.bars[:2]
	settle(&pt, plot_frame)
	testing.expect_value(t, bounds(&pt, BAR), dvui.Rect_Physical{20, 20, 60, 80})
	pt.plot.x.min, pt.plot.x.max = 10, 0
	settle(&pt, plot_frame)
	testing.expect_value(t, bounds(&pt, BAR), dvui.Rect_Physical{120, 20, 60, 80})

	// The beginning of the bar is infinitely far on this axis.
	pt.plot.y = {
		no_ticks    = true,
		logarithmic = true,
		min         = 1,
		max         = 100,
	}
	pt.plot.x.min, pt.plot.x.max = 0, 10
	pt.bars = {{1, 0, 2, 10}}
	settle(&pt, plot_frame)
	testing.expect_value(t, bounds(&pt, BAR), dvui.Rect_Physical{20, 50, 40, 50})

	// Ticks and numbers take space from the data. Bars still start at the axis.
	pt.plot.x.no_ticks = false
	settle(&pt, plot_frame)
	bar := bounds(&pt, BAR)
	testing.expect(t, bar.x > 20 && bar.y + bar.h < 100)
	testing.expect_value(t, pt.places[0].y, bar.y + bar.h + 2)
}

@(test)
test_plot_line_gaps :: proc(t: ^testing.T) {
	pt: Plot_Test
	plot_test_begin(&pt, t)
	pt.plot = {
		x = {no_ticks = true, min = 0, max = 10},
		y = {no_ticks = true, min = 0, max = 10},
	}
	nan := math.nan_f64()
	pt.points = {{0, 5}, {3, 5}, {4, nan}, {5, 5}, {nan, 5}, {7, 5}, {1e30, 5}}
	settle(&pt, plot_frame)
	point_found := false
	for v in pt.vertices {
		if v.col.a == 0 || v.col == dvui.color_to_pma(dvui.options_color({theme = &pt.window.theme}, .Fill)) do continue
		x := v.pos.x
		testing.expectf(t, x < 62 || (x > 98 && x < 102) || x > 138, "Line at %v", x)
		if x > 98 && x < 102 do point_found = true
	}
	testing.expect(t, point_found)

	// A dense line is simplified, but reaches the same extremes.
	points := make([][2]f64, 100_000, context.temp_allocator)
	state := rand.create(1)
	random := runtime.default_random_generator(&state)
	for &p, i in points do p = {f64(i) / 10_000, rand.float64_range(4, 6, random)}
	points[50_123].y = 1
	points[70_321].y = 9
	pt.points = points
	settle(&pt, plot_frame)
	testing.expect(t, len(pt.vertices) < 10_000)
	r := bounds(&pt, LINE)
	testing.expectf(t, abs(r.y - 10) < 1 && abs(r.y + r.h - 90) < 1, "%v", r)
}

@(test)
test_plot_hover :: proc(t: ^testing.T) {
	pt: Plot_Test
	plot_test_begin(&pt, t)
	pt.plot = {
		x = {no_ticks = true, min = 0, max = 10},
		y = {no_ticks = true, min = 0, max = 10},
		hover = true,
	}
	pt.points = {{1, 5}, {1.23456, 5.5}, {9, -1}}
	expect_tip :: proc(pt: ^Plot_Test, mouse: dvui.Point_Physical, want: string, loc := #caller_location) {
		dvui.window_add_mouse_motion(&pt.window, mouse)
		settle(pt, plot_frame)
		testing.expect_value(pt.t, pt.tip, want, loc)
	}
	expect_tip(&pt, {21, 51}, "1, 5")
	expect_tip(&pt, {24, 46}, "1.23, 5.5")
	expect_tip(&pt, {60, 50}, "")
	// This point is outside.
	expect_tip(&pt, {180, 99}, "")
	pt.name = "Name"
	expect_tip(&pt, {21, 51}, "Name|1, 5")
	pt.points = nil
	pt.bars = {{2, 0, 2, 5}, {6, 3, 2, 5}}
	expect_tip(&pt, {50, 60}, "Name|2 – 4, 5")
	expect_tip(&pt, {50, 40}, "")
	expect_tip(&pt, {130, 60}, "Name|6 – 8, 3 – 8")
	pt.plot.hover = false
	expect_tip(&pt, {130, 61}, "")
}

@(test)
test_plot_texts :: proc(t: ^testing.T) {
	pt: Plot_Test
	plot_test_begin(&pt, t)
	pt.plot = {
		title = "Title",
		x = {name = "X", no_ticks = true},
		y = {name = "Y", no_ticks = true},
		legend = .Below,
	}
	pt.name = "Line"
	pt.points = {{0, 0}, {1, 1}}
	settle(&pt, plot_frame)
	testing.expect_value(t, strings.join(pt.texts[:], " ", context.temp_allocator), "Title X Y Line")
	line := bounds(&pt, LINE) // Contains also the mark in the legend.
	title, x, y, name := pt.places[0], pt.places[1], pt.places[2], pt.places[3]
	testing.expect(t, title.y == 0 && title.y + title.h < line.y)
	testing.expect(t, x.y + x.h < name.y && name.y + name.h <= 100.01)
	testing.expect(t, y.x >= 0 && y.x + y.w < line.x)

	pt.plot.legend = .Right
	settle(&pt, plot_frame)
	testing.expect(t, pt.places[3].x > 150 && pt.places[3].y < 50)
	pt.plot.legend = .None
	settle(&pt, plot_frame)
	testing.expect_value(t, len(pt.texts), 3)
}

// Names exist only during the call which starts the line.
@(test)
test_plot_local_names :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.plot({legend = .Right}, {expand = .Both}) {
			buf: [16]u8
			dvui.plot_line(fmt.bprint(buf[:], "Prague"))
			dvui.plot_bars(fmt.bprint(buf[:], "Brno"))
			if wt.hidden do for &b in buf do b = ' '
		}
		wt.count = 0
		for call in wt.backend.draw_calls do wt.count += len(call.vertices)
	}
	settle(&wt, frame)
	expected := wt.count
	// Spaces instead of the names would not be drawn.
	wt.hidden = true
	_ = run_frame(&wt, frame)
	testing.expect_value(t, wt.count, expected)
}

@(test)
test_plot_errors :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	context.logger = count_errors(&wt.count)
	run_frame(&wt, proc(wt: ^Widget_Test) {
		dvui.plot_line()
	})
	testing.expect(t, wt.count > 0)
	wt.count = 0
	run_frame(&wt, proc(wt: ^Widget_Test) {
		if dvui.plot() do dvui.spacer()
	})
	testing.expect(t, wt.count > 0)
	wt.count = 0
	run_frame(&wt, proc(wt: ^Widget_Test) {
		if dvui.plot() do dvui.plot_points([]int{1, 2}, []f32{1})
	})
	testing.expect(t, wt.count > 0)
}

// Any numbers make only triangles which are inside of the widget.
@(test)
test_plot_random :: proc(t: ^testing.T) {
	state := rand.create(1)
	context.random_generator = runtime.default_random_generator(&state)
	number :: proc() -> f64 {
		special := [?]f64{0, 1, -1, math.nan_f64(), math.INF_F64, math.NEG_INF_F64, max(f64), min(f64), 5e-324, 1e-300}
		switch rand.int_max(10) {
		case 0:
			return rand.choice(special[:])
		case 1:
			return math.pow(10, rand.float64_range(-300, 300))
		case 2:
			return 1e15 + f64(rand.int_max(3))
		case:
			return rand.float64_range(-10, 10)
		}
	}
	axis :: proc() -> (a: dvui.Plot_Axis) {
		if rand.int_max(3) == 0 do a.min = number()
		if rand.int_max(3) == 0 do a.max = number()
		a.logarithmic = rand.int_max(2) == 0
		if rand.int_max(4) == 0 do a.log_base = number()
		if rand.int_max(4) == 0 do a.tick_count = rand.int_max(200) - 50
		a.subticks = rand.int_max(2) == 0
		a.gridlines = true
		a.subtick_gridlines = true
		return
	}
	pt: Plot_Test
	plot_test_begin(&pt, t)
	ROUNDS :: #config(PLOT_ROUNDS, 300)
	for round in 0 ..< ROUNDS {
		// Other memory is not kept between rounds.
		points: [30][2]f64
		bars: [5][4]f64
		for &p in points do p = {number(), number()}
		for &b in bars do b = {number(), number(), number(), number()}
		pt.points, pt.bars = points[:rand.int_max(31)], bars[:rand.int_max(6)]
		pt.plot = {
			x = axis(),
			y = axis(),
			hover = true,
			legend = rand.choice_enum(dvui.Plot_Legend),
		}
		pt.name = "Name" if rand.int_max(2) == 0 else ""
		mouse := dvui.Point_Physical{rand.float32_range(0, 200), rand.float32_range(0, 100)}
		dvui.window_add_mouse_motion(&pt.window, mouse)
		for _ in 0 ..< 3 do run_frame(&pt, plot_frame)
		inside := slice.all_of_proc(pt.vertices[:], proc(v: dvui.Vertex) -> bool {
			return v.pos.x > -20 && v.pos.x < 220 && v.pos.y > -20 && v.pos.y < 120
		})
		testing.expectf(t, inside, "Round %v: %v", round, pt.plot)
	}
}
