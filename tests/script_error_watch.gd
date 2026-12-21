extends RefCounted
## Finds GDScript runtime errors ("SCRIPT ERROR: ...") in Godot's log file.
##
## A runtime error in a test method aborts only that method: Godot prints the error and the
## caller carries on, so the runner cannot tell a crashed test from a finished one. Godot
## flushes errors to the file given by `--log-file` at once, so the runner reads what was
## appended while each test ran. run_tests.sh passes that path after `--` as
## `--error-log=<path>`.

const ARG_PREFIX := "--error-log="

var path: String = ""
var _offset: int = 0


## A watch on the log named on the command line; `is_active()` is false when none was given.
static func from_cmdline() -> RefCounted:
	var watch = load("res://tests/script_error_watch.gd").new()
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with(ARG_PREFIX):
			watch.path = String(a).substr(ARG_PREFIX.length())
	return watch


func is_active() -> bool:
	return path != "" and FileAccess.file_exists(path)


## Remember the current end of the log; `errors_since_mark()` reads from here.
func mark() -> void:
	_offset = _length()


## Each SCRIPT ERROR appended since the last `mark()`, joined with its "at:" line.
func errors_since_mark() -> Array[String]:
	var out: Array[String] = []
	if not is_active():
		return out
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	f.seek(_offset)
	var text := f.get_buffer(f.get_length() - _offset).get_string_from_utf8()
	var lines := text.split("\n")
	for i in lines.size():
		var line := lines[i].strip_edges()
		if line.begins_with("SCRIPT ERROR:"):
			var at := ""
			if i + 1 < lines.size() and lines[i + 1].strip_edges().begins_with("at:"):
				at = " (" + lines[i + 1].strip_edges() + ")"
			out.append(line + at)
	return out


func _length() -> int:
	if not is_active():
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	return 0 if f == null else f.get_length()
