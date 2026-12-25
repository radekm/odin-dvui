# Scrolling

`scroll_area` shows a part of its content. The user scrolls it by the mouse wheel, a scroll bar, a finger or
the keyboard:

```odin
if dvui.scroll_area({}, {expand = .Both}) {
	for item, i in items do dvui.label(item, opts = {id_extra = i})
}
```

- Children are placed below each other. Only the last one can be expanded vertically.
- The area wants to be as large as all its content. Limit it by `max_size_content` or put it where it cannot get more
  space.
- Horizontal scrolling is enabled by `{horizontal = .Auto}` and vertical is disabled by `{vertical = .None}`.
- When a widget inside gets focus, the area scrolls to it. `scroll_to_rect` scrolls areas to any place.
- What the area does not use, because it is already at its end, goes to the area around it. It applies to the wheel and
  fingers.
- Speed of the wheel is in `Window.scroll_speed`. It scrolls horizontally with Shift.

All of this is shown in [examples/scrolling](../../examples/scrolling/main.odin).

## Scroll bars

| `vertical_bar`, `horizontal_bar` | Meaning |
|---|---|
| `.Auto` | Visible only when the content does not fit. |
| `.Auto_Overlay` | The same, but it is drawn over the content and does not take its space. |
| `.Show` | Always visible. |
| `.Hide` | Never visible, scrolling still works. |

A separate scroll bar for your own widget is made by `scroll_bar`. It is
horizontal unless it has `{vertical = true}`.

## Position

The area remembers its position. When the application needs to read or change it, it passes its own `Scroll_Info`:

```odin
if dvui.button("To the end") do dvui.scroll_to(&state.scroll, max(f32))
if dvui.scroll_area({info = &state.scroll}, {expand = .Both}) {
	...
}
```

- `offset` is the top left corner of the visible part, `viewport_size` is its size and `virtual_size` is the size of all
  content.
- The position is changed by `scroll_to`, `scroll_by`, `scroll_by_pages` and `scroll_to_fraction`. They scroll
  vertically without another parameter.
- `virtual_size` is computed at the end of the area. So scroll to something that was just added after it.

An area which stays at the end even when the content grows:

```odin
at_end := info.offset.y >= dvui.scroll_max(info^)
if dvui.scroll_area({info = info}, {expand = .Both}) {
	...
}
if at_end && info.user_scroll.y >= 0 do dvui.scroll_to(info, max(f32))
```

When something is added or removed before the visible part, the content would move. Set `lock_visible` in such a frame
and the first visible child stays at its place.

## Many rows

With the mode `.Given` the application sets the size of the content. Then it is enough to create only visible rows:

```odin
ROW_HEIGHT :: 24
info.virtual_size.h = f32(len(rows)) * ROW_HEIGHT
if dvui.scroll_area({info = info, vertical = .Given}, {expand = .Both}) {
	first := max(int(info.offset.y / ROW_HEIGHT), 0)
	last := min(first + int(info.viewport_size.h / ROW_HEIGHT) + 2, len(rows))
	for i in first ..< last {
		r := dvui.Rect{0, f32(i) * ROW_HEIGHT, 0, ROW_HEIGHT}
		dvui.label(rows[i], opts = {id_extra = i, rect = r, expand = .Horizontal})
	}
}
```

The position is `f32`. For content higher than 2 million units it is precise only to a quarter of a unit and
the precision continues to decrease with the height.

## Synchronized areas

The header of a table is another area which scrolls together with the table. To move both in the same frame, pass them
the same `frame_offset` and after them copy `offset` from the one scrolled by the user. Visible parts of both must have
the same size, otherwise they do not reach the same end. Thickness of the scroll bar is `SCROLL_BAR_SIZE`.

## Dragging

A widget which lets the user drag something can call `scroll_drag` in every frame during dragging. When the mouse is
outside of the area, the area scrolls. With the parameter `edge` it scrolls also when the mouse is inside near the edge.
`text_layout` and `text_entry` do it already. It does not work from inside of a [subwindow](subwindows.md) which is over
the area.
