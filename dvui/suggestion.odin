package dvui

import "base:runtime"

Suggestion_Init :: struct {
	no_open_on_focus: bool, // Do not open it when the entry gets keyboard focus.
	no_open_on_text:  bool, // Do not open it when the user changes the text.
}

// Stored under the ID of the text entry, which also processes keys for it.
@(private)
Suggestion_State :: struct {
	using menu:       Menu_State, // Active is the highlighted item.
	shown:            bool, // The application called suggestion after the last text_entry.
	text_changed:     bool, // By the user since the last call of suggestion.
	was_focused:      bool,
	empty:            bool, // There is nothing in the menu, so it is not visible.
	group:            Id, // Focus group with items.
	chosen:           Id, // The item was chosen by the keyboard.
	scroll_to_active: bool,
}

// Menu below a text_entry which helps the user to write the text:
//
//     entry: dvui.Widget_Data
//     dvui.text_entry(&city, opts = {data_out = &entry})
//     if dvui.suggestion(&entry) {
//         for name, i in cities {
//             if !strings.has_prefix(name, strings.to_string(city)) do continue
//             if dvui.menu_item(name, opts = {id_extra = i}) do dvui.text_entry_set(&entry, &city, name)
//         }
//     }
//
// - Call it after the entry, always when the entry is shown.
// - It opens when the entry gets keyboard focus, when the text changes and, unless the entry has more lines, after
//   pressing an arrow up or down.
// - Focus stays in the entry. Arrows choose an item and Enter confirms it. When no item is highlighted, Enter works as
//   if the menu was not there.
// - The menu is not visible when the block does not make any widget.
@(require_results)
@(deferred_in_out = suggestion_end_of_block)
suggestion :: proc(
	entry: ^Widget_Data,
	init: Suggestion_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	open: bool,
) {
	return suggestion_begin(entry, init, opts, loc) != nil
}

@(private)
suggestion_end_of_block :: proc(
	_: ^Widget_Data,
	_: Suggestion_Init,
	_: Options,
	loc: runtime.Source_Code_Location,
	open: bool,
) {
	if open do floating_menu_end_of_block(loc)
}

// Like suggestion, but it must be ended by floating_menu_end unless the result is nil.
@(require_results)
suggestion_begin :: proc(
	entry: ^Widget_Data,
	init: Suggestion_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Floating_Menu {
	state := data_get_ptr_default(entry.id, "_suggestion", Suggestion_State{})
	focused := focused_id() == entry.id
	wants_open := state.text_changed && !init.no_open_on_text
	wants_open ||= !state.was_focused && !init.no_open_on_focus
	if focused && wants_open && state.open == 0 do state.open, state.active = entry.id, 0
	if !focused do state.open = 0
	state.shown, state.text_changed, state.was_focused = true, false, focused
	if state.open == 0 do return nil

	o := options_override({name = "Suggestion", theme = entry.options.theme, font = entry.options.font}, opts)
	// Entries in a loop do not need different id_extra here.
	if o.id_extra == 0 do o.id_extra = int(entry.id)
	if o.min_size_content == nil {
		edge := f32(2 * (FLOATING_MENU_BORDER + FLOATING_MENU_PADDING))
		o.min_size_content = Size{widget_rect(entry, .Border).w - edge, 20}
	}
	from := widget_rect_scale(entry, .Border).r
	return floating_menu_begin({owner = &state.menu, suggestion = state}, from, .Vertical, o, loc)
}

// Called by the text entry with its ID. Returns whether the key was used.
@(private)
suggestion_process_key :: proc(s: ^Suggestion_State, entry: Id, e: Key_Event, multiline: bool) -> bool {
	if e.action == .Up do return false
	visible := s.open != 0 && !s.empty
	#partial switch e.key {
	case .Up, .Down:
		direction := arrow_direction(e) or_break
		if !visible {
			// In more lines they move the cursor.
			if multiline do return false
			if s.open == 0 do s.active = 0
			s.open = entry
			refresh()
			return true
		}
		// The user saw items from the previous frame. After the last one no item is highlighted.
		stops := current_window().previous_tab_stops[:]
		group := tab_stop_index(stops, s.group)
		if group == -1 do return true
		tab_direction := Tab_Direction.Forward if direction.y > 0 else .Backward
		next := tab_stop_find(stops, stops[group].subwindow, tab_stop_index(stops, s.active), group, tab_direction)
		s.active = stops[next].id if next != -1 else 0
		s.scroll_to_active = true
		refresh()
		return true
	case .Escape:
		s.open = 0
		if visible do refresh()
		return visible
	case .Enter, .Kp_Enter:
		if visible && s.active != 0 && e.action == .Down {
			s.chosen = s.active
			refresh()
			return true
		}
		s.open = 0
	}
	return false
}
