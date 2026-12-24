# Dropdowns and popups

Everything here is shown in [examples/dropdowns](../../examples/dropdowns/main.odin).

## Dropdown

`dropdown` shows the chosen text. After a click the user chooses another one from a menu:

```odin
if dvui.dropdown(&size, {"Small", "Medium", "Large"}) do resize()
```

- The choice is an index of any integer type. The result says whether it changed.
- When the choice is `Maybe`, `nil` means that nothing is chosen. The user can return to it by the first item, unless
  `no_clear` is set. `placeholder` is the text for this state.
- An index outside of the texts is shown as if nothing was chosen.

`dropdown_enum` works directly with an enum or `Maybe` with it:

```odin
dvui.dropdown_enum(&align)
dvui.dropdown_enum(&quality, {names = {"Nízká", "Vysoká"}})
```

It shows names from the enum with spaces instead of underscores. Other names are in `names` in the order of the enum.

## Dropdown with a menu

The block of `dropdown_menu` is a [menu](menus.md), so items can have icons and be disabled:

```odin
if dvui.dropdown_menu(tools[current].name) {
	for tool, i in tools {
		if dvui.menu_item(tool.name, {icon = tool.icon, selected = i == current}, {id_extra = i}) do current = i
	}
}
```

`selected` marks the current choice. The menu opens so that this item is over the dropdown.

A dropdown with other content than text is made by `dropdown_begin`, `dropdown_open` and `dropdown_end`:

```odin
d := dvui.dropdown_begin()
color_sample(color)
dvui.label("Color", opts = d.content_options)
if dvui.dropdown_open(d) {
	if dvui.menu_item("Red") do color = dvui.RED
}
dvui.dropdown_end(d)
```

## Combo box

`combo_box` is a [`text_entry`](text.md#writing-text) with a button which shows texts to choose from. The user can also
write any other text:

```odin
if dvui.combo_box(&font_size, {"10", "12", "14"}) do update_font(strings.to_string(font_size))
```

- The results are the same as for `text_entry`. Choosing a text changes it too.
- `entry` in `Combo_Box_Init` has settings of the text, for example `{entry = {placeholder = "Size"}}`.
- `chosen_out` receives the index of the text which the user has just chosen.
- The menu is not opened by writing. It always shows all given texts.

## Suggestions

`suggestion` adds a menu which helps the user during writing to any `text_entry`. The application decides what is in it:

```odin
entry: dvui.Widget_Data
dvui.text_entry(&city, opts = {data_out = &entry})
if dvui.suggestion(&entry) {
	for name, i in cities {
		if !strings.has_prefix(name, strings.to_string(city)) do continue
		if dvui.menu_item(name, opts = {id_extra = i}) do dvui.text_entry_set(&entry, &city, name)
	}
}
```

- Call it right after the entry and always when the entry is shown.
- It opens when the entry gets focus and when the user changes the text. This can be turned off by `no_open_on_focus`
  and `no_open_on_text`. In a single line it is always opened by the up and down arrows.
- Focus stays in the entry, so the user can continue writing.
- No item is highlighted at first and Enter then belongs to the entry. After highlighting an item by an arrow or the
  mouse, Enter chooses it.
- When the block does not make any widget, nothing is shown.
- `max_size_content` in options limits the height of the menu.

`text_entry_set` replaces the whole text and moves the cursor to its end. Unlike a direct change of the builder, the user
can undo it. Limits of the entry, such as `limit` and `allowed_characters`, apply too. It returns whether the text
changed.

## Popup

`popup` shows any widgets until the user clicks elsewhere or presses Escape:

```odin
button: dvui.Widget_Data
if dvui.button("Volume", opts = {data_out = &button}) do show_volume = true
if dvui.popup(&show_volume, {from = dvui.widget_rect_scale(&button, .Border).r}) {
	dvui.slider(&volume)
}
```

- It is below the place in `from` or above it when there is not enough space. Without `from` it is in the middle of
  the current [subwindow](subwindows.md).
- The click which closes it does nothing else.
- It gets keyboard focus. After closing, focus returns to the widget which had it before.
- The application closes it by setting its variable to `false`. `menu_close` inside of it does the same.
- Choosing an item in a menu inside of the popup closes only the menu.

## Mouse and keyboard

- The user can press the button on a dropdown, move to an item and release it there. When the menu does not fit into
  the window, it scrolls while the mouse is above or below it.
- Enter, Space or the down arrow open a dropdown. Keys then work as in other [menus](menus.md#keyboard).
