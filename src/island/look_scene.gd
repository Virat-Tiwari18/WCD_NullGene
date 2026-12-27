class_name LookScene
extends Node3D
## A scene that shows one island in the studio. It is the game's first scene for now:
## blank clay, then the land rises. Pass `-- island=N` (0..4) to pick another island.

var studio: Studio
var view: IslandView
var index := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("island="):
			index = clampi(int(a.get_slice("=", 1)), 0, 4)
	studio = Studio.new()
	add_child(studio)
	view = IslandView.new()
	add_child(view)
	var isl := Campaign.island(index, Tuning.new())
	view.build(isl)
	studio.rig.frame(Vector3(0, -0.3, 0), IslandView.FRAME_SIZE, view.best_yaw(), 34.0, 0.0)
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shot="):
			shot = a.get_slice("=", 1)
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_callback(func() -> void: view.reveal_all(2.5))
	if shot != "":
		tw.tween_interval(4.5)
		tw.tween_callback(func() -> void:
			get_viewport().get_texture().get_image().save_png(shot)
			get_tree().quit())
