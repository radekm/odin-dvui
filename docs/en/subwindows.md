# Subwindows

Subwindows are parts of the operating system window which are over other widgets. Everything here is shown in
[examples/subwindows](../../examples/subwindows/main.odin) and [examples/windows](../../examples/windows/main.odin).

Windows which are separate also for the operating system are described in [os-windows](os-windows.md), together with
`pop_window`, which the user can change from one kind to the other.

## Floating widget

`floating_widget` shows its children over other widgets. The application decides when:

```odin
if loading {
	if dvui.floating_widget({from = pos, from_gravity = dvui.Gravity{0.5, 0}}, {background = true, style = .Highlight}) {
		dvui.label("Loading")
	}
}
```

- It can be anywhere in the code. Its parent does not count with its size and does not clip it.
- `from` is a point in pixels. `from_gravity` places the widget relative to it: 0 is to the left or above, 1 is to
  the right or below. The widget is moved into the window when it does not fit there.
- Without `from` the position comes from `rect` in options. It is in logical units of the whole window. Zero width or
  height comes from children. Such a widget can also be outside of the window.
- When the size comes from children, nothing is shown in the first frame, because the size is not known yet.
- With `ignore_mouse` the mouse reacts to widgets below. Use it for something that follows the mouse.
- It is always right above the subwindow in which it was made. With `raisable` it starts over all others and
  `subwindow_raise` can move it there again.

```odin
card := dvui.floating_widget_begin({raisable = true}, {rect = dvui.Rect{20, 70, 200, 0}, background = true})
if dvui.button("Move to the front") do dvui.subwindow_raise(card.id)
dvui.floating_widget_end(card)
```

## Window

`floating_window` is a window inside of the operating system window. The user can move it, change its size and bring it
to the front by a click:

```odin
if show_settings {
	if dvui.floating_window() {
		dvui.window_header("Settings", &show_settings)
		dvui.checkbox(&dark, "Dark theme")
	}
}
```

- Children are placed as in a vertical `box`. With `gravity_y = 1` they are at the bottom.
- `window_header` shows a title and a closing button which sets the variable to `false`. The window can then be moved only
  by the header. Without it any empty place works. The field `drag_area` in `Floating_Window` sets another area.
- The closing button is on the right side on Windows and on the left side elsewhere. `Window.button_order` changes it.
- `rect` in options is the initial position and size in logical units of the whole operating system window. Zero width or
  height comes from children. When both `x` and `y` are zero, the window is centered on the subwindow in which it was
  made or on `center_on`.
- The position and size are forgotten when the window is closed. To keep them, pass a pointer to them as `rect` in
  `Floating_Window_Init`. The application can then also save or change them.
- With `modal` the window dims everything below it and nothing else can be used.
- With `above_parent` it stays right above the subwindow in which it was made and moves to the front with it.
- It gets keyboard focus when it appears.

The window keeps its size when its content changes. `floating_window_auto_size` fits it to the content
and `floating_window_center` centers it:

```odin
window := dvui.floating_window_begin()
if dvui.button("Fit") do dvui.floating_window_auto_size(window)
dvui.floating_window_end(window)
```

## Keyboard focus

Each subwindow remembers which of its widgets had focus. Only one subwindow has focus and gets events from the keyboard.

- Tab and arrows do not leave the subwindow with focus.
- `focus_set`, and so also a click on a widget which wants focus, moves focus to the subwindow of the widget.
- `subwindow_focus` returns focus to the widget which had it last in the given subwindow.
- When a subwindow with focus disappears, the one which had focus before gets it.
- A new subwindow does not take focus unless it is modal or it is a `floating_window` or a [menu](menus.md).
  [Suggestions](dropdowns.md#suggestions), [tooltips](tooltips.md) and [toasts](dialogs.md#toast) do not take it either.

## Position next to another widget

`place_on_screen` moves a rect into the window. With `avoid` it does not cover the widget to which it belongs. For
example a list below a button moves above it when there is more space:

```odin
window := dvui.current_window()
button_rect := dvui.rect_from_physical(window.rect_scale, button.rect_scale.r)
wanted := dvui.Rect{button_rect.x, button_rect.y, size.w, size.h}
r := dvui.place_on_screen(window.rect, button_rect, wanted, .Vertical)
```

## Custom widgets

A widget makes its own subwindow when it calls `subwindow_begin` instead of `widget_register`:

```odin
modal.wd = dvui.widget_init({rect = dvui.current_window().rect}, &modal_procs, loc)
modal.previous = dvui.subwindow_begin(modal, {modal = true, raisable = true})
dvui.widget_draw_background(modal)
dvui.parent_set(modal)
// Children
dvui.widget_finish(modal)
dvui.parent_reset(modal)
dvui.subwindow_end(modal.previous)
```

- `rect` in options is required. Its position is relative to the window, but in logical units of the parent.
- While a subwindow with `modal` is shown, widgets below it do not get events from the mouse, even outside of its rect.
  A widget which was just being dragged stops getting them too. The subwindow gets focus when it appears.
- `focus_set` can still give focus to a widget below a modal subwindow.

## Rendering and events

- Subwindows are rendered at the end of the frame. A texture used in them must not be changed until then.
- Clipping from the outside does not apply to a subwindow, opacity from `alpha` does.
- Rendering into a `Texture_Target` is immediate also inside of a subwindow. A subwindow made while rendering into
  a target is shown on the screen.
- Events from the mouse belong to the highest subwindow under the mouse in the previous frame. Its ID is in
  `Event.subwindow`.
- Scroll areas outside of a subwindow are not scrolled by its widgets.
