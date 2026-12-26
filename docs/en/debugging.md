# Debugging

The debug window shows which widget is under the mouse, where in the code it was made and why it has its size.
The application opens it, for example:

```odin
dvui.checkbox(&window.debug.open, "Debug window")
```

`window` is the main `Window`. The debug window also inspects widgets in windows made by [`os_window`](os-windows.md),
but not itself. The button in its header changes it to a window of the operating system, so it does not cover
the application. Examples [controls](../../examples/controls/main.odin) and
[os_windows](../../examples/os_windows/main.odin) have a checkbox for it.

## Choosing a widget

The chosen widget has a red outline. There are more ways to choose it:

- "Pick until click" follows the mouse until the user clicks. The application does not get this click.
- "Pick until Escape" follows the mouse until Escape is pressed. Clicks work, so for example an item of a menu can be
  chosen too.
- "Follow focus" chooses the widget with keyboard focus.
- "Widget ID" can be written, for example according to the log. It belongs to the window of the chosen widget.
- "Parent" chooses the parent.

At the bottom there is a list of widgets which were under the mouse the last time, from the outer to the inner ones.
Clicking a row chooses the widget.

The window shows the name, ID, file and line, minimal size, `expand`, `gravity`, margins and position of the chosen
widget. The text can be selected and copied, `margin`, `border` and `padding` are written as in the code. Information
stays also after the widget disappears.

## Log

It is written to `context.logger` with the level `Debug`. It also works when the window is closed and the application
sets `log_events` or `log_refresh` in `Window.debug`.

- "Log events" writes each event and the widget which handled it. It leaves out `Position`, which comes in every frame.
  Only the length of a written text is logged, because it can be a password.
- "Log refresh" writes where a request for the next frame came from and the last widget made before it. It helps to find
  out why the application draws new frames although nothing happens.

Events of the debug window are not logged. Of its requests for a frame, for example a change of focus can appear.

## Other tools

- "Simulate touch" changes `Window.mouse_is_finger`: the left button of the mouse works as a finger.
- "Reduce motion" changes `Window.reduce_motion`: animations end in the next frame.
- "Frame times" opens a graph with durations of the last 400 frames. They are measured from `window_begin` to
  `window_end`, without drawing of subwindows and without the debug window. The graph can also be shown alone by
  `Window.debug.show_frame_times`.
