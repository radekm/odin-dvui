package dvui

import "core:fmt"
import "core:math"
import "core:math/linalg"

// Red, green, blue and alpha. Color components are not multiplied by alpha.
Color :: distinct [4]u8

// Color with components multiplied by alpha. Rendering uses it.
Color_PMA :: distinct Color

// Basic web colors: https://en.wikipedia.org/wiki/Web_colors#Basic_colors
WHITE :: Color{0xff, 0xff, 0xff, 0xff}
SILVER :: Color{0xc0, 0xc0, 0xc0, 0xff}
GRAY :: Color{0x80, 0x80, 0x80, 0xff}
BLACK :: Color{0x00, 0x00, 0x00, 0xff}
RED :: Color{0xff, 0x00, 0x00, 0xff}
MAROON :: Color{0x80, 0x00, 0x00, 0xff}
YELLOW :: Color{0xff, 0xff, 0x00, 0xff}
OLIVE :: Color{0x80, 0x80, 0x00, 0xff}
LIME :: Color{0x00, 0xff, 0x00, 0xff}
GREEN :: Color{0x00, 0x80, 0x00, 0xff}
AQUA :: Color{0x00, 0xff, 0xff, 0xff}
TEAL :: Color{0x00, 0x80, 0x80, 0xff}
BLUE :: Color{0x00, 0x00, 0xff, 0xff}
NAVY :: Color{0x00, 0x00, 0x80, 0xff}
FUCHSIA :: Color{0xff, 0x00, 0xff, 0xff}
PURPLE :: Color{0x80, 0x00, 0x80, 0xff}

CYAN :: AQUA
MAGENTA :: FUCHSIA
DARK_CYAN :: TEAL
DARK_MAGENTA :: PURPLE

TRANSPARENT :: Color{0, 0, 0, 0}

// https://en.wikipedia.org/wiki/HSL_and_HSV
HSV :: struct {
	h: f32, // 0 <= h < 360
	s: f32, // 0 to 1
	v: f32, // 0 to 1
	a: f32, // 0 to 1
}

// Colors with the same lightness look equally bright: https://www.hsluv.org/
HSLuv :: struct {
	h: f32, // 0 to 360
	s: f32, // 0 to 100
	l: f32, // 0 to 100
	a: f32, // 0 to 100
}

// Multiplies alpha by mult. Does nothing when mult is greater than 1.
@(require_results)
color_opacity :: proc(c: Color, mult: f32) -> Color {
	if mult > 1 do return c
	return {c.r, c.g, c.b, u8(clamp(f32(c.a) * mult, 0, 255))}
}

// Changes HSLuv lightness by delta, which is between -100 and 100.
@(require_results)
color_lighten :: proc(c: Color, delta: f32) -> Color {
	hsluv := color_to_hsluv(c)
	hsluv.l = clamp(hsluv.l + delta, 0, 100)
	return hsluv_to_color(hsluv)
}

@(require_results)
color_lerp :: proc(a, b: Color, t: f32) -> Color {
	if t <= 0 do return a
	if t >= 1 do return b
	from := linalg.array_cast(a, f32) / 255
	to := linalg.array_cast(b, f32) / 255
	return Color(linalg.array_cast((from + (to - from) * t) * 255.99, u8))
}

@(require_results)
color_average :: proc(a, b: Color) -> Color {
	return Color(linalg.array_cast((linalg.array_cast(a, u16) + linalg.array_cast(b, u16)) / 2, u8))
}

@(require_results)
color_to_hsv :: proc(c: Color) -> HSV {
	f := linalg.array_cast(c, f32) / 255
	v := max(f.r, f.g, f.b)
	delta := v - min(f.r, f.g, f.b)

	h: f32
	switch {
	case delta == 0:
		h = 0
	case v == f.r:
		h = (f.g - f.b) / delta
		if h < 0 do h += 6
	case v == f.g:
		h = (f.b - f.r) / delta + 2
	case:
		h = (f.r - f.g) / delta + 4
	}
	return {h * 60, 0 if v == 0 else delta / v, v, f.a}
}

// Returns MAGENTA when the hue is out of range.
@(require_results)
hsv_to_color :: proc(hsv: HSV) -> Color {
	if !(hsv.h >= 0 && hsv.h < 360) do return MAGENTA

	c := hsv.v * hsv.s
	x := c * (1 - abs(math.mod(hsv.h / 60, 2) - 1))
	m := hsv.v - c

	rgb: [3]f32
	switch int(hsv.h / 60) {
	case 0:
		rgb = {c, x, 0}
	case 1:
		rgb = {x, c, 0}
	case 2:
		rgb = {0, c, x}
	case 3:
		rgb = {0, x, c}
	case 4:
		rgb = {x, 0, c}
	case:
		rgb = {c, 0, x}
	}
	rgb = (rgb + m) * 255
	return {u8(math.round(rgb.r)), u8(math.round(rgb.g)), u8(math.round(rgb.b)), u8(math.round(hsv.a * 255))}
}

@(require_results)
color_to_hsluv :: proc(c: Color) -> HSLuv {
	f := linalg.array_cast(c, f32) / 255
	hsl := rgb_to_hsluv(f.rgb)
	return {hsl[0], hsl[1], hsl[2], f.a * 100}
}

@(require_results)
hsluv_to_color :: proc(hsluv: HSLuv) -> Color {
	rgb := linalg.array_cast(hsluv_to_rgb({hsluv.h, hsluv.s, hsluv.l}) * 255.99, u8)
	return {rgb.r, rgb.g, rgb.b, u8(hsluv.a / 100 * 255.99)}
}

@(require_results)
color_to_pma :: proc(c: Color) -> Color_PMA {
	a := u16(c.a)
	return {u8(u16(c.r) * a / 255), u8(u16(c.g) * a / 255), u8(u16(c.b) * a / 255), c.a}
}

@(require_results)
color_from_pma :: proc(c: Color_PMA) -> Color {
	if c.a == 0 do return Color(c)
	a := u16(c.a)
	return {
		u8(min(255, u16(c.r) * 255 / a)),
		u8(min(255, u16(c.g) * 255 / a)),
		u8(min(255, u16(c.b) * 255 / a)),
		c.a,
	}
}

@(require_results)
color_pma_multiply :: proc(a, b: Color_PMA) -> Color_PMA {
	product := linalg.array_cast(a, u16) * linalg.array_cast(b, u16) / 255
	return Color_PMA(linalg.array_cast(product, u8))
}

// Converts pixels in place and returns the same memory.
colors_to_pma :: proc(pixels: []Color) -> []Color_PMA {
	result := transmute([]Color_PMA)pixels
	for c, i in pixels do result[i] = color_to_pma(c)
	return result
}

// Converts pixels in place and returns the same memory.
colors_from_pma :: proc(pixels: []Color_PMA) -> []Color {
	result := transmute([]Color)pixels
	for c, i in pixels do result[i] = color_from_pma(c)
	return result
}

// Returns "#rrggbb". Alpha is ignored.
@(require_results)
color_to_hex :: proc(c: Color, allocator := context.temp_allocator) -> string {
	return fmt.aprintf("#%02x%02x%02x", c.r, c.g, c.b, allocator = allocator)
}

// Accepts RGB, RGBA, RRGGBB and RRGGBBAA, optionally with # at the beginning. Returns MAGENTA when s is invalid.
// A single digit is repeated as in CSS, so "f80" is the same as "ff8800".
@(require_results)
color_from_hex :: proc(s: string) -> (color: Color, ok: bool) #optional_ok {
	hex := s[1:] if len(s) > 0 && s[0] == '#' else s
	digits_per_component: int
	switch len(hex) {
	case 3, 4:
		digits_per_component = 1
	case 6, 8:
		digits_per_component = 2
	case:
		return MAGENTA, false
	}

	color.a = 0xff
	for i in 0 ..< len(hex) {
		digit: u8
		switch hex[i] {
		case '0' ..= '9':
			digit = hex[i] - '0'
		case 'a' ..= 'f':
			digit = hex[i] - 'a' + 10
		case 'A' ..= 'F':
			digit = hex[i] - 'A' + 10
		case:
			return MAGENTA, false
		}
		if digits_per_component == 1 {
			color[i] = digit * 0x11
		} else if i % 2 == 0 {
			color[i / 2] = digit << 4
		} else {
			color[i / 2] |= digit
		}
	}
	return color, true
}
