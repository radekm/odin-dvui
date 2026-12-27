package dvui

Button_Init :: struct {
	// Shows that the button cannot be used now. It can still be clicked, so the application can explain the reason.
	grayed:          bool,
	disabled:        bool, // It is grayed and ignores all events.
	no_focus_border: bool,
}

Button_Widget :: struct {
	using wd:        Widget_Data,
	init:            Button_Init,
	clicked:         bool,
	hovered:         bool,
	content_options: Options, // For widgets in the button. Has colors for the current state.
}

@(private)
button_procs := Widget_Procs {
	rect_for = proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
		return place_in(rect_just_size(widget_rect(widget, .Content)), min_size, expand, gravity)
	},
	min_size_for_child = proc(widget: ^Widget_Data, size: Size) {
		widget.min_size = size_max(widget.min_size, options_pad_size(widget.options, size))
	},
}

// Returns whether the button was clicked. The text can have more lines.
button :: proc(text: string, init: Button_Init = {}, opts: Options = {}, loc := #caller_location) -> (clicked: bool) {
	b := button_begin(init, opts, loc)
	defer button_end(b)
	label(text, {align = {0.5, 0.5}}, options_override(b.content_options, {gravity_x = 0.5, gravity_y = 0.5}))
	return b.clicked
}

// Button with any content:
//
//     b := dvui.button_begin()
//     dvui.label("Save", opts = b.content_options)
//     dvui.button_end(b)
//     if b.clicked do save()
//
// Use a box to place more widgets next to each other.
@(require_results)
button_begin :: proc(init: Button_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Button_Widget {
	defaults := Options {
		name       = "Button",
		margin     = rect_all(4),
		padding    = rect_all(6),
		corners    = CORNER_RECT_DEFAULT,
		background = true,
		style      = .Control,
	}
	o := options_override(defaults, options_edited(opts, loc))
	if init.grayed || init.disabled do o.color_text = color_average(options_color(o, .Text), options_color(o, .Fill))

	b := new(Button_Widget, frame_allocator())
	b.wd = widget_init(o, &button_procs, loc)
	b.init = init
	widget_register(b)
	if !init.disabled {
		tab_index_set(b)
		b.clicked, b.hovered = widget_clicked(b)
	}

	b.content_options = pressable_draw(b, b.hovered, !init.disabled && mouse_captured(b.id))
	parent_set(b)
	return b
}

button_end :: proc(b: ^Button_Widget) {
	if !b.init.no_focus_border && !b.init.disabled do widget_draw_focus(b)
	widget_finish(b)
	parent_reset(b)
}

// Draws the background of a widget which can be pressed. Returns options for its children with colors for the current
// state. With transparent the background is visible only during hovering and pressing.
@(private)
pressable_draw :: proc(wd: ^Widget_Data, hovered, pressed: bool, transparent := false) -> (content_options: Options) {
	// Only colors and ninepatches change.
	o := wd.options
	drawn := wd^
	fade := hover_fade(wd.id, hovered)
	if pressed {
		drawn.options.color_fill = options_paint(o, .Fill_Press)
		drawn.options.color_text = options_paint(o, .Text_Press)
		drawn.options.ninepatch_fill = options_ninepatch(o, .Press)
	} else if fade > 0 {
		drawn.options.color_fill = paint_lerp(options_paint(o, .Fill), options_paint(o, .Fill_Hover), fade)
		drawn.options.color_text = paint_lerp(options_paint(o, .Text), options_paint(o, .Text_Hover), fade)
	}
	if hovered && !pressed do drawn.options.ninepatch_fill = options_ninepatch(o, .Hover)
	if transparent {
		drawn.options.background = pressed || fade > 0
		if !pressed do drawn.options.color_fill = color_opacity(options_color(o, .Fill_Hover), 0.5 * fade)
	}
	widget_draw_background(&drawn)
	return options_strip(drawn.options)
}
