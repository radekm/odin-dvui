package dvui

import "base:runtime"
import "core:bytes"
import "core:log"
import "core:math"
import "core:mem/virtual"
import "core:slice"

// By default the whole icon has the color of text.
Icon_Init :: struct {
	original_colors: bool, // Use colors from the file unless they are replaced by the following fields.
	// A gradient without an anchor covers the whole icon.
	fill_color:      Paint,
	stroke_color:    Paint,
	// Replaces widths of all lines. The unit is the same as in the file, see tvg_size.
	stroke_width:    Maybe(f32),
}

// Shows an icon in the TinyVG format (https://tinyvg.tech). It is usually part of the program:
//
//     dvui.icon(#load("trash.tvg"))
//
// The icon is as high as a line of text unless opts contains min_size_content. Its width can be zero, then it is
// computed from the height. When there is less space, the whole icon is smaller and gravity places it. When there is
// more space because of expand, it is stretched unless expand is .Ratio.
icon :: proc(tvg: []byte, init: Icon_Init = {}, opts: Options = {}, loc := #caller_location) {
	o := options_override({name = "Icon"}, options_edited(opts, loc))
	size := o.min_size_content.? or_else {h = font_text_height(options_font(o))}
	if size.w == 0 {
		// The error is logged by render_icon.
		image, ok := tvg_size(tvg)
		size.w = size.h * image.w / image.h if ok else size.h
	}
	o.min_size_content = size

	wd := widget_init(o, loc = loc)
	widget_register(&wd)
	widget_draw_background(&wd)
	defer widget_finish(&wd)
	if !widget_visible(&wd) do return
	r := widget_rect(&wd, .Content)
	// The tolerance is for rounding errors.
	is_small := r.w < size.w - 0.001 || r.h < size.h - 0.001
	if is_small || o.expand == .Ratio {
		r = place_in(r, size, .Ratio, {o.gravity_x.? or_else 0, o.gravity_y.? or_else 0})
	}
	rs := screen_rect_scale(wd.parent, r)
	render_icon(tvg, rs, options_paint(o, .Text), init, o.rotation.? or_else 0, loc)
}

Button_Icon_Init :: struct {
	button: Button_Init,
	icon:   Icon_Init,
}

// Button with an icon. The icon fills the button and keeps its ratio. Set the size of the icon by min_size_content.
button_icon :: proc(
	tvg: []byte,
	init: Button_Icon_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	clicked: bool,
) {
	opts := opts
	opts = options_edited(opts, loc)
	b := button_begin(init.button, options_override({name = "Button_Icon", padding = rect_all(4)}, opts), loc)
	defer button_end(b)
	icon_opts := Options {
		gravity_x        = 0.5,
		gravity_y        = 0.5,
		expand           = .Ratio,
		min_size_content = opts.min_size_content,
	}
	icon(tvg, init.icon, options_override(b.content_options, icon_opts), loc)
	return b.clicked
}

Button_Label_And_Icon_Init :: struct {
	icon_first: bool, // The icon is on the left side of the text.
	button:     Button_Init,
	icon:       Icon_Init,
}

// Button with a text and an icon. The icon is at the right edge and the text is in the middle of the remaining space.
button_label_and_icon :: proc(
	text: string,
	tvg: []byte,
	init: Button_Label_And_Icon_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	clicked: bool,
) {
	b := button_begin(init.button, options_override({name = "Button_Label_And_Icon"}, opts), loc)
	defer button_end(b)
	if box({dir = .Horizontal}, {expand = .Horizontal, gravity_y = 0.5}) {
		o := options_override(b.content_options, {gravity_x = 0 if init.icon_first else 1, gravity_y = 0.5})
		icon(tvg, init.icon, o, loc)
		label(text, {align = {0.5, 0}}, options_override(b.content_options, {expand = .Both, gravity_y = 0.5}))
	}
	return b.clicked
}

// Draws an icon in the TinyVG format into rs.r. See Icon_Init for other colors than color.
//
// - rotation is in radians and goes clockwise around the center of rs.r.
// - loc is used only for logging of errors. Files with errors are not drawn.
render_icon :: proc(
	tvg: []byte,
	rs: Rect_Scale,
	color: Paint,
	init: Icon_Init = {},
	rotation: f32 = 0,
	loc := #caller_location,
) {
	w := current_window()
	r := rs.r
	if !(r.w > 0 && r.h > 0) || rect_empty(w.clip_rect) do return
	if rotation == 0 && rect_empty(rect_intersect(w.clip_rect, r)) do return

	// Triangles are made for a height in whole pixels, so they do not have to change in every frame of an animation.
	height := math.ceil(r.h)
	key := Icon_Key{raw_data(tvg), len(tvg), height, -1}
	stroke_width := init.stroke_width
	if width, ok := stroke_width.?; ok {
		key.stroke_width = width if width > 0 else 0
		stroke_width = key.stroke_width
	}
	cached := &w.icons[key]
	if cached != nil && !bytes.equal(cached.tvg, tvg) {
		// The memory contains another icon now.
		icon_data_destroy(cached, w.icons.allocator)
		delete_key(&w.icons, key)
		cached = nil
	}
	if cached == nil {
		mesh, error := tvg_mesh_make(tvg, height, stroke_width, w.icons.allocator)
		// The empty mesh stays in the cache, so the error is not repeated in every frame.
		if error != "" {
			log.errorf("Icon cannot be drawn because %v", error, location = loc)
			tvg_mesh_destroy(&mesh)
			mesh = {}
		}
		w.icons[key] = {
			mesh = mesh,
			tvg  = bytes.clone(tvg, w.icons.allocator),
		}
		cached = &w.icons[key]
	}
	cached.used = true
	mesh := &cached.mesh
	if len(mesh.indices) == 0 do return

	temp := virtual.arena_temp_begin(&w.arena)
	defer virtual.arena_temp_end(temp)
	vertices := slice.clone(mesh.vertices[:], frame_allocator())
	size, _ := tvg_size(tvg)
	scale := Point_Physical{r.w / (height * size.w / size.h), r.h / height}

	Batch :: struct {
		texture:     Maybe(Texture),
		indices_end: int,
		skip:        bool, // It is transparent.
	}
	batches := make([dynamic]Batch, 0, len(mesh.parts), frame_allocator())
	vertex_start: int
	for part in mesh.parts {
		triangles := Triangles {
			vertices = vertices[vertex_start:part.vertex_end],
			bounds   = mesh.bounds,
		}
		vertex_start = part.vertex_end
		batch := Batch {
			indices_end = part.indices_end,
		}
		paint := init.stroke_color if part.is_stroke else init.fill_color
		original, has_original_gradient := part.color.(Tvg_Gradient)
		if paint == nil && init.original_colors && has_original_gradient {
			// The gradient is applied before positions change, so it is stretched together with the icon.
			stops: [2]Gradient_Stop
			gradient := tvg_gradient_convert(original, &stops)
			triangles_color(triangles, paint_vertex_color(&gradient))
			batch.texture = paint_texture(triangles, &gradient)
			for &v in triangles.vertices do v.pos = rect_top_left(r) + v.pos * scale
		} else {
			if paint == nil do paint = part.color.(Color) if init.original_colors else color
			paint = paint_with_anchor(paint, r)
			vertex_color := paint_vertex_color(paint)
			for &v in triangles.vertices do v.pos = rect_top_left(r) + v.pos * scale
			triangles_color(triangles, vertex_color)
			batch.texture = paint_texture(triangles, paint)
			batch.skip = vertex_color.a == 0
		}
		// Parts with the same texture are drawn together.
		last := len(batches) - 1
		if last >= 0 && batches[last].texture == batch.texture && batches[last].skip == batch.skip {
			batches[last] = batch
		} else {
			append(&batches, batch)
		}
	}
	triangles := triangles_make(vertices, mesh.indices[:])
	triangles_rotate(&triangles, rect_center(r), rotation)
	indices_start: int
	for batch in batches {
		indices := triangles.indices[indices_start:batch.indices_end]
		indices_start = batch.indices_end
		if !batch.skip do render_triangles({triangles.vertices, indices, triangles.bounds}, batch.texture)
	}
}

// Key of triangles of an icon. The data can change without changing its address, so Icon_Data contains a copy.
@(private)
Icon_Key :: struct {
	tvg:          rawptr,
	tvg_length:   int,
	height:       f32,
	stroke_width: f32, // -1 means widths from the file.
}

@(private)
Icon_Data :: struct {
	mesh: Tvg_Mesh, // Empty when the file has errors.
	tvg:  []byte,
	used: bool, // In this frame.
}

@(private)
icon_data_destroy :: proc(icon: ^Icon_Data, allocator: runtime.Allocator) {
	tvg_mesh_destroy(&icon.mesh)
	delete(icon.tvg, allocator)
}

// Removes triangles of icons which were not drawn in the previous frame.
@(private)
icons_reset :: proc(w: ^Window) {
	for key, &icon in w.icons {
		if icon.used {
			icon.used = false
			continue
		}
		icon_data_destroy(&icon, w.icons.allocator)
		delete_key(&w.icons, key)
	}
}
