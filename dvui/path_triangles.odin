package dvui

// Based on src/contour.zig, src/convex.zig and src/stroke.zig from https://github.com/nat3Github/zig-lib-svg2tvg
//
// Copyright 2025 nat3 <https://github.com/nat3Github>
//
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
// documentation files (the “Software”), to deal in the Software without restriction, including without limitation
// the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to
// permit persons to whom the Software is furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all copies or substantial portions of the
// Software.
//
// THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE
// WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
// COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
// OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

import "base:runtime"
import "core:log"
import "core:math"
import "core:math/linalg"
import "core:slice"

// Same as path_fill_convex but returns triangles instead of rendering them. Texture coordinates are zero.
// Free vertices and indices with the same allocator.
@(require_results)
path_fill_convex_triangles :: proc(
	path: Path,
	color: Color,
	fade: f32 = 0,
	allocator := context.allocator,
) -> Triangles {
	points := make([dynamic]Point_Physical, allocator)
	defer delete(points)
	work := PATH_MAX_WORK
	if !path_flatten(path, true, 0.5, false, &work, &points) do return {}
	return fill_convex_points(points[:], color, fade, allocator)
}

// Same as path_fill but returns triangles instead of rendering them. Texture coordinates are zero.
// Free vertices and indices with the same allocator.
@(require_results)
path_fill_triangles :: proc(
	paths: []Path,
	color: Color,
	rule := Path_Fill_Rule.Nonzero,
	fade: f32 = 0,
	allocator := context.allocator,
) -> Triangles {
	work := PATH_MAX_WORK
	triangles, ok := fill_triangles(paths, color, rule, fade, 0.25, &work, allocator)
	if !ok do log.errorf("Shape is not filled because it is too complex or too large. It has %v paths", len(paths))
	return triangles
}

// Limits time for filling one shape. One step takes tens of nanoseconds at most.
@(private)
PATH_MAX_WORK :: 1 << 22

// Curves are replaced by lines which are at most tolerance pixels away from them.
// See fill_polygons for work and errors.
@(private)
@(require_results)
fill_triangles :: proc(
	paths: []Path,
	color: Color,
	rule: Path_Fill_Rule,
	fade: f32,
	tolerance: f32,
	work: ^int,
	allocator: runtime.Allocator,
) -> (
	triangles: Triangles,
	ok: bool,
) {
	points := make([dynamic]Point_Physical, allocator)
	defer delete(points)
	ends := make([dynamic]int, 0, len(paths), allocator)
	defer delete(ends)
	for path in paths {
		if path.start == nil do continue
		// The error is already logged.
		if !path_flatten(path, true, tolerance, true, work, &points) do return {}, true
		append(&ends, len(points))
	}

	// Convex shapes have a much faster algorithm.
	is_convex := len(ends) == 1 && len(points) >= 3
	turning, sign: f32
	if is_convex {
		for p, i in points {
			incoming := p - points[i - 1 if i > 0 else len(points) - 1]
			outgoing := points[(i + 1) % len(points)] - p
			cross, dot := linalg.cross(incoming, outgoing), linalg.dot(incoming, outgoing)
			if cross == 0 && !(dot > 0) || cross * sign < 0 {
				is_convex = false
				break
			}
			if cross != 0 do sign = math.sign(cross)
			turning += math.atan2(cross, dot)
		}
	}
	if is_convex && sign != 0 && abs(abs(turning) - math.TAU) < 0.1 {
		triangles = fill_convex_points(points[:], color, min(fade, 1), allocator)
		for i := 0; i < len(triangles.indices); i += 3 {
			a := linalg.array_cast(triangles.vertices[triangles.indices[i]].pos, f64)
			b := linalg.array_cast(triangles.vertices[triangles.indices[i + 1]].pos, f64)
			c := linalg.array_cast(triangles.vertices[triangles.indices[i + 2]].pos, f64)
			if linalg.cross(b - a, c - a) > 0 {
				// The shape is so thin that its fade overlaps.
				is_convex = false
				break
			}
		}
		if is_convex do return triangles, true
		delete(triangles.vertices, allocator)
		delete(triangles.indices, allocator)
		// Points could be reversed, but the area is still the same.
	}
	return fill_polygons(points[:], ends[:], color, rule, fade > 0, work, allocator)
}

// Changes the order of points when they do not go counterclockwise.
@(private = "file")
fill_convex_points :: proc(
	points: []Point_Physical,
	color: Color,
	fade: f32,
	allocator: runtime.Allocator,
) -> Triangles {
	if len(points) < 3 do return {}

	// Normals below assume that points go counterclockwise.
	area: f32
	for p, i in points do area += linalg.cross(points[i - 1 if i > 0 else len(points) - 1], p)
	if area > 0 do slice.reverse(points)

	count := len(points)
	has_fade := fade > 0
	step := 2 if has_fade else 1 // Number of vertices for each point.
	inside := min(0.5, fade / 2)
	outside := fade / 2 if fade <= 1 else fade - 0.5
	pma := color_to_pma(color)

	vertices := make([]Vertex, count * step, allocator)
	indices := make([dynamic]Vertex_Index, 0, (count - 2) * 3 + (count * 6 if has_fade else 0), allocator)
	incoming := linalg.normalize0(points[0] - points[count - 1])
	for p, i in points {
		outgoing := linalg.normalize0(points[(i + 1) % count] - p)

		// Moving by the offset moves both edges by 1. It is limited because it would be too long in sharp corners.
		offset := Point_Physical{-incoming.y - outgoing.y, incoming.x + outgoing.x} / 2
		if l := linalg.length2(offset); l > 0.000001 do offset /= l
		if l := linalg.length(offset); l > 2 do offset *= 2 / l

		current := Vertex_Index(i * step)
		previous := Vertex_Index((i if i > 0 else count) * step - step)
		vertices[current] = {pos = p - offset * inside, col = pma}
		if i > 1 do append(&indices, 0, previous, current)
		if has_fade {
			vertices[current + 1] = {pos = p + offset * outside}
			append(&indices, previous, previous + 1, current, previous + 1, current + 1, current)
		}
		incoming = outgoing
	}
	return triangles_make(vertices, indices[:])
}

// Same as path_stroke but returns triangles instead of rendering them. Texture coordinates are zero.
// Free vertices and indices with the same allocator.
@(require_results)
path_stroke_triangles :: proc(
	paths: []Path,
	color: Color,
	thickness: f32,
	closed := false,
	end_cap := Path_End_Cap.None,
	join := Path_Join.Miter,
	fade: f32 = 1,
	allocator := context.allocator,
) -> Triangles {
	work := PATH_MAX_WORK
	return stroke_triangles(
		paths,
		color,
		thickness,
		closed,
		end_cap,
		join,
		fade,
		color.a < 255,
		0.25,
		&work,
		allocator,
	)
}

// The result for translucent strokes does not overlap itself unless fade is greater than 1. It takes longer, so do not
// use it for opaque strokes. See fill_triangles for tolerance and work.
@(private)
@(require_results)
stroke_triangles :: proc(
	paths: []Path,
	color: Color,
	thickness: f32,
	closed: bool,
	end_cap: Path_End_Cap,
	join: Path_Join,
	fade: f32,
	translucent: bool,
	tolerance: f32,
	work: ^int,
	allocator: runtime.Allocator,
) -> Triangles {
	if !(thickness > 0) do return {}

	end_cap := end_cap
	if end_cap == .None {
		only_single_points := true
		for path in paths do only_single_points &&= len(path.segments) == 0
		if only_single_points do end_cap = .Round
	}

	// Points of all paths without points which are almost the same.
	points := make([dynamic]Point_Physical, allocator)
	defer delete(points)
	ends := make([dynamic]int, 0, len(paths), allocator)
	defer delete(ends)
	for path in paths {
		start := len(points)
		if !path_flatten(path, closed, tolerance, true, work, &points) {
			resize(&points, start)
			continue
		}
		end := start
		for p in points[start:] {
			if end > start && linalg.length2(p - points[end - 1]) < 1e-6 do continue
			points[end] = p
			end += 1
		}
		for closed && end - start > 1 && linalg.length2(points[start] - points[end - 1]) < 1e-6 do end -= 1
		resize(&points, end)
		append(&ends, end)
	}

	inside := min(0.5, fade / 2)
	max_ink_fade := min(1, fade)
	s := Stroker {
		vertices  = make([dynamic]Vertex, allocator),
		indices   = make([dynamic]Vertex_Index, allocator),
		ring      = make([dynamic]Point_Physical, allocator),
		color     = color_to_pma(color),
		has_fade  = fade > 0,
		end_cap   = end_cap,
		join      = join,
		tolerance = tolerance,
		work      = work,
		radius    = thickness / 2,
		core      = max(0, thickness / 2 - inside),
		inside    = inside,
		outer     = thickness / 2 + (fade / 2 if fade <= 1 else fade - 0.5),
		overlaps  = len(ends) > 1,
	}
	defer delete(s.ring)
	if thickness < max_ink_fade {
		// Lines thinner than the fade cannot be narrower, so they are more transparent instead.
		coverage := 2 * thickness / (thickness + max_ink_fade)
		s.color = color_pma_multiply(s.color, Color_PMA(u8(math.round(coverage * 255))))
	}

	first: int
	for end in ends {
		points := points[first:end]
		first = end
		count := len(points)
		if count == 1 {
			if end_cap == .None do continue
			if end_cap == .Square && inside > s.radius do s.overlaps = true
			start := stroker_end_cap(&s, points[0], {-1, 0})
			end := stroker_end_cap(&s, points[0], {1, 0})
			stroker_connect(&s, swizzle(start, 3, 2, 1, 0), end)
			continue
		}

		// Strokes which turn only in one direction do not overlap themselves until they turn too much.
		first_direction := points[1] - points[0]
		turn: f32
		was_behind: bool
		turns_around: int
		segment_count := count if closed else count - 1
		for i in 1 ..= segment_count {
			if i == segment_count && !closed do break
			incoming := points[i % count] - points[i - 1]
			outgoing := points[(i + 1) % count] - points[i % count]
			cross := linalg.cross(incoming, outgoing)
			if cross * turn < 0 do s.overlaps = true
			if cross != 0 do turn = math.sign(cross)
		}
		for i in 1 ..< segment_count {
			is_behind := linalg.cross(first_direction, points[(i + 1) % count] - points[i]) * turn < 0
			if is_behind && !was_behind do turns_around += 1
			was_behind = is_behind
		}
		if turns_around != int(closed) do s.overlaps = true
		// Ends can also be so close that their fades overlap.
		end_inset := inside - (s.radius if end_cap == .Square else 0)
		if !closed && end_cap != .Round && end_inset > 0 {
			shorter := min(linalg.length(first_direction), linalg.length(points[count - 1] - points[count - 2]))
			if shorter < 2 * end_inset do s.overlaps = true
		}

		// Cross sections at the beginning of the current segment and at the end of the last segment.
		current, last: Cross_Section
		if closed {
			last, current = stroker_join(&s, points[count - 1], points[0], points[1])
		} else {
			start := stroker_end_cap(&s, points[0], linalg.normalize(points[0] - points[1]))
			current = swizzle(start, 3, 2, 1, 0)
		}
		for i in 1 ..< (count if closed else count - 1) {
			incoming, outgoing := stroker_join(&s, points[i - 1], points[i], points[(i + 1) % count])
			stroker_connect(&s, current, incoming)
			current = outgoing
		}
		if !closed {
			last = stroker_end_cap(&s, points[count - 1], linalg.normalize(points[count - 1] - points[count - 2]))
		}
		stroker_connect(&s, current, last)
	}

	if work^ <= 0 {
		log.error("Stroke is not drawn because it has too many points")
		delete(s.vertices)
		delete(s.indices)
		return {}
	}

	if translucent && s.overlaps && fade <= 1 {
		outline := make([dynamic]Point_Physical, allocator)
		defer delete(outline)
		outline_ends := make([dynamic]int, allocator)
		defer delete(outline_ends)
		first = 0
		for end in ends {
			stroker_outline(&s, points[first:end], closed, &outline, &outline_ends)
			first = end
		}
		triangles, ok := fill_polygons(outline[:], outline_ends[:], color, .Nonzero, fade > 0, work, allocator)
		if ok {
			delete(s.vertices)
			delete(s.indices)
			return triangles
		}
		// The stroke is too complex. At least draw it with overlaps.
	}
	return triangles_make(s.vertices[:], s.indices[:])
}

// Vertices across the stroke: right fade edge, right core edge, left core edge and left fade edge.
// Without fade the fade edges are the same as core edges.
@(private = "file")
Cross_Section :: [4]Vertex_Index

@(private = "file")
MITER_LIMIT :: 4

@(private = "file")
Stroker :: struct {
	vertices:  [dynamic]Vertex,
	indices:   [dynamic]Vertex_Index,
	ring:      [dynamic]Point_Physical, // Temporary memory for stroker_fan.
	color:     Color_PMA,
	has_fade:  bool,
	end_cap:   Path_End_Cap,
	join:      Path_Join,
	tolerance: f32, // Largest distance between a round part of the stroke and its approximation by lines.
	radius:    f32, // Half of the thickness.
	core:      f32, // Distance from the center to the beginning of the fade.
	inside:    f32, // Part of the fade inside the stroke.
	outer:     f32, // Distance from the center to the end of the fade.
	overlaps:  bool, // Some triangles can overlap.
	work:      ^int,
}

@(private = "file")
stroker_vertex :: proc(s: ^Stroker, pos: Point_Physical, color: Color_PMA) -> Vertex_Index {
	append(&s.vertices, Vertex{pos = pos, col = color})
	return Vertex_Index(len(s.vertices) - 1)
}

@(private = "file")
stroker_cross_section :: proc(s: ^Stroker, center, left: Point_Physical, color: Color_PMA) -> Cross_Section {
	right_core := stroker_vertex(s, center - left * s.core, color)
	left_core := stroker_vertex(s, center + left * s.core, color)
	if !s.has_fade do return {right_core, right_core, left_core, left_core}
	right_fade := stroker_vertex(s, center - left * s.outer, {})
	left_fade := stroker_vertex(s, center + left * s.outer, {})
	return {right_fade, right_core, left_core, left_fade}
}

@(private = "file")
stroker_connect :: proc(s: ^Stroker, from, to: Cross_Section) {
	for i in 0 ..< 3 {
		if i != 1 && !s.has_fade do continue
		append(&s.indices, from[i], from[i + 1], to[i + 1], from[i], to[i + 1], to[i])
	}
}

// Adds the cap and returns the cross section where the last segment ends. Direction points out of the stroke.
@(private = "file")
stroker_end_cap :: proc(s: ^Stroker, p, direction: Point_Physical) -> Cross_Section {
	left := Point_Physical{-direction.y, direction.x}
	if s.end_cap == .Round {
		end := stroker_cross_section(s, p, left, s.color)
		stroker_ring_arc(s, left, -math.PI)
		stroker_fan(s, p, {end[2], end[3]}, {end[1], end[0]})
		return end
	}
	extension := s.radius if s.end_cap == .Square else 0
	end := stroker_cross_section(s, p + direction * (extension - s.inside), left, s.color)
	if s.has_fade {
		stroker_connect(s, end, stroker_cross_section(s, p + direction * (extension + s.outer - s.radius), left, {}))
	}
	return end
}

// Returns cross sections where the incoming segment ends and where the outgoing segment starts.
@(private = "file")
stroker_join :: proc(s: ^Stroker, previous, p, next: Point_Physical) -> (incoming, outgoing: Cross_Section) {
	in_length, out_length := linalg.length(p - previous), linalg.length(next - p)
	in_dir, out_dir := (p - previous) / in_length, (next - p) / out_length
	in_left, out_left := Point_Physical{-in_dir.y, in_dir.x}, Point_Physical{-out_dir.y, out_dir.x}
	dot, cross := linalg.dot(in_dir, out_dir), linalg.cross(in_dir, out_dir)
	reversal := dot < -0.9999995
	half_turn_cos := 0 if reversal else math.sqrt(max(0, (1 + dot) / 2))
	half_turn_sin := math.sqrt(max(0, (1 - dot) / 2))

	outer_fits: bool
	switch s.join {
	case .Miter:
		outer_fits = half_turn_cos * MITER_LIMIT >= 1
	case .Round:
		outer_fits = s.outer * (1 - half_turn_cos) <= s.tolerance * half_turn_cos
	case .Bevel:
		outer_fits = s.outer * (1 - half_turn_cos * half_turn_cos) <= s.tolerance * half_turn_cos
	}
	outer_fits &&= !reversal
	// The inner corner can move at most to the middle of the shorter segment. The rest is for the other end.
	inner_fits := !reversal && s.outer * half_turn_sin <= 0.5 * min(in_length, out_length) * half_turn_cos

	// Both edges move by 1 when the corner moves by miter.
	miter := (in_left + out_left) / (1 + dot) if !reversal else {}
	if outer_fits && inner_fits {
		shared := stroker_cross_section(s, p, miter, s.color)
		return shared, shared
	}

	// Segments overlap inside the turn. Fill the gap outside.
	s.overlaps = true
	incoming = stroker_cross_section(s, p, in_left, s.color)
	outgoing = stroker_cross_section(s, p, out_left, s.color)
	gap_on_left := reversal || cross < 0
	side: f32 = 1 if gap_on_left else -1
	clear(&s.ring)
	#partial switch s.join {
	case .Round:
		stroker_ring_arc(s, in_left * side, -math.PI if reversal else math.atan2(cross, dot))
	case .Miter:
		if outer_fits do append(&s.ring, miter * side)
	}
	if gap_on_left {
		stroker_fan(s, p, {incoming[2], incoming[3]}, {outgoing[2], outgoing[3]})
	} else {
		stroker_fan(s, p, {incoming[1], incoming[0]}, {outgoing[1], outgoing[0]})
	}
	return
}

// Sets s.ring to an arc without its ends.
@(private = "file")
stroker_ring_arc :: proc(s: ^Stroker, start: Point_Physical, sweep: f32) {
	max_step: f32 = math.PI / 2
	if s.radius > s.tolerance do max_step = 2 * math.acos(1 - s.tolerance / s.radius)
	steps := int(clamp(math.ceil(abs(sweep) / max_step), 1, 1024))
	clear(&s.ring)
	s.work^ -= steps
	if s.work^ <= 0 do return
	for i in 1 ..< steps {
		sin, cos := math.sincos(sweep * f32(i) / f32(steps))
		append(&s.ring, Point_Physical{start.x * cos - start.y * sin, start.x * sin + start.y * cos})
	}
}

// Fills the space around center between first and last. Both are a core vertex and a fade vertex.
// Vertices between them are at offsets from s.ring multiplied by s.core and s.outer.
@(private = "file")
stroker_fan :: proc(s: ^Stroker, center: Point_Physical, first, last: [2]Vertex_Index) {
	center_vertex := stroker_vertex(s, center, s.color)
	previous := first
	for i in 0 ..= len(s.ring) {
		current := last
		if i < len(s.ring) {
			current[0] = stroker_vertex(s, center + s.ring[i] * s.core, s.color)
			if s.has_fade do current[1] = stroker_vertex(s, center + s.ring[i] * s.outer, {})
		}
		append(&s.indices, center_vertex, previous[0], current[0])
		if s.has_fade {
			append(&s.indices, previous[0], previous[1], current[1], previous[0], current[1], current[0])
		}
		previous = current
	}
}

// Appends the outline of a stroke. When the outline is filled with .Nonzero, the result does not overlap itself.
@(private = "file")
stroker_outline :: proc(
	s: ^Stroker,
	points: []Point_Physical,
	closed: bool,
	outline: ^[dynamic]Point_Physical,
	ends: ^[dynamic]int,
) {
	add_arc :: proc(s: ^Stroker, outline: ^[dynamic]Point_Physical, center, offset: Point_Physical, sweep: f32) {
		stroker_ring_arc(s, offset, sweep)
		// Move points between ends outside, so the area is closer to the area of the circle.
		reach := 2 / (1 + math.cos(sweep / f32(len(s.ring) + 1) / 2))
		for p in s.ring do append(outline, center + p * reach)
	}
	// Goes around the corner on the left side.
	add_join :: proc(s: ^Stroker, outline: ^[dynamic]Point_Physical, previous, p, next: Point_Physical) {
		MITER_OVERSHOOT :: 0.03
		incoming, outgoing := p - previous, next - p
		in_length, out_length := linalg.length(incoming), linalg.length(outgoing)
		in_offset := Point_Physical{-incoming.y, incoming.x} / in_length * s.radius
		out_offset := Point_Physical{-outgoing.y, outgoing.x} / out_length * s.radius
		turn := math.atan2(linalg.cross(incoming, outgoing), linalg.dot(incoming, outgoing))
		if abs(turn) > math.PI - 1e-3 do turn = -math.PI
		cos := math.cos(turn / 2)
		miter_fits: bool
		if turn >= 0 {
			miter_fits = turn < math.PI / 2 && s.radius * math.sin(turn) <= min(in_length, out_length)
		} else {
			switch s.join {
			case .Miter:
				miter_fits = cos * MITER_LIMIT >= 1
			case .Round:
				miter_fits = s.radius * (1 - cos) <= MITER_OVERSHOOT * cos
			case .Bevel:
			}
		}
		if miter_fits {
			append(outline, p + (in_offset + out_offset) / (1 + math.cos(turn)))
			return
		}
		append(outline, p + in_offset)
		if turn >= 0 {
			append(outline, p)
		} else if s.join == .Round {
			add_arc(s, outline, p, in_offset, turn)
		}
		append(outline, p + out_offset)
	}
	add_cap :: proc(s: ^Stroker, outline: ^[dynamic]Point_Physical, previous, p: Point_Physical) {
		direction := linalg.normalize(p - previous) * s.radius
		offset := Point_Physical{-direction.y, direction.x}
		extension := direction if s.end_cap == .Square else {}
		append(outline, p + offset + extension)
		if s.end_cap == .Round do add_arc(s, outline, p, offset, -math.PI)
		append(outline, p - offset + extension)
	}

	count := len(points)
	if count == 1 {
		p, r := points[0], s.radius
		switch s.end_cap {
		case .None:
			return
		case .Square:
			append(outline, p + {r, r}, p + {r, -r}, p + {-r, -r}, p + {-r, r})
		case .Round:
			append(outline, p + {r, 0})
			add_arc(s, outline, p, {r, 0}, -math.TAU)
		}
	} else if closed {
		for i in 0 ..< count do add_join(s, outline, points[(i + count - 1) % count], points[i], points[(i + 1) % count])
		append(ends, len(outline))
		for i := count; i > 0; i -= 1 {
			add_join(s, outline, points[i % count], points[i - 1], points[(i + count - 2) % count])
		}
	} else {
		for i in 1 ..< count - 1 do add_join(s, outline, points[i - 1], points[i], points[i + 1])
		add_cap(s, outline, points[count - 2], points[count - 1])
		for i := count - 1; i > 1; i -= 1 do add_join(s, outline, points[i], points[i - 1], points[i - 2])
		add_cap(s, outline, points[1], points[0])
	}
	append(ends, len(outline))
}

// Appends points of the path to points. Curves are replaced by lines which are at most tolerance pixels away from them.
// With adaptive they have less points where they are almost straight.
//
// The result does not contain the same point twice in a row. With closed the last point differs from the first.
@(private = "file")
path_flatten :: proc(
	path: Path,
	closed: bool,
	tolerance: f32,
	adaptive: bool,
	work: ^int,
	points: ^[dynamic]Point_Physical,
) -> bool {
	ARC_TOLERANCE :: 0.5
	// The end of an arc is left out when it is closer than this to the next point.
	ARC_END_MERGE :: 0.5

	// The last point is an end of an arc and it can be left out.
	mergeable := false
	push :: proc(points: ^[dynamic]Point_Physical, mergeable: ^bool, p: Point_Physical, p_mergeable := false) {
		if mergeable^ && linalg.length2(points[len(points) - 1] - p) < ARC_END_MERGE * ARC_END_MERGE do pop(points)
		is_new := points[len(points) - 1] != p
		if is_new do append(points, p)
		mergeable^ = is_new && p_mergeable
	}

	push_bezier :: proc(
		points: ^[dynamic]Point_Physical,
		mergeable: ^bool,
		controls: []Point_Physical,
		tolerance: f32,
		adaptive: bool,
	) {
		MAX_STEPS :: 65536
		degree := len(controls) - 1
		end := controls[degree]
		curve: [4][2]f64
		for p, i in controls do curve[i] = linalg.array_cast(p, f64)
		// Wang's formula for the number of lines with the same length.
		difference: f64
		for i in 0 ..< degree - 1 {
			d := curve[i] - 2 * curve[i + 1] + curve[i + 2]
			difference = max(difference, math.hypot(d.x, d.y))
			// The caller reports points which are not finite.
			if d - d != {} do end = math.nan_f32()
		}
		steps := math.ceil(math.sqrt(f64(degree * (degree - 1)) / 8 * difference / f64(tolerance)))
		step_count := int(clamp(steps, 1, MAX_STEPS))
		if end - end != {} do step_count = 1

		if !adaptive {
			for i in 1 ..< step_count {
				t := f32(i) / f32(step_count)
				reduced: [4]Point_Physical
				copy(reduced[:], controls)
				for remaining := degree; remaining > 0; remaining -= 1 {
					for j in 0 ..< remaining do reduced[j] += t * (reduced[j + 1] - reduced[j])
				}
				push(points, mergeable, reduced[0])
			}
			push(points, mergeable, end)
			return
		}

		// Splits the curve until its parts are almost lines. Appends points between them.
		split :: proc(points: ^[dynamic]Point_Physical, curve: [4][2]f64, degree, step_count: int, tolerance: f64) {
			if step_count == 1 do return
			curve := curve
			chord := curve[degree] - curve[0]
			chord_length2 := linalg.length2(chord)
			is_line := true
			for control in curve[1:degree] {
				offset := control - curve[0]
				along := clamp(linalg.dot(offset, chord) / chord_length2, 0, 1) if chord_length2 > 0 else 0
				is_line &&= linalg.length2(offset - along * chord) <= tolerance * tolerance
			}
			if is_line do return

			left: [4][2]f64
			t := f64(step_count / 2) / f64(step_count)
			for i in 0 ..= degree {
				left[i] = curve[0]
				for j in 0 ..< degree - i do curve[j] += t * (curve[j + 1] - curve[j])
				// Points of the right part stay in the rest of the array in the right order.
			}
			split(points, left, degree, step_count / 2, tolerance)
			append(points, Point_Physical{f32(left[degree].x), f32(left[degree].y)})
			split(points, curve, degree, step_count - step_count / 2, tolerance)
		}
		flat := make([dynamic]Point_Physical, points.allocator)
		defer delete(flat)
		split(&flat, curve, degree, step_count, f64(tolerance))
		append(&flat, end)
		previous := controls[0]
		for p, i in flat[:len(flat) - 1] {
			// Move the point outside, so lines are on both sides of the curve.
			push(points, mergeable, p + (p - (previous + flat[i + 1]) * 0.5) / 8)
			previous = p
		}
		push(points, mergeable, end)
	}

	// See https://www.w3.org/TR/SVG/implnote.html#ArcImplementationNotes for formulas.
	push_elliptical_arc :: proc(
		points: ^[dynamic]Point_Physical,
		mergeable: ^bool,
		from: Point_Physical,
		arc: Path_Elliptical_Arc,
		tolerance: f32,
	) {
		MAX_STEPS :: 65536
		if from == arc.end do return
		radius := linalg.abs(arc.radius)
		if radius.x == 0 || radius.y == 0 {
			push(points, mergeable, arc.end)
			return
		}
		// Coordinates in which axes of the ellipse are x and y and the middle between both ends is zero.
		sin, cos := math.sincos(arc.rotation)
		half := (from - arc.end) * 0.5
		start := [2]f32{cos * half.x + sin * half.y, -sin * half.x + cos * half.y}
		if size := linalg.length2(start / radius); size > 1 do radius *= math.sqrt(size)

		rx2, ry2 := radius.x * radius.x, radius.y * radius.y
		denominator := rx2 * start.y * start.y + ry2 * start.x * start.x
		factor := math.sqrt(max(0, rx2 * ry2 - denominator) / denominator)
		if arc.large_arc == arc.clockwise do factor = -factor
		center := factor * [2]f32{radius.x * start.y / radius.y, -radius.y * start.x / radius.x}
		start_unit, end_unit := (start - center) / radius, (-start - center) / radius
		start_angle := math.atan2(start_unit.y, start_unit.x)
		sweep := math.atan2(linalg.cross(start_unit, end_unit), linalg.dot(start_unit, end_unit))
		if !arc.clockwise && sweep > 0 do sweep -= math.TAU
		if arc.clockwise && sweep < 0 do sweep += math.TAU

		// Circles do not look good with the whole tolerance.
		sag, largest := tolerance / 2, max(radius.x, radius.y)
		max_step: f32 = math.PI / 2 if largest <= sag else 2 * math.acos(1 - sag / largest)
		steps := math.ceil(abs(sweep) / max_step)
		if steps >= 1 && steps <= MAX_STEPS {
			middle := (from + arc.end) * 0.5
			for i in 1 ..< int(steps) {
				p_sin, p_cos := math.sincos(start_angle + sweep * f32(i) / steps)
				p := center + radius * {p_cos, p_sin}
				push(points, mergeable, middle + {cos * p.x - sin * p.y, sin * p.x + cos * p.y})
			}
		}
		push(points, mergeable, arc.end)
	}

	start := path.start.? or_return
	first := len(points)
	append(points, start)
	from := start
	for segment in path.segments {
		count := len(points)
		defer work^ -= 1 + len(points) - count
		if work^ <= 0 {
			log.error("Path is not drawn because it has too many points")
			return false
		}
		switch v in segment {
		case Path_Line:
			push(points, &mergeable, v.end)
			from = v.end
		case Path_Arc:
			// Points are at multiples of step, so they do not move when the arc grows or rotates.
			step := math.acos(v.radius / (v.radius + ARC_TOLERANCE))
			margin := ARC_END_MERGE / v.radius
			push(points, &mergeable, arc_point(v.center, v.radius, v.start_angle))
			angle := v.start_angle
			for angle - v.end_angle > step {
				next := math.floor((angle - 0.001) / step) * step
				if next >= angle || next - v.end_angle < margin do break
				angle = next
				if v.start_angle - angle >= margin {
					push(points, &mergeable, arc_point(v.center, v.radius, angle))
				}
			}
			from = arc_point(v.center, v.radius, v.end_angle)
			push(points, &mergeable, from, true)
		case Path_Quadratic:
			push_bezier(points, &mergeable, {from, v.control, v.end}, tolerance, adaptive)
			from = v.end
		case Path_Cubic:
			push_bezier(points, &mergeable, {from, v.control_0, v.control_1, v.end}, tolerance, adaptive)
			from = v.end
		case Path_Elliptical_Arc:
			push_elliptical_arc(points, &mergeable, from, v, tolerance)
			from = v.end
		}
	}
	if closed && len(points) - first > 1 {
		max_distance: f32 = ARC_END_MERGE if mergeable else 0
		distance := linalg.length(points[len(points) - 1] - start)
		if distance == 0 || distance < max_distance do pop(points)
	}

	for p in points[first:] {
		// NaN minus NaN and infinity minus infinity are not zero.
		if p - p != {} {
			log.error("Path is not drawn because it contains a point which is not finite")
			return false
		}
	}
	return true
}
