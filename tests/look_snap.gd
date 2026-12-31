extends "res://tests/look_feel.gd"
## A click at nothing, as the player sees it: from behind and from the side, with numbers.
##   python tools/gpu_run.py --timeout 100 -- res://tests/look_snap.tscn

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
	g.brain = func(_s: WildSim) -> WildSim.Wish:
		var w := _wish
		_wish = WildSim.Wish.new()
		return w
	await _island("look")
	var bush := g.sim.isl.food[0]
	var open_at := bush + Vector2(-2.5, 0.0)
	for side: String in ["behind", "side"]:
		await _stage(open_at, open_at + Vector2(0, -2))
		if side == "behind": g.camera.yaw = g.sim.leader.yaw
		await _wait(0.4)
		var l := g.sim.leader
		print(side, " before: do ", l.do, " cool ", l.cool, " breath ", l.breath, " winded ", l.winded, " pos ", l.pos, " offers '", g.sim.offers(), "'")
		_wish.act = true
		await _wait(0.03)
		Engine.time_scale = 0.25
		var shots: Array[Image] = []
		for i in 9:
			await RenderingServer.frame_post_draw
			shots.append(get_viewport().get_texture().get_image())
			var body := g.view.leader_body()
			print("  %d: do %d pos %s bite %.2f long %.2f lunge %.2f arc %.2f" % [i, l.do, l.pos, body._bite_t, body._long, body._lunge, body._arc])
			await _game(0.055)
		Engine.time_scale = 1.0
		for i in 9: shots[i].save_jpg(DIR + "snap_%s_%d.jpg" % [side, i], 0.9)
	get_tree().quit()
