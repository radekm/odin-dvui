package dvui

import "base:runtime"
import "core:log"
import "core:strings"
import "core:sync"

File_Dialog_Kind :: enum {
	Open, // Existing files.
	Save, // One file, which may not exist yet. The operating system asks before replacing an existing one.
	Folder,
}

// Operating systems ignore settings which they do not support.
File_Dialog_Init :: struct {
	title:    string,
	// Where the user starts. A folder must end with a slash. In a dialog for saving it can also be the suggested file,
	// for example "/home/me/image.png" or only "image.png".
	path:     string,
	filters:  []File_Filter, // The user chooses one of them and sees only files which match it. Ignored for folders.
	multiple: bool, // The user can choose more files or folders. Ignored for saving.
}

File_Filter :: struct {
	name:       string, // For example "Images".
	// Separated by semicolons and without the first dot, for example "png;jpg". Only letters without diacritics,
	// digits, '-', '_' and '.' are allowed. "*" means all files.
	extensions: string,
}

// File dialog shown by a backend. It can exist longer than the window.
File_Dialog_Request :: struct {
	backend:   Backend,
	used:      bool, // In this frame.
	reported:  bool, // The error about the same ID was logged.

	// The following fields are guarded by g_file_dialog_mutex.
	abandoned: bool, // Nobody waits for the result.
	finished:  bool,
	paths:     []string,
	error:     string,
}

// It is not in the request, because the thread which unlocks it could use memory freed by the other one.
@(private = "file")
g_file_dialog_mutex: sync.Mutex

// Shows a dialog of the operating system for choosing files or folders. Call it in each frame. The dialog appears when
// open changes to true. After the user closes it, open changes to false and the response is returned:
//
//     if dvui.button("Open") do opening = true
//     filters := []dvui.File_Filter{{"Images", "png;jpg"}, {"All files", "*"}}
//     paths, response := dvui.file_dialog(&opening, .Open, {filters = filters})
//     if response == .Ok do load(paths[0])
//
// - There is always at least one path when the response is Ok. Paths are valid until the end of the frame.
// - Widgets do not get any input while the dialog is shown.
// - The application cannot close the dialog. When it stops calling file_dialog or changes open to false, the choice of
//   the user is ignored and widgets get input again.
// - When the dialog cannot be shown, the reason is logged, the user sees an error and the response is Cancel.
// - The window must run in the main thread.
@(require_results)
file_dialog :: proc(
	open: ^bool,
	kind: File_Dialog_Kind,
	init: File_Dialog_Init = {},
	id_extra := 0,
	loc := #caller_location,
) -> (
	paths: []string,
	response: Dialog_Response,
) {
	if !open^ do return
	w := current_window(loc)
	id := id_get(id_extra, loc)
	r := w.file_dialogs[id]
	if r == nil {
		r = new(File_Dialog_Request, runtime.heap_allocator())
		r.backend = w.backend
		w.file_dialogs[id] = r
		w.backend.file_dialog_show(w.backend.data, kind, init, r)
	} else if r.used {
		if !r.reported do log.error("More file dialogs have the same ID, set id_extra", location = loc)
		r.reported = true
		return
	}
	r.used = true

	if sync.guard(&g_file_dialog_mutex) do if !r.finished do return
	open^ = false
	refresh()
	response = .Ok if len(r.paths) > 0 else .Cancel
	paths = make([]string, len(r.paths), frame_allocator())
	for path, i in r.paths do paths[i] = strings.clone(path, frame_allocator())
	if r.error != "" {
		log.errorf("Cannot show a file dialog: %v", r.error, location = loc)
		dialog_add("Error", "The file dialog cannot be shown.", loc = loc)
	}
	delete_key(&w.file_dialogs, id)
	file_dialog_free(r)
	return
}

// Called by backends exactly once for each request. It can be called from any thread and also before
// Backend.file_dialog_show returns. No paths mean that the user canceled the dialog. Everything is copied.
file_dialog_finish :: proc(r: ^File_Dialog_Request, paths: []string, error := "") {
	allocator := runtime.heap_allocator()
	sync.guard(&g_file_dialog_mutex)
	r.paths = make([]string, len(paths), allocator)
	for path, i in paths do r.paths[i] = strings.clone(path, allocator)
	r.error = strings.clone(error, allocator)
	r.finished = true
	// The window cannot be destroyed during the call, because it needs the mutex too.
	if r.abandoned do file_dialog_free(r)
	else do r.backend.wake(r.backend.data)
}

// Whether the window ignores input. Only a widget which has captured a pointer gets its events until the release, so it
// does not stay pressed.
@(private)
file_dialog_is_shown :: proc(w: ^Window) -> bool {
	return len(w.file_dialogs) > 0
}

// Abandons dialogs which were not used in the previous frame.
@(private)
file_dialogs_reset :: proc(w: ^Window) {
	for id, r in w.file_dialogs {
		if r.used {
			r.used = false
			continue
		}
		delete_key(&w.file_dialogs, id)
		file_dialog_abandon(r)
	}
}

@(private)
file_dialog_abandon :: proc(r: ^File_Dialog_Request) {
	sync.guard(&g_file_dialog_mutex)
	r.abandoned = true
	if r.finished do file_dialog_free(r)
}

@(private = "file")
file_dialog_free :: proc(r: ^File_Dialog_Request) {
	allocator := runtime.heap_allocator()
	for path in r.paths do delete(path, allocator)
	delete(r.paths, allocator)
	delete(r.error, allocator)
	free(r, allocator)
}
