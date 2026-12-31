extends Node
## Somebody who has never played, for real: this presses the keys the card names and moves nothing else. W is held and the camera has to find the
## way. Pictures of every card in .local/shots/newcomer3/, never the player's files.
##   python tools/gpu_run.py --timeout 560 -- res://tests/look_newcomer.tscn [-- journey]
## Without a window it takes no pictures, runs three times as fast and leaves the mouse of this computer alone:
##   godot --headless --path . res://tests/look_newcomer.tscn [-- journey]

const OUT := "res://.local/shots/newcomer3/"
var g: WildGame
var _down := {}
var _seen := {}
var _t := 0.0
var _click := 0.0
var _log := ""
var _was := ""
var _since := 0.0
var _odd_t := 0.0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1920, 1080)
		Engine.time_scale = 3.0
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_position(Vector2i.ZERO)
	g = load("res://scenes/wild.tscn").instantiate()
	g.autostart = false
	add_child(g)
	g.settings.fresh = true
	g.settings.gentle = true
	g.settings.asked = true
	g._settings()
	g.to_title()
	await get_tree().create_timer(1.0).timeout
	await _snap("00_title")
	if OS.get_cmdline_user_args().has("journey"):
		if g.title: g.title.queue_free()
		g.title = null
		g.begin(RunPlan.FIRST)
	else: g.title.start()


func _key(code: Key, on: bool) -> void:
	if bool(_down.get(code, false)) == on and (not on or Input.is_physical_key_pressed(code)): return      # another window on top lets go of the keys
	_down[code] = on
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = on
	Input.parse_input_event(e)


func _mouse(on: bool) -> void:
	if bool(_down.get("mouse", false)) == on: return
	_down["mouse"] = on
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = on
	Input.parse_input_event(e)


func _tap(code: Key) -> void: _key(code, fmod(_t, 1.0) < 0.15)


func _process(dt: float) -> void:
	if g == null: return
	_t += dt
	if g.state == WildGame.S.ENDING or (g.practising() == false and g.lesson == null and g.state == WildGame.S.PLAY and not OS.get_cmdline_user_args().has("journey")):
		print("END ", WildGame.S.keys()[g.state], " after %.0f s: %s" % [_t, _log])
		set_process(false)
		await get_tree().create_timer(4.0).timeout
		await _snap("90_end")
		get_tree().quit()
		return
	if g._odd:                                                 # three living mutations: it takes the second one
		_all_up()
		_odd_t += dt
		if _odd_t > 5.0: _picture("%d_mutation" % g.at)
		if _odd_t > 6.0: g._odd.choose(1)
		return
	_odd_t = 0.0
	var card: TaskCard = g.lesson if g.lesson else g.guide
	if card == null: return
	if g.state == WildGame.S.TABLE:
		_all_up()
		if fmod(_t, 2.0) < dt and card._says != "":
			_picture("%d_table_%s" % [g.at, card._says])
			var m := g.shaper._marks
			var where: Vector2 = m.eggs_rect(0).get_center() if card._says == "eggs" else m.slot_rect(g.sim.isl.barrier).get_center()
			var e := InputEventMouseMotion.new()
			e.position = where
			Input.parse_input_event(e)
			for on in [true, false]:
				var c := InputEventMouseButton.new()
				c.button_index = MOUSE_BUTTON_LEFT
				c.position = where
				c.pressed = on
				Input.parse_input_event(c)
		return
	if g.state != WildGame.S.PLAY or g._glimpse:
		_all_up()
		return
	var now := card._says
	if now != _was:
		if _was != "": _log += "%s %.0f  " % [_was, _t - _since]
		_was = now
		_since = _t
	if now != "" and card._a > 0.98: _picture("%d_%s" % [g.at if g.guide else 0, ("t_" if g.lesson else "") + now])
	if now in ["", "good", "again", "done"] or _t - _since < 1.2: return
	var l := g.sim.leader
	if l == null or not l.alive(): return
	var to := card.where()
	var far := l.pos.distance_to(to) if to.is_finite() else 99.0
	if _t - _since > 15.0 and fmod(_t, 5.0) < dt:
		print("%s %.0f s: at %s, to %s, %.1f off, food %.2f, vel %.2f, side %d, still %.1f, pack %d" % [now, _t - _since, l.pos, to, wrapf(atan2(-(to - l.pos).x, -(to - l.pos).y) - g.camera.yaw, -PI, PI), l.food, l.vel.length(), g.sim.isl.side_of(l.pos), g.camera._still, g.sim.pack().size()])
	var keys: Array = card._shown[3] if card._shown.size() > 3 else []
	if OS.get_cmdline_user_args().has("looks") and to.is_finite() and far > 0.6: g.camera.yaw = atan2(-(to - l.pos).x, -(to - l.pos).y)      # turns the mouse towards the arrow, as people do
	_key(KEY_W, keys.has("W") and (far > 0.8 or now in ["wall", "find", "cross", "climb", "home", "fwd", "run"]) and now != "hunter" or now == "hunter" and far > 1.0)
	_key(KEY_SHIFT, now in ["run", "home"])
	_mouse(keys.has("Click") and fmod(_t, 0.8) < 0.12 and (far < 1.5 or now == "cross"))
	if keys.has("E"): _tap(KEY_E)
	else: _key(KEY_E, false)
	if keys.has("Q"): _tap(KEY_Q)
	if keys.has("Tab"): _tap(KEY_TAB)
	if keys.has("Space"): _tap(KEY_SPACE)
	if now == "look":
		var e := InputEventMouseMotion.new()
		e.relative = Vector2(9, 0)
		e.screen_relative = e.relative
		Input.parse_input_event(e)


func _all_up() -> void:
	for k: Variant in _down.keys():
		if typeof(k) == TYPE_STRING: _mouse(false)
		else: _key(k, false)


func _picture(what: String) -> void:
	if _seen.has(what): return
	_seen[what] = true
	_snap(what)


func _snap(what: String) -> void:
	print("%5.0f s  %s" % [_t, what])
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OUT + what + ".jpg", 0.9)
