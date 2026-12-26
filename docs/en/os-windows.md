# Windows of the operating system

`os_window` shows its children in another window of the operating system. Everything here is shown in
[examples/os_windows](../../examples/os_windows/main.odin). For windows inside of one operating system window see
[subwindows](subwindows.md#window).

```odin
if show_log {
	if dvui.os_window({title = "Log", open = &show_log, size = {400, 300}}) {
		dvui.label("Started")
	}
}
```

- The window exists as long as it is called in each frame. When it is called again later, it is a new window.
- The [main loop](rendering.md#frame) stays the same as with one window.
- Everything is made in the frame of the main window, so changes are immediately visible in all windows.
- Children are in a vertical `box` which fills the window. Options belong to it, so for example `padding` can be
  changed. Only `id_extra` belongs to the window.
- `title` can be different in each frame. `size`, `min_size` and `max_size` are used only when the window appears.
  The default size is 640x480.
- `os_window_begin` and `os_window_end` do the same without a block. `os_window_begin` returns `nil` when children
  should not be made and `os_window_end` must not be called then.

## Closing

The closing button of the window changes `open` to `false`. Without `open` it does nothing. Children are still made
in that frame, so the application can keep the window:

```odin
if dvui.os_window({title = "Note", open = &open}) {
	if !open && changed do open, confirm = true, true
	if dvui.dialog(&confirm, "Close", "Discard changes?", {cancel = "Cancel"}) == .Ok do open = false
}
```

When a window with keyboard focus disappears, the window in which it was made gets the focus unless it is minimized.

Closing the main window sends the `QUIT` event also when other windows are open. They are destroyed in `window_destroy`.

## Window inside or outside

`pop_window` is a [`floating_window`](subwindows.md#window) with a button in its header which changes it to a window
of the operating system. The same button there returns it back:

```odin
if show_tools {
	if dvui.pop_window({title = "Tools", open = &show_tools}) {
		dvui.checkbox(&grid, "Show grid")
	}
}
```

- It has its own header, so do not call `window_header`. `text` is on the right side of it.
- `popped` is a pointer which says whether it is a window of the operating system. The application can also change it.
  Without `popped` the window starts as floating after each closing.
- `rect` is a pointer to the position and size of the floating window. Without it they are forgotten when the window is
  closed. Changing the size of the window of the operating system does not change them.
- The window of the operating system starts as large as the floating window. The operating system chooses its position.
- The closing button of both windows changes `open` to `false`. Without `open` the floating window does not have
  the button and closing the window of the operating system makes it floating again.
- Options are the same as in `floating_window`. The window of the operating system does not use `margin`, `border`,
  `corners` and `box_shadow`.
- Widgets are new after each change. They forget what only they remember, for example keyboard focus, how far they are
  scrolled and the undo history. Pass variables of the application where it matters, for example `Scroll_Info`.
- When the backend does not support more windows, the window is always floating and the button is not there. When
  the window cannot be created, the reason is logged, the window stays floating and `popped` changes to `false`.

`pop_window_begin` and `pop_window_end` do the same without a block. `pop_window_begin` returns `nil` when children
should not be made. Otherwise one of `floating` and `os` in the result is not `nil`:

```odin
if window := dvui.pop_window_begin({title = "Log"}); window != nil {
	if window.floating != nil && dvui.button("Fit") do dvui.floating_window_auto_size(window.floating)
	dvui.pop_window_end(window)
}
```

## What windows share

| Same as in the window in which it was made | Separate |
|---|---|
| Theme, keybinds, fonts | Keyboard focus, position of the mouse |
| `scroll_speed`, `button_order`, `reduce_motion` and other settings | Zoom, which starts the same |
| | IDs and data of widgets, tags |
| | Subwindows, dialogs and toasts, including modal ones |

- Shared settings are copied at the beginning of each frame. Change them in the main window. A change made inside of
  `os_window` lasts only until its next frame, so do it in each frame to give the window for example its own theme.
- `current_window` returns the inner window inside of `os_window`. Its memory from `frame_allocator` is valid only until
  the end of `os_window`.
- A modal window or a [file dialog](dialogs.md) does not block other operating system windows.
- [Drag and drop](input.md#dragging-between-widgets) between operating system windows does not work.

## Access to SDL

For settings which `os_window` does not have, for example an icon, use the window from SDL:

```odin
if dvui.os_window({title = "Tools"}) {
	backend := (^dvui_sdl3.Backend)(dvui.current_window().backend.data)
	sdl.SetWindowAlwaysOnTop(backend.window, true)
}
```

## When a window cannot be created

The reason is logged, `os_window` returns `false` and changes `open` to `false`. Without `open` it tries again only
after it was not called for a whole frame. Backends which do not support more windows have `nil`
in `Backend.window_create`.

Only the main window waits for the display (VSync), because otherwise each window could make the frame longer.
