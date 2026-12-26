package dvui

import "base:runtime"
import "core:encoding/endian"
import "core:hash"
import core_image "core:image"
import "core:image/jpeg"
import "core:image/png"
import "core:log"
import "core:math"

// Part of the window which is drawn into a texture. The zero value is a picture of nothing.
Picture :: struct {
	target:              Texture_Target, // Without a handle when the picture could not be made.
	rect:                Rect_Physical,
	previous_target:     Render_Target,
	previous_clip_rect:  Rect_Physical,
	previous_input_rect: Rect_Physical,
	previous_alpha:      f32,
}

Picture_Format :: enum {
	Png,
	Jpeg,
}

// Everything drawn until picture_end goes to the picture instead of the screen. The default rect is the content of
// the current parent. It is enlarged to whole pixels. For example to save a plot:
//
//     picture: dvui.Picture
//     if saving do picture = dvui.picture_begin()
//     my_plot()
//     dvui.picture_end(picture)
//     if saving {
//         if file, ok := dvui.picture_encode(picture); ok do os.write_entire_file("plot.png", file)
//     }
//
// - Parts of widgets which are not visible in the window, for example in scroll_area, are in the picture too.
// - What was drawn before is not in the picture, so it is transparent where widgets have no background.
// - Floating windows, menus and other subwindows started inside are not in the picture.
// - When the picture cannot be made, the reason is logged and everything is drawn as usual.
@(require_results)
picture_begin :: proc(rect: Maybe(Rect_Physical) = nil) -> (p: Picture) {
	w := current_window()
	r := rect.? or_else widget_rect_scale(parent_get(), .Content).r
	if rect_empty(r) do return
	left, top := math.floor(r.x), math.floor(r.y)
	r = {left, top, math.ceil(r.x + r.w) - left, math.ceil(r.y + r.h) - top}
	target, ok := target_create(int(r.w), int(r.h))
	if !ok do return
	p = {
		target              = target,
		rect                = r,
		previous_clip_rect  = w.clip_rect,
		previous_input_rect = w.input_rect,
		previous_alpha      = w.alpha,
	}
	w.input_rect = input_clip_get()
	w.clip_rect = r
	// It is applied to the whole picture at the end.
	w.alpha = 1
	p.previous_target = render_target_set({target, rect_top_left(r)})
	return
}

// Draws the picture to the screen. Its texture exists until the end of the frame.
picture_end :: proc(p: Picture) {
	if p.target.handle == nil do return
	w := current_window()
	render_target_set(p.previous_target)
	w.clip_rect = p.previous_clip_rect
	w.input_rect = p.previous_input_rect
	w.alpha = p.previous_alpha
	render_texture(Texture(p.target), {p.rect, 1})
	texture_destroy(Texture(p.target))
}

// Returns content of an image file. Call it after picture_end in the same frame. It is slow because it waits for
// the renderer.
//
// - quality is from 1 to 100 and applies only to JPEG.
// - background is drawn behind the picture. By default it is white in JPEG, which cannot be transparent.
@(require_results)
picture_encode :: proc(
	p: Picture,
	format := Picture_Format.Png,
	quality := 90,
	background: Maybe(Color) = nil,
	allocator := context.allocator,
) -> (
	file: []byte,
	ok: bool,
) {
	if p.target.handle == nil do return
	pixels := target_read(p.target) or_return
	defer delete(pixels)
	if color, has_color := background.?; has_color || format == .Jpeg {
		behind := color_to_pma(color if has_color else WHITE)
		for &c in pixels {
			transparent := 255 - u16(c.a)
			for &channel, i in c do channel = u8(min(255, u16(channel) + (u16(behind[i]) * transparent + 127) / 255))
		}
	}
	bytes := runtime.Raw_Dynamic_Array {
		data      = raw_data(colors_from_pma(pixels)),
		len       = len(pixels) * size_of(Color),
		cap       = len(pixels) * size_of(Color),
		allocator = runtime.nil_allocator(),
	}
	img := core_image.Image {
		width    = p.target.width,
		height   = p.target.height,
		channels = 4,
		depth    = 8,
		pixels   = transmute([dynamic]byte)bytes,
	}

	// Other programs then show the picture in the size which it has in the window.
	dots_per_inch := 72 * current_window().natural_scale
	output := make([dynamic]byte, allocator)
	error: core_image.Error
	switch format {
	case .Png:
		error = png.save_to_buffer(&output, &img)
		if error != nil do break
		// The chunk pHYs with the number of pixels in one meter comes after the first chunk.
		chunk: [21]byte
		endian.unchecked_put_u32be(chunk[0:], 9)
		copy(chunk[4:], "pHYs")
		dots_per_meter := u32(math.round(dots_per_inch / 0.0254))
		endian.unchecked_put_u32be(chunk[8:], dots_per_meter)
		endian.unchecked_put_u32be(chunk[12:], dots_per_meter)
		chunk[16] = 1
		endian.unchecked_put_u32be(chunk[17:], hash.crc32(chunk[4:17]))
		inject_at(&output, 33, ..chunk[:])
	case .Jpeg:
		error = jpeg.save_to_buffer(&output, &img, quality = quality)
		if error != nil do break
		// The first segment is JFIF.
		output[13] = 1
		endian.unchecked_put_u16be(output[14:], u16(math.round(dots_per_inch)))
		endian.unchecked_put_u16be(output[16:], u16(math.round(dots_per_inch)))
	}
	if error != nil {
		log.errorf("Cannot encode picture %vx%v: %v", img.width, img.height, error)
		delete(output)
		return nil, false
	}
	return output[:], true
}
