package dvui

import "core:log"
import "core:math"
import "core:mem/virtual"
import "core:slice"
import "core:strings"
import fc "font_cache"

// Where to render. Nil texture is the screen.
//
// Offset is subtracted from all positions. It is the point of the screen where the texture starts.
Render_Target :: struct {
	texture: Maybe(Texture_Target),
	offset:  Point_Physical,
}

@(private)
Render_Command :: struct {
	content:        Render_Content,
	clip_rect:      Rect_Physical,
	target:         Render_Target,
	alpha:          f32,
	snap_to_pixels: bool,
}

// Text is not converted to triangles, because its glyphs can move in the atlas before the end of the frame.
@(private)
Render_Content :: union {
	Render_Triangles,
	Render_Text,
}

@(private)
Render_Triangles :: struct {
	using triangles: Triangles,
	texture:         Maybe(Texture),
}

// Parameters of render_text.
@(private)
Render_Text :: struct {
	font:            Font,
	text:            string,
	rs:              Rect_Scale,
	color:           Paint,
	pos:             Maybe(Point_Physical),
	background:      Maybe(Color),
	selection:       [2]int,
	selection_color: Color,
	rotation:        f32,
	kerning:         bool,
}

@(private)
render_command :: proc(w: ^Window, content: Render_Content) -> Render_Command {
	return {content, w.clip_rect, w.render_target, w.alpha, w.snap_to_pixels}
}

// Whether rendering must wait until widgets below the current subwindow are rendered. Textures are rendered
// immediately, because the application can use them in the same frame.
@(private = "file")
render_deferred :: proc(w: ^Window) -> bool {
	return w.current_subwindow != w.subwindows[0] && w.render_target.texture == nil
}

// Current subwindow must be the lowest one.
@(private)
render_commands :: proc(commands: []Render_Command) {
	w := current_window()
	previous := w.snap_to_pixels
	for command in commands {
		render_target_set(command.target)
		clip_set(command.clip_rect)
		w.alpha = command.alpha
		w.snap_to_pixels = command.snap_to_pixels
		switch c in command.content {
		case Render_Triangles:
			render_triangles(c.triangles, c.texture)
		case Render_Text:
			render_text(
				c.font,
				c.text,
				c.rs,
				c.color,
				c.pos,
				c.background,
				c.selection,
				c.selection_color,
				c.rotation,
				c.kerning,
			)
		}
	}
	w.snap_to_pixels = previous
}

// Returns the previous target, so it can be set again later. Does not change clipping. When rendering into a texture
// ends, strokes drawn with after are added to it.
render_target_set :: proc(target: Render_Target) -> (previous: Render_Target) {
	w := current_window()
	previous = w.render_target
	if texture, ok := previous.texture.?; ok && target.texture != previous.texture {
		after := &w.current_subwindow.render_after
		waiting := slice.clone(after[:], frame_allocator())
		clear(after)
		clip_rect, alpha := w.clip_rect, w.alpha
		for command, i in waiting {
			if command.target.texture == texture {
				render_commands(waiting[i:i + 1])
			} else {
				append(after, command)
			}
		}
		w.clip_rect, w.alpha = clip_rect, alpha
	}
	if w.backend.target_set(w.backend.data, target.texture) do w.render_target = target
	return
}

@(require_results)
clip_get :: proc() -> Rect_Physical {
	return current_window().clip_rect
}

// The part of clip_get where widgets react to the mouse. They are different only between picture_begin and picture_end.
@(require_results)
input_clip_get :: proc() -> Rect_Physical {
	w := current_window()
	return rect_intersect(w.clip_rect, w.input_rect)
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

	if render_deferred(w) {
		allocator := virtual.arena_allocator(&w.render_arena)
		copied := triangles
		copied.vertices = slice.clone(triangles.vertices, allocator)
		copied.indices = slice.clone(triangles.indices, allocator)
		append(&w.current_subwindow.render, render_command(w, Render_Triangles{copied, texture}))
		return
	}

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

// Draws a single line of text. Newlines look like narrow spaces. Draws nothing when rs.r is outside of clipping.
//
// - A gradient without an anchor covers rs.r.
// - pos is the top left corner of the text. The default is the top left corner of rs.r.
// - background fills rs.r from its top left corner to the end of the text.
// - selection are indices in text where the selected part starts and ends. Its color comes from the theme by default.
// - rotation is in radians and goes clockwise around pos. It does not apply to background, selection and lines
//   of the font.
// - Nil kerning means the setting from Window.
render_text :: proc(
	font: Font,
	text: string,
	rs: Rect_Scale,
	color: Paint,
	pos: Maybe(Point_Physical) = nil,
	background: Maybe(Color) = nil,
	selection := [2]int{},
	selection_color: Maybe(Color) = nil,
	rotation: f32 = 0,
	kerning: Maybe(bool) = nil,
) {
	w := current_window()
	if len(text) == 0 || font.size * rs.s <= 0 || rect_empty(rect_intersect(w.clip_rect, rs.r)) do return
	if render_deferred(w) {
		allocator := virtual.arena_allocator(&w.render_arena)
		font := font
		font.family = strings.clone(font.family, allocator)
		color := color
		if g, ok := color.(^Gradient); ok {
			// The original one can stop existing before the end of the frame.
			copied := new_clone(g^, allocator)
			copied.stops = slice.clone(g.stops, allocator)
			if shape, scattered := &copied.shape.(Gradient_Scattered); scattered {
				shape.points = slice.clone(shape.points, allocator)
			}
			color = copied
		}
		content := Render_Text {
			font            = font,
			text            = strings.clone(text, allocator),
			rs              = rs,
			color           = color,
			pos             = pos,
			background      = background,
			selection       = selection,
			selection_color = selection_color.? or_else theme_selection_color(&w.theme),
			rotation        = rotation,
			kerning         = kerning.? or_else w.kerning,
		}
		append(&w.current_subwindow.render, render_command(w, content))
		return
	}
	temp := virtual.arena_temp_begin(&w.arena)
	defer virtual.arena_temp_end(temp)

	// Place glyphs. Making room can move glyphs in the atlas, so start again after it.
	fonts := &w.fonts
	cache := &fonts.cache
	fonts.time += 1
	sized := font_sized(w, font, rs.s)
	placed := make([dynamic]Placed_Glyph, 0, len(text), frame_allocator())
	for {
		it := Glyph_Iterator {
			w       = w,
			sized   = sized,
			text    = text,
			kerning = kerning.? or_else w.kerning,
			draw    = true,
		}
		for g in glyph_iterate(&it) do append(&placed, g)
		if !it.no_room do break
		if !fc.make_room(cache, fonts.time) {
			log.errorf("Text has too many different glyphs: %v", text)
			rect_fill(rs.r, {}, MAGENTA)
			return
		}
		clear(&placed)
	}

	// Copy new glyphs from the atlas to its texture.
	if fonts.atlas.width != cache.width || fonts.atlas.height != cache.height {
		if fonts.atlas.handle != nil do texture_destroy(fonts.atlas)
		fonts.atlas = texture_create(transmute([]Color_PMA)cache.pixels, cache.width, cache.height)
		if fonts.atlas.handle == nil {
			fonts.atlas = {}
			rect_fill(rs.r, {}, MAGENTA)
			return
		}
	} else if cache.dirty_min.x < cache.dirty_max.x && cache.dirty_min.y < cache.dirty_max.y {
		texture_update(fonts.atlas, transmute([]Color_PMA)cache.pixels, cache.dirty_min, cache.dirty_max)
	}
	cache.dirty_min = {cache.width, cache.height}
	cache.dirty_max = {}

	// Glyphs which extend to the left of the text move the whole text to the right. Measuring counts with it.
	fraction := sized.fraction
	left: f32 = 0
	for g in placed do left = min(left, g.box.x)
	start := pos.? or_else rect_top_left(rs.r)
	if w.snap_to_pixels do start = {math.round(start.x), math.round(start.y)}
	origin := start + {-left, sized.baseline} * fraction

	vertices := make([dynamic]Vertex, 0, 4 * len(placed), frame_allocator())
	indices := make([dynamic]Vertex_Index, 0, 6 * len(placed), frame_allocator())
	pma := color_to_pma(paint_vertex_color(color))
	atlas_size := [2]f32{f32(cache.width), f32(cache.height)}
	right := origin.x // End of the last visible glyph.
	bottom := start.y + sized.height * fraction * font.line_height_factor
	selection_left, selection_right: Maybe(f32)
	for g in placed {
		if g.start >= selection[0] && g.start < selection[1] {
			if selection_left == nil do selection_left = origin.x + min(g.x, g.box.x) * fraction
			selection_right = origin.x + g.next_x * fraction
		}
		if g.box.w == 0 do continue
		r := rect_offset(rect_scale(g.box, fraction, Rect_Physical), origin)
		right = r.x + r.w
		bottom = max(bottom, r.y + r.h)

		uv := [2]f32{f32(g.atlas.x), f32(g.atlas.y)} / atlas_size
		uv_end := uv + {g.box.w, g.box.h} / atlas_size
		first := Vertex_Index(len(vertices))
		append(
			&vertices,
			Vertex{rect_top_left(r), pma, uv},
			Vertex{rect_top_right(r), pma, {uv_end.x, uv.y}},
			Vertex{rect_bottom_right(r), pma, uv_end},
			Vertex{rect_bottom_left(r), pma, {uv.x, uv_end.y}},
		)
		append(&indices, first, first + 2, first + 1, first, first + 3, first + 2)
	}

	if c, ok := background.?; ok {
		rect_fill(rect_from_points(rect_top_left(rs.r), Point_Physical{right, bottom}), {}, c)
	}
	if x, ok := selection_left.?; ok {
		r := rect_from_points(Point_Physical{x, start.y}, Point_Physical{selection_right.?, bottom})
		rect_fill(r, {}, selection_color.? or_else theme_selection_color(&w.theme))
	}

	line_color := paint_with_anchor(color, rs.r)
	m_height := f32(sized.m_height) * fraction
	if font.underline > 0 {
		y := origin.y + m_height * 0.2
		if w.snap_to_pixels do y = math.round(y)
		rect_fill({origin.x, y, right - origin.x, max(rs.s, m_height * font.underline)}, {}, line_color)
	}
	if font.strike > 0 {
		thickness := max(rs.s, m_height * font.strike)
		y := origin.y - (m_height + thickness) / 2
		if w.snap_to_pixels do y = math.round(y)
		rect_fill({origin.x, y, right - origin.x, thickness}, {}, line_color)
	}

	triangles := triangles_make(vertices[:], indices[:])
	triangles_rotate(&triangles, start, rotation)
	if g, ok := color.(^Gradient); ok {
		// Glyphs already have a texture, so the gradient can only change colors of their corners.
		for &v in triangles.vertices do v.col = color_to_pma(color_opacity(gradient_color(g, rs.r, v.pos), w.alpha))
	}
	render_triangles(triangles, fonts.atlas)
}
