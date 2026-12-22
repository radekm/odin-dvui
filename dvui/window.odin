package dvui

import "base:runtime"
import "core:mem/virtual"

// State needed to render into one operating system window. Must not be moved during a frame.
Window :: struct {
	backend:            Backend,
	arena:              virtual.Arena, // Freed at the end of each frame.
	previous_window:    ^Window,

	// Size of the window. Updated at the beginning of each frame.
	rect_pixels:        Rect_Physical,
	// Number of pixels in one natural unit.
	natural_scale:      f32,
	// Number of natural units in one logical unit.
	content_scale:      f32,

	// The following fields are reset at the beginning of each frame.
	clip_rect:          Rect_Physical,
	alpha:              f32,
	render_target:      Render_Target,

	// Rounds positions of textures and glyphs to whole pixels, so they stay sharp.
	snap_to_pixels:     bool,
	// Moves some pairs of letters closer to each other.
	kerning:            bool,
	fonts:              Fonts,
	destroyed_textures: [dynamic]Texture,
}

@(private = "file", thread_local)
g_current_window: ^Window

window_init :: proc(w: ^Window, backend: Backend, allocator := context.allocator) {
	w^ = {
		backend            = backend,
		snap_to_pixels     = true,
		kerning            = true,
		destroyed_textures = make([dynamic]Texture, allocator),
	}
	fonts_init(w, allocator)
}

// Call it before the backend is destroyed.
window_destroy :: proc(w: ^Window) {
	fonts_destroy(w)
	delete(w.destroyed_textures)
	virtual.arena_destroy(&w.arena)
	w^ = {}
}

// Starts a frame. When the result is false, skip the frame and do not call window_end.
//
// Frames of different windows can be nested.
@(require_results)
window_begin :: proc(w: ^Window) -> bool {
	w.backend.begin(w.backend.data) or_return

	pixel_size := w.backend.pixel_size(w.backend.data)
	window_size := w.backend.window_size(w.backend.data)
	w.rect_pixels = {0, 0, pixel_size.w, pixel_size.h}
	w.natural_scale = pixel_size.w / window_size.w if pixel_size.w > 0 && window_size.w > 0 else 1
	w.content_scale = w.backend.content_scale(w.backend.data)
	w.clip_rect = w.rect_pixels
	w.alpha = 1
	w.render_target = {}

	w.previous_window = g_current_window
	// The conversion tells the compiler that storing the pointer is intended. It is removed by window_end.
	g_current_window = (^Window)(rawptr(w))
	return true
}

// Shows the frame on the screen.
window_end :: proc(w: ^Window) {
	assert(g_current_window == w, "window_end does not match window_begin")
	w.backend.present(w.backend.data)
	for texture in w.destroyed_textures do w.backend.texture_destroy(w.backend.data, texture)
	clear(&w.destroyed_textures)
	virtual.arena_free_all(&w.arena)
	g_current_window = w.previous_window
}

// Window whose frame is running in this thread.
@(require_results)
current_window :: proc(loc := #caller_location) -> ^Window {
	assert(g_current_window != nil, "Only valid between window_begin and window_end", loc)
	return g_current_window
}

// Memory from this allocator is freed at the end of the frame.
@(require_results)
frame_allocator :: proc() -> runtime.Allocator {
	return virtual.arena_allocator(&current_window().arena)
}

// Converts logical units of the whole window to pixels.
@(require_results)
window_rect_scale :: proc() -> Rect_Scale {
	w := current_window()
	return {w.rect_pixels, w.natural_scale * w.content_scale}
}
