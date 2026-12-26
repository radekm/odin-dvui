# Grids

For aligning widgets in a form use [`grid_layout`](widgets.md#grid-layout).

`grid` is a table with columns and rows. Headers stay at the top and scroll only horizontally:

```odin
if dvui.grid({cols = 2, rows = len(people)}, {expand = .Both}) {
	if dvui.grid_header(0) do dvui.label("Name")
	if dvui.grid_header(1) do dvui.label("City")
	first, last := dvui.grid_rows()
	for row in first ..< last {
		if dvui.grid_cell(0, row) do dvui.label(people[row].name)
		if dvui.grid_cell(1, row) do dvui.label(people[row].city)
	}
}
```

- `grid_rows` returns rows which must be made. Call it after headers. The number of rows then does not affect the
  speed, not even when there is a million of them.
- When there are many columns, `grid_cols` works in the same way. Headers can use it too.
- Cells can be made in any order and some can be missing. Headers must be before them, but there do not have to be
  any.
- Only cells and headers can be directly in `grid`. A cell can contain anything, its children are placed below each
  other.
- A cell has no border and no background, set them in `Options`. `gravity_x`, `gravity_y` and `rect` have no effect and
  `expand` is for the whole column.
- In a small table `cols` or `rows` can be omitted, they are counted from cells which were made. But `grid_cols` and
  `grid_rows` need them.
- As well as [`scroll_area`](scrolling.md), the table wants to be as large as its content. The position can be read
  and changed by `info`.
- Tab goes to all headers at once. The left and right arrows move focus between widgets in them.

Everything is in [examples/grids](../../examples/grids/main.odin).

## Sizes

- A column is as wide as its widest cell at the time when it appears. Later the width does not change by itself, so
  columns do not jump during scrolling.
- A row gets larger when its cells need it. It gets smaller by itself only when the width of columns changes.
- Invisible rows have the most common height. When they turn out to be higher after they are shown, the visible
  content stays at its place.
- `grid_auto_size` finds out the sizes again from cells which are made now. Call it inside of `grid` when the user
  wants it, or when the content, font or padding changes. The parameter selects everything, only columns (`.Cols`) or
  only rows (`.Rows`). It also forgets widths set by the user.
- Limit the width of a cell by `max_size_content`. `text_layout` in it then breaks lines:

```odin
if dvui.grid_cell(2, row, opts = {max_size_content = dvui.Size{220, dvui.UNLIMITED}}) {
	if dvui.text_layout({}, {expand = .Horizontal, background = false}) do dvui.text_add(person.note)
}
```

## Width of columns

The user changes the width of a column by dragging the right edge of its header. It is not possible with `fixed` in
`Grid_Header_Init`:

```odin
if dvui.grid_header(0, {fixed = true}) do dvui.checkbox(&all)
```

Columns where some cell or header has `expand = .Horizontal` share the remaining space in the ratio of their widths:

```odin
if dvui.grid_header(3, opts = {expand = .Horizontal}) do dvui.label("Description")
```

Columns which do not fit can be scrolled. With `shrink` in `Grid_Init` they get narrower instead, except for those with
`fixed`. Columns which the user made wider than their content needs lose their space first. Only when it is not enough,
all columns get narrower in the same ratio. The original widths return when there is more space. But if the user has
dragged an edge in the meantime, widths stay as the user saw them.

Columns before the dragged edge keep their width. When columns fill the whole width of the table, the dragged column
exchanges space with those after it: first with expanded ones, then with the closest ones. That is why the edge of the
last column cannot be dragged in such a table.

## Sorting

`grid_sort_button` is a button for a header, with an arrow which shows the order. The application keeps the order, and
it also sorts the data when the button returns `true`:

```odin
sort: dvui.Grid_Sort // It must exist also in the next frames.

if dvui.grid_header(0) {
	if dvui.grid_sort_button("Name", &sort) do sort_people(people, sort)
}
```

The first click sorts from the smallest value, the next one reverses the order. Rows are not sorted while `sort.col` is
`nil`.

## Cursor

The user moves in the table by a cursor. It is visible when the table has keyboard focus:

| Key | Action |
|---|---|
| Arrows | Move the cursor to the neighboring cell. |
| Page Up, Page Down | Move it by the height of the visible part. |
| Home, End | Move it to the beginning or end of the row, with Ctrl to the first or last cell of the table. |
| Tab, Shift+Tab | Move it to the next or previous cell. After the last cell focus leaves the table. |
| Ctrl+Tab, Ctrl+Shift+Tab | Focus leaves the table from anywhere. |

On macOS there is Cmd with the left and right arrow instead of Home and End, and Cmd with the up and down arrow instead
of Ctrl+Home and Ctrl+End.

When there is a widget in the cell with the cursor, it gets focus, so for example the space bar changes a `checkbox`.
Tab goes first through all widgets in the cell. A widget with zero `tab_index` does not get focus this way. When the
user clicks on a widget in a cell, the cursor moves there.

`cursor_mode` in `Grid_Init` changes the behavior:

- `Cell` is the default.
- `Row` highlights the whole row. The table itself keeps focus. Tab goes through widgets in the row and then it leaves
  the table. Home and End go to the first and last row, the left and right arrows scroll.
- `None` turns the cursor off. Arrows scroll and Tab goes through all widgets in the table.

`grid_activated` returns the cell which the user has clicked on or where he has pressed Enter or the space bar. Call it
after cells. `grid_hovered` returns the cell under the mouse, call it after headers:

```odin
cursor: dvui.Grid_Pos // It must exist also in the next frames.

if dvui.grid({cols = 2, rows = len(files), cursor = &cursor, cursor_mode = .Row}, {expand = .Both}) {
	first, last := dvui.grid_rows()
	hovered, is_hovered := dvui.grid_hovered()
	for row in first ..< last {
		o := dvui.Options{background = is_hovered && row == hovered.row, style = .Control}
		if dvui.grid_cell(0, row, opts = o) do dvui.label(files[row].name)
		if dvui.grid_cell(1, row, opts = o) do dvui.labelf("%v", files[row].size)
	}
	if cell, ok := dvui.grid_activated(); ok do open_file(files[cell.row])
}
```

- Pass `cursor` only to know or to change it. After a change the table scrolls to it. When there are fewer rows, the
  table moves it to the last one.
- Clicks and keys used by a widget in a cell are not reported by `grid_activated`. Selecting text in `text_layout` is
  one of them, [`no_events`](text.md#longer-texts) turns it off.
- Scrolling does not move the cursor. The next key returns to it.
- The table gets focus by `focus_set(dvui.tag_get("files").id)` when it has `tag = "files"` in `Options`.

## Selecting rows

With `select_rows` in `Grid_Init` the user can select rows. The application remembers which rows are selected, so the
selection moves with the data also when they are sorted. `grid_selection_changed` returns what the user did and
`grid_selection_apply` finds out whether a row is selected after it. Cells of a selected row are highlighted by
`selected` in `Grid_Cell_Init`:

```odin
if dvui.grid({cols = 2, rows = len(files), cursor_mode = .Row, select_rows = true}, {expand = .Both}) {
	first, last := dvui.grid_rows()
	for row in first ..< last {
		file := files[row]
		if dvui.grid_cell(0, row, {selected = file.selected}) do dvui.label(file.name)
		if dvui.grid_cell(1, row, {selected = file.selected}) do dvui.labelf("%v", file.size)
	}
	if changes, ok := dvui.grid_selection_changed(); ok {
		for &file, row in files do file.selected = dvui.grid_selection_apply(changes, row, file.selected)
	}
	if cell, ok := dvui.grid_activated(); ok do open_file(files[cell.row])
}
```

| Input | Action |
|---|---|
| Click | Selects only this row. A click on the empty space next to cells selects nothing. |
| Ctrl+click | Adds the row to the selection or removes it. |
| Shift+click | Selects rows from the last one which was selected without Shift. With Ctrl it adds them to the selection. |
| Up and down arrow, Page Up, Page Down and others which change the row | Select the row where the cursor moves. With Shift they extend the selection. |
| Ctrl+up or down arrow | Moves the cursor and keeps the selection. With Shift it adds rows to the selection. |
| Space | Adds the row with the cursor to the selection or removes it. With Shift it selects rows up to it. |
| Ctrl+A | Selects everything. |

On macOS there is Cmd instead of Ctrl except for Ctrl+arrow, which can be used by the system itself.

- The cursor is a border, because selected rows have its usual color. The color of the selection is lighter when the
  table does not have keyboard focus.
- `grid_activated` reports only double clicks and Enter.
- Tab and moving inside of a row do not change the selection. Neither do clicks and keys used by a widget in a cell.
  A `checkbox` in a cell can change `file.selected` directly.
- A finger selects a row by a tap. It cannot select more rows, use a `checkbox` for it.
- Call `grid_selection_changed` in every frame after cells. Changes are for the order of rows in this frame.
- When the selection is stored differently, for example as ranges, use `kind`, `first` and `last` from
  `Grid_Selection_Change` directly.
- Rows cannot be selected with `cursor_mode = .None`.

## Editing text in cells

`grid_editable` shows a text in a cell and lets the user change it. It returns the new text when the user confirms it:

```odin
if dvui.grid_cell(0, row, {key = person.id}) {
	if name, ok := dvui.grid_editable(person.name); ok {
		delete(person.name)
		person.name = strings.clone(name) // The result is valid only until the end of the frame.
	}
}
if dvui.grid_cell(1, row, {key = person.id}) {
	age, ok := dvui.grid_editable(fmt.tprint(person.age), {limit = 3, allowed_characters = "0123456789"})
	if ok do person.age = strconv.parse_int(age, 10) or_else person.age
}
```

| Input | Action |
|---|---|
| Click | Edits the text. With `select_rows` it must be a double click. |
| Enter, F2 | Edit the text in the cell with the cursor. |
| Writing | Replaces the text by a new one. |
| Delete, Backspace | Delete the text without editing. |

While the text is edited:

| Input | Action |
|---|---|
| Enter, Shift+Enter | Confirm the text and move the cursor to the next or previous row. |
| Tab, Shift+Tab | Confirm it and go to the next or previous widget or cell. |
| Up and down arrow, Page Up, Page Down | Confirm it and move the cursor. In a multiline text arrows move in the text. |
| Escape | Returns the original text. |
| Ctrl+Enter (Cmd on macOS) | Writes a newline when `multiline` is set. |

- The text is also confirmed when the user clicks elsewhere or scrolls the cell away.
- When the application does not store the result, the original text returns. This is how to refuse a wrong value.
- A text which is the same as before is not returned.
- `multiline` in `Grid_Edit_Init` breaks long lines and the row gets higher when needed. Limit the width by
  `max_size_content` of the cell.
- With `cursor_mode = .Row` the keyboard selects whole rows. Only F2 edits, in the column where the user clicked last,
  or in the first one which can be edited. Enter still activates the row and does not move the cursor after editing.
- With `cursor_mode = .None` the text cannot be edited.
- Clicks and keys which edit the text are not reported by `grid_activated`.
- Other widgets can be in the cell too. When they can get focus, they have priority, so only a click or F2 edits the
  text.

## Rows which change their order

Keyboard focus and other state of widgets in cells belong to the row number. When rows are sorted or filtered, pass a
key which identifies the row to each cell. The state then moves with it:

```odin
if dvui.grid_cell(0, row, {key = person.id}) do dvui.checkbox(&person.selected)
```

The key can be any number, but each row must have a different one. All cells in a row must have the same one.

Heights belong to positions, not to keys, and so does the beginning of the selection for Shift. When rows have
different heights or can be selected, call `grid_auto_size(.Rows)` after changing the order. `grid_sort_button` does it
itself.
