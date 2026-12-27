# Docking

`dock` divides its space among panels. The user can change sizes of groups, choose panels by tabs, close them and move
them by the mouse:

```odin
layout: dvui.Dock_Layout
dvui.dock_add(&layout, "editor")
dvui.dock_add(&layout, "files", .Left, size = 0.2)
dvui.dock_add(&layout, "console", .Bottom, "editor", 0.3)
```

```odin
if dvui.dock(&layout, opts = {expand = .Both}) {
	for panel in dvui.dock_panels() {
		switch panel {
		case "files":
			file_list()
		case "editor":
			editor()
		case "console":
			console()
		}
	}
}
```

- A panel is identified by its name, which can be any text, for example a path of a file.
- `dock_panels` goes over panels which are shown, one from each group. Widgets in the loop belong to the panel.
- Size of `dock` does not depend on panels, so expand it or set its size.
- Widgets keep their state and keyboard focus when their panel is moved elsewhere in the layout. When another tab is
  chosen, widgets in the hidden panel forget their state, as with [`tabs`](widgets.md#tabs).

Everything is in [examples/docking](../../examples/docking/main.odin).

## Moving panels

The user moves a panel by dragging its tab. A finger must be held on the tab first. The place where the panel would be
is highlighted:

- At an edge of a group the panel gets one half of the group.
- In the middle of a group it becomes its last tab, in the row with tabs it goes to the chosen position.
- At an edge of the whole `dock` it gets one half of everything.
- In the middle of its own group, or outside of `dock`, it starts to float.

A floating group is a [floating window](subwindows.md) with tabs:

- The user moves it by the empty space in the row with tabs. When it has only one tab, it also moves by the tab and can
  be docked again.
- More panels can be in it, but it cannot be divided into parts.
- Floating windows stay inside of the operating system window. They are shown only together with `dock`.

## Layout

The application owns `Dock_Layout` and can change it at any time. When it does so in the loop over panels, the rest
of the frame uses the old layout.

| Procedure | What it does |
|---|---|
| `dock_add` | Adds a panel next to another one (`Left`, `Right`, `Top`, `Bottom`) or into its group (`Tab` as the last one, `Tab_Before` right before the other). Moves a panel which is already there |
| `dock_float` | Shows a panel in its own floating window. Without a rect the window is centered. Moves a panel which is already there |
| `dock_remove` | Removes a panel. Space of an empty group goes to its neighbor |
| `dock_show` | Chooses the tab of a panel and moves its floating window over others. Returns `false` when the panel is not in the layout |
| `dock_contains` | Whether a panel is in the layout |
| `dock_repair` | Makes a damaged layout valid |
| `dock_destroy` | Frees memory, the layout is then empty |

A group is either in `nodes` or in `floating`, the layout is empty when both are.

Without `next_to`, or when that panel is not there, `dock_add` puts the panel next to all others. So showing a panel
which could be closed looks like this:

```odin
if !dvui.dock_show(&layout, "console") do dvui.dock_add(&layout, "console", .Bottom, "editor", 0.3)
```

## Settings

`panels` in `Dock_Init` describes panels which the application has. Panels which are not there are removed from
the layout. Without it any name is allowed.

```odin
panels := [?]dvui.Dock_Panel {
	{name = "files", title = "Files", icon = FOLDER_ICON},
	{name = "editor", title = "Editor", no_close = true},
	{name = "notes.txt", open = &notes_open},
}
changed: bool
init := dvui.Dock_Init {
	panels  = panels[:],
	changed = &changed,
	group   = {border = dvui.rect_all(1)},
}
```

- The tab has a cross unless there is `no_close`. The middle button of the mouse and the Delete key on the focused tab
  close it too.
- Closing removes the panel from the layout. When the panel has `open`, closing only sets it to `false`. The application
  can then ask about saving and call `dock_remove` later.
- `changed` is set to `true` when the user changes the layout. During dragging of a handle or a floating window it is set
  in every frame with a change.
- `group` are options of the box around tabs and the content, `tab` are options of each tab.
- `handle_size` and `handle_margin` change the space between groups. The handle is visible under the mouse.

`dock_header` adds widgets at the end of the row with tabs. They belong to the panel which is shown:

```odin
for panel in dvui.dock_panels() {
	if panel == "console" {
		if dvui.dock_header() {
			if dvui.button("Clear") do clear_console()
		}
	}
	...
}
```

## Saving

`Dock_Layout` has only plain values, so `core:encoding/json` can save it, also as a part of other settings:

```odin
data, err := json.marshal(layout)
```

```odin
err := json.unmarshal(data, &layout)
dvui.dock_repair(&layout, panels[:])
if len(layout.nodes) == 0 && len(layout.floating) == 0 do default_layout(&layout)
```

`dock` repairs the layout in every frame. It is necessary to call `dock_repair` only for finding whether some panel was
loaded. It removes unknown and repeated panels, empty groups and nodes which are not in the tree. A part of the layout
can be loaded also from a damaged file. Call `dock_destroy` before loading over an existing layout.

### Untrusted files

The library itself never reads or writes files. When somebody else can change the file with the layout, do two things
before showing it, so it cannot slow the application down or exhaust its memory:

- Limit the size of the file before `json.unmarshal`. Usual layouts have a few kilobytes, so 1 MB is more than enough.
- Set `panels` in `Dock_Init`. Only panels known to the application are then shown, each at most once. Without it `dock`
  makes every panel from the file, even if there are a hundred thousand of them.

Wrong numbers are harmless: `ratio` is limited to the range from 0 to 1 and `active` to existing panels. A group can
have zero size when `ratio` is 0 or 1. The user can enlarge it by its handle, which stays at the edge. A part of
a floating window by which it can be moved always stays visible and the window is never larger than the operating system
window. A rect which is not finite is replaced by the default one.

[examples/docking](../../examples/docking/main.odin) does both.
