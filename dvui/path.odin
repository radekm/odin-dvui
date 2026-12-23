package dvui

import "core:math"
import "core:mem/virtual"

// Shape made of lines, arcs and Bézier curves.
//
// Build it with path_add procedures. Segments use the allocator of the array. When it is not set,
// they use frame_allocator and the path is valid only until the end of the frame.
Path :: struct {
	start:    Maybe(Point_Physical),
	segments: [dynamic]Path_Segment,
}

// Starts where the previous segment ends.
Path_Segment :: union {
	Path_Line,
	Path_Arc,
	Path_Quadratic,
	Path_Cubic,
	Path_Elliptical_Arc,
}

Path_Line :: struct {
	end: Point_Physical,
}

// Line to the beginning of the arc and then the arc.
//
// Angles are in radians and go clockwise from the positive x axis. The arc goes counterclockwise,
// so end_angle must not be greater than start_angle.
Path_Arc :: struct {
	center:                 Point_Physical,
	radius:                 f32,
	start_angle, end_angle: f32,
}

// Quadratic Bézier curve.
Path_Quadratic :: struct {
	control, end: Point_Physical,
}

// Cubic Bézier curve.
Path_Cubic :: struct {
	control_0, control_1, end: Point_Physical,
}

// Part of an ellipse which goes through the start and end. It has the same meaning as in SVG. Most positions of the start
// and end allow four such arcs.
Path_Elliptical_Arc :: struct {
	radius:    [2]f32, // Along the x and y axis before the rotation. It grows when the ellipse would be too small.
	rotation:  f32, // Of the ellipse, clockwise in radians.
	large_arc: bool, // Use an arc longer than half of the ellipse.
	clockwise: bool,
	end:       Point_Physical,
}

// How two segments of a stroke meet.
Path_Join :: enum {
	Miter, // Sharp corner. Becomes Bevel when the corner would be too long.
	Round,
	Bevel, // Corner is cut off.
}

// Ends of a stroke.
Path_End_Cap :: enum {
	None,
	Square, // Extends the end by half of the thickness.
	Round,
}

// Which parts of a shape are filled when its paths cross or are inside each other.
//
// Imagine a line from the part to infinity. Each path which crosses it adds 1 or -1 according to its direction.
Path_Fill_Rule :: enum {
	Nonzero, // Parts where the sum is not zero. A hole must go in the opposite direction than the path around it.
	Even_Odd, // Parts where the number of crossings is odd. Every path inside another one is a hole.
}

// The first point is the start of the path. Others add a line.
path_add_point :: proc(path: ^Path, p: Point_Physical) {
	if path.start == nil {
		path.start = p
	} else {
		path_add_segment(path, Path_Line{p})
	}
}

// Adds a line to the beginning of the arc and then the arc. See Path_Arc for the meaning of angles.
path_add_arc :: proc(path: ^Path, center: Point_Physical, radius, start_angle, end_angle: f32) {
	if radius <= 0 {
		path_add_point(path, center)
		return
	}
	if path.start == nil do path.start = arc_point(center, radius, start_angle)
	path_add_segment(path, Path_Arc{center, radius, start_angle, end_angle})
}

// Adds a line to p0 and then a quadratic Bézier curve to p1.
path_add_quadratic :: proc(path: ^Path, p0, control, p1: Point_Physical) {
	path_add_point(path, p0)
	path_add_segment(path, Path_Quadratic{control, p1})
}

// Adds a line to p0 and then a cubic Bézier curve to p1.
path_add_cubic :: proc(path: ^Path, p0, control_0, control_1, p1: Point_Physical) {
	path_add_point(path, p0)
	path_add_segment(path, Path_Cubic{control_0, control_1, p1})
}

// Adds a line to p0 and then a part of an ellipse to p1. See Path_Elliptical_Arc for the meaning of other parameters.
path_add_elliptical_arc :: proc(
	path: ^Path,
	p0: Point_Physical,
	radius: [2]f32,
	p1: Point_Physical,
	rotation: f32 = 0,
	large_arc := false,
	clockwise := false,
) {
	path_add_point(path, p0)
	path_add_segment(path, Path_Elliptical_Arc{radius, rotation, large_arc, clockwise, p1})
}

// Goes counterclockwise from the top left corner to the top right corner. Does not add the closing line.
path_add_rect :: proc(path: ^Path, r: Rect_Physical, corners := Corner_Rect_Physical{}) {
	Corner_Info :: struct {
		corner:      Corner_Physical,
		position:    Point_Physical,
		inside:      Point_Physical, // Signs of the direction inside the rect.
		to_next:     Point_Physical, // Direction to the next corner.
		start_angle: f32,
	}
	infos := [4]Corner_Info {
		{corners.tl, rect_top_left(r), {1, 1}, {0, 1}, math.PI * 1.5},
		{corners.bl, rect_bottom_left(r), {1, -1}, {1, 0}, math.PI},
		{corners.br, rect_bottom_right(r), {-1, -1}, {0, -1}, math.PI * 0.5},
		{corners.tr, rect_top_right(r), {-1, 1}, {-1, 0}, math.PI * 2},
	}
	max_size := Size_Physical{r.w / 2, r.h / 2}
	for info, i in infos {
		offset := corner_rendering_offset(info.corner, max_size) * info.inside
		switch info.corner.style {
		case .Theme, .Square:
			path_add_point(path, info.position)
		case .Round:
			path_add_arc(
				path,
				info.position + offset,
				abs(offset.x),
				info.start_angle,
				info.start_angle - math.PI * 0.5,
			)
		case .Nudge:
			path_add_point(path, info.position + offset)
		case .Chamfer, .Angular:
			next := infos[(i + 1) % 4]
			next_offset := corner_rendering_offset(next.corner, max_size) * next.inside
			along_next := offset * info.to_next * info.to_next
			path_add_point(path, info.position + offset - along_next)
			// Skip the second point when it is the same as the first point of the next corner.
			distance := (next.position + next_offset - info.position - offset) * info.to_next
			if offset != {} && distance.x + distance.y > 0 do path_add_point(path, info.position + along_next)
		}
	}
}

// Fills a convex shape. The result for other shapes is wrong, use path_fill for them.
//
// Edges gradually become transparent over fade pixels. Up to 1 the fade is centered on the edge.
// Above 1 it starts half a pixel inside and the rest is outside. Zero means hard edges.
path_fill_convex :: proc(path: Path, color: Paint, fade: f32 = 0) {
	w := current_window()
	if rect_empty(w.clip_rect) do return
	temp := virtual.arena_temp_begin(&w.arena)
	defer virtual.arena_temp_end(temp)
	triangles := path_fill_convex_triangles(path, paint_vertex_color(color), fade, frame_allocator())
	render_painted_triangles(triangles, color)
}

// Fills one shape made of any closed paths. They can be concave and cross each other or themselves. See Path_Fill_Rule
// for holes.
//
// Fade works like in path_fill_convex, but the maximum is 1. When the shape is not convex, everything between 0 and 1
// is the same as 1. This procedure is slower than path_fill_convex.
path_fill :: proc(paths: []Path, color: Paint, rule := Path_Fill_Rule.Nonzero, fade: f32 = 0) {
	w := current_window()
	if rect_empty(w.clip_rect) do return
	temp := virtual.arena_temp_begin(&w.arena)
	defer virtual.arena_temp_end(temp)
	triangles := path_fill_triangles(paths, paint_vertex_color(color), rule, fade, frame_allocator())
	render_painted_triangles(triangles, color)
}

// Draws lines along paths. With closed each path also continues from its end to its start.
//
// A path with a single point is a disc for .Round and a square for .Square. It is not drawn for .None,
// but when all paths are single points, .None is the same as .Round.
//
// See path_fill_convex for the meaning of fade. With after the stroke is drawn at the end of the frame
// over everything else in the subwindow, or over everything in the texture when rendering into it ends. Where
// a translucent stroke crosses itself or another path, its color is applied only once unless fade is greater than 1.
path_stroke :: proc(
	paths: []Path,
	color: Paint,
	thickness: f32,
	closed := false,
	end_cap := Path_End_Cap.None,
	join := Path_Join.Miter,
	fade: f32 = 1,
	after := false,
) {
	w := current_window()
	if rect_empty(w.clip_rect) do return
	vertex_color := paint_vertex_color(color)
	translucent := vertex_color.a < 255
	if g, ok := color.(^Gradient); ok {
		for stop in g.stops do translucent ||= stop.color.a < 255
		if shape, scattered := g.shape.(Gradient_Scattered); scattered {
			for p in shape.points do translucent ||= p.color.a < 255
		}
	}
	temp := virtual.arena_temp_begin(&w.arena)
	defer if after {
		virtual.arena_temp_ignore(temp)
	} else {
		virtual.arena_temp_end(temp)
	}
	work := PATH_MAX_WORK
	triangles := stroke_triangles(
		paths,
		vertex_color,
		thickness,
		closed,
		end_cap,
		join,
		fade,
		translucent,
		0.25,
		&work,
		frame_allocator(),
	)
	if after {
		texture := paint_texture(triangles, color)
		command := render_command(w, Render_Triangles{triangles, texture})
		append(&w.current_subwindow.render_after, command)
	} else {
		render_painted_triangles(triangles, color)
	}
}

rect_fill :: proc(r: Rect_Physical, corners: Corner_Rect_Physical, color: Paint, fade: f32 = 0) {
	path: Path
	path_add_rect(&path, r, corners)
	path_fill_convex(path, color, fade)
}

// The center of the line is on the edge of r.
rect_stroke :: proc(
	r: Rect_Physical,
	corners: Corner_Rect_Physical,
	color: Paint,
	thickness: f32,
	fade: f32 = 1,
	after := false,
) {
	path: Path
	path_add_rect(&path, r, corners)
	path_stroke({path}, color, thickness, closed = true, fade = fade, after = after)
}

@(private)
path_add_segment :: proc(path: ^Path, segment: Path_Segment) {
	if path.segments.allocator.procedure == nil do path.segments.allocator = frame_allocator()
	append(&path.segments, segment)
}

@(private)
arc_point :: proc(center: Point_Physical, radius, angle: f32) -> Point_Physical {
	return center + radius * Point_Physical{math.cos(angle), math.sin(angle)}
}
