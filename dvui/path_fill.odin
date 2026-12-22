#+private file
package dvui

// Based on src/tessellation.zig and src/tessellation_antialias.zig from https://github.com/nat3Github/zig-lib-svg2tvg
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
//
// Those files are based on src/gpu/ganesh/geometry/GrTriangulator.cpp and GrAATriangulator.cpp from Skia
//
// Copyright 2015 Google Inc.
// Copyright 2020 Google LLC
//
// Redistribution and use in source and binary forms, with or without modification, are permitted provided that the
// following conditions are met:
//
//   * Redistributions of source code must retain the above copyright notice, this list of conditions and the following
//     disclaimer.
//   * Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the
//     following disclaimer in the documentation and/or other materials provided with the distribution.
//   * Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote
//     products derived from this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES,
// INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
// DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
// SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
// SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
// WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

import "base:runtime"
import pq "core:container/priority_queue"
import "core:math"
import "core:math/linalg"
import "core:slice"

// Points are rounded to a grid, so all decisions about their order can use exact integer arithmetic.
Grid_Point :: [2]i32

// Grid units in a pixel.
GRID :: 256

// Direction or offset in grid units which is not rounded.
Vec :: [2]f64

// Fills the area described by polygons. Each polygon is the part of points between its end and the end of the previous
// one. With anti_alias edges gradually become transparent over one pixel.
//
// - Edges are sorted from the top to the bottom and split where they cross.
// - For anti-aliasing, the boundary of the filled area is replaced by two rings. The inner one is moved by half a pixel
//   inside and it is opaque. The outer one is moved outside and it is transparent.
// - The result is split into polygons which are easy to triangulate.
//
// Subtracts the number of performed steps from work. Fails when it reaches zero, when points are too far from each other
// or when rounding breaks the order of edges.
@(private = "package")
@(require_results)
fill_polygons :: proc(
	points: []Point_Physical,
	ends: []int,
	color: Color,
	rule: Path_Fill_Rule,
	anti_alias: bool,
	work: ^int,
	allocator: runtime.Allocator,
) -> (
	triangles: Triangles,
	ok: bool,
) {
	MAX_POINTS :: 1 << 16
	MAX_SIZE :: 1 << 15 // In pixels. The result is exact, because f32 can represent all points of the grid.
	if len(points) == 0 do return {}, true
	if len(points) > MAX_POINTS do return

	low, high := points[0], points[0]
	for p in points {
		low = linalg.min(low, p)
		high = linalg.max(high, p)
	}
	if !(high.x - low.x <= MAX_SIZE && high.y - low.y <= MAX_SIZE) do return
	origin := Point_Physical{math.floor(low.x), math.floor(low.y)}

	// Everything except the result is temporary.
	runtime.DEFAULT_TEMP_ALLOCATOR_TEMP_GUARD(ignore = allocator == context.temp_allocator)
	context.allocator = context.temp_allocator

	grid := make([]Grid_Point, len(points))
	grid_low, grid_high := Grid_Point(max(i32)), Grid_Point(min(i32))
	for p, i in points {
		for j in 0 ..< 2 do grid[i][j] = i32(math.round(f64(p[j]) * GRID) - f64(origin[j]) * GRID)
		grid_low = linalg.min(grid_low, grid[i])
		grid_high = linalg.max(grid_high, grid[i])
	}
	// The algorithm is faster when shapes are not wide.
	rotated := grid_high.x - grid_low.x > grid_high.y - grid_low.y
	if rotated {
		for &p in grid do p = {-p.y, p.x}
	}

	t := Tessellator {
		work = work,
		rule = rule,
	}
	mesh: Vertex_List
	start: int
	for end in ends {
		polygon := grid[start:end]
		start = end

		// Remove repeated points and points on the line between their neighbors.
		count: int
		for p in polygon {
			if count > 0 && polygon[count - 1] == p do continue
			polygon[count] = p
			count += 1
		}
		for count > 1 && polygon[count - 1] == polygon[0] do count -= 1
		kept := make([dynamic]Grid_Point, 0, count)
		for p, i in polygon[:count] {
			prev := kept[len(kept) - 1] if len(kept) > 0 else polygon[count - 1]
			next := p
			if i + 1 < count {
				next = polygon[i + 1]
			} else if len(kept) > 0 {
				next = kept[0]
			}
			if orientation(prev, next, p) != 0 do append(&kept, p)
		}
		if len(kept) == 0 do continue

		vertices := make([]Sweep_Vertex, len(kept))
		for &v, i in vertices {
			v.point = kept[i]
			v.coverage = 1
			mesh_append(&mesh, &v)
		}
		prev := &vertices[len(vertices) - 1]
		for &v in vertices {
			connect(&t, prev, &v, .Inner, 1) or_return
			prev = &v
		}
	}
	mesh_sort(&mesh)
	merge_equal_vertices(&t, &mesh) or_return
	split_crossing_edges(&t, &mesh) or_return

	polys: ^Poly
	ramps: [][3]^Sweep_Vertex
	if anti_alias {
		polys, ramps = make_rings(&t, mesh) or_return
	} else {
		polys = split_into_polys(&t, mesh) or_return
	}

	// The number of edges is a good estimate for both vertices and triangles.
	o := Output {
		vertices = make([dynamic]Vertex, 0, t.edge_count + len(ramps), allocator),
		indices  = make([dynamic]Vertex_Index, 0, 3 * (t.edge_count + len(ramps)), allocator),
		color    = color_to_pma(color),
		origin   = origin,
		rotated  = rotated,
	}
	for poly := polys; poly != nil; poly = poly.next {
		// Polygons made from rings have a different meaning of winding.
		if poly.count < 3 || !is_filled(.Nonzero if anti_alias else rule, poly.winding) do continue
		for monotone := poly.first; monotone != nil; monotone = monotone.next do output_monotone_poly(&o, monotone)
	}
	for ramp in ramps do output_triangle(&o, ramp[0], ramp[1], ramp[2])
	return triangles_make(o.vertices[:], o.indices[:]), true
}

List :: struct($T: typeid) {
	first, last: ^T,
}

Link :: struct($T: typeid) {
	prev, next: ^T,
}

// LINK is the offset of the field with the link.
list_insert :: proc(list: ^List($T), $LINK: uintptr, item, prev, next: ^T) {
	(^Link(T))(uintptr(item) + LINK)^ = {prev, next}
	if prev != nil {
		(^Link(T))(uintptr(prev) + LINK).next = item
	} else {
		list.first = item
	}
	if next != nil {
		(^Link(T))(uintptr(next) + LINK).prev = item
	} else {
		list.last = item
	}
}

list_remove :: proc(list: ^List($T), $LINK: uintptr, item: ^T) {
	link := (^Link(T))(uintptr(item) + LINK)
	if link.prev != nil {
		(^Link(T))(uintptr(link.prev) + LINK).next = link.next
	} else {
		list.first = link.next
	}
	if link.next != nil {
		(^Link(T))(uintptr(link.next) + LINK).prev = link.prev
	} else {
		list.last = link.prev
	}
	link^ = {}
}

Sweep_Vertex :: struct {
	point:          Grid_Point,
	// In the mesh. Vertices of the mesh go from the top to the bottom. When triangles are made, it is the link in
	// the outline of the current polygon instead.
	link:           Link(Sweep_Vertex),
	above, below:   List(Sweep_Edge), // Edges which end and start here, from the left to the right.
	left, right:    ^Sweep_Edge, // The closest edges on both sides when split_crossing_edges was here.
	coverage:       f32, // Opacity. Triangles interpolate it.
	output_index:   Maybe(Vertex_Index),

	// These are only for anti-aliasing.
	partner:        ^Sweep_Vertex, // The corresponding vertex of the other ring.
	collapsed_into: ^Sweep_Vertex, // Replacement for this vertex of a ring.
	skeleton:       ^Skeleton_Vertex,
	synthetic:      bool, // Made by crossing or merging.
	pinch:          bool, // The boundary goes through this vertex more than once.
}

// Inner and outer edges are parts of rings. Connectors only improve triangles and do not change what is filled.
Edge_Kind :: enum {
	Inner,
	Outer,
	Connector,
}

Sweep_Edge :: struct {
	winding:                       i32, // 1 when the edge originally went down and -1 when it went up.
	kind:                          Edge_Kind,
	top, bottom:                   ^Sweep_Vertex, // Nil when the edge was merged into another one.
	// The original edge. Crossings are computed from it, so rounding errors do not accumulate.
	line:                          [2]Grid_Point,
	active:                        Link(Sweep_Edge), // Between edges crossed by the current horizontal line.
	above:                         Link(Sweep_Edge), // Between edges with the same bottom.
	below:                         Link(Sweep_Edge), // Between edges with the same top.
	left_poly, right_poly:         ^Poly, // Polygons on both sides.
	left_chain, right_chain:       Link(Sweep_Edge), // In the outline of polygons on both sides.
	in_left_chain, in_right_chain: bool,
}

Vertex_List :: List(Sweep_Vertex)
Edge_List :: List(Sweep_Edge)

Side :: enum {
	Left,
	Right,
}

// Polygon whose edges on one side form a chain from the top to the bottom. The other side is a single edge.
Monotone_Poly :: struct {
	side:  Side, // Side of the chain on which the polygon is.
	edges: Edge_List,
	next:  ^Monotone_Poly,
}

Poly :: struct {
	first_vertex: ^Sweep_Vertex,
	winding:      i32,
	first, last:  ^Monotone_Poly,
	next:         ^Poly,
	partner:      ^Poly, // Polygon which ends in the same vertex.
	count:        int,
}

// State of split_crossing_edges.
Sweep :: struct {
	active:  Edge_List,
	current: ^Sweep_Vertex,
}

Tessellator :: struct {
	work:        ^int,
	rule:        Path_Fill_Rule,
	edge_count:  int,
	merge_count: int, // How many merges were caused by the last change.
}

@(require_results)
charge :: proc(t: ^Tessellator) -> (ok: bool) {
	if t.work^ <= 0 do return false
	t.work^ -= 1
	return true
}

is_filled :: proc(rule: Path_Fill_Rule, winding: i32) -> bool {
	return winding % 2 != 0 if rule == .Even_Odd else winding != 0
}

// Negative when p is on the right side of the line which goes down.
orientation :: proc(from, to, p: Grid_Point) -> i64 {
	from, to, p := linalg.array_cast(from, i64), linalg.array_cast(to, i64), linalg.array_cast(p, i64)
	return linalg.cross(to - from, p - from)
}

// Whether a is above b or on the left when they have the same height.
is_before :: proc(a, b: Grid_Point) -> bool {
	return a.y < b.y || a.y == b.y && a.x < b.x
}

is_left_of :: proc(edge: ^Sweep_Edge, p: Grid_Point) -> bool {
	return orientation(edge.top.point, edge.bottom.point, p) < 0
}

is_right_of :: proc(edge: ^Sweep_Edge, p: Grid_Point) -> bool {
	return orientation(edge.top.point, edge.bottom.point, p) > 0
}

is_connected :: proc(v: ^Sweep_Vertex) -> bool {
	return v.above.first != nil || v.below.first != nil
}

mesh_append :: proc(mesh: ^Vertex_List, v: ^Sweep_Vertex) {
	list_insert(mesh, offset_of(Sweep_Vertex, link), v, mesh.last, nil)
}

mesh_append_list :: proc(mesh: ^Vertex_List, other: Vertex_List) {
	if other.first == nil do return
	if mesh.last == nil {
		mesh^ = other
		return
	}
	mesh.last.link.next = other.first
	other.first.link.prev = mesh.last
	mesh.last = other.last
}

mesh_sort :: proc(mesh: ^Vertex_List) {
	vertices: [dynamic]^Sweep_Vertex
	for v := mesh.first; v != nil; v = v.link.next do append(&vertices, v)
	slice.stable_sort_by(vertices[:], proc(a, b: ^Sweep_Vertex) -> bool {
		return is_before(a.point, b.point)
	})
	mesh^ = {}
	for v in vertices do mesh_append(mesh, v)
}

active_contains :: proc(active: ^Edge_List, edge: ^Sweep_Edge) -> bool {
	return edge.active != {} || active.first == edge
}

@(require_results)
active_insert :: proc(active: ^Edge_List, edge, prev: ^Sweep_Edge) -> (ok: bool) {
	if active_contains(active, edge) do return false
	next := prev.active.next if prev != nil else active.first
	list_insert(active, offset_of(Sweep_Edge, active), edge, prev, next)
	return true
}

active_remove :: proc(active: ^Edge_List, edge: ^Sweep_Edge) -> (ok: bool) {
	if !active_contains(active, edge) do return false
	list_remove(active, offset_of(Sweep_Edge, active), edge)
	return true
}

@(require_results)
edge_make :: proc(
	t: ^Tessellator,
	top, bottom: ^Sweep_Vertex,
	winding: i32,
	kind: Edge_Kind,
) -> (
	edge: ^Sweep_Edge,
	ok: bool,
) {
	MAX_EDGES :: 1 << 20
	if t.edge_count >= MAX_EDGES do return
	t.edge_count += 1
	edge = new(Sweep_Edge)
	edge.winding = winding
	edge.kind = kind
	edge.top, edge.bottom = top, bottom
	edge.line = {top.point, bottom.point}
	return edge, true
}

// The winding is the difference between the right and left side in the direction from one vertex to the other.
@(require_results)
connect :: proc(t: ^Tessellator, from, to: ^Sweep_Vertex, kind: Edge_Kind, winding: i32) -> (ok: bool) {
	if from.point == to.point do return true
	down := is_before(from.point, to.point)
	edge := edge_make(t, from if down else to, to if down else from, winding if down else -winding, kind) or_return
	edge_insert_below(t, edge) or_return
	edge_insert_above(t, edge) or_return
	t.merge_count = 0
	return merge_collinear_edges(t, edge, nil)
}

// Adds the edge between edges of its bottom.
@(require_results)
edge_insert_above :: proc(t: ^Tessellator, edge: ^Sweep_Edge) -> (ok: bool) {
	if !is_before(edge.top.point, edge.bottom.point) do return false
	prev: ^Sweep_Edge
	next := edge.bottom.above.first
	for next != nil && !is_right_of(next, edge.top.point) {
		charge(t) or_return
		prev, next = next, next.above.next
	}
	list_insert(&edge.bottom.above, offset_of(Sweep_Edge, above), edge, prev, next)
	return true
}

// Adds the edge between edges of its top.
@(require_results)
edge_insert_below :: proc(t: ^Tessellator, edge: ^Sweep_Edge) -> (ok: bool) {
	if !is_before(edge.top.point, edge.bottom.point) do return false
	prev: ^Sweep_Edge
	next := edge.top.below.first
	for next != nil && !is_right_of(next, edge.bottom.point) {
		charge(t) or_return
		prev, next = next, next.below.next
	}
	list_insert(&edge.top.below, offset_of(Sweep_Edge, below), edge, prev, next)
	return true
}

edge_disconnect :: proc(edge: ^Sweep_Edge) {
	list_remove(&edge.bottom.above, offset_of(Sweep_Edge, above), edge)
	list_remove(&edge.top.below, offset_of(Sweep_Edge, below), edge)
}

@(require_results)
edge_set_top :: proc(t: ^Tessellator, edge: ^Sweep_Edge, v: ^Sweep_Vertex, sweep: ^Sweep) -> (ok: bool) {
	// The direction of the edge changes, so its place on both ends can change too.
	edge_disconnect(edge)
	edge.top = v
	edge_insert_below(t, edge) or_return
	edge_insert_above(t, edge) or_return
	rewind_if_needed(t, sweep, edge) or_return
	return merge_collinear_edges(t, edge, sweep)
}

@(require_results)
edge_set_bottom :: proc(t: ^Tessellator, edge: ^Sweep_Edge, v: ^Sweep_Vertex, sweep: ^Sweep) -> (ok: bool) {
	edge_disconnect(edge)
	edge.bottom = v
	edge_insert_above(t, edge) or_return
	edge_insert_below(t, edge) or_return
	rewind_if_needed(t, sweep, edge) or_return
	return merge_collinear_edges(t, edge, sweep)
}

// Merges edges with a common end which lie on each other.
@(require_results)
merge_collinear_edges :: proc(t: ^Tessellator, edge: ^Sweep_Edge, sweep: ^Sweep) -> (ok: bool) {
	MAX_MERGES :: 64
	t.merge_count += 1
	if t.merge_count > MAX_MERGES do return false

	tops_collinear :: proc(left, right: ^Sweep_Edge) -> bool {
		if left == nil || right == nil do return false
		return(
			left.top.point == right.top.point ||
			!is_left_of(left, right.top.point) ||
			!is_right_of(right, left.top.point) \
		)
	}
	bottoms_collinear :: proc(left, right: ^Sweep_Edge) -> bool {
		if left == nil || right == nil do return false
		return(
			left.bottom.point == right.bottom.point ||
			!is_left_of(left, right.bottom.point) ||
			!is_right_of(right, left.bottom.point) \
		)
	}
	for edge.top != nil {
		charge(t) or_return
		if tops_collinear(edge.above.prev, edge) {
			merge_edges_above(t, edge.above.prev, edge, sweep) or_return
		} else if tops_collinear(edge, edge.above.next) {
			merge_edges_above(t, edge.above.next, edge, sweep) or_return
		} else if bottoms_collinear(edge.below.prev, edge) {
			merge_edges_below(t, edge.below.prev, edge, sweep) or_return
		} else if bottoms_collinear(edge, edge.below.next) {
			merge_edges_below(t, edge.below.next, edge, sweep) or_return
		} else {
			break
		}
	}
	return true
}

// Edges have the same bottom.
@(require_results)
merge_edges_above :: proc(t: ^Tessellator, a, b: ^Sweep_Edge, sweep: ^Sweep) -> (ok: bool) {
	if a.top.point == b.top.point {
		rewind(t, sweep, a.top) or_return
		b.winding += a.winding
		edge_kill(a, sweep)
		return true
	}
	upper, lower := a, b
	if !is_before(a.top.point, b.top.point) do upper, lower = b, a
	rewind(t, sweep, upper.top) or_return
	lower.winding += upper.winding
	return edge_set_bottom(t, upper, lower.top, sweep)
}

// Edges have the same top.
@(require_results)
merge_edges_below :: proc(t: ^Tessellator, a, b: ^Sweep_Edge, sweep: ^Sweep) -> (ok: bool) {
	rewind(t, sweep, a.top) or_return
	if a.bottom.point == b.bottom.point {
		b.winding += a.winding
		edge_kill(a, sweep)
		return true
	}
	shorter, longer := a, b
	if !is_before(a.bottom.point, b.bottom.point) do shorter, longer = b, a
	shorter.winding += longer.winding
	return edge_set_top(t, longer, shorter.bottom, sweep)
}

edge_kill :: proc(edge: ^Sweep_Edge, sweep: ^Sweep) {
	edge_disconnect(edge)
	if sweep != nil do active_remove(&sweep.active, edge)
	edge.top, edge.bottom = nil, nil
}

// The mesh must be sorted. Returns whether it merged any vertices.
merge_equal_vertices :: proc(t: ^Tessellator, mesh: ^Vertex_List) -> (merged: bool, ok: bool) {
	if mesh.first == nil do return false, true
	next: ^Sweep_Vertex
	for v := mesh.first.link.next; v != nil; v = next {
		next = v.link.next
		target := v.link.prev
		if v.point != target.point do continue
		merged = true
		target.coverage = max(target.coverage, v.coverage)
		target.synthetic = true
		if v.partner != nil do v.partner.partner = target
		for v.above.first != nil {
			t.merge_count = 0
			edge_set_bottom(t, v.above.first, target, nil) or_return
		}
		for v.below.first != nil {
			t.merge_count = 0
			edge_set_top(t, v.below.first, target, nil) or_return
		}
		list_remove(mesh, offset_of(Sweep_Vertex, link), v)
	}
	return merged, true
}

// Returns the sweep to the vertex. It can go even higher when edges are out of order there.
@(require_results)
rewind :: proc(t: ^Tessellator, sweep: ^Sweep, v: ^Sweep_Vertex) -> (ok: bool) {
	if sweep == nil || !is_before(v.point, sweep.current.point) do return true
	target := v
	current := sweep.current
	for current != target {
		charge(t) or_return
		current = current.link.prev
		if current == nil do return false
		for edge := current.below.first; edge != nil; edge = edge.below.next {
			charge(t) or_return
			active_remove(&sweep.active, edge) or_return
		}
		left := current.left
		for edge := current.above.first; edge != nil; edge = edge.above.next {
			charge(t) or_return
			active_insert(&sweep.active, edge, left) or_return
			left = edge
			top := edge.top
			if !is_before(top.point, target.point) do continue
			// Edges next to the vertex could be merged into other edges since then.
			left_wrong := top.left != nil && (top.left.top == nil || !is_left_of(top.left, top.point))
			right_wrong := top.right != nil && (top.right.top == nil || !is_right_of(top.right, top.point))
			if left_wrong || right_wrong do target = top
		}
	}
	sweep.current = current
	return true
}

@(require_results)
rewind_if_needed :: proc(t: ^Tessellator, sweep: ^Sweep, edge: ^Sweep_Edge) -> (ok: bool) {
	if sweep == nil do return true
	top, bottom := edge.top, edge.bottom
	if left := edge.active.prev; left != nil {
		if is_before(left.top.point, top.point) && !is_left_of(left, top.point) {
			rewind(t, sweep, left.top) or_return
		} else if is_before(top.point, left.top.point) && !is_right_of(edge, left.top.point) {
			rewind(t, sweep, top) or_return
		} else if is_before(bottom.point, left.bottom.point) && !is_left_of(left, bottom.point) {
			rewind(t, sweep, left.top) or_return
		} else if is_before(left.bottom.point, bottom.point) && !is_right_of(edge, left.bottom.point) {
			rewind(t, sweep, top) or_return
		}
	}
	if right := edge.active.next; right != nil {
		if is_before(right.top.point, top.point) && !is_right_of(right, top.point) {
			rewind(t, sweep, right.top) or_return
		} else if is_before(top.point, right.top.point) && !is_left_of(edge, right.top.point) {
			rewind(t, sweep, top) or_return
		} else if is_before(bottom.point, right.bottom.point) && !is_right_of(right, bottom.point) {
			rewind(t, sweep, right.top) or_return
		} else if is_before(right.bottom.point, bottom.point) && !is_left_of(edge, right.bottom.point) {
			rewind(t, sweep, top) or_return
		}
	}
	return true
}

@(require_results)
split_edge :: proc(t: ^Tessellator, edge: ^Sweep_Edge, v: ^Sweep_Vertex, sweep: ^Sweep) -> (split: bool, ok: bool) {
	if edge.top == nil || v == edge.top || v == edge.bottom do return false, true
	// Rounding can place the vertex above or below the edge. The new part then goes back.
	top, bottom, winding := v, edge.bottom, edge.winding
	if is_before(v.point, edge.top.point) {
		bottom, winding = edge.top, -edge.winding
		edge_set_top(t, edge, v, sweep) or_return
	} else {
		if is_before(edge.bottom.point, v.point) do top, bottom, winding = edge.bottom, v, -edge.winding
		edge_set_bottom(t, edge, v, sweep) or_return
	}
	part := edge_make(t, top, bottom, winding, edge.kind) or_return
	part.line = edge.line
	edge_insert_below(t, part) or_return
	edge_insert_above(t, part) or_return
	t.merge_count = 0
	merge_collinear_edges(t, part, sweep) or_return
	return true, true
}

// Splits neighboring edges where they cross or touch. Returns whether they did.
@(require_results)
split_crossing_pair :: proc(
	t: ^Tessellator,
	left, right: ^Sweep_Edge,
	sweep: ^Sweep,
	mesh: ^Vertex_List,
) -> (
	split: bool,
	ok: bool,
) {
	if left == nil || right == nil do return false, true

	crossing, crosses := edge_crossing(left, right)
	if !crosses {
		// One of them can still end on the other one.
		if left.top == right.top || left.bottom == right.bottom do return false, true
		edge: ^Sweep_Edge
		at: ^Sweep_Vertex
		if is_before(left.top.point, right.top.point) {
			if !is_left_of(left, right.top.point) do edge, at = left, right.top
		} else {
			if !is_right_of(right, left.top.point) do edge, at = right, left.top
		}
		if is_before(right.bottom.point, left.bottom.point) {
			if !is_left_of(left, right.bottom.point) do edge, at = left, right.bottom
		} else {
			if !is_right_of(right, left.bottom.point) do edge, at = right, left.bottom
		}
		if edge == nil do return false, true
		rewind(t, sweep, edge.top) or_return
		return split_edge(t, edge, at, sweep)
	}

	top := sweep.current
	for top != nil && is_before(crossing, top.point) {
		charge(t) or_return
		top = top.link.prev
	}

	// Crossings on an inner edge have its coverage. Crossings of two outer edges are transparent.
	coverage_along :: proc(edge: ^Sweep_Edge, p: Grid_Point) -> f32 {
		direction := grid_vector(edge.top.point, edge.bottom.point)
		at := linalg.dot(grid_vector(edge.top.point, p), direction) / linalg.length2(direction)
		from, to := f64(edge.top.coverage), f64(edge.bottom.coverage)
		return f32(from + clamp(at, 0, 1) * (to - from))
	}
	coverage: f32
	switch {
	case left.kind == .Outer && right.kind == .Outer:
	case left.kind == .Inner && right.kind != .Inner:
		coverage = coverage_along(left, crossing)
	case left.kind != .Inner && right.kind == .Inner:
		coverage = coverage_along(right, crossing)
	case:
		coverage = max(coverage_along(left, crossing), coverage_along(right, crossing))
	}

	v: ^Sweep_Vertex
	for end in ([4]^Sweep_Vertex{left.top, left.bottom, right.top, right.bottom}) {
		if end.point != crossing do continue
		v = end
		break
	}
	if v == nil {
		v = mesh_insert_sorted(t, mesh, crossing, top, coverage) or_return
		if left.top.partner != nil {
			v.synthetic = true
			if partner := bisector_partner(left, right, v); partner != nil do v.partner = partner
		}
	}

	// The vertex is rounded, so splitting changes directions of edges. They can touch vertices which were already done.
	target := top if top != nil else v
	for edge in ([2]^Sweep_Edge{left, right}) {
		moved := orientation(edge.top.point, edge.bottom.point, v.point) != 0
		if moved && is_before(edge.top.point, target.point) do target = edge.top
	}
	rewind(t, sweep, target) or_return
	_ = split_edge(t, left, v, sweep) or_return
	_ = split_edge(t, right, v, sweep) or_return
	v.coverage = max(v.coverage, coverage)
	return true, true
}

// Rounded crossing. Edges with a common end do not cross. Touching counts as crossing.
edge_crossing :: proc(a, b: ^Sweep_Edge) -> (crossing: Grid_Point, ok: bool) {
	if a.top == b.top || a.bottom == b.bottom || a.top == b.bottom || a.bottom == b.top do return
	same_sign :: proc(a, b: i64) -> bool {
		return a > 0 && b > 0 || a < 0 && b < 0
	}
	top_side := orientation(b.top.point, b.bottom.point, a.top.point)
	bottom_side := orientation(b.top.point, b.bottom.point, a.bottom.point)
	if top_side == bottom_side || same_sign(top_side, bottom_side) do return
	if same_sign(
		orientation(a.top.point, a.bottom.point, b.top.point),
		orientation(a.top.point, a.bottom.point, b.bottom.point),
	) {
		return
	}
	wide, found := line_crossing(a.line, b.line)
	if !found do wide = round_crossing(a.top.point, a.bottom.point, top_side, bottom_side)
	for i in 0 ..< 2 {
		for edge in ([2]^Sweep_Edge{a, b}) {
			from, to := edge.top.point[i], edge.bottom.point[i]
			wide[i] = clamp(wide[i], i128(min(from, to)), i128(max(from, to)))
		}
		crossing[i] = i32(wide[i])
	}
	return crossing, true
}

line_crossing :: proc(a, b: [2]Grid_Point) -> (crossing: [2]i128, ok: bool) {
	from_side, to_side := orientation(b[0], b[1], a[0]), orientation(b[0], b[1], a[1])
	if from_side == to_side do return
	return round_crossing(a[0], a[1], from_side, to_side), true
}

// Point where the distance from the other line is zero. Distances of both ends have an arbitrary unit.
round_crossing :: proc(from, to: Grid_Point, from_side, to_side: i64) -> (crossing: [2]i128) {
	numerator, denominator := i128(from_side), i128(from_side) - i128(to_side)
	if denominator < 0 do numerator, denominator = -numerator, -denominator
	for i in 0 ..< 2 {
		n := 2 * (i128(from[i]) * denominator + (i128(to[i]) - i128(from[i])) * numerator) + denominator
		crossing[i] = n / (2 * denominator)
		if n % (2 * denominator) < 0 do crossing[i] -= 1
	}
	return
}

// Returns the existing vertex when there is one at p. Starts searching at the given vertex, which can be nil.
@(require_results)
mesh_insert_sorted :: proc(
	t: ^Tessellator,
	mesh: ^Vertex_List,
	p: Grid_Point,
	near: ^Sweep_Vertex,
	coverage: f32,
) -> (
	v: ^Sweep_Vertex,
	ok: bool,
) {
	prev := near
	for prev != nil && is_before(p, prev.point) {
		charge(t) or_return
		prev = prev.link.prev
	}
	next := prev.link.next if prev != nil else mesh.first
	for next != nil && is_before(next.point, p) {
		charge(t) or_return
		prev, next = next, next.link.next
	}
	if prev != nil && prev.point == p do return prev, true
	if next != nil && next.point == p do return next, true
	v = vertex_make(p, coverage)
	list_insert(mesh, offset_of(Sweep_Vertex, link), v, prev, next)
	return v, true
}

vertex_make :: proc(p: Grid_Point, coverage: f32) -> ^Sweep_Vertex {
	v := new(Sweep_Vertex)
	v.point = p
	v.coverage = coverage
	return v
}

// The closest active edges on both sides of edges above the vertex.
@(require_results)
enclosing_edges :: proc(
	t: ^Tessellator,
	v: ^Sweep_Vertex,
	active: ^Edge_List,
) -> (
	left: ^Sweep_Edge,
	right: ^Sweep_Edge,
	ok: bool,
) {
	if v.above.first != nil do return v.above.first.active.prev, v.above.last.active.next, true
	left = active.last
	for left != nil {
		charge(t) or_return
		if is_left_of(left, v.point) do break
		left, right = left.active.prev, left
	}
	return left, right, true
}

// After it edges meet only in vertices (Bentley-Ottmann algorithm). Returns whether it changed anything.
split_crossing_edges :: proc(t: ^Tessellator, mesh: ^Vertex_List) -> (changed: bool, ok: bool) {
	sweep := Sweep {
		current = mesh.first,
	}
	for sweep.current != nil {
		charge(t) or_return
		if !is_connected(sweep.current) {
			sweep.current = sweep.current.link.next
			continue
		}

		left, right: ^Sweep_Edge
		check: for {
			v := sweep.current
			left, right = enclosing_edges(t, v, &sweep.active) or_return
			v.left, v.right = left, right
			if v.below.first == nil {
				split := split_crossing_pair(t, left, right, &sweep, mesh) or_return
				if !split do break
				changed = true
				continue
			}
			for edge := v.below.first; edge != nil; edge = edge.below.next {
				charge(t) or_return
				if split_crossing_pair(t, left, edge, &sweep, mesh) or_return {
					changed = true
					continue check
				}
				if split_crossing_pair(t, edge, right, &sweep, mesh) or_return {
					changed = true
					continue check
				}
			}
			break
		}

		v := sweep.current
		for edge := v.above.first; edge != nil; edge = edge.above.next {
			charge(t) or_return
			active_remove(&sweep.active, edge) or_return
		}
		for edge := v.below.first; edge != nil; edge = edge.below.next {
			charge(t) or_return
			active_insert(&sweep.active, edge, left) or_return
			left = edge
		}
		sweep.current = v.link.next
	}
	return changed, true
}

// Splits the area between edges into monotone polygons (Fournier and Montuno algorithm).
@(require_results)
split_into_polys :: proc(t: ^Tessellator, mesh: Vertex_List) -> (polys: ^Poly, ok: bool) {
	poly_make :: proc(polys: ^^Poly, v: ^Sweep_Vertex, winding: i32) -> ^Poly {
		poly := new(Poly)
		poly.first_vertex = v
		poly.winding = winding
		poly.next = polys^
		polys^ = poly
		return poly
	}
	last_vertex :: proc(poly: ^Poly) -> ^Sweep_Vertex {
		return poly.last.edges.last.bottom if poly.last != nil else poly.first_vertex
	}

	active: Edge_List
	for v := mesh.first; v != nil; v = v.link.next {
		if !is_connected(v) do continue
		left, right := enclosing_edges(t, v, &active) or_return
		left_poly, right_poly: ^Poly
		if v.above.first != nil {
			left_poly = v.above.first.left_poly
			right_poly = v.above.last.right_poly
			if left_poly != nil do left_poly = poly_add_edge(t, left_poly, v.above.first, .Right) or_return
			if right_poly != nil do right_poly = poly_add_edge(t, right_poly, v.above.last, .Left) or_return
			for edge := v.above.first; edge != v.above.last; edge = edge.above.next {
				charge(t) or_return
				active_remove(&active, edge)
				if edge.right_poly != nil do _ = poly_add_edge(t, edge.right_poly, edge, .Left) or_return
				next_poly := edge.above.next.left_poly
				if next_poly != nil && next_poly != edge.right_poly {
					_ = poly_add_edge(t, next_poly, edge, .Right) or_return
				}
			}
			active_remove(&active, v.above.last)
			if v.below.first == nil && left_poly != nil && right_poly != nil && left_poly != right_poly {
				if left_poly.partner != nil || right_poly.partner != nil do return
				left_poly.partner = right_poly
				right_poly.partner = left_poly
			}
		} else {
			if left != nil do left_poly = left.right_poly
			if right != nil do right_poly = right.left_poly
		}
		if v.below.first == nil do continue

		if v.above.first == nil && left_poly != nil && right_poly != nil {
			// The vertex splits a polygon. Connect it with the last vertex of the polygon.
			if left_poly == right_poly {
				if left_poly.last != nil && left_poly.last.side == .Left {
					left_poly = poly_make(&polys, last_vertex(left_poly), left_poly.winding)
					left.right_poly = left_poly
				} else {
					right_poly = poly_make(&polys, last_vertex(right_poly), right_poly.winding)
					right.left_poly = right_poly
				}
			}
			join := edge_make(t, last_vertex(left_poly), v, 1, .Inner) or_return
			left_poly = poly_add_edge(t, left_poly, join, .Right) or_return
			right_poly = poly_add_edge(t, right_poly, join, .Left) or_return
		}
		v.below.first.left_poly = left_poly
		active_insert(&active, v.below.first, left) or_return
		for edge := v.below.first; edge != v.below.last; edge = edge.below.next {
			charge(t) or_return
			next := edge.below.next
			active_insert(&active, next, edge) or_return
			winding := edge.winding
			if edge.left_poly != nil do winding += edge.left_poly.winding
			if winding != 0 {
				edge.right_poly = poly_make(&polys, v, winding)
				next.left_poly = edge.right_poly
			}
		}
		v.below.last.right_poly = right_poly
	}
	return polys, true
}

// Adds an edge which has the polygon on the given side. Returns the polygon which continues under the edge.
@(require_results)
poly_add_edge :: proc(
	t: ^Tessellator,
	poly: ^Poly,
	edge: ^Sweep_Edge,
	side: Side,
) -> (
	continues: ^Poly,
	ok: bool,
) {
	monotone_add_edge :: proc(monotone: ^Monotone_Poly, edge: ^Sweep_Edge) -> bool {
		if monotone.side == .Left {
			if edge.in_left_chain do return false
			edge.in_left_chain = true
			list_insert(&monotone.edges, offset_of(Sweep_Edge, left_chain), edge, monotone.edges.last, nil)
		} else {
			if edge.in_right_chain do return false
			edge.in_right_chain = true
			list_insert(&monotone.edges, offset_of(Sweep_Edge, right_chain), edge, monotone.edges.last, nil)
		}
		return true
	}

	if side == .Left && edge.in_left_chain || side == .Right && edge.in_right_chain do return poly, true
	partner := poly.partner
	if partner != nil do poly.partner, partner.partner = nil, nil

	last := poly.last
	edge := edge
	if last == nil {
		poly.count += 2
	} else {
		last_bottom := last.edges.last.bottom
		if edge.bottom == last_bottom do return poly, true
		poly.count += 1
		if side == last.side do return poly, monotone_add_edge(last, edge)
		// The chain moves to the other side. Close the current part and start another one.
		edge = edge_make(t, last_bottom, edge.bottom, 1, .Inner) or_return
		monotone_add_edge(last, edge) or_return
		if partner != nil {
			_ = poly_add_edge(t, partner, edge, side) or_return
			return partner, true
		}
	}
	monotone := new(Monotone_Poly)
	monotone.side = side
	monotone_add_edge(monotone, edge) or_return
	if last != nil {
		last.next = monotone
	} else {
		poly.first = monotone
	}
	poly.last = monotone
	return poly, true
}

Output :: struct {
	vertices: [dynamic]Vertex,
	indices:  [dynamic]Vertex_Index,
	color:    Color_PMA,
	origin:   Point_Physical, // Position of {0, 0} from the grid.
	rotated:  bool, // The grid is rotated by 90 degrees.
}

output_monotone_poly :: proc(o: ^Output, monotone: ^Monotone_Poly) {
	outline: Vertex_List
	mesh_append(&outline, monotone.edges.first.top)
	count := 1
	for edge := monotone.edges.first; edge != nil; count += 1 {
		if monotone.side == .Right {
			mesh_append(&outline, edge.bottom)
			edge = edge.right_chain.next
		} else {
			list_insert(&outline, offset_of(Sweep_Vertex, link), edge.bottom, nil, outline.first)
			edge = edge.left_chain.next
		}
	}
	// Cut off convex corners until only a triangle remains.
	v := outline.first.link.next
	for v != outline.last {
		prev, next := v.link.prev, v.link.next
		if count > 3 && orientation(prev.point, v.point, next.point) < 0 {
			v = next
			continue
		}
		output_triangle(o, prev, v, next)
		if count == 3 do return
		count -= 1
		prev.link.next = next
		next.link.prev = prev
		v = next if prev == outline.first else prev
	}
}

output_triangle :: proc(o: ^Output, a, b, c: ^Sweep_Vertex) {
	area := orientation(a.point, b.point, c.point)
	if area == 0 do return
	corners := [3]^Sweep_Vertex{a, b, c} if area < 0 else {a, c, b}
	for v in corners {
		index, exists := v.output_index.?
		if !exists {
			index = Vertex_Index(len(o.vertices))
			v.output_index = index
			p := Grid_Point{v.point.y, -v.point.x} if o.rotated else v.point
			pos := o.origin + Point_Physical{f32(p.x), f32(p.y)} / GRID
			coverage := Color_PMA(u8(math.round(clamp(v.coverage, 0, 1) * 255)))
			append(&o.vertices, Vertex{pos = pos, col = color_pma_multiply(o.color, coverage)})
		}
		append(&o.indices, index)
	}
}

// Anti-aliasing.

// The distance of both rings from the boundary.
RING_OFFSET :: 0.5 * GRID

// The effect of a corner on opacity ends this far from it.
CORNER_RADIUS :: 0.5 * math.SQRT_TWO * GRID

// Vertices of both rings which belong to each other. The boundary goes through the vertex between them.
Ring_Entry :: struct {
	inner, outer: ^Sweep_Vertex,
	vertex:       Grid_Point,
	lift:         f64, // Added to the opacity 0.5 at the vertex.
}

// Part of the boundary. The filled area is on its right side.
Boundary_Edge :: struct {
	from, to: ^Sweep_Vertex,
	link:     Link(Boundary_Edge),
}

Boundary :: List(Boundary_Edge)

grid_vector :: proc(from, to: Grid_Point) -> Vec {
	return linalg.array_cast(to, f64) - linalg.array_cast(from, f64)
}

// Rounds only the offset, so the result does not depend on the position of the shape. Fails far outside of the shape.
grid_offset :: proc(p: Grid_Point, offset: Vec) -> (result: Grid_Point, ok: bool) {
	MAX_COORDINATE :: 1 << 24
	for i in 0 ..< 2 {
		value := f64(p[i]) + math.round(offset[i])
		if !(abs(value) <= MAX_COORDINATE) do return
		result[i] = i32(value)
	}
	return result, true
}

// Returns the point with given distances from two lines through zero. Normals must have length 1.
solve_lines :: proc(normal_a: Vec, distance_a: f64, normal_b: Vec, distance_b: f64) -> (p: Vec, ok: bool) {
	determinant := linalg.cross(normal_a, normal_b)
	if determinant == 0 do return
	x := distance_a * normal_b.y - distance_b * normal_a.y
	y := normal_a.x * distance_b - normal_b.x * distance_a
	return {x / determinant, y / determinant}, true
}

// Replaces the boundary of the filled area by rings. When rings do not overlap, triangles between them are in ramps.
// Otherwise polygons contain them. Polygons are filled when their winding is not zero.
@(require_results)
make_rings :: proc(t: ^Tessellator, mesh: Vertex_List) -> (polys: ^Poly, ramps: [][3]^Sweep_Vertex, ok: bool) {
	// Remove edges which do not separate filled and empty areas. Change winding of others to winding on their right.
	active: Edge_List
	for v := mesh.first; v != nil; v = v.link.next {
		if !is_connected(v) do continue
		prev, _ := enclosing_edges(t, v, &active) or_return
		prev_filled := prev != nil && is_filled(t.rule, prev.winding)
		next: ^Sweep_Edge
		for edge := v.above.first; edge != nil; edge = next {
			charge(t) or_return
			next = edge.above.next
			active_remove(&active, edge) or_return
			filled := is_filled(t.rule, edge.winding)
			if filled == prev_filled do edge_disconnect(edge)
			prev_filled = filled
		}
		for edge := v.below.first; edge != nil; edge = edge.below.next {
			charge(t) or_return
			if prev != nil do edge.winding += prev.winding
			active_insert(&active, edge, prev) or_return
			prev = edge
		}
	}

	for v := mesh.first; v != nil; v = v.link.next {
		charge(t) or_return
		count: int
		for edge := v.above.first; edge != nil; edge = edge.above.next do count += 1
		for edge := v.below.first; edge != nil; edge = edge.below.next do count += 1
		v.pinch = count > 2
	}

	inner_mesh, outer_mesh: Vertex_List
	rings: [dynamic][]Ring_Entry
	overlaps: bool
	for v := mesh.first; v != nil; v = v.link.next {
		for v.below.first != nil {
			// Walk along the boundary with the filled area on the right.
			boundary: Boundary
			edge := v.below.first
			down := is_filled(t.rule, edge.winding)
			start := edge.top if down else edge.bottom
			for {
				charge(t) or_return
				top, bottom := edge.top, edge.bottom
				boundary_insert(&boundary, top if down else bottom, bottom if down else top, boundary.last)
				next: ^Sweep_Edge
				next_down: bool
				if down {
					switch {
					case edge.above.next != nil:
						next, next_down = edge.above.next, false
					case bottom.below.last != nil:
						next, next_down = bottom.below.last, true
					case:
						next, next_down = edge.above.prev, false
					}
				} else {
					switch {
					case edge.below.prev != nil:
						next, next_down = edge.below.prev, true
					case top.above.first != nil:
						next, next_down = top.above.first, false
					case:
						next, next_down = edge.below.next, true
					}
				}
				edge_disconnect(edge)
				if next == nil do break
				edge, down = next, next_down
				if (edge.top if down else edge.bottom) == start do break
			}
			boundary_simplify(t, &boundary) or_return
			ring := ring_make(t, boundary, &inner_mesh, &outer_mesh, &overlaps) or_return
			if len(ring) > 0 do append(&rings, ring)
		}
	}

	mesh_sort(&inner_mesh)
	mesh_sort(&outer_mesh)
	// The inner ring often has shared vertices, they alone are not a problem.
	merge_equal_vertices(t, &inner_mesh) or_return
	changed := merge_equal_vertices(t, &outer_mesh) or_return
	overlaps ||= changed
	changed = split_crossing_edges(t, &inner_mesh) or_return
	overlaps ||= changed
	changed = split_crossing_edges(t, &outer_mesh) or_return
	overlaps ||= changed
	changed = collapse_overlaps(t, &inner_mesh, .Inner) or_return
	overlaps ||= changed
	changed = collapse_overlaps(t, &outer_mesh, .Outer) or_return
	overlaps ||= changed

	if !overlaps {
		triangles: [dynamic][3]^Sweep_Vertex
		for ring in rings {
			for entry, i in ring {
				charge(t) or_return
				ramp_add_segment(entry, ring[(i + 1) % len(ring)], &triangles) or_return
			}
		}
		polys = split_into_polys(t, inner_mesh) or_return
		return polys, triangles[:], true
	}

	// Connect partners, so no triangle between rings has all vertices transparent.
	for ring_mesh in ([2]Vertex_List{outer_mesh, inner_mesh}) {
		for v := ring_mesh.first; v != nil; v = v.link.next {
			charge(t) or_return
			if v.partner == nil do continue
			target := v.partner.collapsed_into if v.partner.collapsed_into != nil else v.partner
			// Ignore vertices which are not in any mesh.
			if target.link == {} || v.link == {} do continue
			connect(t, v, target, .Connector, 0) or_return
			v.partner.partner = nil
			v.partner = nil
		}
	}
	mesh_append_list(&outer_mesh, inner_mesh)
	mesh_sort(&outer_mesh)
	merge_equal_vertices(t, &outer_mesh) or_return
	split_crossing_edges(t, &outer_mesh) or_return
	polys = split_into_polys(t, outer_mesh) or_return
	return polys, nil, true
}

boundary_insert :: proc(boundary: ^Boundary, from, to: ^Sweep_Vertex, prev: ^Boundary_Edge) -> ^Boundary_Edge {
	edge := new(Boundary_Edge)
	edge.from, edge.to = from, to
	next := prev.link.next if prev != nil else boundary.first
	list_insert(boundary, offset_of(Boundary_Edge, link), edge, prev, next)
	return edge
}

boundary_remove :: proc(boundary: ^Boundary, edge: ^Boundary_Edge) {
	list_remove(boundary, offset_of(Boundary_Edge, link), edge)
}

// Removes vertices in corners which are too sharp. Rings would be wrong there.
@(require_results)
boundary_simplify :: proc(t: ^Tessellator, boundary: ^Boundary) -> (ok: bool) {
	// Whether the vertex is within a quarter of a pixel from the line through the edge.
	is_close :: proc(edge: ^Boundary_Edge, v: ^Sweep_Vertex) -> bool {
		DISTANCE :: GRID / 4
		if v == edge.from || v == edge.to do return true
		side := i128(orientation(edge.from.point, edge.to.point, v.point))
		length2 := linalg.length2(linalg.array_cast(edge.to.point, i64) - linalg.array_cast(edge.from.point, i64))
		return side * side <= DISTANCE * DISTANCE * i128(length2)
	}
	turns_back :: proc(a, b: ^Boundary_Edge) -> bool {
		return linalg.dot(grid_vector(a.from.point, a.to.point), grid_vector(b.from.point, b.to.point)) < 0
	}

	original: [dynamic]Boundary_Edge
	for edge := boundary.first; edge != nil; edge = edge.link.next do append(&original, edge^)

	prev, edge := boundary.last, boundary.first
	for edge != nil {
		charge(t) or_return
		if prev.from == edge.to {
			if prev == edge do return false
			boundary_remove(boundary, prev)
			boundary_remove(boundary, edge)
			prev, edge = boundary.last, boundary.first
		} else if turns_back(prev, edge) && (is_close(edge, prev.from) || is_close(prev, edge.to)) {
			join := boundary_insert(boundary, prev.from, edge.to, edge)
			boundary_remove(boundary, prev)
			boundary_remove(boundary, edge)
			if join.link.prev != nil && join.link.next != nil {
				prev, edge = join.link.prev, join
			} else {
				prev, edge = boundary.last, boundary.first
			}
		} else {
			prev, edge = edge, edge.link.next
		}
	}
	if boundary.first != nil && boundary.first.link.next != nil && boundary.first.link.next != boundary.last {
		return true
	}

	// Nothing remained. Keep the original when its area is at least one pixel.
	double_area: i128
	for e in original do double_area += i128(orientation({}, e.from.point, e.to.point))
	if abs(double_area) >= 2 * GRID * GRID {
		boundary^ = {}
		for e in original do boundary_insert(boundary, e.from, e.to, boundary.last)
	}
	return true
}

// Adds vertices and edges of rings around the boundary to meshes. When the boundary is so thin that the whole inner
// ring would be inside out, it is replaced by a single vertex. Then the returned ring is empty.
@(require_results)
ring_make :: proc(
	t: ^Tessellator,
	boundary: Boundary,
	inner_mesh, outer_mesh: ^Vertex_List,
	overlaps: ^bool,
) -> (
	ring: []Ring_Entry,
	ok: bool,
) {
	// Whether the part of the ring goes in the other direction than the edge.
	goes_back :: proc(from, to: Grid_Point, edge: ^Boundary_Edge) -> bool {
		return is_before(from, to) != is_before(edge.from.point, edge.to.point)
	}

	if boundary.first == nil || boundary.first.link.next == nil || boundary.first.link.next == boundary.last {
		return nil, true
	}
	entries: [dynamic]Ring_Entry
	inner_vertices: Vertex_List
	inner_inverted, outer_inverted := true, true
	first_inner, first_outer, last_inner, last_outer: Grid_Point // Without shortening of long corners.
	prev := boundary.last
	for edge := boundary.first; edge != nil; edge = edge.link.next {
		defer prev = edge
		charge(t) or_return
		corner := ring_corner(prev, edge) or_continue
		for i in 0 ..< corner.count {
			// On one side of a sharp corner is only one vertex.
			entry := Ring_Entry {
				vertex = edge.from.point,
				lift   = corner.lift,
			}
			shared_inner := i == 1 && corner.inner[0] == corner.inner[1]
			shared_outer := i == 1 && corner.outer[0] == corner.outer[1]
			if shared_inner {
				entry.inner = entries[len(entries) - 1].inner
			} else {
				entry.inner = vertex_make(corner.inner[i], corner.inner_coverage)
				mesh_append(&inner_vertices, entry.inner)
			}
			if shared_outer {
				entry.outer = entries[len(entries) - 1].outer
			} else {
				entry.outer = vertex_make(corner.outer[i], corner.outer_coverage)
				mesh_append(outer_mesh, entry.outer)
			}
			if !shared_inner do entry.inner.partner = entry.outer
			if !shared_outer do entry.outer.partner = entry.inner

			inner, outer := corner.long_inner[i], corner.long_outer[i]
			if len(entries) == 0 {
				first_inner, first_outer = inner, outer
			} else if i == 0 {
				inner_inverted &&= goes_back(last_inner, inner, prev)
				outer_inverted &&= goes_back(last_outer, outer, prev)
			}
			last_inner, last_outer = inner, outer
			append(&entries, entry)
		}
	}
	if len(entries) == 0 do return nil, true
	inner_inverted &&= goes_back(last_inner, first_inner, boundary.last)
	outer_inverted &&= goes_back(last_outer, first_outer, boundary.last)
	outer_winding: i32 = -1 if outer_inverted else 1

	if inner_inverted {
		// The amount of color stays the same, but it is spread over the area of the outer ring.
		origin := boundary.first.from.point
		area, outer_area: i128
		for edge := boundary.first; edge != nil; edge = edge.link.next {
			area += i128(orientation(origin, edge.from.point, edge.to.point))
		}
		center: Vec
		length: f64
		for entry, i in entries {
			next := entries[(i + 1) % len(entries)]
			outer_area += i128(orientation(origin, entry.outer.point, next.outer.point))
			from, to := grid_vector(origin, entry.inner.point), grid_vector(origin, next.inner.point)
			l := linalg.length(to - from)
			center += l * (from + to) / 2
			length += l
		}
		if area == 0 || outer_area == 0 do return nil, true
		offset := center * (1 / length) if length > 0 else grid_vector(origin, entries[0].inner.point)
		p, p_ok := grid_offset(origin, offset)
		if !p_ok do return nil, true
		v := vertex_make(p, f32(clamp(3 * abs(f64(area)) / abs(f64(outer_area)), 0, 1)))
		mesh_append(outer_mesh, v)
		for entry in entries do entry.inner.collapsed_into = v
		for entry, i in entries {
			charge(t) or_return
			connect(t, entry.outer, entries[(i + 1) % len(entries)].outer, .Outer, outer_winding) or_return
		}
		overlaps^ = true
		return nil, true
	}

	// The sum of windings is 1 between rings and -1 inside. Other values are only where rings overlap.
	mesh_append_list(inner_mesh, inner_vertices)
	for entry, i in entries {
		charge(t) or_return
		next := entries[(i + 1) % len(entries)]
		inner := grid_vector(entry.inner.point, next.inner.point)
		outer := grid_vector(entry.outer.point, next.outer.point)
		if linalg.dot(inner, outer) < 0 do overlaps^ = true
		connect(t, entry.inner, next.inner, .Inner, -2) or_return
		connect(t, entry.outer, next.outer, .Outer, outer_winding) or_return
	}
	return entries[:], true
}

Ring_Corner :: struct {
	count:                          int,
	inner, outer:                   [2]Grid_Point,
	long_inner, long_outer:         [2]Grid_Point, // Before shortening.
	inner_coverage, outer_coverage: f32,
	lift:                           f64,
}

// Returns vertices of rings between two parts of the boundary. Fails when none are needed.
ring_corner :: proc(prev, edge: ^Boundary_Edge) -> (corner: Ring_Corner, ok: bool) {
	v := edge.from.point
	incoming_exact := linalg.array_cast(prev.to.point, i64) - linalg.array_cast(prev.from.point, i64)
	outgoing_exact := linalg.array_cast(edge.to.point, i64) - linalg.array_cast(edge.from.point, i64)
	dot, cross := linalg.dot(incoming_exact, outgoing_exact), linalg.cross(incoming_exact, outgoing_exact)
	incoming_length2, outgoing_length2 := linalg.length2(incoming_exact), linalg.length2(outgoing_exact)
	if incoming_length2 == 0 || outgoing_length2 == 0 do return
	// The direction is almost the same, sine of the angle is less than 2^-16.
	if dot > 0 && i128(cross) * i128(cross) <= (i128(incoming_length2) * i128(outgoing_length2) - 1) >> 32 do return

	incoming_length, outgoing_length := math.sqrt(f64(incoming_length2)), math.sqrt(f64(outgoing_length2))
	incoming := linalg.array_cast(incoming_exact, f64) / incoming_length
	outgoing := linalg.array_cast(outgoing_exact, f64) / outgoing_length
	// Normals point inside.
	incoming_normal, outgoing_normal := Vec{incoming.y, -incoming.x}, Vec{outgoing.y, -outgoing.x}
	normal_sum := incoming_normal + outgoing_normal
	cosine := linalg.dot(incoming, outgoing)
	corner.inner_coverage = 1

	if dot > 0 {
		offset := normal_sum * (RING_OFFSET / (1 + cosine))
		inner := grid_offset(v, offset) or_return
		outer := grid_offset(v, -offset) or_return
		corner.count = 1
		corner.inner, corner.outer = inner, outer
		corner.long_inner, corner.long_outer = inner, outer

		// Exactly at the vertex the opacity depends on the angle.
		turn := math.atan2(abs(linalg.cross(incoming, outgoing)), cosine)
		angle := math.PI + turn if cross > 0 else math.PI - turn
		lift := angle / math.TAU - 0.5
		if abs(lift) >= 1.0 / 32 {
			shorter := min(incoming_length, outgoing_length)
			corner.lift = lift * min(1, shorter / (2 * CORNER_RADIUS))
		}
		return corner, true
	}

	// The corner is sharp, so it is cut off outside. Inside is one vertex where moved edges meet.
	sum_length := linalg.length(normal_sum)
	if cross == 0 || !(sum_length > 0) do return
	bisector := normal_sum * (1 / sum_length)
	concave := cross > 0
	distance: f64 = RING_OFFSET if concave else -RING_OFFSET
	// Where the boundary touches itself, the cut must be closer. Otherwise it would get to the other side.
	cut_distance := RING_OFFSET / 8 if !concave && edge.from.pinch else distance
	first_offset := solve_lines(bisector, cut_distance, incoming_normal, distance) or_return
	second_offset := solve_lines(bisector, cut_distance, outgoing_normal, distance) or_return
	direction := bisector * (-1 if concave else 1)
	long_distance := RING_OFFSET * sum_length / (1 + cosine)
	short_distance := long_distance
	if cosine < -0.97 {
		// The vertex would be too far, so keep it next to both edges.
		if along := linalg.dot(incoming, direction); along < 0 {
			short_distance = min(short_distance, incoming_length / -along)
		}
		if along := linalg.dot(outgoing, direction); along > 0 {
			short_distance = min(short_distance, outgoing_length / along)
		}
	}
	opposite_offset := direction * short_distance
	opposite := grid_offset(v, opposite_offset) or_return
	first := grid_offset(v, first_offset) or_return
	second := grid_offset(v, second_offset) or_return
	long_opposite, long_ok := grid_offset(v, direction * min(long_distance, 1 << 23))
	if !long_ok do long_opposite = opposite

	corner.count = 2
	incoming_coverage := clamp(0.5 + linalg.dot(incoming_normal, opposite_offset) / GRID, 0, 1)
	outgoing_coverage := clamp(0.5 + linalg.dot(outgoing_normal, opposite_offset) / GRID, 0, 1)
	if concave {
		corner.inner, corner.outer = {first, second}, opposite
		corner.long_inner, corner.long_outer = {first, second}, long_opposite
		if short_distance < long_distance do corner.outer_coverage = f32(max(incoming_coverage, outgoing_coverage))
	} else {
		corner.inner, corner.outer = opposite, {first, second}
		corner.long_inner, corner.long_outer = long_opposite, {first, second}
		if short_distance < long_distance {
			corner.inner_coverage = f32(clamp(incoming_coverage + outgoing_coverage - 1, 0, 1))
		}
	}
	return corner, true
}

// Adds triangles between rings. When some end has lift, there is a line along the boundary between them.
@(require_results)
ramp_add_segment :: proc(start, end: Ring_Entry, triangles: ^[dynamic][3]^Sweep_Vertex) -> (ok: bool) {
	if start.lift == 0 && end.lift == 0 {
		append(triangles, [3]^Sweep_Vertex{start.outer, end.outer, end.inner})
		append(triangles, [3]^Sweep_Vertex{start.outer, end.inner, start.inner})
		return true
	}
	line: [4]^Sweep_Vertex
	count: int
	direction := grid_vector(start.vertex, end.vertex)
	length := linalg.length(direction)
	is_long := length >= 2 * CORNER_RADIUS
	step := direction * (CORNER_RADIUS / length)
	if start.lift != 0 {
		line[count] = vertex_make(start.vertex, f32(0.5 + start.lift))
		count += 1
		if is_long {
			line[count] = vertex_make(grid_offset(start.vertex, step) or_return, 0.5)
			count += 1
		}
	}
	if end.lift != 0 {
		if is_long {
			line[count] = vertex_make(grid_offset(end.vertex, -step) or_return, 0.5)
			count += 1
		}
		line[count] = vertex_make(end.vertex, f32(0.5 + end.lift))
		count += 1
	}
	last := count - 1
	if start.lift == 0 do append(triangles, [3]^Sweep_Vertex{start.outer, line[0], start.inner})
	if end.lift == 0 do append(triangles, [3]^Sweep_Vertex{end.outer, end.inner, line[last]})
	middle := last - 1 if end.lift != 0 && last > 0 else last
	append(triangles, [3]^Sweep_Vertex{start.outer, end.outer, line[middle]})
	append(triangles, [3]^Sweep_Vertex{start.inner, line[middle], end.inner})
	for i in 0 ..< last {
		entry := start if i < middle else end
		append(triangles, [3]^Sweep_Vertex{entry.outer, line[i + 1], line[i]})
		append(triangles, [3]^Sweep_Vertex{entry.inner, line[i], line[i + 1]})
	}
	return true
}

// Skeleton of an area where a ring overlaps itself. Vertices move from the ring in the direction of the other ring until
// they meet.
Skeleton_Vertex :: struct {
	vertex:     ^Sweep_Vertex,
	partner:    ^Sweep_Vertex, // The end of the movement, one pixel from the ring.
	prev, next: ^Skeleton_Edge,
}

Skeleton_Edge :: struct {
	edge:       ^Sweep_Edge, // Nil after both ends met.
	prev, next: ^Skeleton_Vertex,
	event:      ^Collapse_Event,
}

// Both ends of an edge meet.
Collapse_Event :: struct {
	edge:     ^Skeleton_Edge, // Nil when the event is no longer valid.
	point:    Grid_Point,
	coverage: f32,
	order:    f32, // The lowest is the first.
	ends:     [2]Grid_Point, // Decide the order of events with the same order and point.
}

// Finds areas where the ring overlaps itself and replaces them by their skeletons. Returns whether there were any.
@(require_results)
collapse_overlaps :: proc(t: ^Tessellator, mesh: ^Vertex_List, ring: Edge_Kind) -> (found: bool, ok: bool) {
	is_overlap_edge :: proc(edge: ^Sweep_Edge) -> bool {
		#partial switch edge.kind {
		case .Outer:
			return edge.winding != 0 && edge.winding != 1
		case .Inner:
			return edge.winding != 0 && edge.winding != -2
		}
		return false
	}
	skeleton_vertex :: proc(v: ^Sweep_Vertex) -> ^Skeleton_Vertex {
		if v.skeleton == nil do v.skeleton = new_clone(Skeleton_Vertex{vertex = v, partner = v.partner})
		return v.skeleton
	}

	edges: [dynamic]^Skeleton_Edge
	active: Edge_List
	for v := mesh.first; v != nil; v = v.link.next {
		if !is_connected(v) do continue
		left, _ := enclosing_edges(t, v, &active) or_return
		prev: ^Sweep_Edge
		for edge := v.above.last; edge != nil && edge != left; edge = prev {
			charge(t) or_return
			prev = edge.above.prev if edge.above.prev != nil else left
			active_remove(&active, edge) or_return
			left_overlaps := prev != nil && is_overlap_edge(prev)
			right_overlaps := is_overlap_edge(edge)
			on_outside := edge.kind == .Outer && (prev == nil || prev.winding == 0 || edge.winding == 0)
			if prev != nil do edge.winding -= prev.winding
			if left_overlaps && right_overlaps {
				edge_disconnect(edge)
			} else if left_overlaps || right_overlaps {
				s := new(Skeleton_Edge)
				s.edge = edge
				s.prev = skeleton_vertex(edge.bottom if edge.winding < 0 else edge.top)
				s.next = skeleton_vertex(edge.top if edge.winding < 0 else edge.bottom)
				s.prev.next = s
				s.next.prev = s
				append(&edges, s)
				if on_outside {
					edge.winding = -1 if edge.winding < 0 else 1
				} else {
					edge_disconnect(edge)
				}
			}
		}
		prev = left
		for edge := v.below.first; edge != nil; edge = edge.below.next {
			charge(t) or_return
			if prev != nil do edge.winding += prev.winding
			active_insert(&active, edge, prev) or_return
			prev = edge
		}
	}
	if len(edges) == 0 do return false, true

	events: pq.Priority_Queue(^Collapse_Event)
	pq.init(&events, proc(a, b: ^Collapse_Event) -> bool {
		if a.order != b.order do return a.order < b.order
		if a.point != b.point do return is_before(a.point, b.point)
		if a.ends[0] != b.ends[0] do return is_before(a.ends[0], b.ends[0])
		return is_before(a.ends[1], b.ends[1])
	}, pq.default_swap_proc(^Collapse_Event))
	for s in edges do skeleton_add_event(&events, s, ring)
	for pq.len(events) > 0 {
		charge(t) or_return
		event := pq.pop(&events)
		if event.edge == nil || event.edge.edge == nil do continue
		collapsed := event.edge
		prev, next := collapsed.prev.vertex, collapsed.next.vertex
		prev_edge, next_edge := collapsed.prev.prev, collapsed.next.next
		if prev_edge == nil || next_edge == nil || prev_edge.edge == nil || next_edge.edge == nil do continue

		target := mesh_insert_sorted(t, mesh, event.point, prev, event.coverage) or_return
		target.synthetic = true
		joined := new_clone(Skeleton_Vertex{vertex = target, prev = prev_edge, next = next_edge})
		collapsed.edge = nil
		skeleton_connect(t, prev, target) or_return
		skeleton_connect(t, next, target) or_return
		prev_edge.next = joined
		next_edge.prev = joined
		if prev_edge.event != nil do prev_edge.event.edge = nil
		if next_edge.event != nil do next_edge.event.edge = nil
		if prev_edge.prev == next_edge.next {
			skeleton_connect(t, prev_edge.prev.vertex, target) or_return
			prev_edge.edge = nil
			next_edge.edge = nil
			continue
		}
		joined.partner = bisector_partner(prev_edge.edge, next_edge.edge, target)
		if joined.partner != nil {
			skeleton_add_event(&events, prev_edge, ring)
			skeleton_add_event(&events, next_edge, ring)
		} else {
			skeleton_add_event_along(&events, prev_edge, prev_edge.prev, target, ring)
			skeleton_add_event_along(&events, next_edge, next_edge.next, target, ring)
		}
	}
	for s in edges {
		if s.edge != nil do connect(t, s.prev.vertex, s.next.vertex, .Connector, 0) or_return
	}
	return true, true
}

@(require_results)
skeleton_connect :: proc(t: ^Tessellator, v, target: ^Sweep_Vertex) -> (ok: bool) {
	if v == target do return true
	if v.synthetic do return connect(t, v, target, .Connector, 0)
	if v.partner != nil {
		v.partner.partner = target
		v.partner = nil
		v.collapsed_into = target
	}
	return true
}

// Vertex where a crossing of ring edges ends when edges move by one pixel. Nil when edges are almost parallel.
bisector_partner :: proc(a, b: ^Sweep_Edge, v: ^Sweep_Vertex) -> ^Sweep_Vertex {
	offset, offset_ok := bisector_offset(a, b, v.point)
	if !offset_ok do return nil
	p, p_ok := grid_offset(v.point, offset)
	if !p_ok do return nil
	return vertex_make(p, 1 if a.kind == .Outer else 0)
}

// Normal in the direction in which the edge moves.
edge_normal :: proc(edge: ^Sweep_Edge) -> Vec {
	d := grid_vector(edge.top.point, edge.bottom.point)
	d = linalg.normalize(d)
	return {d.y, -d.x} if edge.winding > 0 else {-d.y, d.x}
}

bisector_offset :: proc(a, b: ^Sweep_Edge, p: Grid_Point) -> (offset: Vec, ok: bool) {
	if a.top == nil || b.top == nil do return
	a_normal, b_normal := edge_normal(a), edge_normal(b)
	same_side: f64 = 1 if (a.winding > 0) == (b.winding > 0) else -1
	if linalg.dot(a_normal, b_normal) * same_side > 0.999 do return
	a_distance := GRID - linalg.dot(a_normal, grid_vector(a.top.point, p))
	b_distance := GRID - linalg.dot(b_normal, grid_vector(b.top.point, p))
	return solve_lines(a_normal, a_distance, b_normal, b_distance)
}

// Position of the vertex relative to the top of the edge after the edge moved by time pixels.
skeleton_position :: proc(v: ^Skeleton_Vertex, edge: ^Sweep_Edge, time: f64) -> (position: Vec, ok: bool) {
	if v.prev == nil || v.next == nil || v.prev.edge == nil || v.next.edge == nil do return
	start := grid_vector(edge.top.point, v.vertex.point)
	start_time := linalg.dot(edge_normal(edge), start) / GRID
	offset, offset_ok := bisector_offset(v.prev.edge, v.next.edge, v.vertex.point)
	if !offset_ok || !(start_time < 1) do return start, true
	return start + (time - start_time) / (1 - start_time) * offset, true
}

// Adds an event when ends of the edge meet before they get to the other ring.
skeleton_add_event :: proc(events: ^pq.Priority_Queue(^Collapse_Event), s: ^Skeleton_Edge, ring: Edge_Kind) {
	edge := s.edge
	if edge == nil || edge.top == nil || s.prev.vertex == s.next.vertex do return
	direction := grid_vector(edge.top.point, edge.bottom.point)
	direction = linalg.normalize(direction)
	if edge.winding < 0 do direction = -direction
	positions: [2][2]Vec // Of both ends for time 0 and 1.
	for v, i in ([2]^Skeleton_Vertex{s.prev, s.next}) {
		for time in 0 ..< 2 {
			position, position_ok := skeleton_position(v, edge, f64(time))
			if !position_ok do return
			positions[time][i] = position
		}
	}
	length := linalg.dot(direction, positions[0][1] - positions[0][0])
	later_length := linalg.dot(direction, positions[1][1] - positions[1][0])
	if !(later_length < length) do return
	normal := edge_normal(edge)
	time := length / (length - later_length)
	for v in ([2]^Skeleton_Vertex{s.prev, s.next}) {
		time = max(time, linalg.dot(normal, grid_vector(edge.top.point, v.vertex.point)) / GRID)
	}
	if !(time <= 1) do return
	start, _ := skeleton_position(s.prev, edge, time)
	end, _ := skeleton_position(s.next, edge, time)
	p, p_ok := grid_offset(edge.top.point, (start + end) / 2)
	if !p_ok do return

	coverage := clamp(time, 0, 1)
	if ring == .Inner {
		// Both sides of a thin part take something from the opacity.
		coverage = 1 - coverage
		skeleton_push_event(events, s, p, f32(clamp(2 * coverage - 1, 0, 1)), f32(-coverage))
	} else {
		skeleton_push_event(events, s, p, f32(coverage), f32(coverage))
	}
}

// Adds an event where the movement of the vertex crosses the line through target which is parallel to the edge.
skeleton_add_event_along :: proc(
	events: ^pq.Priority_Queue(^Collapse_Event),
	s: ^Skeleton_Edge,
	v: ^Skeleton_Vertex,
	target: ^Sweep_Vertex,
	ring: Edge_Kind,
) {
	MAX_COORDINATE :: 1 << 24
	if v.partner == nil || s.edge == nil || s.edge.top == nil do return
	top, bottom := s.edge.top.point, s.edge.bottom.point
	parallel := [2]Grid_Point{target.point, target.point + bottom - top}
	crossing, crossing_ok := line_crossing(parallel, {v.vertex.point, v.partner.point})
	if !crossing_ok || abs(crossing.x) > MAX_COORDINATE || abs(crossing.y) > MAX_COORDINATE do return
	p := Grid_Point{i32(crossing.x), i32(crossing.y)}
	if is_before(p, top) || !is_before(p, bottom) do return
	skeleton_push_event(events, s, p, target.coverage, -target.coverage if ring == .Inner else target.coverage)
}

skeleton_push_event :: proc(
	events: ^pq.Priority_Queue(^Collapse_Event),
	s: ^Skeleton_Edge,
	p: Grid_Point,
	coverage, order: f32,
) {
	event := new(Collapse_Event)
	event^ = {s, p, coverage, order, {s.prev.vertex.point, s.next.vertex.point}}
	s.event = event
	pq.push(events, event)
}
