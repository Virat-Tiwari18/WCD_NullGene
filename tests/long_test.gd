extends SceneTree
## The real game without a window on one island for a long time: nothing must pile up.
##   godot --headless --path . --script res://tests/long_test.gd -- [minutes]
const P := preload("person.gd")
const FILE := "user://test_moments.json"
var g: WildGame
var bot: P.Eye
var of: WildSim
var bad := 0

func _initialize() -> void: _run.call_deferred()
func ok(what: bool, name: String) -> void:
	print("PASS  " if what else "FAIL  ", name)
	if not what: bad += 1
func _wish(s: WildSim) -> WildSim.Wish:
	if s != of:
		of = s
		bot = P.Eye.new(s, g.plan.islands[g.at].clay, 1)
	var h := g.heir()
	if h: s.lead_young(h)
	return bot.wish()
func st() -> String: return WildGame.S.keys()[g.state]
func until(what: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if what.call(): return true
		await process_frame
	return false
func new_game(path := "") -> void:
	if g:
		g.queue_free()
		await process_frame
		await process_frame
	g = WildGame.new()
	g.autostart = false
	root.add_child(g)
	await create_timer(0.2).timeout
	g.save = WildSave.new(path)
	g.settings.fresh = false
	g._settings()
	g.flights = false

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	root.size = Vector2i(1920, 1080)
	await _long(float(a[0]) if a.size() > 0 else 20.0)
	print("%d fails" % bad)
	quit(bad)

func _now() -> Vector3:
	return Vector3(Performance.get_monitor(Performance.OBJECT_NODE_COUNT), OS.get_static_memory_usage() / 1048576.0, Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _stats() -> String:
	return "nodes %d orphans %d objects %d mem %.1f MB beasts %d trail %d things %d" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT), OS.get_static_memory_usage() / 1048576.0, g.sim.beasts.size() if g.sim else 0, g.sim.trail.size() if g.sim else 0, g.sim.things.size() if g.sim else 0]

## One island for a very long time, everything drawn as in the game.
func _long(minutes: float) -> void:
	await new_game("")
	g.brain = func(s: WildSim) -> WildSim.Wish:
		var w := WildSim.Wish.new()
		w.move = Vector2.from_angle(s.time * 0.13) if s.leader and s.leader.pos.distance_to(s.isl.nest) < 7.0 else (s.isl.nest - s.leader.pos).normalized() if s.leader else Vector2.ZERO
		w.act = s._tick % 300 == 0
		w.call = s._tick % 900 == 0
		w.grab = s._tick % 200 == 0 and s.offers() == "eat"
		return w
	g.begin("a5", 2)
	await until(func() -> bool: return g.state == WildGame.S.PLAY, 90)
	g.set_process(false)
	var next := 0.0
	var first := Vector3.ZERO
	var t0 := Time.get_ticks_usec()
	var steps := 0
	var worst := 0
	while g.sim and g.sim.time < minutes * 60.0 and g.state in [WildGame.S.PLAY, WildGame.S.DEAD]:
		if first == Vector3.ZERO and g.sim.time >= 60.0: first = _now()
		if g.sim.time >= next:
			print("%4.1f min  %s  step %d us, worst %d us" % [g.sim.time / 60.0, _stats(), (Time.get_ticks_usec() - t0) / maxi(steps, 1), worst])
			next += 300.0
			t0 = Time.get_ticks_usec()
			steps = 0
			worst = 0
		g.sim.hearts = maxf(g.sim.hearts, 4.0)
		if g.sim.eggs.is_empty() and g.sim.pack().size() < 6: g.sim.breed(g.line.back().copy(), 5, WildSim.MANY)
		var u := Time.get_ticks_usec()
		g._play(0.05)
		worst = maxi(worst, Time.get_ticks_usec() - u)
		steps += 1
		if steps % 20 == 0: await process_frame
	var last := _now()
	ok(absf(last.x - first.x) <= 60.0, "nodes stay: %d then %d" % [first.x, last.x])
	ok(last.y - first.y <= 10.0, "memory stays: %.1f then %.1f MB" % [first.y, last.y])
	ok(last.z == 0.0, "no orphans (%d)" % last.z)
	print("end %s at %.1f min  %s  step %d us" % [st(), g.sim.time / 60.0 if g.sim else -1.0, _stats(), (Time.get_ticks_usec() - t0) / maxi(steps, 1)])

