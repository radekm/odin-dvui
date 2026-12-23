package dvui

import "base:runtime"

Popup_Init :: struct {
	// Widget to which it belongs, for example a button. The popup is below it or, when there is not enough space, above
	// it. Nil means the middle of the current subwindow.
	from: Maybe(Rect_Physical),
}

// Shows its children over other widgets until the user clicks elsewhere or presses Escape, which changes open to false:
//
//     button: dvui.Widget_Data
//     if dvui.button("Volume", opts = {data_out = &button}) do show_volume = true
//     if dvui.popup(&show_volume, {from = dvui.widget_rect_scale(&button, .Border).r}) {
//         dvui.slider(&volume)
//     }
//
// - The click which closes it does nothing else.
// - It takes keyboard focus. After closing, focus returns to the widget which had it before.
// - Children are placed below each other and can be scrolled when they do not fit into the operating system window.
// - The application can close it by changing open. Inside of it, menu_close does the same.
@(require_results)
@(deferred_in_out = popup_end_of_block)
popup :: proc(open: ^bool, init: Popup_Init = {}, opts: Options = {}, loc := #caller_location) -> (shown: bool) {
	return popup_begin(open, init, opts, loc) != nil
}

@(private)
popup_end_of_block :: proc(_: ^bool, _: Popup_Init, _: Options, loc: runtime.Source_Code_Location, shown: bool) {
	if shown do floating_menu_end_of_block(loc)
}

// Like popup, but it must be ended by floating_menu_end unless the result is nil.
@(require_results)
popup_begin :: proc(
	open: ^bool,
	init: Popup_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Floating_Menu {
	if !open^ do return nil
	owner := new(Menu_State, frame_allocator())
	owner.open = parent_get().id
	from, has_from := init.from.?
	if !has_from do from = current_window().current_subwindow.rect
	o := options_override({name = "Popup"}, opts)
	avoid := Place_Avoid.Vertical if has_from else .None
	return floating_menu_begin({owner = owner, popup_open = open}, from, avoid, o, loc, center = !has_from)
}
