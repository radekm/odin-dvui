package dvui

import "core:log"

Texture_Interpolation :: enum {
	Linear,
	Nearest,
}

// What to draw for texture coordinates outside of 0 to 1.
Texture_Wrap :: enum {
	Clamp,
	Repeat,
}

Texture :: struct {
	handle:         rawptr, // Owned by the backend.
	width, height:  int,
	interpolation:  Texture_Interpolation,
	wrap_u, wrap_v: Texture_Wrap,
}

// Texture which can be rendered to, see Render_Target. Convert it to Texture to draw it or to destroy it.
Texture_Target :: distinct Texture

// Pixels are in rows from the top. Destroy the texture with texture_destroy.
@(require_results)
texture_create :: proc(
	pixels: []Color_PMA,
	width, height: int,
	interpolation := Texture_Interpolation.Linear,
	wrap_u := Texture_Wrap.Clamp,
	wrap_v := Texture_Wrap.Clamp,
) -> (
	texture: Texture,
	ok: bool,
) #optional_ok {
	if width <= 0 || height <= 0 || len(pixels) != width * height {
		log.errorf("Cannot create texture %vx%v from %v pixels", width, height, len(pixels))
		return
	}
	w := current_window()
	texture = {nil, width, height, interpolation, wrap_u, wrap_v}
	texture.handle = w.backend.texture_create(w.backend.data, texture, pixels) or_return
	return texture, true
}

// Replaces pixels from top_left to bottom_right, by default all of them. Pixels at bottom_right.x and bottom_right.y
// stay untouched. Slice pixels has always the size of the whole texture.
//
// Subwindows are drawn at the end of the frame, so the change is visible also where they have already used the texture
// in this frame.
texture_update :: proc(
	texture: Texture,
	pixels: []Color_PMA,
	top_left := [2]int{},
	bottom_right: Maybe([2]int) = nil,
) -> bool {
	if len(pixels) != texture.width * texture.height {
		log.errorf("Cannot update texture %vx%v from %v pixels", texture.width, texture.height, len(pixels))
		return false
	}
	top_left := top_left
	bottom_right := bottom_right.? or_else {texture.width, texture.height}
	top_left = {max(top_left.x, 0), max(top_left.y, 0)}
	bottom_right = {min(bottom_right.x, texture.width), min(bottom_right.y, texture.height)}
	if top_left.x >= bottom_right.x || top_left.y >= bottom_right.y do return true
	w := current_window()
	return w.backend.texture_update(w.backend.data, texture, pixels, top_left, bottom_right)
}

// The texture can still be used until the end of the frame.
texture_destroy :: proc(texture: Texture) {
	append(&current_window().destroyed_textures, texture)
}

// All pixels are transparent. Destroy the target with texture_destroy.
@(require_results)
target_create :: proc(
	width, height: int,
	interpolation := Texture_Interpolation.Linear,
) -> (
	target: Texture_Target,
	ok: bool,
) #optional_ok {
	if width <= 0 || height <= 0 {
		log.errorf("Cannot create target %vx%v", width, height)
		return
	}
	w := current_window()
	target = {
		width         = width,
		height        = height,
		interpolation = interpolation,
	}
	target.handle = w.backend.target_create(w.backend.data, target) or_return
	if !target_clear(target) {
		w.backend.texture_destroy(w.backend.data, Texture(target))
		return {}, false
	}
	return target, true
}

// Makes all pixels transparent.
target_clear :: proc(target: Texture_Target) -> bool {
	w := current_window()
	return w.backend.target_clear(w.backend.data, target)
}

// Returns pixels in rows from the top. It is slow because it waits for the renderer.
@(require_results)
target_read :: proc(target: Texture_Target, allocator := context.allocator) -> (pixels: []Color_PMA, ok: bool) {
	w := current_window()
	pixels = make([]Color_PMA, target.width * target.height, allocator)
	if !w.backend.target_read(w.backend.data, target, pixels) {
		delete(pixels, allocator)
		return nil, false
	}
	return pixels, true
}
