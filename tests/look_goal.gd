extends Node3D
## Windowed capture of the goal nest and the finds to .local/shots/fun/goal_*.png (1920x1080), then quits.
##   python tools/gpu_run.py --timeout 180 -- res://tests/look_goal.tscn [-- only=2]
const OUT := "res://.local/shots/fun/"

var studio: Studio
var view: IslandView
var goal: GoalView
var only := -99
var saved := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = int(a.get_slice("=", 1))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	studio = Studio.new()
	add_child(studio)
	view = IslandView.new()
	add_child(view)
	await _run()
	print("CAPTURE done, %d images" % saved)
	get_tree().quit()


func _snap(name: String) -> void:
	for _i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + "goal_" + name + ".png"))
	saved += 1
	print("saved ", name)


func _build(island: int, gene: int) -> void:
	var looks := Looks.roll("capture")
	view.goal_gene = gene
	view.goal_looks = looks
	view.build(Campaign.island(island, Tuning.new()))
	view.reveal_all(0.0)
	goal = view.get_node("Goal") as GoalView
	goal.update(1.5, false)               # past the first knock, so it stands still


func _far() -> void:
	studio.rig.frame(Vector3(0, 0.2, 0), 40.0, view.best_yaw(), 36.0, 0.0)


func _near(size := 8.0, pitch := 32.0) -> void:
	studio.rig.frame(Vector3(view.isl.goal.x, IslandView.BLANK_Y + 1.1, view.isl.goal.y), size, view.best_yaw(), pitch, 0.0)


func _draws() -> int:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)


func _cost(node: Node3D, what: String) -> void:
	var with := await _draws()
	node.visible = false
	var without := await _draws()
	node.visible = true
	print("draw calls (with shadow passes), %s: %d" % [what, with - without])


func _run() -> void:
	# island, gene: each part against another ground
	var sets := {2: 0, 3: 1, 5: 2, 4: 3, 0: 0, 1: 1, -1: 4, -2: 2}
	for gene: int in sets:
		if only != -99 and gene != only:
			continue
		_build(sets[gene], gene)
		var tag := "g%d" % gene if gene >= 0 else ("empty" if gene == -1 else "pebble")
		_far()
		await _snap(tag + "_far")
		_near(8.0)
		await _snap(tag + "_close")
		if gene == 2 or gene == 3 or gene == 5 or gene == -1:
			_near(23.0)
			await _snap(tag + "_mid")
		if gene == 2:
			await _cost(goal, "goal idle")
			_near(9.5)
			for u: float in [0.25, 0.4, 0.5, 0.65, 0.8, 1.0]:
				goal.hatch(u)
				await _snap("hatch_%03d" % int(u * 100.0))
			await _cost(goal, "goal hatched")
			_near(23.0)
			await _snap("hatch_100_mid")
			_far()
			await _snap("hatch_100_far")
			goal.hatch(0.0)
			_near(8.0)
			await _snap("hatch_back_to_0")
		elif gene >= 0 or gene == -2:
			_near(9.5)
			goal.hatch(1.0)
			await _snap(tag + "_hatched")
	if only == -99 or only == 9:
		await _finds()


func _finds() -> void:
	_build(0, 2)
	var looks := Looks.roll("capture")
	var spots: Array[Vector2] = []
	var mid := view.isl.goal + Vector2(-6.5, 0.5)
	var right := Vector2(cos(deg_to_rad(view.best_yaw())), -sin(deg_to_rad(view.best_yaw())))
	var finds: Array[FindView] = []
	for k in 3:
		var at := mid + right * (k - 1) * 1.7
		var f := FindView.make(FindView.Kind.LUMP if k == 2 else FindView.Kind.EGG, looks)
		f.position = Vector3(at.x, view.ground(at), at.y)
		f.rotation.y = deg_to_rad(view.best_yaw())
		view.add_child(f)
		f.update(1.5, false)
		finds.append(f)
	studio.rig.frame(Vector3(mid.x, IslandView.BLANK_Y + 0.3, mid.y), 7.0, view.best_yaw(), 32.0, 0.0)
	await _snap("find_close")
	await _cost(finds[0], "find egg")
	await _cost(finds[2], "find lump")
	studio.rig.frame(Vector3(mid.x, IslandView.BLANK_Y, mid.y), 23.0, view.best_yaw(), 34.0, 0.0)
	await _snap("find_mid")
	_far()
	await _snap("find_far")
	studio.rig.frame(Vector3(mid.x, IslandView.BLANK_Y + 0.3, mid.y), 7.0, view.best_yaw(), 32.0, 0.0)
	finds[0].take(false)
	finds[2].take(false)
	await get_tree().create_timer(0.2).timeout
	await _snap("find_take")
	await get_tree().create_timer(0.6).timeout
	print("finds freed: ", not is_instance_valid(finds[0]) and not is_instance_valid(finds[2]))
	# the same on unworked land
	view.clear_reveal()
	_far()
	await get_tree().create_timer(0.3).timeout
	await _snap("blank_far")
	print("video memory MB: %.0f" % (RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0))
