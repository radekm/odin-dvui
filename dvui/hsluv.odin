// HSLuv-C: Human-friendly HSL
// <https://github.com/hsluv/hsluv-c>
// <https://www.hsluv.org/>
//
// Copyright (c) 2015 Alexei Boronine (original idea, JavaScript implementation)
// Copyright (c) 2015 Roger Tallada (Obj-C implementation)
// Copyright (c) 2017 Martin Mitáš (C implementation, based on Obj-C implementation)
// Copyright (c) 2024 David Vanderson (Zig implementation, based on C implementation)
// Copyright (c) 2026 Radek Micek (Odin implementation, based on Zig implementation)
//
// Permission is hereby granted, free of charge, to any person obtaining a
// copy of this software and associated documentation files (the "Software"),
// to deal in the Software without restriction, including without limitation
// the rights to use, copy, modify, merge, publish, distribute, sublicense,
// and/or sell copies of the Software, and to permit persons to whom the
// Software is furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
// OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
// FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
// IN THE SOFTWARE.

package dvui

import "core:math"
import "core:math/linalg"

@(private = "file")
XYZ_TO_RGB :: matrix[3, 3]f32{
	3.24096994190452134377, -1.53738317757009345794, -0.49861076029300328366,
	-0.96924363628087982613, 1.87596750150772066772, 0.04155505740717561247,
	0.05563007969699360846, -0.20397695888897656435, 1.05697151424287856072,
}

@(private = "file")
RGB_TO_XYZ :: matrix[3, 3]f32{
	0.41239079926595948129, 0.35758433938387796373, 0.18048078840183428751,
	0.21263900587151035754, 0.71516867876775592746, 0.07219231536073371500,
	0.01933081871559185069, 0.11919477979462598791, 0.95053215224966058086,
}

@(private = "file")
REF_U :: 0.19783000664283680764
@(private = "file")
REF_V :: 0.46831999493879100370

@(private = "file")
KAPPA :: 903.29629629629629629630
@(private = "file")
EPSILON :: 0.00885645167903563082

// Largest chroma representable in RGB for the given lightness and hue.
@(private = "file")
max_chroma_for_lh :: proc(l, h: f32) -> f32 {
	tl := l + 16
	sub1 := tl * tl * tl / 1560896
	sub2 := sub1 if sub1 > EPSILON else l / KAPPA
	sin, cos := math.sincos(math.to_radians(h))
	m := XYZ_TO_RGB

	min_len := max(f32)
	for channel in 0 ..< 3 {
		m1, m2, m3 := m[channel, 0], m[channel, 1], m[channel, 2]
		for t in ([2]f32{0, 1}) {
			top1 := (284517 * m1 - 94839 * m3) * sub2
			top2 := (838422 * m3 + 769860 * m2 + 731718 * m1) * l * sub2 - 769860 * t * l
			bottom := (632260 * m3 - 126452 * m2) * sub2 + 126452 * t

			// Length of the ray from the origin to the line which bounds the RGB gamut.
			length := (top2 / bottom) / (sin - top1 / bottom * cos)
			if length >= 0 do min_len = min(min_len, length)
		}
	}
	return min_len
}

// Takes and returns components between 0 and 1.
@(private, require_results)
rgb_to_hsluv :: proc(rgb: [3]f32) -> (hsl: [3]f32) {
	linear: [3]f32
	for c, i in rgb do linear[i] = math.pow((c + 0.055) / 1.055, 2.4) if c > 0.04045 else c / 12.92
	xyz := RGB_TO_XYZ * linear

	l := xyz.y * KAPPA if xyz.y <= EPSILON else 116 * math.cbrt(xyz.y) - 16
	if l < 0.00001 do return {}

	// CIELUV: https://en.wikipedia.org/wiki/CIELUV
	divisor := xyz.x + 15 * xyz.y + 3 * xyz.z
	u := 13 * l * (4 * xyz.x / divisor - REF_U)
	v := 13 * l * (9 * xyz.y / divisor - REF_V)

	// Grays have no hue.
	chroma := math.sqrt(u * u + v * v)
	h: f32
	if chroma >= 0.0001 {
		h = math.to_degrees(math.atan2(v, u))
		if h < 0 do h += 360
	}

	s := 0 if l > 99.9999 else chroma / max_chroma_for_lh(l, h) * 100
	return {clamp(h, 0, 360), clamp(s, 0, 100), clamp(l, 0, 100)}
}

@(private, require_results)
hsluv_to_rgb :: proc(hsl: [3]f32) -> (rgb: [3]f32) {
	h, s, l := hsl[0], hsl[1], hsl[2]
	if l <= 0.00001 do return {}

	chroma := 0 if l > 99.9999 else max_chroma_for_lh(l, h) / 100 * s
	sin, cos := math.sincos(math.to_radians(h))
	var_u := cos * chroma / (13 * l) + REF_U
	var_v := sin * chroma / (13 * l) + REF_V

	y := l / KAPPA if l <= 8 else math.pow((l + 16) / 116, 3)
	x := 9 * y * var_u / (4 * var_v)
	z := (9 * y - 15 * var_v * y - var_v * x) / (3 * var_v)

	linear := XYZ_TO_RGB * [3]f32{x, y, z}
	for c, i in linear do rgb[i] = 12.92 * c if c <= 0.0031308 else 1.055 * math.pow(c, 1.0 / 2.4) - 0.055
	return linalg.clamp(rgb, 0, 1)
}
