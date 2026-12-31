extends Node
## The quiet tutorial and the thorns, on the real game. Pictures in .local/shots/quiet1/, never the player's files.
##   python tools/gpu_run.py --timeout 200 -- res://tests/look_quiet.tscn

const OUT := "res://.local/shots/quiet1/"
var g: WildGame


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_position(Vector2i.ZERO)
	g = load("res://scenes/wild.tscn").instantiate()
	g.autostart = false
	add_child(g)
	g.settings.fresh = true
	g.settings.asked = true
	g._settings()
	g.begin(RunPlan.LESSON)
	await _until(func() -> bool: return g.state == WildGame.S.PLAY and not g._glimpse)
	g.input.enabled = false
	await _wait(1.0)
	await _shot("1_lesson_start")
	await _wait(2.6)
	await _shot("2_lesson_card")
	await _wait(8.0)
	await _shot("3_lesson_words")

	g.settings.fresh = false
	g._settings()
	g.call("_leave")
	g.plan = RunPlan.make("look", [])
	g.line.assign([g.plan.you])
	g.travel(g.plan.order.find(Kin.MOUTH), 2.0)
	await _until(func() -> bool:
		var odd: Variant = g.get("_odd")
		if odd != null: odd.picked.emit(-1)
		return g.state == WildGame.S.PLAY)
	g.input.enabled = false
	await _until(func() -> bool: return not g._glimpse)
	var s := g.sim
	s.gentle = true
	s.beasts = s.beasts.filter(func(b: WildSim.Beast) -> bool: return b.role == WildSim.Role.PACK)
	var x := s.isl.band_x(0.0)
	await _go(Vector2(x - 2.2, 0.0))
	await _shot("4_no_part")
	var k := s.kins[s.kins.size() - 1]
	k.set_step(Kin.SHELL, 2)
	await _go(Vector2(x - 5.0, 0.0))
	_put(Vector2(x - 2.2, 0.0))
	await _wait(1.2)
	print("passes ", s.leader.kin.passes(Kin.MOUTH))
	await _shot("5_with_shell_tick")
	await _wait(2.5)
	await _shot("6_key")
	await _go(Vector2(x, 0.0))
	await _shot("7_leaning")
	await _go(Vector2(x - 2.0, 0.0))
	var best := -1
	for i in s.wall_at.size():
		if best < 0 or s.wall_at[i].distance_to(s.leader.pos) < s.wall_at[best].distance_to(s.leader.pos): best = i
	s.wall_hp[best] = 0.0
	for n in 4:
		await _wait(0.13)
		await _shot("8_break_%d" % n)
	get_tree().quit()


func _put(at: Vector2) -> void:
	var n := 0
	for b in g.sim.pack():
		b.pos = at if b == g.sim.leader else at + Vector2(-1.2, (n - 1) * 0.7)
		b.food = 1.0
		n += 1


func _go(at: Vector2) -> void:
	_put(at)
	g.sim.leader.yaw = -PI * 0.5
	g.camera.setup(g.studio.rig.camera, g.view)
	g.camera.yaw = g.sim.leader.yaw
	await _wait(1.5)


func _wait(t: float) -> void: await get_tree().create_timer(t).timeout


func _until(what: Callable) -> void:
	var t := Time.get_ticks_msec()
	while not what.call() and Time.get_ticks_msec() - t < 40000: await get_tree().process_frame
	if not what.call(): print("TIMEOUT")


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OUT + what + ".jpg", 0.9)
	print("saved ", what)
