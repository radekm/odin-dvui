package dvui

import "base:runtime"
import "core:bytes"
import "core:fmt"
import core_image "core:image"
import _ "core:image/jpeg"
import _ "core:image/png"
import "core:log"
import "core:math"
import "core:mem/virtual"
import "core:reflect"
import "core:slice"

// Image in one of these forms:
//
// - Bytes of a PNG or JPEG file. Other formats from core:image can be used too when the program imports them,
//   for example by import _ "core:image/bmp".
// - Pixels in rows from the top.
// - Texture, which is still owned by the caller.
Image_Source :: union {
	[]byte,
	Image_Pixels,
	Image_Pixels_PMA,
	Texture,
}

Image_Pixels :: struct {
	pixels:        []Color,
	width, height: int,
}

Image_Pixels_PMA :: struct {
	pixels:        []Color_PMA,
	width, height: int,
}

// How to find out that the image changed. Textures are never checked.
Image_Invalidation :: enum {
	// It has another address, length, width or height. Changes at the same address are only noticed after
	// image_invalidate, so do not use it for temporary memory.
	Address,
	// Its bytes are different. They are compared in each frame and the window keeps their copy.
	Content,
	// Make the texture again each time the image is drawn. Useful for a video.
	Always,
}

// What to do with an image whose minimal size is larger than the available space.
Image_Shrink :: enum {
	None, // Crop it.
	Horizontal, // Fit the width and crop the height.
	Vertical, // Fit the height and crop the width.
	Both, // Fit both and ignore the ratio.
	Ratio, // Fit both and keep the ratio.
	Cover, // Fill the space, keep the ratio and crop the rest. With expand = .Both it also enlarges small images.
}

Image_Init :: struct {
	shrink:        Maybe(Image_Shrink), // By default it is the same as expand.
	// Part of the image to show, the whole one is {0, 0, 1, 1}. Negative width or height flips the image,
	// for example {1, 0, -1, 1}.
	uv:            Maybe(Rect),
	interpolation: Texture_Interpolation, // Not used for textures, they have their own.
	invalidation:  Image_Invalidation,
}

// Shows an image:
//
//     dvui.image(#load("photo.jpg"))
//
// One pixel of the image is one logical unit unless opts contains min_size_content. When only its width or height is
// zero, it is computed from the other one. The position of a cropped image depends on gravity.
image :: proc(source: Image_Source, init: Image_Init = {}, opts: Options = {}, loc := #caller_location) {
	o := options_override({name = "Image"}, options_edited(opts, loc))
	data := image_data_get(source, init.interpolation, init.invalidation, loc)
	size := o.min_size_content.? or_else data.size
	if size.w == 0 && data.size.h > 0 do size.w = size.h * data.size.w / data.size.h
	if size.h == 0 && data.size.w > 0 do size.h = size.w * data.size.h / data.size.w
	o.min_size_content = size

	expand := o.expand.? or_else .None
	shrink: Image_Shrink
	switch expand {
	case .None:
		shrink = .None
	case .Horizontal:
		shrink = .Horizontal
	case .Vertical:
		shrink = .Vertical
	case .Both:
		shrink = .Both
	case .Ratio:
		shrink = .Ratio
		o.expand = .Both // The ratio is handled below.
	}
	shrink = init.shrink.? or_else shrink

	wd := widget_init(o, loc = loc)
	widget_register(&wd)
	defer {
		if o.data_out != nil do o.data_out^ = wd
		widget_finish(&wd)
	}

	available := widget_rect(&wd, .Content)
	wider, higher := size.w > available.w, size.h > available.h
	// The ratio is kept only when the image is enlarged. Making it smaller depends on shrink.
	if expand == .Ratio && (wider || higher) do expand = .None
	gravity := Gravity{o.gravity_x.? or_else 0, o.gravity_y.? or_else 0}
	r := place_in(available, size, expand, gravity)
	if shrink == .Cover && (expand == .Both || (wider && higher)) {
		if size.w > 0 && size.h > 0 && available.w > 0 && available.h > 0 {
			scale := max(available.w / size.w, available.h / size.h)
			r.w, r.h = size.w * scale, size.h * scale
			r.x -= gravity.x * (r.w - available.w)
			r.y -= gravity.y * (r.h - available.h)
		}
	} else if shrink == .Ratio && (wider || higher) {
		r = place_in(available, size, .Ratio, gravity)
	} else {
		if wider && shrink != .Horizontal && shrink != .Both {
			r.w = size.w
			r.x -= gravity.x * (size.w - available.w)
		}
		if higher && shrink != .Vertical && shrink != .Both {
			r.h = size.h
			r.y -= gravity.y * (size.h - available.h)
		}
	}

	previous_clip := clip_get()
	defer clip_set(previous_clip)
	if r.w > available.w || r.h > available.h {
		clip_set(rect_intersect(previous_clip, widget_rect_scale(&wd, .Background).r))
	}

	// Border and background are around the image, not around the available space.
	r = rect_outset(r, o.padding.? or_else {})
	r = rect_outset(r, o.border.? or_else {})
	wd.rect = rect_outset(r, o.margin.? or_else {})
	wd.rect_scale = screen_rect_scale(wd.parent, wd.rect)

	rotation := o.rotation.? or_else 0
	background: Maybe(Color)
	if rotation == 0 {
		widget_draw_background(&wd)
	} else if o.background.? or_else false {
		// The border is not drawn because it cannot be rotated.
		background = options_color(o, .Fill)
	}

	rs := widget_rect_scale(&wd, .Content)
	// Do not make textures of images which are not visible. A rotated image stays inside of the circle around it.
	bounds := rs.r
	if rotation != 0 {
		radius := math.hypot(bounds.w, bounds.h) / 2
		center := rect_center(bounds)
		bounds = {center.x - radius, center.y - radius, 2 * radius, 2 * radius}
	}
	if rect_empty(rs.r) || rect_empty(rect_intersect(bounds, clip_get())) do return
	texture, ok := image_data_texture(data, source, loc)
	if !ok do return
	uv := init.uv.? or_else {0, 0, 1, 1}
	render_texture(texture, rs, rotation, corners = wd.options.corners.? or_else {}, uv = uv, background = background)
}

// Returns width and height in pixels. An image which cannot be read has size 10x10.
@(require_results)
image_size :: proc(
	source: Image_Source,
	invalidation := Image_Invalidation.Address,
	loc := #caller_location,
) -> Size {
	return image_data_get(source, .Linear, invalidation, loc).size
}

// Returns the texture which image would draw. Use it only in this frame. The window destroys it when it was not used
// in the previous frame.
@(require_results)
image_texture :: proc(
	source: Image_Source,
	interpolation := Texture_Interpolation.Linear,
	invalidation := Image_Invalidation.Address,
	loc := #caller_location,
) -> (
	texture: Texture,
	ok: bool,
) #optional_ok {
	return image_data_texture(image_data_get(source, interpolation, invalidation, loc), source, loc)
}

// Forgets the texture made from the source. Call it after changing pixels at the same address.
image_invalidate :: proc(source: Image_Source) {
	w := current_window()
	key, _ := image_key(source)
	for interpolation in Texture_Interpolation {
		key.interpolation = interpolation
		_, data := delete_key(&w.images, key)
		if data == nil do continue
		if data.texture.handle != nil do texture_destroy(data.texture)
		image_data_free(data, w.images.allocator)
	}
}

// Makes a texture which is not managed by the window, so the source can be freed. Destroy it with texture_destroy.
@(require_results)
texture_from_image :: proc(
	source: Image_Source,
	interpolation := Texture_Interpolation.Linear,
	loc := #caller_location,
) -> (
	texture: Texture,
	ok: bool,
) #optional_ok {
	arena: virtual.Arena
	defer virtual.arena_destroy(&arena)
	result, error := image_read(source, false, &arena)
	if error != "" {
		log.errorf("Image cannot be read because %v", error, location = loc)
		return
	}
	return texture_create(result.pixels, result.width, result.height, interpolation)
}

// Different images have different keys, so they never share a texture by accident.
@(private)
Image_Key :: struct {
	type:                  typeid, // Variant of Image_Source.
	address:               rawptr,
	length, width, height: int, // Files have no width and height here.
	interpolation:         Texture_Interpolation,
}

@(private)
Image_Data :: struct {
	size:          Size,
	texture:       Texture, // Without a handle until the image is drawn and also when it cannot be drawn.
	interpolation: Texture_Interpolation,
	stale:         bool, // The texture must be made or updated before drawing.
	failed:        bool, // The error is already logged.
	content:       []byte, // Copy of the source for .Content.
	used:          bool, // In this frame.
	drawn:         bool, // The same, but the widget was also visible.
}

@(private = "file")
image_key :: proc(source: Image_Source) -> (key: Image_Key, content: []byte) {
	key.type = reflect.union_variant_typeid(source)
	switch s in source {
	case []byte:
		content = s
	case Image_Pixels:
		content = slice.to_bytes(s.pixels)
		key.width, key.height = s.width, s.height
	case Image_Pixels_PMA:
		content = slice.to_bytes(s.pixels)
		key.width, key.height = s.width, s.height
	case Texture:
	}
	key.address, key.length = raw_data(content), len(content)
	return
}

// Finds or adds the image and checks whether it changed. The result is valid only in this frame.
@(private = "file")
image_data_get :: proc(
	source: Image_Source,
	interpolation: Texture_Interpolation,
	invalidation: Image_Invalidation,
	loc: runtime.Source_Code_Location,
) -> (
	data: ^Image_Data,
) {
	w := current_window()
	if texture, ok := source.(Texture); ok {
		size := Size{f32(texture.width), f32(texture.height)}
		return new_clone(Image_Data{size = size, texture = texture}, frame_allocator())
	}

	allocator := w.images.allocator
	key, content := image_key(source)
	key.interpolation = interpolation
	data = w.images[key]
	changed := data == nil
	if data == nil {
		data = new_clone(Image_Data{interpolation = interpolation}, allocator)
		w.images[key] = data
	}
	data.used = true
	if invalidation == .Content && !bytes.equal(data.content, content) {
		delete(data.content, allocator)
		data.content = bytes.clone(content, allocator)
		changed = true
	}
	if changed do data.failed = false
	if !changed && invalidation != .Always do return

	data.stale = true
	arena: virtual.Arena
	defer virtual.arena_destroy(&arena)
	result, error := image_read(source, true, &arena)
	if error == "" {
		data.size = {f32(result.width), f32(result.height)}
		return
	}
	data.size = {10, 10}
	data.stale = false
	if data.texture.handle != nil do texture_destroy(data.texture)
	data.texture = {}
	if !data.failed do log.errorf("Image cannot be read because %v", error, location = loc)
	data.failed = true
	return
}

@(private = "file")
image_data_texture :: proc(
	data: ^Image_Data,
	source: Image_Source,
	loc: runtime.Source_Code_Location,
) -> (
	texture: Texture,
	ok: bool,
) {
	if data.stale {
		data.stale = false
		arena: virtual.Arena
		defer virtual.arena_destroy(&arena)
		result, error := image_read(source, false, &arena)
		old := data.texture
		data.texture = {}
		// The texture can be updated only when it was not drawn in this frame with its previous content.
		reusable := !data.drawn && old.width == result.width && old.height == result.height
		if error == "" && old.handle != nil && reusable && texture_update(old, result.pixels) {
			data.texture = old
		} else {
			if old.handle != nil do texture_destroy(old)
			if error == "" {
				data.texture = texture_create(result.pixels, result.width, result.height, data.interpolation)
				if data.texture.handle == nil do error = "its texture cannot be created"
			}
		}
		if error != "" && !data.failed do log.errorf("Image cannot be drawn because %v", error, location = loc)
		data.failed = error != ""
	}
	data.drawn = true
	return data.texture, data.texture.handle != nil
}

// Returns only width and height when only_size is set. Pixels can be in the arena or in the source.
@(private = "file")
image_read :: proc(
	source: Image_Source,
	only_size: bool,
	arena: ^virtual.Arena,
) -> (
	result: Image_Pixels_PMA,
	error: string,
) {
	// Decoders do not free everything after an error.
	context.allocator = virtual.arena_allocator(arena)
	context.temp_allocator = context.allocator

	pixels: []Color
	switch s in source {
	case []byte:
		options := core_image.Options{.alpha_add_if_missing}
		if only_size do options += {.do_not_decompress_image}
		file, file_error := core_image.load_from_bytes(s, options)
		if file_error != nil do return {}, fmt.aprintf("its file has error %v", file_error)
		result.width, result.height = file.width, file.height
		if result.width <= 0 || result.height <= 0 do return {}, "its file has no pixels"
		if only_size do return

		count := file.width * file.height
		if file.channels < 1 || file.channels > 4 || (file.depth != 8 && file.depth != 16) {
			return {}, fmt.aprintf("%v channels with %v bits are not supported", file.channels, file.depth)
		}
		if len(file.pixels) < count * file.channels * file.depth / 8 do return {}, "its file has too few pixels"
		if file.channels == 4 && file.depth == 8 {
			pixels = slice.reinterpret([]Color, file.pixels[:])[:count]
			break
		}
		pixels = make([]Color, count)
		if pixels == nil do return {}, "there is not enough memory"
		samples := file.pixels[:]
		samples_16 := slice.reinterpret([]u16, samples)
		for &pixel, i in pixels {
			c: Color
			for k in 0 ..< file.channels {
				at := i * file.channels + k
				c[k] = samples[at] if file.depth == 8 else u8(samples_16[at] >> 8)
			}
			switch file.channels {
			case 1:
				c = {c[0], c[0], c[0], 0xff}
			case 2:
				c = {c[0], c[0], c[0], c[1]}
			case 3:
				c[3] = 0xff
			}
			pixel = c
		}
	case Image_Pixels:
		result.width, result.height = s.width, s.height
		if s.width <= 0 || s.height <= 0 || len(s.pixels) != s.width * s.height {
			return {}, fmt.aprintf("%v pixels are not %vx%v", len(s.pixels), s.width, s.height)
		}
		if only_size do return
		pixels = slice.clone(s.pixels)
		if pixels == nil do return {}, "there is not enough memory"
	case Image_Pixels_PMA:
		if s.width <= 0 || s.height <= 0 || len(s.pixels) != s.width * s.height {
			return {}, fmt.aprintf("%v pixels are not %vx%v", len(s.pixels), s.width, s.height)
		}
		return s, ""
	case Texture:
		return {}, "it is already a texture"
	case:
		return {}, "it has no source"
	}
	result.pixels = colors_to_pma(pixels)
	return
}

@(private)
image_data_free :: proc(data: ^Image_Data, allocator: runtime.Allocator) {
	delete(data.content, allocator)
	free(data, allocator)
}

// Forgets images which were not used in the previous frame and destroys textures which were not drawn in it.
@(private)
images_reset :: proc(w: ^Window) {
	for key, data in w.images {
		if !data.drawn && data.texture.handle != nil {
			append(&w.destroyed_textures, data.texture)
			data.texture = {}
			data.stale = true
		}
		if data.used {
			data.used, data.drawn = false, false
			continue
		}
		image_data_free(data, w.images.allocator)
		delete_key(&w.images, key)
	}
}
