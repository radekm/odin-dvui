package dvui

import "core:math"
import "core:mem/virtual"
import "core:slice"

// Where to render. Nil texture is the screen.
//
// Offset is subtracted from all positions. It is the point of the screen where the texture starts.
Render_Target :: struct {
	texture: Maybe(Texture_Target),
	offset:  Point_Physical,
}

// Returns the previous target, so it can be set again later. Does not change clipping.
render_target_set :: proc(target: Render_Target) -> (previous: Render_Target) {
	w := current_window()
	previous = w.render_target
	if w.backend.target_set(w.backend.data, target.texture) do w.render_target = target
	return
}

@(require_results)
clip_get :: proc() -> Rect_Physical {
	return current_window().clip_rect
}

clip_set :: proc(r: Rect_Physical) {
	current_window().clip_rect = r
}

// Limits rendering to the intersection of r and the current clipping rect.
// Returns the previous clipping rect. Pass it to clip_set later.
@(require_results)
clip :: proc(r: Rect_Physical) -> (previous: Rect_Physical) {
	previous = clip_get()
	clip_set(rect_intersect(previous, r))
	return
}

alpha_set :: proc(alpha: f32) {
	current_window().alpha = alpha
}

// Multiplies opacity of everything rendered later. Returns the previous value. Pass it to alpha_set later.
@(require_results)
alpha :: proc(mult: f32) -> (previous: f32) {
	w := current_window()
	previous = w.alpha
	w.alpha *= mult
	return
}

// Ignores the opacity set by alpha because it can no longer be applied precisely.
render_triangles :: proc(triangles: Triangles, texture: Maybe(Texture) = nil) {
	w := current_window()
	if len(triangles.indices) == 0 do return

	target_rect := w.rect_pixels
	if target, ok := w.render_target.texture.?; ok {
		offset := w.render_target.offset
		target_rect = {offset.x, offset.y, f32(target.width), f32(target.height)}
	}

	// Backends only support clipping to whole pixels.
	left, top := math.floor(w.clip_rect.x), math.floor(w.clip_rect.y)
	right, bottom := math.ceil(w.clip_rect.x + w.clip_rect.w), math.ceil(w.clip_rect.y + w.clip_rect.h)
	clip_rect := rect_intersect(Rect_Physical{left, top, right - left, bottom - top}, target_rect)
	bounds := rect_intersect(triangles.bounds, target_rect)
	if rect_empty(rect_intersect(bounds, clip_rect)) || rect_empty(w.clip_rect) do return

	// Pass the clipping rect only when it is needed. Changing it prevents batching.
	backend_clip: Maybe(Rect_Physical)
	tolerant := rect_outset_all(clip_rect, 0.001)
	if !rect_contains(tolerant, rect_top_left(bounds)) || !rect_contains(tolerant, rect_bottom_right(bounds)) {
		backend_clip = rect_offset(clip_rect, -w.render_target.offset)
	}

	vertices := triangles.vertices
	if w.render_target.offset != {} {
		vertices = slice.clone(vertices, frame_allocator())
		for &v in vertices do v.pos -= w.render_target.offset
	}
	w.backend.draw_triangles(w.backend.data, texture, vertices, triangles.indices, backend_clip)
}

// Draws the texture into rs.r. Corners are in logical units.
//
// - rotation is in radians and goes clockwise around the center of rs.r.
// - color_mod multiplies colors of the texture.
// - uv is the part of the texture to draw. It covers uv_rect, which is rs.r by default.
// - background is drawn behind the texture.
// - See path_fill_convex for the meaning of fade.
render_texture :: proc(
	texture: Texture,
	rs: Rect_Scale,
	rotation: f32 = 0,
	color_mod := WHITE,
	corners := Corner_Rect{},
	uv := Rect{0, 0, 1, 1},
	uv_rect: Maybe(Rect_Physical) = nil,
	background: Maybe(Color) = nil,
	fade: f32 = 0,
) {
	w := current_window()
	if rs.s == 0 || rect_empty(w.clip_rect) do return
	temp := virtual.arena_temp_begin(&w.arena)
	defer virtual.arena_temp_end(temp)

	r := rs.r
	if w.snap_to_pixels do r.x, r.y = math.round(r.x), math.round(r.y)
	path: Path
	path_add_rect(&path, r, corner_rect_to_physical(corners, rs.s))
	triangles := path_fill_convex_triangles(path, color_opacity(WHITE, w.alpha), fade, frame_allocator())
	triangles_uv_from_rect(triangles, uv_rect.? or_else r, uv)
	triangles_rotate(&triangles, rect_center(r), rotation)

	if color, ok := background.?; ok {
		vertices := slice.clone(triangles.vertices, frame_allocator())
		background_triangles := Triangles{vertices, triangles.indices, triangles.bounds}
		triangles_color(background_triangles, color)
		render_triangles(background_triangles)
	}
	triangles_color(triangles, color_mod)
	render_triangles(triangles, texture)
}

// Nil means the default value.
Box_Shadow :: struct {
	color:   Maybe(Color), // Black.
	corners: Maybe(Corner_Rect), // Corners of the box.
	shrink:  f32, // Makes all sides smaller before the fade.
	offset:  Maybe(Point), // {1, 1}
	fade:    Maybe(f32), // Size of the transition to transparent. The default is 2.
	alpha:   Maybe(f32), // Multiplies opacity of color. The default is 0.5.
}

// Draws the shadow of a box at rs.r. Draw the box after it.
render_box_shadow :: proc(rs: Rect_Scale, corners: Corner_Rect, shadow: Box_Shadow) {
	r := rect_inset_all(rs.r, rs.s * shadow.shrink)
	r = rect_offset(r, Point_Physical((shadow.offset.? or_else {1, 1}) * rs.s))
	color := color_opacity(shadow.color.? or_else BLACK, shadow.alpha.? or_else 0.5)
	shadow_corners := corner_rect_to_physical(shadow.corners.? or_else corners, rs.s)
	rect_fill(r, shadow_corners, color, fade = (shadow.fade.? or_else 2) * rs.s)
}
