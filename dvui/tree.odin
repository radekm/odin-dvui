package dvui

import "base:runtime"
import "core:time"

Tree_Init :: struct {
	// For boxes with children of branches. The margin on the left is their indent, 10 by default.
	content:  Options,
	duration: Maybe(time.Duration), // Of expanding, collapsing takes a half of it. The default is 100 ms.
	buttons:  bool, // Rows look like buttons and have arrows on the right.
}

Tree_Widget :: struct {
	using stack:   Stack_Widget,
	init:          Tree_Init,
	group:         ^Focus_Group_Widget,
	branches:      [dynamic]Id, // Which were made in this frame. A branch is always after its parent.
	current:       ^Tree_Branch_Widget, // The innermost branch which was not ended yet.
	first:         Id, // The first row which can get focus. Zero until it is made.
	focus_content: ^Event, // It moves focus to the first row in the current branch. Nil means nothing.
}

// Represents a branch or leaf. Its children are placed next to each other.
Tree_Row :: struct {
	using box:       ^Box_Widget,
	tree:            ^Tree_Widget,
	outer:           ^Tree_Branch_Widget, // The same as in Tree_Branch_Widget.
	disabled:        bool,
	pressed:         bool,
	arrow:           Widget_Data, // Space for the arrow. Its ID is zero when the row does not have it.
	content_options: Options, // For widgets in the row. Has colors for the current state.
}

Tree_Branch_Init :: struct {
	expanded:         ^bool, // Where to keep whether it is expanded. Nil means in data of the tree.
	default_expanded: bool, // Used in the first frame when expanded is nil.
	no_arrow:         bool, // For example for an empty one. Its space stays.
	icon:             []byte, // In the TinyVG format. Nil means none.
	icon_expanded:    []byte, // Nil means the same as icon.
	icon_init:        Icon_Init,
	selected:         bool, // Its row is highlighted.
	disabled:         bool, // Its row is grayed and ignores all events. Children still work.
}

Tree_Leaf_Init :: struct {
	icon:      []byte, // In the TinyVG format. Nil means none.
	icon_init: Icon_Init,
	selected:  bool, // It is highlighted.
	disabled:  bool, // It is grayed and ignores all events.
}

Tree_Branch_Widget :: struct {
	using stack: Stack_Widget,
	init:        Tree_Branch_Init,
	tree:        ^Tree_Widget,
	outer:       ^Tree_Branch_Widget, // Branch in which it is. Nil means directly in the tree.
	state:       ^Tree_Branch_State,
	expanded:    ^bool, // Never nil. After a click it changes in tree_branch_content.
	row:         ^Tree_Row,
	row_ended:   bool,
	clicked:     bool, // Known after tree_branch_content.
	animate:     ^Animate_Widget, // Nil when the content is not shown.
	content:     ^Box_Widget, // The same.
}

@(private)
Tree_Branch_State :: struct {
	outer:        Id, // Zero means directly in the tree.
	expanded:     bool, // Not used when the application has its own variable.
	target:       bool, // Whether the content was expanding or collapsing the last time.
	shown:        bool, // The content is made. It is true also during collapsing.
	made:         bool, // In this frame.
	content_made: bool, // The same.
}

@(private)
tree_procs := Widget_Procs {
	rect_for           = stack_rect_for,
	min_size_for_child = stack_min_size_for_child,
}

@(private)
tree_branch_procs := Widget_Procs {
	rect_for           = stack_rect_for,
	min_size_for_child = stack_min_size_for_child,
}

// Branches which can be expanded and leaves:
//
//     if dvui.tree() {
//         if dvui.tree_branch("Documents") {
//             if dvui.tree_leaf("Notes") do open_notes()
//             if dvui.tree_leaf("Letter") do open_letter()
//         }
//         if dvui.tree_leaf("Trash") do open_trash()
//     }
//
// - Tab goes to the whole tree as if it was one widget. Arrows up and down move focus between rows.
// - The right arrow expands a branch or goes into it. The left one collapses it or goes to the branch around.
// - Branches remember whether they are expanded also inside of a collapsed one, as long as the tree is shown.
@(require_results)
@(deferred_in = tree_end_of_block)
tree :: proc(init: Tree_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = tree_begin(init, opts, loc)
	return true
}

@(private)
tree_end_of_block :: proc(_: Tree_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&tree_procs, loc); wd != nil do tree_end(container_of(wd, Tree_Widget, "wd"))
}

// Like tree, but it must be ended by tree_end.
@(require_results)
tree_begin :: proc(init: Tree_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Tree_Widget {
	t := new(Tree_Widget, frame_allocator())
	t.wd = widget_init(options_override({name = "Tree"}, opts), &tree_procs, loc)
	t.init = init
	t.branches.allocator = frame_allocator()
	widget_register(t, scroll_when_focused = false)
	widget_draw_background(t)
	parent_set(t)
	t.group = focus_group_begin({dir = .Vertical}, {tab_index = opts.tab_index})
	return t
}

tree_end :: proc(t: ^Tree_Widget) {
	focus_group_end(t.group)

	// Reading the state of a branch in a collapsed one keeps it for the next frame. Branches removed by the application
	// are forgotten, so the state does not grow forever.
	previous, _ := data_get_slice(t.id, "_tree", Id)
	for id in previous {
		state := data_get_ptr(id, "_tree_branch", Tree_Branch_State)
		if state == nil || state.made do continue
		outer: ^Tree_Branch_State
		if state.outer != 0 do outer = data_get_ptr(state.outer, "_tree_branch", Tree_Branch_State)
		if outer == nil || outer.content_made {
			data_remove(id, "_tree_branch")
		} else {
			append(&t.branches, id)
		}
	}
	for id in t.branches {
		state := data_get_ptr(id, "_tree_branch", Tree_Branch_State)
		state.made, state.content_made = false, false
	}
	if len(t.branches) > 0 do data_set_slice(t.id, "_tree", t.branches[:])
	else do data_remove(t.id, "_tree")

	widget_finish(t)
	parent_reset(t)
}

// Row with an arrow which shows or hides the block with children.
//
// The block is not made when the branch is collapsed. See tree for an example.
@(require_results)
@(deferred_in = tree_branch_end_of_block)
tree_branch :: proc(
	text: string,
	init: Tree_Branch_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	shown: bool,
) {
	b := tree_branch_begin(init, opts, loc)
	label(text, opts = options_override(b.row.content_options, {gravity_y = 0.5}))
	return tree_branch_content(b)
}

@(private)
tree_branch_end_of_block :: proc(_: string, _: Tree_Branch_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&tree_branch_procs, loc); wd != nil {
		tree_branch_end(container_of(wd, Tree_Branch_Widget, "wd"))
	}
}

// Branch with any content of its row, which can contain also buttons:
//
//     b := dvui.tree_branch_begin()
//     dvui.checkbox(&selected, "Documents", opts = b.row.content_options)
//     if dvui.tree_branch_content(b) {
//         if dvui.tree_leaf("Notes") do open_notes()
//     }
//     dvui.tree_branch_end(b)
//
// The arrow and icon are made before the content. Options belong to the row, except for id_extra, name, rect
// and gravity.
@(require_results)
tree_branch_begin :: proc(
	init: Tree_Branch_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Tree_Branch_Widget {
	b := new(Tree_Branch_Widget, frame_allocator())
	b.init = init
	b.tree = tree_find()
	b.outer = b.tree.current
	o := Options {
		id_extra  = opts.id_extra,
		name      = opts.name if opts.name != "" else "Tree_Branch",
		rect      = opts.rect,
		expand    = opts.expand.? or_else .Horizontal,
		gravity_x = opts.gravity_x,
		gravity_y = opts.gravity_y,
	}
	b.wd = widget_init(o, &tree_branch_procs, loc)
	widget_register(b)
	b.state = data_get_ptr_default(b.id, "_tree_branch", Tree_Branch_State{expanded = init.default_expanded})
	b.state.outer = b.outer.id if b.outer != nil else 0
	b.state.made = true
	append(&b.tree.branches, b.id)
	b.expanded = init.expanded if init.expanded != nil else &b.state.expanded
	parent_set(b)

	row_opts := opts
	row_opts.id_extra, row_opts.name, row_opts.rect = 0, "", nil
	row_opts.gravity_x, row_opts.gravity_y = nil, nil
	icon := init.icon
	if b.expanded^ && init.icon_expanded != nil do icon = init.icon_expanded
	b.row = tree_row_begin(b.tree, {icon, init.icon_init, init.selected, init.disabled}, true, row_opts, #location())
	b.tree.current = b
	return b
}

// Ends the row and starts a box with children, which are below each other. They must not be made when the result is
// false. Options override content from Tree_Init.
@(require_results)
tree_branch_content :: proc(b: ^Tree_Branch_Widget, opts: Options = {}) -> (shown: bool) {
	b.row_ended = true
	b.clicked = tree_row_end(b.row, b)
	expanded := b.expanded^
	if !b.init.no_arrow do draw_expander_arrow(&b.row.arrow, expanded, options_paint(b.row.content_options, .Text))

	state := b.state
	is_new := min_size_get(b.id) == nil
	// Animate only changes which the user can see.
	if is_new do state.shown, state.target = expanded, expanded
	changed := expanded != state.target
	state.target = expanded
	focused := current_window().focused
	if changed && !expanded && !b.init.disabled && focus_is_inside(b, focused) && !id_is_inside(focused, b.row.id) {
		// The focused widget is disappearing.
		focus_set(b.row.id)
	}
	if expanded do state.shown = true
	if !state.shown do return false

	state.content_made = true
	duration := b.tree.init.duration.? or_else 100 * time.Millisecond
	animate_init := Animate_Init {
		kind     = .None if is_new else .Vertical,
		duration = duration if expanded else duration / 2,
		easing   = .Quadratic_Out,
	}
	b.animate = animate_begin(animate_init, {expand = .Horizontal})
	if changed && expanded {
		animate_show(b.animate)
		// It was hidden just in the previous frame.
		if b.animate.value == nil do b.animate.value = 0
	} else if changed {
		animate_hide(b.animate)
	} else if !expanded && b.animate.hidden {
		state.shown = false
		refresh()
	}
	o := Options {
		name   = "Tree_Content",
		margin = Rect{x = 10},
		expand = .Horizontal,
	}
	b.content = box_begin({}, options_override(options_override(o, b.tree.init.content), opts))
	return true
}

tree_branch_end :: proc(b: ^Tree_Branch_Widget) {
	if !b.row_ended do _ = tree_branch_content(b)
	if b.content != nil {
		box_end(b.content)
		animate_end(b.animate)
	}
	b.tree.current = b.outer
	// In a disabled branch it comes from an outer one, where the next row can still get focus.
	if !b.init.disabled do b.tree.focus_content = nil
	widget_finish(b)
	parent_reset(b)
}

// Row without children. Returns whether it was clicked.
tree_leaf :: proc(
	text: string,
	init: Tree_Leaf_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	clicked: bool,
) {
	row := tree_leaf_begin(init, opts, loc)
	label(text, opts = options_override(row.content_options, {gravity_y = 0.5}))
	return tree_leaf_end(row)
}

// Leaf with any content, which can contain also buttons:
//
//     row := dvui.tree_leaf_begin()
//     dvui.checkbox(&selected, "Notes", opts = row.content_options)
//     if dvui.tree_leaf_end(row) do open_notes()
@(require_results)
tree_leaf_begin :: proc(init: Tree_Leaf_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Tree_Row {
	return tree_row_begin(tree_find(), init, false, opts, loc)
}

// Returns whether the leaf was clicked.
tree_leaf_end :: proc(row: ^Tree_Row) -> (clicked: bool) {
	return tree_row_end(row, nil)
}

@(private = "file")
tree_find :: proc() -> ^Tree_Widget {
	for wd := parent_get(); wd != nil; wd = wd.parent {
		if wd.procs == &tree_procs do return container_of(wd, Tree_Widget, "wd")
		if wd.subwindow do break
	}
	parents_error(parent_get(), "Row is not inside of tree. Parents:")
	t := new(Tree_Widget, frame_allocator())
	t.branches.allocator = frame_allocator()
	return t
}

@(private = "file")
tree_row_begin :: proc(
	t: ^Tree_Widget,
	init: Tree_Leaf_Init,
	is_branch: bool,
	opts: Options,
	loc: runtime.Source_Code_Location,
) -> ^Tree_Row {
	row := new(Tree_Row, frame_allocator())
	row.tree = t
	row.outer = t.current
	row.disabled = init.disabled
	o := Options {
		name    = "Tree_Row",
		expand  = .Horizontal,
		padding = rect_all(4),
		corners = CORNER_RECT_DEFAULT,
	}
	if t.init.buttons {
		o.margin = rect_all(1)
		o.padding = rect_all(6)
		o.background = true
		o.style = .Control
	}
	if init.selected do o.background, o.style = true, .Highlight
	o = options_override(o, opts)
	if init.disabled do o = options_disabled(o)
	row.box = box_register({dir = .Horizontal}, o, loc)

	// Clicks are processed at the end, so widgets in the row can use them first.
	hovered := false
	if !init.disabled {
		tab_index_set(row)
		if t.first == 0 do t.first = row.id
		if t.focus_content != nil {
			focus_set(row.id, t.focus_content)
			t.focus_content = nil
		}
		for &e in events() {
			ev := e.kind.(Mouse_Event) or_continue
			if ev.action == .Position && event_match(&e, row) do hovered = true
		}
		row.pressed = mouse_captured(row.id)
	}
	row.content_options = pressable_draw(row, hovered, row.pressed, !(o.background.? or_else false))
	parent_set(row)

	// Leaves have the space too, so their content is aligned with branches. An arrow on the right is made before the
	// content, so a long text is shortened.
	if is_branch || !t.init.buttons {
		arrow := Options {
			min_size_content = size_all(font_text_height(options_font(o))),
			gravity_y        = 0.5,
			data_out         = &row.arrow,
		}
		if t.init.buttons do arrow.gravity_x, arrow.margin = 1, Rect{x = 6}
		spacer(arrow)
	}
	if init.icon != nil {
		icon_opts := Options {
			margin    = Rect{w = 6},
			gravity_y = 0.5,
		}
		icon(init.icon, init.icon_init, options_override(row.content_options, icon_opts))
	}
	return row
}

// The branch is nil for a leaf.
@(private = "file")
tree_row_end :: proc(row: ^Tree_Row, b: ^Tree_Branch_Widget) -> (clicked: bool) {
	t := row.tree
	if !row.disabled {
		clicked, _ = widget_clicked(row)
		if clicked && b != nil do b.expanded^ = !b.expanded^
		for &e in events() {
			ev := e.kind.(Key_Event) or_continue
			if ev.action == .Up || !event_match(&e, row) do continue
			direction := arrow_direction(ev) or_continue
			if direction.x == 0 do continue
			e.handled = true
			if direction.x > 0 {
				if b == nil do continue
				if b.expanded^ do t.focus_content = &e
				b.expanded^ = true
			} else if b != nil && b.expanded^ {
				b.expanded^ = false
				t.focus_content = nil
			} else {
				target := t.first
				for outer := row.outer; outer != nil; outer = outer.outer {
					if outer.row.disabled do continue
					target = outer.row.id
					break
				}
				focus_set(target, &e)
			}
			// It was already drawn.
			refresh()
		}
		if mouse_captured(row.id) != row.pressed do refresh()
		widget_draw_focus(row)
	}
	box_end(row.box)
	return
}
