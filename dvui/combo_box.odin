package dvui

import "core:strings"

Combo_Box_Init :: struct {
	entry:      Text_Entry_Init, // Settings of the text. Its space_after is not used.
	// Receives in each frame the index of the entry which the user has just chosen. Otherwise it is nil.
	chosen_out: ^Maybe(int),
}

// Like text_entry, but it has a button which shows a menu with texts to choose from:
//
//     if dvui.combo_box(&font_size, {"10", "12", "14"}) do update_font(strings.to_string(font_size))
//
// The user can also write any other text. Arrows up and down open the menu too. Use suggestion for a menu which
// opens during writing.
combo_box :: proc(
	text: ^strings.Builder,
	entries: []string,
	init: Combo_Box_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
	enter: bool,
) #optional_ok {
	o := options_override({name = "Combo_Box"}, opts)
	id := id_get(o.id_extra, loc)
	state := data_get_ptr_default(id, "_suggestion", Suggestion_State{})
	// The button is drawn over the entry, so it needs its place from the previous frame to get events first.
	button := data_get(id, "_button", Rect_Physical)
	hovered := false
	for &e in events() {
		ev := e.kind.(Mouse_Event) or_continue
		// The user can be selecting the text.
		if init.entry.disabled || e.target != 0 || !event_match(&e, id, button) do continue
		#partial switch ev.action {
		case .Focus:
			e.handled = true
			focus_set(id, &e)
		case .Press:
			if !button_is_primary(ev.button) do break
			e.handled = true
			state.open = id if state.open == 0 else 0
			state.active = 0
			refresh()
		case .Position:
			hovered = true
			cursor_set(.Arrow)
		}
	}

	entry_init := init.entry
	PADDING :: 4
	size := font_text_height(options_font(o)) + 2 * PADDING
	entry_init.space_after = size + 4
	wd: Widget_Data
	o.data_out = &wd
	changed, enter = text_entry(text, entry_init, o, loc)
	if opts.data_out != nil do opts.data_out^ = wd

	r := widget_rect(&wd, .Background)
	r = place_in(rect_inset_all(r, 2), {size, size}, .None, {1, 0.5})
	button_rs := rect_to_rect_scale(wd.rect_scale, rect_offset(r, -rect_top_left(wd.rect)))
	data_set(id, "_button", button_rs.r)
	if widget_visible(&wd) {
		look := Options {
			style = .Control,
			theme = o.theme,
		}
		if init.entry.disabled do look = options_disabled(look)
		corners := corner_rect_finalize(CORNER_RECT_DEFAULT, options_theme(o).corner)
		fade := hover_fade(id, hovered)
		fill := paint_lerp(options_paint(look, .Fill), options_paint(look, .Fill_Hover), fade)
		rect_fill(button_rs.r, corner_rect_to_physical(corners, button_rs.s), fill, fade = 1)
		render_ninepatch(options_ninepatch(look, .Fill)^, button_rs, loc)
		draw_arrow_down(rect_inset_all(button_rs.r, PADDING * button_rs.s), options_paint(look, .Text))
	}

	if init.chosen_out != nil do init.chosen_out^ = nil
	if suggestion(&wd, {no_open_on_focus = true, no_open_on_text = true}) {
		for entry, i in entries {
			if !menu_item(entry, opts = {id_extra = i}) do continue
			if init.chosen_out != nil do init.chosen_out^ = i
			if entry == strings.to_string(text^) do continue
			text_entry_set(&wd, text, entry)
			changed = true
		}
	}
	return
}
