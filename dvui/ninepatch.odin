package dvui

import "core:math"
import "core:mem/virtual"

// Image for backgrounds of any size. It is cut into 9 parts. Corners keep their size, edges are stretched in one
// direction and the middle in both.
Ninepatch :: struct {
	source:        Image_Source, // Nil means that nothing is drawn.
	edge:          Rect, // Sizes of edges in pixels of the image. One pixel is one logical unit on the screen.
	interpolation: Texture_Interpolation,
	invalidation:  Image_Invalidation,
}

// For options of a widget which should not have the ninepatch from the theme.
ninepatch_none: Ninepatch

// Draws the ninepatch over the whole rs.r. When there is not enough space for edges, only their outer parts are drawn.
render_ninepatch :: proc(ninepatch: Ninepatch, rs: Rect_Scale, loc := #caller_location) {
	w := current_window()
	if ninepatch.source == nil || rs.s == 0 || rect_empty(rect_intersect(w.clip_rect, rs.r)) do return
	texture, ok := image_texture(ninepatch.source, ninepatch.interpolation, ninepatch.invalidation, loc)
	if !ok do return
	temp := virtual.arena_temp_begin(&w.arena)
	defer virtual.arena_temp_end(temp)

	// Columns and rows of the image.
	Part :: struct {
		start, end:       f32, // Pixels on the screen.
		uv_start, uv_end: f32,
	}
	parts: [2][3]Part
	edge := ninepatch.edge
	starts, lengths := [2]f32{rs.r.x, rs.r.y}, [2]f32{rs.r.w, rs.r.h}
	texture_size := [2]f32{f32(texture.width), f32(texture.height)}
	for sides, axis in ([2][2]f32{{edge.x, edge.w}, {edge.y, edge.h}}) {
		start, length := starts[axis], lengths[axis]
		scaled := sides * rs.s
		if w.snap_to_pixels {
			// Whole pixels keep the image sharp and edges equally wide on all sides.
			start, length = math.round(start), math.round(length)
			for &side in scaled do if side > 0 do side = max(1, math.round(side))
		}
		shown := [2]f32{min(scaled[0], length), min(scaled[1], length)}
		uv := sides / texture_size[axis]
		parts[axis] = {
			{start, start + shown[0], 0, uv[0] * shown[0] / max(scaled[0], 1e-6)},
			{start + scaled[0], start + length - scaled[1], uv[0], 1 - uv[1]},
			{start + length - shown[1], start + length, 1 - uv[1] * shown[1] / max(scaled[1], 1e-6), 1},
		}
	}

	vertices := make([dynamic]Vertex, 0, 4 * 9, frame_allocator())
	indices := make([dynamic]Vertex_Index, 0, 6 * 9, frame_allocator())
	color := color_to_pma(color_opacity(WHITE, w.alpha))
	// Column and row of each part. The top left corner is over everything else when there is not enough space.
	for cell in ([9][2]int{{1, 1}, {1, 2}, {1, 0}, {2, 1}, {0, 1}, {2, 2}, {0, 2}, {2, 0}, {0, 0}}) {
		x, y := parts[0][cell.x], parts[1][cell.y]
		if x.end <= x.start || y.end <= y.start do continue
		first := Vertex_Index(len(vertices))
		append(
			&vertices,
			Vertex{{x.start, y.start}, color, {x.uv_start, y.uv_start}},
			Vertex{{x.end, y.start}, color, {x.uv_end, y.uv_start}},
			Vertex{{x.end, y.end}, color, {x.uv_end, y.uv_end}},
			Vertex{{x.start, y.end}, color, {x.uv_start, y.uv_end}},
		)
		append(&indices, first, first + 2, first + 1, first, first + 3, first + 2)
	}
	render_triangles(triangles_make(vertices[:], indices[:]), texture)
}
