package dvui_testing

import dvui ".."
import "base:runtime"
import "core:slice"
import "core:strings"
import "core:sync"
import "core:time"

// Backend for tests. Does not need any window. Instead of rendering it remembers what should be rendered.
Backend :: struct {
	pixel_size:    dvui.Size_Physical,
	window_size:   dvui.Size_Natural,
	content_scale: f32,
	now:           time.Duration, // Does not change by itself.
	draw_calls:    [dynamic]Draw_Call, // Only from the current or last frame.
	textures:      map[rawptr][]dvui.Color_PMA, // Existing textures and targets.
	target:        Maybe(dvui.Texture_Target),
	cursor:        dvui.Cursor,
	cursor_is_gui: bool, // Whether the mouse belonged to GUI in the last frame.
	prefers_dark:  Maybe(bool),
	opened_urls:   [dynamic]string,
	// Shown dialogs. When a test calls dvui.file_dialog_finish, it must also remove the dialog from here.
	file_dialogs:  [dynamic]File_Dialog,
	clipboard:     string,
	primary:       string,
	text_input:    Maybe(dvui.Text_Input), // From the last frame.
	wake_count:    int, // Change it atomically.
	frame_count:   int, // Number of finished frames.
	inactive:      bool, // Another window gets events from the keyboard.
	broken:        bool, // Frames are skipped and new windows cannot be created.
	// The following fields are only for windows made by dvui.os_window. They have the time of the parent.
	parent:        ^Backend,
	title:         string,
}

File_Dialog :: struct {
	kind:    dvui.File_Dialog_Kind,
	init:    dvui.File_Dialog_Init, // Texts are valid only until the end of the frame.
	request: ^dvui.File_Dialog_Request,
}

Draw_Call :: struct {
	texture:  Maybe(dvui.Texture),
	vertices: []dvui.Vertex,
	indices:  []dvui.Vertex_Index,
	clip:     Maybe(dvui.Rect_Physical),
	target:   Maybe(dvui.Texture_Target),
}

// Window has the given size in pixels. All other units are the same as pixels.
init :: proc(b: ^Backend, w, h: f32, allocator := context.allocator) {
	b^ = {
		pixel_size    = {w, h},
		window_size   = {w, h},
		content_scale = 1,
		draw_calls    = make([dynamic]Draw_Call, allocator),
		opened_urls   = make([dynamic]string, allocator),
		file_dialogs  = make([dynamic]File_Dialog, allocator),
		textures      = make(map[rawptr][]dvui.Color_PMA, allocator),
	}
}

destroy :: proc(b: ^Backend) {
	clear_draw_calls(b)
	delete(b.clipboard, b.draw_calls.allocator)
	delete(b.primary, b.draw_calls.allocator)
	delete(b.title, b.draw_calls.allocator)
	delete(b.draw_calls)
	for url in b.opened_urls do delete(url, b.opened_urls.allocator)
	delete(b.opened_urls)
	for d in b.file_dialogs do dvui.file_dialog_finish(d.request, nil)
	delete(b.file_dialogs)
	for _, pixels in b.textures do delete(pixels, b.textures.allocator)
	delete(b.textures)
	b^ = {}
}

clear_draw_calls :: proc(b: ^Backend) {
	for call in b.draw_calls {
		delete(call.vertices, b.draw_calls.allocator)
		delete(call.indices, b.draw_calls.allocator)
	}
	clear(&b.draw_calls)
}

@(require_results)
backend :: proc(b: ^Backend) -> dvui.Backend {
	return {
		data = b,
		begin = proc(data: rawptr) -> bool {
			clear_draw_calls((^Backend)(data))
			return !(^Backend)(data).broken
		},
		present = proc(data: rawptr) -> bool {
			(^Backend)(data).frame_count += 1
			return true
		},
		pixel_size = proc(data: rawptr) -> dvui.Size_Physical {
			return (^Backend)(data).pixel_size
		},
		window_size = proc(data: rawptr) -> dvui.Size_Natural {
			return (^Backend)(data).window_size
		},
		content_scale = proc(data: rawptr) -> f32 {
			return (^Backend)(data).content_scale
		},
		is_active = proc(data: rawptr) -> bool {
			return !(^Backend)(data).inactive
		},
		now = proc(data: rawptr) -> time.Duration {
			b := (^Backend)(data)
			for b.parent != nil do b = b.parent
			return b.now
		},
		url_open = proc(data: rawptr, url: string) -> bool {
			urls := &(^Backend)(data).opened_urls
			append(urls, strings.clone(url, urls.allocator))
			return true
		},
		file_dialog_show = proc(
			data: rawptr,
			kind: dvui.File_Dialog_Kind,
			init: dvui.File_Dialog_Init,
			request: ^dvui.File_Dialog_Request,
		) {
			append(&(^Backend)(data).file_dialogs, File_Dialog{kind, init, request})
		},
		clipboard_set = proc(data: rawptr, text: string) -> bool {
			b := (^Backend)(data)
			delete(b.clipboard, b.draw_calls.allocator)
			b.clipboard = strings.clone(text, b.draw_calls.allocator)
			return true
		},
		clipboard_get = proc(data: rawptr, allocator: runtime.Allocator) -> string {
			return strings.clone((^Backend)(data).clipboard, allocator)
		},
		primary_set = proc(data: rawptr, text: string) -> bool {
			b := (^Backend)(data)
			delete(b.primary, b.draw_calls.allocator)
			b.primary = strings.clone(text, b.draw_calls.allocator)
			return true
		},
		primary_get = proc(data: rawptr, allocator: runtime.Allocator) -> string {
			return strings.clone((^Backend)(data).primary, allocator)
		},
		text_input_set = proc(data: rawptr, input: Maybe(dvui.Text_Input)) {
			(^Backend)(data).text_input = input
		},
		cursor_set = proc(data: rawptr, cursor: dvui.Cursor, gui: bool) {
			b := (^Backend)(data)
			b.cursor, b.cursor_is_gui = cursor, gui
		},
		wake = proc(data: rawptr) {
			sync.atomic_add(&(^Backend)(data).wake_count, 1)
		},
		prefers_dark = proc(data: rawptr) -> Maybe(bool) {
			return (^Backend)(data).prefers_dark
		},
		window_create = proc(data: rawptr, window: dvui.Os_Window_Init) -> (result: dvui.Backend, ok: bool) {
			parent := (^Backend)(data)
			if parent.broken do return
			allocator := parent.draw_calls.allocator
			b := new(Backend, allocator)
			init(b, window.size.w, window.size.h, allocator)
			b.parent = parent
			return backend(b), true
		},
		window_destroy = proc(data: rawptr) {
			b := (^Backend)(data)
			allocator := b.draw_calls.allocator
			destroy(b)
			free(b, allocator)
		},
		title_set = proc(data: rawptr, title: string) {
			b := (^Backend)(data)
			delete(b.title, b.draw_calls.allocator)
			b.title = strings.clone(title, b.draw_calls.allocator)
		},
		draw_triangles = proc(
			data: rawptr,
			texture: Maybe(dvui.Texture),
			vertices: []dvui.Vertex,
			indices: []dvui.Vertex_Index,
			clip: Maybe(dvui.Rect_Physical),
		) -> bool {
			b := (^Backend)(data)
			allocator := b.draw_calls.allocator
			append(
				&b.draw_calls,
				Draw_Call{texture, slice.clone(vertices, allocator), slice.clone(indices, allocator), clip, b.target},
			)
			return true
		},
		texture_create = proc(
			data: rawptr,
			texture: dvui.Texture,
			pixels: []dvui.Color_PMA,
		) -> (
			handle: rawptr,
			ok: bool,
		) {
			b := (^Backend)(data)
			copied := slice.clone(pixels, b.textures.allocator)
			b.textures[raw_data(copied)] = copied
			return raw_data(copied), true
		},
		texture_update = proc(
			data: rawptr,
			texture: dvui.Texture,
			pixels: []dvui.Color_PMA,
			top_left, bottom_right: [2]int,
		) -> bool {
			destination := (^Backend)(data).textures[texture.handle]
			for y in top_left.y ..< bottom_right.y {
				row := y * texture.width
				copy(destination[row + top_left.x:row + bottom_right.x], pixels[row + top_left.x:])
			}
			return true
		},
		texture_destroy = proc(data: rawptr, texture: dvui.Texture) {
			b := (^Backend)(data)
			_, pixels := delete_key(&b.textures, texture.handle)
			delete(pixels, b.textures.allocator)
		},
		target_create = proc(data: rawptr, target: dvui.Texture_Target) -> (handle: rawptr, ok: bool) {
			b := (^Backend)(data)
			pixels := make([]dvui.Color_PMA, target.width * target.height, b.textures.allocator)
			b.textures[raw_data(pixels)] = pixels
			return raw_data(pixels), true
		},
		target_clear = proc(data: rawptr, target: dvui.Texture_Target) -> bool {
			slice.zero((^Backend)(data).textures[target.handle])
			return true
		},
		target_read = proc(data: rawptr, target: dvui.Texture_Target, pixels: []dvui.Color_PMA) -> bool {
			copy(pixels, (^Backend)(data).textures[target.handle])
			return true
		},
		target_set = proc(data: rawptr, target: Maybe(dvui.Texture_Target)) -> bool {
			(^Backend)(data).target = target
			return true
		},
	}
}
