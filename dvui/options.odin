package dvui

// Larger than any reasonable size, but small enough to stay precise after adding margins.
UNLIMITED :: 2_000_000

Direction :: enum {
	Vertical,
	Horizontal,
}

Expand :: enum {
	None,
	Horizontal,
	Vertical,
	Both,
	Ratio, // Keeps the ratio of width to height.
}

// Position in the available space. 0 is left or top, 1 is right or bottom.
Gravity :: struct {
	x, y: f32,
}

// Settings common to all widgets. Nil means the default of the widget or theme.
Options :: struct {
	// Distinguishes widgets created at the same place in the code, for example in a loop.
	id_extra:         int,
	name:             string, // Kind of the widget. Only for debugging.
	tag:              string, // Unique name for finding the widget by tag_get.
	// Receives a copy of Widget_Data, for example to get the ID or position of the widget.
	data_out:         ^Widget_Data,

	// Order in which Tab goes through widgets. Lower numbers go first and widgets with nil go last. Widgets with
	// the same number are in the order of their creation. Zero means that Tab skips the widget. In focus_group it is
	// the order for arrows. Numbers of widgets in a focus_group or tab_index_group matter only inside of it.
	tab_index:        Maybe(int),

	// Position in the parent, which then does not place the widget and does not count with its size.
	// Zero width or height means the minimal size. Expand can still change them.
	rect:             Maybe(Rect),
	expand:           Maybe(Expand),
	gravity_x:        Maybe(f32), // See Gravity.
	gravity_y:        Maybe(f32),

	// From the outside to the content. See Rect_Generic for the meaning of its fields.
	margin:           Maybe(Rect),
	border:           Maybe(Rect),
	padding:          Maybe(Rect),
	// Without margin, border and padding. The maximum only limits the size requested from the parent
	// and wins over the minimum.
	min_size_content: Maybe(Size),
	max_size_content: Maybe(Size), // Use UNLIMITED to limit only width or height.

	background:       Maybe(bool), // Whether to fill the background.
	corners:          Maybe(Corner_Rect),
	box_shadow:       Maybe(Box_Shadow),
	style:            Maybe(Style), // Colors to use when the following ones are nil.
	color_fill:       Paint,
	color_fill_hover: Paint, // The default is adjusted color_fill, if it is set.
	color_fill_press: Paint, // The same.
	color_text:       Paint,
	color_text_hover: Paint, // The default is color_text, if it is set.
	color_text_press: Paint, // The same.
	color_border:     Paint,
	// Images drawn over the fill, even without background. Use &ninepatch_none for no image.
	ninepatch_fill:   ^Ninepatch,
	ninepatch_hover:  ^Ninepatch, // The default is ninepatch_fill, if it is set.
	ninepatch_press:  ^Ninepatch, // The same.
	font:             Maybe(Font),
	rotation:         Maybe(f32), // Of the content, clockwise in radians. Only some widgets support it.
	theme:            ^Theme, // Nil means the theme of the window.
}

// Values from over win over values from base.
@(require_results)
options_override :: proc(base, over: Options) -> (o: Options) {
	o = base
	if over.id_extra != 0 do o.id_extra = over.id_extra
	if over.name != "" do o.name = over.name
	if over.tag != "" do o.tag = over.tag
	if over.data_out != nil do o.data_out = over.data_out
	if over.tab_index != nil do o.tab_index = over.tab_index
	if over.rect != nil do o.rect = over.rect
	if over.expand != nil do o.expand = over.expand
	if over.gravity_x != nil do o.gravity_x = over.gravity_x
	if over.gravity_y != nil do o.gravity_y = over.gravity_y
	if over.margin != nil do o.margin = over.margin
	if over.border != nil do o.border = over.border
	if over.padding != nil do o.padding = over.padding
	if over.min_size_content != nil do o.min_size_content = over.min_size_content
	if over.max_size_content != nil do o.max_size_content = over.max_size_content
	if over.background != nil do o.background = over.background
	if over.corners != nil do o.corners = over.corners
	if over.box_shadow != nil do o.box_shadow = over.box_shadow
	if over.style != nil do o.style = over.style
	if over.color_fill != nil do o.color_fill = over.color_fill
	if over.color_fill_hover != nil do o.color_fill_hover = over.color_fill_hover
	if over.color_fill_press != nil do o.color_fill_press = over.color_fill_press
	if over.color_text != nil do o.color_text = over.color_text
	if over.color_text_hover != nil do o.color_text_hover = over.color_text_hover
	if over.color_text_press != nil do o.color_text_press = over.color_text_press
	if over.color_border != nil do o.color_border = over.color_border
	if over.ninepatch_fill != nil do o.ninepatch_fill = over.ninepatch_fill
	if over.ninepatch_hover != nil do o.ninepatch_hover = over.ninepatch_hover
	if over.ninepatch_press != nil do o.ninepatch_press = over.ninepatch_press
	if over.font != nil do o.font = over.font
	if over.rotation != nil do o.rotation = over.rotation
	if over.theme != nil do o.theme = over.theme
	return
}

// Keeps only style, colors, font, rotation and theme and removes margin, border, padding, corners,
// background and ninepatches.
// Useful for widgets which are inside of another one and share its look.
@(require_results)
options_strip :: proc(o: Options) -> Options {
	return {
		margin = Rect{},
		border = Rect{},
		padding = Rect{},
		corners = Corner_Rect{},
		background = false,
		style = o.style,
		color_fill = o.color_fill,
		color_fill_hover = o.color_fill_hover,
		color_fill_press = o.color_fill_press,
		color_text = o.color_text,
		color_text_hover = o.color_text_hover,
		color_text_press = o.color_text_press,
		color_border = o.color_border,
		ninepatch_fill = &ninepatch_none,
		ninepatch_hover = &ninepatch_none,
		ninepatch_press = &ninepatch_none,
		font = o.font,
		rotation = o.rotation,
		theme = o.theme,
	}
}

// Adds margin, border and padding.
@(require_results)
options_pad_size :: proc(o: Options, size: Size) -> Size {
	padded := size_pad(size, o.padding.? or_else {})
	padded = size_pad(padded, o.border.? or_else {})
	return size_pad(padded, o.margin.? or_else {})
}

@(require_results)
options_theme :: proc(o: Options) -> ^Theme {
	return o.theme if o.theme != nil else &current_window().theme
}

@(require_results)
options_font :: proc(o: Options) -> Font {
	return o.font.? or_else options_theme(o).font_body
}

// Look of a widget which cannot be used now. Its text and border are closer to the fill.
@(private)
options_disabled :: proc(o: Options) -> Options {
	o := o
	fill := options_color(o, .Fill)
	text, border := options_color(o, .Text), options_color(o, .Border)
	o.color_text = color_average(text, fill)
	o.color_border = color_average(border, fill)
	return o
}

Color_Kind :: enum {
	Fill,
	Fill_Hover,
	Fill_Press,
	Text,
	Text_Hover,
	Text_Press,
	Border,
}

// Like options_paint, but returns the first color of a gradient.
@(require_results)
options_color :: proc(o: Options, kind: Color_Kind) -> Color {
	return paint_color(options_paint(o, kind))
}

// Color or gradient from options or a color from the theme. The result is never nil.
//
// Colors for hovering and pressing are derived from the basic color. A basic gradient is used without changes.
@(require_results)
options_paint :: proc(o: Options, kind: Color_Kind) -> Paint {
	theme := options_theme(o)
	paint, basic: Paint
	switch kind {
	case .Fill:
		paint = o.color_fill
	case .Fill_Hover:
		paint, basic = o.color_fill_hover, o.color_fill
	case .Fill_Press:
		paint, basic = o.color_fill_press, o.color_fill
	case .Text:
		paint = o.color_text
	case .Text_Hover:
		paint, basic = o.color_text_hover, o.color_text
	case .Text_Press:
		paint, basic = o.color_text_press, o.color_text
	case .Border:
		paint = o.color_border
	}
	if paint != nil do return paint
	if basic != nil {
		fill, is_color := basic.(Color)
		if is_color && kind == .Fill_Hover do return theme_derived_color(theme, fill, 1)
		if is_color && kind == .Fill_Press do return theme_derived_color(theme, fill, 2)
		return basic
	}
	return theme_color(theme, o.style.? or_else .Content, kind)
}

Ninepatch_Kind :: enum {
	Fill,
	Hover,
	Press,
}

// Ninepatch from options or from the theme. The result is never nil, but it can be ninepatch_none.
@(require_results)
options_ninepatch :: proc(o: Options, kind: Ninepatch_Kind) -> ^Ninepatch {
	style := &options_theme(o).styles[o.style.? or_else .Content]
	from_options, from_style: ^Ninepatch
	switch kind {
	case .Fill:
	case .Hover:
		from_options, from_style = o.ninepatch_hover, style.ninepatch_hover
	case .Press:
		from_options, from_style = o.ninepatch_press, style.ninepatch_press
	}
	for ninepatch in ([?]^Ninepatch{from_options, o.ninepatch_fill, from_style, style.ninepatch_fill}) {
		if ninepatch != nil do return ninepatch
	}
	return &ninepatch_none
}
