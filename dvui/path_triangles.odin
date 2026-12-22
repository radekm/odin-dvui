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
	if !path_flatten(path, true, 0.5, &points) || len(points) < 3 do return {}

	// Normals below assume that points go counterclockwise.
	area: f32
	for p, i in points do area += linalg.cross(points[i - 1 if i > 0 else len(points) - 1], p)
	if area > 0 do slice.reverse(points[:])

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
	if !(thickness > 0) do return {}

	end_cap := end_cap
	if end_cap == .None {
		only_single_points := true
		for path in paths do only_single_points &&= len(path.segments) == 0
		if only_single_points do end_cap = .Round
	}

	inside := min(0.5, fade / 2)
	max_ink_fade := min(1, fade)
	s := Stroker {
		vertices = make([dynamic]Vertex, allocator),
		indices  = make([dynamic]Vertex_Index, allocator),
		ring     = make([dynamic]Point_Physical, allocator),
		color    = color_to_pma(color),
		has_fade = fade > 0,
		end_cap  = end_cap,
		join     = join,
		radius   = thickness / 2,
		core     = max(0, thickness / 2 - inside),
		inside   = inside,
		outer    = thickness / 2 + (fade / 2 if fade <= 1 else fade - 0.5),
	}
	defer delete(s.ring)
	if thickness < max_ink_fade {
		// Lines thinner than the fade cannot be narrower, so they are more transparent instead.
		coverage := 2 * thickness / (thickness + max_ink_fade)
		s.color = color_pma_multiply(s.color, Color_PMA(u8(math.round(coverage * 255))))
	}

	points := make([dynamic]Point_Physical, allocator)
	defer delete(points)
	for path in paths {
		clear(&points)
		if !path_flatten(path, closed, 0.25, &points) do continue

		// Remove points which are almost the same.
		count := 0
		for p in points {
			if count > 0 && linalg.length2(p - points[count - 1]) < 1e-6 do continue
			points[count] = p
			count += 1
		}
		for closed && count > 1 && linalg.length2(points[0] - points[count - 1]) < 1e-6 do count -= 1
		if count == 0 do continue

		if count == 1 {
			if end_cap == .None do continue
			start := stroker_end_cap(&s, points[0], {-1, 0})
			end := stroker_end_cap(&s, points[0], {1, 0})
			stroker_connect(&s, swizzle(start, 3, 2, 1, 0), end)
			continue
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
	return triangles_make(s.vertices[:], s.indices[:])
}

// Vertices across the stroke: right fade edge, right core edge, left core edge and left fade edge.
// Without fade the fade edges are the same as core edges.
@(private = "file")
Cross_Section :: [4]Vertex_Index

@(private = "file")
Stroker :: struct {
	vertices: [dynamic]Vertex,
	indices:  [dynamic]Vertex_Index,
	ring:     [dynamic]Point_Physical, // Temporary memory for stroker_fan.
	color:    Color_PMA,
	has_fade: bool,
	end_cap:  Path_End_Cap,
	join:     Path_Join,
	radius:   f32, // Half of the thickness.
	core:     f32, // Distance from the center to the beginning of the fade.
	inside:   f32, // Part of the fade inside the stroke.
	outer:    f32, // Distance from the center to the end of the fade.
}

// Largest distance between a round part of a stroke and its approximation by lines.
@(private = "file")
STROKE_TOLERANCE :: 0.25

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
	MITER_LIMIT :: 4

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
		outer_fits = s.outer * (1 - half_turn_cos) <= STROKE_TOLERANCE * half_turn_cos
	case .Bevel:
		outer_fits = s.outer * (1 - half_turn_cos * half_turn_cos) <= STROKE_TOLERANCE * half_turn_cos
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
	if s.radius > STROKE_TOLERANCE do max_step = 2 * math.acos(1 - STROKE_TOLERANCE / s.radius)
	steps := int(clamp(math.ceil(abs(sweep) / max_step), 1, 1024))
	clear(&s.ring)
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

// Appends points of the path to points. Curves are replaced by lines which are at most tolerance pixels away from them.
// The result does not contain the same point twice in a row. With closed the last point differs from the first.
@(private = "file")
path_flatten :: proc(path: Path, closed: bool, tolerance: f32, points: ^[dynamic]Point_Physical) -> bool {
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

	start := path.start.? or_return
	append(points, start)
	from := start
	for segment in path.segments {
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
			steps := bezier_steps(2 * linalg.length(from - 2 * v.control + v.end), tolerance)
			for i in 1 ..< steps {
				t := f32(i) / f32(steps)
				a := linalg.lerp(from, v.control, t)
				b := linalg.lerp(v.control, v.end, t)
				push(points, &mergeable, linalg.lerp(a, b, t))
			}
			push(points, &mergeable, v.end)
			from = v.end
		case Path_Cubic:
			d := max(
				linalg.length(from - 2 * v.control_0 + v.control_1),
				linalg.length(v.control_0 - 2 * v.control_1 + v.end),
			)
			steps := bezier_steps(6 * d, tolerance)
			for i in 1 ..< steps {
				t := f32(i) / f32(steps)
				a := linalg.lerp(from, v.control_0, t)
				b := linalg.lerp(v.control_0, v.control_1, t)
				c := linalg.lerp(v.control_1, v.end, t)
				push(points, &mergeable, linalg.lerp(linalg.lerp(a, b, t), linalg.lerp(b, c, t), t))
			}
			push(points, &mergeable, v.end)
			from = v.end
		}
	}
	if closed && len(points) > 1 {
		max_distance: f32 = ARC_END_MERGE if mergeable else 0
		distance := linalg.length(points[len(points) - 1] - start)
		if distance == 0 || distance < max_distance do pop(points)
	}

	for p in points {
		// NaN minus NaN and infinity minus infinity are not zero.
		if p - p != {} {
			log.error("Path is not drawn because it contains a point which is not finite")
			return false
		}
	}
	return true
}

// Number of lines needed for a Bézier curve whose second derivative is at most the given number (Wang's formula).
@(private = "file")
bezier_steps :: proc(second_derivative, tolerance: f32) -> int {
	steps := math.ceil(math.sqrt(second_derivative / (8 * tolerance)))
	return int(steps) if steps >= 1 && steps <= 65536 else 1
}
