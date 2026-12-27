extends Node3D
## Windowed capture: islands 1, 2, 3 and 5 blank, half revealed along the way from nest to goal, and fully revealed.
## The stalker (islands 3 and 5): a sweep and a lock. Saves 1920x1080 PNGs to .local/shots/island/ and quits.
##   python tools/gpu_run.py --timeout 120 -- res://tests/look_island.tscn [-- only=3 view=close tag=x]
const OUT := "res://.local/shots/island/"

var studio: Studio
var view: IslandView
var only := -1
var tag := ""
var close := false
var quick := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = int(a.get_slice("=", 1)) - 1
		elif a.begins_with("tag="):
			tag = a.get_slice("=", 1) + "_"
		elif a == "view=close":
			close = true
		elif a == "quick":
			quick = true
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	studio = Studio.new()
	add_child(studio)
	view = IslandView.new()
	add_child(view)
	await _run()
	get_tree().quit()


func _snap(name: String) -> void:
	for _i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + tag + name + ".png"))
	print("saved ", name, " ", img.get_size())


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _run() -> void:
	var isl_list: Array[int] = [0, 1, 2, 4]
	for i in isl_list:
		if only >= 0 and i != only:
			continue
		var isl := Campaign.island(i, Tuning.new())
		view.build(isl)
		view.set_wind(0.9)
		var n: int = i + 1
		studio.rig.frame(Vector3(0, -0.3, 0), IslandView.FRAME_SIZE, view.best_yaw(), 34.0, 0.0)
		if not quick:
			await _snap("i%d_blank" % n)
		# half revealed along the way from the nest to the goal
		var a := isl.nest
		var b := isl.goal
		for k in 9:
			var p := a.lerp(b, float(k) / 16.0)
			view.reveal(p, 5.5)
		await _wait(1.4)
		if not quick:
			await _snap("i%d_half" % n)
		view.reveal_all(0.0)
		if not quick:
			await _snap("i%d_full" % n)
		if isl.watcher:
			var c := Vector3(isl.stalker.x, 1.0, isl.stalker.y)
			studio.rig.frame(c + Vector3(Vector2.from_angle(isl.stalker_face).x * 5.0, 1.0, Vector2.from_angle(isl.stalker_face).y * 5.0), 40.0, view.best_yaw() - 15.0, 28.0, 0.0)
			view.set_gaze(isl.stalker_face - 0.5, false)
			await _wait(0.8)
			view.set_gaze(isl.stalker_face - 0.5, false)
			await _snap("i%d_sweep_a" % n)
			view.set_gaze(isl.stalker_face + 0.5, false)
			await _wait(1.0)
			await _snap("i%d_sweep_b" % n)
			view.set_gaze(isl.stalker_face + 0.5, true)
			await _wait(1.4)
			await _snap("i%d_lock" % n)
			view.set_gaze(isl.stalker_face + 0.5, false)
		if close:
			studio.rig.frame(Vector3(isl.goal.x, 0.8, isl.goal.y), 15.0, view.best_yaw(), 30.0, 0.0)
			await _snap("i%d_goal" % n)
			studio.rig.frame(Vector3(isl.nest.x + 3, 0.8, isl.nest.y), 20.0, view.best_yaw(), 28.0, 0.0)
			await _snap("i%d_nest" % n)
			if isl.watcher:
				studio.rig.frame(Vector3(isl.stalker.x, 3.0, isl.stalker.y), 15.0, view.best_yaw() - 20.0, 14.0, 0.0)
				view.set_gaze(isl.stalker_face, false)
				await _wait(0.6)
				await _snap("i%d_stalker" % n)
