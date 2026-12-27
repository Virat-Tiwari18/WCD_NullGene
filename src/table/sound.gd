class_name TableSound
extends RefCounted
## The table, ending and title talk to Sfx through this name. Sfx compiles and is silent in headless runs, so it is a plain forward.


static func play(name: String, pitch := 1.0, volume_db := 0.0) -> void:
	Sfx.play(name, pitch, volume_db)
