extends SceneTree
## Thousands of random clicks, drags, wheels and keys at the creator, without a window. Nothing may break, and the animal stays a possible one.
##   godot --headless --path . --script res://tests/fuzz_hands.gd [-- seconds]
var bad := 0
var r := RandomNumberGenerator.new()
var st: Studio
var sh: Shaper
var at := Vector2(900, 500)
var clicks := 0
var born := 0
var log: Array[String] = []


func check(ok: bool, text: String) -> void:
	if ok: return
	bad += 1
	if bad <= 12:
		print("FAIL  ", text)
		print("      last: ", ", ".join(log.slice(-8)))


func _initialize() -> void:
	r.seed = 7
	root.size = Vector2i(1920, 1080)
	_run.call_deferred()


func _run() -> void:
	var seconds := 60.0
	for a in OS.get_cmdline_user_args(): seconds = float(a)
	st = Studio.new()
	root.add_child(st)
	await process_frame
	sh = Shaper.new()
	root.add_child(sh)
	sh.done.connect(_done)
	sh.cancelled.connect(func() -> void: log.append("cancelled"))
	_open(true)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		await _one()
		clicks += 1
		_look()
		if clicks % 90 == 0 and sh._open: sh.finish(r.randi_range(0, 1))
	print("%d things done in %d s, %d animals finished, %d fails" % [clicks, int(seconds), born, bad])
	quit(mini(bad, 100))


func _open(first: bool) -> void:
	var plan := RunPlan.make("fuzz%d" % r.randi_range(0, 9999), [], r.randf() < 0.5)
	if sh._open: sh.close()
	sh.fresh = r.randf() < 0.5
	sh.practice = r.randf() < 0.2
	if first: sh.open(plan.bare(), RunPlan.START_CLAY, -1, 0.0, st, true)
	else: sh.open(plan.you, r.randi_range(7, 14), r.randi_range(-1, Kin.OTHER.size() - 1), r.randf(), st)
	log.append("open first" if first else "open")


func _done(k: Kin) -> void:
	born += 1
	check(str(k.to_dict()) == str(Kin.from_dict(k.to_dict()).to_dict()), "it can be saved and loaded")
	check(k.step(k.null_gene) == 0 and k.design.of_family(k.null_gene).is_empty(), "the null gene stays away")
	_open.call_deferred(r.randf() < 0.5)


func _spot() -> Vector2:
	var pick := r.randf()
	var parts := sh.kin.design.parts
	if pick < 0.35 and not parts.is_empty():
		var i := r.randi_range(0, parts.size() - 1)
		var lines := sh._part_lines(i)
		if not lines.is_empty():
			var l: Array = lines[r.randi_range(0, lines.size() - 1)]
			return sh._screen(l[r.randi_range(0, l.size() - 1)])
	if pick < 0.65: return sh._marks.slot_rect(r.randi_range(0, Kin.COUNT - 1)).get_center()
	if pick < 0.85: return sh._screen(sh._ball_at(r.randi_range(0, sh.kin.design.spine.size() - 1))) + Vector2(r.randf_range(-30, 30), r.randf_range(-30, 30))
	if pick < 0.93: return sh._marks.paint_rect().position + Vector2(r.randf(), r.randf()) * sh._marks.paint_rect().size
	return Vector2(r.randf_range(-40, 1960), r.randf_range(-40, 1120))


func _one() -> void:
	if not sh._open:
		await process_frame
		return
	var pick := r.randf()
	if pick < 0.62:
		var button := MOUSE_BUTTON_LEFT if r.randf() < 0.88 else MOUSE_BUTTON_RIGHT
		var alt := r.randf() < 0.12
		at = _spot()
		_move()
		_button(button, true, alt)
		var to := _spot()
		var n := r.randi_range(0, 14)
		log.append("%s drag %s to %s%s" % ["left" if button == MOUSE_BUTTON_LEFT else "right", at.round(), to.round(), " alt" if alt else ""])
		var from := at
		for k in n:
			if not sh._open: break
			at = from.lerp(to, (k + 1.0) / n) + Vector2(r.randf_range(-6, 6), r.randf_range(-6, 6))
			_move()
			if r.randf() < 0.06: _any_key()
			if r.randf() < 0.03: _wheel()
			if r.randf() < 0.02: _button(MOUSE_BUTTON_RIGHT, r.randf() < 0.5, false)
			if r.randf() < 0.3: await process_frame
		if r.randf() < 0.97: _button(button, false, alt)       # now and then the button is let go outside of the window
	elif pick < 0.75:
		at = _spot()
		_move()
		for k in r.randi_range(1, 9): _wheel()
	elif pick < 0.93:
		at = _spot()
		_move()
		_any_key()
	else:
		var e := InputEventJoypadButton.new()
		e.button_index = [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_A][r.randi_range(0, 9)] as JoyButton
		e.pressed = true
		log.append("pad %d" % e.button_index)
		sh._unhandled_input(e)
	if r.randf() < 0.4: await process_frame


func _move() -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	sh._unhandled_input(e)


func _button(b: MouseButton, down: bool, alt: bool) -> void:
	if not sh._open: return
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	e.position = at
	e.alt_pressed = alt
	sh._unhandled_input(e)


func _wheel() -> void:
	if not sh._open: return
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_UP if r.randf() < 0.5 else MOUSE_BUTTON_WHEEL_DOWN
	e.pressed = true
	e.position = at
	e.shift_pressed = r.randf() < 0.25
	e.ctrl_pressed = r.randf() < 0.25
	log.append("wheel")
	sh._unhandled_input(e)


func _any_key() -> void:
	if not sh._open: return
	var e := InputEventKey.new()
	e.keycode = [KEY_Z, KEY_Z, KEY_Z, KEY_X, KEY_X, KEY_M, KEY_V, KEY_M, KEY_V, KEY_ENTER][r.randi_range(0, 9)] as Key
	e.pressed = true
	log.append("key " + OS.get_keycode_string(e.keycode))
	sh._unhandled_input(e)


## Whatever has been done, it is still an animal.
func _look() -> void:
	if not sh._open: return
	var k := sh.kin
	var d := k.design
	check(d.parts.size() <= Design.MAX_PARTS, "not more parts than there is room for (%d)" % d.parts.size())
	check(d.spine.size() >= Design.MIN_NODES, "a spine of at least %d balls (%d)" % [Design.MIN_NODES, d.spine.size()])
	check(sh.used_clay() <= sh.clay, "never more clay than there is (%d of %d)" % [sh.used_clay(), sh.clay])
	check(k.step(k.null_gene) == 0, "the null gene has no step")
	for f in Kin.COUNT:
		var has := not d.of_family(f).is_empty()
		check(has == (k.step(f) > 0), "%s: on the body %s, step %d" % [Kin.FAMILIES[f], has, k.step(f)])
	for p in d.parts:
		var v: Vector3 = p.d
		check(is_finite(float(p.u)) and float(p.u) >= 0.0 and float(p.u) <= 1.0 and v.is_finite() and v.length() > 0.5, "%s sits at a real place: %s" % [Kin.FAMILIES[p.f], p])
	for q in d.spine: check(q.is_finite() and q.z > 0.02, "a ball of clay is a ball: %s" % q)
	if sh._drag.is_empty(): check(sh.in_hand.is_empty(), "nothing in the hand when nothing is held")
