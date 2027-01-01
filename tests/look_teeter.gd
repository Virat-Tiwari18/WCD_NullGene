extends "res://tests/look_choices.gd"
## The teeter on the rim of a hole, frame by frame: the body leans back and clay crumbs fall, then it goes in. Then the same without the part.
## Pictures in .local/shots/teeter/. Run it with APPDATA set to an empty folder, so the player's save is not touched.
##   python tools/gpu_run.py --timeout 200 -- res://tests/look_teeter.tscn

const DIR := "res://.local/shots/teeter/"
var _to := Vector2.INF


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_position(Vector2i.ZERO)
	g = load("res://scenes/wild.tscn").instantiate()
	g.autostart = false
	add_child(g)
	g.settings.fresh = false
	g.settings.asked = true
	g._settings()
	g.brain = func(s: WildSim) -> WildSim.Wish:
		var w := WildSim.Wish.new()
		if _to.is_finite(): w.move = (_to - s.leader.pos).normalized()
		return w
	for has: bool in [true, false]:
		await _run(has)
	get_tree().quit()


func _run(has: bool) -> void:
	g.call("_leave")
	g.plan = RunPlan.make("bar1", [])
	g.plan.islands[2].merge({"barrier": Kin.EYES, "hunters": 0, "grazers": 0, "bird": false, "seed": "bar1:%d" % Kin.EYES}, true)
	var k: Kin = g.plan.you.copy()
	k.null_gene = -1
	for f in Kin.COUNT: k.set_step(f, 0)
	k.set_step(Kin.LEGS, 1)
	k.set_step(Kin.EYES, 2 if has else 0)
	k.grow()
	g.line.assign([k])
	_to = Vector2.INF
	g.travel(2, 3.0, 2, false)
	await _until(func() -> bool:
		var odd: Variant = g.get("_odd")
		if odd != null: odd.picked.emit(-1)
		return g.state == WildGame.S.PLAY)
	g.input.enabled = false
	await _until(func() -> bool: return not g._glimpse)
	var isl: Island = g.sim.isl
	var pit := isl.pits[0]
	for q in isl.pits:
		if q.distance_to(Vector2(isl.band_x(q.y), q.y)) < 1.5: pit = q
	g.sim.leader.came = 1
	await _go(pit + Vector2(-1.3, 0), pit)
	var word := "eyes" if has else "none"
	await _save("%s_0_before" % word)
	_to = pit
	# up to the rim, then a picture every few frames until it has gone in
	await _until(func() -> bool: return g.sim.leader.pos.distance_to(pit) < 0.5, 6.0)
	for i in 9:
		await _save("%s_%d" % [word, i + 1])
		await _wait(0.06)
	_to = Vector2.INF


func _save(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(DIR + what + ".png")
	print("saved ", what, " teeter ", g.sim.leader.teeter, " hp ", g.sim.leader.hp)
