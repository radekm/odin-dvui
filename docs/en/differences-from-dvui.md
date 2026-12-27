# Differences from DVUI

Compared with DVUI `f5e47b2`. Features which have not been ported yet are not listed.

## Behavior

| Area | DVUI | Odin DVUI |
|---|---|---|
| Short hex colors | `fff` is `f0f0f0` | `fff` is `ffffff` as in CSS |
| Invalid hex color | `fromHex` logs an error and returns magenta, `tryFromHex` returns an error | `color_from_hex` returns `MAGENTA` and `false`, nothing is logged |
| HSV with a negative hue | Hue between -60 and 0 gives a wrong color | Any hue out of range gives `MAGENTA` |
| Shape which is too complex | Not drawn | Fills are not drawn, translucent strokes are drawn with overlaps |
| Shapes further than 32768 pixels from the origin | Not drawn | Drawn |
| Wide `fade` of concave shapes | Drawn by another algorithm | The maximum `fade` is 1 |
| Default font | Bitstream Vera | Roboto, which has more characters |
| Gradient in a `label` with more lines | Starts again in each line | Covers the whole text |
| Gradient whose `anchor` is smaller than the shape | Can have wrong colors between vertices | Continues with the first and last color |
| Fonts of themes | Dracula, Gruvbox, Jungle, Tech and Windows 98 have their own | All themes use Roboto and Roboto Mono in the same sizes |
| Theme Open Dyslexic | Exists | Does not exist, its purpose was only the font |
| Shapes of glyphs | FreeType adjusts them to whole pixels | Not adjusted, small text is a bit softer |
| Missing font family | Vera with imitated bold | Roboto with the same weight and style |
| Letter spacing | Measuring leaves it out after one character near the end | After each character |
| Width of `\r` | Measuring and rendering use different widths | Always half of a space |
| Height of a line of text | Does not have to be whole pixels, letters like y can make the text higher | Rounded up to whole pixels |
| Glyph which extends to the left of the text | Text moves only when it is the first glyph | Text always moves so that it fits |
| Collisions of widget IDs | ID is a hash, two different widgets can get the same one | IDs come from a counter, collisions cannot happen |
| Forgotten `id_extra` | Widgets share the ID and data, the error is logged in each frame | Each widget has its own ID and data, the error is logged once |
| Return of a widget which was missing in some frame | It gets the same ID | It gets a new ID unless it has data kept by `data_retain`, so it also loses keyboard focus |
| Type of stored data | Checked only in debug builds | Always checked |
| Lines after a line which is too long in `label` | They end with an ellipsis too | Only the line which does not fit has it |
| Letters higher than the line in `label`, for example Ů | Their top is cut off | They are drawn whole when the label is high enough for its text |
| Color of `separator` | From the theme of the window | From `Options.theme` when it is set |
| `labelClick` and `link` | React to all mouse buttons | `label_click` only to the left one, `link` also to the middle one |
| Narrow content in `groupBox` | The title is shortened | The box is as wide as the title |
| Different sides of the border in `groupBox` | An error is logged | The largest one is used |
| Hovering after releasing a finger | The widget stays highlighted | Ends |
| More fingers on one widget | Any of them can finish the press or move the slider | Each finger only finishes its own press |
| Widget which stops processing events while it is pressed | Keeps the mouse, other widgets do not get clicks | Loses the mouse when the button is released |
| Focus border and text cursor when another window of the operating system is active | Stay visible | Are hidden, focus stays |
| Tab after the widget with focus disappeared | Starts from the first widget | Continues from the place of the widget |
| Tab after a click outside of widgets | Can start from the place of an older click | Starts from the last click which removed focus |
| Arrows in `radioGroup` | Only move focus | Also choose the button |
| Tab into `radioGroup` | To the button which had focus last | To the chosen button |
| Tab into `focusGroup` | The group gets focus and a widget in it only in the next frame | The widget gets it immediately |
| Release of a button in GUI over other content | Belongs to where the mouse is | Belongs to where the button was pressed |
| Release of a key in GUI over other content | Belongs to what has keyboard focus | Belongs to what got the press |
| Subwindow made inside of `tabIndexGroup` | Tab does not start in it until some of its widgets has focus | The group does not matter |
| Arrows in the same frame as other events | Processed after them | Processed in order |
| Moving focus, clicking, scrolling and changing sliders by keys with Ctrl, Alt or Cmd | Works as without them | Does nothing |
| Keys which mean nothing in `textEntry` | Never handled | Handled except for F1 to F24 and keys with Ctrl or Cmd |
| Easings elastic and back | Own formulas | Formulas from `core:math/ease`, they differ slightly |
| Animation with zero duration | Is never done in some cases | Is done in the next frame |
| Repeated animation with reduced motion | Disappears | Stays at its beginning, `spinner` is drawn without moving |
| Running animation of a widget which returns | Found by the same ID | Found too, a running animation keeps the ID |
| Changing the direction of `animate` in the middle | Starts from the beginning | Continues from the current state |
| Hiding or showing by `animate` requested again while it is running | Starts from the beginning, so it never ends when it is requested in each frame | Has no effect |
| Value of `slider` outside of 0 to 1 | The program stops in debug builds | It is shown as the closest limit and stays until the user changes it |
| Result of `slider` | `true` for each press or movement | `true` only when the value changed |
| Icon colors | `color_text` multiplies colors from the file | `color_text` is used only when the icon does not have colors from the file or its own ones |
| Icon which cannot be read | The log contains its name | The log contains the place where the icon was used |
| Icon which does not have enough space | Squeezed in one direction, with a rotation it looks skewed | Smaller with the same ratio |
| Changed icon at the same address | The old one is drawn | The new one is drawn |
| Image cache | Keys are hashes, different images can get the same one | Keys contain whole values |
| Two images with the same address and different lengths | A file is found only by its address | Different images |
| Image changed during a frame | It can also change where it was already drawn | It changes only from that point |
| Two widgets with the same tag or a widget which was not ended | The error is logged in each frame | The error is logged once |
| Damaged image | The error is logged in each frame | The error is logged once |
| Zero width or height in `min_size_content` of an image | Used as it is | Computed from the ratio of the image |
| Rotated image which is visible only because of the rotation | Not drawn | Drawn |
| Ninepatch from an image whose width and height differ | Drawn incorrectly | Drawn correctly |
| Ninepatch with a scale which is not whole | Each part is rounded separately, there can be gaps or overlaps | The whole ninepatch and its edges are rounded, parts always touch |
| Style `.Highlight` in the theme Windows 98 | Gray like other styles, so the filled part of `progress` and `slider` is not visible | Dark blue with white text |
| Keys after the focused widget was removed | The scroll area ignores them immediately | It can still use them for one frame |
| Scrolling to the focused widget in nested areas | The outer one scrolls only when the whole widget was inside of the inner one | All of them scroll |
| Moving a finger vertically in a horizontal area inside of a vertical one | Nothing scrolls | The outer one scrolls |
| Page Up and Page Down in an area where everything is visible | Handled, but do nothing | The outer area gets them |
| `lock_visible` and horizontal scrolling | Returns to the beginning | Stays |
| `lock_visible` close to the end of the content | The content can jump | It stays at its place |
| `lock_visible` when nothing was visible in the previous frame | Nothing is drawn | Has no effect |
| `lock_visible` when the first visible widget is gone | The area can stay empty until the next event | Only one frame is empty |
| `user_scroll` | Without the scroll bar | Includes the scroll bar |
| Dragging a scroll bar | Starts after 3 pixels | Starts immediately |
| Tab character | Drawn as a missing character | As wide as 4 spaces |
| Double click in text | Without a time limit | Within half a second |
| Shift with a click in text | Starts a new selection | Extends the selection |
| Moving up and down in text | A shorter line changes the horizontal position | The horizontal position is remembered |
| Selecting everything | The cursor is at the beginning | The cursor is at the end |
| Copying without a selection | Clears the clipboard | Does nothing |
| Word which does not fit after text with another font | Can be divided | Starts in the next line |
| Texts with different fonts in one line | On the same baseline since the second frame | On the same baseline immediately |
| Width of `textLayout` with a widget in a left corner | Does not include the widget | Includes the widget |
| Gradient in `textLayout` | Starts again in each part of the text | Covers the whole widget |
| Ctrl+Alt+C | Copies | Does not copy, because it types a symbol on some keyboards |
| Selected text on Linux | Not written into the primary selection | Written, the middle mouse button pastes it |
| Pasting by the middle button | At the cursor | At the place under the mouse |
| Composed characters (IME, dead keys) | Not shown in the field | Shown underlined at the cursor |
| Copying and cutting a password | Works | Does nothing |
| Events in the same frame in `textEntry` | The cursor moves on lines only after editing of the text | Processed in their order |
| Width of `textEntry` | Depends on the text unless `max_size_content` limits it | Does not depend on the text |
| Words when deleting in `textEntry` | End only by a space or newline | The same as when moving the cursor |
| Deleting a part of a line in `textEntry` | Up to the newline | Up to the end of the shown line, also a broken one |
| Moving by a word when something is selected | Only cancels the selection | Cancels the selection and moves the cursor |
| Enter on the numeric keypad in `textEntry` | Does nothing | Works as Enter |
| Undo in `textEntry` | Does not exist | Ctrl+Z and Ctrl+Y, on macOS Cmd+Z and Cmd+Shift+Z |
| Selecting text by a finger | Tapping selects a word or ends the selection | Holding selects a word, tapping only moves the cursor |
| Moving the finger after a word is selected | Scrolls | Selects more words |
| Text handle without a selection | Both handles are at the cursor | One handle moves the cursor |
| Moving a text handle over the other one | It stops there | The selection continues on the other side |
| Text handles at the edges of the window | Can be outside of it | Are always inside |
| Touch menu of a text | At the top right corner of the widget, always with all buttons | At the selection, only with buttons which can be used |
| Characters which do not belong to an integer in `textEntryNumber` | Left out, `1.5` changes to `15` | A comma, a point and a sign stay and the text is not valid |
| Comma in a float | Left out, `1,5` changes to `15` | Stays and the text is not valid |
| Number which does not fit into its type | `Invalid` | `Too_Big` or `Too_Small` |
| Leaving an empty `textEntryNumber` | It stays empty | It shows the value again as `textEntryColor` does |
| Writing a character which is not allowed | Deletes the selection | Does nothing |
| Result of `sliderEntry` | `true` for each press or movement | `true` only when the value changed |
| Text for writing in `sliderEntry` | 3 decimal places, they are used even when the user does not change them | All digits, the value stays when the user does not change them |
| Narrow `sliderEntry` with a long label during writing | Gets smaller | Keeps its size |
| Arrows in `sliderEntry` without an interval | Change the value by 5 %, zero does not change | With both limits they change it by 5 % of the range, zero changes too |
| Interval in `sliderEntry` | Rounding can exceed limits | The value is always in limits |
| Keyboard focus in `FloatingWidget` | Its widgets never get it, so writing into them does not work | A widget gets it by a click or `focus_set` |
| Subwindow with keyboard focus disappears | The highest one which does not stay above another one gets focus | The one which had focus before gets it |
| Modal subwindow appears | Focuses itself only when its widget does it | Always gets keyboard focus |
| New subwindow above another one | Can get between an older one and subwindows above that one | Goes after them |
| First frame of `FloatingWidget` | Can be shown at a wrong place | Is not shown until its size is known |
| Margin of `FloatingWidget` | Catches the mouse | Belongs to subwindows below |
| Hovering after a subwindow disappears | Changes with the next event | Changes immediately |
| `placeOnScreen` in unusual cases, for example when the spawner covers the whole screen | The rect can end outside of the screen or have a negative size | The rect always stays on the screen |
| `placeOnScreen` with less than 24 units of space before the spawner | The rect can be too small to be seen | It has at least 24 units, but can cover the spawner |
| `scrollTo` and `scrollDrag` in `FloatingWidget` | Scroll the area below | Areas outside of the subwindow are not scrolled |
| Subwindow made while rendering into a texture | Is rendered into the texture | Is always rendered to the screen |
| Rendering into a texture in a subwindow | Deferred until the target is reset | Immediate |
| Bringing `floatingWindow` to the front | By a click on `windowHeader` | By a click anywhere in the window |
| Click in a window which stays above another one | The order does not change | The window below it is brought to the front too |
| Changing the size of `floatingWindow` by dragging | The edge jumps to the mouse | The edge stays at the same distance from the mouse |
| Dragging the top edge of `floatingWindow` above the operating system window | Moves the bottom edge too | The top edge stops |
| Dragging `floatingWindow` over the limit and back | The window moves relative to the mouse | The same place of the window is under the mouse |
| Two fingers on edges of `floatingWindow` | They compete for the window | The second finger is ignored |
| `floatingWindow` which has only width or height set | The other one is zero | The other one comes from children |
| New `floatingWindow` exactly over another one | It is moved away only from the window on which it is centered, `window_avoid` sets the rest | It is always moved away from all of them |
| Title in `windowHeader` | Overlaps the button and the text in a narrow window | Is shortened |
| Closing the main window while an `osWindow` is open | Only changes `open_flag` of the main window | Also sends the `QUIT` event |
| Closing an `osWindow` | The application finds out in the next frame | `open` changes before children are made, so the application can keep the window |
| Two `osWindow` with the same ID | Both draw into one window | Only the first one is shown, the error is logged once |
| `osWindow` which cannot be created | Is tried again in each frame | Is tried once, then `open` changes to `false` |
| Settings of `osWindow` | Theme and order of buttons are copied when it is created | All settings and fonts are copied in each frame |
| VSync with more windows | Each window waits for the display | Only the main window waits |
| Number of `osWindow` | At most 5 by default | Not limited |
| Button in `popWindow` which returns it | Covers the content in the corner, exists only with `pop_flag` | Is in a header above the content, always exists |
| Size of `popWindow` in the operating system | The initial size of the main window | The same as of the floating window |
| Position of `popWindow` after returning | Is forgotten | Is the same as before |
| Closing `popWindow` without `open_flag` in the operating system | Does nothing | Makes it floating again |
| Choosing a menu item | The application must close the menu | The menu closes itself unless `keep_open` is set |
| Keyboard focus after closing a menu | Stays in the menu bar, after a context menu no widget has it | Returns to the widget which had it before |
| Left and right arrows in a submenu of a horizontal menu | Left closes the submenu, right does nothing | They open the neighbors of the submenu |
| Submenu opened from a floating menu by the mouse | Gets keyboard focus immediately | Gets it when the mouse comes over it or by the right arrow |
| Moving the mouse to a submenu over other items | Other items react depending on the angle to the center of the submenu, also in a horizontal menu | They do not react when the mouse goes to the edge of the submenu, unless it stops. Only in a vertical menu |
| Click on an open submenu in a menu bar | Closes it when the button is released | Closes it when the button is pressed |
| Item with a submenu | Looks like others | Has an arrow in a vertical menu |
| More context menus at the same place, opened by a finger | All of them react | The first one opens |
| Pressing the button on a submenu and releasing it on a checkbox in the menu | Does nothing | Changes the checkbox |
| Result of `dropdown` | `true` also after choosing the same entry | `true` only when the choice changed |
| Index outside of entries of `dropdown` | The program ends in a debug build | Shown as no choice |
| Names in `dropdownEnum` | The same as in the code | With spaces instead of underscores, others can be set |
| Finger on `dropdown` | Opens it immediately, also when the user wants to scroll | Opens it after a tap |
| Arrow of `DropdownWidget` with custom content | The application must add it | Always shown |
| Highlighted item after opening `suggestion` and `comboBox` | The first one, so Enter always chooses something | None, so Enter confirms the written text |
| Arrow down on the last item of `suggestion` | Stays there | No item is highlighted, the next one highlights the first item |
| `suggestion` without items | Shows an empty menu | Shows nothing |
| Escape in a text entry with closed `suggestion` | Is processed | Is left for other widgets |
| `tooltip` without `delay` | Appears immediately to the right of the widget | Appears after half a second below the widget |
| Moving the mouse between widgets with tooltips | Each one waits for its own `delay` | The next one appears immediately |
| Pressing a button of the mouse over a widget with a tooltip | The tooltip stays | The tooltip disappears |
| Finger on a widget with a tooltip | Shows the tooltip immediately | Shows it after holding, above the widget |
| Mouse over a tooltip which is not interactive | Widgets below it do not react | Widgets below it react |
| Long text in `tooltip` | The width is not limited | At most 400 logical units wide |
| First frames of a tooltip | It can be shown with a wrong size | It is not shown until its size is known |
| Escape in a dialog | Does nothing | Closes the dialog as `Cancel` |
| Long message in a dialog without `max_size` | The dialog is as wide as the operating system window | Lines are at most 400 logical units long |
| More dialogs added from the same place in the code | The last one replaces the previous one without calling `callafterFn` | All of them are shown |
| More toasts added from the same place in the code | The last one replaces the previous one | All of them are shown, only the same message is not repeated |
| Click on a toast | Does nothing | Closes the toast |
| Long text in `toast` | One line | At most 400 logical units wide |
| Toast in a window which is not shown | Waits for the window | Is shown in the whole operating system window |
| Open file dialog | The program stops until the user closes it | The GUI is still drawn |
| Moving a `floatingWindow` to the front | Covers toasts of the whole window | Toasts stay on the top |
| Child wider than `flexbox` | Its end is cut off, with centering also its start | It gets smaller |
| Centering in `flexbox` after its width changes | Can be wrong until the next event | Another frame fixes it |
| `expand` together with `rect` inside of `scale` | The size does not count with the scale | The child fills the content |
| Collapsing `paned` | Changes `split_ratio` to 0 or 1, later to a half or `uncollapse_ratio` | The ratio stays the same |
| `paned` which is collapsed in its first frame with its own `split_ratio` | Shows parts of both panes | Shows one pane |
| Size of `paned` changes in its first frames | It can collapse or expand by an animation | It has the right state immediately |
| Dragging the handle of `paned` | It jumps to the mouse after a few pixels | It stays at the same distance from the mouse |
| Handle of `paned` dragged to the edge | Covers the content, for example a scroll bar | Has its own space |
| Press on the handle of `paned` | Takes keyboard focus from other widgets | Focus stays |
| Arrows in `tabs` | Only move focus | Also choose the tab |
| Tab key into `tabs` | To the tab which had focus last | To the active tab |
| The application changes the active tab to one which is not visible | Tabs are not scrolled | The tab is scrolled into view |
| Closing a tab | The application adds its own button | Cross, the middle button of the mouse and Delete when `open` is set |
| Focus after removing the tab which had it | No widget has it | The active tab gets it |
| Where `reorder` moves an item | Before the item under the mouse, otherwise to the end | To the position closest to the dragged item |
| Free space during dragging in `reorder` | As large as the item under the mouse | As large as the dragged item, so the list keeps its size |
| Dragging outside of `reorder` | The free space is at the end | The free space is where the item was |
| Rows in `TreeWidget` | Look like buttons | Have a background only when they are selected or under the mouse, `buttons` returns the look from DVUI |
| Arrow and icon in `TreeWidget` | Made by the application, in examples the arrow is on the right | Made by the tree, both are on the left |
| Width of rows in `TreeWidget` | As their content | They are expanded |
| Inner branches of a collapsed one in `TreeWidget` | Forget that they were expanded | Stay expanded as long as the tree is shown |
| Branch in `TreeWidget` which is expanded in its first frame | Appears by an animation | Is expanded immediately |
| Click on a branch in `TreeWidget` which is collapsing | Collapses it from the beginning | Expands it from its current size |
| Dropping a row of `TreeWidget` | Only before another row | Before it, after it or into a branch |
| Dragged branch of `TreeWidget` | Leaves the tree and floats at the mouse | Stays in the tree, its text is next to the mouse |
| Focused widget in a branch collapsed by the application | Loses focus | The branch gets focus |
| Target under the mouse when dragging between widgets | Highlighted by the application | Highlighted by itself |
| Dragging between widgets by a finger | Starts immediately | Starts after holding, otherwise the finger scrolls |
| Dragging by more fingers at once | Possible | Only one value can be dragged |
| Content of `cacheSize` | Made only when it is visible, so its layout can be wrong in the first frame | Made already near the visible area |
| Tab key in rows with `cacheSize` | Reaches only visible rows | Reaches also rows less than 200 logical units away, so it usually goes through all of them |
| Width of `cacheSize` changes | Invisible content keeps the old size | Its size is updated when the width stops changing |
| Focus or dragging in `cacheSize` which is not visible | Ends | Continues |
| `cacheSize` which is empty at first | Never shows what is added to it later | Shows it |
| Gray or black color in `colorPicker` chosen by RGB sliders or by writing | Hue changes to red | Hue stays |
| Arrows on the hue bar of `colorPicker` | All four change hue | Only those along the bar, the other ones move focus |
| Transparent color in `colorPicker` without `alpha` | Its text is marked as an error | Its text is without alpha, which stays the same |
| New rows in `grid` which need more space | Are cut until the application calls `autoSize` | Get larger |
| Sizes in `grid` change | The visible content moves | The first visible cell stays at its place |
| Column of `grid` which is not visible when sizes are being found out | Is 10 units wide | Gets its width when it appears |
| Sizes of columns and rows in `grid` | Can be in fractions of a pixel | Are rounded up to whole pixels |
| `grid` which is empty at first | Widths of columns are given by headers and stay | They are given when it has some rows |
| Millions of rows in `grid` | Positions are `f32`, so rows are not exactly next to each other, and each frame adds heights from the beginning | Rows are exactly next to each other and their number does not affect the speed |
| State of widgets in cells of `grid` after sorting | Stays at the same position | With `key` it moves with the row |
| Dragging the edge of a column in `grid` | Changes also columns before it, so the edge does not have to stay under the mouse | Columns before it stay the same |
| Making a column in `grid` narrower than the smallest width | Next columns on the left get narrower | It stops |
| Shrinking columns of `grid` which do not fit | All in the same ratio | Those which are wider than their content are first |
| Height of rows in `grid` after the width of columns changes | Gets smaller only after `autoSize` | Is found out again |
| Widths of columns in `grid` set by the user after zooming | Stay, like all others | Stay, others are found out again |
| Widget in the cell of `grid` with the cursor | Gets focus only when the application calls `focusOnWidget` | Gets focus by itself |
| Cell of `grid` with more widgets | Tab skips them and goes to the next cell | Tab goes through them |
| Cell with the cursor in `grid` when its widget has focus | Is not highlighted | Is highlighted |
| Missing cells in `grid` | The cursor skips them | They are the same as empty ones |
| Scrolling `grid` by the mouse | The cursor moves to the closest made cell | The cursor stays |
| Page Up and Page Down in `grid` | Scroll | Move the cursor |
| Ctrl+Tab in `grid` | The same as Tab | Leaves the table |
| First click into `grid` without focus | Only gives it focus | Activates the cell too |
| Selecting rows in `grid` | Missing | `select_rows` turns it on |
| Editing a text in `grid` which the user scrolls away | The new text is lost | The new text is confirmed |
| Up and down arrow while editing a text in `grid` | Move in the text | Confirm a single line text and move the cursor |
| F2 in `grid` | Nothing | Edits the text |
| Keys pressed in the same frame as the one which starts or ends editing in `grid` | Are lost or go to the old cell | Go to the right cell |
| Expanded rows and widgets in more columns with `layout_only` of `grid` | Missing | `grid_layout` can do it |
| Not enough space for `grid` with `layout_only` | Scrolls | Expanded columns and rows get smaller first |
| Range of a `plot` axis given by the application without `min` or `max` | Is written to the axis in the first frame and then stays | Always corresponds to the current data |
| `plot` after a change of data | The range is from the previous frame | The range is from the same frame |
| Axis of `plot` without a name | Has no ticks | Has ticks, `no_ticks` hides them |
| Numbers of ticks in `plot` | Always 2 decimal places, 4 on a logarithmic axis | As many as needed, overlapping ones are omitted |
| Tick exactly at the end of a linear axis in `plot` | Is missing | Is there |
| Subticks of a linear axis in `plot` | Split the distance into 4 parts | Into 4 or 5, so they are at round numbers |
| Logarithmic axis of `plot` with less than two powers | Has at most one tick | Has ticks at round numbers |
| Size of ticks and gridlines in `plot` | Pixels | Logical units |
| Line of `plot` at the edge of the range | A half of its thickness is cut off | Is whole |
| NaN and infinity in `plot` | Break the plot | Interrupt the line |
| Value under the mouse in `plot` | The last point up to 3 units from the mouse, not formatted | The closest point up to 10 units, formatted like ticks and highlighted |
| Default colors in `plot` | One color for all | Each line and group of bars has its own |
| Legend of `plot` | Missing | `legend` |
| Parts of `Picture` scrolled out of the view | Missing | Are there |
| `Picture` in a translucent parent | Opacity is applied twice | Applied once, the file is not translucent |
| Transparent parts of `Picture` in JPEG | Black or wrong colors | `background`, by default white |
| Debug window and modal subwindows | A modal subwindow can cover and block it | It is always over modal subwindows |
| Click into the debug window while picking a widget | Ends picking | Works, picking continues |
| Information about a widget which disappeared | Disappears from the debug window | Stays |
| Font, size or padding changed in the debug window | Some widgets ignore it or use it only partially | The same as in the code |
| Panel of docking moved to another split | Its widgets lose their state | Widgets keep their state and focus |
| Names of panels in docking | Hashed, two panels could get the same ID | Compared whole |
| Changing the layout of docking while it is shown | Not allowed, the application must wait for the end | Allowed, it is used in the next frame |
| Damaged layout of docking | Must be a valid `Snapshot` | Is repaired, unknown and repeated panels are removed |
| Group of docking whose size is zero | Is not made, widgets lose their state | Is made |
| Press on the handle of docking | Takes keyboard focus, the handle then jumps to the mouse | Focus stays and the handle keeps its distance |
| Place for a dragged panel of docking | The zone under the mouse is highlighted | The space which the panel will get is highlighted |
| Edges of the whole docking | Only where no group is under the mouse, usually only on handles | 12 units along all edges, 6 at the top |
| Panel of docking dropped on tabs | Always becomes the last tab | Goes to the position under the mouse |
| Panel of docking dropped into the middle of its own group | Becomes the last tab | Starts to float |
| Panel of docking dropped back to the same place | Can change sizes of groups | Changes nothing |
| Floating group of docking dropped at an edge | Divides the floating window, which is then broken | Floating groups cannot be divided |
| Dragging the only tab of a floating group | The window stays until the drop | The window moves with the mouse |
| Order of floating groups of docking | Not saved | Saved in the layout |

## API

| Area | DVUI | Odin DVUI |
|---|---|---|
| Points and colors | Structures with methods | Arrays with operators and `core:math/linalg` |
| Default color | `Color{}` is opaque white | `Color{}` is transparent |
| Units of corners | Logical, natural and physical | Logical and physical |
| Moving a rect | `offset`, `offsetNeg`, `offsetPoint`, `offsetNegPoint` | `rect_offset` with a point |
| Same corners | `CornerRect.all`, `round`, `chamfer` | `corner_rect_all` with a style |
| Backend | Chosen at compile time | `Backend` struct with procedures |
| Vertex indices | `u16` or `u32` depending on a build option | `u32` |
| Current window | One for the whole program | Separate for each thread |
| Texture formats | RGBA, YUV and others | Only RGBA |
| Destroying a texture | Immediately or with `destroyLater` | `texture_destroy` always waits for the end of the frame |
| Color or gradient | `ColorOrGradient` with the gradient inside | `Paint` with a pointer to the gradient |
| Color from options | `Options.color` returns also gradients | `options_paint` returns also gradients, `options_color` only colors |
| Angles in gradients | Degrees, zero goes from the left to the right | Radians, zero goes from the top to the bottom |
| Opacity of a gradient | Field `alpha` | Opacity of its colors or `alpha` for everything |
| Size of a radial gradient | Also a radius in logical units | Only by the shape or by `anchor` |
| Settings of drawing procedures | Structs | Parameters with default values |
| Creating a font | `Font.find` and `with*` methods | `font_make` and changing fields |
| Adding a font | `addFont` only for normal weight and style | `font_add` with weight and style, also outside of a frame |
| Following dark colors of the operating system | Only when the window is created | `theme_system` can be called any time |
| Results of `textSizeEx` | Pointers in options | Results of `font_text_size_line` |
| `kern_in`, `kern_out` | Speed up repeated measuring | Do not exist, kerning is remembered for each pair of glyphs |
| Textures with glyphs | One for each font and size | One for the whole window |
| Options which are not set | `?T` | `Maybe(T)` |
| Place in the code | `@src()` in each call | Filled in automatically, only procedures which wrap widgets pass it |
| End of a widget with children | `defer box.deinit()` | End of the block `if dvui.box() { ... }`, or `box_begin` and `box_end` |
| Text of `label` | `label` formats, `labelNoFmt` does not | `labelf` formats, `label` does not |
| Interface for children | `Widget` with a pointer and a table of functions | `Widget_Data` with a pointer to `Widget_Procs` |
| Result of `spacer` and `separator` | `WidgetData` | Nothing, `Widget_Data` is available through `Options.data_out` |
| Zoom of the whole GUI | `Window.content_scale` without limits | `Window.zoom` from 0.3 to 5, `Window.content_scale` is computed |
| Time to the next frame | `end` returns microseconds | `window_end` returns `time.Duration` |
| Adding events | Before or after `begin` | Only between frames |
| Cursor in GUI over other content | The application sets it according to `cursorRequestedFloating` | GUI sets it and then returns the cursor of the application |
| Reference to an event | `event_num` | Pointer to the event |
| Handled event | `e.handle(@src(), wd)` | `e.handled = true` |
| Mouse capture | `captureMouse` with `null` ends it | `mouse_capture` and `mouse_release` |
| Keybinds | Named by strings, any number of alternatives | Array indexed by `Keybind_Name`, two alternatives |
| Fourth and fifth mouse button | `four`, `five` | `Back`, `Forward` |
| Refreshing from another thread | `refresh` with a window | `window_wake` |
| Button with custom content | `ButtonWidget` and its methods | `button_begin` and `button_end`, `disabled` instead of skipping `processEvents` |
| Widgets which cannot be used | Only `grayed` of a button, which can still be clicked | `disabled` in settings of all controls |
| `buttonIcon` | Separate settings of the button and the icon | `Button_Icon_Init` contains both |
| Opening a URL | `openURL` with `new_window`, which SDL ignores | `url_open` without it |
| Value of `slider` | Field in the settings | The first parameter |
| Vertical `slider`, `progress` and scroll bar | `dir` or `direction` | `vertical` |
| Aligning widgets | `Alignment` with methods | `alignment_begin`, `alignment_spacer` and `alignment_end` |
| Time in animations | Microseconds relative to the current frame | `time.Duration`, start and end in the same time as `Window.frame_time` |
| Easing | Any function | `ease.Ease` from `core:math/ease` |
| `reduce_motion`, `hover_fade_secs` | Global variables | Fields `reduce_motion` and `fade_duration` in `Window` |
| Settings of `animate` | `kind` and `duration` are required | The default is `.Alpha` and 300 ms |
| `AnimateWidget.start`, `startEnd`, `end` | Methods | `animate_show`, `animate_hide` and the field `hidden` |
| Time of the frame | Passed to `begin` | Comes from `Backend.now` |
| Colors of styles in the theme | Fields `control`, `window` and others | Array `styles` indexed by `Style` |
| Icons | Name and data | Only data |
| Icon colors from the file | `null` in `IconRenderOptions` | `original_colors` in `Icon_Init` |
| Icon set | Entypo | None, applications bring their own icons |
| `buttonLabelAndIcon` | The text is in the struct | The text and the icon are parameters |
| Image file | `imageFile` with bytes, a name, interpolation and invalidation | `[]byte`, the rest is in `Image_Init` |
| Image formats | Formats of stb_image | PNG and JPEG, others from `core:image` after importing them |
| Invalidating an image | `textureInvalidateCache` with a hash | `image_invalidate` with the source |
| Result of `image` | `WidgetData` | Nothing, `Widget_Data` is available through `Options.data_out` |
| Own textures in the cache | `textureAddToCache`, `textureRetain` | Do not exist, use `texture_from_image` or `texture_create` |
| Source of a ninepatch | Only an image file | Any `Image_Source` |
| Ninepatches in the theme | Values in styles, for `content` in the theme itself | Pointers in `styles`, also for `.Content` |
| No ninepatch | `Ninepatch.none` | `ninepatch_none` |
| Mouse wheel | Mouse actions `wheel_x` and `wheel_y`, positive values scroll up or left | `Wheel_Event`, positive values scroll down or right |
| `scroll_speed` | Global variable | Field of `Window` |
| `ScrollInfo` | Contains also modes of scrolling, the position and size are in `viewport` | `Scroll_Info` has `offset` as `f64` and `viewport_size`, modes are only in `Scroll_Area_Init` |
| `user_scroll` | Pointer in the settings | Field of `Scroll_Info` |
| `offsetFromMax`, `scrollPageUp`, `scrollPageDown` | Methods | Difference of `scroll_max` and `offset`, `scroll_by_pages` |
| `ScrollContainerWidget` | Can be used alone | Is a part of `scroll_area` |
| `scrollTo` | Struct with a rect | `scroll_to_rect` |
| `scrollDrag` | Called for each movement of the mouse | `scroll_drag` is called in every frame during dragging |
| `addText`, `format`, `addTextClick`, `addTextHover`, `addLink` | Methods of `TextLayoutWidget` | `text_add`, `text_addf`, `text_click`, `text_hover`, `text_link` in the block of `text_layout` |
| `addTextDone` | Can be called before the end of the widget | Does not exist |
| `Selection` | `cursor`, `start` and `end` | `anchor` and `cursor`, see `text_selection_range` |
| Binds which extend the selection | Separate ones, for example `char_left_select` | The same as for moving, with Shift |
| `break_lines` | True by default | `no_break_lines` |
| `process_events_in_deinit` of `TextLayoutWidget` | Turns events off | The opposite `no_events` |
| `cache_layout` | Speeds up long texts, but the application must not change the text or must report it by `textChanged` | Does not exist, positions are always remembered and changes are found by comparing |
| Text of `textEntry` | `InitOptions.text` with more kinds of storage, the default is memory of the widget | First parameter `^strings.Builder` |
| Length of text in `textEntry` | At most 10,000 bytes without own buffer | Not limited until `limit` is set |
| `text_initial`, `textSet`, `textGet` | Settings and methods | The application works directly with the builder, `text_entry_set` makes a change which can be undone |
| `text_changed`, `enter_pressed` | Fields of `TextEntryWidget` | Results of `text_entry` |
| `password_char` | String | `rune` |
| `scroll_vertical`, `scroll_horizontal` and modes of bars | Can be set | Depend on `multiline` and `break_lines` |
| `filterIn`, `filterOut` | Methods of `TextEntryWidget` | `allowed_characters` in `Text_Entry_Init` |
| `wantTextInput` | Rectangle | `text_input_request` with `Text_Input` |
| Results of `textEntryNumber` and `textEntryColor` | Struct with `value`, `changed` and `enter_pressed` | `changed, enter`, the reason of an error is in `status_out` |
| Value of `textEntryNumber` and `textEntryColor` | Optional pointer in the settings | The first parameter, always needed |
| `text` and `text_limit` of `textEntryNumber` | Can be set | Do not exist |
| Alpha in `textEntryColor` | `allow_alpha`, own error | `no_alpha`, the error is `Invalid` |
| Value of `sliderEntry` | `f32` in the settings | The first parameter, any integer or float type |
| `sliderVector` | Exists | Does not exist, use a loop |
| Custom subwindow | Each widget calls `subwindowCurrentSet`, `subwindowAdd`, `captureMouseMaintain`, `clipSet` and `RenderFrontToBack` | `subwindow_begin` and `subwindow_end` |
| `mouse_events`, `stay_above_parent` | True by default | `ignore_mouse` and `raisable`, opposite meaning |
| `focusWidget` in another subwindow | Needs also the ID of the subwindow | `focus_set` finds the subwindow itself |
| `nav_key_dir` in `focusGroup` | Field of settings | `dir` in `Focus_Group_Init` |
| `focusNext`, `focusPrev` | Methods of `FocusGroupWidget` | Do not exist |
| `tabIndexGroup` | `id_extra` and `tab_index` in a struct | `tab_index` is a parameter, `id_extra` is not needed |
| Position of subwindows | `Rect.Natural`, includes content scaling | `Rect` in logical units of the whole window. `Rect_Natural` does not include content scaling |
| `floatingWindow` and `windowHeader` | The result of `windowHeader` is passed to `dragAreaSet` | `window_header` sets the area for moving itself |
| `osWindow` | Settings of the window and of `Window`, content without a background | `Os_Window_Init` and `Options` of a box which fills the window |
| `pop_flag`, `open_flag`, `rect_or_size`, `right_str` of `popWindow` | Fields of settings, `rect_or_size` does nothing | `popped`, `open`, `rect`, `text` |
| `icon`, `fullscreen`, `hidden` of `osWindow` | Exist | Do not exist, the application uses the window from SDL |
| `open_flag` and `close` of `floatingWindow` | Exist | Do not exist, the application sets its variable |
| `autoSize`, `autoPosition` | Methods | `floating_window_auto_size`, `floating_window_center` |
| `resize`, `stay_above_parent_window` | Fields of the settings | `no_resize`, `above_parent` |
| `rect` in `FloatingWindowWidget.InitOptions` | `Options.rect` wins when the window opens | Wins over `Options.rect` unless it is zero |
| `dragPreStart`, `dragStart`, `dragging` | The window remembers dragging | `mouse_dragged` tells whether the user is dragging, the widget remembers the position |
| `dragName`, `drag_name` in `eventMatch` | Dragging has only a name, the application remembers the value | `drag_source` and `drop_target` carry a value, the target accepts it by its type |
| Submenu | `menuItemLabel` with `submenu` returns a rect which is passed to `floatingMenu` | Block of `submenu` |
| `context` | `activePoint` returns a point which is passed to `floatingMenu` | Block of `context_menu` |
| `menuItemLabel`, `menuItemIcon` | Two functions, they return an optional rect | `menu_item` with a text and `icon`, the result is `bool` |
| Expanding menu items | Each item needs `expand` | Items of a vertical menu are expanded |
| `highlight_only`, `focus_as_outline` | Exist | Do not exist |
| `close` of `floatingMenu` | Method | `menu_close` |
| `hold_menu_duration_ns` | Nanoseconds | `hold_duration` in `Window` is `time.Duration` |
| `dropdown` and `dropdownEnum` | The choice is a union `DropdownChoice` | The choice is a pointer to a value or to `Maybe` |
| `null_selectable` | The default is `true` | `no_clear` with the opposite meaning |
| `DropdownWidget` | `dropped`, `addChoice`, `addChoiceLabel` | Block of `dropdown_menu` with `menu_item`, or `dropdown_begin`, `dropdown_open` and `dropdown_end` |
| `selected_index` in `DropdownWidget` | Setting of the whole widget | `selected` in `Menu_Item_Init` |
| `suggestion` | Called before `TextEntryWidget` processes events, items are added by `addChoice` | Block after `text_entry` with `menu_item` |
| `open_on_focus`, `open_on_text_change` | The default is `true` | `no_open_on_focus`, `no_open_on_text` |
| `button` in `suggestion` | Exists | Only `combo_box` has it |
| `comboBox` | Returns a struct, texts are given to `entries` later | One procedure, texts are a parameter and the chosen index is in `chosen_out` |
| `from` in `popup` | Point | Rect in pixels, the popup is below it or above it |
| `tooltip` | Formats the text, `active_rect` is required | Does not format it, the place is the previous widget or `rect` |
| `FloatingTooltipWidget` | `shown` and `deinit` | Block of `floating_tooltip` |
| `position` of a tooltip | `horizontal`, `vertical`, `sticky`, `absolute` | `Right`, `Below`, `Mouse`, `rect` in options |
| `delay` of a tooltip | Microseconds, includes fading in | `time.Duration` without fading in |
| `scale` of a tooltip | Exists | Does not exist |
| `addTextTooltip` | Method of `TextLayoutWidget` | `text_tooltip` in the block of `text_layout` |
| Response of a dialog | Only `callafterFn` | Result of `dialog`, or `on_close` in `dialog_add` |
| Data for the response | Fields of a struct are copied into data of the dialog | `user_data` is a pointer owned by the application |
| `modal` and `default` of a dialog | `true` and `.ok` by default, `null` means no focused button | `not_modal` and `default_button`, `.None` means no focused button |
| `dialogAdd`, `toastAdd`, `displayFn` | Show any content | Do not exist, the application uses `floating_window` or `floating_widget` |
| `dialogRemove`, `toastRemove` | Exist | Do not exist, the application changes `open` of `dialog` |
| `timeout` of a toast | Microseconds, `null` means forever | `duration` is `time.Duration`, `until_click` means forever |
| `subwindow_id` of a toast | Optional ID | `area`, zero means the whole window |
| File dialogs | `dialogNativeFileOpen`, `dialogNativeFileOpenMultiple`, `dialogNativeFileSave` and `dialogNativeFolderSelect` from the library tinyfiledialogs | `file_dialog` from SDL3, called in every frame |
| File filters | List of patterns like `*.png` with one description | More `File_Filter` with extensions like `png;jpg` |
| `toastsShow` | Takes `Rect.Natural`, `toastsFor` iterates over toasts | `toasts_show` takes a rect in pixels, there is no iterator |
| `scale` | Optional pointer in the settings | The first parameter is a number, always needed |
| `virtualParent` | Remembers a rect around its children | Its rect is the content of its parent |
| `showFirst`, `showSecond` of `paned` | Methods, children belong to `paned` | Blocks of `paned_first` and `paned_second`, panes are widgets with their own options |
| `direction`, `collapsed_size` of `paned` | Required | `vertical`, by default it never collapses |
| Pane shown by collapsed `paned` | Chosen by `animateSplit` to 0 or 1 | Variable of the application in `pane` |
| `animateSplit`, `autoFit` | Methods | `paned_animate_ratio`, `paned_autofit` |
| `uncollapse_ratio`, `draw_in_deinit` | Exist | Do not exist |
| `addTab`, `addTabLabel` | Methods of `TabsWidget` | `tab`, or `tab_begin` and `tab_end`, in the block of `tabs` |
| `dir`, `draw_focus` of `tabs` | Exist | `vertical`, `no_focus_border` |
| `id_extra` of tabs | The default is the order of the tab | Set by the application in a loop |
| Button in a tab | Needs `process_events = false` and calling `processEvents` | Works by itself, a click on the tab is returned by `tab_end` |
| Result of `reorder` | `removed` and `insertBefore` of each item, and `finalSlot` | `Reorder_Move` after the block |
| `draggable` in `ReorderWidget` | Needs `reorderable` | `reorder_handle` finds its item itself |
| `reorderSlice` | The second index is an item before which the element is inserted | `to` is the position after the move |
| `drag_name` in `reorder` | Connects lists with the same name, the application puts the result together | `reorder_group` around lists, the result is `Reorder_Group_Move` |
| `reorder_id`, `draw_target`, `reinstall` in `reorder` | Exist | Do not exist |
| `TreeWidget.branch` | Method, a branch without `expander` is a leaf | `tree_branch` and `tree_leaf` in the block of `tree` |
| `expander` of a branch | Ends the row and starts children | `tree_branch` is one block, `tree_branch_content` is for an own row |
| `indent` of a branch | Setting of `expander` | `margin` of `content` in `Tree_Init` |
| `animation_duration`, `animation_easing` of a branch | Settings of each branch | `duration` in `Tree_Init`, easing cannot be changed |
| Button in a row of `TreeWidget` | The row takes its clicks | Works by itself |
| Moving branches of `TreeWidget` | `removed` and `insertBefore` of each branch, turned off by `enable_reordering` | `drag_value` of rows and `tree_drop` after them |
| `drag_name`, `branch_id` in `TreeWidget` | Connect trees and name branches | Do not exist, `drag_value` is enough |
| `uncached` of `cacheSize` | Method which the application must check | Result of the block `cache_size` |
| Value of `colorPicker` | `HSV` in the settings | The first parameter is `Color`, the widget remembers `HSV` |
| `dir`, `hex_text_entry` of `colorPicker` | Exist | `vertical`, `no_hex` |
| `ColorPickerWidget` | The square and the bar without sliders | `color_picker` with `sliders = .None` and `no_hex` |
| `valueSaturationBox`, `hueSlider` | Can be used alone | Are parts of `color_picker` |
| `colHeader`, `cell` of `grid` | Methods, numbers of the column and row are in the settings | Blocks of `grid_header(col)` and `grid_cell(col, row)` |
| `rowsVisible`, `colsVisible`, `autoSize` of `grid` | Methods | `grid_rows`, `grid_cols`, `grid_auto_size` |
| `scroll_opts` of `grid` | All settings of `scrollArea` | `info`, `vertical_bar` and `horizontal_bar`, `shrink` makes columns narrower instead of scrolling horizontally |
| `resizable` of a column in `grid` | In the header and in the cell | The opposite `fixed`, only in the header |
| `headerSortable` of `grid` | Method of a cell, the widget keeps the order | `grid_sort_button`, the application keeps the order in `Grid_Sort` |
| `moveCursor`, `ensureFocus` of `grid` | Methods | `cursor` in `Grid_Init`, `focus_set` with ID of the table |
| `cellActivated`, `cellHovered` of `grid` | Methods, the second one returns the cursor when the keyboard is used | `grid_activated` after cells, `grid_hovered` only for the mouse |
| `editable` of a cell in `grid` | Method, always multiline | `grid_editable`, `multiline` turns it on |
| `row` in `focusOnWidget` and `draw_focus` of a cell | The application makes moving by rows from them | `cursor_mode = .Row` |
| `layout_only` of `grid` | Setting, each cell has its column and row | Widget `grid_layout`, each child is the next cell |
| `line` and `bar` of `plot` | Methods, a line must be ended by `stroke` and `deinit` | `plot_line`, `plot_point`, `plot_points`, `plot_bars` and `plot_bar` in the block of `plot` |
| `plotXY` | Plot with one line and without axes | `plot` with `no_ticks` and `plot_points` |
| Axes of `plot` | Pointers | Structs in the settings |
| `side` of ticks in `plot` | `left_or_top`, which is at the bottom on the x axis, and `right_or_bottom` | `Near` and `Far` from numbers |
| `gridline_color` of `plot` | Turns gridlines on | `gridlines` turns them on, the color is optional |
| `tick_num_max`, precision of numbers in `plot` | Exist | Do not exist, `format` can make any text |
| `Picture` | `start`, `stop`, `deinit`, `png` and `jpg` | `picture_begin`, `picture_end` and `picture_encode` |
| Debug window | `toggleDebugWindow`, shared by the whole program | `Window.debug.open` in the main window |
| Button "Panic" and `max_fps` in the debug window | Exist | Do not exist |
| Changes of options in the debug window | A copy of all options | Only the changed fields, also in the copied code |
| Writing the tree of widgets to JSON | `captureFrame`, `dumpFrame` and others | Does not exist |
| `dockspace` | `while (dock.panel())` with `end` for each panel | `for panel in dvui.dock_panels()` in the block of `dock` |
| `DockLayout` | Nodes with numbers, `splitLeaf`, `insertTab`, `movePanel` and others | `dock_add` next to a panel with the given name |
| `Snapshot` of the layout | The application writes and reads it | `Dock_Layout` itself can be saved |
| `panelInfo` of docking | Callback | `panels` in `Dock_Init` |
| Closing a panel of docking | Always removes it | With `open` the application decides |
| `drawHeaderExtra` of docking | Callback | Block of `dock_header` |
| `panel_background`, `tab_options` of docking | Optional | `group` and `tab` |
| `onTabContextMenu`, `tab_options_selected`, `close_button_visibility` of docking | Exist | Do not exist |
| `floatPanel` of docking | Always needs a rect | `dock_float`, without a rect the window is centered |
