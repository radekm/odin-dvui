package dvui

import "base:runtime"
import "core:fmt"
import "core:math"
import "core:strings"

Plot_Init :: struct {
	title:        string,
	x, y:         Plot_Axis,
	legend:       Plot_Legend, // Names of lines and bars which have some.
	hover:        bool, // Show values of the point or bar under the mouse.
	border:       f32, // Thickness of the line around the data.
	border_color: Maybe(Color), // Also of ticks. Nil means the color of the text.
}

Plot_Axis :: struct {
	name:              string,
	// Nil means the range of the data. When min is larger than max, the axis goes in the opposite direction.
	min, max:          Maybe(f64),
	logarithmic:       bool, // Zero and negative numbers have no place on the axis.
	log_base:          f64, // Zero means 10.
	no_ticks:          bool, // Without ticks, numbers and gridlines.
	ticks:             []f64, // Their values. Nil means round numbers.
	tick_count:        int, // Approximately. Not used when values are given. Zero means 5.
	tick_sides:        Plot_Tick_Sides,
	subticks:          bool, // Smaller ticks without numbers. Not used when values are given.
	gridlines:         bool,
	subtick_gridlines: bool, // Need subticks.
	gridline_color:    Maybe(Color), // Lines of subticks are more transparent.
	// Makes texts for ticks and hover. They must stay valid until the end of the frame, so use the allocator.
	format:            proc(value: f64, allocator: runtime.Allocator) -> string,
}

Plot_Tick_Sides :: enum {
	Both,
	Near, // Next to numbers.
	Far,
	None, // Only numbers and gridlines.
}

Plot_Legend :: enum {
	None,
	Right,
	Below,
}

Plot_Widget :: struct {
	using wd: Widget_Data,
	init:     Plot_Init,
	series:   [dynamic]Plot_Series,
	points:   [dynamic][2]f64, // Of all lines.
	bars:     [dynamic]Plot_Bar, // The same for bars.
}

@(private)
Plot_Series :: struct {
	name:         string,
	color:        Color,
	bars:         bool,
	thickness:    f32,
	first, count: int, // In points or bars.
}

@(private)
Plot_Bar :: struct {
	x, y, w, h: f64,
	color:      Maybe(Color),
}

@(private)
Plot_Range :: struct {
	lo, hi: f64, // At the beginning and end of the axis. Exponents when the axis is logarithmic.
	base:   f64, // Zero when the axis is linear.
}

@(private)
Plot_Tick :: struct {
	value: f64,
	text:  string,
	size:  Size,
	sub:   bool,
}

// Colors which are far from each other also for color blind people. The order matters.
@(private = "file")
colors_light := [?]Color {
	{0x25, 0x7d, 0xe0, 0xff},
	{0xf4, 0x72, 0x30, 0xff},
	{0x00, 0xb8, 0x94, 0xff},
	{0xf2, 0xa6, 0x00, 0xff},
	{0xee, 0x7f, 0xac, 0xff},
	{0x00, 0x8a, 0x17, 0xff},
	{0x6a, 0x4c, 0xe2, 0xff},
	{0xec, 0x46, 0x47, 0xff},
}

@(private = "file")
colors_dark := [?]Color {
	{0x33, 0x8c, 0xed, 0xff},
	{0xe7, 0x66, 0x24, 0xff},
	{0x00, 0xa8, 0x88, 0xff},
	{0xd2, 0x8e, 0x05, 0xff},
	{0xe2, 0x4d, 0x8b, 0xff},
	{0x0a, 0xac, 0x23, 0xff},
	{0x98, 0x87, 0xef, 0xff},
	{0xeb, 0x62, 0x63, 0xff},
}

@(private)
plot_procs := Widget_Procs {
	rect_for = proc(widget: ^Widget_Data, _: Id, min_size: Size, _: Expand, _: Gravity) -> Rect {
		parents_error(widget, "Plot cannot contain widgets. Parents:")
		return {0, 0, min_size.w, min_size.h}
	},
	min_size_for_child = proc(_: ^Widget_Data, _: Size) {},
}

// Shows data as lines and bars:
//
//     if dvui.plot({title = "Temperature", x = {name = "Hour"}, legend = .Below}, {expand = .Both}) {
//         dvui.plot_line("Prague")
//         for value, hour in prague do dvui.plot_point(f64(hour), value)
//         dvui.plot_line("Brno")
//         dvui.plot_points(hours, brno)
//     }
//
// - The range of an axis without min or max always corresponds to the current data.
// - The minimal size is only enough for texts, so set min_size_content or expand.
// - It cannot contain other widgets.
@(require_results)
@(deferred_in = plot_end_of_block)
plot :: proc(init: Plot_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = plot_begin(init, opts, loc)
	return true
}

@(private)
plot_end_of_block :: proc(_: Plot_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&plot_procs, loc); wd != nil do plot_end(container_of(wd, Plot_Widget, "wd"))
}

// Like plot, but it must be ended by plot_end.
@(require_results)
plot_begin :: proc(init: Plot_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Plot_Widget {
	defaults := Options {
		name       = "Plot",
		padding    = rect_all(6),
		background = true,
		style      = .Content,
	}
	p := new(Plot_Widget, frame_allocator())
	p.wd = widget_init(options_override(defaults, opts), &plot_procs, loc)
	p.init = init
	p.series.allocator = frame_allocator()
	p.points.allocator = frame_allocator()
	p.bars.allocator = frame_allocator()
	widget_register(p)
	widget_draw_background(p)
	parent_set(p)
	return p
}

// Starts a new line in plot. Following calls of plot_point and plot_points add points to it. Without a color each line
// and each group of bars gets a different one. There are 8 of them.
plot_line :: proc(name := "", color: Maybe(Color) = nil, thickness: f32 = 1) {
	if p := plot_around(); p != nil do plot_series_add(p, {name = name, thickness = thickness}, color)
}

// Starts a new group of bars in plot. Following calls of plot_bar add bars to it. See plot_line for the color.
plot_bars :: proc(name := "", color: Maybe(Color) = nil) {
	if p := plot_around(); p != nil do plot_series_add(p, {name = name, bars = true}, color)
}

// Adds a point to the last line. The line is interrupted where a coordinate is NaN, infinite or cannot be on a
// logarithmic axis.
plot_point :: proc(x, y: f64) {
	p := plot_around()
	if p == nil do return
	if len(p.series) == 0 || p.series[len(p.series) - 1].bars do plot_series_add(p, {thickness = 1}, nil)
	append(&p.points, [2]f64{x, y})
	p.series[len(p.series) - 1].count += 1
}

// Like plot_point, but adds more points. Both slices must have the same length.
plot_points :: proc(xs: []$X, ys: []$Y) {
	if len(xs) != len(ys) do parents_error(parent_get(), "Slices for plot_points have different lengths. Parents:")
	for i in 0 ..< min(len(xs), len(ys)) do plot_point(f64(xs[i]), f64(ys[i]))
}

// Adds a bar to the last group of bars. One corner is at x, y and the opposite one at x + w, y + h. The size can be
// negative. Nil means the color of the group.
plot_bar :: proc(x, y, w, h: f64, color: Maybe(Color) = nil) {
	p := plot_around()
	if p == nil do return
	if len(p.series) == 0 || !p.series[len(p.series) - 1].bars do plot_series_add(p, {bars = true}, nil)
	append(&p.bars, Plot_Bar{x, y, w, h, color})
	p.series[len(p.series) - 1].count += 1
}

plot_end :: proc(p: ^Plot_Widget) {
	theme := options_theme(p.options)
	text_color, fill := options_color(p.options, .Text), options_color(p.options, .Fill)
	font, tick_font := options_font(p.options), options_font(p.options)
	tick_font.size = max(1, tick_font.size - 3)
	axes := [2]Plot_Axis{p.init.x, p.init.y}

	// Find ranges. Zero is x and one is y.
	ranges: [2]Plot_Range
	for axis, a in axes do if axis.logarithmic do ranges[a].base = axis.log_base if axis.log_base > 1 else 10
	for axis, a in axes {
		r := &ranges[a]
		data := [2]f64{math.INF_F64, math.NEG_INF_F64}
		include :: proc(data: ^[2]f64, r: Plot_Range, value: f64) {
			if number := plot_axis_number(r, value); plot_finite(number) {
				data^ = {min(data[0], number), max(data[1], number)}
			}
		}
		for point in p.points {
			other := 1 - a
			if plot_finite(plot_axis_number(ranges[other], point[other])) do include(&data, r^, point[a])
		}
		for bar in p.bars {
			start, size := bar.y, bar.h
			if a == 0 do start, size = bar.x, bar.w
			include(&data, r^, start)
			include(&data, r^, start + size)
		}
		if data[0] > data[1] do data = {0, 1 if axis.logarithmic else 10}

		lo, has_lo := axis.min.?
		hi, has_hi := axis.max.?
		lo, hi = plot_axis_number(r^, lo), plot_axis_number(r^, hi)
		has_lo &&= plot_finite(lo)
		has_hi &&= plot_finite(hi)
		if !has_lo do lo = data[0]
		if !has_hi do hi = data[1]
		if lo == hi || (lo > hi && !(has_lo && has_hi)) {
			// All values are the same or all of them are outside.
			widening := max(1, abs(lo) * 1e-6, abs(hi) * 1e-6)
			switch {
			case has_lo && !has_hi:
				hi = lo + widening
			case has_hi && !has_lo:
				lo = hi - widening
			case:
				lo, hi = lo - widening, hi + widening
			}
		}
		r.lo, r.hi = lo, hi
	}

	ticks: [2][]Plot_Tick
	for axis, a in axes {
		if axis.no_ticks do continue
		ticks[a] = plot_ticks(axis, ranges[a])
		for &tick in ticks[a] do if !tick.sub do tick.size = font_text_size(tick_font, tick.text)
	}

	// Find space around data. Everything is in logical units.
	GAP :: 6
	TEXT_GAP :: 2 // Between ticks and their numbers.
	SWATCH :: 16 // Width of marks in the legend.
	area_min := Size{20, 20}
	around: Rect
	title_font := theme.font_title
	title_size, x_name_size, y_name_size: Size
	numbers_width, numbers_height: f32 // For the y and x axis.
	if p.init.title != "" {
		title_size = font_text_size(title_font, p.init.title)
		around.y = title_size.h + GAP
		area_min.w = max(area_min.w, title_size.w)
	}
	for tick in ticks[0] {
		numbers_height = max(numbers_height, tick.size.h + TEXT_GAP)
		around.x, around.w = max(around.x, tick.size.w / 2), max(around.w, tick.size.w / 2)
	}
	for tick in ticks[1] {
		numbers_width = max(numbers_width, tick.size.w + TEXT_GAP)
		around.y, around.h = max(around.y, tick.size.h / 2), max(around.h, tick.size.h / 2)
	}
	beside, below := numbers_width, numbers_height
	if axes[0].name != "" {
		x_name_size = font_text_size(font, axes[0].name)
		below += x_name_size.h + GAP
		area_min.w = max(area_min.w, x_name_size.w)
	}
	if axes[1].name != "" {
		y_name_size = font_text_size(font, axes[1].name)
		beside += y_name_size.h + GAP
		area_min.h = max(area_min.h, y_name_size.w)
	}
	around.x, around.h = max(around.x, beside), max(around.h, below)

	content := widget_rect_scale(p, .Content)
	s := content.s
	legend_size: Size
	legend := make([dynamic]Rect, 0, len(p.series), frame_allocator()) // Relative to the legend.
	if p.init.legend != .None && s > 0 {
		row_start, row_width: f32
		row_first := 0
		for series in p.series {
			if series.name == "" {
				append(&legend, Rect{})
				continue
			}
			size := font_text_size(font, series.name)
			size.w += SWATCH + GAP
			start := row_width + 2 * GAP if row_width > 0 else 0
			if row_width > 0 && (p.init.legend == .Right || start + size.w > content.r.w / s + 0.001) {
				start = 0
				row_start = legend_size.h
			}
			append(&legend, Rect{start, row_start, size.w, size.h})
			row_width = start + size.w
			legend_size = size_max(legend_size, {row_width, row_start + size.h})
			area_min.w = max(area_min.w, size.w if p.init.legend == .Below else 0)
		}
		if p.init.legend == .Below {
			// Rows are in the middle.
			for i in 0 ..< len(legend) {
				if i + 1 < len(legend) && legend[i + 1].y == legend[row_first].y do continue
				row_end: f32
				for r in legend[row_first:i + 1] do row_end = max(row_end, r.x + r.w)
				for &r in legend[row_first:i + 1] do r.x += (content.r.w / s - row_end) / 2
				row_first = i + 1
			}
			if legend_size.h > 0 do around.h += legend_size.h + GAP
		} else if legend_size.w > 0 {
			around.w += legend_size.w + 2 * GAP
			area_min.h = max(area_min.h, legend_size.h)
		}
	}
	min_size := Size{area_min.w + around.x + around.w, area_min.h + around.y + around.h}
	p.min_size = size_max(p.min_size, options_pad_size(p.options, min_size))

	defer {
		widget_finish(p)
		parent_reset(p)
	}
	if s <= 0 || !widget_visible(p) do return
	previous_clip := clip(widget_rect_scale(p, .Background).r)
	defer clip_set(previous_clip)

	// Whole pixels make lines sharp.
	area := rect_inset(content.r, rect_scale(around, s, Rect_Physical))
	area_end := Point_Physical{math.round(area.x + area.w), math.round(area.y + area.h)}
	area.x, area.y = math.round(area.x), math.round(area.y)
	area.w, area.h = area_end.x - area.x, area_end.y - area.y

	draw_text :: proc(font: Font, text: string, pos: Point_Physical, size: Size, s: f32, color: Color) {
		render_text(font, text, {rect_from_point_size(pos, size_scale(size, s, Size_Physical)), s}, color)
	}
	if title_size != {} {
		x := max(content.r.x, area.x + (area.w - title_size.w * s) / 2)
		draw_text(title_font, p.init.title, {x, content.r.y}, title_size, s, text_color)
	}
	if x_name_size != {} {
		pos := Point_Physical{area.x + (area.w - x_name_size.w * s) / 2, area_end.y + (numbers_height + GAP) * s}
		draw_text(font, axes[0].name, pos, x_name_size, s, text_color)
	}
	if y_name_size != {} {
		// The text goes to the top.
		x := area.x - (numbers_width + GAP + y_name_size.h) * s
		center := area.y + area.h / 2
		r := Rect_Physical{x, center - y_name_size.w * s / 2, y_name_size.h * s, y_name_size.w * s}
		render_text(font, axes[1].name, {r, s}, text_color, rect_bottom_left(r), rotation = 1.5 * math.PI)
	}
	for r, i in legend {
		if r.w == 0 do continue
		series := p.series[i]
		start := Point_Physical{content.r.x, content.r.y + content.r.h - legend_size.h * s}
		if p.init.legend == .Right do start = {content.r.x + content.r.w - legend_size.w * s, area.y}
		start += {r.x, r.y} * s
		height := max(2, series.thickness) if !series.bars else r.h * 0.6
		mark := Rect_Physical{start.x, start.y + (r.h - height) * s / 2, SWATCH * s, height * s}
		rect_fill(mark, {}, series.color)
		text_size := Size{r.w - SWATCH - GAP, r.h}
		draw_text(font, series.name, start + {(SWATCH + GAP) * s, 0}, text_size, s, text_color)
	}
	if rect_empty(area) do return

	line_width := max(1, math.round(s))
	border_color := p.init.border_color.? or_else text_color
	for subs in ([?]bool{true, false}) do for axis, a in axes {
		if subs ? !axis.subtick_gridlines : !axis.gridlines do continue
		color := axis.gridline_color.? or_else color_lerp(fill, text_color, 0.25)
		if subs do color = color_opacity(color, 0.5)
		for tick in ticks[a] {
			if tick.sub != subs do continue
			line := area
			f := f32(plot_fraction(ranges[a], tick.value))
			if a == 0 {
				line.x, line.w = math.round(area.x + f * area.w - line_width / 2), line_width
			} else {
				line.y, line.h = math.round(area_end.y - f * area.h - line_width / 2), line_width
			}
			rect_fill(line, {}, color)
		}
	}
	for axis, a in axes {
		last_center: Maybe(f32)
		last_size: f32
		for tick in ticks[a] {
			length := math.round((3 if tick.sub else 5) * s)
			f := f32(plot_fraction(ranges[a], tick.value))
			near, far: Rect_Physical
			center: f32
			if a == 0 {
				center = area.x + f * area.w
				near = {math.round(center - line_width / 2), area_end.y - length, line_width, length}
				far = near
				far.y = area.y
			} else {
				center = area_end.y - f * area.h
				near = {area.x, math.round(center - line_width / 2), length, line_width}
				far = near
				far.x = area_end.x - length
			}
			if axis.tick_sides == .Both || axis.tick_sides == .Near do rect_fill(near, {}, border_color)
			if axis.tick_sides == .Both || axis.tick_sides == .Far do rect_fill(far, {}, border_color)

			// Numbers do not overlap.
			if tick.sub || tick.text == "" do continue
			size := (tick.size.w + 2 * TEXT_GAP if a == 0 else tick.size.h) * s
			if last, ok := last_center.?; ok && abs(center - last) < (size + last_size) / 2 do continue
			last_center, last_size = center, size
			pos := Point_Physical{center - tick.size.w * s / 2, area_end.y + TEXT_GAP * s}
			if a == 1 do pos = {area.x - (tick.size.w + TEXT_GAP) * s, center - tick.size.h * s / 2}
			draw_text(tick_font, tick.text, pos, tick.size, s, text_color)
		}
	}
	if p.init.border > 0 do rect_stroke(area, {}, border_color, p.init.border * s)

	mouse: Maybe(Point_Physical)
	if p.init.hover do for &e in events() {
		ev := e.kind.(Mouse_Event) or_continue
		if ev.action == .Position && event_match(&e, p.id, area) do mouse = ev.pos
	}
	MAX_DISTANCE :: 10
	closest := f64(MAX_DISTANCE * s) * f64(MAX_DISTANCE * s)
	hover_series := -1
	hover_point: [2]f64
	hover_pos: Point_Physical
	hover_bar: Maybe(Plot_Bar)

	for series, series_index in p.series {
		if series.bars {
			for bar in p.bars[series.first:][:series.count] {
				start := [2]f64{plot_fraction(ranges[0], bar.x), plot_fraction(ranges[1], bar.y)}
				end := [2]f64{plot_fraction(ranges[0], bar.x + bar.w), plot_fraction(ranges[1], bar.y + bar.h)}
				if math.is_nan(start.x + end.x) || math.is_nan(start.y + end.y) do continue
				x0, x1 := clamp(min(start.x, end.x), 0, 1), clamp(max(start.x, end.x), 0, 1)
				y0, y1 := clamp(min(start.y, end.y), 0, 1), clamp(max(start.y, end.y), 0, 1)
				if x0 == x1 || y0 == y1 do continue
				// Bars which touch must not have gaps between them.
				left, right := math.round(f32(x0) * area.w), math.round(f32(x1) * area.w)
				top, bottom := math.round(f32(1 - y1) * area.h), math.round(f32(1 - y0) * area.h)
				r := Rect_Physical{area.x + left, area.y + top, max(1, right - left), bottom - top}
				rect_fill(r, {}, bar.color.? or_else series.color)
				if pos, ok := mouse.?; ok && rect_contains(r, pos) {
					hover_series, hover_bar, hover_pos = series_index, bar, pos
				}
			}
			continue
		}

		thickness := series.thickness * s
		if thickness <= 0 do continue
		// Points far outside would lose precision, so lines are cut a little behind the clipping rect.
		stroke := Plot_Stroke {
			lo = [2]f64{f64(area.x), f64(area.y)} - 2 * f64(thickness) - 2,
			hi = [2]f64{f64(area_end.x), f64(area_end.y)} + 2 * f64(thickness) + 2,
		}
		stroke.paths.allocator = frame_allocator()
		// Following points in the same column of pixels are replaced by at most four of them.
		Column :: struct {
			x:                            f64,
			count:                        int,
			first, lowest, highest, last: [2]f64,
			lowest_index, highest_index:  int,
		}
		column: Column
		column_end :: proc(stroke: ^Plot_Stroke, c: ^Column) {
			if c.count > 0 do plot_stroke_add(stroke, c.first)
			if c.count > 1 {
				early, late := c.lowest, c.highest
				if c.lowest_index > c.highest_index do early, late = late, early
				if c.count > 2 && early != c.first && early != c.last do plot_stroke_add(stroke, early)
				if c.count > 2 && late != c.first && late != c.last do plot_stroke_add(stroke, late)
				plot_stroke_add(stroke, c.last)
			}
			c.count = 0
		}
		for point in p.points[series.first:][:series.count] {
			f := [2]f64{plot_fraction(ranges[0], point.x), plot_fraction(ranges[1], point.y)}
			if !plot_finite(f.x) || !plot_finite(f.y) {
				column_end(&stroke, &column)
				plot_stroke_break(&stroke)
				continue
			}
			// Calculations with larger numbers could overflow.
			for &v in f do v = clamp(v, -1e100, 1e100)
			pos := [2]f64{f64(area.x) + f.x * f64(area.w), f64(area_end.y) - f.y * f64(area.h)}
			if m, ok := mouse.?; ok && f.x >= 0 && f.x <= 1 && f.y >= 0 && f.y <= 1 {
				d := pos - {f64(m.x), f64(m.y)}
				if distance := d.x * d.x + d.y * d.y; distance < closest {
					closest = distance
					hover_series, hover_point, hover_bar = series_index, point, nil
					hover_pos = {f32(pos.x), f32(pos.y)}
				}
			}
			if x := math.floor(pos.x); column.count == 0 || x != column.x {
				column_end(&stroke, &column)
				column = {x = x, first = pos, lowest = pos, highest = pos}
			}
			if pos.y < column.lowest.y do column.lowest, column.lowest_index = pos, column.count
			if pos.y > column.highest.y do column.highest, column.highest_index = pos, column.count
			column.last = pos
			column.count += 1
		}
		column_end(&stroke, &column)
		plot_stroke_break(&stroke)
		// The whole thickness is visible also at the edges.
		data_clip := clip(rect_outset_all(area, thickness / 2))
		path_stroke(stroke.paths[:], series.color, thickness, end_cap = .Round, join = .Bevel)
		clip_set(data_clip)
	}

	if hover_series < 0 do return
	series := p.series[hover_series]
	text := strings.builder_make(frame_allocator())
	if series.name != "" do fmt.sbprintln(&text, series.name)
	value_text :: proc(axis: Plot_Axis, r: Plot_Range, value: f64) -> string {
		return axis.format(value, frame_allocator()) if axis.format != nil else plot_number(r, value)
	}
	if bar, ok := hover_bar.?; ok {
		x, x_end := value_text(axes[0], ranges[0], bar.x), value_text(axes[0], ranges[0], bar.x + bar.w)
		y, y_end := value_text(axes[1], ranges[1], bar.y), value_text(axes[1], ranges[1], bar.y + bar.h)
		fmt.sbprintf(&text, "%s – %s, ", x, x_end)
		if bar.y != 0 do fmt.sbprintf(&text, "%s – ", y)
		strings.write_string(&text, y_end)
	} else {
		x, y := value_text(axes[0], ranges[0], hover_point.x), value_text(axes[1], ranges[1], hover_point.y)
		fmt.sbprintf(&text, "%s, %s", x, y)
		size := max(6, 3 * series.thickness) * s
		dot := Rect_Physical{hover_pos.x - size / 2, hover_pos.y - size / 2, size, size}
		round := corner_rect_to_physical(corner_rect_all(size / 2 / s), s)
		rect_fill(rect_outset_all(dot, s), round, fill, fade = 1)
		rect_fill(dot, round, series.color, fade = 1)
	}
	tip := Options {
		name             = "Plot_Hover",
		theme            = p.options.theme,
		style            = .Content,
		background       = true,
		border           = rect_all(1),
		corners          = CORNER_RECT_DEFAULT,
		padding          = rect_all(6),
		min_size_content = font_text_size(font, strings.to_string(text)),
	}
	above := hover_pos - {0, 8 * s}
	f := floating_widget_begin({from = above, from_gravity = Gravity{0.5, 0}, ignore_mouse = true}, tip)
	label_opts := Options {
		theme   = p.options.theme,
		font    = font,
		padding = Rect{},
	}
	label(strings.to_string(text), {no_ellipsis = true}, label_opts)
	floating_widget_end(f)
}

@(private = "file")
plot_around :: proc() -> ^Plot_Widget {
	wd := parent_get()
	// Widgets which do no layout, for example virtual_parent.
	for wd.procs.rect_for == pass_rect_for do wd = wd.parent
	if wd.procs == &plot_procs do return container_of(wd, Plot_Widget, "wd")
	parents_error(parent_get(), "Lines, points and bars are not directly inside of plot. Parents:")
	return nil
}

@(private = "file")
plot_series_add :: proc(p: ^Plot_Widget, series: Plot_Series, color: Maybe(Color)) {
	series := series
	index := len(p.series) % len(colors_light)
	default := colors_dark[index] if options_theme(p.options).dark else colors_light[index]
	series.color = color.? or_else default
	// It is drawn at the end of the plot.
	series.name = strings.clone(series.name, frame_allocator())
	series.first = len(p.bars) if series.bars else len(p.points)
	append(&p.series, series)
}

@(private = "file")
plot_finite :: proc(v: f64) -> bool {
	return !math.is_nan(v) && !math.is_inf(v)
}

// Exponent when the axis is logarithmic. Numbers which cannot be there are infinitely far before its beginning.
@(private = "file")
plot_axis_number :: proc(r: Plot_Range, value: f64) -> f64 {
	if r.base == 0 || math.is_nan(value) do return value
	return math.ln(value) / math.ln(r.base) if value > 0 else math.NEG_INF_F64
}

// Position on the axis. Zero is its beginning and one its end.
@(private)
plot_fraction :: proc(r: Plot_Range, value: f64) -> f64 {
	return (plot_axis_number(r, value) - r.lo) / (r.hi - r.lo)
}

// Only ticks which are on the axis.
@(private)
plot_ticks :: proc(axis: Plot_Axis, r: Plot_Range) -> []Plot_Tick {
	// Both ends are included even when they are a bit away because of rounding.
	TOLERANCE :: 1e-9
	ticks := make([dynamic]Plot_Tick, frame_allocator())
	add :: proc(
		ticks: ^[dynamic]Plot_Tick,
		axis: Plot_Axis,
		r: Plot_Range,
		value: f64,
		digit: Maybe(int),
		sub := false,
	) {
		f := plot_fraction(r, value)
		if !(f >= -TOLERANCE && f <= 1 + TOLERANCE) do return
		tick := Plot_Tick {
			value = value,
			sub   = sub,
		}
		if !sub {
			tick.text = axis.format(value, frame_allocator()) if axis.format != nil else plot_number(r, value, digit)
		}
		append(ticks, tick)
	}

	if axis.ticks != nil {
		for value in axis.ticks do add(&ticks, axis, r, value, nil)
		return ticks[:]
	}

	count := f64(clamp(axis.tick_count, 1, 1000) if axis.tick_count != 0 else 5)
	lo, hi := min(r.lo, r.hi), max(r.lo, r.hi)
	if r.base != 0 {
		first, last := math.ceil(lo - TOLERANCE), math.floor(hi + TOLERANCE)
		if last > first {
			step := max(1, math.round((last - first) / count))
			// The first exponent can have only subticks.
			for i in -1 ..= int(last - first) {
				exponent := first + f64(i)
				power := math.pow(r.base, exponent)
				is_tick := i >= 0 && i % int(step) == 0
				if is_tick do add(&ticks, axis, r, power, nil)
				if !axis.subticks do continue
				if step > 1 {
					if !is_tick do add(&ticks, axis, r, power, nil, sub = true)
				} else if r.base <= 20 {
					for multiple := 2.0; multiple < r.base; multiple += 1 {
						add(&ticks, axis, r, multiple * power, nil, sub = true)
					}
				}
			}
			return ticks[:]
		}
		// There is at most one power, so use round numbers.
		lo, hi = math.pow(r.base, lo), math.pow(r.base, hi)
	}

	approximate_step := (hi - lo) / count
	if !(approximate_step > 0) || math.is_inf(approximate_step) do return nil
	digit := math.floor(math.log10(approximate_step))
	multiple := 10.0
	switch mantissa := approximate_step / math.pow(10, digit); {
	case mantissa < 1.5:
		multiple = 1
	case mantissa < 3:
		multiple = 2
	case mantissa < 7:
		multiple = 5
	}
	if multiple == 10 do multiple, digit = 1, digit + 1
	// Dividing by a whole number is more precise than multiplying by its inverse.
	up, down := math.pow(10, max(0, digit)), math.pow(10, max(0, -digit))
	step := multiple * up / down
	if !(step > 0) || !plot_finite(lo / step) || !plot_finite(hi / step) do return nil
	first, last := math.ceil(lo / step - TOLERANCE), math.floor(hi / step + TOLERANCE)
	parts := 4 if multiple == 2 else 5
	for i in -1 ..= int(min(last - first, 2000)) {
		index := first + f64(i)
		if i >= 0 do add(&ticks, axis, r, index * multiple * up / down, int(digit))
		if axis.subticks do for part in 1 ..< parts {
			add(&ticks, axis, r, (index + f64(part) / f64(parts)) * multiple * up / down, nil, sub = true)
		}
	}
	return ticks[:]
}

// Digit is the exponent of the last written digit. Without it the precision corresponds to the range and zeros at the
// end are omitted.
@(private)
plot_number :: proc(r: Plot_Range, value: f64, digit: Maybe(int) = nil) -> string {
	if !plot_finite(value) do return fmt.aprint(value, allocator = frame_allocator())
	digits, exact := digit.?
	largest := max(abs(r.lo), abs(r.hi))
	if r.base != 0 && !exact {
		// All parts of the axis have the same relative precision.
		largest = abs(value)
		if value != 0 do digits = int(math.floor(math.log10(largest))) - 3
		if largest < 1e7 do digits = min(digits, 0)
	} else if !exact {
		digits = int(math.floor(math.log10(abs(r.hi - r.lo)))) - 3
	} else if r.base != 0 {
		largest = math.pow(r.base, max(r.lo, r.hi))
	}
	value := value
	// Without this it could be written as a negative zero.
	if abs(value) < 0.5 * math.pow(10, f64(digits)) do value = 0
	scientific := (largest >= 1e7 && digits >= 4) || largest < 1e-4
	if scientific && value == 0 do return "0"
	exponent := 0
	if scientific {
		exponent = int(math.floor(math.log10(abs(value)) + 1e-12))
		value /= math.pow(10, f64(exponent))
		if abs(value) + 0.5 * math.pow(10, f64(digits - exponent)) >= 10 do value, exponent = value / 10, exponent + 1
	}
	text := fmt.aprintf("%.*f", clamp(exponent - digits, 0, 17), value, allocator = frame_allocator())
	if (!exact || scientific) && strings.contains_rune(text, '.') {
		text = strings.trim_right(strings.trim_right(text, "0"), ".")
	}
	return fmt.aprintf("%se%d", text, exponent, allocator = frame_allocator()) if scientific else text
}

@(private = "file")
Plot_Stroke :: struct {
	lo, hi:   [2]f64, // Only what is between them is drawn.
	paths:    [dynamic]Path,
	previous: Maybe([2]f64),
	open:     bool, // The next line continues the last path.
	alone:    bool, // The previous point has no line yet.
}

@(private = "file")
plot_stroke_add :: proc(stroke: ^Plot_Stroke, point: [2]f64) {
	start, ok := stroke.previous.?
	stroke.previous = point
	if !ok {
		stroke.alone = true
		return
	}
	if start == point do return
	stroke.alone = false
	// Which part of the line from a to b is visible. Zero is a and one is b.
	visible_part :: proc(stroke: ^Plot_Stroke, a, b: [2]f64) -> (from, to: f64) {
		from, to = 0, 1
		for axis in 0 ..< 2 {
			d := b[axis] - a[axis]
			if d == 0 {
				if a[axis] < stroke.lo[axis] || a[axis] > stroke.hi[axis] do return 1, 0
				continue
			}
			t0, t1 := (stroke.lo[axis] - a[axis]) / d, (stroke.hi[axis] - a[axis]) / d
			from, to = max(from, min(t0, t1)), min(to, max(t0, t1))
		}
		return
	}
	from, to := visible_part(stroke, start, point)
	if from > to {
		stroke.open = false
		return
	}
	// Each end is calculated from the opposite one, so it is precise also when the original end is very far.
	_, back := visible_part(stroke, point, start)
	d := point - start
	visible_start, visible_end := point - d * back if from > 0 else start, start + d * to if to < 1 else point
	for axis in 0 ..< 2 {
		visible_start[axis] = clamp(visible_start[axis], stroke.lo[axis], stroke.hi[axis])
		visible_end[axis] = clamp(visible_end[axis], stroke.lo[axis], stroke.hi[axis])
	}
	if from > 0 || !stroke.open {
		append(&stroke.paths, Path{})
		path_add_point(&stroke.paths[len(stroke.paths) - 1], {f32(visible_start.x), f32(visible_start.y)})
	}
	path_add_point(&stroke.paths[len(stroke.paths) - 1], {f32(visible_end.x), f32(visible_end.y)})
	stroke.open = to == 1
}

@(private = "file")
plot_stroke_break :: proc(stroke: ^Plot_Stroke) {
	if point, ok := stroke.previous.?; ok && stroke.alone {
		inside := point.x >= stroke.lo.x && point.x <= stroke.hi.x && point.y >= stroke.lo.y && point.y <= stroke.hi.y
		if inside {
			append(&stroke.paths, Path{})
			path_add_point(&stroke.paths[len(stroke.paths) - 1], {f32(point.x), f32(point.y)})
		}
	}
	stroke.previous, stroke.open, stroke.alone = nil, false, false
}
