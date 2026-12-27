# Input and controls

## Controls

```odin
if dvui.button("Save") do save()
dvui.checkbox(&wrap_lines, "Wrap lines")
if dvui.radio_group() {
	if dvui.radio(size == .Small, "Small") do size = .Small
	if dvui.radio(size == .Large, "Large") do size = .Large
}
dvui.slider(&volume, opts = {expand = .Horizontal})
dvui.progress(0.3, opts = {expand = .Horizontal})
if dvui.label_click("More") do show_details()
dvui.link("https://odin-lang.org", "Odin")
```

| Widget | Result |
|---|---|
| `button` | Whether it was clicked. |
| `checkbox` | Whether the value changed. Clicking the text also changes it. |
| `radio` | Whether the user chose it. The application changes the value. |
| `label_click` | Whether the text was clicked. It looks like any other text. |
| `link` | Nothing, clicking the text opens the URL in a web browser. |
| `slider` | Whether the number between 0 and 1 changed. |
| `slider_entry` | Whether the [number](#slider-with-a-number) changed. |
| `color_picker` | Whether the [color](#choosing-a-color) changed. |
| `progress` | Nothing, it only shows a number between 0 and 1. |

- `radio_group` belongs around choices which belong together. The user can then choose also by
  [arrows](#groups-for-tab-and-arrows).
- `slider` and `progress` are vertical with `{vertical = true}`.
- `grayed` in `Button_Init` only changes the look of the button. It can still be clicked, so the application can explain
  why it cannot be used.
- `disabled` makes a widget gray and it ignores events. Buttons, `checkbox`, `radio`, `slider`, `slider_entry`,
  `color_picker`, `label_click`, `link`, `tab`, dropdowns and all text entries have it.
- `link` and `url_open` open only http and https URLs. `link` also reacts to the middle mouse button.
- A button with other content than text is made by `button_begin` and `button_end`.
- `alignment_begin`, `alignment_spacer` and `alignment_end` align sliders after labels with different widths.

All of this is shown in [examples/controls](../../examples/controls/main.odin).

## Slider with a number

`slider_entry` shows a number of any integer or float type. The user can drag it or write it:

```odin
dvui.slider_entry(&zoom, "Zoom %.2f", {min = 0.1, max = 2, interval = 0.01})
dvui.slider_entry(&size, "Size %d px", {min = 8})
```

- The format is the same as in `core:fmt`. `label` in `Slider_Entry_Init` shows another text instead of the number.
- Writing starts by Enter, by clicking with Ctrl (Cmd on macOS) or by tapping with a finger. Enter or leaving the widget
  confirms the number, which is then limited to `min` and `max`. Escape cancels it.
- `interval` is used for dragging and for the left and right arrows. Any number can be written.
- Without `min` or `max` the number changes the faster, the further the user drags it.

More numbers next to each other are made by a loop:

```odin
for &value, i in position {
	dvui.slider_entry(&value, "%.2f", opts = {id_extra = i, expand = .Horizontal})
}
```

An example is [examples/numbers](../../examples/numbers/main.odin). To only write numbers use
[`text_entry_number`](text.md#writing-numbers-and-colors).

## Choosing a color

`color_picker` works directly with `Color`:

```odin
if dvui.color_picker(&background) do save_settings()
dvui.color_picker(&highlight, {sliders = .HSV, alpha = true})
```

- Saturation grows to the right in the square and value (brightness) to the top. The bar changes hue. All of them can be
  changed by the mouse and arrows.
- `sliders` are `RGB`, `HSV` or `None`. `no_hex` hides the field for writing the color.
- `vertical` places everything below the square. Otherwise it is next to it.
- Without `alpha` the user neither sees nor changes transparency of the color.
- When the color becomes gray or black, the widget remembers its hue. It is used again when the user adds saturation.

An example is [examples/colors](../../examples/colors/main.odin). To only write a color use
[`text_entry_color`](text.md#writing-numbers-and-colors).

## Getting events to the window

The application reads events from SDL and passes them to the backend between frames:

```odin
event: sdl.Event
for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
	if event.type == .QUIT do return
	dvui_sdl3.add_event(&backend, &window, &event)
}
```

`add_event` also passes events to windows made by [`os_window`](os-windows.md) and ignores events of other
windows. Another backend can use `window_add_key`, `window_add_mouse_motion`,
`window_add_mouse_button`, `window_add_mouse_wheel`, `window_add_mouse_leave`, `window_add_text`
and `window_add_composition`. Fingers on a touch screen are the buttons `Touch_0` to `Touch_9`.
All of them except `window_add_mouse_leave` return whether the event belongs to GUI, which matters only for
[GUI over other content](overlay.md).

An application which creates the window itself without `init_window` should call
`sdl.SetHint(sdl.HINT_IME_IMPLEMENTED_UI, "composition")` before it, so composed characters are shown right in the text.

When something changes in another thread, call `window_wake` from it. It starts the next frame without waiting for
an event. [Dialogs and toasts](dialogs.md#other-threads) can be added from other threads directly.

## Keyboard

| Key | Action |
|---|---|
| Tab, Shift+Tab | Moves focus to the next or previous widget. |
| Arrows | Move focus to the closest widget in that direction. They change the value of a slider with focus. |
| Arrows, Page Up, Page Down, Home, End | Move the [cursor of a table](grids.md#cursor) with focus. |
| Shift+arrows, Ctrl+arrows, Space, Ctrl+A | Change [selected rows](grids.md#selecting-rows) in a table which allows it. |
| Enter, F2, writing, Delete | Change a [text in a table](grids.md#editing-text-in-cells) which can be edited. |
| Arrows, Page Up, Page Down | [Scroll the content](scrolling.md) when focus is in an area with a scroll bar. |
| Enter, Space | Click the widget with focus. |
| Delete | Closes the focused [tab](widgets.md#tabs) if it has a cross. |
| Ctrl+plus, Ctrl+minus | Change [`Window.zoom`](rendering.md#frame), which makes everything larger or smaller. |
| Ctrl+C, Ctrl+A | Copy the selected text or select everything in a [text with focus](text.md#longer-texts). |
| Shift+arrows | Extend the selection by a character or line. With Ctrl by a word. |
| Shift+Home, Shift+End | Extend the selection to the beginning or end of the line. With Ctrl of the whole text. |
| Middle mouse button | On Linux it pastes the last selected text into a [field](text.md#writing-text). |

These also work in a field for writing text with focus:

| Key | Action |
|---|---|
| Arrows, Home, End | Move the cursor. In a single line the up and down arrows move focus. |
| Ctrl+X, Ctrl+V | Cut the selected text or paste text from the clipboard. Shift+Delete and Shift+Insert do the same. |
| Ctrl+Z, Ctrl+Y | Undo the last change of the text or do it again. Ctrl+Shift+Z also does the latter, on macOS only Cmd+Shift+Z. |
| Backspace, Delete | Delete the selection or a character before or after the cursor. With Ctrl a word, with Ctrl+Shift a part of the line. |

The field marks other keys as handled, so writing does not start shortcuts which are processed after it. It leaves
Escape, Page Up, Page Down, F1 to F24 and keys with Ctrl or Cmd, for example Ctrl+S.

On macOS there is Cmd instead of Ctrl with a letter, plus and minus. Backspace and Delete delete a word with Option and
a part of the line with Cmd. Arrows move the cursor or extend the selection by a word with Option and to the end of the
line or text with Cmd.

- `Options.tab_index` changes the order of widgets for Tab. Widgets with zero are skipped.
- Tab, arrows, Enter and Space work outside of texts only without Ctrl, Alt and Cmd, so Alt+Enter or Alt+left arrow is
  free for the application. The same holds for scrolling by Page Up and Page Down.
- Keys can be changed in `Window.keybinds`, for example `window.keybinds[.Activate] = {{key = .Enter}, {}}`. An action is
  turned off by `window.keybinds[.Zoom_In] = {}`.
- `focus_set` gives focus to a widget and `focused_id` returns which widget has it.
- When the user switches to another window of the operating system, the widget keeps focus but does not show it. Custom
  widgets which do not use `widget_draw_focus` find it out by `focus_is_shown`.
- Each [subwindow](subwindows.md#keyboard-focus) has its own focus. Tab and arrows do not leave it.
- When the widget with focus disappears or is disabled, Tab continues from its place.
- `focus_next` and `focus_prev` move focus like Tab and Shift+Tab.

### Groups for Tab and arrows

Tab goes through `focus_group` in one step as if it was one widget. Arrows move focus inside of it:

```odin
if dvui.focus_group({dir = .Horizontal}) {
	for tool, i in tools do if dvui.button(tool.name, opts = {id_extra = i}) do use(tool)
}
```

- Tab returns to the widget which had focus last in the group.
- With `dir` arrows in this direction go through widgets according to `tab_index`, and with `wrap` they continue after
  the last one with the first one. The group leaves other arrows. Without `dir` arrows move focus to the closest widget
  in the group.
- `radio_group` is the same for `radio`. An arrow also chooses the button, so `radio` returns `true`. Tab goes to
  the chosen one.
- `scroll_area` belongs around the group, not into it. Inside, arrows would scroll the content instead of moving focus.
- A group inside of another one does nothing.

`tab_index_group` puts widgets next to each other in the order for Tab. Their `tab_index` is then used only inside and
the parameter orders the whole group. With zero Tab skips all of them:

```odin
if dvui.tab_index_group(1) {
	dvui.button("Second", opts = {tab_index = 2})
	dvui.button("First", opts = {tab_index = 1})
}
```

None of these groups changes the layout.

### Finding a widget

A widget can be found by the name in `Options.tag`. For example to give it focus:

```odin
if dvui.button("Find") do dvui.focus_set(dvui.tag_get("search").id)
```

## Dragging between widgets

`drag_source` lets the user drag the previous widget in the same parent and `drop_target` lets the user drop something
on the previous widget. A value is carried and the target accepts it by its type:

```odin
for file, i in files {
	dvui.label(file.name, opts = {id_extra = i})
	if dvui.drag_source(file) {
		if dvui.drag_image() do dvui.label(file.name)
	}
}
if dvui.box({}, {background = true}) do dvui.label("Trash")
if file, ok := dvui.drop_target(File); ok do delete_file(file)
```

- The value is copied when dragging starts. Memory to which it points must exist until its end. The source can
  disappear in the meantime.
- A button can be dragged too, dragging does not click it. Widgets inside of the source work normally and cannot be used
  for dragging it.
- A finger must hold the widget first, because its movement scrolls.
- `drag_source` returns whether the user drags this widget. Content of `drag_image` is shown next to the mouse or above
  the finger.
- The target under the mouse is highlighted by itself. When targets are nested, the inner one has priority. Call
  `drop_target` more times for more types.
- Dragging to the edge of a `scroll_area` which contains the target under the mouse scrolls it.
- `dragged` returns the value which is dragged now. It is useful for marking all possible targets. A target which does
  not want the value should be `disabled`. When `drop_target` returns the value, `dragged` no longer does, so the
  application can free the value immediately:

```odin
file, is_dragged := dvui.dragged(File)
accepts := is_dragged && file.folder != folder
if dvui.box({}, {background = true, style = .Highlight if accepts else .Content}) do folder_widgets(folder)
if file, ok := dvui.drop_target(File, disabled = !accepts); ok do move_file(file, folder)
```

It is shown in [examples/containers](../../examples/containers/main.odin). [`reorder`](widgets.md#reorder) is for
changing the order of items and
[`tree_drop`](widgets.md#tree) for moving rows of a tree.

## Events in custom widgets

A widget which only needs clicking can use `widget_clicked`. It also returns whether the mouse is over the widget:

```odin
color_button :: proc(color: dvui.Color, opts: dvui.Options = {}, loc := #caller_location) -> bool {
	defaults := dvui.Options{name = "Color button", min_size_content = dvui.Size{16, 16}}
	wd := dvui.widget_init(dvui.options_override(defaults, opts), loc = loc)
	dvui.widget_register(&wd)
	defer dvui.widget_finish(&wd)

	dvui.tab_index_set(&wd)
	clicked, hovered := dvui.widget_clicked(&wd)
	color := dvui.color_lighten(color, 10) if hovered else color
	dvui.rect_fill(dvui.widget_rect_scale(&wd, .Border).r, {}, color)
	dvui.widget_draw_focus(&wd)
	return clicked
}
```

Other widgets go through `events` themselves. `event_match` tells which events belong to the widget:

```odin
for &e in dvui.events() {
	if !dvui.event_match(&e, &wd) do continue
	#partial switch ev in e.kind {
	case dvui.Mouse_Event:
		if ev.action == .Press && ev.button == .Right {
			e.handled = true
			show_details()
		}
	}
}
```

- Positions are in pixels. `point_from_physical` converts them to logical units.
- A handled event is hidden from other widgets.
- After `mouse_capture` the widget gets the movement of the mouse and the release of its button also when the mouse is
  outside. `mouse_release` ends it. The window ends it itself when nobody handles the release of the button.
- `mouse_dragged` tells dragging from a click with a slightly moving hand while the mouse is captured.
- `Focus` comes before pressing the left button. A widget which wants focus calls `focus_set(wd.id, &e)`, so keys pressed
  later in the same frame go to it.
- `Wheel_Event` comes after turning the wheel. It belongs to the widget under the mouse even when another widget has
  captured the mouse.
- `Text_Event` is text written by the user. The widget with focus gets it only when it calls `text_input_request` in
  every frame. Events of keys come too, but text cannot be written according to them.
- `Position` is the last event of the frame. Use it for hovering and for `cursor_set`. After releasing a finger it is
  outside of the window.
- `keybind_match` compares a key with an action from `Window.keybinds` or with a `Keybind`:

```odin
save_bind := dvui.Keybind{key = .S, control = true}
if ev.action == .Down && dvui.keybind_match(ev, save_bind) do save()
```

`mouse_captured` returns whether a widget has captured the mouse, usually to look pressed. `clipboard_set` and
`clipboard_get` work with text in the clipboard of the operating system.

Keyboard shortcuts for the whole application can be processed at the beginning of the frame without `event_match`.
