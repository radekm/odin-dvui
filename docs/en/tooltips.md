# Tooltips

Everything described here is shown in [examples/tooltips](../../examples/tooltips/main.odin).

`tooltip` shows a text when the mouse stays over the previous widget:

```odin
if dvui.button("Save") do save()
dvui.tooltip("Writes changes to the disk")
```

- The previous widget is the last one which ended in the same parent, for example a whole `box`. It can also be disabled.
- Another place is given in pixels by `rect`.
- It appears after `Window.tooltip_delay`, which is half a second, or after its own `delay`. When the mouse
  comes from another widget with a tooltip, it appears immediately.
- It disappears when the mouse leaves the widget or when the user presses a button of the mouse over it. Then the mouse
  must leave and return to show it again.
- Fingers do not show it.
- Lines are at most 400 logical units long. Change it by `max_size_content` in options.
- In a loop it needs its own `id_extra`, as other widgets do.

| `position` in `Tooltip_Init` | Where the tooltip is |
|---|---|
| `.Below` | Below the widget, or above it when there is not enough space. It is the default. |
| `.Right` | To the right of the widget, or to the left. |
| `.Mouse` | Next to the place where the mouse was when the tooltip appeared. |

With `rect` in options the tooltip is there, in logical units of the whole window.

## Other content

The block of `floating_tooltip` can contain any widgets:

```odin
dvui.label("Disk")
if dvui.floating_tooltip({interactive = true}) {
	dvui.label("Almost full")
	if dvui.button("Clean") do clean()
}
```

- With `interactive` the mouse can move into the tooltip and use its widgets. Otherwise widgets below the tooltip react
  to the mouse.
- Widgets in an interactive tooltip can have their own tooltips.
- Use a [popup](dropdowns.md#popup) for something that should stay visible after the mouse leaves.

## Part of a text

`text_tooltip` adds text with a tooltip into [`text_layout`](text.md#longer-texts):

```odin
if dvui.text_layout() {
	dvui.text_add("The file is ")
	dvui.text_tooltip("read-only", "You are not its owner.")
}
```

For other settings use `text_hover`. When the mouse is not over the text, the rect is empty and nothing is shown:

```odin
r, _ := dvui.text_hover("read-only")
dvui.tooltip("You are not its owner.", {rect = r, delay = 0})
```
