package dvui

import "base:runtime"
import "core:math"
import "core:mem/virtual"
import "core:time"

// State of GUI in one operating system window. Must not be moved during a frame.
Window :: struct {
	using wd:           Widget_Data, // Parent of all widgets.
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
	layout:             Basic_Layout,
	current_parent:     ^Widget_Data,
	refresh_requested:  bool,
	render_after:       [dynamic]Render_Command, // Drawn over everything else at the end of the frame.

	// Rounds positions of textures and glyphs to whole pixels, so they stay sharp.
	snap_to_pixels:     bool,
	// Moves some pairs of letters closer to each other.
	kerning:            bool,
	theme:              Theme,
	ids:                Ids,
	data:               Data,
	fonts:              Fonts,
	destroyed_textures: [dynamic]Texture,
}

@(private)
Render_Command :: struct {
	triangles: Triangles,
	clip_rect: Rect_Physical,
	target:    Render_Target,
}

@(private = "file", thread_local)
g_current_window: ^Window

@(private = "file")
g_window_procs := Widget_Procs {
	rect_for = proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
		w := container_of(widget, Window, "wd")
		return basic_layout_rect_for(&w.layout, w.rect, min_size, expand, gravity)
	},
	// The window does not change its size according to widgets.
	min_size_for_child = proc(_: ^Widget_Data, _: Size) {},
}

window_init :: proc(w: ^Window, backend: Backend, allocator := context.allocator, loc := #caller_location) {
	w^ = {
		backend            = backend,
		render_after       = make([dynamic]Render_Command, allocator),
		snap_to_pixels     = true,
		kerning            = true,
		theme              = theme_adwaita_light,
		destroyed_textures = make([dynamic]Texture, allocator),
	}
	w.wd = {
		id      = 1,
		procs   = &g_window_procs,
		options = {name = "Window"},
		loc     = loc,
	}
	w.ids = {
		by_key = make(map[Id_Key]Id, allocator),
		states = make(map[Id]Id_State, allocator),
		last   = w.id,
	}
	w.data = {
		values    = make(map[Data_Key]Data_Value, allocator),
		trash     = make([dynamic][]u8, allocator),
		allocator = allocator,
	}
	fonts_init(w, allocator)
}

// Call it before the backend is destroyed.
window_destroy :: proc(w: ^Window) {
	fonts_destroy(w)
	data_destroy(&w.data)
	delete(w.ids.by_key)
	delete(w.ids.states)
	delete(w.render_after)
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

	data_reset(&w.data, &w.ids)
	ids_reset(&w.ids)
	w.refresh_requested = false
	w.layout = {}
	w.current_parent = &w.wd
	w.rect_scale = {w.rect_pixels, w.natural_scale * w.content_scale}
	// Avoid sizes like 753.60004.
	w.rect.w = math.round(w.rect_pixels.w / w.rect_scale.s * 100) / 100
	w.rect.h = math.round(w.rect_pixels.h / w.rect_scale.s * 100) / 100

	w.previous_window = g_current_window
	// The conversion tells the compiler that storing the pointer is intended. It is removed by window_end.
	g_current_window = (^Window)(rawptr(w))
	return true
}

// Shows the frame on the screen. Returns how long to wait before the next frame when no event comes.
// Nil means to wait only for events.
window_end :: proc(w: ^Window) -> (wait: Maybe(time.Duration)) {
	assert(g_current_window == w, "window_end does not match window_begin")
	parent_reset(w)

	for command in w.render_after {
		render_target_set(command.target)
		clip_set(command.clip_rect)
		render_triangles(command.triangles)
	}
	clear(&w.render_after)

	w.backend.present(w.backend.data)
	for texture in w.destroyed_textures do w.backend.texture_destroy(w.backend.data, texture)
	clear(&w.destroyed_textures)
	virtual.arena_free_all(&w.arena)
	g_current_window = w.previous_window
	if w.refresh_requested do wait = 0
	return
}

// Requests another frame without waiting for an event.
refresh :: proc() {
	current_window().refresh_requested = true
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
	return current_window().rect_scale
}
