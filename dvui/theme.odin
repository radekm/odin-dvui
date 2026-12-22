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

// Nil means the color from Theme.
Style_Colors :: struct {
	fill, text, border: Maybe(Color),
}

// Default look of widgets. To change it, set the field theme in Window.
Theme :: struct {
	fill, text, border:                             Color,
	styles:                                         [Style]Style_Colors,
	font_body, font_heading, font_title, font_mono: Font,
	corner:                                         Corner, // Must not have the style Theme.
}

theme_adwaita_light := Theme {
	fill = WHITE,
	text = BLACK,
	border = {0x99, 0x99, 0x99, 0xff},
	styles = #partial {
		.Window = {fill = Color{0xf0, 0xf0, 0xf0, 0xff}},
		.Control = {fill = Color{0xe0, 0xe0, 0xe0, 0xff}},
		.Highlight = {fill = Color{0x35, 0x84, 0xe4, 0xff}, text = WHITE, border = Color{0x1c, 0x4e, 0x8a, 0xff}},
		.Err = {fill = Color{0xe0, 0x1b, 0x24, 0xff}, text = WHITE, border = Color{0x87, 0x0b, 0x11, 0xff}},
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
