extends SceneTree
## Headless checks for the lap on the table: it runs, ends where moulding needs it and never holds up a hand.
##   godot --headless --path . -s tests/lap_test.gd
const STEP := 1.0 / 60.0

var bad := 0


func check(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok: bad += 1


func _initialize() -> void:
	_run()


func _home(s: Shaper) -> bool:
	return Vector2(s.body.at.x, s.body.at.z).length() < 0.001 and absf(s.body.at.y - Studio.TABLE_Y) < 0.001 and absf(s.body.yaw) < 0.001 \
		and s.body.air == 0.0 and s.body.crouch == 0.0 and s.body.swim == 0.0 and s.body.vel == Vector2.ZERO


func _frames(s: Shaper, n: int) -> void:
	for i in n: s._process(STEP)


# wait for the fine skin, then for the lap to begin; false if it never does
func _until_lap(s: Shaper) -> bool:
	for i in 900:
		s._process(STEP)
		if s.lapping(): return true
		if s.baking():
			OS.delay_msec(10)
			await process_frame
	return false


func _open(st: Studio, seed_text: String, f: int, meat := 0.2, grown := 0) -> Shaper:
	var kin := Kin.roll(seed_text, [Kin.EYES, Kin.LEGS] as Array[int])
	kin.steps[kin.null_gene] = 0
	if kin.null_gene == f: kin.null_gene = Kin.WINGS if f != Kin.WINGS else Kin.FINS
	kin.set_step(f, grown)
	var s := Shaper.new()
	root.add_child(s)
	s.set_process(false)
	s.open(kin, 60, -1, meat, st)
	return s


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var st := Studio.new()
	root.add_child(st)
	await process_frame

	# each of the thirteen families
	var longest := 0.0
	for f in Kin.COUNT:
		var s := _open(st, "lap-%d" % f, f)
		check(s.choose(f), "%s: chosen" % Kin.step_name(f, 1))
		if not await _until_lap(s):
			check(false, "%s: the lap starts" % Kin.step_name(f, 1))
			continue
		var t := 0.0
		var far := 0.0
		var high := 0.0
		var jump := 0.0
		var was := s.body.at
		var stand := s._offset()
		var still := true
		while s.lapping() and t < 8.0:
			s._process(STEP)
			t += STEP
			far = maxf(far, Vector2(s.body.at.x, s.body.at.z).length())
			high = maxf(high, s.body.air)
			jump = maxf(jump, s.body.at.distance_to(was))
			was = s.body.at
			if s.lapping(): still = still and s._offset() == stand
		longest = maxf(longest, t)
		check(t <= 6.0 and _home(s), "%s: ends at home after %.2f s (went %.2f out, %.2f up, biggest step %.3f)" % [Kin.step_name(f, 1), t, far, high, jump])
		check(far > 1.8 and jump < 0.3 and still, "%s: a real round, no jump, the hand measures from the standing place" % Kin.step_name(f, 1))
		_frames(s, 60)
		check(_home(s) and s._lap_look.length() < 0.01 and s._lap_far < 0.01, "%s: still at home, the camera too" % Kin.step_name(f, 1))
		s.close()
		s.queue_free()
	print("longest lap %.2f s" % longest)

	# the third step, both ways
	for meat: float in [0.9, 0.0]:
		var s := _open(st, "lap-third", Kin.LEGS, meat, 2)
		s.choose(Kin.LEGS)
		await _until_lap(s)
		var t := 0.0
		while s.lapping() and t < 8.0:
			s._process(STEP)
			t += STEP
		check(s.kin.step(Kin.LEGS) == 3 and t <= 6.0 and _home(s), "third step, %s: %.2f s" % ["hunter" if meat > 0.5 else "grazer", t])
		s.set_branch(meat < 0.5)
		check(await _until_lap(s), "the other branch runs a lap too")
		s.close()
		s.queue_free()

	# a hand in the middle of it
	var names: Array[String] = ["a click", "the wheel", "a key", "finish", "undo", "shed", "a change of shape"]
	for n in names.size():
		var s := _open(st, "lap-hand", Kin.TAIL)
		var got := [false]
		s.done.connect(func(_k: Kin) -> void: got[0] = true)
		s.choose(Kin.TAIL)
		await _until_lap(s)
		_frames(s, 50)
		var out := Vector2(s.body.at.x, s.body.at.z).length()
		match n:
			0: s._press(Vector2(1.0, 1.0), false)
			1:
				var e := InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_WHEEL_UP
				e.pressed = true
				s._click(e)
			2:
				var e := InputEventKey.new()
				e.keycode = KEY_M
				e.pressed = true
				s._key(e)
			3: s.finish()
			4: s.undo()
			5: s.shed(Kin.TAIL)
			6: s.swell_ball(1, 0.05)
		var at_once := not s.lapping()
		_frames(s, 17)       # 0.28 s
		check(out > 0.5 and at_once and _home(s), "%s ends it, home within 0.28 s (was %.2f out)" % [names[n], out])
		if n == 3: check(got[0], "finish during a lap hands the kin over")
		if n == 4 or n == 5: check(s.chosen == -1 and s.kin.step(Kin.TAIL) == 0, "%s works as ever" % names[n])
		var again := false
		for i in 200:
			s._process(STEP)
			again = again or s.lapping()
			if s.baking():
				OS.delay_msec(10)
				await process_frame
		check(not again, "%s: no second lap comes" % names[n])
		s.close()
		s.queue_free()

	# calm: no lap at all
	var c := _open(st, "lap-calm", Kin.TAIL)
	c.less_motion = true
	c.choose(Kin.TAIL)
	check(not await _until_lap(c), "less motion: no lap")
	c.close()
	c.queue_free()

	# the same family twice takes it back, and nothing is owed
	var d := _open(st, "lap-back", Kin.TAIL)
	d.choose(Kin.TAIL)
	d.choose(Kin.TAIL)
	check(not await _until_lap(d), "choosing it away: no lap")
	d.close()
	d.queue_free()

	await process_frame
	print("%d fails" % bad)
	quit(bad)
