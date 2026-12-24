# GUI over other content

An application which draws its window itself, for example a game, can show GUI over it. Everything here is shown in
[examples/overlay](../../examples/overlay/main.odin).

```odin
backend: dvui_sdl3.Backend
dvui_sdl3.init(&backend, sdl_window, renderer)

for {
	event: sdl.Event
	for sdl.PollEvent(&event) {
		if event.type == .QUIT do return
		if dvui_sdl3.add_event(&backend, &window, &event) do continue // The event belongs to GUI.
		process_event(&game, event)
	}

	draw(&game, renderer)
	if dvui.window_begin(&window) {
		if dvui.floating_window() do dvui.label("Hello!")
		dvui.window_end(&window)
	}
	sdl.RenderPresent(renderer)
}
```

- Put all widgets into [subwindows](subwindows.md), for example `floating_widget` or `floating_window`. The rest of the
  window belongs to the application, also under widgets which are directly in the window.
- Subwindows are drawn by `window_end`, so they are over everything drawn before it.
- During `window_end` the renderer must draw to the whole window without a viewport, scale or logical presentation. GUI
  changes its clip rect, color and blend mode.
- An application which draws all the time does not need the result of `window_end`.

## Who gets the event

`add_event` returns whether the event belongs to GUI. The application should ignore it then. Procedures like
`window_add_key`, which are for other backends, return the same.

| Event | When it belongs to GUI |
|---|---|
| Movement of the mouse, wheel | The mouse is over a subwindow. |
| Press of a mouse button, dragging and release | The first button was pressed over a subwindow. |
| Finger | It was pressed over a subwindow. |
| Press of a key, text | A subwindow has keyboard focus. |
| Release of a key | The key was pressed when a subwindow had focus. |

- The application gets the release of each button and key whose press it got, also when GUI appeared in the meantime.
- While a modal subwindow or a [file dialog](dialogs.md) is shown, everything new belongs to GUI.
- A subwindow with `ignore_mouse` belongs to the application.
- In the relative mode of the mouse in SDL, for example when looking around in a game, the mouse belongs to
  the application.

An application which reads the state of the mouse and keyboard instead of events can use `window_has_mouse`
and `window_has_keyboard`. `window_covers` tells whether GUI is at a position.

## Keyboard focus

`floating_window` takes focus when it appears, `floating_widget` only when the user clicks on some of its widgets.
A click on the application returns focus to it. The application can also take it itself:

```odin
if dvui.button("Clear") {
	clear_map()
	dvui.subwindow_focus(window.id)
}
```

The application also gets the click which returned focus to it. To ignore such a click, find out who had the keyboard
before adding the event:

```odin
gui_had_keyboard := dvui.window_has_keyboard(&window)
if dvui_sdl3.add_event(&backend, &window, &event) do continue
is_click := event.type == .MOUSE_BUTTON_DOWN && event.button.button == sdl.BUTTON_LEFT
if gui_had_keyboard && is_click do continue
```

GUI also processes keys which belong to the application, but without widgets directly in the window only shortcuts for
[zoom](input.md#keyboard) do something. They are turned off by `window.keybinds[.Zoom_In] = {}` and the same for
`.Zoom_Out`.

## Cursor

GUI sets the cursor only while the mouse belongs to it. Then it returns the cursor of the application, also a hidden
one. The application therefore uses `sdl.SetCursor`, `sdl.ShowCursor` and `sdl.HideCursor` as usual.
