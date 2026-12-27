class_name TableSound
extends RefCounted
## One way into Sfx for the table, ending, title and natives. Silent in headless runs and when Sfx cannot be loaded,
## so a problem in the sound file never stops a screen from working.

static var _sfx: GDScript
static var _tried := false


static func play(name: String, pitch := 1.0, volume_db := 0.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not _tried:
		_tried = true
		var s := load("res://src/game/sfx.gd") as GDScript
		if s != null and s.can_instantiate():
			_sfx = s
	if _sfx != null:
		_sfx.call("play", name, pitch, volume_db)
