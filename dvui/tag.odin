package dvui

import "core:log"
import "core:strings"

// Widget which can be found by the field tag from its Options.
Tag :: struct {
	id:      Id,
	rect:    Rect_Physical, // Includes margin.
	visible: bool, // At least a part of the widget is inside of the clipping rect.
	used:    bool, // In this frame.
}

// Finds a widget by its tag. Widgets which are not created yet in this frame are found as they were in the previous
// one.
@(require_results)
tag_get :: proc(name: string) -> (tag: Tag, ok: bool) #optional_ok {
	tag, ok = current_window().tags[name]
	return
}

@(private)
tag_set :: proc(wd: ^Widget_Data) {
	tags := &current_window().tags
	name := wd.options.tag
	tag := Tag{wd.id, wd.rect_scale.r, widget_visible(wd), true}
	if old := &tags[name]; old == nil {
		tags[strings.clone(name, tags.allocator)] = tag
	} else {
		if old.used do log.errorf("More widgets have the tag %q", name, location = wd.loc)
		old^ = tag
	}
}

// Forgets widgets which were not shown in the previous frame.
@(private)
tags_reset :: proc(tags: ^map[string]Tag) {
	for name, &tag in tags {
		if !tag.used {
			delete_key(tags, name)
			delete(name, tags.allocator)
			continue
		}
		tag.used = false
	}
}
