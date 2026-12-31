extends SceneTree
## The real game without a window, at the places a player passes through: starting again after everybody died, the waits between islands,
## the pad, the keys as printed, and the small memories of the save. Uses its own files, never the player's.
##   godot --headless --path . --script res://tests/wild_flow.gd -- [restart|...]

var _bad := 0


func ok(what: bool, name: String) -> void:
	print("PASS  " if what else "FAIL  ", name)
	if not what: _bad += 1


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var only := OS.get_cmdline_user_args()
	for part: String in ["restart", "window", "skips", "version", "pad", "keys", "small", "look", "ring", "title"]:
		if only.is_empty() or part in only: await call("_" + part)
	print("%d fails" % _bad)
	quit(_bad)


func _sim() -> WildSim:
	var plan := RunPlan.make("flowwords")
	var kins: Array[Kin] = [plan.you]
	return WildSim.make(plan.island(0, Tuning.new()), plan.islands[0], kins, plan.hunter, plan.grazer, 4, 10.0)


## Everybody dies, the nest hatches three again, and the line says so.
func _restart() -> void:
	for free: bool in [true, false]:
		var sim := _sim()
		if not free: sim.free_hatch = 0
		for b in sim.pack(): sim._die(b, "bite")
		for i in 120:
			sim.tick(WildSim.Wish.new())
			if sim.over == "gone": break
		ok(sim.over == "gone", "the whole pack is dead (%s)" % sim.over)
		var hud := WildHud.new()                     # not in the tree: nothing to draw, only the lines
		hud.sim = sim
		sim.events.clear()
		hud.say("something older", 3.0)
		hud.say("and another", 3.0)
		ok(sim.again(), "the nest hatches again")
		hud.take(sim.events)
		var now: String = str(hud._now.get("text", ""))
		ok(now.begins_with("Everyone died"), "the line says that everyone died: %s" % now)
		ok((not free) == ("three" in now or "two" in now), "and names the hearts paid (%.0f): %s" % [sim.paid, now])
		ok(not hud._waiting.any(func(q: Dictionary) -> bool: return str(q.text).begins_with("You died")), "nothing about one of you waits behind it")
		hud.free()


func _key(code: Key, down: bool, echo := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	e.echo = echo
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _game() -> WildGame:
	if FileAccess.file_exists("user://settings_test.cfg"): DirAccess.remove_absolute("user://settings_test.cfg")
	var g: WildGame = (load("res://scenes/wild.tscn") as PackedScene).instantiate()
	g.autostart = false
	root.add_child(g)
	await process_frame
	return g


## Until somebody stands on island `i`. A key every quarter second when `keys`. Returns the seconds of the
## game that went by, not counting the island being built under the closed paper.
func _until(g: WildGame, i: int, keys: bool) -> float:
	var t := 0.0
	var since := 0.0
	for n in 20000:
		await process_frame
		if g.state == WildGame.S.PLAY and g.at == i and g.camera: return t       # the flight over it hurries by itself and is not counted
		var dt := root.get_process_delta_time()
		if not (g.state == WildGame.S.TRAVEL and g.view != null): t += dt
		since += dt
		if keys and since > 0.1 and not g.settings.is_open:
			since = 0.0
			_tap(KEY_G)
	return INF


## Every wait between two islands can be cut short, one press never skips two, and the clock stands while the settings are open.
func _skips() -> void:
	var g := await _game()
	g.begin("flowskips")
	await _until(g, 0, true)
	ok(g.state == WildGame.S.PLAY, "on the first island")
	# Esc after the win: the settings, and nothing moves on
	g.sim.over = "won"
	for i in 6: await process_frame
	ok(g.state == WildGame.S.WON, "the island is won")
	_tap(KEY_ESCAPE)
	await process_frame
	ok(g.settings.is_open, "Esc opens the settings after a win")
	for i in 900: await process_frame
	ok(g.state == WildGame.S.WON and g.settings.is_open, "and the waits stand still behind them")
	_tap(KEY_ESCAPE)
	await process_frame
	ok(not g.settings.is_open, "Esc closes them again")
	await process_frame
	var runs := g._epoch
	var t: float = await _until(g, 1, true)
	ok(t < 6.0, "from the win to the next island in %.1f s with a key at every wait" % t)
	ok(g._epoch == runs + 1, "and the way there is taken once (%d)" % (g._epoch - runs))
	var flown := 0.0
	while g.camera.arriving() and flown < 20.0:
		await process_frame
		flown += root.get_process_delta_time()
		if fmod(flown, 0.3) < 0.02: _tap(KEY_G)
	ok(flown < 3.0 and g.knows.get("skipped", false), "a key hurries the flight (%.1f s), and having done it once the line is not needed" % flown)
	# one press skips one wait, and a key that stays down none
	var done := [0.0]
	var clock := func() -> float:
		var s := 0.0
		for i in 2:
			var from := s
			var gone := [false]
			(func() -> void:
				await g._wait_or_key(3.0, 0.1)
				gone[0] = true).call()
			var sent := false
			while not gone[0]:
				await process_frame
				s += root.get_process_delta_time()
				if i == 0 and not sent and s - from > 0.3:
					_key(KEY_G, true)
					sent = true
				elif i == 1: _key(KEY_G, true, true)
			done.append(s - from)
		return s
	await clock.call()
	_key(KEY_G, false)
	ok(done[1] < 1.0, "a press ends the wait it falls into (%.1f s)" % done[1])
	ok(done[2] > 2.8, "the key held down does not end the next one (%.1f s)" % done[2])
	g.queue_free()
	await process_frame


## The number on the title is the one the project has, and the one written into the program file.
func _version() -> void:
	var own := str(ProjectSettings.get_setting("application/config/version", ""))
	var exe := FileAccess.get_file_as_string("res://export_presets.cfg")
	ok(own != "" and Title.version() == "Version " + own, "the title says %s" % Title.version())
	ok(('application/file_version="%s.0"' % own) in exe and ('application/product_version="%s.0"' % own) in exe, "the program file says %s.0" % own)


func _button(b: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## The practice island can be left with the pad alone, and a short press of Start still pauses there.
func _pad() -> void:
	var g := await _game()
	g.flights = false
	g.begin(RunPlan.LESSON)
	await _until(g, 0, false)
	for i in 10: await process_frame
	_button(JOY_BUTTON_START, true)
	_button(JOY_BUTTON_START, false)
	await process_frame
	ok(g.settings.is_open, "a short press of Start pauses on the practice island")
	g.settings.close()
	await process_frame
	ok(g.lesson._foot() == "Hold [Start] to skip", "the line says which button: %s" % g.lesson._foot())
	_button(JOY_BUTTON_START, true)
	var t := 0.0
	while g.practising() and t < 8.0:
		await process_frame
		t += root.get_process_delta_time()
	_button(JOY_BUTTON_START, false)
	await process_frame
	ok(not g.practising() and not g.settings.is_open, "Start held leaves it, with no pause in between")
	ok(g.settings.help_rows().size() > 10, "the controls page has rows for the pad")
	g.queue_free()
	await process_frame


## A keyboard on which Z stands where W is elsewhere: the card and the lines say Z.
func _keys() -> void:
	WildInput.on_pad = false                     # the part before this one had a pad in the hand
	WildInput.namer = func(key: Key) -> String: return "Z" if key == KEY_W else OS.get_keycode_string(key)
	ok(TaskCard.label("W") == "Z" and TaskCard.label("Shift") == "Shift", "the drawing of the keys shows Z")
	var line: Array = Ink._bits("Hold down [W]. [WASD] to walk.")
	ok(line[1][0] == "Z" and line[3][0] == "ZASD", "and so does a line: %s" % str(line.map(func(b: Array) -> String: return b[0])))
	WildInput.on_pad = true
	ok(Ink._bits("Press [W].")[1][0] == "W", "a button of the pad is never renamed")
	WildInput.on_pad = false
	WildInput.namer = Callable()


## The small memories: the window's size, the level of the graphics, what has been explained, the offer of eggs.
func _small() -> void:
	var r := Settings.window_for(Rect2i(0, 0, 1366, 728))
	ok(Settings.LEAST == Vector2i(1024, 576) and r.size == Vector2i(1092, 582) and r.position == Vector2i(137, 73), "out of full screen the window is 80 %% of the screen, in the middle %s" % str(r))
	var g := await _game()
	g.settings.picture = -1
	g.settings.remember_level(Look.Q.LIGHT, false)
	var again := Settings.new("user://settings_test.cfg")
	again.load_file()
	ok(again.auto_level == Look.Q.LIGHT and not again.auto_fast, "the level found by itself is kept")
	g._start_level()
	ok(g.studio.look.level == Look.Q.LIGHT, "and begun with")
	g.settings.auto_fast = true
	g._start_level()
	ok(g.studio.look.level == Look.Q.LIGHT + 1, "one level higher when it ran well there")
	g.settings.set_value("picture", 2)
	g.settings.set_value("picture", -1)
	ok(g.settings.auto_level == -1, "choosing auto again forgets it")
	again.free()
	# what was explained comes back with the run
	g.save = WildSave.new("user://test_flow_knows.json")
	g.flights = false
	g.begin("flowknows")
	await _until(g, 0, false)
	g.knows = {"taught": {"walk": true}, "once": {}, "skipped": true}
	g.to_title()
	var file := WildSave.new("user://test_flow_knows.json")
	g.knows = {}
	g.save = file
	g.resume()
	ok(g.knows.get("taught", {}).get("walk", false) and g.knows.get("skipped", false), "a continued run knows that walking was explained %s" % str(g.knows))
	await _until(g, 0, false)
	for i in 10: await process_frame
	ok(g.hud._taught.has("walk"), "and the island is told")
	# the eggs are not offered on arrival
	g.sim.nests = [{"p": g.sim.leader.pos, "site": 0, "kind": 0}]
	g.sim.hearts = 1.0
	var offer: String = g.sim.offers()
	for i in 30: await process_frame
	ok(offer == "breed" and g.hud._pic != "breed", "no egg offer on arrival without the hearts (%s)" % offer)
	g.sim.hearts = 9.0
	for i in 30: await process_frame
	ok(g.hud._pic == "breed", "with them it is there")
	g.to_title()
	g.queue_free()
	await process_frame
	for f in ["user://test_flow_knows.json"]: DirAccess.remove_absolute(f)


## The first task: the mouse stands clear of the F key, arrows and all, at every size.
func _look() -> void:
	for k: float in [1.0, 0.6667, 1.3333]:
		var f: Array = TaskCard.KEYS["F"]
		var edge: float = (float(f[1]) + float(f[3])) * TaskCard.KEY * k
		var arrow: float = TaskCard.look_mouse(k).position.x - (8.0 + 7.0 + 15.0) * k
		ok(arrow > edge + 2.0 * k, "at %.2f the left arrow ends at %.0f, the F key at %.0f" % [k, arrow, edge])


## The ring of health: nothing while whole, there from the first bite, gone two seconds after it is whole again. Read from the beast.
func _ring() -> void:
	var sim := _sim()
	var hud := WildHud.new()
	hud.sim = sim
	var l := sim.leader
	var run := func(seconds: float) -> void:
		for i in roundi(seconds * 60.0): hud._ring_step(1.0 / 60.0)
	hud._ring_full = WildHud.RING_STAYS
	run.call(1.0)
	ok(hud._ring_a == 0.0, "no ring at full health")
	l.hp = l.full * 0.4
	run.call(1.0)
	ok(hud._ring_a == 1.0 and is_equal_approx(WildHud.health_of(l), 0.4), "there once bitten, at what is left")
	l.hp = l.full
	run.call(1.5)
	ok(hud._ring_a == 1.0, "it stays a moment after healing")
	run.call(1.0)
	ok(hud._ring_a == 0.0, "and is gone two seconds later")
	ok(WildHud.RING + WildHud.RING_WIDE * 0.5 <= 21.0 - (WildHud.DOT + 2.2), "it stops short of the next dot")
	hud.free()


## A saved run shows which island and whose colour on the title, read from the file without starting it. An old or damaged one does not.
func _title() -> void:
	var path := "user://test_flow_title.json"
	var plan := RunPlan.make("flowtitle")
	var line: Array[Kin] = [plan.you]
	var save := WildSave.new(path)
	save.keep(plan.seed_text, 2, line, plan.hunter, plan.grazer, 2.0, 0, plan.order, 5)
	var g := await _game()
	g.save = WildSave.new(path)
	g.to_title()
	await process_frame
	ok(g.title._where != null and g.title._where.text == "Island 3 of 5" and g.title.clay.is_equal_approx(plan.you.looks.base), "the button says %s and the ball has the leader's colour" % [g.title._where.text if g.title._where else "nothing"])
	ok(g.sim == null and g.state == WildGame.S.TITLE, "nothing is started for it")
	for damage: String in ["islands", "seed"]:
		var bad := WildSave.new(path)
		if damage == "islands": bad.run.erase("islands")
		else: bad.run.kins[0].erase("seed")
		g.save = bad
		g.to_title()
		await process_frame
		ok(g.title._where == null and g.title._main.text == "Continue", "without %s it is the plain button" % damage)
	g.queue_free()
	await process_frame
	DirAccess.remove_absolute(path)


## The name on the title follows the window.
func _window() -> void:
	var screen := SubViewport.new()
	screen.size = Vector2i(1920, 1080)
	root.add_child(screen)
	var word := Title._Word.new()
	word.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.add_child(word)
	word.prepare(load("res://assets/fonts/%s.ttf" % Ink.NAME))
	await process_frame
	ok(absf(word.word_rect().get_center().x - 960.0) < 2.0, "in the middle at 1920 x 1080 (%.0f)" % word.word_rect().get_center().x)
	screen.size = Vector2i(1720, 720)
	await process_frame
	await process_frame
	ok(absf(word.word_rect().get_center().x - 860.0) < 2.0, "and after the window is 1720 x 720 (%.0f)" % word.word_rect().get_center().x)
	screen.queue_free()
