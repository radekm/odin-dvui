# Grids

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
- A cell has no border and no background, set them in `Options`. `expand`, `gravity_x`, `gravity_y` and `rect` have no
  effect.
- In a small table `cols` or `rows` can be omitted, they are counted from cells which were made. But `grid_cols` and
  `grid_rows` need them.
- As well as [`scroll_area`](scrolling.md), the table wants to be as large as its content. The position can be read
  and changed by `info`.

Everything is in [examples/grids](../../examples/grids/main.odin).

## Sizes

- A column is as wide as its widest cell at the time when it appears. Later the width does not change by itself, so
  columns do not jump during scrolling.
- A row gets larger when its cells need it. It does not get smaller by itself.
- Invisible rows have the most common height. When they turn out to be higher after they are shown, the visible
  content stays at its place.
- `grid_auto_size` finds out the sizes again from cells which are made now. Call it inside of `grid` when the user
  wants it, or when the content, font or padding changes. The parameter selects everything, only columns (`.Cols`) or
  only rows (`.Rows`).
- Limit the width of a cell by `max_size_content`. `text_layout` in it then breaks lines:

```odin
if dvui.grid_cell(2, row, opts = {max_size_content = dvui.Size{220, dvui.UNLIMITED}}) {
	if dvui.text_layout({}, {expand = .Horizontal, background = false}) do dvui.text_add(person.note)
}
```

## Rows which change their order

Keyboard focus and other state of widgets in cells belong to the row number. When rows are sorted or filtered, pass a
key which identifies the row to each cell. The state then moves with it:

```odin
if dvui.grid_cell(0, row, {key = person.id}) do dvui.checkbox(&person.selected)
```

The key can be any number, but each row must have a different one. All cells in a row must have the same one.

Heights belong to positions, not to keys. When rows have different heights, call `grid_auto_size(.Rows)` after
sorting.
