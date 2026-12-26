package dvui_sdl3

import dvui ".."
import "core:c"
import "core:unicode/utf8"
import sdl "vendor:sdl3"

// Passes keyboard, mouse and touch events to the window and to windows made in it by dvui.os_window. Ignores other
// events and events of other windows. Call it for every event between dvui.window_end and dvui.window_begin.
//
// Returns whether the event belongs to GUI. It matters only to applications which show GUI over their own content. They
// should ignore the event then.
add_event :: proc(b: ^Backend, w: ^dvui.Window, event: ^sdl.Event) -> (gui: bool) {
	target := sdl.GetWindowFromEvent(event^)
	if target != b.window {
		other := backend_of(target)
		if other == nil || other.root != b.root do return
		for o in w.os_windows do if !o.failed do add_event((^Backend)(o.window.backend.data), &o.window, event)
		return true
	}
	if event.type == .WINDOW_CLOSE_REQUESTED {
		if b != b.root {
			dvui.window_add_close(w)
			return
		}
		// SDL sends QUIT only when the last window is being closed. This one would close all windows made in it, so do
		// the same when there are no others.
		if !sdl.GetHintBoolean(sdl.HINT_QUIT_ON_LAST_WINDOW_CLOSE, true) do return
		count: c.int
		windows := sdl.GetWindows(&count)
		defer sdl.free(windows)
		is_last := true
		for window in windows[:count] {
			if window == b.window || .HIDDEN in sdl.GetWindowFlags(window) || sdl.GetWindowParent(window) != nil {
				continue
			}
			is_last = false
			if other := backend_of(window); other == nil || other.root != b do return
		}
		if is_last do return // SDL has already sent it.
		quit: sdl.Event
		quit.type = .QUIT
		check(sdl.PushEvent(&quit))
		return
	}
	pixels := pixel_size(b)
	window := window_size(b)
	if window.w == 0 || window.h == 0 do return
	mouse_scale := dvui.Point_Physical{pixels.w / window.w, pixels.h / window.h}
	// The application uses the hidden mouse for something else than pointing, for example to look around in a game.
	relative := sdl.GetWindowRelativeMouseMode(b.window)

	#partial switch event.type {
	case .KEY_DOWN, .KEY_UP:
		action := dvui.Key_Action.Up
		if event.key.down do action = .Repeat if event.key.repeat else .Down
		mod := event.key.mod
		mods: dvui.Mods
		if .LSHIFT in mod do mods += {.Left_Shift}
		if .RSHIFT in mod do mods += {.Right_Shift}
		if .LCTRL in mod do mods += {.Left_Control}
		if .RCTRL in mod do mods += {.Right_Control}
		if .LALT in mod do mods += {.Left_Alt}
		if .RALT in mod do mods += {.Right_Alt}
		if .LGUI in mod do mods += {.Left_Command}
		if .RGUI in mod do mods += {.Right_Command}
		if .MODE in mod do mods += {.Alt_Gr}
		gui = dvui.window_add_key(w, key_from_sdl(event.key.key), action, mods)
	case .TEXT_INPUT:
		gui = dvui.window_add_text(w, string(event.text.text))
	case .TEXT_EDITING:
		// SDL counts characters. Negative numbers mean that they are not known.
		text := string(event.edit.text)
		selected := [2]int{len(text), len(text)}
		ends := [2]int{int(event.edit.start), int(event.edit.start + max(event.edit.length, 0))}
		for end, i in ends do if offset := utf8.rune_offset(text, end); offset != -1 do selected[i] = offset
		gui = dvui.window_add_composition(w, text, selected)

	// Fingers have their own events. SDL also makes events of the mouse from them for applications which know only
	// the mouse.
	case .MOUSE_MOTION:
		if event.motion.which == sdl.TOUCH_MOUSEID do return b.touch_mouse_gui
		if relative {
			dvui.window_add_mouse_leave(w)
			break
		}
		button := dvui.Mouse_Button.None
		if b.root.mouse_is_finger {
			if .LEFT not_in event.motion.state {
				// Fingers cannot hover.
				dvui.window_add_mouse_leave(w)
				break
			}
			button = .Touch_9
		}
		gui = dvui.window_add_mouse_motion(w, {event.motion.x, event.motion.y} * mouse_scale, button)
	case .MOUSE_BUTTON_DOWN, .MOUSE_BUTTON_UP:
		if b.click_through && event.button.down {
			b.click_through = false
			sdl.ResetHint(sdl.HINT_MOUSE_FOCUS_CLICKTHROUGH)
		}
		pos := dvui.Point_Physical{event.button.x, event.button.y} * mouse_scale
		if event.button.which == sdl.TOUCH_MOUSEID {
			if event.button.down do b.touch_mouse_gui = dvui.window_covers(w, pos)
			return b.touch_mouse_gui
		}
		if relative {
			if event.button.down do break
			// The button could have been pressed before the mode started.
			pos = {-1, -1}
		}
		button: dvui.Mouse_Button
		switch event.button.button {
		case sdl.BUTTON_LEFT:
			button = .Touch_9 if b.root.mouse_is_finger else .Left
		case sdl.BUTTON_MIDDLE:
			button = .Middle
		case sdl.BUTTON_RIGHT:
			button = .Right
		case sdl.BUTTON_X1:
			button = .Back
		case sdl.BUTTON_X2:
			button = .Forward
		case:
			button = .Other
		}
		action := dvui.Mouse_Action.Press if event.button.down else .Release
		gui = dvui.window_add_mouse_button(w, button, action, pos)
	case .MOUSE_WHEEL:
		scale := f32(1)
		when ODIN_OS == .Darwin {
			// Events come as often as the display refreshes and each one has the same size.
			mode := sdl.GetCurrentDisplayMode(sdl.GetDisplayForWindow(b.window))
			if mode != nil && mode.refresh_rate > 0 do scale = 60 / mode.refresh_rate
		}
		if event.wheel.x != 0 do gui = dvui.window_add_mouse_wheel(w, .Horizontal, event.wheel.x * scale)
		if event.wheel.y != 0 do gui = dvui.window_add_mouse_wheel(w, .Vertical, -event.wheel.y * scale)
	case .WINDOW_MOUSE_LEAVE:
		dvui.window_add_mouse_leave(w)

	case .FINGER_DOWN, .FINGER_UP, .FINGER_MOTION, .FINGER_CANCELED:
		// Find a slot of the finger or a free one for a new finger.
		wanted := event.tfinger.fingerID if event.type != .FINGER_DOWN else 0
		slot := -1
		for finger, i in b.fingers {
			if finger == wanted {
				slot = i
				break
			}
		}
		if slot == -1 do break
		button := dvui.Mouse_Button(int(dvui.Mouse_Button.Touch_0) + slot)
		pos := dvui.Point_Physical{event.tfinger.x * pixels.w, event.tfinger.y * pixels.h}
		#partial switch event.type {
		case .FINGER_DOWN:
			b.fingers[slot] = event.tfinger.fingerID
			gui = dvui.window_add_mouse_button(w, button, .Press, pos)
		case .FINGER_MOTION:
			gui = dvui.window_add_mouse_motion(w, pos, button)
		case:
			b.fingers[slot] = 0
			// Release outside of all widgets does not click.
			if event.type == .FINGER_CANCELED do pos = {-1, -1}
			gui = dvui.window_add_mouse_button(w, button, .Release, pos)
		}
	}
	return
}

@(private)
key_from_sdl :: proc(key: sdl.Keycode) -> dvui.Key {
	offset :: proc(first: dvui.Key, key, first_key: sdl.Keycode) -> dvui.Key {
		return dvui.Key(int(first) + int(key - first_key))
	}
	switch key {
	case sdl.K_A ..= sdl.K_Z:
		return offset(.A, key, sdl.K_A)
	case sdl.K_0 ..= sdl.K_9:
		return offset(.N0, key, sdl.K_0)
	case sdl.K_F1 ..= sdl.K_F12:
		return offset(.F1, key, sdl.K_F1)
	case sdl.K_F13 ..= sdl.K_F24:
		return offset(.F13, key, sdl.K_F13)
	case sdl.K_KP_1 ..= sdl.K_KP_9:
		return offset(.Kp_1, key, sdl.K_KP_1)
	case sdl.K_KP_0:
		return .Kp_0
	case sdl.K_KP_DIVIDE:
		return .Kp_Divide
	case sdl.K_KP_MULTIPLY:
		return .Kp_Multiply
	case sdl.K_KP_MINUS:
		return .Kp_Subtract
	case sdl.K_KP_PLUS:
		return .Kp_Add
	case sdl.K_KP_PERIOD:
		return .Kp_Decimal
	case sdl.K_KP_EQUALS:
		return .Kp_Equal
	case sdl.K_KP_ENTER:
		return .Kp_Enter
	case sdl.K_RETURN:
		return .Enter
	case sdl.K_ESCAPE:
		return .Escape
	case sdl.K_TAB:
		return .Tab
	case sdl.K_SPACE:
		return .Space
	case sdl.K_BACKSPACE:
		return .Backspace
	case sdl.K_INSERT:
		return .Insert
	case sdl.K_DELETE:
		return .Delete
	case sdl.K_HOME:
		return .Home
	case sdl.K_END:
		return .End
	case sdl.K_PAGEUP:
		return .Page_Up
	case sdl.K_PAGEDOWN:
		return .Page_Down
	case sdl.K_LEFT:
		return .Left
	case sdl.K_RIGHT:
		return .Right
	case sdl.K_UP:
		return .Up
	case sdl.K_DOWN:
		return .Down
	case sdl.K_LSHIFT:
		return .Left_Shift
	case sdl.K_RSHIFT:
		return .Right_Shift
	case sdl.K_LCTRL:
		return .Left_Control
	case sdl.K_RCTRL:
		return .Right_Control
	case sdl.K_LALT:
		return .Left_Alt
	case sdl.K_RALT:
		return .Right_Alt
	case sdl.K_LGUI:
		return .Left_Command
	case sdl.K_RGUI:
		return .Right_Command
	case sdl.K_MODE:
		return .Alt_Gr
	case sdl.K_APPLICATION:
		return .Menu
	case sdl.K_NUMLOCKCLEAR:
		return .Num_Lock
	case sdl.K_CAPSLOCK:
		return .Caps_Lock
	case sdl.K_SCROLLLOCK:
		return .Scroll_Lock
	case sdl.K_PRINTSCREEN:
		return .Print
	case sdl.K_PAUSE:
		return .Pause
	case sdl.K_MINUS:
		return .Minus
	case sdl.K_EQUALS:
		return .Equal
	case sdl.K_LEFTBRACKET:
		return .Left_Bracket
	case sdl.K_RIGHTBRACKET:
		return .Right_Bracket
	case sdl.K_BACKSLASH:
		return .Backslash
	case sdl.K_SEMICOLON:
		return .Semicolon
	case sdl.K_APOSTROPHE:
		return .Apostrophe
	case sdl.K_COMMA:
		return .Comma
	case sdl.K_PERIOD:
		return .Period
	case sdl.K_SLASH:
		return .Slash
	case sdl.K_GRAVE:
		return .Grave
	case sdl.K_EXCLAIM:
		return .Exclaim
	case sdl.K_DOLLAR:
		return .Dollar
	case sdl.K_ASTERISK:
		return .Asterisk
	case sdl.K_COLON:
		return .Colon
	case sdl.K_LESS:
		return .Less
	case sdl.K_PLUS:
		return .Plus
	}
	return .Unknown
}
