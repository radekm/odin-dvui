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
	// Images over the fill. Nil hover and press are the same as fill. Other styles do not inherit them from .Content.
	ninepatch_fill:               ^Ninepatch,
	ninepatch_hover:              ^Ninepatch,
	ninepatch_press:              ^Ninepatch,
}

// Default look of widgets. To change it, set the field theme in Window.
Theme :: struct {
	name:                                           string,
	dark:                                           bool, // Derived hover and press colors are lighter, not darker.
	fill, text, border:                             Color,
	focus:                                          Color, // Border of the widget with keyboard focus.
	text_select:                                    Maybe(Color), // Nil means the fill of the style Highlight.
	fill_hover, fill_press, text_hover, text_press: Maybe(Color), // See Style_Colors.
	styles:                                         [Style]Style_Colors,
	font_body, font_heading, font_title, font_mono: Font,
	corner:                                         Corner, // Must not have the style Theme.
}

// Light or dark theme according to settings of the operating system. A new window has it. The user can change
// the settings when the application is running.
@(require_results)
theme_system :: proc(w: ^Window) -> Theme {
	dark := w.backend.prefers_dark(w.backend.data).? or_else false
	return theme_adwaita_dark if dark else theme_adwaita_light
}

// Colors which the style does not have are the ones from the theme.
@(require_results)
theme_color :: proc(theme: ^Theme, style: Style, kind: Color_Kind) -> Color {
	sources := [?]Style_Colors {
		theme.styles[style],
		{
			fill = theme.fill,
			fill_hover = theme.fill_hover,
			fill_press = theme.fill_press,
			text = theme.text,
			text_hover = theme.text_hover,
			text_press = theme.text_press,
			border = theme.border,
		},
	}
	for colors in sources {
		color: Maybe(Color)
		switch kind {
		case .Fill:
			color = colors.fill
		case .Fill_Hover:
			color = colors.fill_hover
			if fill, ok := colors.fill.?; ok && color == nil do color = theme_derived_color(theme, fill, 1)
		case .Fill_Press:
			color = colors.fill_press
			if fill, ok := colors.fill.?; ok && color == nil do color = theme_derived_color(theme, fill, 2)
		case .Text:
			color = colors.text
		case .Text_Hover:
			color = colors.text_hover if colors.text_hover != nil else colors.text
		case .Text_Press:
			color = colors.text_press if colors.text_press != nil else colors.text
		case .Border:
			color = colors.border
		}
		if c, ok := color.?; ok do return c
	}
	unreachable()
}

// Fill of a widget which is under the mouse (1 step) or pressed (2 steps).
@(private)
theme_derived_color :: proc(theme: ^Theme, fill: Color, steps: f32) -> Color {
	return color_lighten(fill, steps * (10 if theme.dark else -10))
}

// Color behind selected text. It is translucent.
@(require_results)
theme_selection_color :: proc(theme: ^Theme) -> Color {
	return color_opacity(theme.text_select.? or_else theme_color(theme, .Highlight, .Fill), 0.75)
}

// Useful for letting the user choose.
builtin_themes := [?]^Theme {
	&theme_adwaita_light,
	&theme_adwaita_dark,
	&theme_dracula,
	&theme_gruvbox,
	&theme_jungle,
	&theme_tech_classic,
	&theme_tech_retro,
	&theme_tech_800,
	&theme_windows_98,
}

@(private = "file")
FONT_BODY :: Font {
	family             = FONT_FAMILY_DEFAULT,
	size               = FONT_SIZE_DEFAULT,
	line_height_factor = 1.2,
}

@(private = "file")
FONT_HEADING :: Font {
	family             = FONT_FAMILY_DEFAULT,
	size               = FONT_SIZE_DEFAULT,
	weight             = .Bold,
	line_height_factor = 1.2,
}

@(private = "file")
FONT_TITLE :: Font {
	family             = FONT_FAMILY_DEFAULT,
	size               = FONT_SIZE_DEFAULT + 2,
	line_height_factor = 1.2,
}

@(private = "file")
FONT_MONO :: Font {
	family             = FONT_FAMILY_MONO,
	size               = FONT_SIZE_DEFAULT,
	line_height_factor = 1.2,
}

theme_adwaita_light := Theme {
	name = "Adwaita Light",
	fill = WHITE,
	text = BLACK,
	border = {0x99, 0x99, 0x99, 0xff},
	focus = {0x35, 0x84, 0xe4, 0xff},
	text_select = Color{0x91, 0xbc, 0xf0, 0xff},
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
	font_body = FONT_BODY,
	font_heading = FONT_HEADING,
	font_title = FONT_TITLE,
	font_mono = FONT_MONO,
	corner = {.Round, 5, 5},
}

theme_adwaita_dark := Theme {
	name = "Adwaita Dark",
	dark = true,
	fill = {0x1e, 0x1e, 0x1e, 0xff},
	text = WHITE,
	border = {0x78, 0x78, 0x78, 0xff},
	focus = {0x35, 0x84, 0xe4, 0xff},
	text_select = Color{0x32, 0x60, 0x98, 0xff},
	fill_hover = Color{0x4c, 0x4c, 0x4c, 0xff},
	fill_press = Color{0x61, 0x61, 0x61, 0xff},
	styles = #partial {
		.Window = {fill = Color{0x2b, 0x2b, 0x2b, 0xff}},
		.Control = {
			fill = Color{0x40, 0x40, 0x40, 0xff},
			fill_hover = Color{0x4c, 0x4c, 0x4c, 0xff},
			fill_press = Color{0x61, 0x61, 0x61, 0xff},
		},
		.Highlight = {
			fill = Color{0x35, 0x84, 0xe4, 0xff},
			fill_hover = Color{0x63, 0x9b, 0xf4, 0xff},
			fill_press = Color{0x73, 0xa3, 0xf5, 0xff},
			text = WHITE,
			border = Color{0x8c, 0xb1, 0xf7, 0xff},
		},
		.Err = {
			fill = Color{0xc0, 0x1c, 0x28, 0xff},
			fill_hover = Color{0xfa, 0x44, 0x49, 0xff},
			fill_press = Color{0xfa, 0x6e, 0x71, 0xff},
			text = WHITE,
			border = Color{0xfb, 0x82, 0x84, 0xff},
		},
	},
	font_body = FONT_BODY,
	font_heading = FONT_HEADING,
	font_title = FONT_TITLE,
	font_mono = FONT_MONO,
	corner = {.Round, 5, 5},
}

theme_dracula := Theme {
	name = "Dracula",
	dark = true,
	fill = {0x28, 0x2a, 0x36, 0xff},
	text = {0xf8, 0xf8, 0xf2, 0xff},
	border = {0x62, 0x72, 0xa4, 0xff},
	focus = {0xff, 0x79, 0xc6, 0xff},
	styles = #partial {
		.Window = {fill = Color{0x28, 0x2a, 0x36, 0xff}},
		.Control = {
			fill = Color{0x44, 0x47, 0x5a, 0xff},
			fill_hover = Color{0x62, 0x72, 0xa4, 0xff},
			fill_press = Color{0xff, 0x79, 0xc6, 0xff},
			text_press = Color{0x21, 0x22, 0x2c, 0xff},
		},
		.Highlight = {
			fill = Color{0x93, 0x51, 0x7e, 0xff},
			text = Color{0xfb, 0xb8, 0xdc, 0xff},
		},
		.Err = {
			fill = Color{0x93, 0x15, 0x1b, 0xff},
			text = Color{0xfb, 0x7c, 0x79, 0xff},
			border = Color{0xb0, 0x39, 0x52, 0xff},
		},
	},
	font_body = FONT_BODY,
	font_heading = FONT_HEADING,
	font_title = FONT_TITLE,
	font_mono = FONT_MONO,
	corner = {.Round, 5, 5},
}

theme_gruvbox := Theme {
	name = "Gruvbox",
	dark = true,
	fill = {0x7c, 0x6f, 0x64, 0xff},
	text = {0xeb, 0xdb, 0xb2, 0xff},
	border = {0x83, 0xa5, 0x98, 0xff},
	focus = {0xfe, 0x80, 0x19, 0xff},
	fill_press = Color{0xfe, 0x80, 0x19, 0xff},
	styles = #partial {
		.Window = {fill = Color{0x66, 0x5c, 0x54, 0xff}},
		.Control = {
			fill = Color{0x7c, 0x6f, 0x64, 0xff},
			fill_hover = Color{0x83, 0xa5, 0x98, 0xff},
			fill_press = Color{0xfe, 0x80, 0x19, 0xff},
			text_press = Color{0x1d, 0x20, 0x21, 0xff},
		},
		.Highlight = {
			fill = Color{0xbd, 0x77, 0x3e, 0xff},
			fill_press = Color{0xfe, 0x80, 0x19, 0xff},
			text = Color{0xf4, 0xad, 0x65, 0xff},
			text_press = Color{0x1d, 0x20, 0x21, 0xff},
		},
		.Err = {
			fill = Color{0xbd, 0x37, 0x32, 0xff},
			fill_press = Color{0xfe, 0x40, 0x0c, 0xff},
			text = Color{0xf5, 0x6d, 0x59, 0xff},
			border = Color{0xc1, 0x52, 0x4c, 0xff},
		},
	},
	font_body = FONT_BODY,
	font_heading = FONT_HEADING,
	font_title = FONT_TITLE,
	font_mono = FONT_MONO,
	corner = {.Round, 5, 5},
}

theme_jungle := Theme {
	name = "Jungle",
	dark = true,
	fill = {0x2c, 0x33, 0x32, 0xff},
	text = {0x82, 0xa2, 0x9f, 0xff},
	border = {0x60, 0x82, 0x7d, 0xff},
	focus = {0x63, 0x84, 0x65, 0xff},
	styles = #partial {
		.Window = {fill = Color{0x2b, 0x3a, 0x3a, 0xff}},
		.Control = {
			fill = Color{0x2c, 0x33, 0x34, 0xff},
			fill_hover = Color{0x33, 0x4e, 0x57, 0xff},
			fill_press = Color{0x3b, 0x63, 0x57, 0xff},
			text_press = Color{0x97, 0xaf, 0x81, 0xff},
		},
		.Highlight = {
			fill = Color{0x47, 0x5b, 0x4b, 0xff},
			fill_hover = Color{0x4b, 0x69, 0x5e, 0xff},
			fill_press = Color{0x4f, 0x73, 0x5e, 0xff},
			text = Color{0x72, 0x93, 0x82, 0xff},
			text_press = Color{0x7d, 0x99, 0x73, 0xff},
		},
		.Err = {
			fill = Color{0x95, 0x19, 0x19, 0xff},
			text = Color{0xc0, 0x51, 0x4f, 0xff},
			border = Color{0xaf, 0x41, 0x3e, 0xff},
		},
	},
	font_body = FONT_BODY,
	font_heading = FONT_HEADING,
	font_title = FONT_TITLE,
	font_mono = FONT_MONO,
	corner = {.Round, 5, 5},
}

theme_tech_classic := Theme {
	name = "Tech Classic",
	dark = true,
	fill = BLACK,
	text = {0x7b, 0xda, 0xfc, 0xff},
	border = {0x7b, 0xda, 0xfc, 0xff},
	focus = WHITE,
	styles = #partial {
		.Window = {fill = Color{0x0f, 0x1b, 0x1f, 0xff}},
		.Control = {
			fill = Color{0x1e, 0x36, 0x3f, 0xff},
			fill_hover = Color{0x3d, 0x6d, 0x7e, 0xff},
			fill_press = Color{0x5c, 0xa4, 0xbd, 0xff},
			text = Color{0x7b, 0xda, 0xfc, 0xff},
			text_press = WHITE,
			border = Color{0x7b, 0xda, 0xfc, 0xff},
		},
		.Highlight = {
			fill = Color{0xbf, 0x83, 0x00, 0xff},
			fill_hover = Color{0xff, 0xae, 0x00, 0xff},
			fill_press = Color{0xff, 0xc3, 0x3f, 0xff},
			text = Color{0xff, 0xeb, 0xbf, 0xff},
			text_press = WHITE,
		},
		.Err = {
			fill = Color{0x59, 0x1b, 0x15, 0xff},
			fill_hover = Color{0x7f, 0x27, 0x1e, 0xff},
			fill_press = Color{0xbf, 0x3b, 0x2d, 0xff},
			text = Color{0xff, 0x4f, 0x3d, 0xff},
			text_press = WHITE,
			border = Color{0xff, 0x4f, 0x3d, 0xff},
		},
	},
	font_body = FONT_BODY,
	font_heading = FONT_HEADING,
	font_title = FONT_TITLE,
	font_mono = FONT_MONO,
	corner = {.Chamfer, 10, 10},
}

theme_tech_retro := Theme {
	name = "Tech Retro",
	dark = true,
	fill = BLACK,
	text = {0x24, 0xd8, 0x15, 0xff},
	border = {0x24, 0xd8, 0x15, 0xff},
	focus = WHITE,
	styles = #partial {
		.Window = {fill = Color{0x04, 0x1b, 0x02, 0xff}},
		.Control = {
			fill = Color{0x09, 0x36, 0x05, 0xff},
			fill_hover = Color{0x12, 0x6c, 0x0a, 0xff},
			fill_press = Color{0x1b, 0xa2, 0x0f, 0xff},
			text = Color{0x24, 0xd8, 0x15, 0xff},
			text_press = WHITE,
			border = Color{0x24, 0xd8, 0x15, 0xff},
		},
		.Highlight = {
			fill = Color{0x65, 0x0f, 0xa2, 0xff},
			fill_hover = Color{0x87, 0x15, 0xd8, 0xff},
			fill_press = Color{0xa5, 0x4f, 0xe2, 0xff},
			text = Color{0xe1, 0xc5, 0xf6, 0xff},
			text_press = WHITE,
		},
		.Err = {
			fill = Color{0x59, 0x1b, 0x15, 0xff},
			fill_hover = Color{0x7f, 0x27, 0x1e, 0xff},
			fill_press = Color{0xbf, 0x3b, 0x2d, 0xff},
			text = Color{0xff, 0x4f, 0x3d, 0xff},
			text_press = WHITE,
			border = Color{0xff, 0x4f, 0x3d, 0xff},
		},
	},
	font_body = FONT_BODY,
	font_heading = FONT_HEADING,
	font_title = FONT_TITLE,
	font_mono = FONT_MONO,
	corner = CORNER_SQUARE,
}

theme_tech_800 := Theme {
	name = "Tech 800",
	dark = true,
	fill = BLACK,
	text = WHITE,
	border = {0xff, 0x4f, 0x3d, 0xff},
	focus = WHITE,
	styles = #partial {
		.Window = {fill = Color{0x26, 0x0b, 0x09, 0xff}},
		.Control = {
			fill = Color{0x59, 0x1b, 0x15, 0xff},
			fill_hover = Color{0x7f, 0x27, 0x1e, 0xff},
			fill_press = Color{0xbf, 0x3b, 0x2d, 0xff},
			text = WHITE,
			text_press = WHITE,
			border = Color{0xff, 0x4f, 0x3d, 0xff},
		},
		.Highlight = {
			fill = Color{0x5c, 0xa4, 0xbd, 0xff},
			fill_hover = Color{0x7b, 0xda, 0xfc, 0xff},
			fill_press = Color{0x9c, 0xe4, 0xfd, 0xff},
			text = WHITE,
			text_press = WHITE,
		},
		.Err = {
			fill = Color{0x55, 0x00, 0x58, 0xff},
			fill_hover = Color{0x7a, 0x01, 0x7e, 0xff},
			fill_press = Color{0xb7, 0x01, 0xbd, 0xff},
			text = Color{0xf4, 0x02, 0xfc, 0xff},
			text_press = WHITE,
			border = Color{0xf4, 0x02, 0xfc, 0xff},
		},
	},
	font_body = FONT_BODY,
	font_heading = FONT_HEADING,
	font_title = FONT_TITLE,
	font_mono = FONT_MONO,
	corner = {.Angular, 16, 8},
}

@(private = "file")
raised := Ninepatch {
	source        = #load("images/raised.png", []byte),
	edge          = {2, 2, 2, 2},
	interpolation = .Nearest,
}

@(private = "file")
sunken := Ninepatch {
	source        = #load("images/sunken.png", []byte),
	edge          = {2, 2, 2, 2},
	interpolation = .Nearest,
}

theme_windows_98 := Theme {
	name = "Windows 98",
	fill = SILVER,
	text = {0x22, 0x22, 0x22, 0xff},
	border = WHITE,
	focus = {0x10, 0x84, 0xd0, 0xff},
	text_select = Color{0x10, 0x84, 0xd0, 0xff},
	styles = #partial {
		.Window = {
			fill = WHITE,
			fill_hover = WHITE,
			fill_press = WHITE,
			ninepatch_fill = &raised,
			ninepatch_press = &sunken,
		},
		.Control = {
			fill = SILVER,
			fill_hover = SILVER,
			fill_press = SILVER,
			ninepatch_fill = &raised,
			ninepatch_press = &sunken,
		},
		.Highlight = {fill = NAVY, fill_hover = NAVY, fill_press = NAVY, text = WHITE},
	},
	font_body = FONT_BODY,
	font_heading = FONT_HEADING,
	font_title = FONT_TITLE,
	font_mono = FONT_MONO,
	corner = CORNER_SQUARE,
}
