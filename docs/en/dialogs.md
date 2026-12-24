# Dialogs and toasts

Everything here is shown in [examples/dialogs](../../examples/dialogs/main.odin).

| Procedure | Meaning |
|---|---|
| `dialog` | Window with a message and a response of the user, called in every frame. |
| `dialog_add` | The same, but called only once, also from another thread. |
| `toast` | Message which disappears by itself. |

## Dialog

`dialog` is shown while its variable is `true`. When the user closes it, it changes the variable to `false` and returns
the response:

```odin
if dvui.button("Delete") do confirm = true
if dvui.dialog(&confirm, "Delete", "Do you want to delete it?", {ok = "Delete", cancel = "Cancel"}) == .Ok {
	delete_file()
}
```

- The response is `.None` until the user closes the dialog. The closing button in the header and Escape mean `.Cancel`,
  also when the dialog has only one button.
- The button `Ok` has keyboard focus, so Enter confirms the dialog. `default_button` in `Dialog_Init` changes it,
  `.None` means no button.
- Buttons are in the order usual on the operating system. `Window.button_order` changes it.
- Nothing else can be used while the dialog is shown, unless `not_modal` is set.
- Lines are at most 400 logical units long. Set `max_size_content` in options to change it. A message which is too
  high can be scrolled.
- Use [`floating_window`](subwindows.md#window) for other content.

## Dialog from any place

`dialog_add` is called only once and nothing has to remember that the dialog is shown. It is useful for example for
errors:

```odin
if !save() do dvui.dialog_add("Error", "The file cannot be saved.")
```

The response comes to the procedure `on_close`:

```odin
answered :: proc(response: dvui.Dialog_Response, user_data: rawptr) {
	state := (^State)(user_data)
	if response == .Ok do state.files = 0
}
dvui.dialog_add("Delete", "Really?", {cancel = "Cancel", on_close = answered, user_data = state})
```

- `on_close` is called in the thread with GUI at the end of the frame. It must not make widgets, but it can add another
  dialog or a toast. `user_data` must exist until then.
- When more dialogs are added, all of them are shown.
- The dialog is centered on the subwindow from which it was added.
- Dialogs which are still shown in `window_destroy` disappear without calling `on_close`.

## Toast

```odin
if dvui.button("Save") {
	save()
	dvui.toast("Saved")
}
```

- It disappears after 5 seconds or after `duration`. With `until_click` it does not disappear by itself.
- The user can close it by a click. It does not take keyboard focus.
- More toasts are below each other. The same message is not shown twice, it only starts measuring time again.
- It is over all other widgets including dialogs.

`area` shows the toast in a `floating_window`:

```odin
window := dvui.floating_window_begin()
if dvui.button("Copy") do dvui.toast("Copied", {area = window.id})
dvui.floating_window_end(window)
```

In another widget, call `toasts_show` with its ID:

```odin
box := dvui.box_begin()
if dvui.button("Copy") do dvui.toast("Copied", {area = box.id})
dvui.toasts_show(box.id, dvui.widget_rect_scale(box, .Content).r)
dvui.box_end(box)
```

When the window or the widget disappears, its toasts move to the whole window, so messages are not lost.

## Other threads

`dialog_add` and `toast` can be called from any thread and also outside of a frame. They need `window` then:

```odin
dvui.toast("The job is done", {window = &state.window})
```

- The next frame starts by itself, `window_wake` is not needed.
- Texts are copied, so they can be freed immediately.
- The window must not be destroyed before the thread ends.
