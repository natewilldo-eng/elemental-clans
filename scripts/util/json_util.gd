class_name JsonUtil
extends RefCounted
## Helpers for the quirks of JSON in Godot (all numbers parse as floats; big ints may arrive as strings).


## Lenient int parsing. Accepts int, integral finite float, or integer string. Else default_value.
static func int_or(v: Variant, default_value: int) -> int:
	if v is int:
		return v
	if v is float and is_finite(v) and v == floorf(v) and absf(v) < 9.0e15:
		return int(v)
	if v is String and (v as String).is_valid_int():
		return (v as String).to_int()
	return default_value


## Silent parse (JSON.parse_string logs an engine error on bad input). Returns null on failure.
static func parse(text: String) -> Variant:
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	return j.data


static func read_file(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	return parse(f.get_as_text())
