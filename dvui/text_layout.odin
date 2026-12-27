package dvui

import "base:runtime"
import "core:fmt"
import "core:log"
import "core:slice"
import "core:strings"
import "core:time"
import "core:unicode/utf8"

// Selected part of a text. Positions are indices of bytes. The zero value is the beginning without any selection.
// Positions after the end of the text mean its end, so {0, max(int), .After} selects everything.
Text_Selection :: struct {
	anchor:   int, // Where the selection started. It can be after the cursor.
	cursor:   int,
	affinity: Text_Affinity,
}

// Where to show the cursor when it is between two lines which are not divided by a newline.
Text_Affinity :: enum {
	After, // At the beginning of the second line.
	Before, // At the end of the first line.
}

Text_Layout_Init :: struct {
	selection:      ^Text_Selection, // Nil means that the widget remembers the selection itself.
	no_break_lines: bool, // Lines end only by newlines.
	kerning:        Maybe(bool), // Nil means the setting from Window.
	// The text cannot be selected and clicks go to what is under it, for example to a cell of grid.
	no_events:      bool,
}

Text_Layout_Widget :: struct {
	using wd:       Widget_Data,
	init:           Text_Layout_Init,
	selection:      ^Text_Selection, // Never nil.
	state:          ^Text_Layout_State,
	cache:          ^Text_Layout_Cache,
	text:           string, // All added text.
	buffer:         [dynamic]u8, // Contains text when it is not in the cache.
	runs:           [dynamic]Text_Run,
	run_options:    [dynamic]^Options,
	// Beginning of text and runs which is already in the cache.
	matched:        int,
	matched_runs:   int,
	updated:        bool, // Positions of some text changed in this frame.
	// The following two are valid after adding all text. There is always at least one line.
	segments:       []Text_Segment,
	lines:          []Text_Line,
	container_w:    f32,
	corners:        [Text_Corner]Text_Corner_Widget,
	last_corner:    Text_Corner,
	font:           Font, // Of the last added text.
	mouse_done:     bool, // Events from the mouse were processed.
	mouse:          [dynamic]Text_Mouse, // Changes of the selection which wait for the whole text.
	click:          Maybe(Mouse_Event),
	hover:          Maybe(Point_Physical),
}

// What is selected by one, two and three clicks.
@(private)
Text_Unit :: enum {
	Character,
	Word,
	Line,
}

@(private)
Text_Layout_State :: struct {
	selection:   Text_Selection,
	click_count: int, // Zero after dragging.
	click_pos:   Point_Physical,
	click_time:  time.Duration,
	dragging:    bool,
	unit:        Text_Unit,
	origin:      [2]int, // What was selected by pressing the button. Dragging extends it.
	goal_x:      Maybe(f32), // Horizontal position for moving up and down through shorter lines.
	// The selection changed and it is not in the primary selection of the operating system yet.
	set_primary: bool,
	held:        bool, // The captured finger was held until it selected a word, so it does not scroll or click.
	// The user works with the text by a finger, so handles are shown. See text_touch.
	touch:       bool,
	touch_menu:  bool, // The menu is shown too. It is hidden while a finger moves the selection.
	handle_held: bool,
}

@(private)
Text_Corner :: enum {
	Top_Left,
	Top_Right,
	Bottom_Left,
	Bottom_Right,
}

@(private)
Text_Corner_Widget :: struct {
	rect:     Rect,
	min_size: Size,
}

@(private)
Text_Mouse :: struct {
	pos:   Point_Physical,
	press: bool, // Otherwise the mouse was dragged.
	shift: bool,
}

@(private)
text_layout_procs := Widget_Procs {
	rect_for           = text_layout_rect_for,
	min_size_for_child = proc(widget: ^Widget_Data, size: Size) {
		tl := container_of(widget, Text_Layout_Widget, "wd")
		tl.corners[tl.last_corner].min_size = size
	},
}

// Shows text with different fonts and colors. Lines which are too long are broken. The user can select the text by
// the mouse, keyboard or a finger and copy it:
//
//     if dvui.text_layout({}, {expand = .Horizontal}) {
//         dvui.text_add("Hello ")
//         dvui.text_add("world", {font = dvui.font_make(weight = .Bold)})
//     }
//
// Widgets created before the text are placed into corners according to their gravity and the text flows around them.
@(require_results)
@(deferred_in = text_layout_end_of_block)
text_layout :: proc(init: Text_Layout_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = text_layout_begin(init, opts, loc)
	return true
}

@(private)
text_layout_end_of_block :: proc(_: Text_Layout_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&text_layout_procs, loc); wd != nil {
		text_layout_end(container_of(wd, Text_Layout_Widget, "wd"))
	}
}

// Like text_layout, but it must be ended by text_layout_end.
@(require_results)
text_layout_begin :: proc(
	init: Text_Layout_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Text_Layout_Widget {
	defaults := Options {
		name       = "Text_Layout",
		padding    = rect_all(6),
		background = true,
		style      = .Content,
	}
	tl := new(Text_Layout_Widget, frame_allocator())
	tl.wd = widget_init(options_override(defaults, opts), &text_layout_procs, loc)
	tl.init = init
	tl.state = data_get_ptr_default(tl.id, "_text_layout", Text_Layout_State{})
	tl.selection = init.selection if init.selection != nil else &tl.state.selection
	tl.font = options_font(tl.options)
	tl.buffer = make([dynamic]u8, frame_allocator())
	tl.runs = make([dynamic]Text_Run, frame_allocator())
	tl.run_options = make([dynamic]^Options, frame_allocator())
	tl.mouse = make([dynamic]Text_Mouse, frame_allocator())
	w := current_window()
	tl.cache = w.text_layouts[tl.id]
	if tl.cache == nil {
		allocator := w.text_layouts.allocator
		tl.cache = new(Text_Layout_Cache, allocator)
		tl.cache.text = make([dynamic]u8, allocator)
		tl.cache.runs = make([dynamic]Text_Run, allocator)
		tl.cache.segments = make([dynamic]Text_Segment, allocator)
		tl.cache.lines = make([dynamic]Text_Line, allocator)
		tl.cache.grown_lines = make([dynamic]Text_Grown_Line, allocator)
		w.text_layouts[tl.id] = tl.cache
	}
	tl.cache.used = true
	tl.container_w = widget_rect(tl, .Content).w
	// The width is not known yet. A too small one would make the text very high for one frame.
	if min_size_get(tl.id) == nil || tl.container_w == 0 do tl.container_w = 1000

	widget_register(tl, scroll_when_focused = false)
	widget_draw_background(tl)
	parent_set(tl)
	return tl
}

// Adds text to the current text_layout. It can have more lines. Only font, colors and theme from options are used.
// Color_fill is the background of the text.
text_add :: proc(text: string, opts: Options = {}, loc := #caller_location) {
	text_add_segments(text, opts, loc)
}

// Like text_add, but formats text as procedures from core:fmt do.
text_addf :: proc(format: string, args: ..any, opts: Options = {}, loc := #caller_location) {
	text_add_segments(fmt.aprintf(format, ..args, allocator = frame_allocator()), opts, loc)
}

// Like text_add, but returns whether the user clicked on the text.
@(require_results)
text_click :: proc(text: string, opts: Options = {}, loc := #caller_location) -> (clicked: bool) {
	button, _ := text_add_segments(text, opts, loc, clickable = true)
	return button_is_primary(button)
}

// Like text_add, but returns whether the mouse is over the text. Rect is only the part in one line.
@(require_results)
text_hover :: proc(text: string, opts: Options = {}, loc := #caller_location) -> (r: Rect_Physical, hovered: bool) {
	hover: Maybe(Rect_Physical)
	_, hover = text_add_segments(text, opts, loc, hoverable = true)
	return hover.?
}

// Like text_add, but shows a tooltip when the mouse is over the text.
text_tooltip :: proc(text, tip: string, opts: Options = {}, loc := #caller_location) {
	r, _ := text_hover(text, opts, loc)
	tooltip(tip, {rect = r}, {id_extra = opts.id_extra, theme = opts.theme}, loc)
}

// Adds text which opens the URL in a web browser after clicking. See link.
text_link :: proc(url: string, text := "", opts: Options = {}, loc := #caller_location) {
	tl := text_layout_current(loc)
	if tl == nil do return
	defaults := Options {
		color_text = options_theme(options_override(tl.options, opts)).focus,
		font       = options_font(options_override(tl.options, opts)),
	}
	font := &defaults.font.(Font)
	font.underline = 0.1
	button, _ := text_add_segments(
		text if text != "" else url,
		options_override(defaults, opts),
		loc,
		clickable = true,
	)
	if button != .None do url_open(url)
}

@(private = "file")
text_layout_current :: proc(loc: runtime.Source_Code_Location) -> ^Text_Layout_Widget {
	parent := parent_get()
	if parent.procs == &text_layout_procs do return container_of(parent, Text_Layout_Widget, "wd")
	log.error("Text can be added only directly into text_layout", location = loc)
	return nil
}

// Returns which button clicked the text. Nothing is drawn until the end, because the final position depends on
// the largest font in the line and events can change the selection.
@(private = "file")
text_add_segments :: proc(
	text: string,
	opts: Options,
	loc: runtime.Source_Code_Location,
	clickable := false,
	hoverable := false,
) -> (
	clicked: Mouse_Button,
	hovered: Maybe(Rect_Physical),
) {
	tl := text_layout_current(loc)
	if tl == nil do return
	text_layout_process_mouse(tl)

	options := new_clone(options_override(tl.options, opts), frame_allocator())
	options.color_text = paint_clone(options.color_text, frame_allocator())
	// The same fill as the widget has is not drawn again.
	if options.color_fill != tl.options.color_fill {
		options.color_fill = paint_clone(options.color_fill, frame_allocator())
	}
	tl.font = options_font(options^)
	if text == "" || !text_run_add(tl, options) do return
	c := tl.cache
	run := len(tl.runs) - 1
	start, end := len(tl.text), len(tl.text) + len(text)
	if tl.matched == start && len(tl.buffer) == 0 && run < len(c.runs) && c.runs[run] == tl.runs[run] {
		old_end := c.runs[run + 1].start if run + 1 < len(c.runs) else len(c.text)
		if old_end == end && string(c.text[start:end]) == text {
			tl.text = string(c.text[:end])
			tl.matched, tl.matched_runs = end, run + 1
		}
	}
	if tl.matched != end {
		// The text can be different from the previous frame, so copy it.
		if len(tl.buffer) == 0 {
			reserve(&tl.buffer, max(len(c.text), end))
			append(&tl.buffer, tl.text)
		}
		append(&tl.buffer, text)
		tl.text = string(tl.buffer[:])
	}

	if !(clickable && tl.click != nil) && !((clickable || hoverable) && tl.hover != nil) do return
	text_layout_update(tl, complete = false)
	first, _ := slice.binary_search_by(c.segments[:], run, proc(s: Text_Segment, run: int) -> slice.Ordering {
		return .Less if s.run < run else .Greater
	})
	next_line, _ := slice.binary_search_by(c.lines[:], first, proc(line: Text_Line, first: int) -> slice.Ordering {
		return .Greater if line.first_segment > first else .Less
	})
	content := widget_rect_scale(tl, .Content)
	for segment, i in c.segments[first:] {
		if segment.run != run do break
		for next_line < len(c.lines) && c.lines[next_line].first_segment <= first + i do next_line += 1
		line := c.lines[next_line - 1]
		// Text with a larger font could follow in the previous frame.
		line_ascent := line.ascent
		for grown in c.grown_lines do if grown.line == next_line - 1 do line_ascent = max(line_ascent, grown.ascent)
		r := Rect{segment.x, line.y + line_ascent - segment.ascent, segment.size.w, segment.size.h}
		physical := rect_to_physical(content, r)
		if click, ok := tl.click.?; ok && clickable && rect_contains(physical, click.pos) do clicked = click.button
		if hover, ok := tl.hover.?; ok && rect_contains(physical, hover) {
			hovered = physical
			if clickable do cursor_set(.Hand)
		}
	}
	// A click usually changes something that was already shown.
	if clicked != .None do refresh()
	return
}

// Starts a new run at the end of the text. Returns false when its text would not be visible.
@(private)
text_run_add :: proc(tl: ^Text_Layout_Widget, options: ^Options) -> bool {
	font := options_font(options^)
	if font_text_height(font) <= 0 do return false
	source := font_sized(current_window(), font, 1).source
	run_font := Text_Run_Font{source.font.id, font.size, font.line_height_factor, font.letter_spacing}
	append(&tl.runs, Text_Run{len(tl.text), run_font})
	append(&tl.run_options, options)
	return true
}

// It is called after widgets in corners, so they are the first ones to get events.
@(private = "file")
text_layout_process_mouse :: proc(tl: ^Text_Layout_Widget) {
	if tl.mouse_done do return
	tl.mouse_done = true
	if tl.init.no_events do return
	for &e in events() do text_layout_process_mouse_event(tl, &e)
}

// Changes of the selection are only added into tl.mouse. See text_layout_select_by_mouse.
@(private)
text_layout_process_mouse_event :: proc(tl: ^Text_Layout_Widget, e: ^Event) {
	w := current_window()
	state := tl.state
	if !event_match(e, tl) do return
	ev, is_mouse := e.kind.(Mouse_Event)
	if !is_mouse do return
	switch ev.action {
	case .Focus:
		e.handled = true
		focus_set(tl.id, e)
	case .Press:
		if !button_is_primary(ev.button) && ev.button != .Middle do break
		e.handled = true
		mouse_capture(tl, e)
		state.dragging, state.held = false, false
		if button_is_touch(ev.button) do w.pointers[pointer_index(ev.button)].hold_owner = tl.id
		else do state.touch = false
		if ev.button != .Left do break
		repeated := state.click_count > 0 && mouse_press_repeated(ev, state.click_pos, state.click_time)
		state.click_count = state.click_count % 3 + 1 if repeated else 1
		state.click_pos = ev.pos
		state.click_time = w.frame_time
		state.unit = Text_Unit(state.click_count - 1)
		append(&tl.mouse, Text_Mouse{ev.pos, true, ev.mods & {.Left_Shift, .Right_Shift} != {}})
	case .Motion:
		if e.target != tl.id || !mouse_dragged(e) do break
		if button_is_touch(ev.button) && !state.held {
			// The user probably wanted to scroll.
			mouse_release(e)
			animation_stop(tl.id, WIDGET_TIMER)
			break
		}
		e.handled = true
		state.dragging = true
		state.click_count = 0
	case .Release:
		if e.target != tl.id || (!button_is_primary(ev.button) && ev.button != .Middle) do break
		e.handled = true
		if state.dragging {
			if ev.button == .Left || state.held do append(&tl.mouse, Text_Mouse{pos = ev.pos})
		} else if !state.held && rect_contains(input_clip_get(), ev.pos) {
			tl.click = ev
			if button_is_touch(ev.button) {
				state.touch, state.touch_menu = true, false
				state.unit = .Character
				append(&tl.mouse, Text_Mouse{pos = ev.pos, press = true})
			}
		}
		state.held = false
		mouse_release(e)
		animation_stop(tl.id, WIDGET_TIMER)
	case .Position:
		if e.target == 0 do tl.hover = ev.pos
		pointer := &w.pointers[pointer_index(ev.button)]
		if e.target == tl.id && pointer.holding {
			if left := pointer.hold_start + w.hold_duration - w.frame_time; left > 0 {
				widget_timer_start(tl.id, left)
			} else {
				pointer.holding = false
				state.held, state.touch, state.touch_menu = true, true, true
				state.click_count = 0
				state.unit = .Word
				append(&tl.mouse, Text_Mouse{pos = ev.pos, press = true})
			}
		}
		// Do it in every frame, because the text can move under the mouse.
		if e.target == tl.id && state.dragging {
			append(&tl.mouse, Text_Mouse{pos = ev.pos})
			scroll_drag(ev.pos, widget_rect_scale(tl, .Border).r)
		}
	}
}

text_layout_end :: proc(tl: ^Text_Layout_Widget) {
	text_layout_process_mouse(tl)
	state, selection := tl.state, tl.selection
	text_layout_end_text(tl)

	if tl.updated {
		grown := &tl.cache.grown_lines
		clear(grown)
		for line, i in tl.lines do if line.grown do append(grown, Text_Grown_Line{i, line.ascent})
	}

	previous := selection^
	text_layout_select_by_mouse(tl)
	if state.touch {
		if action, ok := text_touch(tl, tl.id).?; ok do text_layout_do(tl, action)
	}

	moved := false
	for &e in events() {
		ev, is_key := e.kind.(Key_Event)
		if !is_key || ev.action == .Up || !event_match(&e, tl) do continue
		state.touch = false
		if ev.action == .Down && keybind_match(ev, .Copy) {
			e.handled = true
			text_layout_do(tl, .Copy)
		} else if ev.action == .Down && keybind_match(ev, .Select_All) {
			e.handled = true
			text_layout_do(tl, .Select_All)
		} else if ev.mods & {.Left_Shift, .Right_Shift} != {} {
			for name in Keybind_Name.Char_Left ..= Keybind_Name.Text_End {
				if !keybind_match(ev, name) do continue
				e.handled = true
				moved = true
				text_cursor_move(tl, name)
				break
			}
		}
	}
	if selection^ != previous {
		refresh()
		state.set_primary = true
	}
	text_layout_set_primary(tl)
	if moved {
		r := rect_outset(text_cursor_rect(tl, selection.cursor, selection.affinity), tl.options.padding.? or_else {})
		scroll_to_rect(rect_to_physical(widget_rect_scale(tl, .Content), r))
	}
	text_layout_finish(tl)
}

// Action must be Copy or Select_All.
@(private = "file")
text_layout_do :: proc(tl: ^Text_Layout_Widget, action: Keybind_Name) {
	if action == .Select_All {
		tl.selection^ = {0, len(tl.text), .After}
	} else if start, end := text_selection_range(tl.selection^); start != end {
		clipboard_set(tl.text[start:end])
	}
}

// Finds the closest position between two characters. It is the beginning of the text above the widget and the end
// below it.
@(private)
text_position_at :: proc(tl: ^Text_Layout_Widget, pos: Point_Physical) -> (int, Text_Affinity) {
	padding := tl.options.padding.? or_else {}
	p := point_from_physical(widget_rect_scale(tl, .Content), pos)
	if p.y > widget_rect(tl, .Content).h + padding.h do return len(tl.text), .After
	if p.y < -padding.y do return 0, .After
	line := len(tl.lines) - 1
	for l, i in tl.lines {
		if p.y >= l.y + l.ascent + l.below do continue
		line = i
		break
	}
	return text_position_in_line(tl, line, p.x)
}

@(private)
text_layout_select_by_mouse :: proc(tl: ^Text_Layout_Widget) {
	state, selection := tl.state, tl.selection
	for m in tl.mouse {
		state.goal_x = nil
		pos, affinity := text_position_at(tl, m.pos)
		unit := text_unit_at(tl, state.unit, pos, affinity)
		if m.press && !m.shift {
			state.origin = unit
			selection^ = {unit[0], unit[1], .After}
		} else {
			if m.press do state.origin = selection.anchor
			forward := unit[1] > state.origin[1] || (unit[1] == state.origin[1] && unit[0] >= state.origin[0])
			selection.anchor = state.origin[0 if forward else 1]
			selection.cursor = unit[1 if forward else 0]
			selection.affinity = .After
		}
		if selection.cursor == pos do selection.affinity = affinity
	}
	clear(&tl.mouse)
}

// Finds positions of all text and moves positions which are outside of the text. Call it after adding all text.
@(private)
text_layout_end_text :: proc(tl: ^Text_Layout_Widget) {
	text_layout_update(tl, complete = true)
	tl.segments, tl.lines = tl.cache.segments[:], tl.cache.lines[:]
	last := &tl.lines[len(tl.lines) - 1]
	if last.first_segment == len(tl.segments) {
		size, _, ascent := font_text_size_line(tl.font, "")
		last.ascent, last.below, last.text_below = ascent, size.h - ascent, size.h - ascent
	}
	// The application could change the text or selection.
	positions := [?]^int{&tl.selection.anchor, &tl.selection.cursor, &tl.state.origin[0], &tl.state.origin[1]}
	for pos in positions do pos^ = text_clamp_position(tl.text, pos^)
}

// Returns the closest position which is not inside of a character.
@(private)
text_clamp_position :: proc(text: string, pos: int) -> int {
	clamped := clamp(pos, 0, len(text))
	for clamped < len(text) && !utf8.rune_start(text[clamped]) do clamped += 1
	return clamped
}

// Waits until the user releases the mouse, so the text is not copied in every frame.
@(private)
text_layout_set_primary :: proc(tl: ^Text_Layout_Widget) {
	w := current_window()
	if !tl.state.set_primary || mouse_captured(tl.id) || (tl.state.touch && tl.state.handle_held) do return
	tl.state.set_primary = false
	start, end := text_selection_range(tl.selection^)
	if start != end && w.backend.primary_set != nil {
		w.backend.primary_set(w.backend.data, tl.text[start:end])
	}
}

// Draws the text and ends the widget.
@(private)
text_layout_finish :: proc(tl: ^Text_Layout_Widget) {
	content := widget_rect_scale(tl, .Content)
	text := tl.text
	last := tl.lines[len(tl.lines) - 1]
	size := Size{last.widest, last.y + last.ascent + last.text_below}
	tl.min_size = size_max(tl.min_size, options_pad_size(tl.options, size))
	// Widgets in corners are not inside of the padding.
	left := tl.corners[.Top_Left].min_size.h + tl.corners[.Bottom_Left].min_size.h
	right := tl.corners[.Top_Right].min_size.h + tl.corners[.Bottom_Right].min_size.h
	padding := tl.options.padding.? or_else {}
	size.h = max(left, right) - padding.y - padding.h
	tl.min_size.h = max(tl.min_size.h, options_pad_size(tl.options, size).h)

	// See label for the reason why the top is not clipped when there is enough space.
	clip_rect := content.r
	if tl.min_size.h <= tl.rect.h + 0.001 do clip_rect.y, clip_rect.h = clip_get().y, clip_get().h
	previous_clip := clip(clip_rect)
	start, end := text_selection_range(tl.selection^)
	first_visible := 0
	for count := len(tl.lines); count > 0; {
		half := count / 2
		line := tl.lines[first_visible + half]
		if content.r.y + (line.y + line.ascent + line.below) * content.s < clip_get().y {
			first_visible += half + 1
			count -= half + 1
		} else {
			count = half
		}
	}
	for i in first_visible ..< len(tl.lines) {
		line := tl.lines[i]
		if content.r.y + line.y * content.s > rect_bottom_right(clip_get()).y do break
		for segment in text_line_segments(tl, i) {
			o := tl.run_options[segment.run]
			r := Rect{segment.x, line.y + line.ascent - segment.ascent, segment.size.w, segment.size.h}
			// A selected empty line looks like a narrow space.
			r.w = max(r.w, 1)
			background: Maybe(Color)
			if o.color_fill != tl.options.color_fill do background = options_color(o^, .Fill)
			render_text(
				options_font(o^),
				text[segment.start:segment.end],
				rect_to_rect_scale(content, r),
				paint_with_anchor(options_paint(o^, .Text), content.r),
				background = background,
				selection = {start - segment.start, end - segment.start},
				selection_color = theme_selection_color(options_theme(o^)),
				kerning = tl.init.kerning,
			)
		}
	}
	clip_set(previous_clip)

	// Clickable parts of the text have already set their cursor.
	for &e in events() {
		ev, is_mouse := e.kind.(Mouse_Event)
		if is_mouse && ev.action == .Position && event_match(&e, tl) do cursor_set(.Text)
	}
	widget_finish(tl)
	parent_reset(tl)
}

@(require_results)
text_selection_range :: proc(s: Text_Selection) -> (start, end: int) {
	return min(s.anchor, s.cursor), max(s.anchor, s.cursor)
}

@(private = "file")
text_line_segments :: proc(tl: ^Text_Layout_Widget, line: int) -> []Text_Segment {
	end := tl.lines[line + 1].first_segment if line + 1 < len(tl.lines) else len(tl.segments)
	return tl.segments[tl.lines[line].first_segment:end]
}

// Position before the newline. Broken is true when the line does not have any and it is not the last one.
@(private = "file")
text_line_end :: proc(tl: ^Text_Layout_Widget, line: int) -> (end: int, broken: bool) {
	if line + 1 == len(tl.lines) do return len(tl.text), false
	end = tl.lines[line + 1].start
	if tl.text[end - 1] == '\n' do return end - 1, false
	return end, true
}

@(private = "file")
text_cursor_line :: proc(tl: ^Text_Layout_Widget, pos: int, affinity: Text_Affinity) -> (line: int) {
	first_after, _ := slice.binary_search_by(tl.lines, pos, proc(line: Text_Line, pos: int) -> slice.Ordering {
		return .Greater if line.start > pos else .Less
	})
	line = first_after - 1
	if affinity == .Before && line > 0 && tl.lines[line].start == pos {
		if _, broken := text_line_end(tl, line - 1); broken do line -= 1
	}
	return
}

@(private)
text_cursor_rect :: proc(tl: ^Text_Layout_Widget, pos: int, affinity: Text_Affinity) -> Rect {
	index := text_cursor_line(tl, pos, affinity)
	line := tl.lines[index]
	for segment in text_line_segments(tl, index) {
		if pos > segment.end do continue
		before := tl.text[segment.start:pos]
		size, _, _ := font_text_size_line(options_font(tl.run_options[segment.run]^), before, kerning = tl.init.kerning)
		return {segment.x + size.w, line.y + line.ascent - segment.ascent, 1, segment.size.h}
	}
	return {line.x, line.y, 1, line.ascent + line.below}
}

// Finds the position between two characters which is the closest to x.
@(private = "file")
text_position_in_line :: proc(tl: ^Text_Layout_Widget, line: int, x: f32) -> (pos: int, affinity: Text_Affinity) {
	end, broken := text_line_end(tl, line)
	pos = end
	for segment in text_line_segments(tl, line) {
		if x >= segment.x + segment.size.w do continue
		pos = segment.start
		if x > segment.x {
			part := tl.text[segment.start:segment.end]
			font := options_font(tl.run_options[segment.run]^)
			_, length, _ := font_text_size_line(font, part, x - segment.x, .Nearest, tl.init.kerning)
			pos = min(pos + length, end)
		}
		break
	}
	return pos, .Before if broken && pos == end else .After
}

@(private = "file")
is_word_break :: proc(b: u8) -> bool {
	return strings.index_byte(" \t\r\n!\"#$%&()*+,-./:;<=>?@[\\]^_`{|}~", b) != -1
}

@(private = "file")
text_unit_at :: proc(tl: ^Text_Layout_Widget, unit: Text_Unit, pos: int, affinity: Text_Affinity) -> [2]int {
	text := tl.text
	start, end := pos, pos
	switch unit {
	case .Character:
	case .Word:
		// The user clicked after the end of a broken line, which has a space there.
		if affinity == .Before && pos > 0 && text[pos - 1] == ' ' do start, end = pos - 1, pos - 1
		for start > 0 && !is_word_break(text[start - 1]) do start -= 1
		for end < len(text) && !is_word_break(text[end]) do end += 1
	case .Line:
		line := len(tl.lines) - 1
		last_start := pos - 1 if affinity == .Before else pos
		for line > 0 && tl.lines[line].start > last_start do line -= 1
		start = tl.lines[line].start
		end, _ = text_line_end(tl, line)
	}
	return {start, end}
}

// Moves only the cursor, so the selection is extended.
@(private)
text_cursor_move :: proc(tl: ^Text_Layout_Widget, how: Keybind_Name) {
	text := tl.text
	pos := &tl.selection.cursor
	previous_affinity := tl.selection.affinity
	goal_x: Maybe(f32)
	affinity := Text_Affinity.After
	#partial switch how {
	case .Char_Left:
		_, size := utf8.decode_last_rune(text[:pos^])
		pos^ -= size
	case .Char_Right:
		_, size := utf8.decode_rune(text[pos^:])
		pos^ += size
	case .Char_Up, .Char_Down:
		x := tl.state.goal_x.? or_else text_cursor_rect(tl, pos^, previous_affinity).x
		goal_x = x
		line := text_cursor_line(tl, pos^, previous_affinity) + (-1 if how == .Char_Up else 1)
		if line < 0 {
			pos^ = 0
		} else if line == len(tl.lines) {
			pos^ = len(text)
		} else {
			pos^, affinity = text_position_in_line(tl, line, x)
		}
	case .Word_Left:
		for pos^ > 0 && is_word_break(text[pos^ - 1]) do pos^ -= 1
		for pos^ > 0 && !is_word_break(text[pos^ - 1]) do pos^ -= 1
	case .Word_Right:
		for pos^ < len(text) && is_word_break(text[pos^]) do pos^ += 1
		for pos^ < len(text) && !is_word_break(text[pos^]) do pos^ += 1
	case .Line_Start:
		pos^ = tl.lines[text_cursor_line(tl, pos^, previous_affinity)].start
	case .Line_End:
		broken: bool
		pos^, broken = text_line_end(tl, text_cursor_line(tl, pos^, previous_affinity))
		if broken do affinity = .Before
	case .Text_Start:
		pos^ = 0
	case .Text_End:
		pos^ = len(text)
	}
	tl.selection.affinity = affinity
	tl.state.goal_x = goal_x
}

@(private = "file")
text_layout_rect_for :: proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
	tl := container_of(widget, Text_Layout_Widget, "wd")
	if len(tl.text) > 0 {
		parents_error(tl, "Widgets in text_layout must be created before its text. Parents:")
	}
	corners := [2][2]Text_Corner{{.Top_Left, .Top_Right}, {.Bottom_Left, .Bottom_Right}}
	tl.last_corner = corners[int(gravity.y >= 0.5)][int(gravity.x >= 0.5)]
	// They can be closer to the border than the text, but their coordinates start at the content.
	padding := tl.options.padding.? or_else {}
	r := place_in(rect_just_size(widget_rect(tl, .Background)), min_size, expand, gravity)
	r = rect_offset(r, Point{-padding.x, -padding.y})
	tl.corners[tl.last_corner].rect = r
	return r
}
