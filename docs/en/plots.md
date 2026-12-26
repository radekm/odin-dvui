# Plots

`plot` shows data as lines and bars:

```odin
init := dvui.Plot_Init {
	title  = "Temperature",
	x      = {name = "Hour", min = 0, max = 24},
	y      = {name = "°C", gridlines = true},
	legend = .Below,
	hover  = true,
}
if dvui.plot(init, {min_size_content = dvui.Size{300, 200}, expand = .Horizontal}) {
	dvui.plot_line("Prague")
	for value, hour in prague do dvui.plot_point(f64(hour), value)
	dvui.plot_line("Brno", dvui.RED, thickness = 2)
	dvui.plot_points(hours, brno)
}
```

- `plot_line` starts a new line. `plot_point` adds one point to it and `plot_points` adds points from two slices, which
  can have elements of any numeric types.
- `plot_bars` starts a new group of bars and `plot_bar` adds a bar to it. A bar is given by its corner and size, so
  bars can be also horizontal or can start elsewhere than at zero. A bar can have its own color.
- `plot_line` and `plot_bars` can be omitted when a single line or group without a name is enough.
- Lines and bars without a color get different ones in the order in which they were made. There are 8 of them, then they
  repeat.
- A line is interrupted at a point with NaN or infinity.
- The minimal size is only enough for texts, so set `min_size_content` or `expand`.
- `plot` cannot contain other widgets.
- The data is drawn at the end of the block and nothing is remembered between frames, so it can change at any time. When
  a line has more points than the plot has pixels, it is simplified without a visible difference. A line with a hundred
  thousand points takes a few milliseconds.

Everything is in [examples/plots](../../examples/plots/main.odin).

## Axes

Settings of both axes are in `Plot_Axis`:

| Field | Meaning |
|---|---|
| `name` | Text next to the axis. |
| `min`, `max` | Range of the axis. Without them it corresponds to the data. When `min` is larger than `max`, the axis goes in the opposite direction. |
| `logarithmic`, `log_base` | Logarithmic scale. The default base is 10. |
| `tick_count` | Approximate number of ticks, the default is 5. Their values are round numbers. |
| `ticks` | Exact values of ticks. |
| `tick_sides` | Whether ticks are on both sides, on one of them or none. |
| `subticks` | Smaller ticks without numbers. |
| `gridlines`, `subtick_gridlines`, `gridline_color` | Lines across the whole plot. |
| `format` | Procedure which makes texts for values. |
| `no_ticks` | Hides ticks, numbers and gridlines. |

- Zero and negative numbers have no place on a logarithmic axis. They interrupt a line and a bar which starts there
  reaches the beginning of the axis.
- When a logarithmic axis contains less than two powers of its base, it has ticks at round numbers.
- Numbers which would overlap are omitted, their ticks stay.

A small plot next to a text has no axes:

```odin
hidden := dvui.Plot_Axis{no_ticks = true}
if dvui.plot({x = hidden, y = hidden}, {min_size_content = dvui.Size{120, 24}, padding = dvui.rect_all(2)}) {
	dvui.plot_points(times, loads)
}
```

`format` is used for ticks and for values under the mouse, so it should not round too much:

```odin
format_frequency :: proc(value: f64, allocator: runtime.Allocator) -> string {
	if value < 1000 do return fmt.aprintf("%.4v Hz", value, allocator = allocator)
	return fmt.aprintf("%.4v kHz", value / 1000, allocator = allocator)
}
```

## Legend and values

- `legend` shows names to the right of the data or below them. Lines and bars without a name are not there.
- With `hover` the closest point up to 10 units from the mouse is highlighted and its values are shown. For a bar it
  shows its range on both axes, but zero at the beginning of the y axis range is omitted.
- `border` is the thickness of the line around the data. `border_color` is also the color of ticks.
