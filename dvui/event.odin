package dvui

import "core:mem/virtual"
import "core:strings"
import "core:time"

// Input from the user. Events are added by window_add procedures between frames and widgets process them
// in the next frame:
//
//     for &e in dvui.events() {
//         if !dvui.event_match(&e, &wd) do continue
//         switch ev in e.kind {
//         case dvui.Mouse_Event:
//             ...
//             e.handled = true
//         case dvui.Key_Event:
//             ...
//         }
//     }
Event :: struct {
	kind:       Event_Kind,
	handled:    bool, // Set it to hide the event from other widgets.
	// Widget with keyboard focus or mouse capture. Zero means none.
	target:     Id,
	// Which one was under the mouse. Zero for events from the keyboard.
	subwindow:  Id,
	index:      int, // In the result of events.
	// The last widget for which event_match was true. When the event is handled, it is usually the one which did it.
	matched_by: Id,
}

Event_Kind :: union #no_nil {
	Mouse_Event,
	Wheel_Event,
	Key_Event,
	Text_Event,
}

Mouse_Action :: enum {
	// Comes right before Press of the left button or a finger. The widget should get keyboard focus.
	Focus,
	Press,
	Release,
	Motion,
	// The last event in every frame. It has the final position, so it is useful for hovering. Do not mark it
	// as handled, except for hiding hovering from other widgets. After releasing a finger it is outside of the window.
	Position,
}

Mouse_Event :: struct {
	action: Mouse_Action,
	button: Mouse_Button, // None for motion of the mouse.
	mods:   Mods,
	pos:    Point_Physical,
	delta:  Point_Physical, // Change of the position. Only for Motion.
}

// Belongs to widgets under the mouse even when another widget has captured it.
Wheel_Event :: struct {
	dir:    Direction,
	mods:   Mods,
	pos:    Point_Physical,
	amount: f32, // In logical units. Positive amount scrolls down or right.
}

// Fingers on a touch screen are also buttons.
Mouse_Button :: enum {
	None,
	Left,
	Right,
	Middle,
	Back,
	Forward,
	Other,
	Touch_0,
	Touch_1,
	Touch_2,
	Touch_3,
	Touch_4,
	Touch_5,
	Touch_6,
	Touch_7,
	Touch_8,
	Touch_9,
}

Mouse_Buttons :: distinct bit_set[Mouse_Button]

// Buttons which click widgets.
MOUSE_BUTTONS_PRIMARY :: Mouse_Buttons {
	.Left,
	.Touch_0,
	.Touch_1,
	.Touch_2,
	.Touch_3,
	.Touch_4,
	.Touch_5,
	.Touch_6,
	.Touch_7,
	.Touch_8,
	.Touch_9,
}

Cursor :: enum {
	Arrow,
	Text,
	Wait,
	Progress, // Busy, but the user can continue.
	Crosshair,
	Resize_NW_SE,
	Resize_NE_SW,
	Resize_W_E,
	Resize_N_S,
	Move,
	Not_Allowed,
	Hand,
	Hidden,
}

Key_Action :: enum {
	Down,
	Repeat, // The key is held.
	Up,
}

Key_Event :: struct {
	key:    Key,
	action: Key_Action,
	mods:   Mods,
}

// Text written by the user. It comes only when a widget calls text_input_request in every frame.
Text_Event :: struct {
	text:      string, // Valid until the end of the frame.
	// The text is not final, because the user is still choosing its characters. For example after pressing a dead key
	// or when writing Japanese. Show it at the cursor until the next Text_Event. Empty text cancels it.
	composing: bool,
	selected:  [2]int, // Part of the composed text. The cursor is there when it is empty.
}

// On macOS Alt is the option key.
Mod :: enum {
	Left_Shift,
	Right_Shift,
	Left_Control,
	Right_Control,
	Left_Alt,
	Right_Alt,
	Left_Command,
	Right_Command,
	Alt_Gr,
}

Mods :: distinct bit_set[Mod]

// They change the meaning of a click.
@(private)
COMMAND_MODS :: Mods{.Left_Command, .Right_Command} when ODIN_OS == .Darwin else Mods{.Left_Control, .Right_Control}

// Names of letters and symbols depend on the keyboard layout.
Key :: enum {
	Unknown,
	A, B, C, D, E, F, G, H, I, J, K, L, M, N, O, P, Q, R, S, T, U, V, W, X, Y, Z,
	N0, N1, N2, N3, N4, N5, N6, N7, N8, N9,
	F1, F2, F3, F4, F5, F6, F7, F8, F9, F10, F11, F12,
	F13, F14, F15, F16, F17, F18, F19, F20, F21, F22, F23, F24,
	Kp_0, Kp_1, Kp_2, Kp_3, Kp_4, Kp_5, Kp_6, Kp_7, Kp_8, Kp_9,
	Kp_Divide, Kp_Multiply, Kp_Subtract, Kp_Add, Kp_Decimal, Kp_Equal, Kp_Enter,
	Enter, Escape, Tab, Space, Backspace, Insert, Delete, Home, End, Page_Up, Page_Down,
	Left, Right, Up, Down,
	Left_Shift, Right_Shift, Left_Control, Right_Control, Left_Alt, Right_Alt, Left_Command, Right_Command, Alt_Gr,
	Menu, Num_Lock, Caps_Lock, Scroll_Lock, Print, Pause,
	Minus, Equal, Left_Bracket, Right_Bracket, Backslash, Semicolon, Apostrophe, Comma, Period, Slash, Grave,
	Exclaim, Dollar, Asterisk, Colon, Less, Plus,
}

// Nil modifiers can be in any state. Unknown key means that the bind is not used.
Keybind :: struct {
	key:                         Key,
	shift, control, alt, command: Maybe(bool),
}

// Actions which widgets do after pressing a key.
Keybind_Name :: enum {
	Activate, // Clicks the focused widget.
	Close_Tab, // Closes the focused tab which has a cross.
	Next_Widget,
	Prev_Widget,
	Zoom_In, // Changes the field zoom in Window.
	Zoom_Out,
	Copy,
	Cut,
	Paste,
	Undo,
	Redo,
	Select_All,
	// The following ones move the cursor in a text. With Shift they extend the selection, so do not set shift
	// in their binds.
	Char_Left,
	Char_Right,
	Char_Up,
	Char_Down,
	Word_Left,
	Word_Right,
	Line_Start,
	Line_End,
	Text_Start,
	Text_End,
	// The following ones delete the selection or, when it is empty, the text between the cursor and another place.
	Delete_Char_Left,
	Delete_Char_Right,
	Delete_Word_Left,
	Delete_Word_Right,
	Delete_Line_Start,
	Delete_Line_End,
}

// Each action can have two binds.
Keybinds :: [Keybind_Name][2]Keybind

when ODIN_OS == .Darwin {
	KEYBINDS_DEFAULT :: Keybinds {
		.Activate = {
			{key = .Enter, control = false, alt = false, command = false},
			{key = .Space, control = false, alt = false, command = false},
		},
		.Close_Tab = {{key = .Delete, shift = false, control = false, alt = false, command = false}, {}},
		.Next_Widget = {{key = .Tab, shift = false, control = false, alt = false, command = false}, {}},
		.Prev_Widget = {{key = .Tab, shift = true, control = false, alt = false, command = false}, {}},
		.Zoom_In = {{key = .Equal, command = true, alt = false}, {key = .Plus, command = true, alt = false}},
		.Zoom_Out = {{key = .Minus, command = true, alt = false}, {}},
		.Copy = {{key = .C, command = true}, {}},
		.Cut = {{key = .X, command = true}, {}},
		.Paste = {{key = .V, command = true}, {}},
		.Undo = {{key = .Z, shift = false, command = true}, {}},
		.Redo = {{key = .Z, shift = true, command = true}, {}},
		.Select_All = {{key = .A, command = true}, {}},
		.Char_Left = {{key = .Left, alt = false, command = false}, {}},
		.Char_Right = {{key = .Right, alt = false, command = false}, {}},
		.Char_Up = {{key = .Up, command = false}, {}},
		.Char_Down = {{key = .Down, command = false}, {}},
		.Word_Left = {{key = .Left, alt = true, command = false}, {}},
		.Word_Right = {{key = .Right, alt = true, command = false}, {}},
		.Line_Start = {{key = .Left, command = true}, {}},
		.Line_End = {{key = .Right, command = true}, {}},
		.Text_Start = {{key = .Up, command = true}, {}},
		.Text_End = {{key = .Down, command = true}, {}},
		.Delete_Char_Left = {{key = .Backspace, alt = false, command = false}, {}},
		.Delete_Char_Right = {{key = .Delete, alt = false, command = false}, {}},
		.Delete_Word_Left = {{key = .Backspace, alt = true, command = false}, {}},
		.Delete_Word_Right = {{key = .Delete, alt = true, command = false}, {}},
		.Delete_Line_Start = {{key = .Backspace, command = true}, {}},
		.Delete_Line_End = {{key = .Delete, command = true}, {}},
	}
} else {
	// Right Alt with a letter types symbols on many keyboards and Windows reports it as Control with Alt.
	KEYBINDS_DEFAULT :: Keybinds {
		.Activate = {
			{key = .Enter, control = false, alt = false, command = false},
			{key = .Space, control = false, alt = false, command = false},
		},
		.Close_Tab = {{key = .Delete, shift = false, control = false, alt = false, command = false}, {}},
		.Next_Widget = {{key = .Tab, shift = false, control = false, alt = false, command = false}, {}},
		.Prev_Widget = {{key = .Tab, shift = true, control = false, alt = false, command = false}, {}},
		.Zoom_In = {{key = .Equal, control = true, alt = false}, {key = .Plus, control = true, alt = false}},
		.Zoom_Out = {{key = .Minus, control = true, alt = false}, {}},
		.Copy = {{key = .C, control = true, alt = false}, {key = .Insert, shift = false, control = true, alt = false}},
		.Cut = {{key = .X, control = true, alt = false}, {key = .Delete, shift = true, control = false}},
		.Paste = {{key = .V, control = true, alt = false}, {key = .Insert, shift = true, control = false}},
		.Undo = {{key = .Z, shift = false, control = true, alt = false}, {}},
		.Redo = {{key = .Y, control = true, alt = false}, {key = .Z, shift = true, control = true, alt = false}},
		.Select_All = {{key = .A, control = true, alt = false}, {}},
		.Char_Left = {{key = .Left, control = false}, {}},
		.Char_Right = {{key = .Right, control = false}, {}},
		.Char_Up = {{key = .Up}, {}},
		.Char_Down = {{key = .Down}, {}},
		.Word_Left = {{key = .Left, control = true}, {}},
		.Word_Right = {{key = .Right, control = true}, {}},
		.Line_Start = {{key = .Home, control = false}, {}},
		.Line_End = {{key = .End, control = false}, {}},
		.Text_Start = {{key = .Home, control = true}, {}},
		.Text_End = {{key = .End, control = true}, {}},
		.Delete_Char_Left = {{key = .Backspace, control = false}, {}},
		.Delete_Char_Right = {{key = .Delete, shift = false, control = false}, {}},
		.Delete_Word_Left = {{key = .Backspace, shift = false, control = true}, {}},
		.Delete_Word_Right = {{key = .Delete, shift = false, control = true}, {}},
		.Delete_Line_Start = {{key = .Backspace, shift = true, control = true}, {}},
		.Delete_Line_End = {{key = .Delete, shift = true, control = true}, {}},
	}
}

// The mouse with all its buttons is one pointer and each finger is another one.
@(private)
Pointer :: struct {
	pos:               Point_Physical,
	pressed:           bool, // Only for fingers. False when GUI ignores the press.
	buttons:           Mouse_Buttons, // All which are pressed.
	gui:               bool, // The first of them was pressed over GUI. Only valid when some is pressed.
	press_pos:         Point_Physical, // Where the capture started.
	captured_by:       Id, // Widget which gets all events of the pointer. Zero means none.
	capture_button:    Mouse_Button, // Which one started the capture.
	capture_rect:      Rect_Physical, // Border rect of that widget.
	capture_subwindow: Id, // Of that widget.
	capture_seen:      bool, // The widget was shown in this frame.
	dragged:           bool, // See mouse_dragged.
	// The following fields are only for fingers.
	holding:           bool, // The finger has not moved since it was pressed.
	hold_start:        time.Duration, // In the same time as frame_time in Window.
	hold_pos:          Point_Physical,
	hold_subwindow:    Id,
	hold_missed:       bool, // It was held long enough in the previous frame, but no context_menu has opened.
	hold_owner:        Id, // Text which reacts to holding, so context_menu around it must not. Zero means none.
}

@(private)
POINTER_COUNT :: 1 + int(Mouse_Button.Touch_9) - int(Mouse_Button.Touch_0) + 1

// How far a pointer must move in natural units to be dragging instead of clicking.
@(private)
DRAG_THRESHOLD :: 3

@(private)
OUTSIDE_OF_WINDOW :: Point_Physical{-1, -1}

@(private)
pointer_index :: proc(button: Mouse_Button) -> int {
	return max(0, int(button) - int(Mouse_Button.Touch_0) + 1)
}

@(require_results)
button_is_touch :: proc(button: Mouse_Button) -> bool {
	return button >= .Touch_0
}

@(require_results)
button_is_primary :: proc(button: Mouse_Button) -> bool {
	return button in MOUSE_BUTTONS_PRIMARY
}

// Whether GUI is at the position. Widgets directly in the window do not count, only those in subwindows do. While
// a modal subwindow or a file dialog is shown, GUI is everywhere.
//
// This and the following procedures are for applications which show GUI over their own content, for example a game.
@(require_results)
window_covers :: proc(w: ^Window, pos: Point_Physical) -> bool {
	return file_dialog_is_shown(w) || subwindow_at(w, pos) != w.subwindows[0]
}

// Whether the mouse, or a finger when it is passed as the button, belongs to GUI. The application should ignore it
// then. From pressing the first button to releasing the last one it belongs to where it was pressed, otherwise see
// window_covers.
@(require_results)
window_has_mouse :: proc(w: ^Window, button := Mouse_Button.None) -> bool {
	pointer := w.pointers[pointer_index(button)]
	return pointer.gui if pointer.buttons != {} else window_covers(w, pointer.pos)
}

// Whether keys belong to GUI, because some subwindow has keyboard focus or a file dialog is shown.
@(require_results)
window_has_keyboard :: proc(w: ^Window) -> bool {
	return file_dialog_is_shown(w) || w.focused_subwindow != w.subwindows[0]
}

// Pass a finger as the button when it moves on a touch screen.
//
// Procedures which add events return whether the event belongs to GUI. GUI gets it in any case.
window_add_mouse_motion :: proc(w: ^Window, pos: Point_Physical, button := Mouse_Button.None) -> (gui: bool) {
	button := button
	if w.mouse_is_finger && button == .None {
		if !w.finger_simulated {
			// Fingers cannot hover.
			window_add_mouse_leave(w)
			return
		}
		button = .Touch_9
	}
	pointer := &w.pointers[pointer_index(button)]
	delta := pos - pointer.pos
	pointer.pos = pos
	moved := pos - pointer.hold_pos
	if max(abs(moved.x), abs(moved.y)) > DRAG_THRESHOLD * w.natural_scale do pointer.holding = false
	w.last_pointer = button
	gui = window_has_mouse(w, button)
	if pointer.captured_by == 0 && file_dialog_is_shown(w) do return
	event_add(w, Mouse_Event{.Motion, button, w.mods, pos, delta}, pointer.captured_by, subwindow_at(w, pos))
	return
}

// Action must be Press or Release.
window_add_mouse_button :: proc(
	w: ^Window,
	button: Mouse_Button,
	action: Mouse_Action,
	pos: Point_Physical,
) -> (
	gui: bool,
) {
	assert(button != .None && (action == .Press || action == .Release))
	button := button
	if button == .Left && (w.finger_simulated if action == .Release else w.mouse_is_finger) {
		button = .Touch_9
		w.finger_simulated = action == .Press
	}
	pointer := &w.pointers[pointer_index(button)]
	pointer.pos = pos
	w.last_pointer = button
	if action == .Press && w.picking == .Mouse_Until_Click && button_is_primary(button) && !subwindow_at(w, pos).debug {
		w.picked = true
		w.picking_buttons += {button}
		return true
	}
	if action == .Release && button in w.picking_buttons {
		w.picking_buttons -= {button}
		return true
	}
	gui = window_has_mouse(w, button)
	if action == .Press {
		pointer.gui = gui
		pointer.buttons += {button}
	} else {
		// The application has to get the release of a button which was pressed before GUI knew about it.
		gui &&= button in pointer.buttons
		pointer.buttons -= {button}
	}
	if file_dialog_is_shown(w) && (action == .Press || pointer.captured_by == 0) {
		pointer.pressed, pointer.holding = false, false
		return
	}
	pointer.pressed = action == .Press && button_is_touch(button)
	subwindow := subwindow_at(w, pos)
	pointer.holding = pointer.pressed
	if pointer.pressed {
		pointer.hold_start = w.backend.now(w.backend.data)
		pointer.hold_pos = pos
		pointer.hold_subwindow = subwindow.id
		pointer.hold_owner = 0
	}
	if action == .Press && button_is_primary(button) {
		// Next events from the keyboard then have the right target.
		if subwindow == w.subwindows[0] && subwindow != w.focused_subwindow do focus_change(w, subwindow)
		event_add(w, Mouse_Event{.Focus, button, w.mods, pos, {}}, pointer.captured_by, subwindow)
	}
	event_add(w, Mouse_Event{action, button, w.mods, pos, {}}, pointer.captured_by, subwindow)
	return
}

// Positive ticks scroll down or right. They do not have to be whole numbers. Vertical scrolling with Shift is changed
// to horizontal.
window_add_mouse_wheel :: proc(w: ^Window, dir: Direction, ticks: f32) -> (gui: bool) {
	dir := dir
	if w.mods != {} && w.mods <= {.Left_Shift, .Right_Shift} do dir = .Horizontal
	w.last_pointer = .None
	pos := w.pointers[0].pos
	gui = window_covers(w, pos)
	if file_dialog_is_shown(w) do return
	event_add(w, Wheel_Event{dir, w.mods, pos, ticks * w.scroll_speed}, 0, subwindow_at(w, pos))
	return
}

// The mouse is no longer over the window.
window_add_mouse_leave :: proc(w: ^Window) {
	w.pointers[0].pos = OUTSIDE_OF_WINDOW
}

// Mods are remembered for mouse events. The release belongs to where the key was pressed, even when keyboard focus has
// moved, so no key stays pressed in the application.
window_add_key :: proc(w: ^Window, key: Key, action: Key_Action, mods: Mods = {}) -> (gui: bool) {
	w.mods = mods
	if key == .Escape && action == .Down && w.picking == .Mouse_Until_Escape {
		w.picked = true
		w.gui_keys[key] = true // So the application does not get the release.
		return true
	}
	gui = window_has_keyboard(w)
	switch action {
	case .Down:
		// Unknown keys cannot be told apart. The application rather gets a release without pressing than the opposite.
		w.gui_keys[key] = gui && key != .Unknown
	case .Repeat:
		gui ||= w.gui_keys[key]
	case .Up:
		gui = w.gui_keys[key]
		w.gui_keys[key] = false
	}
	if action != .Up && file_dialog_is_shown(w) do return
	event_add(w, Key_Event{key, action, mods}, w.focused)
	return
}

// Text written by the user. Pressed keys must be added too, but they do not write anything.
window_add_text :: proc(w: ^Window, text: string) -> (gui: bool) {
	gui = window_has_keyboard(w)
	if text == "" || file_dialog_is_shown(w) do return
	copied := strings.clone(text, virtual.arena_allocator(&w.arena))
	event_add(w, Text_Event{text = copied}, w.focused)
	return
}

// Text which is not final yet, see Text_Event.
window_add_composition :: proc(w: ^Window, text: string, selected: [2]int) -> (gui: bool) {
	gui = window_has_keyboard(w)
	if text != "" && file_dialog_is_shown(w) do return
	copied := strings.clone(text, virtual.arena_allocator(&w.arena))
	event_add(w, Text_Event{copied, true, selected}, w.focused)
	return
}

// The user clicked on the closing button of a window made by os_window.
window_add_close :: proc(w: ^Window) {
	w.close_requested = true
}

// Call it when the frame is skipped, because widgets will not process events and there could be more and more of them.
@(private)
events_forget :: proc(w: ^Window) {
	for e in w.events {
		ev, is_mouse := e.kind.(Mouse_Event)
		if is_mouse && ev.action == .Release do w.pointers[pointer_index(ev.button)].captured_by = 0
	}
	clear(&w.events)
	virtual.arena_free_all(&w.arena)
	for o in w.os_windows do events_forget(&o.window)
}

@(private)
event_add :: proc(w: ^Window, kind: Event_Kind, target: Id, subwindow: ^Subwindow = nil) {
	assert(!w.in_frame, "Events must be added before window_begin")
	subwindow_id := subwindow.id if subwindow != nil else 0
	append(&w.events, Event{kind = kind, target = target, subwindow = subwindow_id, index = len(w.events)})
}

// Events for the current frame. They are valid until its end.
@(require_results)
events :: proc() -> []Event {
	return current_window().events[:]
}

// Leaves events from the keyboard which have the target for the next frame, starting with the one at the index. It is
// for widgets which will not be able to process them before.
@(private)
events_postpone :: proc(from: int, target: Id) {
	w := current_window()
	for &e in w.events[from:] {
		if e.handled || e.target != target do continue
		postponed := Event{kind = e.kind, target = target}
		#partial switch &ev in postponed.kind {
		case Mouse_Event, Wheel_Event:
			continue
		case Text_Event:
			ev.text = strings.clone(ev.text, w.postponed_events.allocator)
		}
		e.handled = true
		append(&w.postponed_events, postponed)
	}
	refresh()
}

// Whether the event should not be used by a widget which only lets the user write, because it can be a shortcut
// processed after it. The right Alt types symbols and Windows reports it as Control with Alt.
@(private)
key_is_shortcut :: proc(e: Key_Event) -> bool {
	if e.key == .Escape || (e.key >= .F1 && e.key <= .F24) do return true
	CONTROL :: Mods{.Left_Control, .Right_Control, .Left_Command, .Right_Command}
	return e.mods & CONTROL != {} && e.mods & {.Left_Alt, .Right_Alt} == {}
}

// Whether the widget should process the event.
//
// - Events from the keyboard belong to the widget with focus.
// - Events from the mouse belong to the widget which captured it. When there is none, they belong to widgets
//   under the mouse in the highest subwindow there. Events from the wheel ignore the capture.
event_match :: proc {
	event_match_widget,
	event_match_rect,
}

@(require_results)
event_match_widget :: proc(e: ^Event, wd: ^Widget_Data) -> bool {
	return event_match_rect(e, wd.id, widget_rect_scale(wd, .Border).r)
}

@(require_results)
event_match_rect :: proc(e: ^Event, id: Id, r: Rect_Physical) -> (match: bool) {
	defer if match do e.matched_by = id
	if e.handled do return false
	if e.target == id do return true
	pos: Point_Physical
	switch ev in e.kind {
	case Mouse_Event:
		pos = ev.pos
	case Wheel_Event:
		pos = ev.pos
	case Key_Event, Text_Event:
		return false
	}
	w := current_window()
	if e.subwindow != w.current_subwindow.id do return false
	if !rect_contains(r, pos) || !rect_contains(input_clip_get(), pos) do return false
	if e.target == 0 do return true
	ev := e.kind.(Mouse_Event)
	// Widgets which overlap the one with capture can still react to hovering. For example its parents.
	if ev.action != .Position do return false
	pointer := &w.pointers[pointer_index(ev.button)]
	if pointer.capture_subwindow != w.current_subwindow.id do return false
	return pointer.captured_by == e.target && !rect_empty(rect_intersect(pointer.capture_rect, r))
}

keybind_match :: proc {
	keybind_match_name,
	keybind_match_bind,
}

// Compares the event with binds of the current window. Does not check the action of the event.
@(require_results)
keybind_match_name :: proc(e: Key_Event, name: Keybind_Name) -> bool {
	for bind in current_window().keybinds[name] do if keybind_match_bind(e, bind) do return true
	return false
}

@(require_results)
keybind_match_bind :: proc(e: Key_Event, bind: Keybind) -> bool {
	matches :: proc(wanted: Maybe(bool), mods: Mods) -> bool {
		pressed, ok := wanted.?
		return !ok || pressed == (mods != {})
	}
	return(
		bind.key != .Unknown &&
		bind.key == e.key &&
		matches(bind.shift, e.mods & {.Left_Shift, .Right_Shift}) &&
		matches(bind.control, e.mods & {.Left_Control, .Right_Control}) &&
		matches(bind.alt, e.mods & {.Left_Alt, .Right_Alt}) &&
		matches(bind.command, e.mods & {.Left_Command, .Right_Command}) \
	)
}

// The widget will get all next events of the pointer which caused the mouse event e, even when it is not
// over the widget. It lasts until mouse_release or until the widget is not shown. It also ends after a frame in which
// nobody handled the release of the button from e.
mouse_capture :: proc(wd: ^Widget_Data, e: ^Event) {
	mouse_capture_rect(wd.id, widget_rect_scale(wd, .Border).r, e)
}

@(private)
mouse_capture_rect :: proc(id: Id, r: Rect_Physical, e: ^Event) {
	ev := e.kind.(Mouse_Event)
	w := current_window()
	pointer := &w.pointers[pointer_index(ev.button)]
	pointer.press_pos = ev.pos
	pointer.capture_subwindow = w.current_subwindow.id
	pointer.captured_by = id
	pointer.capture_button = ev.button
	pointer.capture_rect = r
	pointer.capture_seen = true
	pointer.dragged = false
	mouse_retarget(e, id)
}

// Whether the button was pressed soon enough after the previous press and close to it, for example in a double click.
@(private)
mouse_press_repeated :: proc(e: Mouse_Event, previous_pos: Point_Physical, previous_time: time.Duration) -> bool {
	MAX_DELAY :: 500 * time.Millisecond
	w := current_window()
	distance := e.pos - previous_pos
	near := max(abs(distance.x), abs(distance.y)) <= DRAG_THRESHOLD * w.natural_scale
	return near && w.frame_time - previous_time <= MAX_DELAY
}

// Ends the capture of the pointer which caused the mouse event e.
mouse_release :: proc(e: ^Event) {
	current_window().pointers[pointer_index(e.kind.(Mouse_Event).button)].captured_by = 0
	mouse_retarget(e, 0)
}

// Whether the user has held a finger in the area long enough. It is reported only once. The rest of the touch then
// belongs to the widget, so others under the finger are not clicked after it. The widget must register itself in every frame.
//
// With last it waits until widgets without it had a chance to react.
@(private)
finger_held :: proc(id: Id, area: Rect_Physical, last := false) -> (pos: Point_Physical, held: bool) {
	w := current_window()
	for &pointer, i in w.pointers {
		if !pointer.holding || pointer.hold_owner != 0 do continue
		if pointer.hold_subwindow != w.current_subwindow.id do continue
		if !rect_contains(area, pointer.hold_pos) || !rect_contains(input_clip_get(), pointer.hold_pos) do continue
		if left := pointer.hold_start + w.hold_duration - w.frame_time; left > 0 {
			widget_timer_start(id, left)
			continue
		}
		if last && !pointer.hold_missed {
			refresh()
			continue
		}
		pointer.holding = false
		pointer.captured_by = id
		pointer.capture_button = Mouse_Button(int(Mouse_Button.Touch_0) + i - 1)
		pointer.capture_rect = area
		pointer.capture_subwindow = w.current_subwindow.id
		pointer.capture_seen = true
		for &e in events() {
			ev := e.kind.(Mouse_Event) or_continue
			if pointer_index(ev.button) == i do e.target = id
		}
		return pointer.hold_pos, true
	}
	return
}

// Whether the user is dragging and not only clicking with a slightly moving hand. Pass a mouse event of a widget which
// has captured the pointer. The result stays true until the end of the capture, even when the pointer returns.
@(require_results)
mouse_dragged :: proc(e: ^Event) -> bool {
	ev := e.kind.(Mouse_Event)
	w := current_window()
	pointer := &w.pointers[pointer_index(ev.button)]
	moved := ev.pos - pointer.press_pos
	pointer.dragged ||= max(abs(moved.x), abs(moved.y)) > DRAG_THRESHOLD * w.natural_scale
	return pointer.dragged
}

@(private = "file")
mouse_retarget :: proc(after: ^Event, id: Id) {
	pointer := pointer_index(after.kind.(Mouse_Event).button)
	for &e in events()[after.index + 1:] {
		if ev, ok := e.kind.(Mouse_Event); ok && pointer_index(ev.button) == pointer do e.target = id
	}
}

// Whether the widget has captured any pointer. Usually it means that the widget is pressed.
@(require_results)
mouse_captured :: proc(id: Id) -> bool {
	for pointer in current_window().pointers do if pointer.captured_by == id do return true
	return false
}

// Where the user writes.
Text_Input :: struct {
	id:        Id, // Of the widget.
	cursor:    Rect_Natural, // Position in the operating system window. Other windows with help are shown next to it.
	multiline: bool,
	password:  bool,
	reset:     bool, // Cancels the composed text.
}

// Turns on Text_Event for the widget with keyboard focus. Call it in every frame.
text_input_request :: proc(input: Text_Input) {
	current_window().text_input = input
}

// Changes the cursor in this frame. Only the first call in a frame matters. Call it for the event Position.
cursor_set :: proc(cursor: Cursor) {
	w := current_window()
	if w.cursor == nil do w.cursor = cursor
}

// Processes events of a widget which can be clicked by the mouse, a finger or the keyboard. The widget also gets
// keyboard focus when it is pressed. Call tab_index_set to make it reachable by the keyboard.
@(require_results)
widget_clicked :: proc(wd: ^Widget_Data, buttons := MOUSE_BUTTONS_PRIMARY) -> (clicked, hovered: bool) {
	r := widget_rect_scale(wd, .Border).r
	for &e in events() {
		if !event_match(&e, wd.id, r) do continue
		#partial switch ev in e.kind {
		case Mouse_Event:
			switch ev.action {
			case .Focus:
				e.handled = true
				focus_set(wd.id, &e)
			case .Press:
				if ev.button not_in buttons do break
				e.handled = true
				mouse_capture(wd, &e)
			case .Release:
				if ev.button not_in buttons do break
				if e.target == 0 && button_is_primary(ev.button) && menu_is_around() {
					// The button was pressed on a submenu and released here, which chooses items of menus too.
					e.handled = true
					focus_set(wd.id, &e)
					clicked = true
					break
				}
				if e.target != wd.id do break
				e.handled = true
				mouse_release(&e)
				if rect_contains(r, ev.pos) do clicked = true
			case .Motion:
				if !button_is_touch(ev.button) || e.target != wd.id do break
				// The user probably wanted to scroll.
				if mouse_dragged(&e) do mouse_release(&e)
			case .Position:
				hovered = true
				cursor_set(.Hand)
			}
		case Key_Event:
			if ev.action != .Down || !keybind_match(ev, .Activate) do break
			e.handled = true
			clicked = true
		}
	}
	// A click usually changes something that was already shown.
	if clicked do refresh()
	return
}
