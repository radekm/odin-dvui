package dvui

import "core:strings"
import "core:unicode/utf8"

Text_Entry_Init :: struct {
	placeholder:        string, // Shown when there is no text.
	multiline:          bool, // Enter writes a newline.
	break_lines:        bool, // Breaks lines which are too long instead of scrolling. Only for multiline.
	limit:              int, // Maximal number of bytes. Zero means no limit.
	// Shown in place of all characters, for example '•'. The text cannot be copied. Zero means that it is visible.
	password_char:      rune,
	selection:          ^Text_Selection, // Nil means that the widget remembers the selection itself.
	kerning:            Maybe(bool), // Nil means the setting from Window.
	allowed_characters: string, // Others are left out of written and pasted text. Empty means all.
	space_after:        f32, // Free space at the right edge, for example for a button. The size includes it.
	disabled:           bool, // It is grayed and ignores all events. Longer text can still be scrolled.
}

// Width of the default size in letters M.
TEXT_ENTRY_WIDTH :: 14

// Positions in layout and selection belong to the shown text, which is different from the real one for passwords.
@(private = "file")
Text_Entry_Widget :: struct {
	using wd:     Widget_Data,
	init:         Text_Entry_Init,
	text:         ^strings.Builder,
	layout:       ^Text_Layout_Widget,
	selection:    Text_Selection,
	layout_stale: bool, // Positions do not match the text.
	changed:      bool,
	history:      ^Text_History, // Nil for passwords and before the first change.
}

@(private = "file")
Text_Entry_State :: struct {
	selection:        Text_Selection, // In the real text. The same as the one from the application, if there is any.
	// Text_entry_set changed selection, but the one from the application is still the old one.
	selection_is_new: bool,
	scroll:           Scroll_Info,
	// The cursor moved in the previous frame. Bars which appear after it can hide the cursor.
	scroll_to_cursor: bool,
	composition:      [2]int, // Selected part of the composed text.
	is_password:      bool,
	// Settings for text_entry_set. Allowed characters are stored as "_allowed" when has_allowed is set.
	limit:            int,
	single_line:      bool,
	has_allowed:      bool,
}

@(private = "file")
text_entry_procs := Widget_Procs {
	rect_for = proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
		return place_in(rect_just_size(widget_rect(widget, .Content)), min_size, expand, gravity)
	},
	// The width does not depend on the text.
	min_size_for_child = proc(widget: ^Widget_Data, size: Size) {
		widget.min_size = size_max(widget.min_size, options_pad_size(widget.options, {0, size.h}))
	},
}

// Lets the user write text. Returns whether the user changed it and whether the user pressed Enter, which is never
// reported for multiline:
//
//     name: strings.Builder
//     ...
//     if dvui.text_entry(&name) do check(strings.to_string(name))
//     if _, enter := dvui.text_entry(&name); enter do save(strings.to_string(name))
//
// The application owns the builder and can change it between frames. Make it by strings.builder_from_bytes to use
// a buffer with a fixed size.
//
// The default size is one line. Multiline text makes the widget higher, use max_size_content to limit it. Zero width
// or height in min_size_content means the default one.
text_entry :: proc(
	text: ^strings.Builder,
	init: Text_Entry_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
	enter: bool,
) #optional_ok {
	defaults := Options {
		name       = "Text_Entry",
		margin     = rect_all(4),
		border     = rect_all(1),
		padding    = rect_all(6),
		corners    = CORNER_RECT_DEFAULT,
		background = true,
		style      = .Content,
	}
	o := options_override(defaults, opts)
	if init.disabled do o = options_disabled(o)
	min_size := o.min_size_content.? or_else {}
	default_size := font_size_m(options_font(o), TEXT_ENTRY_WIDTH, 1)
	if min_size.w == 0 do min_size.w = default_size.w + init.space_after
	if min_size.h == 0 do min_size.h = default_size.h
	// Padding is inside of the scroll area, so the text can be visible there.
	padding := o.padding.?
	o.padding = nil
	o.min_size_content = size_pad(min_size, padding)
	if max_size, ok := o.max_size_content.?; ok do o.max_size_content = size_pad(max_size, padding)

	w := current_window()
	te := new(Text_Entry_Widget, frame_allocator())
	te.wd = widget_init(o, &text_entry_procs, loc)
	te.init = init
	te.text = text
	widget_register(te)
	if !init.disabled do tab_index_set(te)
	widget_draw_background(te)
	parent_set(te)
	state := data_get_ptr_default(te.id, "_text_entry", Text_Entry_State{})
	state.is_password = init.password_char != 0
	state.limit = init.limit
	state.single_line = !init.multiline
	state.has_allowed = init.allowed_characters != ""
	if state.has_allowed do data_set_slice(te.id, "_allowed", transmute([]u8)init.allowed_characters)
	// Left from the previous frame, when suggestions were shown below the entry.
	suggestions := data_get_ptr(te.id, "_suggestion", Suggestion_State)
	if suggestions != nil && !suggestions.shown do suggestions = nil
	if suggestions != nil do suggestions.shown = false
	composition := string(data_get_slice(te.id, "_composition", u8) or_else nil)

	// It is before children, so also the border and scroll bars give focus.
	for &e in events() {
		ev, is_mouse := e.kind.(Mouse_Event)
		if !is_mouse || !event_match(&e, te) do continue
		// The disabled one only prevents children from getting focus.
		if ev.action == .Position && init.disabled do cursor_set(.Arrow)
		if ev.action != .Focus do continue
		e.handled = true
		if !init.disabled do focus_set(te.id, &e)
	}

	stripped := options_strip(te.options)
	break_lines := init.multiline && init.break_lines
	scroll_init := Scroll_Area_Init {
		info           = &state.scroll,
		vertical       = .Auto if init.multiline else .None,
		horizontal     = .None if break_lines else .Auto,
		horizontal_bar = .Auto if init.multiline else .Hide,
	}
	area_opts := Options {
		expand = .Both,
		margin = Rect{w = init.space_after},
	}
	area := scroll_area_begin(scroll_init, options_override(stripped, area_opts))
	layout_init := Text_Layout_Init {
		selection      = &te.selection,
		no_break_lines = !break_lines,
		kerning        = init.kerning,
	}
	tl := text_layout_begin(layout_init, options_override(stripped, {expand = .Both, padding = padding}))
	// Events from the mouse are processed here, not when the text is added.
	tl.mouse_done = true
	te.layout = tl

	te.history = w.text_histories[te.id]
	if te.history != nil && init.password_char == 0 {
		te.history.used = true
		if string(te.history.text[:]) != string(text.buf[:]) do text_history_clear(te.history)
	} else {
		// Do not keep the password in memory. The unused history is freed.
		te.history = nil
	}

	real_selection := init.selection if init.selection != nil else &state.selection
	if state.selection_is_new do real_selection^ = state.selection
	state.selection_is_new = false
	text_entry_update_shown(te)
	te.selection = {
		text_entry_convert(te, real_selection.anchor, to_shown = true),
		text_entry_convert(te, real_selection.cursor, to_shown = true),
		real_selection.affinity,
	}

	grid := grid_around(from_cell = true)
	in_grid := grid != nil && grid.body_started && grid.init.cursor_mode != .None
	moved, reset_composition := false, false
	previous_selection := te.selection
	events_loop: for &e in events() {
		if e.handled || init.disabled do continue
		switch ev in e.kind {
		case Wheel_Event:
		case Mouse_Event:
			if ev.action == .Press && ev.button == .Middle && w.backend.primary_get != nil && event_match(&e, tl) {
				e.handled = true
				focus_set(te.id, &e)
				tl.state.unit = .Character
				append(&tl.mouse, Text_Mouse{pos = ev.pos, press = true})
				text_entry_update_layout(te)
				text_layout_select_by_mouse(tl)
				text_entry_insert(te, w.backend.primary_get(w.backend.data, frame_allocator()))
				moved = true
				continue
			}
			text_layout_process_mouse_event(tl, &e)
			if len(tl.mouse) == 0 do continue
			if tl.mouse[0].press && composition != "" {
				composition = ""
				reset_composition = true
			}
			text_entry_update_layout(te)
			text_layout_select_by_mouse(tl)

		case Text_Event:
			if e.target != te.id do continue
			e.handled = true
			moved = true
			tl.state.touch = false
			refresh()
			if ev.composing {
				composition = ev.text
				state.composition = ev.selected
				start, end := text_selection_range(te.selection)
				if composition != "" && start != end do text_entry_replace(te, start, end, "", .Typing)
			} else {
				composition = ""
				text_entry_insert(te, ev.text, .Typing)
			}

		case Key_Event:
			if e.target != te.id do continue
			if suggestions != nil && suggestion_process_key(suggestions, te.id, ev, init.multiline) {
				e.handled = true
				continue
			}
			start, end := text_selection_range(te.selection)
			pressed := ev.action != .Up
			if in_grid && grid_leaves_text(ev, init.multiline) do break events_loop
			if pressed do tl.state.touch = false
			for action in ([?]Keybind_Name{.Copy, .Cut, .Paste, .Select_All}) {
				if ev.action != .Down || e.handled || !keybind_match(ev, action) do continue
				e.handled = true
				if text_entry_do(te, action) do moved = true
			}
			if e.handled do continue
			undo, redo := keybind_match(ev, .Undo), keybind_match(ev, .Redo)
			if pressed && (undo || redo) {
				e.handled = true
				reset_composition ||= composition != ""
				composition = ""
				h := te.history
				if h == nil || (undo && h.done == 0) || (!undo && h.done == len(h.steps)) do continue
				h.done += -1 if undo else 1
				h.closed = true
				step := h.steps[h.done if undo else h.done - 1]
				old, new := string(step.removed[:]), string(step.inserted[:])
				if undo do old, new = new, old
				size := len(text.buf) - len(old) + len(new)
				text_entry_replace(te, step.pos, step.pos + len(old), new, nil)
				moved = true
				if len(text.buf) != size {
					// The limit is lower than before, so the new text did not fit.
					text_history_clear(h)
				} else if undo {
					te.selection = step.selection
				}
				continue
			}
			if pressed && (ev.key == .Enter || ev.key == .Kp_Enter) {
				e.handled = true
				if init.multiline {
					text_entry_insert(te, "\n", .Typing)
					moved = true
				} else if ev.action == .Down {
					enter = true
					refresh()
				}
				continue
			}
			if pressed && (keybind_match(ev, .Next_Widget) || keybind_match(ev, .Prev_Widget)) {
				// Do it now, because the next events already belong to another widget.
				e.handled = true
				if keybind_match(ev, .Next_Widget) do focus_next(&e)
				else do focus_prev(&e)
				continue
			}

			Delete :: struct {
				bind, move: Keybind_Name,
			}
			deletes := [?]Delete {
				{.Delete_Char_Left, .Char_Left},
				{.Delete_Char_Right, .Char_Right},
				{.Delete_Word_Left, .Word_Left},
				{.Delete_Word_Right, .Word_Right},
				{.Delete_Line_Start, .Line_Start},
				{.Delete_Line_End, .Line_End},
			}
			for d in deletes {
				if !pressed || e.handled || !keybind_match(ev, d.bind) do continue
				e.handled = true
				moved = true
				kind := Text_Step_Kind.Other
				before := te.selection
				if start == end {
					if d.move == .Char_Left do kind = .Delete_Left
					if d.move == .Char_Right do kind = .Delete_Right
					text_entry_update_layout(te)
					text_cursor_move(tl, d.move)
					start, end = text_selection_range(te.selection)
				}
				te.selection = before // Undo returns to it.
				text_entry_replace(te, start, end, "", kind)
			}

			extend := ev.mods & {.Left_Shift, .Right_Shift} != {}
			for name in Keybind_Name.Char_Left ..= Keybind_Name.Text_End {
				if !pressed || e.handled || !keybind_match(ev, name) do continue
				// In a single line these keys move focus.
				if !init.multiline && !extend && (name == .Char_Up || name == .Char_Down) do continue
				e.handled = true
				moved = true
				if !extend && start != end && (name == .Char_Left || name == .Char_Right) {
					te.selection.cursor = start if name == .Char_Left else end
					te.selection.affinity = .After
					tl.state.goal_x = nil
				} else {
					text_entry_update_layout(te)
					text_cursor_move(tl, name)
				}
				if !extend do te.selection.anchor = te.selection.cursor
			}

			#partial switch ev.key {
			case .Escape:
			case .Up, .Down:
				if init.multiline do e.handled = true
			case .Page_Up, .Page_Down:
				pages := f32(-1 if ev.key == .Page_Up else 1)
				if pressed && scroll_by_user(&state.scroll, f64(pages * state.scroll.viewport_size.h), .Vertical) != 0 {
					e.handled = true
				} else if pressed && in_grid {
					break events_loop
				}
			case .F1 ..= .F24:
			case:
				// Shortcuts which are processed after this widget must not react to writing. The right Alt types symbols and
				// Windows reports it as Control with Alt.
				CONTROL :: Mods{.Left_Control, .Right_Control, .Left_Command, .Right_Command}
				is_shortcut := ev.mods & CONTROL != {} && ev.mods & {.Left_Alt, .Right_Alt} == {}
				for name in Keybind_Name.Copy ..= max(Keybind_Name) do if keybind_match(ev, name) do is_shortcut = false
				if !is_shortcut do e.handled = true
			}
		}
	}
	if tl.state.touch && !init.disabled {
		text_entry_update_layout(te)
		// The handle would cover suggestions.
		caret := suggestions == nil
		action := text_touch(tl, te.id, editable = true, password = init.password_char != 0, caret = caret)
		if a, ok := action.?; ok && text_entry_do(te, a) do moved = true
	}
	if te.selection != previous_selection {
		refresh()
		tl.state.set_primary = init.password_char == 0
	}
	text_layout_set_primary(tl)

	if te.changed && suggestions != nil {
		suggestions.text_changed = true
		suggestions.active = 0
	}
	if te.changed && te.history != nil {
		clear(&te.history.text)
		append(&te.history.text, string(text.buf[:]))
	}

	real_selection^ = {
		text_entry_convert(te, te.selection.anchor, to_shown = false),
		text_entry_convert(te, te.selection.cursor, to_shown = false),
		te.selection.affinity,
	}
	state.selection = real_selection^

	// From now on the text is only drawn, so it can contain something else.
	focused := focused_id() == te.id && !init.disabled
	if !focused do composition = ""
	if composition != "" {
		data_set_slice(te.id, "_composition", transmute([]u8)composition)
		font := options_font(tl.options)
		font.underline = 0.1
		shown := tl.text
		pos := te.selection.cursor
		selected := state.composition
		for &s in selected do s = text_clamp_position(composition, s)
		if init.password_char != 0 {
			for &s in selected do s = utf8.rune_count_in_string(composition[:s]) * utf8.rune_size(init.password_char)
			composition = text_entry_mask(te, composition)
		}
		text_entry_clear_layout(te)
		text_add(shown[:pos])
		text_add(composition, {font = font})
		text_add(shown[pos:])
		te.selection = {pos + selected[0], pos + selected[1], .After}
		text_layout_end_text(tl)
	} else {
		data_remove(te.id, "_composition")
		if len(tl.text) == 0 && init.placeholder != "" {
			text_entry_clear_layout(te)
			text_add(init.placeholder, {color_text = color_opacity(options_color(te.options, .Text), 0.65)})
			text_layout_end_text(tl)
		} else {
			text_entry_update_layout(te)
		}
	}

	cursor := text_cursor_rect(tl, te.selection.cursor, te.selection.affinity)
	content := widget_rect_scale(tl, .Content)
	if focused {
		r := rect_to_physical(content, cursor)
		s := 1 / w.natural_scale
		area := Rect_Natural{r.x * s, r.y * s, r.w * s, r.h * s}
		text_input_request({te.id, area, init.multiline, init.password_char != 0, reset_composition})
	}
	text_layout_finish(tl)
	if focused && te.selection.anchor == te.selection.cursor {
		// It can be slightly outside of the text.
		r := rect_to_physical(content, {cursor.x - 1, cursor.y, 2, cursor.h})
		rect_fill(r, {}, options_theme(te.options).focus, fade = 1)
	}

	if moved || state.scroll_to_cursor {
		// Use the new size of the text, otherwise the cursor at its end could not be reached.
		info := &state.scroll
		previous_size := info.virtual_size
		if area.modes[.Horizontal] == .Auto do info.virtual_size.w = f64(area.next_size.w)
		if area.modes[.Vertical] == .Auto do info.virtual_size.h = f64(area.next_size.h)
		if info.virtual_size != previous_size do refresh()
		for dir in Direction do scroll_by(info, 0, dir)
		scroll_to_rect(rect_to_physical(content, rect_outset(cursor, padding)))
	}
	state.scroll_to_cursor = moved
	scroll_area_end(area)
	widget_finish(te)
	parent_reset(te)
	if !init.disabled do widget_draw_focus(te)
	return te.changed, enter
}

// Replaces the whole text and moves the cursor to its end, as if the user wrote it. So the user can undo it, unlike
// changes made directly in the builder. Pass Widget_Data received by data_out from the text_entry with the text.
//
// Characters which the user cannot write are left out and text over the limit is cut off. Nothing changes when all
// characters are left out. Returns whether the text changed.
text_entry_set :: proc(entry: ^Widget_Data, text: ^strings.Builder, value: string) -> (changed: bool) {
	state := data_get_ptr_default(entry.id, "_text_entry", Text_Entry_State{})
	old := strings.clone(string(text.buf[:]), frame_allocator())
	allowed := string(data_get_slice(entry.id, "_allowed", u8) or_else nil) if state.has_allowed else ""
	// The value can be a part of the old text.
	added := strings.clone(text_entry_clean(value, !state.single_line, allowed), frame_allocator())
	if added == "" && value != "" do return false
	limit := state.limit if state.limit > 0 else max(int)
	// Buffers with a fixed size cannot grow.
	needed := min(len(added), limit)
	if needed > cap(text.buf) do reserve(&text.buf, needed)
	size := min(needed, cap(text.buf))
	for size > 0 && size < len(added) && !utf8.rune_start(added[size]) do size -= 1
	added = added[:size]
	if added == old do return false
	clear(&text.buf)
	append(&text.buf, added)
	if !state.is_password {
		h := text_history_of(entry.id)
		if string(h.text[:]) != old do text_history_clear(h)
		text_history_add(h, .Other, 0, old, added, state.selection)
		clear(&h.text)
		append(&h.text, added)
	}
	state.selection = {len(added), len(added), .After}
	state.selection_is_new = true
	state.scroll_to_cursor = true
	refresh()
	return true
}

// Leaves out characters which the user cannot write. The result can be a part of the text. Empty allowed means all.
@(private = "file")
text_entry_clean :: proc(text: string, multiline: bool, allowed: string) -> string {
	// Windows ends lines by both characters.
	cleaned, _ := strings.remove_all(text, "\r", frame_allocator())
	if !multiline do cleaned, _ = strings.remove_all(cleaned, "\n", frame_allocator())
	if allowed == "" do return cleaned
	b := strings.builder_make(0, len(cleaned), frame_allocator())
	for c in cleaned do if strings.contains_rune(allowed, c) do strings.write_rune(&b, c)
	return strings.to_string(b)
}

// Converts a position between the real and the shown text.
@(private = "file")
text_entry_convert :: proc(te: ^Text_Entry_Widget, pos: int, to_shown: bool) -> int {
	text := string(te.text.buf[:])
	if te.init.password_char == 0 do return text_clamp_position(text, pos)
	mask_size := utf8.rune_size(te.init.password_char)
	if to_shown do return utf8.rune_count_in_string(text[:text_clamp_position(text, pos)]) * mask_size
	real := 0
	for _ in 0 ..< pos / mask_size {
		_, size := utf8.decode_rune(text[real:])
		real += size
	}
	return real
}

@(private = "file")
text_entry_mask :: proc(te: ^Text_Entry_Widget, text: string) -> string {
	mask, size := utf8.encode_rune(te.init.password_char)
	return strings.repeat(string(mask[:size]), utf8.rune_count_in_string(text), frame_allocator())
}

// Call it after every change of the text.
@(private = "file")
text_entry_update_shown :: proc(te: ^Text_Entry_Widget) {
	tl := te.layout
	text_entry_clear_layout(te)
	text := string(te.text.buf[:])
	if te.init.password_char != 0 do text = text_entry_mask(te, text)
	if text != "" do text_run_add(tl, &tl.options)
	tl.text = text
	te.layout_stale = true
}

@(private = "file")
text_entry_clear_layout :: proc(te: ^Text_Entry_Widget) {
	tl := te.layout
	tl.text = ""
	clear(&tl.buffer)
	clear(&tl.runs)
	clear(&tl.run_options)
	tl.matched, tl.matched_runs = 0, 0
}

@(private = "file")
text_entry_update_layout :: proc(te: ^Text_Entry_Widget) {
	if !te.layout_stale do return
	te.layout_stale = false
	text_layout_end_text(te.layout)
}

// Action must be Copy, Cut, Paste or Select_All. Returns whether the cursor should be visible after it.
@(private = "file")
text_entry_do :: proc(te: ^Text_Entry_Widget, action: Keybind_Name) -> (moved: bool) {
	start, end := text_selection_range(te.selection)
	#partial switch action {
	case .Copy, .Cut:
		if start == end || te.init.password_char != 0 do return false
		clipboard_set(string(te.text.buf[start:end]))
		if action == .Copy do return false
		text_entry_replace(te, start, end, "")
	case .Paste:
		text_entry_insert(te, clipboard_get())
	case .Select_All:
		te.selection = {0, len(te.layout.text), .After}
		return false
	}
	return true
}

// Replaces the selection. Leaves out characters which cannot be in the text.
@(private = "file")
text_entry_insert :: proc(te: ^Text_Entry_Widget, text: string, kind := Text_Step_Kind.Other) {
	if text == "" do return
	cleaned := text_entry_clean(text, te.init.multiline, te.init.allowed_characters)
	// Keep the selection.
	if cleaned == "" && te.init.allowed_characters != "" do return
	start, end := text_selection_range(te.selection)
	text_entry_replace(te, start, end, cleaned, kind)
}

// Start and end are in the shown text. The cursor is then after the new text, which is shortened when there is not
// enough space. The change can be undone unless kind is nil.
@(private = "file")
text_entry_replace :: proc(
	te: ^Text_Entry_Widget,
	start, end: int,
	text: string,
	kind: Maybe(Text_Step_Kind) = .Other,
) {
	buf := &te.text.buf
	real_start := text_entry_convert(te, start, to_shown = false)
	real_end := text_entry_convert(te, end, to_shown = false)
	old_len := len(buf)
	kept := old_len - (real_end - real_start)
	limit := te.init.limit if te.init.limit > 0 else max(int)
	needed := min(kept + len(text), limit)
	// Buffers with a fixed size cannot grow.
	if needed > cap(buf^) do reserve(buf, min(max(needed, 2 * cap(buf^)), limit))
	added := text[:clamp(min(cap(buf^), limit) - kept, 0, len(text))]
	for len(added) > 0 && len(added) < len(text) && !utf8.rune_start(text[len(added)]) do added = added[:len(added) - 1]
	if real_start == real_end && added == "" {
		// The buffer could be moved.
		text_entry_update_shown(te)
		return
	}

	if k, ok := kind.?; ok && te.init.password_char == 0 {
		if te.history == nil do te.history = text_history_of(te.id)
		text_history_add(te.history, k, real_start, string(buf[real_start:real_end]), added, te.selection)
	}

	new_len := kept + len(added)
	resize(buf, max(old_len, new_len))
	copy(buf[real_start + len(added):], buf[real_end:old_len])
	copy(buf[real_start:], added)
	resize(buf, new_len)
	te.changed = true
	text_entry_update_shown(te)
	pos := text_entry_convert(te, real_start + len(added), to_shown = true)
	// Stay at the end of a broken line after writing a space there.
	te.selection = {pos, pos, .Before if added != "" else .After}
	te.layout.state.goal_x = nil
	refresh()
}
