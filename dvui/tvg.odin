package dvui

// Based on src/tvg_meshes.zig and src/tinyvg/parsing.zig from https://github.com/nat3Github/zig-lib-svg2tvg
//
// Copyright 2025 nat3 <https://github.com/nat3Github>
//
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
// documentation files (the “Software”), to deal in the Software without restriction, including without limitation
// the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to
// permit persons to whom the Software is furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all copies or substantial portions of the
// Software.
//
// THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE
// WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
// COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
// OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

import "base:runtime"
import "core:math"

// Triangles of an icon with any size. They are white, so they can be rendered with different colors.
@(private)
Tvg_Mesh :: struct {
	vertices: [dynamic]Vertex,
	indices:  [dynamic]Vertex_Index,
	parts:    [dynamic]Tvg_Part, // In the order of rendering.
	bounds:   Rect_Physical,
}

@(private)
Tvg_Part :: struct {
	is_stroke:               bool,
	// Vertices and indices between these numbers and the same numbers in the previous part.
	vertex_end, indices_end: int,
	color:                   Tvg_Color,
}

@(private)
Tvg_Color :: union {
	Color,
	Tvg_Gradient,
}

@(private)
Tvg_Gradient :: struct {
	is_radial: bool,
	from, to:  Point_Physical, // Radial gradients go from their center to any point of their edge.
	colors:    [2]Color,
}

// After a failure it returns zeros, so it is enough to check the failure sometimes.
@(private = "file")
Reader :: struct {
	data:            []byte, // Which was not read yet.
	failed:          bool,
	unit_bytes:      int, // Size of numbers in the file.
	unit:            f32, // Value of the lowest bit in these numbers. In units of the image and later in pixels.
	pixels_per_unit: f32,
}

// Size of the image in the TinyVG format. Only its ratio is important, because the image can be drawn with any size.
@(require_results)
tvg_size :: proc(tvg: []byte) -> (size: Size, ok: bool) #optional_ok {
	r := Reader {
		data = tvg,
	}
	size, _ = read_header(&r)
	return size, !r.failed
}

// Makes triangles for the image in the TinyVG format with the given height in pixels. When stroke_width is not nil, it
// replaces widths of all lines and its unit is the unit of tvg_size.
//
// The input can be any data, even maliciously prepared. When the error is not empty, the mesh is not complete, but it
// must still be destroyed.
@(private)
@(require_results)
tvg_mesh_make :: proc(
	tvg: []byte,
	height: f32,
	stroke_width: Maybe(f32),
	allocator: runtime.Allocator,
) -> (
	mesh: Tvg_Mesh,
	error: string,
) {
	TOLERANCE :: 0.125
	MAX_STROKE_WIDTH :: 1 << 15
	DAMAGED :: "the file is damaged"
	TOO_COMPLEX :: "the image is too complex or too large"

	r := Reader {
		data = tvg,
	}
	size, color_encoding := read_header(&r)
	if r.failed do return {}, "it is not in the TinyVG format version 1"
	if color_encoding == .Custom do return {}, "the file has unknown colors"
	scale := height / size.h
	r.unit *= scale
	r.pixels_per_unit = scale

	runtime.DEFAULT_TEMP_ALLOCATOR_TEMP_GUARD(ignore = allocator == context.temp_allocator)
	colors := make([dynamic]Color, context.temp_allocator)
	color_count := read_varuint(&r)
	for _ in 0 ..< color_count {
		color: Color
		#partial switch color_encoding {
		case .RGBA_8888:
			for &c in color do c = u8(read_int(&r, 1))
		case .RGB_565:
			rgb := read_int(&r, 2)
			color.r = u8(math.round(f32(rgb & 31) / 31 * 255))
			color.g = u8(math.round(f32(rgb >> 5 & 63) / 63 * 255))
			color.b = u8(math.round(f32(rgb >> 11 & 31) / 31 * 255))
			color.a = 255
		case .RGBA_F32:
			for &c in color {
				value := transmute(f32)read_int(&r, 4)
				// Also ignores values which are not a number.
				c = u8(math.round(min(value, 1) * 255)) if value > 0 else 0
			}
		}
		if r.failed do return {}, DAMAGED
		append(&colors, color)
	}

	mesh = {
		vertices = make([dynamic]Vertex, allocator),
		indices  = make([dynamic]Vertex_Index, allocator),
		parts    = make([dynamic]Tvg_Part, allocator),
	}
	work := PATH_MAX_WORK
	for {
		runtime.DEFAULT_TEMP_ALLOCATOR_TEMP_GUARD()
		command := read_int(&r, 1)
		style := command >> 6
		command &= 63
		if command == 0 && !r.failed do break

		// Commands 1 to 3 are fills, 4 to 7 are strokes and 8 to 10 are both.
		has_fill := command <= 3 || command >= 8
		has_stroke := command >= 4
		count: int
		stroke_style: u32
		if command >= 8 {
			count_and_style := read_int(&r, 1)
			count = int(count_and_style & 63) + 1
			stroke_style = count_and_style >> 6
		} else {
			count = int(read_varuint(&r)) + 1
			stroke_style = style
		}
		fill_color, stroke_color: Tvg_Color
		if has_fill do fill_color = read_color(&r, style, colors[:])
		if has_stroke do stroke_color = read_color(&r, stroke_style, colors[:])
		width: f32
		if has_stroke do width = read_unit(&r)
		if stroke_width != nil do width = stroke_width.? * scale

		paths := make([dynamic]Path, context.temp_allocator)
		add_path :: proc(paths: ^[dynamic]Path, start: Point_Physical) -> ^Path {
			segments := make([dynamic]Path_Segment, context.temp_allocator)
			append(paths, Path{start, segments})
			return &paths[len(paths) - 1]
		}
		closed := true
		rule := Path_Fill_Rule.Even_Odd
		switch command {
		case 1, 5, 6, 8:
			// Polygon or lines between points.
			closed = command != 6
			path := add_path(&paths, read_point(&r))
			for _ in 1 ..< count {
				if r.failed do break
				path_add_point(path, read_point(&r))
			}
		case 2, 9:
			rule = .Nonzero
			for _ in 0 ..< count {
				p := read_point(&r)
				size := read_point(&r)
				if !(size.x > 0 && size.y > 0) do r.failed = true
				if r.failed do break
				path := add_path(&paths, p)
				path_add_point(path, {p.x + size.x, p.y})
				path_add_point(path, p + size)
				path_add_point(path, {p.x, p.y + size.y})
			}
		case 3, 7, 10:
			lengths := make([dynamic]u32, context.temp_allocator)
			for _ in 0 ..< count {
				append(&lengths, read_varuint(&r))
				if r.failed do break
			}
			closed_count: int
			for length in lengths {
				path := add_path(&paths, read_point(&r))
				is_closed := read_path(&r, path, int(length) + 1)
				if r.failed do break
				if is_closed do closed_count += 1
			}
			// When only some paths are closed, their ends look the same thanks to round caps.
			closed = closed_count == len(paths)
		case 4:
			closed = false
			for _ in 0 ..< count {
				path := add_path(&paths, read_point(&r))
				path_add_point(path, read_point(&r))
				if r.failed do break
			}
		case:
			r.failed = true
		}
		if r.failed do return mesh, DAMAGED

		add_part :: proc(mesh: ^Tvg_Mesh, triangles: Triangles, color: Tvg_Color, is_stroke: bool) {
			if len(triangles.indices) == 0 do return
			first := Vertex_Index(len(mesh.vertices))
			append(&mesh.vertices, ..triangles.vertices)
			for index in triangles.indices do append(&mesh.indices, first + index)
			append(&mesh.parts, Tvg_Part{is_stroke, len(mesh.vertices), len(mesh.indices), color})
		}
		if has_fill {
			triangles, ok := fill_triangles(paths[:], WHITE, rule, 1, TOLERANCE, &work, context.temp_allocator)
			if !ok do return mesh, TOO_COMPLEX
			add_part(&mesh, triangles, fill_color, false)
		}
		if has_stroke && width > 0 {
			if width > MAX_STROKE_WIDTH do return mesh, TOO_COMPLEX
			triangles := stroke_triangles(
				paths[:],
				WHITE,
				width,
				closed,
				.Round,
				.Round,
				1,
				true,
				TOLERANCE,
				&work,
				context.temp_allocator,
			)
			add_part(&mesh, triangles, stroke_color, true)
		}
		if work <= 0 do return mesh, TOO_COMPLEX
	}
	mesh.bounds = triangles_make(mesh.vertices[:], mesh.indices[:]).bounds
	return mesh, ""
}

@(private)
tvg_mesh_destroy :: proc(mesh: ^Tvg_Mesh) {
	delete(mesh.vertices)
	delete(mesh.indices)
	delete(mesh.parts)
}

// Makes a gradient with the same colors. Stops must exist as long as the gradient.
@(private)
tvg_gradient_convert :: proc(g: Tvg_Gradient, stops: ^[2]Gradient_Stop) -> (result: Gradient) {
	stops^ = {{g.colors[0], 0}, {g.colors[1], 1}}
	result.stops = stops[:]
	d := g.to - g.from
	if g.is_radial {
		radius := math.sqrt(d.x * d.x + d.y * d.y)
		result.shape = Gradient_Radial {
			size   = .Closest_Side,
			circle = true,
		}
		result.anchor = Rect_Physical{g.from.x - radius, g.from.y - radius, 2 * radius, 2 * radius}
	} else {
		result.shape = Gradient_Linear{math.atan2(-d.x, d.y)}
		result.anchor = Rect_Physical{min(g.from.x, g.to.x), min(g.from.y, g.to.y), abs(d.x), abs(d.y)}
	}
	return
}

@(private = "file")
Color_Encoding :: enum {
	RGBA_8888,
	RGB_565,
	RGBA_F32,
	Custom,
}

@(private = "file")
read_header :: proc(r: ^Reader) -> (size: Size, color_encoding: Color_Encoding) {
	VERSION :: 1
	if read_int(r, 1) != 'r' || read_int(r, 1) != 'V' || read_int(r, 1) != VERSION do r.failed = true
	flags := read_int(r, 1)
	r.unit = 1 / f32(int(1) << (flags & 15))
	color_encoding = Color_Encoding(flags >> 4 & 3)
	switch flags >> 6 {
	case 0:
		r.unit_bytes = 2
	case 1:
		r.unit_bytes = 1
	case 2:
		r.unit_bytes = 4
	case:
		r.failed = true
	}
	width, height := read_int(r, r.unit_bytes), read_int(r, r.unit_bytes)
	if r.failed do return
	// Zero means one more than the largest number.
	largest := f32(int(1) << (uint(r.unit_bytes) * 8))
	size.w = f32(width) if width != 0 else largest
	size.h = f32(height) if height != 0 else largest
	return
}

// Returns whether the path is closed.
@(private = "file")
read_path :: proc(r: ^Reader, path: ^Path, count: int) -> (closed: bool) {
	start := path.start.?
	current := start
	for _ in 0 ..< count {
		tag := read_int(r, 1)
		// Different width of each part of a path is not supported.
		if tag & 16 != 0 do read_unit(r)
		segment: Path_Segment
		closed = false
		switch tag & 7 {
		case 0:
			current = read_point(r)
			segment = Path_Line{current}
		case 1:
			current.x = read_coordinate(r)
			segment = Path_Line{current}
		case 2:
			current.y = read_coordinate(r)
			segment = Path_Line{current}
		case 3:
			control_0, control_1 := read_point(r), read_point(r)
			current = read_point(r)
			segment = Path_Cubic{control_0, control_1, current}
		case 4, 5:
			flags := read_int(r, 1)
			radius: [2]f32
			rotation: f32
			radius.x = read_coordinate(r)
			radius.y = radius.x
			if tag & 7 == 5 {
				radius.y = read_coordinate(r)
				rotation = math.to_radians(read_unit(r) / r.pixels_per_unit)
			}
			current = read_point(r)
			segment = Path_Elliptical_Arc{radius, rotation, flags & 1 != 0, flags & 2 == 0, current}
		case 6:
			current = start
			segment = Path_Line{current}
			closed = true
		case 7:
			control := read_point(r)
			current = read_point(r)
			segment = Path_Quadratic{control, current}
		}
		if r.failed do return
		append(&path.segments, segment)
	}
	return
}

@(private = "file")
read_color :: proc(r: ^Reader, style: u32, colors: []Color) -> Tvg_Color {
	read_color_index :: proc(r: ^Reader, colors: []Color) -> Color {
		index := int(read_varuint(r))
		if index < len(colors) do return colors[index]
		r.failed = true
		return {}
	}
	switch style {
	case 0:
		return read_color_index(r, colors)
	case 1, 2:
		// Points of gradients can be far from the image.
		from := Point_Physical{read_unit(r), 0}
		from.y = read_unit(r)
		to := Point_Physical{read_unit(r), 0}
		to.y = read_unit(r)
		color_0, color_1 := read_color_index(r, colors), read_color_index(r, colors)
		return Tvg_Gradient{style == 2, from, to, {color_0, color_1}}
	}
	r.failed = true
	return nil
}

@(private = "file")
read_point :: proc(r: ^Reader) -> Point_Physical {
	x := read_coordinate(r)
	return {x, read_coordinate(r)}
}

// Fails when the number is too large, because it could need a lot of memory.
@(private = "file")
read_coordinate :: proc(r: ^Reader) -> f32 {
	MAX_COORDINATE :: 1 << 15
	value := read_unit(r)
	if !(abs(value) <= MAX_COORDINATE) {
		r.failed = true
		return 0
	}
	return value
}

@(private = "file")
read_unit :: proc(r: ^Reader) -> f32 {
	value := read_int(r, r.unit_bytes)
	switch r.unit_bytes {
	case 1:
		return f32(i8(value)) * r.unit
	case 2:
		return f32(i16(value)) * r.unit
	}
	return f32(i32(value)) * r.unit
}

@(private = "file")
read_varuint :: proc(r: ^Reader) -> (value: u32) {
	for shift := uint(0); shift < 35; shift += 7 {
		b := read_int(r, 1)
		// The last byte has space only for 4 bits.
		if shift == 28 && b >= 16 do break
		value |= (b & 127) << shift
		if b < 128 do return
	}
	r.failed = true
	return 0
}

// Little endian.
@(private = "file")
read_int :: proc(r: ^Reader, bytes: int) -> (value: u32) {
	if r.failed || len(r.data) < bytes {
		r.failed = true
		return 0
	}
	for i in 0 ..< bytes do value |= u32(r.data[i]) << (uint(i) * 8)
	r.data = r.data[bytes:]
	return
}
