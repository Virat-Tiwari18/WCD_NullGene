extends SceneTree
## The real game with a bot at the keys and no window: every island with view, camera, texts and sounds, up to the ending. Looks for script errors.
##   godot --headless --path . --script res://tests/soak_game.gd -- [word] [fresh]
const Bot := preload("res://tests/wild_bot.gd").Bot

var g: WildGame
var bot: Bot
var of: WildSim
var t := 0.0
var was := -1
var stuck := 0.0


func _initialize() -> void: _run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	root.size = Vector2i(1920, 1080)
	g = WildGame.new()
	g.autostart = false
	root.add_child(g)
	await create_timer(0.3).timeout
	g.save = WildSave.new("")
	g.settings.fresh = a.size() > 1
	g._settings()
	g.brain = _wish
	Engine.time_scale = 5.0
	g._first_body(a[0] if a.size() > 0 else "soak1")
	await create_timer(3.0).timeout
	print("bare body: ", g.shaper.kin.design.parts.size(), " parts, state ", WildGame.S.keys()[g.state])
	for f in [Kin.EYES, Kin.MOUTH, Kin.LEGS, Kin.TAIL]: g.shaper.add_part(f)
	for u: float in [0.9, 0.6, 0.1]: g.shaper.add_part(Kin.LEGS, u, Vector3(0.8, -0.6, 0.0))
	g.shaper.finish(0)
	g.shaper.finish(0)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 420000:
		await process_frame
		if g.state != was:
			was = g.state
			stuck = 0.0
			print("%5.0f s  %s  island %d%s" % [(Time.get_ticks_msec() - t0) / 1000.0, WildGame.S.keys()[was], g.at + 1, ", pack %d, %.1f hearts, crossed %s" % [g.sim.pack().size(), g.sim.hearts, g.sim.crossed] if g.sim else ""])
			if was == WildGame.S.ENDING:
				await create_timer(30.0).timeout
				print("SOAK ok: ending, generation ", g.line.back().generation if not g.line.is_empty() else -1)
				break
			if was == WildGame.S.TITLE: break
	print("SOAK end in state ", WildGame.S.keys()[g.state])
	quit()


func _wish(s: WildSim) -> WildSim.Wish:
	if s != of:
		of = s
		bot = Bot.new(s, g.plan.islands[g.at].clay)
	var h := g.heir()
	if h: s.lead_young(h)
	return bot.wish()
