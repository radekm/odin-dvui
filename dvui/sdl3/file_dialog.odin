package dvui_sdl3

import dvui ".."
import "base:runtime"
import "core:c"
import "core:mem/virtual"
import "core:strings"
import "core:sync"
import sdl "vendor:sdl3"

// How many dialogs are shown. Changed atomically.
@(private)
g_file_dialogs: int

@(private)
file_dialog_show :: proc(
	data: rawptr,
	kind: dvui.File_Dialog_Kind,
	init: dvui.File_Dialog_Init,
	request: ^dvui.File_Dialog_Request,
) {
	// SDL uses filters until the user closes the dialog.
	Shown :: struct {
		arena:   virtual.Arena,
		request: ^dvui.File_Dialog_Request,
	}
	shown, error := virtual.arena_growing_bootstrap_new(Shown, "arena")
	if error != nil {
		dvui.file_dialog_finish(request, nil, "Out of memory")
		return
	}
	shown.request = request
	allocator := virtual.arena_allocator(&shown.arena)

	props := sdl.CreateProperties()
	defer sdl.DestroyProperties(props)
	check(sdl.SetPointerProperty(props, sdl.PROP_FILE_DIALOG_WINDOW_POINTER, (^Backend)(data).window))
	check(sdl.SetBooleanProperty(props, sdl.PROP_FILE_DIALOG_MANY_BOOLEAN, init.multiple && kind != .Save))
	if len(init.filters) > 0 && kind != .Folder {
		filters := make([]sdl.DialogFileFilter, len(init.filters), allocator)
		for filter, i in init.filters {
			filters[i] = {
				name    = strings.clone_to_cstring(filter.name, allocator),
				pattern = strings.clone_to_cstring(filter.extensions, allocator),
			}
		}
		check(sdl.SetPointerProperty(props, sdl.PROP_FILE_DIALOG_FILTERS_POINTER, raw_data(filters)))
		check(sdl.SetNumberProperty(props, sdl.PROP_FILE_DIALOG_NFILTERS_NUMBER, i64(len(filters))))
	}
	// The text of the button cannot be changed, because Zenity 4 ends with an error then.
	if init.title != "" {
		title := strings.clone_to_cstring(init.title, allocator)
		check(sdl.SetStringProperty(props, sdl.PROP_FILE_DIALOG_TITLE_STRING, title))
	}
	if init.path != "" {
		path := strings.clone_to_cstring(init.path, allocator)
		check(sdl.SetStringProperty(props, sdl.PROP_FILE_DIALOG_LOCATION_STRING, path))
	}

	// It can be called from another thread.
	finished :: proc "c" (user_data: rawptr, files: [^]cstring, _: c.int) {
		context = runtime.default_context()
		shown := (^Shown)(user_data)
		sync.atomic_sub(&g_file_dialogs, 1)
		if files == nil {
			error := string(sdl.GetError())
			dvui.file_dialog_finish(shown.request, nil, error if error != "" else "Unknown error")
		} else {
			paths := make([dynamic]string, virtual.arena_allocator(&shown.arena))
			for i := 0; files[i] != nil; i += 1 {
				// SDL returns one empty path when the user cancels a dialog shown by Zenity.
				if files[i] != "" do append(&paths, string(files[i]))
			}
			dvui.file_dialog_finish(shown.request, paths[:])
		}
		// The arena is stored in its own memory.
		arena := shown.arena
		virtual.arena_destroy(&arena)
	}
	types := [dvui.File_Dialog_Kind]sdl.FileDialogType {
		.Open   = .OPENFILE,
		.Save   = .SAVEFILE,
		.Folder = .OPENFOLDER,
	}
	sync.atomic_add(&g_file_dialogs, 1)
	(^Backend)(data).file_dialog = true
	sdl.ShowFileDialogWithProperties(types[kind], finished, shown, props)
}
