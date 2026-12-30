extends Node
## The whole leader version, played by the bot through the real scenes: title, planet, island, table, brood, rival, planet, win, next island.
##   python tools/gpu_run.py --timeout 240 -- res://tests/look_game.tscn -- [seed] [seconds on the island]
const OUT := "res://.local/shots/game/"

var g: WildGame
var bot: Object
var bot_sim: WildSim
var frames: Array[float] = []
var n := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	var a := OS.get_cmdline_user_args()
	var word := a[0] if a.size() > 0 else "first"
	var secs := float(a[1]) if a.size() > 1 else 40.0
	g = load("res://scenes/wild.tscn").instantiate()
	g.autostart = false
	add_child(g)
	g.to_title()
	await _pass(1.5)
	await _shot("title")
	g.title.queue_free()
	g.title = null
	g.brain = _think
	g.begin(word)
	await _pass(1.2)
	await _shot("planet")
	await _pass(1.8)
	await _shot("planet")
	await _until(func() -> bool: return g.state == WildGame.S.PLAY, 60.0)
	await _pass(0.8)
	await _shot("play")
	frames.clear()
	for k in 5:
		await _pass(secs / 5.0)
		await _shot("play")
	_times("play")
	# the table
	g.brain = Callable()
	g.sim.hearts = 9.0
	g.sim.missing = g.sim.isl.barrier
	g.sim.leader.pos = g.sim.nests[0].p + Vector2(0.4, 0)
	await _pass(0.5)
	await _shot("nest")
	g.open_table()
	await _pass(2.5)
	await _shot("table")
	g.shaper.choose(g.sim.isl.barrier)
	await _pass(1.5)
	await _shot("table")
	g.shaper.finish()
	await _pass(1.4)
	await _shot("rival")
	await _pass(4.5)
	await _shot("eggs")
	await _pass(3.5)
	await _shot("young")
	g.brain = _think
	await _pass(4.0)
	await _shot("play")
	for z: float in [0.4, 0.8, 1.0]:
		g.camera.zoom = z
		await _pass(0.6)
		await _shot("zoom")
	g.camera.zoom = 0.0
	# win
	for k in g.sim.pack().size():
		var b := g.sim.pack()[k]
		b.pos = g.sim.isl.goal + Vector2.from_angle(k * 1.9) * (1.0 + 0.1 * k)
	g.sim.crossed = true
	g.brain = func(_s: WildSim) -> WildSim.Wish: return WildSim.Wish.new()
	await _pass(1.6)
	await _shot("win")
	await _pass(1.8)
	await _shot("win")
	await _until(func() -> bool: return g.state == WildGame.S.TRAVEL, 15.0)
	await _pass(2.5)
	await _shot("planet")
	g.brain = _think
	await _until(func() -> bool: return g.state == WildGame.S.PLAY, 60.0)
	await _pass(6.0)
	await _shot("second")
	print("reached the end, state %d island %d" % [g.state, g.at + 1])
	get_tree().quit()


func _think(s: WildSim) -> WildSim.Wish:
	if s != bot_sim:
		bot_sim = s
		bot = load("res://tests/wild_bot.gd").get_script_constant_map()["Bot"].new(s, 8)
	var h := g.heir()
	if h: s.lead_young(h)
	return bot.wish()


func _pass(t: float) -> void:
	while t > 0.0:
		await get_tree().process_frame
		var d := get_process_delta_time()
		t -= d
		frames.append(d * 1000.0)


func _until(what: Callable, most: float) -> void:
	while not what.call() and most > 0.0:
		await get_tree().process_frame
		most -= get_process_delta_time()
	if most <= 0.0: print("FAIL: waited too long")


func _times(what: String) -> void:
	frames.sort()
	print("%s: %d frames, middle %.1f ms, 95%% %.1f ms, worst %.1f ms, bodies %d us, %d draws, %d tris" % [what, frames.size(), frames[frames.size() / 2], frames[int(frames.size() * 0.95)], frames[frames.size() - 1], g.view.body_usec,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "%02d_%s.png" % [n, what]))
	n += 1
