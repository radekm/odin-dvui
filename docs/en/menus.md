# Menus

Everything here is shown in [examples/menus](../../examples/menus/main.odin).

## Menu bar

```odin
if dvui.menu({dir = .Horizontal}, {expand = .Horizontal}) {
	if dvui.submenu("File") {
		if dvui.menu_item("Open", {shortcut = "Ctrl+O"}) do open_file()
		if dvui.submenu("Open recent", {disabled = len(names) == 0}) {
			for name, i in names do if dvui.menu_item(name, opts = {id_extra = i}) do open_recent(i)
		}
		dvui.separator({expand = .Horizontal})
		if dvui.menu_item("Quit") do quit = true
	}
}
```

- `menu` is always visible. Without `dir` it is vertical and its submenus are next to it.
- `submenu` is an item which opens another menu. The block runs only while that menu is open.
- `menu_item` returns `true` when the user chooses it. The whole menu then closes, with `keep_open` it stays open.
- `shortcut` is only a text. The application must process the key itself, see
  [Events in custom widgets](input.md#events-in-custom-widgets).
- `icon` is an [icon](icons.md) in the TinyVG format shown before the text. The text can be empty.
- An item with other content is made by `menu_item_begin` and `menu_item_end`.
- Other widgets can be in a menu too, for example `separator` or `checkbox`. They do not close it. `menu_close` closes
  all menus around the place where it is called.
- A menu which does not fit into the operating system window can be scrolled.

## Context menu

`context_menu` is opened by the right mouse button or by holding a finger:

```odin
if dvui.box() {
	show_picture()
	if dvui.context_menu() {
		if dvui.menu_item("Copy") do copy_picture()
	}
}
```

- It works in the whole parent. For a widget without children pass its place in `rect`:

```odin
row: dvui.Widget_Data
dvui.label(name, opts = {id_extra = i, data_out = &row})
if dvui.context_menu({rect = row.rect_scale.r}, {id_extra = i}) {
	if dvui.menu_item("Remove") do remove(i)
}
```

- When there are more of them at the same place, the first one in the code opens. So put the menu of the whole parent at
  its end.
- Options are for the opened menu, for example its colors.
- `Window.hold_duration` is how long the user must hold a finger. Holding a text which can be selected
  [selects a word](text.md#selecting-by-a-finger) instead.

## Mouse

- A click opens a submenu. When one is open, others open when the mouse comes over them.
- The user can also press the button on a submenu and release it on an item or another widget, for example
  a checkbox.
- A submenu stays open when the mouse goes to it over other items.
- A click elsewhere closes the menu. The widget under the mouse gets the click too.

## Keyboard

- Tab goes to the whole menu as if it was one widget and arrows move inside of it. Enter or Space chooses an item.
- The arrow in the direction of a submenu opens it and the left arrow returns from it. In submenus of a horizontal menu
  the left and right arrows go to its neighbors.
- Escape closes all menus.
- After closing, keyboard focus returns to the widget which had it before. So writing into a text entry can continue.
  When the application calls `focus_set` after choosing an item, its choice wins.
