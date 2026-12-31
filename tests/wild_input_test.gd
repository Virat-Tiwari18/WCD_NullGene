extends SceneTree
## Every action on keys and pad with injected events, the words, the camera and the lines' queue. Exits with the number of fails.
##   godot --headless --path . --script res://tests/wild_input_test.gd

var _fails := 0
var _in: WildInput
var _nexts := 0
var _pauses := 0


## A WildView with nothing drawn: a hill to the east of the start, and the two bodies the camera and the HUD ask for.
class Stand extends WildView:
	var lead := FleshBody.new()
	var hill := 0.0

	func _process(_dt: float) -> void: pass
	func _exit_tree() -> void: pass
	func ground_at(p: Vector2) -> float: return hill * clampf(p.x, 0.0, 1.0)
	func leader_body() -> FleshBody: return lead
	func body_of(_id: int) -> FleshBody: return null
	func glimpse_target(_role: int) -> Node3D: return null


func _initialize() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	if not ok: _fails += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	_send(e)


func _mouse(button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	_send(e)


func _pad(button: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = down
	_send(e)


func _axis(axis: JoyAxis, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = v
	_send(e)


## Press with `down`, ask `probe` while held, let go; then the pressed-now flag must stay until used().
func _flag(name: String, press: Callable, field: String) -> void:
	_in.used()
	press.call(true)
	var held := bool(_in.read(0.0).get(field))
	press.call(false)
	var kept := bool(_in.read(0.0).get(field))
	_in.used()
	var gone := not bool(_in.read(0.0).get(field))
	_check(held and kept and gone, "%s: %s pressed, kept until used(), then cleared" % [name, field])


func _held(name: String, press: Callable, field: String) -> void:
	press.call(true)
	var on := bool(_in.read(0.0).get(field))
	press.call(false)
	var off := not bool(_in.read(0.0).get(field))
	_in.used()
	_check(on and off, "%s: %s while held" % [name, field])


func _walk(name: String, press: Callable, want: Vector2, yaw := 0.0) -> void:
	press.call(true)
	var m := _in.read(yaw).move
	press.call(false)
	_check(m.distance_to(want) < 0.05 and _in.read(yaw).move == Vector2.ZERO, "%s walks %s (got %s)" % [name, str(want), str(m)])


func _run() -> void:
	await process_frame
	_in = WildInput.new()
	root.add_child(_in)
	_in.next_pressed.connect(func() -> void: _nexts += 1)
	_in.pause_pressed.connect(func() -> void: _pauses += 1)
	await process_frame

	print("-- keys and mouse")
	for k: Array in [[KEY_W, Vector2(0, -1)], [KEY_UP, Vector2(0, -1)], [KEY_S, Vector2(0, 1)], [KEY_DOWN, Vector2(0, 1)], [KEY_A, Vector2(-1, 0)], [KEY_LEFT, Vector2(-1, 0)], [KEY_D, Vector2(1, 0)], [KEY_RIGHT, Vector2(1, 0)]]:
		_walk(OS.get_keycode_string(k[0]), _key_of(k[0]), k[1])
	_walk("W with the camera turned left", _key_of(KEY_W), Vector2(-1, 0), PI * 0.5)
	_walk("D with the camera turned left", _key_of(KEY_D), Vector2(0, -1), PI * 0.5)
	_held("Shift", _key_of(KEY_SHIFT), "run")
	_flag("Space", _key_of(KEY_SPACE), "jump")
	_held("Space", _key_of(KEY_SPACE), "jump_held")
	_flag("left button", _mouse_of(MOUSE_BUTTON_LEFT), "act")
	_held("left button", _mouse_of(MOUSE_BUTTON_LEFT), "act_held")
	_flag("F", _key_of(KEY_F), "special")
	_flag("right button", _mouse_of(MOUSE_BUTTON_RIGHT), "special")
	_flag("E", _key_of(KEY_E), "grab")
	_flag("Q", _key_of(KEY_Q), "call")
	_held("C", _key_of(KEY_C), "crouch")
	_held("Ctrl", _key_of(KEY_CTRL), "crouch")
	_nexts = 0
	_key(KEY_R, true)
	_key(KEY_R, false)
	_mouse(MOUSE_BUTTON_MIDDLE, true)
	_mouse(MOUSE_BUTTON_MIDDLE, false)
	_check(_nexts == 2, "R and the wheel click choose the next special")
	_in.take_zoom(0.1)
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, true)
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, false)
	_check(_in.take_zoom(0.016) > 0.01, "wheel down pulls the camera out")
	_mouse(MOUSE_BUTTON_WHEEL_UP, true)
	_mouse(MOUSE_BUTTON_WHEEL_UP, false)
	_check(_in.take_zoom(0.016) < -0.01, "wheel up pulls it in")
	_pauses = 0
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	_check(_pauses == 1, "Esc asks for the pause")
	_in.take_look(0.1)
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(100, 50)
	mm.screen_relative = Vector2(100, 50)
	_send(mm)
	var look := _in.take_look(0.016)
	_check(is_equal_approx(look.x, -0.26) and is_equal_approx(look.y, 0.13), "mouse right and down turns right and tips down %s" % str(look))
	_check(_in.device == "keys", "device is keys")
	_look_settings(mm, look)

	print("-- pad")
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	_check(_in.device == "pad", "a stick switches the hints to the pad")
	_check(_in.read(0.0).move.distance_to(Vector2(0, -1)) < 0.05, "left stick up walks forward")
	_check(not _in.read(0.0).run, "walking is not running")
	_pad(JOY_BUTTON_LEFT_STICK, true)
	_pad(JOY_BUTTON_LEFT_STICK, false)
	_check(_in.read(0.0).run, "L3 runs on while the stick is held")
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_check(not _in.read(0.0).run, "and stops when the stick is let go")
	_axis(JOY_AXIS_LEFT_X, 1.0)
	_check(_in.read(0.0).move.distance_to(Vector2(1, 0)) < 0.05, "left stick right walks right")
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.7)
	_check(_in.read(0.0).run, "right trigger past half runs")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.3)
	_check(not _in.read(0.0).run, "right trigger below half does not")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_flag("A", _pad_of(JOY_BUTTON_A), "jump")
	_held("A", _pad_of(JOY_BUTTON_A), "jump_held")
	_flag("X", _pad_of(JOY_BUTTON_X), "act")
	_held("X", _pad_of(JOY_BUTTON_X), "act_held")
	_flag("Y", _pad_of(JOY_BUTTON_Y), "special")
	_flag("B", _pad_of(JOY_BUTTON_B), "grab")
	_flag("LB", _pad_of(JOY_BUTTON_LEFT_SHOULDER), "call")
	_held("RB", _pad_of(JOY_BUTTON_RIGHT_SHOULDER), "crouch")
	_nexts = 0
	_pad(JOY_BUTTON_DPAD_RIGHT, true)
	_pad(JOY_BUTTON_DPAD_RIGHT, false)
	_check(_nexts == 1, "d-pad right chooses the next special")
	_in.take_zoom(0.1)
	_pad(JOY_BUTTON_DPAD_UP, true)
	_check(_in.take_zoom(0.1) > 0.01, "d-pad up pulls out")
	_pad(JOY_BUTTON_DPAD_UP, false)
	_pad(JOY_BUTTON_DPAD_DOWN, true)
	_check(_in.take_zoom(0.1) < -0.01, "d-pad down pulls in")
	_pad(JOY_BUTTON_DPAD_DOWN, false)
	_in.take_look(0.1)
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	_check(_in.take_look(0.1).x < -0.1, "right stick right turns right")
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	_axis(JOY_AXIS_RIGHT_Y, -1.0)
	_check(_in.take_look(0.1).y < -0.05, "right stick up looks up")
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	_pauses = 0
	_pad(JOY_BUTTON_START, true)
	_pad(JOY_BUTTON_START, false)
	_check(_pauses == 1, "Start asks for the pause")
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	_check(_in.device == "keys", "a key switches back to keys")
	_in.enabled = false
	_key(KEY_SPACE, true)
	var w := _in.read(0.0)
	_check(not w.jump and not w.call and not w.jump_held, "switched off it reads nothing")
	_key(KEY_SPACE, false)
	_in.enabled = true

	_words()
	await _camera_and_hud()
	print("fails: %d" % _fails)
	quit(_fails)


func _key_of(code: Key) -> Callable:
	return func(down: bool) -> void: _key(code, down)


func _mouse_of(b: MouseButton) -> Callable:
	return func(down: bool) -> void: _mouse(b, down)


func _pad_of(b: JoyButton) -> Callable:
	return func(down: bool) -> void: _pad(b, down)


func _words() -> void:
	print("-- words")
	var words := WildWords.new(7)
	var all: Array[String] = []
	var short := []
	for key: String in WildWords.LINES:
		var list: Array = WildWords.LINES[key]
		if list.is_empty() or list.size() > 6: short.append(key)
		for s: String in list: all.append(s)
	for s in WildWords.ANSWER_HUNTER + WildWords.ANSWER_GRAZER: all.append(s)
	for h: Dictionary in WildWords.HINTS.values(): all.append_array([h.keys, h.pad])
	for s: String in Kin.WITS.values(): all.append(s)
	_check(short.is_empty(), "every key has something to say %s" % str(short))
	var bad := all.filter(func(s: String) -> bool: return "!" in s or "\u2014" in s or "\u2013" in s or s.length() > 110)
	_check(bad.is_empty(), "no exclamation marks, no dashes, nothing long (%d sentences) %s" % [all.size(), str(bad)])
	var twice := 0
	for key: String in WildWords.LINES:
		var was := ""
		for i in 60:
			var s := words.line(key, {"need": "three", "have": "one", "x": "teeth", "X": "Teeth", "name": "Zewump", "n": "three"})
			if (s == was and (WildWords.LINES[key] as Array).size() > 1) or s == "" or "{" in s: twice += 1
			was = s
	_check(twice == 0, "never the same line twice running, no hole left unfilled")
	_no_dead(all)
	var missing := []
	for g in Kin.GATES:
		if words.line("ahead:" + Kin.FAMILIES[g]) == "": missing.append("ahead " + Kin.FAMILIES[g])
	for f in Kin.COUNT:
		if words.answer(f, true) == "" or words.answer(f, false) == "": missing.append("answer %d" % f)
	_check(missing.is_empty() and WildWords.GROWN.size() == Kin.COUNT, "every barrier and every family has its words %s" % str(missing))
	_check(WildWords.prompt("nest", "keys", 3) == "E  build a nest, 3 hearts" and WildWords.prompt("breed", "pad", 4) == "B  lay eggs, 4 hearts" and WildWords.prompt("", "keys") == "", "prompts name the key of the device")


## Look speed and up and down turned round, and the settings that keep them.
func _look_settings(mm: InputEventMouseMotion, plain: Vector2) -> void:
	_in.look = 2.0
	_send(mm)
	var fast := _in.take_look(0.016)
	_check(fast.is_equal_approx(plain * 2.0), "twice the factor, twice the turn %s" % str(fast))
	_in.up = -1.0
	_send(mm)
	var turned := _in.take_look(0.016)
	_check(turned.is_equal_approx(Vector2(plain.x, -plain.y) * 2.0), "up and down the other way round %s" % str(turned))
	_in.look = 1.0
	_in.up = 1.0
	var path := "user://test_look.cfg"
	DirAccess.remove_absolute(path)
	var s := Settings.new(path)
	s.apply_display = false
	root.add_child(s)
	_check(s.look_speed == 5 and not s.invert and s.flash, "a new player: speed 5, not turned, red flash on")
	s.set_value("look_speed", 8)
	s.set_value("invert", true)
	s.set_value("flash", false)
	s.set_value("look_speed", 99)
	var again := Settings.new(path)
	again.load_file()
	_check(again.look_speed == 10 and again.invert and not again.flash, "they are kept (%d %s %s)" % [again.look_speed, again.invert, again.flash])
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("[game]\nlook_speed=\"fast\"\ninvert=3\nflash=\"no\"\n")
	f.close()
	var broken := Settings.new(path)
	broken.load_file()
	_check(broken.look_speed == 5 and not broken.invert and broken.flash, "a broken file falls back")
	again.free()
	broken.free()
	s.queue_free()
	DirAccess.remove_absolute(path)


## No sentence that nothing says: every key stands in the code, apart from the ones put together from a family.
func _no_dead(all: Array) -> void:
	var code := ""
	for f in DirAccess.get_files_at("res://src/wild"):
		if f.ends_with(".gd") and f != "wild_words.gd": code += FileAccess.get_file_as_string("res://src/wild/" + f)
	var dead: Array = WildWords.LINES.keys().filter(func(key: String) -> bool:
		if key.get_slice(":", 0) in ["season", "ahead", "died", "blocked", "leader", "gone"] and ":" in key: return false
		return not ("\"%s\"" % key) in code)
	_check(dead.is_empty(), "every sentence is said somewhere %s" % str(dead))
	for table: Dictionary in [Lesson.SAYS, Lesson.SAYS_FRESH]:
		for w: Array in table.values(): all.append_array(w.slice(0, 3))
	var odd := all.filter(func(s: String) -> bool: return "\u2014" in s or "[Back]" in s or "egg marker" in s)
	_check(odd.is_empty(), "no long dash, no [Back], no egg marker %s" % str(odd))


func _camera_and_hud() -> void:
	print("-- camera and lines")
	var plan := RunPlan.make("inputtest")
	var kins: Array[Kin] = [plan.you]
	var sim := WildSim.make(plan.island(0, Tuning.new()), plan.islands[0], kins, plan.hunter, plan.grazer, 4, 2.0)
	var view := Stand.new()
	view.sim = sim
	root.add_child(view)
	var cam := Camera3D.new()
	root.add_child(cam)
	var rig := LeadCamera.new()
	root.add_child(rig)
	rig.setup(cam, view)
	_check(rig.sim == sim, "the camera takes the sim from the view")
	var behind := cam.global_position
	_check(absf(behind.z - 1.55) < 0.3 and absf(behind.y - 0.85) < 0.1 and absf(cam.fov - 52.0) < 0.01, "behind and above the leader %s" % str(behind))
	view.hill = 3.0
	view.lead.yaw = -PI * 0.5
	rig.yaw = -PI * 0.5
	view.lead.at = Vector3(-0.2, 0, 0)
	for i in 90: rig.step(1.0 / 60.0)
	rig.yaw = PI * 0.5                       # now the hill is behind
	var under := 0
	for i in 120:
		rig.step(1.0 / 60.0)
		if cam.global_position.y < view.ground_at(Vector2(cam.global_position.x, cam.global_position.z)) + 0.17: under += 1
	_check(under == 0 and cam.global_position.x < 1.0, "a hill behind pulls it in and it never goes under %s" % str(cam.global_position))
	view.hill = 0.0
	var other := FleshBody.new()
	other.at = Vector3(6, 0, 0)
	var first := view.lead
	view.lead = other
	rig.yaw = 0.0
	rig.step(0.0)
	for i in 18: rig.step(1.0 / 60.0)
	var half := cam.global_position.x
	for i in 40: rig.step(1.0 / 60.0)
	_check(half > 0.3 and half < 5.0 and absf(cam.global_position.x - 6.0) < 0.1, "it flies over to the next leader in about 0.6 s (half way at %.1f)" % half)
	rig.zoom = 1.0
	for i in 30: rig.step(1.0 / 60.0)
	_check(cam.global_position.y > 25.0, "pulled out it is far above (%.0f m)" % cam.global_position.y)
	rig.zoom = 0.0
	rig.step(0.1)
	var target := Node3D.new()
	root.add_child(target)
	target.global_position = Vector3(10, 0, 4)
	var seen := [0]
	rig.glimpse_over.connect(func() -> void: seen[0] += 1)
	rig.look_at_for(target, 1.0)
	for i in 80: rig.step(1.0 / 60.0)
	var near := cam.global_position.distance_to(target.global_position)
	for i in 100: rig.step(1.0 / 60.0)
	_check(near < 2.5 and seen[0] == 1 and cam.global_position.distance_to(target.global_position) > 3.0, "a glimpse goes there, comes back and says so once (%.1f m)" % near)
	rig.less_motion = true
	rig.shake(1.0)
	var before := cam.global_position
	rig.step(1.0 / 60.0)
	_check(cam.global_position.distance_to(before) < 0.002, "less motion: no shaking")

	var hud := WildHud.new()
	root.add_child(hud)
	view.lead = first
	hud.setup(sim, cam, view, _in)
	hud.say("one", 3.0, 0)
	hud.say("two", 3.0, 0)
	hud.say("three", 3.0, 1)
	hud.say("four", 3.0, 3)
	var waiting: Array = hud._waiting.map(func(q: Dictionary) -> String: return q.text)
	_check(waiting == ["four", "three"], "two wait, the important first %s" % str(waiting))
	for i in 40: hud.step(0.05)
	_check(hud._now.text == "four", "what matters cuts the small talk short")
	sim.picked = -1.0
	_pad(JOY_BUTTON_DPAD_RIGHT, true)
	_pad(JOY_BUTTON_DPAD_RIGHT, false)
	_check(sim.picked == sim.time, "the next special reaches the rules")
	var id := sim.leader.id
	var ev := WildSim.Ev
	hud.take([[ev.ATE, id, Vector2.ZERO, 0], [ev.HEART, id], [ev.JUMP, id], [ev.CALL, id], [ev.MISSING, Kin.WINGS], [ev.FAILED, Vector2.ZERO], [ev.DIED, id, "bite"], [ev.LEADER, id, "died"], [ev.NEST, Vector2.ZERO], [ev.EGGS, Vector2.ZERO, 3], [ev.BORN, id], [ev.GREW, id], [ev.BLOCKED, "hearts"], [ev.BLOCKED, "nut"], [ev.NIGHT, true], [ev.WARN, "gust", 2.0, -1], [ev.WARN, "bird", 2.0, -1], [ev.GONE, 1], [ev.OLD, id], [ev.TOOK, id, false], [ev.WIN, Vector2.ZERO], [ev.OVER]])
	for i in 200: hud.step(0.05)
	hud.short_of(sim.price_nest())
	hud.answered(Kin.EYES, true)
	_check(hud._now.text != "", "every event is taken without trouble, and there is something to say: %s" % hud._now.text)
	view.lead.free()
	other.free()
	view.queue_free()
	await process_frame
