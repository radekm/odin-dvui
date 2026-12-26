# Widgets and layout

## First widgets

```odin
if dvui.window_begin(&window) {
	if dvui.box({}, {expand = .Both, background = true, style = .Window}) {
		dvui.label("Hello!", opts = {gravity_x = 0.5})
		dvui.labelf("%v items", count)
	}
	wait = dvui.window_end(&window)
}
```

- Widgets are made again in each frame. What must be remembered is held by the application or by
  [stored data](#stored-data).
- `box` ends itself at the end of the block. It is always used with `if`, otherwise the program does not compile.
- Waiting for the next frame is described in [rendering](rendering.md#frame).

All of the following is shown in [examples/layout](../../examples/layout/main.odin) and
[examples/containers](../../examples/containers/main.odin).

| Widget | Use |
|---|---|
| `box` | Places children below or next to each other. |
| `group_box` | Like a vertical `box`, but with a border and a title in it. It is shown in [examples/controls](../../examples/controls/main.odin). |
| `overlay` | Places each child into its whole area, so they can overlap. |
| `flexbox` | Places children next to each other and continues in a [new row](#flexbox). |
| `grid_layout` | Aligns children into [columns and rows](#grid-layout), for example in a form. |
| `expander` | Heading which [shows or hides](#expander) what is after it. |
| `paned` | [Two panes](#paned) with a handle between them which the user can drag. |
| `tabs` | [Tabs](#tabs) by which the user switches the content. |
| `reorder` | List whose items the user can [move](#reorder). |
| `tree` | [Tree](#tree) whose branches the user can expand and collapse. |
| `scale` | Makes its content [larger or smaller](#scale). |
| `scroll_area` | Shows a part of its content and lets the user [scroll](scrolling.md) it. It is shown in [examples/scrolling](../../examples/scrolling/main.odin). |
| `cache_size` | Remembers the size of its content, so [long lists](scrolling.md#rows-with-different-heights) are fast. |
| `grid` | [Table](grids.md) with headers and any number of rows. |
| `plot` | [Plot](plots.md) with lines and bars. |
| `label` | Text, can have more lines. |
| `labelf` | Like `label`, but formats text like `core:fmt`. |
| `text_layout` | [Longer text](text.md#longer-texts) with different fonts. Breaks lines and can be selected and copied. |
| `text_entry` | [Field for writing text](text.md#writing-text), also with more lines or for a password. |
| `text_entry_number`, `text_entry_color` | [Field for writing a number or a color](text.md#writing-numbers-and-colors). |
| `dropdown`, `combo_box` | [Choice from a menu](dropdowns.md). |
| `tooltip` | [Help for the previous widget](tooltips.md) when the mouse is over it. |
| `dialog`, `toast` | [Question or message for the user](dialogs.md). |
| `spacer` | Empty space. |
| `separator` | Line between widgets. |
| `floating_widget` | [Shows its children over other widgets](subwindows.md). Is in [examples/subwindows](../../examples/subwindows/main.odin). |

Buttons and other controls are described in [input](input.md), icons in [icons](icons.md) and images in
[images](images.md).

## Options

A widget has at most two structs with settings. The first one is only for that kind of widget, for example `Box_Init`.
The second one is `Options` and it is the same for all widgets.

```odin
dvui.box({dir = .Horizontal}, {expand = .Horizontal, margin = dvui.rect_all(4)})
dvui.label("Total", {align = {1, 0}}, {min_size_content = dvui.Size{80, 0}})
```

A field which is not set means the default value of the widget or theme. Zero is a real zero, so `margin = dvui.Rect{}`
removes the margin the widget would otherwise have.

| Fields | Meaning |
|---|---|
| `expand` | Direction in which the widget takes free space. |
| `gravity_x`, `gravity_y` | Position in free space, 0 is left or top, 1 is right or bottom. |
| `margin`, `border`, `padding` | Edges from the outside to the inside. |
| `min_size_content`, `max_size_content` | Limits of the size without edges. An unlimited dimension is `UNLIMITED`. |
| `rect` | Fixed position in the parent. The parent then ignores the widget when it places others. |
| `background`, `corners`, `box_shadow` | Look of the background. |
| `style`, `color_fill`, `color_text`, `color_border` | Colors or [gradients](geometry-and-colors.md#gradients). `style` selects colors from the theme. |
| `ninepatch_fill` | [Image](images.md#ninepatch) over the background. |
| `color_fill_hover`, `color_fill_press`, `color_text_hover`, `color_text_press` | Colors under the mouse and when pressed. |
| `font`, `rotation` | Text and its rotation. |
| `theme` | Different theme than the one of the window. |
| `id_extra` | Distinguishes widgets made at the same place in the code. |
| `tab_index` | Order for Tab, zero skips the widget. |
| `tag` | Name for finding the widget by `tag_get`. |
| `data_out` | Where to copy `Widget_Data`, for example to get the ID or position of the widget. |

Use `options_override` to combine your own defaults with options from the caller. `options_strip` keeps only colors, font,
rotation and theme, which is useful for widgets inside of another one.

## Layout

`box` places children according to their options:

- Children with gravity 0 in the direction of the box are placed from the start and those with gravity 1 from the end.
- Children with gravity between 0 and 1 are placed into the whole box, so they can overlap others.
- The remaining space is divided among children expanded in the direction of the box. With `equal_space` all children
  get the same space.

Sizes of children are known only at the end of the box, so space is divided according to the previous frame. When sizes
change, widgets request another frame themselves. That is why a new widget may get to its right place in the second
frame.

Directly in the window widgets are placed below each other. A vertically expanded widget must be the last one there.

### Flexbox

```odin
if dvui.flexbox({justify_content = .Start}, {expand = .Horizontal}) {
	for tag, i in tags do if dvui.button(tag, opts = {id_extra = i}) do remove(tag)
}
```

- Children have their minimal size, `flexbox` ignores their `expand` and gravity.
- By default all rows together are in the middle. `.Start` moves them to the left.
- With `border_collapse` children overlap by the given distance, so they can have a common border.
- To know the row and column of a child, use `flexbox_begin` and read `row` and `col` inside of the child.

### Grid layout

`grid_layout` aligns children into columns and rows, for example in a form:

```odin
if dvui.grid_layout({cols = 2}, {expand = .Horizontal}) {
	dvui.grid_layout_span()
	dvui.label("Contact", opts = {font = theme.font_heading})

	dvui.label("Name", opts = {gravity_y = 0.5})
	dvui.text_entry(&name, opts = {expand = .Horizontal})

	dvui.spacer() // Empty cell.
	dvui.checkbox(&agree, "I agree")
}
```

- Each child is one cell. The next row starts after the last column. Use `box` for more widgets in one cell.
- Columns and rows are as large as their largest child. `expand` and gravity place a smaller child in its cell.
- Columns with a child which has `expand = .Horizontal` share the remaining width in the ratio of their sizes. Rows do
  the same with `.Vertical`.
- When there is not enough space, expanded columns and rows get smaller first. Then all columns get narrower in the same
  ratio and the last rows get lower. Put `grid_layout` into `scroll_area` when it can be higher than the window.
- `grid_layout_span(2)` before a child makes it take two columns. Without a number it takes all to the end of the row.
  When there are not enough columns, the child starts a new row. `expand` of such a child does not expand its columns.
- A child with `rect` is not a cell.

Use [`grid`](grids.md) for a table with headers, many rows or cells which can be selected.

### Expander

```odin
if dvui.expander("Details", opts = {expand = .Horizontal}) {
	dvui.label("Size: 10 kB")
}
```

`expander` is only the heading. The content belongs to the same parent as the heading and is made only when it is
expanded. The widget remembers whether it is expanded. When the application wants to know or change it, it sets
`expanded` to its variable.

### Paned

```odin
if dvui.paned({collapsed_size = 400, pane = &pane}, {expand = .Both}) {
	if dvui.paned_first() {
		if dvui.button("Settings") do pane = .Second
	}
	if dvui.paned_second() {
		if dvui.paned_collapsed() {
			if dvui.button("Back") do pane = .First
		}
		dvui.label("Settings")
	}
}
```

- The first pane is on the left, or above with `vertical`. Children of a pane are placed below each other.
- `paned` does not reserve space for both panes, so expand it or set `min_size_content`.
- The user changes the ratio between 0 and 1 by dragging. When the application wants to know or change it, it sets
  `ratio` to its variable. `paned_animate_ratio` changes it gradually. The initial ratio is `default_ratio`.
- When `paned` is smaller than `collapsed_size`, it shows only one pane. `pane` says which one, without it the larger
  one is shown. The ratio does not change, so it is the same again when there is enough space.
- With `autofit` the first pane has the size of its content at the beginning. `paned_autofit` does it again at any time.
- The handle is visible only when the mouse is over it. `handle_show_distance` shows it already when the mouse is near.
- When the user hides a pane by dragging, the gap with the handle stays at the edge. It disappears only when `paned`
  is collapsed.
- A pane which is not visible is not made, so widgets in it forget their state.

`paned_collapsed`, `paned_animate_ratio` and `paned_autofit` belong to the closest `paned` around.

### Tabs

```odin
if dvui.tabs({}, {expand = .Horizontal}) {
	if dvui.tab(page == .Colors, "Colors") do page = .Colors
	if dvui.tab(page == .Fonts, "Fonts") do page = .Fonts
}
switch page {
case .Colors:
	color_settings()
case .Fonts:
	font_settings()
}
```

- The application remembers which tab is active. `tab` returns `true` when the user chose it by a click or an arrow.
- The Tab key goes to all tabs at once, to the active one.
- With `vertical` tabs are below each other. They then belong to a horizontal box, to the left of the content.
- Tabs which do not fit can be scrolled. When the active tab changes, it is scrolled into view.

With `open` the tab has a cross which sets the variable to `false`. The middle button of the mouse and the Delete key
on the focused tab do the same. The application removes the tab, so it can ask about saving first:

```odin
closed := -1
if dvui.tabs({}, {expand = .Horizontal}) {
	for file, i in files {
		open := true
		if dvui.tab(active == i, file.name, {open = &open}, {id_extra = file.number}) do active = i
		if !open do closed = i
	}
}
if closed != -1 {
	ordered_remove(&files, closed)
	if active > closed || active == len(files) do active -= 1
}
```

`id_extra` should belong to the file and not to its position, so tabs do not exchange their state after closing one
of them. When the closed tab had focus, the new active one gets it.

`tab_begin` and `tab_end` make a tab with other content than text. Children are next to each other and they can be
buttons:

```odin
t := dvui.tab_begin(page == .Colors)
dvui.icon(palette, opts = t.content_options)
dvui.label("Colors", opts = t.content_options)
if dvui.tab_end(t) do page = .Colors
```

### Reorder

```odin
move: dvui.Reorder_Move
if dvui.reorder(&move) {
	for item in items {
		if dvui.reorder_item({dir = .Horizontal}, {id_extra = item.number, expand = .Horizontal, background = true}) {
			dvui.reorder_handle()
			dvui.label(item.name)
		}
	}
}
dvui.reorder_slice(items[:], move)
```

- The user drags an item by `reorder_handle`, which can be anywhere inside of the item. `icon` replaces its three lines.
- `move` is zero in most frames. After dropping an item at another place it has its old position in `from` and the new
  one in `to`. The application changes the order after the block, for example by `reorder_slice`.
- `id_extra` should belong to the item and not to its position, otherwise items exchange their state.
- The dragged item is over other widgets, so give it a background.
- Dropping the item completely outside of `reorder` leaves it where it was.
- Dragging to the edge of a `scroll_area` scrolls it. It can be around `reorder` or inside of it.

Items are below each other. For another layout put all of them into one `box` or `flexbox`:

```odin
if dvui.reorder(&move) {
	if dvui.flexbox({}, {expand = .Horizontal}) {
		for item in items do item_widgets(item)
	}
}
```

Items can be moved between more lists inside of `reorder_group`. It contains `reorder_list` instead of `reorder`:

```odin
move: dvui.Reorder_Group_Move
if dvui.reorder_group(&move) {
	for column, i in columns {
		if dvui.reorder_list({id_extra = i, min_size_content = dvui.Size{150, 200}}) {
			for card in column.cards do card_widgets(card)
		}
	}
}
dvui.reorder_dynamic(&columns[move.from_list].cards, &columns[move.to_list].cards, move)
```

- Lists are numbered in the order in which they were made. The group does not change the layout and lists can be even in
  different floating windows.
- Give lists some minimal size, otherwise nothing can be dropped into an empty one.
- An item gets a new ID in the new list, so its widgets lose the state which is not held by the application.
- A list which is always empty can be for example a trash can. The application then deletes the item instead of moving it.

### Tree

```odin
if dvui.tree({}, {expand = .Horizontal}) {
	if dvui.tree_branch("Documents", {default_expanded = true}) {
		if dvui.tree_leaf("Notes") do open_notes()
		if dvui.tree_leaf("Letter") do open_letter()
	}
	if dvui.tree_leaf("Trash") do open_trash()
}
```

- The block of `tree_branch` is made only when the branch is expanded. `tree_leaf` returns `true` when it was clicked.
- The tree remembers which branches are expanded, also inside of a collapsed one. It forgets them when the tree is not
  shown. When the application wants to know or change it, it sets `expanded` to its variable.
- The Tab key goes to the whole tree at once. Arrows up and down move between rows. The right arrow expands a branch or
  goes into it, the left one collapses it or goes to the branch around. Enter and Space work as a click.
- `content` in `Tree_Init` are options for boxes with children, for example a line on the left with
  `border = dvui.Rect{x = 1}`. The left margin is the indent.
- `duration` is the time of expanding. Collapsing takes a half of it.
- With `buttons` rows look like buttons and have arrows on the right, as in the examples of DVUI.

Rows can have [icons](icons.md) on the left. The application remembers what is selected:

```odin
init := dvui.Tree_Branch_Init {
	icon          = #load("folder.tvg"),
	icon_expanded = #load("folder_open.tvg"),
	icon_init     = {fill_color = dvui.Color{0xe0, 0xa0, 0x30, 0xff}},
}
if dvui.tree_branch("Documents", init) {
	if dvui.tree_leaf("Notes", {icon = #load("document.tvg"), selected = selected == .Notes}) do selected = .Notes
}
```

Data of any depth are shown by a procedure which calls itself:

```odin
folder_rows :: proc(folder: ^Folder) {
	for child in folder.folders {
		if dvui.tree_branch(child.name, opts = {id_extra = child.number}) do folder_rows(child)
	}
	for file in folder.files {
		if dvui.tree_leaf(file.name, opts = {id_extra = file.number}) do open(file)
	}
}
```

`tree_branch_begin` and `tree_leaf_begin` make a row with other content than text. Children are next to each other and
they can be buttons:

```odin
b := dvui.tree_branch_begin()
dvui.checkbox(&selected, "Documents", opts = b.row.content_options)
if dvui.tree_branch_content(b) {
	if dvui.tree_leaf("Notes") do open_notes()
}
dvui.tree_branch_end(b)
```

- `b.clicked` says whether the row was clicked, for example to select it. It is known after `tree_branch_content`.
- The arrow and icon are before the content. `no_arrow` hides the arrow, for example for an empty branch, and its space
  stays.
- `tree_leaf_end` returns whether the leaf was clicked.

Rows with `drag_value` can be moved by the user. `tree_drop` is called after all rows and returns the result once, when
the user drops something. The application then changes its data:

```odin
entry_rows :: proc(outer: ^Entry) {
	for entry in outer.children {
		opts := dvui.Options{id_extra = entry.number}
		if entry.folder {
			init := dvui.Tree_Branch_Init{expanded = &entry.expanded, drag_value = entry}
			if dvui.tree_branch(entry.name, init, opts) do entry_rows(entry)
		} else {
			dvui.tree_leaf(entry.name, {drag_value = entry}, opts)
		}
	}
}

if dvui.tree() {
	entry_rows(root)
	if drop, ok := dvui.tree_drop(^Entry); ok do move_entry(drop.value, drop.target, drop.place)
}
```

- `value` is the `drag_value` of the dragged row and `target` belongs to the row where it was dropped. `place` says
  whether it should be `.Before` the target, `.After` it or `.Into` it.
- `target` is `nil` when the value was dropped into the tree itself. It happens in an empty tree and with `only_into`.
- The value is copied when dragging starts. Use a pointer or a number which identifies the row. All rows must have the
  same type, more kinds of rows can be in a union.
- Edges of a branch are places before and after it, its middle is inside of it. Under the row of an expanded branch is
  the place before its first child. The place after an expanded branch is under its last row, when the mouse is further
  to the left than that row.
- Holding the value over a collapsed branch for half a second expands it. Dragging to the edge of a `scroll_area`
  scrolls it.
- A branch cannot be moved into itself. When a row would stay at the same place, `tree_drop` returns nothing.
- `only_into` in `tree_drop` is for rows which are sorted. The value goes only into branches. Over a leaf it goes into
  the branch around it.
- A moved row gets a new ID in another branch. Set `expanded`, otherwise a branch forgets that it was expanded.
- Nothing can be dropped into a disabled branch. Rows without `drag_value` are not targets.
- A finger must hold the row first, because its movement scrolls.

It is the same dragging as [between widgets](input.md#dragging-between-widgets). Rows can be dropped also on
`drop_target` or in another tree, and values from `drag_source` in the tree. The text and icon of the row are shown next
to the mouse. Rows with other content can show anything:

```odin
if b.row.dragged {
	if dvui.drag_image() do dvui.label(entry.name)
}
```

The whole example with moving in data is in [examples/containers](../../examples/containers/main.odin).

### Scale

```odin
if dvui.scale(1.5, {expand = .Both}) {
	dvui.label("Large")
}
```

Children are placed below each other. The scale also applies to menus and floating windows made inside. The position
of a floating window is still in units of the operating system window. [`Window.zoom`](rendering.md#frame) changes
the size of the whole GUI.

## Widget IDs

A widget is identified by its parent, place in the code and `id_extra`. That is why loops must set `id_extra`:

```odin
for item, i in items do dvui.label(item.name, opts = {id_extra = i})
```

When you forget it, an error is logged and the widgets are highlighted in red. Each of them still has its own ID
and data.

The ID of a widget which is missing in some frame disappears and is never used again. When the widget returns, it gets
a different one.

A procedure which wraps other widgets should pass the place from which it was called:

```odin
title :: proc(text: string, loc := #caller_location) {
	dvui.label(text, opts = {font = dvui.current_window().theme.font_title}, loc = loc)
}
```

When such a procedure makes more widgets and is called in a loop, `virtual_parent` gives them different IDs. It does not
change the layout:

```odin
for person, i in people {
	if dvui.virtual_parent({id_extra = i}) do person_widgets(person)
}
```

## Stored data

Values are stored under the ID of a widget and a name:

```odin
id := dvui.id_get()
count := dvui.data_get_ptr_default(id, "count", 0)
count^ += 1
```

- `data_get` and `data_set` copy the value, `data_get_ptr` and `data_get_ptr_default` return a pointer valid until
  the end of the frame.
- `data_get_slice` and `data_set_slice` store elements of a slice.
- A value which nobody used for a whole frame disappears. `data_retain` prevents it and the widget then keeps its ID too.
- Memory to which the value points is not freed.
- The type must be the same for reading and storing, otherwise the program panics.

## Theme

Widgets take colors, fonts and corners from `Window.theme`. A new window has `theme_adwaita_light` or
`theme_adwaita_dark` according to settings of the operating system. Set another theme between frames:

```odin
window.theme = dvui.theme_dracula
```

- `builtin_themes` contains all themes and their names, so the user can choose. They are shown in
  [examples/themes](../../examples/themes/main.odin).
- `theme_windows_98` draws controls by [ninepatches](images.md#ninepatch). An own theme can have them in `styles` too.
- To follow changes in the operating system, set `window.theme = dvui.theme_system(&window)` before each frame.

A theme can be changed:

```odin
window.theme.corner = {.Round, 8, 8}
window.theme.styles[.Control] = {fill = dvui.Color{0xd0, 0xe0, 0xf0, 0xff}}
```

Colors for hovering and pressing which are not set are derived from `fill`. They are darker, or lighter in a theme
with `dark`.

## Custom widgets

The simplest way is to compose a widget from existing ones. When a block for `box` is not enough, use `box_begin` and
`box_end`:

```odin
panel :: proc(title: string, loc := #caller_location) -> ^dvui.Box_Widget {
	box := dvui.box_begin({}, {border = dvui.rect_all(1), background = true}, loc)
	dvui.label(title)
	return box
}

box := panel("Settings")
defer dvui.box_end(box)
```

A completely new widget uses `Widget_Data`:

```odin
color_swatch :: proc(color: dvui.Color, opts: dvui.Options = {}, loc := #caller_location) {
	defaults := dvui.Options{name = "Color swatch", min_size_content = dvui.Size{16, 16}}
	wd := dvui.widget_init(dvui.options_override(defaults, opts), loc = loc)
	dvui.widget_register(&wd)
	dvui.widget_draw_background(&wd)
	dvui.rect_fill(dvui.widget_rect_scale(&wd, .Content).r, {}, color)
	dvui.widget_finish(&wd)
}
```

A widget with children also needs `Widget_Procs`, `parent_set` and `parent_reset`. See [box.odin](../../dvui/box.odin)
for an example.
