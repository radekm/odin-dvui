package dvui

import "base:runtime"
import "core:strings"
import "core:sync"

Dialog_Response :: enum {
	None, // The dialog is not shown or the user has not chosen yet.
	Cancel, // Also the closing button in the header and Escape.
	Ok,
}

Dialog_Init :: struct {
	ok:             string, // Text of the button. The default is "Ok".
	cancel:         string, // There is no such button when it is empty.
	// Which button has keyboard focus at the beginning. The default is Ok.
	default_button: Maybe(Dialog_Response),
	not_modal:      bool, // The user can use other widgets while the dialog is shown.
}

Dialog_Add_Init :: struct {
	using dialog:     Dialog_Init,
	max_size_content: Maybe(Size), // The default is Size{400, UNLIMITED}.
	// Called in the thread with GUI when the user closes the dialog. Never gets None. It is called at the end of
	// the frame, so it must not make widgets, but it can add another dialog.
	on_close:         proc(response: Dialog_Response, user_data: rawptr),
	user_data:        rawptr, // Passed to on_close.
	// Required outside of a frame and in other threads. Nil means the current window.
	window:           ^Window,
}

// Dialogs added by dialog_add.
@(private)
Dialogs :: struct {
	mutex: sync.Mutex, // Only for added.
	added: [dynamic]Dialog, // They can come from any thread.
	shown: [dynamic]Dialog,
	count: int, // How many were shown since the beginning.
}

@(private)
Dialog :: struct {
	init:           Dialog_Add_Init,
	title, message: string,
	center_on:      Maybe(Rect),
	number:         int, // Different for each dialog.
}

// Shows a window with a message while open is true. The user closes it by a button, which changes open to false and
// returns the response:
//
//     if dvui.button("Delete") do confirm = true
//     if dvui.dialog(&confirm, "Delete", "Do you want to delete it?", {cancel = "Cancel"}) == .Ok {
//         delete_file()
//     }
//
// - Options belong to the window, see floating_window. Long messages are broken into lines and scrolled, set
//   max_size_content to change the limits.
// - Use dialog_add when there is nowhere to keep open. Use floating_window for other content.
dialog :: proc(
	open: ^bool,
	title, message: string,
	init: Dialog_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	response: Dialog_Response,
) {
	if !open^ do return .None
	response = dialog_window(title, message, init, nil, opts, loc)
	if response != .None do open^ = false
	return
}

// Shows a dialog until the user closes it. Unlike dialog, it is called only once and it can be called from any thread:
//
//     dvui.dialog_add("Error", "The file cannot be saved.")
//
// - Texts are copied.
// - When more dialogs are added, all of them are shown. The last one is on the top.
// - on_close is not called for dialogs which are still shown when the window is destroyed.
dialog_add :: proc(title, message: string, init: Dialog_Add_Init = {}, loc := #caller_location) {
	allocator := runtime.heap_allocator()
	d := Dialog {
		init    = init,
		title   = strings.clone(title, allocator),
		message = strings.clone(message, allocator),
	}
	d.init.ok = strings.clone(init.ok, allocator)
	d.init.cancel = strings.clone(init.cancel, allocator)
	w := init.window
	if w == nil {
		w = current_window(loc)
		s := w.current_subwindow
		if s != w.subwindows[0] && !rect_empty(s.rect) do d.center_on = rect_from_physical(w.rect_scale, s.rect)
	}
	if sync.guard(&w.dialogs.mutex) do append(&w.dialogs.added, d)
	if init.window == nil do refresh()
	else do window_wake(w)
}

// Shows dialogs made by dialog_add. Call it at the end of the frame.
@(private)
dialogs_show :: proc(w: ^Window) {
	dialogs := &w.dialogs
	if sync.guard(&dialogs.mutex) {
		for d in dialogs.added {
			dialogs.count += 1
			append(&dialogs.shown, d)
			dialogs.shown[len(dialogs.shown) - 1].number = dialogs.count
		}
		clear(&dialogs.added)
	}
	for i := 0; i < len(dialogs.shown); {
		d := dialogs.shown[i]
		opts := Options {
			id_extra         = d.number,
			max_size_content = d.init.max_size_content,
		}
		response := dialog_window(d.title, d.message, d.init, d.center_on, opts, #location())
		if response == .None {
			i += 1
			continue
		}
		ordered_remove(&dialogs.shown, i)
		if d.init.on_close != nil do d.init.on_close(response, d.init.user_data)
		dialog_free(d)
	}
}

@(private)
dialogs_destroy :: proc(dialogs: ^Dialogs) {
	for d in dialogs.added do dialog_free(d)
	for d in dialogs.shown do dialog_free(d)
	delete(dialogs.added)
	delete(dialogs.shown)
}

@(private = "file")
dialog_free :: proc(d: Dialog) {
	allocator := runtime.heap_allocator()
	delete(d.title, allocator)
	delete(d.message, allocator)
	delete(d.init.ok, allocator)
	delete(d.init.cancel, allocator)
}

@(private = "file")
dialog_window :: proc(
	title, message: string,
	init: Dialog_Init,
	center_on: Maybe(Rect),
	opts: Options,
	loc: runtime.Source_Code_Location,
) -> (
	response: Dialog_Response,
) {
	defaults := Options {
		name             = "Dialog",
		max_size_content = Size{400, UNLIMITED},
	}
	f := floating_window_begin({modal = !init.not_modal, center_on = center_on}, options_override(defaults, opts), loc)
	defer floating_window_end(f)
	open := true
	window_header(title, &open)
	if !open do response = .Cancel

	// Buttons are before the message, so there is always enough space for them.
	if box({dir = .Horizontal}, {gravity_x = 1, gravity_y = 1, margin = rect_all(4)}) {
		appeared := min_size_get(parent_get().id) == nil
		buttons := [2]Dialog_Response{.Cancel, .Ok}
		if current_window().button_order == .Ok_Cancel do buttons = {.Ok, .Cancel}
		for kind in buttons {
			text := init.cancel
			if kind == .Ok do text = init.ok if init.ok != "" else "Ok"
			if text == "" do continue
			wd: Widget_Data
			if button(text, opts = {id_extra = int(kind), data_out = &wd}) && response == .None do response = kind
			if appeared && kind == (init.default_button.? or_else .Ok) do focus_set(wd.id)
		}
	}
	if scroll_area({}, {expand = .Both, style = .Window}) {
		if text_layout({}, {expand = .Horizontal, background = false}) do text_add(message)
	}

	for &e in events() {
		ev := e.kind.(Key_Event) or_continue
		if e.handled || ev.action != .Down || ev.key != .Escape do continue
		// It works also after a click on an empty place, when no widget has focus.
		in_empty_place := e.target == 0 && current_window().focused_subwindow.id == f.id
		if !in_empty_place && !focus_is_inside(f, e.target) do continue
		e.handled = true
		if response == .None do response = .Cancel
	}
	if response != .None do refresh()
	return
}
