package dvui

import "base:runtime"
import "core:math"
import "core:slice"
import "core:strings"
import "core:unicode/utf8"

// Positions of all text in one text_layout. They are kept between frames, and when something changes, only lines which
// can be different are placed again. The result is always exactly the same as if everything was placed again.
@(private)
Text_Layout_Cache :: struct {
	params:      Text_Layout_Params,
	text:        [dynamic]u8,
	runs:        [dynamic]Text_Run,
	segments:    [dynamic]Text_Segment,
	lines:       [dynamic]Text_Line, // There is always at least one, except before the first use.
	// Final ascent of lines from the previous frame which got a larger font after their beginning.
	grown_lines: [dynamic]Text_Grown_Line,
	used:        bool, // In this frame.
}

// Everything except the text and its fonts that has influence on positions.
@(private)
Text_Layout_Params :: struct {
	container_w:    f32,
	scale:          f32,
	corners:        [Text_Corner]Text_Corner_Widget,
	snap_to_pixels: bool,
	kerning:        bool,
	no_break_lines: bool,
}

// Text added by one call. It ends where the next run starts and it is never empty.
@(private)
Text_Run :: struct {
	start: int, // Position in text.
	font:  Text_Run_Font,
}

// Only what has influence on positions.
@(private)
Text_Run_Font :: struct {
	id:                 u32, // Fonts added later have different ones.
	size:               f32,
	line_height_factor: f32,
	letter_spacing:     f32,
}

// Part of one line from one run. Sizes are in logical units.
@(private)
Text_Segment :: struct {
	start, end: int, // Position in text. Includes the newline.
	run:        int,
	x:          f32,
	size:       Size,
	ascent:     f32,
}

@(private)
Text_Line :: struct {
	start:         int, // Position in text. The line ends where the next one starts.
	first_segment: int,
	x, y:          f32,
	ascent, below: f32, // Height above and below the baseline. Below includes space before the next line.
	text_below:    f32, // Without that space.
	grown:         bool, // Ascent was increased after the first segment.

	// The following fields are needed only for continuing by the next line and for using the line again.
	near_corner:   bool, // A widget in a corner had influence on the line.
	tested_h:      f32, // Height which was tested for widgets in corners.
	unbroken_w:    f32, // Width of the text since the last newline if it was not broken. Zero after a newline.
	widest:        f32, // Maximum of unbroken_w and the widget in the right corner. Includes previous lines.
	// Changes of the text from this position have no influence on this and previous lines.
	examined:      int,
}

@(private)
Text_Grown_Line :: struct {
	line:   int,
	ascent: f32,
}

// Finds positions of the text which was added until now. Complete means that nothing else will be added. Otherwise
// the cache can still contain the following text from the previous frame.
@(private)
text_layout_update :: proc(tl: ^Text_Layout_Widget, complete: bool) {
	w := current_window()
	c := tl.cache
	text, runs := tl.text, tl.runs[:]
	params := Text_Layout_Params {
		container_w    = tl.container_w,
		scale          = widget_rect_scale(tl, .Content).s,
		corners        = tl.corners,
		snap_to_pixels = w.snap_to_pixels,
		kerning        = tl.init.kerning.? or_else w.kerning,
		no_break_lines = tl.init.no_break_lines,
	}

	// Compare the beginning.
	old_size, old_run_count := len(c.text), len(c.runs)
	same_runs := tl.matched_runs
	for same_runs < min(len(runs), old_run_count) && runs[same_runs] == c.runs[same_runs] do same_runs += 1
	prefix := min(len(text), old_size)
	if prefix > tl.matched {
		a, b := raw_data(text[tl.matched:]), raw_data(c.text[tl.matched:])
		prefix = tl.matched + runtime.memory_prefix_length(a, b, prefix - tl.matched)
	}
	if same_runs < len(runs) do prefix = min(prefix, runs[same_runs].start)
	old_end := old_size // Of runs which are the same.
	if same_runs < old_run_count do old_end = c.runs[same_runs].start
	prefix = min(prefix, old_end)
	if len(c.lines) > 0 && params == c.params && prefix == len(text) && old_end == len(text) {
		if !complete || same_runs == old_run_count do return
	}
	tl.updated = true

	// Lines before the change stay. The last line can always continue.
	kept := 0
	if params == c.params {
		kept, _ = slice.binary_search_by(c.lines[:], prefix, proc(line: Text_Line, prefix: int) -> slice.Ordering {
			return .Greater if line.examined > prefix else .Less
		})
		kept = clamp(kept, 0, max(0, len(c.lines) - 1))
	}
	pos, old_first_segment := 0, 0
	if kept > 0 do pos, old_first_segment = c.lines[kept].start, c.lines[kept].first_segment

	// Other lines can be used again. A different width or corner has influence only on some of them.
	reusable := params
	reusable.container_w = c.params.container_w
	reusable.corners = c.params.corners
	old_lines: []Text_Line
	old_segments: []Text_Segment
	suffix := 0
	if reusable == c.params {
		old_lines = slice.clone(c.lines[kept:], frame_allocator())
		old_segments = slice.clone(c.segments[old_first_segment:], frame_allocator())

		// Compare the end.
		BLOCK :: 1024
		suffix_max := min(len(text), old_size) - prefix
		a, b := text, string(c.text[:])
		for suffix + BLOCK <= suffix_max &&
		    a[len(a) - suffix - BLOCK:len(a) - suffix] == b[len(b) - suffix - BLOCK:len(b) - suffix] {
			suffix += BLOCK
		}
		for suffix < suffix_max && a[len(a) - suffix - 1] == b[len(b) - suffix - 1] do suffix += 1
		same := 0 // Size of the end with the same runs.
		for i in 1 ..= min(len(runs), old_run_count) {
			new_run, old_run := runs[len(runs) - i], c.runs[old_run_count - i]
			if same >= suffix || new_run.font != old_run.font do break
			distance, old_distance := len(text) - new_run.start, old_size - old_run.start
			same = min(distance, old_distance)
			if distance != old_distance do break
		}
		suffix = min(suffix, same)
	}
	next_old := 0

	resize(&c.lines, kept)
	resize(&c.segments, old_first_segment)
	text_line_add(c, pos)
	x: f32 // Where the next text starts in the last line.
	run := c.segments[len(c.segments) - 1].run if len(c.segments) > 0 else 0
	font_run := -1 // The following variables belong to it.
	font: Font
	m: Size
	line_height: f32
	for len(runs) > 0 && pos < len(text) {
		line := &c.lines[len(c.lines) - 1]
		empty := line.first_segment == len(c.segments)

		// Use an old line which starts at the same place when nothing with influence on it changed.
		reuse: if empty {
			old_pos := pos
			if pos >= prefix {
				if pos < len(text) - suffix do break reuse
				old_pos += old_size - len(text)
			}
			for next_old < len(old_lines) && old_lines[next_old].start < old_pos do next_old += 1
			if next_old == len(old_lines) || old_lines[next_old].start != old_pos do break reuse
			old := old_lines[next_old]
			if old.near_corner || (pos < prefix && old.examined > prefix) do break reuse
			for corner in tl.corners {
				r := corner.rect
				if max(r.y, line.y) < min(r.y + r.h, line.y + old.tested_h) do break reuse
			}

			is_last := next_old + 1 == len(old_lines)
			end := pos - old_pos + (old_size if is_last else old_lines[next_old + 1].start)
			segments_end := len(old_segments)
			if !is_last do segments_end = old_lines[next_old + 1].first_segment - old_first_segment
			segments := old_segments[old.first_segment - old_first_segment:segments_end]
			newline := text[end - 1] == '\n'
			if tl.container_w != c.params.container_w && !tl.init.no_break_lines {
				last := segments[len(segments) - 1]
				broken := !newline && !is_last
				// The reserve is for rounding errors.
				if broken || last.x + last.size.w + 1 > tl.container_w do break reuse
			}

			run_offset := 0 if pos < prefix else len(runs) - old_run_count
			for segment in segments {
				moved := segment
				moved.start += pos - old_pos
				moved.end += pos - old_pos
				moved.run += run_offset
				append(&c.segments, moved)
				line.unbroken_w += segment.size.w
				line.widest = max(line.widest, line.unbroken_w)
			}
			line.ascent, line.below, line.text_below = old.ascent, old.below, old.text_below
			line.grown = old.grown
			line.tested_h = max(line.tested_h, old.tested_h)
			line.examined = max(line.examined, old.examined + pos - old_pos)
			run = c.segments[len(c.segments) - 1].run
			pos = end
			if newline do line.unbroken_w = 0
			if !is_last do text_line_add(c, pos)
			continue
		}

		for run + 1 < len(runs) && runs[run + 1].start <= pos do run += 1
		if font_run != run {
			font_run = run
			font = options_font(tl.run_options[run]^)
			m = font_size_m(font, 1, 1)
			line_height = font_line_height(font)
			// Selections in two lines must not overlap.
			if params.snap_to_pixels do line_height = math.round(line_height * params.scale) / params.scale
		}
		rest := text[pos:runs[run + 1].start if run + 1 < len(runs) else len(text)]

		left, right := f32(0), tl.container_w
		corner_w: f32
		line.tested_h = max(line.tested_h, m.h)
		for corner, side in tl.corners {
			r := corner.rect
			if max(r.y, line.y) >= min(r.y + r.h, line.y + m.h) do continue
			line.near_corner = true
			if side == .Top_Left || side == .Bottom_Left {
				left = max(left, r.x + r.w)
			} else {
				right = min(right, tl.container_w - r.w)
				corner_w = max(corner_w, corner.min_size.w)
			}
		}
		if x < left {
			line.unbroken_w += left - x
			x = left
			if empty do line.x = left
		}

		max_width: Maybe(f32)
		// The tolerance is for a widget which is exactly as wide as its text.
		if !tl.init.no_break_lines do max_width = max(0, right - x) + 0.001
		size, end, ascent := font_text_size_line(font, rest, max_width, kerning = tl.init.kerning)
		// Includes the character which did not fit or the end of the run.
		line.examined = max(line.examined, pos + end + utf8.UTF_MAX)
		if end < len(rest) && (end == 0 || rest[end - 1] != '\n') {
			// Very narrow lines are broken anywhere.
			break_on_space := right - left > 10 * m.w
			// The space itself does not have to fit.
			space := strings.last_index_byte(rest[:end + 1], ' ') if break_on_space else -1
			lower_is_better := !empty || right - left < tl.container_w
			if space == -1 && lower_is_better && (break_on_space || end == 0) {
				if empty {
					line.y += max(line_height, m.h)
					line.unbroken_w -= line.x
					line.x = 0
				} else {
					text_line_add(c, pos)
				}
				x = 0
				continue
			}
			if space != -1 {
				end = space + 1
			} else if end == 0 {
				_, end = utf8.decode_rune(rest)
				line.examined = max(line.examined, pos + end + utf8.UTF_MAX)
			}
			size, _, ascent = font_text_size_line(font, rest[:end], kerning = tl.init.kerning)
		}

		append(&c.segments, Text_Segment{pos, pos + end, run, x, size, ascent})
		if !empty && ascent > line.ascent do line.grown = true
		line.ascent = max(line.ascent, ascent)
		line.below = max(line.below, line_height - ascent)
		line.text_below = max(line.text_below, size.h - ascent)
		x += size.w
		line.unbroken_w += size.w
		line.widest = max(line.widest, line.unbroken_w + corner_w)
		pos += end
		newline := rest[end - 1] == '\n'
		if newline do line.unbroken_w = 0
		if newline || end < len(rest) {
			text_line_add(c, pos)
			x = 0
		}
	}

	c.params = params
	resize(&c.text, prefix)
	append(&c.text, text[prefix:])
	resize(&c.runs, same_runs)
	append(&c.runs, ..runs[same_runs:])
	tl.matched, tl.matched_runs = len(text), len(runs)
}

@(private = "file")
text_line_add :: proc(c: ^Text_Layout_Cache, start: int) {
	line := Text_Line {
		start         = start,
		first_segment = len(c.segments),
	}
	if len(c.lines) > 0 {
		previous := c.lines[len(c.lines) - 1]
		line.y = previous.y + previous.ascent + previous.below
		line.unbroken_w = previous.unbroken_w
		line.widest = previous.widest
		line.examined = previous.examined
	}
	append(&c.lines, line)
}

// Frees caches of widgets which were not shown in the previous frame.
@(private)
text_layouts_reset :: proc(w: ^Window) {
	for id, c in w.text_layouts {
		if c.used {
			c.used = false
			continue
		}
		text_layout_cache_free(c)
		delete_key(&w.text_layouts, id)
	}
}

@(private)
text_layout_cache_free :: proc(c: ^Text_Layout_Cache) {
	allocator := c.text.allocator
	delete(c.text)
	delete(c.runs)
	delete(c.segments)
	delete(c.lines)
	delete(c.grown_lines)
	free(c, allocator)
}
