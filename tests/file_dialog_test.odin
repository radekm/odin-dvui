package tests

import "../dvui"
import dvui_testing "../dvui/testing"
import "core:sync"
import "core:testing"
import "core:thread"
import "core:time"

@(private = "file")
File_Dialog_Test :: struct {
	using wt:     Widget_Test,
	open:         [2]bool,
	same_id:      bool,
	first_path:   [2]string, // From the last frame with a response.
	path_count:   [2]int,
	last:         [2]dvui.Dialog_Response,
	answer_count: int,
}

@(private = "file", deferred_in = file_dialog_test_end)
file_dialog_test_begin :: proc(ft: ^File_Dialog_Test, t: ^testing.T) {
	widget_test_init(ft, t)
}

@(private = "file")
file_dialog_test_end :: proc(ft: ^File_Dialog_Test, t: ^testing.T) {
	widget_test_end(ft, t, 1)
	for path in ft.first_path do delete(path)
}

@(private = "file")
file_dialog_frame :: proc(wt: ^Widget_Test) {
	ft := container_of(wt, File_Dialog_Test, "wt")
	if ft.hidden do return
	for &open, i in ft.open {
		paths, response := dvui.file_dialog(&open, .Open, {title = "Title"}, id_extra = 0 if ft.same_id else i)
		if response == .None do continue
		testing.expect(ft.t, !open)
		ft.answer_count += 1
		ft.last[i] = response
		ft.path_count[i] = len(paths)
		delete(ft.first_path[i])
		ft.first_path[i] = ""
		if len(paths) > 0 {
			bytes := make([]u8, len(paths[0]))
			copy(bytes, paths[0])
			ft.first_path[i] = string(bytes)
		}
	}
}

@(private = "file")
answer :: proc(ft: ^File_Dialog_Test, index: int, paths: []string, error := "") {
	request := ft.backend.file_dialogs[index].request
	ordered_remove(&ft.backend.file_dialogs, index)
	dvui.file_dialog_finish(request, paths, error)
}

@(test)
test_file_dialog_responses :: proc(t: ^testing.T) {
	ft: File_Dialog_Test
	file_dialog_test_begin(&ft, t)
	settle(&ft, file_dialog_frame)
	testing.expect_value(t, len(ft.backend.file_dialogs), 0)

	ft.open = {true, true}
	// Waiting for the user does not need frames.
	settle(&ft, file_dialog_frame)
	settle(&ft, file_dialog_frame)
	if !testing.expect_value(t, len(ft.backend.file_dialogs), 2) do return
	testing.expect_value(t, ft.open, [2]bool{true, true})

	answer(&ft, 1, {"/a/kůň.png", "/b"})
	testing.expect_value(t, ft.backend.wake_count, 1)
	testing.expect(t, run_frame(&ft, file_dialog_frame), "Changed open needs another frame")
	testing.expect_value(t, ft.open, [2]bool{true, false})
	testing.expect_value(t, ft.last, [2]dvui.Dialog_Response{.None, .Ok})
	testing.expect_value(t, ft.first_path[1], "/a/kůň.png")
	testing.expect_value(t, ft.path_count[1], 2)

	answer(&ft, 0, {})
	settle(&ft, file_dialog_frame)
	testing.expect_value(t, ft.last, [2]dvui.Dialog_Response{.Cancel, .Ok})
	testing.expect_value(t, ft.answer_count, 2)

	// It can be shown again.
	ft.open[0] = true
	settle(&ft, file_dialog_frame)
	testing.expect_value(t, len(ft.backend.file_dialogs), 1)
	testing.expect_value(t, ft.answer_count, 2)
}

@(test)
test_file_dialog_abandoned :: proc(t: ^testing.T) {
	ft: File_Dialog_Test
	file_dialog_test_begin(&ft, t)

	// Closed by the application and then shown again. The first dialog must not answer for the second one.
	ft.open[0] = true
	settle(&ft, file_dialog_frame)
	ft.open[0] = false
	run_frame(&ft, file_dialog_frame)
	run_frame(&ft, file_dialog_frame)
	ft.open[0] = true
	settle(&ft, file_dialog_frame)
	if !testing.expect_value(t, len(ft.backend.file_dialogs), 2) do return
	answer(&ft, 0, {"/old"})
	testing.expect_value(t, ft.backend.wake_count, 0)
	settle(&ft, file_dialog_frame)
	testing.expect_value(t, ft.answer_count, 0)
	answer(&ft, 0, {"/new"})
	settle(&ft, file_dialog_frame)
	testing.expect_value(t, ft.first_path[0], "/new")

	// The result comes at the same time as the code stops being called.
	ft.open[0] = true
	settle(&ft, file_dialog_frame)
	answer(&ft, 0, {"/lost"})
	ft.hidden = true
	run_frame(&ft, file_dialog_frame)
	run_frame(&ft, file_dialog_frame)
	testing.expect_value(t, len(ft.window.file_dialogs), 0)
	testing.expect_value(t, ft.answer_count, 1)

	// The window is destroyed before one result and after the other one.
	ft.hidden = false
	ft.open = {true, true}
	settle(&ft, file_dialog_frame)
	testing.expect_value(t, len(ft.backend.file_dialogs), 2)
	answer(&ft, 0, {"/lost"})
}

@(test)
test_file_dialog_errors :: proc(t: ^testing.T) {
	ft: File_Dialog_Test
	file_dialog_test_begin(&ft, t)
	errors: int
	context.logger = count_errors(&errors)

	ft.open[0] = true
	settle(&ft, file_dialog_frame)
	answer(&ft, 0, {}, "No dialogs here")
	settle(&ft, file_dialog_frame)
	testing.expect_value(t, ft.last[0], dvui.Dialog_Response.Cancel)
	testing.expect_value(t, errors, 1)
	testing.expect_value(t, len(ft.window.subwindows), 2)
	dvui.window_add_key(&ft.window, .Escape, .Down)
	settle(&ft, file_dialog_frame)
	testing.expect_value(t, len(ft.window.subwindows), 1)

	// Forgotten id_extra. Dialogs are shown one after another and their results do not mix.
	ft.same_id = true
	ft.open = {true, true}
	settle(&ft, file_dialog_frame)
	settle(&ft, file_dialog_frame)
	testing.expect_value(t, errors, 2)
	if !testing.expect_value(t, len(ft.backend.file_dialogs), 1) do return
	answer(&ft, 0, {"/a"})
	settle(&ft, file_dialog_frame)
	testing.expect_value(t, ft.open, [2]bool{false, true})
	testing.expect_value(t, ft.first_path[0], "/a")
	if !testing.expect_value(t, len(ft.backend.file_dialogs), 1) do return
	answer(&ft, 0, {"/b"})
	settle(&ft, file_dialog_frame)
	testing.expect_value(t, ft.first_path[1], "/b")
}

// Results come from other threads while the application shows and abandons dialogs.
@(test)
test_file_dialog_threads :: proc(t: ^testing.T) {
	Shared :: struct {
		mutex:    sync.Mutex,
		requests: [dynamic]dvui_testing.File_Dialog,
		stop:     bool,
	}
	finish :: proc(data: rawptr) {
		shared := (^Shared)(data)
		for {
			request: ^dvui.File_Dialog_Request
			stop: bool
			if sync.guard(&shared.mutex) {
				stop = shared.stop
				if len(shared.requests) > 0 do request = pop(&shared.requests).request
			}
			if request != nil do dvui.file_dialog_finish(request, {"/a", "/b"})
			else if stop do break
			else do time.sleep(10 * time.Microsecond)
		}
	}
	shared: Shared
	defer delete(shared.requests)
	ft: File_Dialog_Test
	file_dialog_test_begin(&ft, t)
	threads: [4]^thread.Thread
	for &th in threads do th = thread.create_and_start_with_data(&shared, finish)
	for i in 0 ..< 2000 {
		ft.open[0] = i % 7 != 0
		ft.open[1] = true
		run_frame(&ft, file_dialog_frame)
		sync.guard(&shared.mutex)
		append(&shared.requests, ..ft.backend.file_dialogs[:])
		clear(&ft.backend.file_dialogs)
	}
	if sync.guard(&shared.mutex) do shared.stop = true
	for th in threads do thread.destroy(th)
	testing.expect(t, ft.answer_count > 0)
	testing.expect_value(t, ft.path_count[1], 2)
}
