package dvui

import "base:runtime"
import "core:time"

// Connects Window to an operating system window and its renderer.
//
// There is one Backend for each operating system window. Textures belong to the backend that created them.
// Procedures which can fail log the reason and return false. They receive data as the first argument.
Backend :: struct {
	data:                 rawptr,

	// Called by window_begin and window_end.
	begin:                proc(data: rawptr) -> bool,
	present:              proc(data: rawptr) -> bool,

	// On a high DPI screen a window of size 300x200 can have 600x400 pixels.
	pixel_size:           proc(data: rawptr) -> Size_Physical,
	window_size:          proc(data: rawptr) -> Size_Natural,
	// Scaling set by the user in the operating system. Does not include the ratio of pixel_size to window_size.
	content_scale:        proc(data: rawptr) -> f32,
	// Whether the window gets events from the keyboard. Its change must start a new frame.
	is_active:            proc(data: rawptr) -> bool,
	// Time from any fixed point, which is the same for windows made by window_create. It must not go back.
	now:                  proc(data: rawptr) -> time.Duration,
	// Opens the URL in a web browser. Its scheme is http or https.
	url_open:             proc(data: rawptr, url: string) -> bool,
	// Shows a dialog and returns without waiting for the user. The result is passed to file_dialog_finish.
	// Texts in init are valid only during the call.
	file_dialog_show:     proc(
		data: rawptr,
		kind: File_Dialog_Kind,
		init: File_Dialog_Init,
		request: ^File_Dialog_Request,
	),
	// Puts text into the clipboard of the operating system.
	clipboard_set:        proc(data: rawptr, text: string) -> bool,
	// The result is empty when there is no text.
	clipboard_get:        proc(data: rawptr, allocator: runtime.Allocator) -> string,
	// The same for the last selected text, which is pasted by the middle mouse button. Nil when the operating system
	// does not have it.
	primary_set:          proc(data: rawptr, text: string) -> bool,
	primary_get:          proc(data: rawptr, allocator: runtime.Allocator) -> string,
	// Called at the end of each frame. Nil means that the user cannot write anywhere.
	text_input_set:       proc(data: rawptr, input: Maybe(Text_Input)),
	// Called at the end of each frame. Must do nothing when the mouse is in another window. When GUI is only a part of
	// the window and gui is false, the cursor belongs to the application. See window_has_mouse.
	cursor_set:           proc(data: rawptr, cursor: Cursor, gui: bool),

	// Interrupts waiting for events, so the next frame starts. Must be callable from any thread.
	wake:                 proc(data: rawptr),
	// Whether the user chose dark colors in the operating system. Nil means that it is not known.
	prefers_dark:         proc(data: rawptr) -> Maybe(bool),

	// Creates another window for os_window. Nil means that it is not supported. Texts in init are valid only during
	// the call. The window should not wait for the display when it is presented, because the first one already does.
	window_create:        proc(data: rawptr, init: Os_Window_Init) -> (backend: Backend, ok: bool),
	// The following ones are called only for windows made by window_create. The title comes in every frame.
	window_destroy:       proc(data: rawptr),
	title_set:            proc(data: rawptr, title: string),

	// Colors are blended as premultiplied by alpha. Texture coordinates are between 0 and 1.
	// Everything outside of clip must stay untouched. Values in clip are whole numbers.
	draw_triangles:       proc(
		data: rawptr,
		texture: Maybe(Texture),
		vertices: []Vertex,
		indices: []Vertex_Index,
		clip: Maybe(Rect_Physical),
	) -> bool,

	// The returned handle is stored into texture by the caller.
	texture_create:       proc(data: rawptr, texture: Texture, pixels: []Color_PMA) -> (handle: rawptr, ok: bool),
	// Replaces only pixels from top_left to bottom_right. Slice pixels has the size of the whole texture.
	// Triangles which are already drawn must keep the old pixels.
	texture_update:       proc(
		data: rawptr,
		texture: Texture,
		pixels: []Color_PMA,
		top_left, bottom_right: [2]int,
	) -> bool,
	// Also destroys targets.
	texture_destroy:      proc(data: rawptr, texture: Texture),

	// Initial content of the target is undefined.
	target_create:        proc(data: rawptr, target: Texture_Target) -> (handle: rawptr, ok: bool),
	// Makes all pixels transparent.
	target_clear:         proc(data: rawptr, target: Texture_Target) -> bool,
	target_read:          proc(data: rawptr, target: Texture_Target, pixels: []Color_PMA) -> bool,
	// Redirects draw_triangles to the target or back to the screen when the target is nil.
	target_set:           proc(data: rawptr, target: Maybe(Texture_Target)) -> bool,
}
