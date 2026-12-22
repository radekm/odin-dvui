package dvui

// Empty space. Set its size with min_size_content.
spacer :: proc(opts: Options = {}, loc := #caller_location) {
	wd := widget_init(options_override({name = "Spacer"}, opts), loc = loc)
	widget_register(&wd)
	widget_draw_background(&wd)
	widget_finish(&wd)
}

// Thin line which separates widgets. Expand it in one direction and use min_size_content to make it thicker.
separator :: proc(opts: Options = {}, loc := #caller_location) {
	defaults := Options {
		name             = "Separator",
		background       = true,
		color_fill       = options_theme(opts).border,
		min_size_content = Size{1, 1},
	}
	spacer(options_override(defaults, opts), loc)
}
