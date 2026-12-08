class_name Speicher
extends RefCounted
## Settings, own best times and session stored locally as JSON (like localStorage "rush:v1:" in the browser).
## File: user://rush.json (Windows: %APPDATA%\Godot\app_userdata\Rush\rush.json). With "--testordner=x"
## everything goes to user://test-x/, so tests never touch the player's data.

static var _daten := {}
static var _geladen := false
static var ordner := "user://"


static func _pfad() -> String:
	return ordner + "rush.json"


static func laden() -> void:
	if _geladen:
		return
	_geladen = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--testordner="):
			ordner = "user://test-%s/" % a.get_slice("=", 1)
			DirAccess.make_dir_recursive_absolute(ordner)
	var f := FileAccess.open(_pfad(), FileAccess.READ)
	if f:
		var j = JSON.parse_string(f.get_as_text())
		if j is Dictionary:
			_daten = j


static func speichern() -> void:
	var f := FileAccess.open(_pfad(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_daten))


static func wert(k: String, d = null):
	laden()
	return _daten.get(k, d)


static func setzen(k: String, v) -> void:
	laden()
	if v == null:
		_daten.erase(k)
	else:
		_daten[k] = v
	speichern()
