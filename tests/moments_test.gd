extends SceneTree
## The real game without a window: what a player can do to it from outside. Focus lost, saving, half files, leaving, window sizes.
##   godot --headless --path . --script res://tests/moments_test.gd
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
	root.size = Vector2i(1920, 1080)
	await _moments()
	print("%d fails" % bad)
	quit(bad)

func _moments() -> void:
	for f in [FILE, FILE + ".tmp"]: if FileAccess.file_exists(f): DirAccess.remove_absolute(f)
	await new_game(FILE)
	print("window focused in headless: ", DisplayServer.window_is_focused())
	# somebody goes to another window while the planet turns
	g.begin("a3")
	ok(st() == "TRAVEL", "travel")
	g._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await until(func() -> bool: return g.state == WildGame.S.PLAY, 60)
	await create_timer(1.0).timeout
	ok(g.settings.is_open, "focus lost during the travel: the island waits (time ran on to %.1f s)" % (g.sim.time if g.sim else -1.0))
	# the same while the table is open, then the table closes
	g.sim.hearts = 9.0
	g.sim.leader.pos = g.sim.isl.nest
	g.settings.close()
	g.open_table()
	await until(func() -> bool: return g.shaper._open, 10)
	await create_timer(0.6).timeout
	g._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	g._no_eggs()
	await until(func() -> bool: return g.state == WildGame.S.PLAY, 10)
	await create_timer(0.7).timeout
	ok(g.settings.is_open, "focus lost at the table: the island waits after it")
	g.settings.close()
	# everybody dies while the page of settings opens
	for b in g.sim.pack(): g.sim._die(b, "bite")
	await until(func() -> bool: return g.state == WildGame.S.DEAD, 5)
	g._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await until(func() -> bool: return g.state == WildGame.S.PLAY, 10)
	ok(g.sim.pack().size() == 3, "three hatch again")
	ok(g.settings.is_open, "focus lost while they were dead: the island waits after it")
	g.settings.close()
	# lay, and stop at once
	g.sim.hearts = 9.0
	g.sim.leader.pos = g.sim.isl.nest
	var k := g.line.back().copy() as Kin
	k.generation += 1
	k.set_step(Kin.EYES, 2)
	k.grow()
	var n := g.sim.pack().size()
	g.lay(k, WildSim.MANY)
	var s := WildSave.new(FILE)
	ok(s.has_run() and (s.run.kins as Array).size() == g.line.size(), "the brood is in the file (%d kins)" % (s.run.get("kins", []) as Array).size())
	ok(is_equal_approx(float(s.run.hearts), g.sim.hearts), "and the hearts (%.1f)" % float(s.run.get("hearts", -1)))
	print("      pack of %d and %d eggs; the file has nothing about either: keys %s" % [n, g.sim.eggs.size(), s.run.keys()])
	# back to the title and on
	g.to_title()
	await create_timer(1.0).timeout
	ok(st() == "TITLE" and g.title != null, "title")
	g.title.queue_free()
	g.title = null
	g.resume()
	await until(func() -> bool: return g.state == WildGame.S.PLAY, 60)
	ok(g.sim.pack().size() == 4 and g.sim.leader.kin.step(Kin.EYES) == 2, "resume: %d grown animals of the generation that was still in the egg" % g.sim.pack().size())
	ok(g.at == 0 and g.line.size() == 2, "same island, same line")
	# twice in a row, titles in the middle of a journey
	for w in 6:
		g.travel(w % 5, 3.0)
		await create_timer([0.05, 0.3, 1.0, 2.0, 3.5, 5.0][w]).timeout
		g.to_title()
		await create_timer(0.1).timeout
	await create_timer(3.0).timeout
	ok(st() == "TITLE" and g.sim == null and g.view == null, "left in the middle of the travel six times: the title stays")
	# a crash between the two halves of writing
	var good := FileAccess.get_file_as_string(FILE)
	var f := FileAccess.open(FILE + ".tmp", FileAccess.WRITE)
	f.store_string(good)
	f.close()
	DirAccess.remove_absolute(FILE)
	ok(WildSave.new(FILE).has_run(), "power lost between remove and rename: the run comes back from the .tmp")
	f = FileAccess.open(FILE, FileAccess.WRITE)
	f.store_string(good.left(good.length() / 2))
	f.close()
	var h := WildSave.new(FILE)
	ok(not h.has_run(), "half a file is no run, and no crash")
	for x in [FILE, FILE + ".tmp", FILE + ".broken"]: if FileAccess.file_exists(x): DirAccess.remove_absolute(x)
	# windows of every size
	for q: Vector2i in [Vector2i(640, 360), Vector2i(1280, 1024), Vector2i(3440, 1440), Vector2i(900, 1600), Vector2i(1920, 1080)]:
		root.size = q
		await process_frame
	# settings while the camera flies in
	g.title.queue_free()
	g.title = null
	g.flights = true
	g.begin("a4")
	await until(func() -> bool: return g.state == WildGame.S.PLAY, 60)
	await create_timer(0.4).timeout
	g._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok(g.settings.is_open, "pause in the flight")
	var was := g.camera.arriving()
	await create_timer(1.0).timeout
	g.settings.close()
	await until(func() -> bool: return not g._glimpse, 20)
	ok(was and not g._glimpse and g.input.enabled, "the flight goes on after it and the keys are given back")
