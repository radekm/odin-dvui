package dvui

import "core:math"

Vertex :: struct {
	pos: Point_Physical,
	col: Color_PMA,
	uv:  [2]f32,
}

Vertex_Index :: u32

// Every three indices are one triangle. Its vertices can go in any direction.
Triangles :: struct {
	vertices: []Vertex,
	indices:  []Vertex_Index,
	bounds:   Rect_Physical,
}

// Computes bounds. Does not copy vertices and indices.
@(require_results)
triangles_make :: proc(vertices: []Vertex, indices: []Vertex_Index) -> Triangles {
	if len(vertices) == 0 do return {}
	top_left := vertices[0].pos
	bottom_right := top_left
	for v in vertices[1:] {
		top_left = {min(top_left.x, v.pos.x), min(top_left.y, v.pos.y)}
		bottom_right = {max(bottom_right.x, v.pos.x), max(bottom_right.y, v.pos.y)}
	}
	return {vertices, indices, rect_from_points(top_left, bottom_right)}
}

// Multiplies colors of all vertices by c.
triangles_color :: proc(triangles: Triangles, c: Color) {
	if c == WHITE do return
	pma := color_to_pma(c)
	for &v in triangles.vertices do v.col = color_pma_multiply(v.col, pma)
}

// Sets texture coordinates so that r shows the part uv of the texture.
triangles_uv_from_rect :: proc(triangles: Triangles, r: Rect_Physical, uv := Rect{0, 0, 1, 1}) {
	for &v in triangles.vertices {
		v.uv = {uv.x + (v.pos.x - r.x) / r.w * uv.w, uv.y + (v.pos.y - r.y) / r.h * uv.h}
	}
}

// Positive angle rotates clockwise.
triangles_rotate :: proc(triangles: ^Triangles, origin: Point_Physical, radians: f32) {
	if radians == 0 do return
	sin, cos := math.sincos(radians)
	for &v in triangles.vertices {
		d := v.pos - origin
		v.pos = origin + {d.x * cos - d.y * sin, d.x * sin + d.y * cos}
	}
	triangles^ = triangles_make(triangles.vertices, triangles.indices)
}
