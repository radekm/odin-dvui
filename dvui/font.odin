package dvui

import "base:runtime"
import "core:log"
import "core:math"
import "core:strings"
import "core:unicode/utf8"
import fc "font_cache"
import ot "opentype"

FONT_FAMILY_DEFAULT :: "Roboto"
FONT_FAMILY_MONO :: "Roboto Mono"
FONT_SIZE_DEFAULT :: 10
// Number of spaces.
TAB_WIDTH :: 4

Font_Weight :: enum {
	Normal,
	Bold,
}

Font_Style :: enum {
	Normal,
	Italic,
}

// How to draw text. Use font_make because the zero value has zero size.
Font :: struct {
	family:             string, // See font_add.
	// Height of the letter M in logical units. The real height is rounded down to whole pixels.
	size:               f32,
	weight:             Font_Weight,
	style:              Font_Style,
	line_height_factor: f32,
	// The following sizes are relative to size.
	letter_spacing:     f32,
	// Thickness of the line. It is always at least one logical unit. Zero means no line.
	underline:          f32,
	strike:             f32,
}

@(require_results)
font_make :: proc(
	family := FONT_FAMILY_DEFAULT,
	size: f32 = FONT_SIZE_DEFAULT,
	weight := Font_Weight.Normal,
	style := Font_Style.Normal,
	line_height_factor: f32 = 1.2,
	letter_spacing: f32 = 0,
	underline: f32 = 0,
	strike: f32 = 0,
) -> Font {
	return {family, size, weight, style, line_height_factor, letter_spacing, underline, strike}
}

// Fonts of one window.
Fonts :: struct {
	sources:   [dynamic]Font_Source,
	next_id:   u32,
	cache:     fc.Cache, // Glyphs of all fonts share one atlas.
	atlas:     Texture, // Copy of the atlas from cache. Handle is nil until it is needed.
	// Increased by each rendered text. The cache keeps glyphs of the current text when it runs out of space.
	time:      f64,
	// From the beginning of the previous frame. Older sizes of glyphs were not used in it.
	old_time:  f64,
	allocator: runtime.Allocator,
}

Font_Source :: struct {
	family:          string,
	weight:          Font_Weight,
	style:           Font_Style,
	substitute:      bool, // Added automatically in place of a font which was not found.
	font:            fc.Font,
	// Distances from the baseline relative to the height of the letter M. Descent is usually negative.
	ascent, descent: f32,
}

// Makes a font available under the given family. Can be called also outside of a frame.
//
// Data is the content of a TTF or OTF file. It is not copied, so it must exist until window_destroy.
// When the font already exists, it is replaced.
font_add :: proc(
	w: ^Window,
	family: string,
	data: []u8,
	weight := Font_Weight.Normal,
	style := Font_Style.Normal,
) -> bool {
	fonts := &w.fonts
	source := Font_Source {
		weight = weight,
		style  = style,
	}
	if err := fc.init_font(&source.font, data, 0, fonts.next_id, true, fonts.allocator); err != .None {
		log.errorf("Cannot load font %v %v %v: %v", family, weight, style, err)
		return false
	}
	ot_font := &source.font.ot_font
	box := ot.get_glyph_box(ot_font^, ot.find_glyph_index(ot_font^, 'M'))
	m_height := box.y1 - box.y0
	if m_height <= 0 {
		log.errorf("Cannot load font %v %v %v: It does not have the letter M", family, weight, style)
		fc.destroy_font(&source.font)
		return false
	}
	source.family = strings.clone(family, fonts.allocator)
	source.ascent = f32(ot_font.ascent) / f32(m_height)
	source.descent = f32(ot_font.descent) / f32(m_height)
	fonts.next_id += 1

	// The cache measures sizes as ascent - descent and positions from the top of the line.
	// These values change it to the height of M and positions from the baseline.
	ot_font.ascent, ot_font.descent = m_height, 0
	source.font.ascent = 0

	// The new font can be better than substitutes selected earlier.
	#reverse for &old, i in fonts.sources {
		if old.substitute || (old.family == source.family && old.weight == weight && old.style == style) {
			// Substitutes can share the ID with a font which stays, then its glyphs are only made again.
			fc.remove_font_glyphs(&fonts.cache, old.font.id)
			font_source_destroy(&old, fonts.allocator)
			unordered_remove(&fonts.sources, i)
		}
	}
	append(&fonts.sources, source)
	return true
}

@(private)
fonts_init :: proc(w: ^Window, allocator: runtime.Allocator) {
	w.fonts.allocator = allocator
	w.fonts.sources = make([dynamic]Font_Source, allocator)
	fc.init_cache(&w.fonts.cache, allocator)

	font_add(w, FONT_FAMILY_DEFAULT, #load("fonts/Roboto-Regular.ttf"))
	font_add(w, FONT_FAMILY_DEFAULT, #load("fonts/Roboto-Bold.ttf"), .Bold)
	font_add(w, FONT_FAMILY_DEFAULT, #load("fonts/Roboto-Italic.ttf"), .Normal, .Italic)
	font_add(w, FONT_FAMILY_DEFAULT, #load("fonts/Roboto-BoldItalic.ttf"), .Bold, .Italic)
	font_add(w, FONT_FAMILY_MONO, #load("fonts/RobotoMono-Regular.ttf"))
	font_add(w, FONT_FAMILY_MONO, #load("fonts/RobotoMono-Bold.ttf"), .Bold)
	font_add(w, FONT_FAMILY_MONO, #load("fonts/RobotoMono-Italic.ttf"), .Normal, .Italic)
	font_add(w, FONT_FAMILY_MONO, #load("fonts/RobotoMono-BoldItalic.ttf"), .Bold, .Italic)
}

// Forgets sizes of glyphs which were not used in the previous frame and kerning when there are too many of them.
// The cache itself forgets only glyphs from the atlas.
@(private)
fonts_reset :: proc(fonts: ^Fonts) {
	MAX_GLYPHS :: 10_000
	if len(fonts.cache.glyphs) > MAX_GLYPHS {
		for key, glyph in fonts.cache.glyphs {
			if !glyph.in_atlas && glyph.last_used < fonts.old_time do delete_key(&fonts.cache.glyphs, key)
		}
	}
	MAX_KERNING_PAIRS :: 100_000
	for &source in fonts.sources do if len(source.font.kerning) > MAX_KERNING_PAIRS do clear(&source.font.kerning)
	fonts.time += 1
	fonts.old_time = fonts.time
}

@(private)
fonts_destroy :: proc(w: ^Window) {
	if w.fonts.atlas.handle != nil do w.backend.texture_destroy(w.backend.data, w.fonts.atlas)
	for &source in w.fonts.sources do font_source_destroy(&source, w.fonts.allocator)
	delete(w.fonts.sources)
	fc.destroy_cache(&w.fonts.cache)
}

@(private = "file")
font_source_destroy :: proc(source: ^Font_Source, allocator: runtime.Allocator) {
	fc.destroy_font(&source.font)
	delete(source.family, allocator)
}

// Font whose size is known in pixels. Must not be used after font_add.
@(private)
Sized_Font :: struct {
	font:     Font,
	source:   ^Font_Source,
	m_height: int,
	// The following distances are in pixels of the font. Multiply them by fraction to get pixels of the output.
	fraction: f32,
	ascent:   f32, // Rounded, so the baseline is sharp.
	height:   f32,
	// Position of the baseline in the line. It differs from ascent when the line is lower than the font.
	baseline: f32,
}

// Finds the font or its substitute. One logical unit is scale pixels.
@(private)
font_sized :: proc(w: ^Window, font: Font, scale: f32) -> (sized: Sized_Font) {
	fonts := &w.fonts
	source: ^Font_Source
	for &s in fonts.sources {
		if s.family == font.family && s.weight == font.weight && s.style == font.style {
			source = &s
			break
		}
	}

	if source == nil {
		same_family, same_weight, default: ^Font_Source
		for &s in fonts.sources {
			if s.substitute do continue
			if s.family == font.family {
				if same_family == nil do same_family = &s
				if s.weight == font.weight do same_weight = &s
			}
			if s.family == FONT_FAMILY_DEFAULT && s.weight == font.weight && s.style == font.style do default = &s
		}
		best := same_weight if same_weight != nil else same_family if same_family != nil else default

		substitute := best^
		substitute.family = strings.clone(font.family, fonts.allocator)
		substitute.weight = font.weight
		substitute.style = font.style
		substitute.substitute = true
		// Pairs with kerning belong to the original font.
		substitute.font.kerning = make(type_of(substitute.font.kerning), fonts.allocator)
		if font.weight == .Bold && best.weight != .Bold {
			substitute.font.embolden = 1.0 / 17
			substitute.font.id = fonts.next_id
			fonts.next_id += 1
		}
		log.warnf(
			"Font %v %v %v was not added, using %v %v %v",
			font.family,
			font.weight,
			font.style,
			best.family,
			best.weight,
			best.style,
		)
		append(&fonts.sources, substitute)
		source = &fonts.sources[len(fonts.sources) - 1]
	}

	size := font.size * scale
	m_height := int(clamp(size, 1, f32(max(u16))))
	sized = {
		font     = font,
		source   = source,
		m_height = m_height,
		fraction = 1 if w.snap_to_pixels else size / f32(m_height),
		ascent   = math.trunc(source.ascent * f32(m_height)),
		height   = (source.ascent - source.descent) * f32(m_height),
	}
	// Glyphs have whole pixels, so letters like y would make the text higher.
	if w.snap_to_pixels do sized.height = math.ceil(sized.height)
	sized.baseline = sized.ascent
	if font.line_height_factor < 1 do sized.baseline = math.round(sized.ascent * font.line_height_factor)
	return
}

@(private)
Glyph_Iterator :: struct {
	w:        ^Window,
	sized:    Sized_Font,
	text:     string,
	kerning:  bool,
	draw:     bool, // Glyphs must be in the atlas.

	// State. All fields can be zero at the beginning.
	index:    int, // Start of the next character in text.
	x:        f32,
	previous: Maybe(ot.Glyph_Index),
	no_room:  bool, // The iteration ended because the atlas is full.
}

// All distances are in pixels of the font from the start of the text on the baseline.
@(private)
Placed_Glyph :: struct {
	start, end: int, // Position in text.
	codepoint:  rune,
	x, next_x:  f32,
	box:        Rect_Physical, // Empty for glyphs which are not visible.
	atlas:      [2]int, // Where box starts in the atlas.
}

@(private)
glyph_iterate :: proc(it: ^Glyph_Iterator) -> (placed: Placed_Glyph, ok: bool) {
	if it.index >= len(it.text) do return
	snap := it.w.snap_to_pixels
	font := &it.sized.source.font
	cache := &it.w.fonts.cache

	// Invalid bytes become the replacement character. Ends of lines look like narrow spaces, so they can be selected.
	// Tabs have a fixed width.
	codepoint, width := utf8.decode_rune(it.text[it.index:])
	line_end := codepoint == '\n' || codepoint == '\r'
	drawn := ' ' if line_end || codepoint == '\t' else codepoint
	glyph: fc.Glyph
	if it.draw {
		in_atlas: bool
		glyph, in_atlas = fc.get_glyph(cache, font, drawn, it.sized.m_height, it.w.fonts.time)
		if !in_atlas {
			it.no_room = true
			return
		}
	} else {
		glyph = fc.get_glyph_metrics(cache, font, drawn, it.sized.m_height, it.w.fonts.time)^
	}

	if previous, has_previous := it.previous.?; has_previous && it.kerning {
		kern := fc.kern(font, previous, glyph.index, it.sized.m_height)
		it.x += math.round(kern) if snap else kern
	}
	advance := glyph.advance * 0.5 if line_end else glyph.advance
	advance += it.sized.font.letter_spacing * f32(it.sized.m_height)
	if snap do advance = math.round(advance)
	if codepoint == '\t' do advance *= TAB_WIDTH
	placed = {
		start     = it.index,
		end       = it.index + width,
		codepoint = codepoint,
		x         = it.x,
		next_x    = it.x + advance,
		box       = {it.x, 0, 0, 0},
	}
	if glyph.width > 0 {
		P :: fc.GLYPH_PADDING
		placed.box = {
			it.x + glyph.offset.x + P,
			glyph.offset.y + P,
			f32(glyph.width - 2 * P),
			f32(glyph.height - 2 * P),
		}
		placed.atlas = {glyph.x + P, glyph.y + P}
	}
	it.index = placed.end
	it.x = placed.next_x
	it.previous = glyph.index
	return placed, true
}

Text_End :: enum {
	Before, // The last character which fits completely.
	Nearest, // The character whose end is the nearest to max_width.
}

// Measures text up to the end of the line or max_width. Use font_text_size to measure more lines.
//
// - end is the index in text where measuring stopped. It is after the newline when the line ends with one.
// - ascent is the distance from the top of the line to the baseline.
// - Nil kerning means the setting from Window.
@(require_results)
font_text_size_line :: proc(
	font: Font,
	text: string,
	max_width: Maybe(f32) = nil,
	stop := Text_End.Before,
	kerning: Maybe(bool) = nil,
) -> (
	size: Size,
	end: int,
	ascent: f32,
) {
	w := current_window()
	scale := screen_rect_scale(w.current_parent, {}).s
	if font.size * scale <= 0 do return {}, len(text), 0

	sized := font_sized(w, font, scale)
	to_logical := sized.fraction / scale
	limit := max(f32)
	// Without the tolerance a text would not fit into its own size because of rounding.
	if width, ok := max_width.?; ok do limit = width / to_logical + 0.01

	top_left, bottom_right := [2]f32{}, [2]f32{0, sized.height}
	size = {0, sized.height}
	last := false
	it := Glyph_Iterator {
		w       = w,
		sized   = sized,
		text    = text,
		kerning = kerning.? or_else w.kerning,
	}
	for g in glyph_iterate(&it) {
		if g.codepoint == '\n' {
			end = g.end
			break
		}
		top := sized.ascent + g.box.y if g.box.h > 0 else 0
		top_left = {min(top_left.x, g.box.x), min(top_left.y, top)}
		bottom_right = {max(bottom_right.x, g.box.x + g.box.w, g.next_x), max(bottom_right.y, top + g.box.h)}
		width := bottom_right.x - top_left.x
		if width > limit {
			if stop == .Before || width - limit >= limit - size.w do break
			last = true
		}
		end = g.end
		size = {width, bottom_right.y - top_left.y}
		if last do break
	}
	return {size.w * to_logical, size.h * to_logical}, end, sized.baseline * to_logical
}

// Measures text which can have more lines. Empty text has the height of one line.
@(require_results)
font_text_size :: proc(font: Font, text: string) -> (size: Size) {
	rest := text
	for {
		line, end, _ := font_text_size_line(font, rest)
		rest = rest[end:]
		// Space above the next line. The last line does not have it.
		if font.line_height_factor < 1 {
			line.h *= font.line_height_factor
		} else if len(rest) > 0 {
			size.h += line.h * (font.line_height_factor - 1)
		}
		size = {max(size.w, line.w), size.h + line.h}
		if len(rest) == 0 do return
	}
}

// Height of text with a single line.
@(require_results)
font_text_height :: proc(font: Font) -> f32 {
	return font_size_m(font, 1, 1).h
}

// Distance between two lines.
@(require_results)
font_line_height :: proc(font: Font) -> f32 {
	return font_text_height(font) * font.line_height_factor
}

// Size of text with the given number of letters M and lines.
@(require_results)
font_size_m :: proc(font: Font, wide, tall: f32) -> Size {
	size := font_text_size(font, "M")
	return {size.w * wide, size.h * tall}
}
