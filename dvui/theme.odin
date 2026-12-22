package dvui

// Selects colors from the theme.
Style :: enum {
	Content,
	Window, // Boxes which contain controls.
	Control, // For example buttons.
	Highlight, // For example selected items.
	Err, // Dangerous actions.
	App_1, // The remaining styles are not used by widgets.
	App_2,
	App_3,
}

// Nil means the color from Theme. When fill is set, nil fill_hover and fill_press are derived from it.
// In the same way nil text_hover and text_press are the same as text.
Style_Colors :: struct {
	fill, fill_hover, fill_press: Maybe(Color),
	text, text_hover, text_press: Maybe(Color),
	border:                       Maybe(Color),
}

// Default look of widgets. To change it, set the field theme in Window.
Theme :: struct {
	dark:                                           bool, // Derived hover and press colors are lighter, not darker.
	fill, text, border:                             Color,
	focus:                                          Color, // Border of the widget with keyboard focus.
	fill_hover, fill_press, text_hover, text_press: Maybe(Color), // See Style_Colors.
	styles:                                         [Style]Style_Colors,
	font_body, font_heading, font_title, font_mono: Font,
	corner:                                         Corner, // Must not have the style Theme.
}

theme_adwaita_light := Theme {
	fill = WHITE,
	text = BLACK,
	border = {0x99, 0x99, 0x99, 0xff},
	focus = {0x35, 0x84, 0xe4, 0xff},
	fill_hover = Color{0xcc, 0xcc, 0xcc, 0xff},
	fill_press = Color{0xb1, 0xb1, 0xb1, 0xff},
	styles = #partial {
		.Window = {fill = Color{0xf0, 0xf0, 0xf0, 0xff}},
		.Control = {
			fill = Color{0xe0, 0xe0, 0xe0, 0xff},
			fill_hover = Color{0xcc, 0xcc, 0xcc, 0xff},
			fill_press = Color{0xb1, 0xb1, 0xb1, 0xff},
		},
		.Highlight = {
			fill = Color{0x35, 0x84, 0xe4, 0xff},
			fill_hover = Color{0x28, 0x68, 0xb6, 0xff},
			fill_press = Color{0x22, 0x5c, 0xa2, 0xff},
			text = WHITE,
			border = Color{0x1c, 0x4e, 0x8a, 0xff},
		},
		.Err = {
			fill = Color{0xe0, 0x1b, 0x24, 0xff},
			fill_hover = Color{0xb3, 0x13, 0x1a, 0xff},
			fill_press = Color{0x9d, 0x0f, 0x15, 0xff},
			text = WHITE,
			border = Color{0x87, 0x0b, 0x11, 0xff},
		},
	},
	font_body = {family = FONT_FAMILY_DEFAULT, size = FONT_SIZE_DEFAULT, line_height_factor = 1.2},
	font_heading = {
		family = FONT_FAMILY_DEFAULT,
		size = FONT_SIZE_DEFAULT,
		weight = .Bold,
		line_height_factor = 1.2,
	},
	font_title = {family = FONT_FAMILY_DEFAULT, size = FONT_SIZE_DEFAULT + 2, line_height_factor = 1.2},
	font_mono = {family = FONT_FAMILY_MONO, size = FONT_SIZE_DEFAULT, line_height_factor = 1.2},
	corner = {.Round, 5, 5},
}
