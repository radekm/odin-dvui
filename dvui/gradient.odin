package dvui

import "base:runtime"
import "core:log"
import "core:math"
import "core:slice"
import "core:strings"

// Color or gradient. Nil means the default value.
//
// The gradient must exist until the end of the widget or drawing procedure which gets it. It can be a local variable.
Paint :: union {
	Color,
	^Gradient,
}

// Smooth transition between colors. The simplest one goes from the top to the bottom:
//
//     fire := dvui.Gradient{stops = {{dvui.YELLOW, 0}, {dvui.RED, 1}}}
//     dvui.button("Burn", opts = {color_fill = &fire})
Gradient :: struct {
	// In order of their offsets. Colors continue before the first one and after the last one. Two stops with the same
	// offset make a sharp edge. Not used by Gradient_Scattered.
	stops:  []Gradient_Stop,
	shape:  Gradient_Shape,
	// Where the gradient is. The default is the drawn shape. Set it to share one gradient by more shapes.
	anchor: Maybe(Rect_Physical),
}

Gradient_Stop :: struct {
	color:  Color,
	offset: f32, // 0 to 1
}

Gradient_Shape :: union #no_nil {
	Gradient_Linear,
	Gradient_Radial,
	Gradient_Scattered,
}

Gradient_Linear :: struct {
	// Rotates the gradient clockwise in radians. Zero goes from the top to the bottom.
	angle: f32,
}

// Goes from the center to an ellipse. Positions are fractions of anchor, {0, 0} is the top left corner.
Gradient_Radial :: struct {
	size:     Gradient_Size,
	circle:   bool, // The ellipse is a circle.
	rotation: f32, // Of the ellipse, clockwise in radians.
	center:   Maybe([2]f32), // Of the ellipse. The default is {0.5, 0.5}.
	focus:    Maybe([2]f32), // Where offset 0 is. The default is center.
}

// Where the ellipse ends.
Gradient_Size :: enum {
	Farthest_Corner,
	Closest_Corner,
	Farthest_Side,
	Closest_Side,
}

// Each point has its color and colors between points are mixed according to the distance from them.
Gradient_Scattered :: struct {
	points: []Gradient_Point,
}

Gradient_Point :: struct {
	color: Color,
	pos:   [2]f32, // Fraction of anchor, {0, 0} is the top left corner.
}

// Texture with colors of a gradient. Positions in it depend linearly on positions on the screen.
@(private)
Gradient_Texture :: struct {
	texture: Texture,
	used:    bool, // In this frame.
}

// Converts positions to coordinates in which the color does not depend on anchor.
@(private = "file")
Gradient_Mapping :: struct {
	origin:         Point_Physical,
	x_axis, y_axis: Point_Physical, // Dot products with them are coordinates.
	offset:         [2]f32,
}

// Color of the gradient at pos. Bounds are used when the gradient has no anchor.
@(require_results)
gradient_color :: proc(g: ^Gradient, bounds: Rect_Physical, pos: Point_Physical) -> Color {
	mapping, focus := gradient_mapping(g, bounds)
	return gradient_color_mapped(g, gradient_map(mapping, pos), focus)
}

// Prepares triangles for rendering with the returned texture. Their colors are multiplied by the gradient, so they
// should be white. Bounds are used when the gradient has no anchor.
@(require_results)
gradient_apply :: proc(
	g: ^Gradient,
	triangles: Triangles,
	bounds: Rect_Physical,
) -> (
	texture: Texture,
	ok: bool,
) #optional_ok {
	LINEAR_WIDTH :: 256
	OTHER_WIDTH :: 64
	w := current_window()
	mapping, focus := gradient_mapping(g, bounds)

	// The key contains everything that changes the texture.
	b := strings.builder_make(frame_allocator())
	size := [2]int{OTHER_WIDTH, OTHER_WIDTH}
	low: f32 = -1 // The lowest coordinate in the texture. The highest one is 1.
	switch shape in g.shape {
	case Gradient_Linear:
		size = {LINEAR_WIDTH, 1}
		low = 0
		strings.write_byte(&b, 'l')
	case Gradient_Radial:
		strings.write_byte(&b, 'r')
		focus := focus
		strings.write_bytes(&b, slice.to_bytes(focus[:]))
	case Gradient_Scattered:
		low = 0
		strings.write_byte(&b, 's')
		strings.write_bytes(&b, slice.to_bytes(shape.points))
	}
	if b.buf[0] != 's' do strings.write_bytes(&b, slice.to_bytes(g.stops))
	key := strings.to_string(b)

	cached := &w.gradients[key]
	if cached == nil {
		scattered, is_scattered := g.shape.(Gradient_Scattered)
		if len(scattered.points) == 0 if is_scattered else len(g.stops) == 0 {
			log.error("Gradient has no colors, so it is transparent")
		}
		pixels := make([]Color_PMA, size.x * size.y, frame_allocator())
		for &pixel, i in pixels {
			at := [2]f32{f32(i % size.x), f32(i / size.x)}
			if size.y == 1 {
				at.x /= f32(size.x - 1)
			} else {
				at = low + at / f32(OTHER_WIDTH - 1) * (1 - low)
			}
			pixel = color_to_pma(gradient_color_mapped(g, at, focus))
		}
		texture = texture_create(pixels, size.x, size.y) or_return
		name := strings.clone(key, w.gradients.allocator)
		w.gradients[name] = {
			texture = texture,
		}
		cached = &w.gradients[name]
	}
	cached.used = true

	// Centers of the first and last pixel have the lowest and highest coordinate. The texture is clamped, so
	// coordinates outside of it have the right color too.
	for &v in triangles.vertices {
		uv := (gradient_map(mapping, v.pos) - low) / (1 - low)
		v.uv = (uv * {f32(size.x - 1), f32(size.y - 1)} + 0.5) / {f32(size.x), f32(size.y)}
	}
	return cached.texture, true
}

// Destroys textures which were not used in the previous frame.
@(private)
gradients_reset :: proc(w: ^Window) {
	for key, &g in w.gradients {
		if g.used {
			g.used = false
			continue
		}
		append(&w.destroyed_textures, g.texture)
		delete_key(&w.gradients, key)
		delete(key, w.gradients.allocator)
	}
}

// Color which represents the paint where a gradient cannot be used. It is the first color of the gradient.
@(require_results)
paint_color :: proc(paint: Paint) -> Color {
	switch p in paint {
	case Color:
		return p
	case ^Gradient:
		if shape, ok := p.shape.(Gradient_Scattered); ok {
			if len(shape.points) > 0 do return shape.points[0].color
		} else if len(p.stops) > 0 {
			return p.stops[0].color
		}
	}
	return TRANSPARENT
}

// Mixes two colors. When some of them is a gradient, returns the closer one.
@(require_results)
paint_lerp :: proc(a, b: Paint, t: f32) -> Paint {
	from, from_ok := a.(Color)
	to, to_ok := b.(Color)
	if from_ok && to_ok do return color_lerp(from, to, t)
	return a if t < 0.5 else b
}

// Sets anchor of a gradient which does not have it.
@(private)
paint_with_anchor :: proc(paint: Paint, anchor: Rect_Physical) -> Paint {
	g, ok := paint.(^Gradient)
	if !ok || g.anchor != nil do return paint
	anchored := new_clone(g^, frame_allocator())
	anchored.anchor = anchor
	return anchored
}

// Copies a gradient, because the original one can stop existing before the copy is used.
@(private)
paint_clone :: proc(paint: Paint, allocator: runtime.Allocator) -> Paint {
	g, ok := paint.(^Gradient)
	if !ok do return paint
	copied := new_clone(g^, allocator)
	copied.stops = slice.clone(g.stops, allocator)
	if shape, scattered := &copied.shape.(Gradient_Scattered); scattered {
		shape.points = slice.clone(shape.points, allocator)
	}
	return copied
}

// Color for making triangles which will be rendered by render_painted_triangles.
@(private)
paint_vertex_color :: proc(paint: Paint) -> Color {
	color, ok := paint.(Color)
	return color_opacity(color if ok else WHITE, current_window().alpha)
}

@(private)
render_painted_triangles :: proc(triangles: Triangles, paint: Paint) {
	render_triangles(triangles, paint_texture(triangles, paint))
}

@(private)
paint_texture :: proc(triangles: Triangles, paint: Paint) -> Maybe(Texture) {
	g, ok := paint.(^Gradient)
	if !ok do return nil
	if texture, texture_ok := gradient_apply(g, triangles, triangles.bounds); texture_ok do return texture
	triangles_color(triangles, paint_color(paint))
	return nil
}

@(private = "file")
gradient_map :: proc(m: Gradient_Mapping, pos: Point_Physical) -> [2]f32 {
	d := pos - m.origin
	return m.offset + {d.x * m.x_axis.x + d.y * m.x_axis.y, d.x * m.y_axis.x + d.y * m.y_axis.y}
}

// Everything has the first color when the gradient has no size. Focus is known only for Gradient_Radial.
@(private = "file")
gradient_mapping :: proc(g: ^Gradient, bounds: Rect_Physical) -> (m: Gradient_Mapping, focus: [2]f32) {
	r := g.anchor.? or_else bounds
	switch shape in g.shape {
	case Gradient_Linear:
		// 0 to 1 from the first to the last corner in the direction.
		sin, cos := math.sincos(shape.angle)
		direction := Point_Physical{-sin, cos}
		length := abs(direction.x) * r.w + abs(direction.y) * r.h
		if length <= 0 do return
		m = {
			origin = rect_center(r),
			x_axis = direction / length,
			offset = {0.5, 0},
		}
	case Gradient_Radial:
		// The ellipse is a circle with radius 1.
		center := shape.center.? or_else {0.5, 0.5}
		m.origin = rect_top_left(r) + Point_Physical(center) * {r.w, r.h}
		closer := [2]f32{min(center.x, 1 - center.x) * r.w, min(center.y, 1 - center.y) * r.h}
		farther := [2]f32{max(center.x, 1 - center.x) * r.w, max(center.y, 1 - center.y) * r.h}
		radius: [2]f32
		switch shape.size {
		case .Farthest_Corner:
			radius = math.hypot(farther.x, farther.y) if shape.circle else farther * math.SQRT_TWO
		case .Closest_Corner:
			radius = math.hypot(closer.x, closer.y) if shape.circle else closer * math.SQRT_TWO
		case .Farthest_Side:
			radius = max(farther.x, farther.y) if shape.circle else farther
		case .Closest_Side:
			radius = min(closer.x, closer.y) if shape.circle else closer
		}
		if radius.x <= 0 || radius.y <= 0 do return
		sin, cos := math.sincos(shape.rotation)
		m.x_axis = Point_Physical{cos, sin} / radius.x
		m.y_axis = Point_Physical{-sin, cos} / radius.y
		if f, ok := shape.focus.?; ok {
			focus = gradient_map(m, rect_top_left(r) + Point_Physical(f) * {r.w, r.h})
		}
	case Gradient_Scattered:
		m.origin = rect_top_left(r)
		if r.w > 0 do m.x_axis.x = 1 / r.w
		if r.h > 0 do m.y_axis.y = 1 / r.h
	}
	return
}

@(private = "file")
gradient_color_mapped :: proc(g: ^Gradient, at: [2]f32, focus: [2]f32) -> Color {
	offset: f32
	switch shape in g.shape {
	case Gradient_Linear:
		offset = at.x
	case Gradient_Radial:
		if focus == {} {
			offset = math.hypot(at.x, at.y)
			break
		}
		// The line from focus through the position ends on the circle. Offset is the part of this line before
		// the position. The end is focus + d * scale.
		d := at - focus
		a := d.x * d.x + d.y * d.y
		if a == 0 do break
		b := 2 * (focus.x * d.x + focus.y * d.y)
		c := focus.x * focus.x + focus.y * focus.y - 1
		discriminant := b * b - 4 * a * c
		offset = 1
		if discriminant >= 0 {
			scale := (-b + math.sqrt(discriminant)) / (2 * a)
			if scale > 0 do offset = 1 / scale
		}
	case Gradient_Scattered:
		sum: [4]f32
		weights: f32
		for p in shape.points {
			d := at - p.pos
			distance_squared := d.x * d.x + d.y * d.y
			if distance_squared == 0 do return p.color
			weight := 1 / distance_squared
			weights += weight
			sum += weight * [4]f32{f32(p.color.r), f32(p.color.g), f32(p.color.b), f32(p.color.a)}
		}
		if weights == 0 do return TRANSPARENT
		mixed := sum / weights
		return {u8(mixed.r), u8(mixed.g), u8(mixed.b), u8(mixed.a)}
	}

	if len(g.stops) == 0 do return TRANSPARENT
	previous := g.stops[0]
	if offset <= previous.offset do return previous.color
	for stop in g.stops[1:] {
		if offset <= stop.offset {
			return color_lerp(previous.color, stop.color, (offset - previous.offset) / (stop.offset - previous.offset))
		}
		previous = stop
	}
	return previous.color
}
