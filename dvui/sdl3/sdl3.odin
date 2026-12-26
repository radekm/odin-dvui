package dvui_sdl3

import dvui ".."
import "base:runtime"
import "core:c"
import "core:log"
import "core:strings"
@(require) import "core:sync"
import "core:time"
import sdl "vendor:sdl3"

// State of one operating system window. Must not be moved while dvui.Window uses it.
Backend :: struct {
	window:          ^sdl.Window,
	renderer:        ^sdl.Renderer,
	owns_window:     bool,
	root:            ^Backend, // The one which was not made by dvui.os_window. It can be this one.
	parent:          ^Backend, // In whose window it was made by dvui.os_window. Nil in the root.
	// The software renderer ignores alpha of premultiplied textures. That is why it gets textures and colors
	// which are not premultiplied. Only targets stay premultiplied, so their translucent parts are too dark.
	straight_alpha:  bool,
	colors:          [dynamic]sdl.FColor, // Reused by draw_triangles.
	text_input:      Maybe(dvui.Text_Input), // Nil means that SDL does not send any text.
	file_dialog:     bool, // Some was shown and the window may not have focus after it.
	click_through:   bool, // HINT_MOUSE_FOCUS_CLICKTHROUGH was set because of a file dialog.
	fingers:         [10]sdl.FingerID, // Fingers touching the screen. Zero is a free slot.
	touch_mouse_gui: bool, // The finger from which SDL makes events of the mouse was pressed over GUI.
	// The following fields are used only in the root.
	cursors:         [dvui.Cursor]^sdl.Cursor, // Created when they are needed.
	// The next four fields are only for windows made by the application.
	gui_cursor:      ^sdl.Cursor, // Set by the last cursor_set. Nil means that the cursor belongs to the application.
	gui_visible:     bool,
	app_cursor:      ^sdl.Cursor, // Restored when the mouse leaves GUI.
	app_visible:     bool,
	// Set it to try an application without a touch screen. The pressed left button then works as the last finger
	// and nothing reacts to the mouse without it. The wheel does not work.
	mouse_is_finger: bool,
}

Window_Options :: struct {
	title:    cstring,
	// In logical units. The window is resized according to the scaling set in the operating system.
	size:     dvui.Size,
	min_size: Maybe(dvui.Size),
	max_size: Maybe(dvui.Size),
	hidden:   bool,
	no_vsync: bool,
}

// Creates an operating system window. SDL must be already initialized with sdl.Init({.VIDEO}).
@(require_results)
init_window :: proc(b: ^Backend, options: Window_Options, allocator := context.allocator) -> bool {
	// The composed text is shown by widgets. X11 needs to know it before the window is created. It fails when the user
	// has set the same variable in the environment.
	sdl.SetHint(sdl.HINT_IME_IMPLEMENTED_UI, "composition")
	flags := sdl.WindowFlags{.RESIZABLE, .HIGH_PIXEL_DENSITY}
	if options.hidden do flags += {.HIDDEN}
	window: ^sdl.Window
	renderer: ^sdl.Renderer
	w, h := c.int(options.size.w), c.int(options.size.h)
	check(sdl.CreateWindowAndRenderer(options.title, w, h, flags, &window, &renderer)) or_return
	init(b, window, renderer, allocator)
	b.owns_window = true

	scale := content_scale(b)
	if scale != 1 {
		check(sdl.SetWindowSize(window, c.int(options.size.w * scale), c.int(options.size.h * scale)))
	}
	if size, ok := options.min_size.?; ok {
		check(sdl.SetWindowMinimumSize(window, c.int(size.w * scale), c.int(size.h * scale)))
	}
	if size, ok := options.max_size.?; ok {
		check(sdl.SetWindowMaximumSize(window, c.int(size.w * scale), c.int(size.h * scale)))
	}
	if !options.no_vsync do check(sdl.SetRenderVSync(renderer, 1))
	return true
}

// Uses an existing window, for example to show GUI over a game. The window is not cleared at the beginning of a frame
// and it must be presented by the caller after dvui.window_end. GUI sets the cursor only when the mouse belongs to it
// and then returns the cursor of the application. Before creating the window set sdl.HINT_IME_IMPLEMENTED_UI
// to "composition".
init :: proc(b: ^Backend, window: ^sdl.Window, renderer: ^sdl.Renderer, allocator := context.allocator) {
	b^ = {
		window         = window,
		renderer       = renderer,
		root           = b,
		straight_alpha = sdl.GetRendererName(renderer) == sdl.SOFTWARE_RENDERER,
		colors         = make([dynamic]sdl.FColor, allocator),
	}
	check(sdl.SetPointerProperty(sdl.GetWindowProperties(window), BACKEND_PROPERTY, b))
}

@(private)
BACKEND_PROPERTY :: "dvui_sdl3.backend"

// Returns nil when the window does not have GUI.
@(private)
backend_of :: proc(window: ^sdl.Window) -> ^Backend {
	if window == nil do return nil
	return (^Backend)(sdl.GetPointerProperty(sdl.GetWindowProperties(window), BACKEND_PROPERTY, nil))
}

// Destroys also the window when it was created by init_window. Call it after dvui.window_destroy.
destroy :: proc(b: ^Backend) {
	if !b.owns_window do cursor_set(b, .Arrow, false)
	delete(b.colors)
	if b.click_through do sdl.ResetHint(sdl.HINT_MOUSE_FOCUS_CLICKTHROUGH)
	for cursor in b.cursors do sdl.DestroyCursor(cursor)
	if b.owns_window {
		// Destroys also all textures.
		sdl.DestroyRenderer(b.renderer)
		sdl.DestroyWindow(b.window)
	} else {
		sdl.ClearProperty(sdl.GetWindowProperties(b.window), BACKEND_PROPERTY)
	}
	b^ = {}
}

// Waits for an event no longer than the time returned by dvui.window_end. Returns false when no event came.
@(require_results)
wait_event :: proc(event: ^sdl.Event, wait: Maybe(time.Duration)) -> bool {
	duration, limited := wait.?
	when ODIN_OS != .Darwin && ODIN_OS != .Windows {
		// The result of a file dialog can come over D-Bus, which SDL reads only once in 3 seconds while it waits.
		for sync.atomic_load(&g_file_dialogs) > 0 {
			if limited && duration <= 0 do break
			step := min(duration, 50 * time.Millisecond) if limited else 50 * time.Millisecond
			if sdl.WaitEventTimeout(event, i32((step + time.Millisecond - 1) / time.Millisecond)) do return true
			duration -= step
		}
	}
	if !limited do return check(sdl.WaitEvent(event))
	// Round up, so the next frame does not come too early.
	milliseconds := (duration + time.Millisecond - 1) / time.Millisecond
	return sdl.WaitEventTimeout(event, i32(min(milliseconds, time.Duration(max(i32)))))
}

@(require_results)
backend :: proc(b: ^Backend) -> dvui.Backend {
	result := dvui.Backend {
		data = b,
		begin = begin,
		present = present,
		pixel_size = pixel_size,
		window_size = window_size,
		content_scale = content_scale,
		is_active = is_active,
		now = now,
		url_open = url_open,
		file_dialog_show = file_dialog_show,
		clipboard_set = clipboard_set,
		clipboard_get = clipboard_get,
		text_input_set = text_input_set,
		cursor_set = cursor_set,
		wake = wake,
		prefers_dark = prefers_dark,
		window_create = window_create,
		window_destroy = window_destroy,
		title_set = title_set,
		draw_triangles = draw_triangles,
		texture_create = texture_create,
		texture_update = texture_update,
		texture_destroy = texture_destroy,
		target_create = target_create,
		target_clear = target_clear,
		target_read = target_read,
		target_set = target_set,
	}
	// SDL simulates it on other systems, but their users do not expect it.
	when ODIN_OS == .Linux || ODIN_OS == .FreeBSD || ODIN_OS == .OpenBSD || ODIN_OS == .NetBSD {
		result.primary_set = primary_set
		result.primary_get = primary_get
	}
	return result
}

@(private)
check :: proc(ok: bool, loc := #caller_location) -> bool {
	if !ok do log.errorf("SDL call failed: %v", sdl.GetError(), location = loc)
	return ok
}

@(private)
begin :: proc(data: rawptr) -> bool {
	b := (^Backend)(data)
	when ODIN_OS == .Darwin {
		if b.file_dialog && sync.atomic_load(&g_file_dialogs) == 0 {
			b.file_dialog = false
			// SDL returns focus to the window, but sometimes it does not work. The first click would then only activate
			// the window, so let widgets get it too. The next press turns it off.
			if .INPUT_FOCUS not_in sdl.GetWindowFlags(b.window) do check(sdl.RaiseWindow(b.window))
			if sdl.GetHint(sdl.HINT_MOUSE_FOCUS_CLICKTHROUGH) == nil {
				b.click_through = bool(sdl.SetHint(sdl.HINT_MOUSE_FOCUS_CLICKTHROUGH, "1"))
			}
		}
	}
	if b.owns_window {
		check(sdl.SetRenderDrawColor(b.renderer, 0, 0, 0, 0)) or_return
		check(sdl.RenderClear(b.renderer)) or_return
	}
	return true
}

@(private)
present :: proc(data: rawptr) -> bool {
	b := (^Backend)(data)
	return !b.owns_window || check(sdl.RenderPresent(b.renderer))
}

@(private)
pixel_size :: proc(data: rawptr) -> dvui.Size_Physical {
	w, h: c.int
	check(sdl.GetRenderOutputSize((^Backend)(data).renderer, &w, &h))
	return {f32(w), f32(h)}
}

@(private)
window_size :: proc(data: rawptr) -> dvui.Size_Natural {
	w, h: c.int
	check(sdl.GetWindowSize((^Backend)(data).window, &w, &h))
	return {f32(w), f32(h)}
}

@(private)
content_scale :: proc(data: rawptr) -> f32 {
	scale := sdl.GetDisplayContentScale(sdl.GetDisplayForWindow((^Backend)(data).window))
	return scale if check(scale > 0) else 1
}

@(private)
is_active :: proc(data: rawptr) -> bool {
	return .INPUT_FOCUS in sdl.GetWindowFlags((^Backend)(data).window)
}

@(private)
now :: proc(_: rawptr) -> time.Duration {
	return time.Duration(sdl.GetTicksNS())
}

@(private)
url_open :: proc(_: rawptr, url: string) -> bool {
	url_cstring := strings.clone_to_cstring(url)
	defer delete(url_cstring)
	return check(sdl.OpenURL(url_cstring))
}

@(private)
clipboard_set :: proc(_: rawptr, text: string) -> bool {
	text_cstring := strings.clone_to_cstring(text)
	defer delete(text_cstring)
	return check(sdl.SetClipboardText(text_cstring))
}

@(private)
clipboard_get :: proc(_: rawptr, allocator: runtime.Allocator) -> string {
	if !sdl.HasClipboardText() do return ""
	text := sdl.GetClipboardText()
	defer sdl.free(text)
	return strings.clone(string(cstring(text)), allocator)
}

@(private)
primary_set :: proc(_: rawptr, text: string) -> bool {
	text_cstring := strings.clone_to_cstring(text)
	defer delete(text_cstring)
	return check(sdl.SetPrimarySelectionText(text_cstring))
}

@(private)
primary_get :: proc(_: rawptr, allocator: runtime.Allocator) -> string {
	if !sdl.HasPrimarySelectionText() do return ""
	text := sdl.GetPrimarySelectionText()
	defer sdl.free(text)
	return strings.clone(string(cstring(text)), allocator)
}

@(private)
text_input_set :: proc(data: rawptr, input: Maybe(dvui.Text_Input)) {
	b := (^Backend)(data)
	previous, was_active := b.text_input.?
	b.text_input = input
	new, active := input.?
	different := new.id != previous.id || new.password != previous.password || new.multiline != previous.multiline
	if was_active && (!active || different || new.reset) {
		check(sdl.StopTextInput(b.window))
		was_active = false
	}
	if !active do return

	if !was_active || new.cursor != previous.cursor {
		r := sdl.Rect{c.int(new.cursor.x), c.int(new.cursor.y), c.int(new.cursor.w), c.int(new.cursor.h)}
		check(sdl.SetTextInputArea(b.window, &r, 0))
	}
	if !was_active {
		type := sdl.TextInputType.TEXT_PASSWORD_HIDDEN if new.password else .TEXT
		props := sdl.CreateProperties()
		defer sdl.DestroyProperties(props)
		check(sdl.SetNumberProperty(props, sdl.PROP_TEXTINPUT_TYPE_NUMBER, i64(type)))
		check(sdl.SetBooleanProperty(props, sdl.PROP_TEXTINPUT_MULTILINE_BOOLEAN, new.multiline))
		check(sdl.StartTextInputWithProperties(b.window, props))
	}
}

@(private)
cursor_set :: proc(data: rawptr, cursor: dvui.Cursor, gui: bool) {
	focus := sdl.GetMouseFocus()
	focused := focus == (^Backend)(data).window
	// Windows made by dvui.os_window share the cursor with their root.
	b := (^Backend)(data).root
	is_gui := gui || b != data
	if !b.owns_window {
		if b != data {
			if !focused do return
		} else if other := backend_of(focus); other != nil && other != b && other.root == b {
			return
		}
		// The application or another window could have changed it since the last call.
		cursor_changed := b.gui_cursor == nil || sdl.GetCursor() != b.gui_cursor
		visible_changed := b.gui_cursor == nil || sdl.CursorVisible() != b.gui_visible
		if !focused || !is_gui {
			if !cursor_changed do check(sdl.SetCursor(b.app_cursor))
			if !visible_changed && b.app_visible != b.gui_visible {
				check(sdl.ShowCursor() if b.app_visible else sdl.HideCursor())
			}
			b.gui_cursor = nil
			return
		}
		if cursor_changed do b.app_cursor = sdl.GetCursor()
		if visible_changed do b.app_visible = sdl.CursorVisible()
	}
	if !focused do return
	defer b.gui_cursor, b.gui_visible = sdl.GetCursor(), sdl.CursorVisible()
	if cursor == .Hidden {
		if sdl.CursorVisible() do check(sdl.HideCursor())
		return
	}
	if !sdl.CursorVisible() do check(sdl.ShowCursor())

	if b.cursors[cursor] == nil && cursor != .Arrow {
		system_cursors := #partial [dvui.Cursor]sdl.SystemCursor {
			.Text         = .TEXT,
			.Wait         = .WAIT,
			.Progress     = .PROGRESS,
			.Crosshair    = .CROSSHAIR,
			.Resize_NW_SE = .NWSE_RESIZE,
			.Resize_NE_SW = .NESW_RESIZE,
			.Resize_W_E   = .EW_RESIZE,
			.Resize_N_S   = .NS_RESIZE,
			.Move         = .MOVE,
			.Not_Allowed  = .NOT_ALLOWED,
			.Hand         = .POINTER,
		}
		b.cursors[cursor] = sdl.CreateSystemCursor(system_cursors[cursor])
		check(b.cursors[cursor] != nil)
	}
	// Some drivers have only the default cursor. Remember it, so the error is not logged again.
	if b.cursors[cursor] == nil do b.cursors[cursor] = sdl.GetDefaultCursor()
	if sdl.GetCursor() != b.cursors[cursor] do check(sdl.SetCursor(b.cursors[cursor]))
}

@(private)
wake :: proc(_: rawptr) {
	event: sdl.Event
	event.type = .USER
	check(sdl.PushEvent(&event))
}

@(private)
prefers_dark :: proc(_: rawptr) -> Maybe(bool) {
	theme := sdl.GetSystemTheme()
	return theme == .DARK if theme != .UNKNOWN else nil
}

@(private)
window_create :: proc(data: rawptr, init: dvui.Os_Window_Init) -> (result: dvui.Backend, ok: bool) {
	parent := (^Backend)(data)
	allocator := parent.colors.allocator
	title := strings.clone_to_cstring(init.title)
	defer delete(title)
	b := new(Backend, allocator)
	options := Window_Options {
		title    = title,
		size     = init.size,
		min_size = init.min_size,
		max_size = init.max_size,
		no_vsync = true,
	}
	if !init_window(b, options, allocator) {
		free(b, allocator)
		return
	}
	b.root = parent.root
	b.parent = parent
	return backend(b), true
}

@(private)
window_destroy :: proc(data: rawptr) {
	b := (^Backend)(data)
	allocator := b.colors.allocator
	// Macs would not give keyboard focus to any window. Other systems could give it to another application. A minimized
	// window should stay so.
	if .INPUT_FOCUS in sdl.GetWindowFlags(b.window) && .MINIMIZED not_in sdl.GetWindowFlags(b.parent.window) {
		check(sdl.RaiseWindow(b.parent.window))
	}
	destroy(b)
	free(b, allocator)
}

@(private)
title_set :: proc(data: rawptr, title: string) {
	window := (^Backend)(data).window
	if string(sdl.GetWindowTitle(window)) == title do return
	title_cstring := strings.clone_to_cstring(title)
	defer delete(title_cstring)
	check(sdl.SetWindowTitle(window, title_cstring))
}

@(private)
draw_triangles :: proc(
	data: rawptr,
	texture: Maybe(dvui.Texture),
	vertices: []dvui.Vertex,
	indices: []dvui.Vertex_Index,
	clip: Maybe(dvui.Rect_Physical),
) -> bool {
	b := (^Backend)(data)

	if r, ok := clip.?; ok {
		sdl_rect := sdl.Rect{c.int(r.x), c.int(r.y), c.int(r.w), c.int(r.h)}
		check(sdl.SetRenderClipRect(b.renderer, &sdl_rect)) or_return
	}
	defer if clip != nil do check(sdl.SetRenderClipRect(b.renderer, nil))

	sdl_texture: Maybe(^sdl.Texture)
	if t, ok := texture.?; ok {
		sdl_texture = (^sdl.Texture)(t.handle)
		modes := [dvui.Texture_Wrap]sdl.TextureAddressMode {
			.Clamp  = .CLAMP,
			.Repeat = .WRAP,
		}
		check(sdl.SetRenderTextureAddressMode(b.renderer, modes[t.wrap_u], modes[t.wrap_v])) or_return
	} else {
		check(sdl.SetRenderDrawBlendMode(b.renderer, sdl.BLENDMODE_BLEND_PREMULTIPLIED)) or_return
	}

	// SDL accepts only floats.
	resize(&b.colors, len(vertices))
	for v, i in vertices {
		col := dvui.Color(v.col)
		if texture != nil && b.straight_alpha do col = dvui.color_from_pma(v.col)
		b.colors[i] = {f32(col.r) / 255, f32(col.g) / 255, f32(col.b) / 255, f32(col.a) / 255}
	}

	return check(
		sdl.RenderGeometryRaw(
			b.renderer,
			sdl_texture,
			&vertices[0].pos[0],
			size_of(dvui.Vertex),
			raw_data(b.colors),
			size_of(sdl.FColor),
			&vertices[0].uv[0],
			size_of(dvui.Vertex),
			c.int(len(vertices)),
			raw_data(indices),
			c.int(len(indices)),
			size_of(dvui.Vertex_Index),
		),
	)
}

@(private)
texture_create :: proc(
	data: rawptr,
	texture: dvui.Texture,
	pixels: []dvui.Color_PMA,
) -> (
	handle: rawptr,
	ok: bool,
) {
	texture := texture
	texture.handle = create_texture(data, texture, .STATIC) or_return
	if !texture_update(data, texture, pixels, {}, {texture.width, texture.height}) {
		texture_destroy(data, texture)
		return nil, false
	}
	return texture.handle, true
}

@(private)
target_create :: proc(data: rawptr, target: dvui.Texture_Target) -> (handle: rawptr, ok: bool) {
	return create_texture(data, dvui.Texture(target), .TARGET)
}

@(private)
create_texture :: proc(
	data: rawptr,
	texture: dvui.Texture,
	access: sdl.TextureAccess,
) -> (
	handle: rawptr,
	ok: bool,
) {
	b := (^Backend)(data)
	t := sdl.CreateTexture(b.renderer, .RGBA32, access, c.int(texture.width), c.int(texture.height))
	check(t != nil) or_return
	blend_mode := sdl.BLENDMODE_BLEND if b.straight_alpha else sdl.BLENDMODE_BLEND_PREMULTIPLIED
	scale_mode := sdl.ScaleMode.LINEAR if texture.interpolation == .Linear else .NEAREST
	if !check(sdl.SetTextureScaleMode(t, scale_mode)) ||
	   !check(sdl.SetTextureBlendMode(t, blend_mode)) {
		sdl.DestroyTexture(t)
		return nil, false
	}
	return t, true
}

@(private)
texture_update :: proc(
	data: rawptr,
	texture: dvui.Texture,
	pixels: []dvui.Color_PMA,
	top_left, bottom_right: [2]int,
) -> bool {
	size := bottom_right - top_left
	rect := sdl.Rect{c.int(top_left.x), c.int(top_left.y), c.int(size.x), c.int(size.y)}
	sdl_texture := (^sdl.Texture)(texture.handle)
	if (^Backend)(data).straight_alpha {
		straight := make([]dvui.Color, size.x * size.y)
		defer delete(straight)
		for &color, i in straight {
			x, y := top_left.x + i % size.x, top_left.y + i / size.x
			color = dvui.color_from_pma(pixels[y * texture.width + x])
		}
		return check(sdl.UpdateTexture(sdl_texture, &rect, raw_data(straight), c.int(size.x * size_of(dvui.Color))))
	}
	first := raw_data(pixels[top_left.y * texture.width + top_left.x:])
	return check(sdl.UpdateTexture(sdl_texture, &rect, first, c.int(texture.width * size_of(dvui.Color_PMA))))
}

@(private)
texture_destroy :: proc(data: rawptr, texture: dvui.Texture) {
	sdl.DestroyTexture((^sdl.Texture)(texture.handle))
}

@(private)
target_clear :: proc(data: rawptr, target: dvui.Texture_Target) -> bool {
	b := (^Backend)(data)
	previous := sdl.GetRenderTarget(b.renderer)
	check(sdl.SetRenderTarget(b.renderer, (^sdl.Texture)(target.handle))) or_return
	defer check(sdl.SetRenderTarget(b.renderer, previous))
	check(sdl.SetRenderDrawColor(b.renderer, 0, 0, 0, 0)) or_return
	return check(sdl.RenderClear(b.renderer))
}

@(private)
target_read :: proc(data: rawptr, target: dvui.Texture_Target, pixels: []dvui.Color_PMA) -> bool {
	b := (^Backend)(data)
	previous := sdl.GetRenderTarget(b.renderer)
	check(sdl.SetRenderTarget(b.renderer, (^sdl.Texture)(target.handle))) or_return
	defer check(sdl.SetRenderTarget(b.renderer, previous))

	surface := sdl.RenderReadPixels(b.renderer, nil)
	check(surface != nil) or_return
	defer sdl.DestroySurface(surface)
	converted := sdl.ConvertSurface(surface, .RGBA32)
	check(converted != nil) or_return
	defer sdl.DestroySurface(converted)

	for y in 0 ..< target.height {
		row := ([^]dvui.Color_PMA)(uintptr(converted.pixels) + uintptr(y) * uintptr(converted.pitch))
		copy(pixels[y * target.width:][:target.width], row[:target.width])
	}
	return true
}

@(private)
target_set :: proc(data: rawptr, target: Maybe(dvui.Texture_Target)) -> bool {
	texture: Maybe(^sdl.Texture)
	if t, ok := target.?; ok do texture = (^sdl.Texture)(t.handle)
	return check(sdl.SetRenderTarget((^Backend)(data).renderer, texture))
}
