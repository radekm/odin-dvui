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

// Fills a convex shape. The result for other shapes is wrong.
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

// Draws lines along paths. With closed each path also continues from its end to its start.
//
// A path with a single point is a disc for .Round and a square for .Square. It is not drawn for .None,
// but when all paths are single points, .None is the same as .Round.
//
// See path_fill_convex for the meaning of fade. With after the stroke is drawn at the end of the frame
// over everything else. Where a translucent stroke crosses itself or another path, its color is applied twice.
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
	if after {
		triangles := path_stroke_triangles(
			paths,
			vertex_color,
			thickness,
			closed,
			end_cap,
			join,
			fade,
			frame_allocator(),
		)
		texture := paint_texture(triangles, color)
		append(&w.render_after, Render_Command{triangles, texture, w.clip_rect, w.render_target})
		return
	}
	temp := virtual.arena_temp_begin(&w.arena)
	defer virtual.arena_temp_end(temp)
	render_painted_triangles(
		path_stroke_triangles(paths, vertex_color, thickness, closed, end_cap, join, fade, frame_allocator()),
		color,
	)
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
