class_name Ending
extends Node3D
## The last gap. All five pieces are in; the middle one is round and no island fits it. The player picks which species goes in,
## strips it part by part to its bare ball, and the ball rolls into the gap. It cannot be failed and has no clock.
##
## Use:  var e := Ending.new(); parent.add_child(e)  (the same parent as the TableView and the Studio rig)
##       e.setup(studio.rig, table, game.made, current_entry); e.begin()
## Signals: chosen(entry), part_off(gene), ball_in, finished (the player pressed "Back to the table"; the ball has been handed
## to TableView.set_ending_ball and the camera is back on the table; free this node after it).
## The camera belongs to the caller until begin(), to this node until finished.
## An entry is a Game.made entry {seed, name, key, balls, island, home}; the key's parts are what can be stripped.

signal chosen(entry: Dictionary)
signal part_off(gene: int)
signal ball_in
signal finished
signal _picked(index: int)
signal _stripped

enum S { IDLE, INTRO, CHOOSE, HOP, STRIP, MORPH, WAIT_ROLL, ROLL, SETTLED, CREDITS, DONE }

const RING := 1.45
const RING_MAX := 12
const TEXT := Color("#2B2B2E")
const GRAPHITE := Color(0.17, 0.17, 0.18)
const SNAP := ClayJoin.SNAP
const PULL_TO := 0.65

var state := S.IDLE
var less_motion := false
var rig: CameraRig
var table: TableView
var entries: Array[Dictionary] = []
var picked: Dictionary = {}
var line: Array[Dictionary] = []        # Game.line: the chosen parents of the species that is played now, oldest first. Set before begin()
var line_seed := ""                     # that species' seed
var line_now: Dictionary = {}           # and the one that stands at the end of the line, as it is (the entry `current` of setup)

var _stop := false
var _t := 0.0
var _actors: Array[Dictionary] = []     # {view, entry, pos, target, yaw, y, lift, scale, speed, walk}
var _sel := -1
var _hover := -1
var _view: CreatureView                 # the chosen one, STAR detail
var _actor: Dictionary = {}
var _tokens: Array[Node3D] = []
var _held: Dictionary = {}              # the pull going on
var _busy := false
var _parts_off := 0
var _face := Vector3.ZERO              # where the chosen one looks while it is stripped (the camera, a little to the side)
var _stage := Vector3.ZERO              # where the chosen one stands, table space
var _right := Vector3.RIGHT             # screen right on the table plane during the strip
var _mouse := Vector2.ZERO
var _mouse_still := 0.0
var _last_mouse := Vector2.ZERO
var _drag_px := 0.0
var _roll_wait := 0.0
var _rock := 0.0
var _ball_pos := Vector3.ZERO
var _ball_heading := 0.0
var _ball_roll := false                 # the ball is being driven by the roll, not by actors
var _ball_hot := false
var _line_skip := false                 # a click or a key ends the walk of the ancestors
var _line_views: Array[CreatureView] = []

var _layer: CanvasLayer
var _main: Label
var _big: Label
var _name: Label
var _credits: VBoxContainer
var _back: Label
var _font: Font
var _font_medium: Font
var _say_tween: Tween


func setup(p_rig: CameraRig, p_table: TableView, made: Array, current: Dictionary) -> void:
	rig = p_rig
	table = p_table
	line_seed = str(current.get("seed", ""))
	line_now = current
	entries.clear()
	# those that carried a piece first, then the newest
	var carried: Array[Dictionary] = []
	var rest: Array[Dictionary] = []
	for k in range(made.size() - 1, -1, -1):
		var e: Dictionary = made[k]
		if int(e.get("home", 0)) >= Campaign.HEAVY:
			carried.append(e)
		else:
			rest.append(e)
	entries.append_array(carried)
	entries.append_array(rest)
	entries.resize(mini(entries.size(), RING_MAX))
	if entries.is_empty():
		var c := current.duplicate()
		if not c.has("seed"):
			c["seed"] = "start"
		if not c.has("key"):
			c["key"] = "3 000000 0,0,0"
		entries.append(c)


func _ready() -> void:
	position.y = Studio.TABLE_Y
	_font = load("res://assets/fonts/DMMono-Regular.ttf")
	_font_medium = load("res://assets/fonts/DMMono-Medium.ttf")
	_layer = CanvasLayer.new()
	_layer.layer = 6
	add_child(_layer)
	_main = _label(26, _font)
	_main.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_main.offset_top = -120.0
	_main.offset_bottom = -60.0
	_main.modulate.a = 0.0
	_layer.add_child(_main)
	_big = _label(40, _font_medium)
	_big.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_big.offset_top = 60.0
	_big.offset_bottom = 120.0
	_big.modulate.a = 0.0
	_layer.add_child(_big)
	_name = _label(22, _font)
	_name.modulate.a = 0.0
	_layer.add_child(_name)
	_credits = VBoxContainer.new()
	_credits.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_credits.offset_top = -250.0
	_credits.offset_bottom = -24.0
	_credits.alignment = BoxContainer.ALIGNMENT_END
	_credits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_credits.add_theme_constant_override("separation", 4)
	_credits.modulate.a = 0.0
	_layer.add_child(_credits)


func _label(px: int, font: Font) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _exit_tree() -> void:
	_stop = true


# ----------------------------------------------------------------------------------------------- the story

func begin() -> void:
	if state != S.IDLE:
		return
	_stop = false
	table.input_enabled = false
	if table.done < 5:
		table.build(5)
	table.clear_residents()
	table.hide_gift()
	table.say("")
	_run()


func _wait(t: float) -> bool:
	if _stop or not is_inside_tree():
		return false
	await get_tree().create_timer(t).timeout
	return not _stop and is_inside_tree()


func _run() -> void:
	# 1. one gap left
	state = S.INTRO
	_cam(Vector3.ZERO, 3.4, -20.0, 32.0, 2.5)
	_say("One gap left, and no island fits it.")
	if not await _wait(4.0): return
	# 2. the player chooses: a little further back, so that the whole ring is in the picture
	_cam_fit(-20.0, 34.0, 120.0, 860.0, 1.0, 1.4)
	_spawn_ring()
	_say("Pick one.")
	state = S.CHOOSE
	var idx: int = await _picked
	if _stop: return
	picked = entries[idx]
	chosen.emit(picked)
	# 3. it hops down in front of the camera and is stripped
	state = S.HOP
	_hop_forward(idx)
	_say("")
	if not await _wait(1.6): return
	var mask := Build.from_key(str(picked.get("key", ""))).mask
	state = S.STRIP
	if mask != 0:
		_say("It does not need these.")
		await _stripped
		if _stop: return
	# 4. the bare body eases into a true ball
	state = S.MORPH
	if not await _wait(0.8): return
	_say("")
	_morph_ball()
	if not await _wait(2.2): return
	# 5. now let it roll
	_say("Now let it roll.")
	_roll_wait = 0.0
	state = S.WAIT_ROLL
	await _picked
	if _stop: return
	# 6. the roll
	_say("")
	state = S.ROLL
	await _roll()
	if _stop: return
	# 7. ripple, the dashes go
	table.hide_round_gap(0.6)
	ball_in.emit()
	if not less_motion:
		_ripple()
	state = S.SETTLED
	if not await _wait(1.5): return
	_say_big("It was the missing piece.")
	# 8. the ones that came before walk past, if there were any
	if not line.is_empty():
		if not await _wait(1.2): return
		await _walk_line()
		if _stop: return
		if not await _wait(0.8): return
	else:
		if not await _wait(4.0): return
	# 9. credits, back to the table
	_show_credits()
	state = S.CREDITS


func _say(text: String) -> void:
	if _say_tween:
		_say_tween.kill()
	_say_tween = create_tween()
	if text == "":
		_say_tween.tween_property(_main, "modulate:a", 0.0, 0.25)
		return
	_main.text = text
	_say_tween.tween_property(_main, "modulate:a", 1.0, 0.3)


func _say_big(text: String) -> void:
	_big.text = text
	create_tween().tween_property(_big, "modulate:a", 1.0, 0.8)


## The whole table between two screen rows, so the words above and below it sit on the empty studio, not on clay.
func _cam_fit(yaw: float, pitch: float, top: float, bottom: float, height: float, time: float) -> void:
	if less_motion:
		PaperFade.run(self, func() -> void: table.fit_view(rig, yaw, pitch, top, bottom, height, 0.0), 0.25)
	else:
		table.fit_view(rig, yaw, pitch, top, bottom, height, time)


func _cam(centre_local: Vector3, size: float, yaw: float, pitch: float, time: float) -> void:
	var c := to_global(centre_local)
	if less_motion:
		PaperFade.run(self, func() -> void: rig.frame(c, size, yaw, pitch, 0.0), 0.25)
	else:
		rig.frame(c, size, yaw, pitch, time)


# ----------------------------------------------------------------------------------------------- the ring

func _spawn_ring() -> void:
	var n := entries.size()
	for k in n:
		var e := entries[k]
		var v := TableView.make_view(e)
		add_child(v)
		var a := TAU * (k + 0.5) / n + PI * 0.5
		var spot := Vector3(cos(a), 0.0, sin(a)) * RING
		var from := Vector3(cos(a), 0.0, sin(a)) * (TableShape.rim(a) + 1.1 + 0.15 * k)
		var act := {"view": v, "entry": e, "pos": from, "target": spot, "yaw": 0.0, "y": 0.0, "lift": 0.0, "scale": 0.45, "speed": 1.5, "walk": true, "ring": spot, "idx": k}
		if less_motion:
			act.pos = spot
		v.scale = Vector3.ONE * 0.45
		act.yaw = atan2(-(spot.x - from.x), -(spot.z - from.z))
		_actors.append(act)
	if n == 1:
		_sel = 0


func _hop_forward(idx: int) -> void:
	var a: Dictionary = _actors[idx]
	_actor = a
	# the herd-detail view is swapped for one with joints, same place
	var old: CreatureView = a.view
	var star := TableView.make_view(a.entry, CreatureView.Detail.STAR)
	star.kicked.connect(_on_kicked)
	add_child(star)
	a.view = star
	old.queue_free()
	_view = star
	# the stage: near the front of the table, parts to the right
	var yaw := 35.0
	var cam_dir := Vector3(sin(deg_to_rad(yaw)), 0.0, cos(deg_to_rad(yaw)))
	_right = Vector3(cos(deg_to_rad(yaw)), 0.0, -sin(deg_to_rad(yaw)))
	_stage = cam_dir * 1.7 - _right * 0.55
	a.target = _stage
	a.speed = 2.2
	a.walk = true
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void: a.scale = lerpf(0.45, 1.0, f), 0.0, 1.0, 1.1).set_trans(Tween.TRANS_SINE)
	_face = _stage + cam_dir * 6.0 - _right * 1.2
	_cam(_stage + _right * 1.25 + Vector3(0, 0.95, 0), 5.6, yaw, 17.0, 1.4)
	# the others walk to the far side of the table and watch from there, out of the way of both cameras
	var others: Array[Dictionary] = []
	for o: Dictionary in _actors:
		if o.idx != a.idx:
			others.append(o)
	var m := others.size()
	var centre_az := atan2(cam_dir.z, cam_dir.x) + PI + 0.55
	for k in m:
		var o: Dictionary = others[k]
		var ang := centre_az + (float(k) - (m - 1) * 0.5) * minf(0.6, 3.4 / maxf(m, 1.0))
		o.target = Vector3(cos(ang), 0.0, sin(ang)) * 1.75
		o.speed = 1.3
		o.walk = true


func _on_kicked(kind: String) -> void:
	TableSound.play("sfx_pull" if kind == "pull" else "sfx_press", 1.0, -4.0 if kind == "pull" else -5.0)


func _row_pos(k: int) -> Vector3:
	var p := _stage + _right * (0.95 + 0.3 * k)
	# in a row along the screen's right
	p.y = TableView.surface_y(Vector2(p.x, p.z))
	return p


# ----------------------------------------------------------------------------------------------- frame by frame

func _process(delta: float) -> void:
	if state == S.IDLE:
		return
	_t += delta
	var mouse := _mouse
	if mouse.distance_to(_last_mouse) > 1.0:
		_mouse_still = 0.0
	else:
		_mouse_still += delta
	_last_mouse = mouse
	var cam := get_viewport().get_camera_3d()
	var look_at_world := Vector3.INF
	if cam:
		look_at_world = cam.project_ray_origin(mouse) + cam.project_ray_normal(mouse) * 7.0 if _mouse_still < 3.0 else to_global(Vector3(0, 0.4, 0))
	for a: Dictionary in _actors:
		_move_actor(a, delta, look_at_world)
	if state == S.CHOOSE:
		_update_choose(cam, mouse)
	elif state == S.STRIP:
		_update_pull(delta)
	elif state == S.WAIT_ROLL:
		_roll_wait += delta
		if _roll_wait > 6.0 and not less_motion:
			_rock = sin((_roll_wait - 6.0) * 2.2) * 0.07 * clampf((_roll_wait - 6.0) / 1.5, 0.0, 1.0)
	if state >= S.SETTLED or state == S.WAIT_ROLL or state == S.ROLL or state == S.MORPH:
		_update_ball_label(cam, mouse)


func _move_actor(a: Dictionary, delta: float, look: Vector3) -> void:
	var v: CreatureView = a.view
	if not is_instance_valid(v):
		return
	if _ball_roll and a.idx == _actor.idx:
		return
	var to: Vector3 = a.target - a.pos
	to.y = 0.0
	var moved := 0.0
	if a.walk and to.length() > 0.03:
		var step := minf(to.length(), float(a.speed) * delta)
		a.pos += to.normalized() * step
		moved = step
		var want := atan2(-to.x, -to.z)
		a.yaw = lerp_angle(a.yaw, want, 1.0 - exp(-10.0 * delta))
	else:
		a.walk = false
		var d: Vector3 = Vector3.ZERO - a.pos      # standing still: face the gap
		if a.idx == _actor.get("idx", -1) and state >= S.HOP and state <= S.STRIP:
			d = _face - a.pos
		if d.length() > 0.05:
			a.yaw = lerp_angle(a.yaw, atan2(-d.x, -d.z), 1.0 - exp(-4.0 * delta))
	var gy := TableView.surface_y(Vector2(a.pos.x, a.pos.z))
	a.y = lerpf(a.y, gy, 1.0 - exp(-12.0 * delta))
	v.position = Vector3(a.pos.x, a.y + a.lift, a.pos.z)
	v.rotation.y = a.yaw
	v.scale = Vector3.ONE * float(a.scale)
	if a.idx == _actor.get("idx", -1) and state == S.WAIT_ROLL:
		v.rotation.z = _rock
		v.rotation.y = a.yaw
	v.pose({"dt": delta, "time": _t, "moved": moved, "speed": moved / maxf(delta, 0.001),
		"state": RunRecord.State.WALK if moved > 0.0 else RunRecord.State.WAIT})
	if look.is_finite():
		v.look_at_point(look)


# ---------------------------------------------------------------------------------------------- choosing

func _actor_at(screen: Vector2) -> int:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return -1
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	var best := -1
	var best_t := INF
	for k in _actors.size():
		var a: Dictionary = _actors[k]
		var c: Vector3 = to_global(a.pos + Vector3(0, a.y + 0.3, 0))
		var t := (c - o).dot(d)
		if t > 0.0 and (o + d * t).distance_to(c) < 0.45 and t < best_t:
			best_t = t
			best = k
	return best


func _update_choose(cam: Camera3D, mouse: Vector2) -> void:
	var h := _actor_at(mouse) if get_viewport().gui_get_hovered_control() == null else -1
	if h != _hover and h >= 0:
		TableSound.play("sfx_chirp", 1.0 + 0.1 * h, -12.0)
	_hover = h
	var show := _hover if _hover >= 0 else _sel
	for k in _actors.size():
		var a: Dictionary = _actors[k]
		a.lift = lerpf(a.lift, 0.06 if (k == show and not less_motion) else 0.0, 0.2)
	if show >= 0 and cam:
		var a: Dictionary = _actors[show]
		_name.text = str(a.entry.get("name", ""))
		var p := cam.unproject_position(to_global(a.pos + Vector3(0, a.y + 0.78, 0)))
		_name.size = Vector2(300, 30)
		_name.position = p - Vector2(150, 15)
		_name.modulate.a = 1.0
	else:
		_name.modulate.a = 0.0


func _update_ball_label(cam: Camera3D, mouse: Vector2) -> void:
	if cam == null or _view == null:
		return
	var c := to_global(_view.position + Vector3(0, 0.55 * _view.scale.y, 0))
	var o := cam.project_ray_origin(mouse)
	var d := cam.project_ray_normal(mouse)
	var t := (c - o).dot(d)
	var on := t > 0.0 and (o + d * t).distance_to(c) < 0.6 * _view.scale.y
	if state >= S.SETTLED:
		_name.text = str(picked.get("name", ""))
		var p := cam.unproject_position(c + Vector3(0, 0.95, 0))
		_name.size = Vector2(300, 30)
		_name.position = p - Vector2(150, 15)
		_name.modulate.a = lerpf(_name.modulate.a, 1.0 if on else 0.0, 0.25)
	_ball_hot = on


# ------------------------------------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = (event as InputEventMouse).position
	match state:
		S.CHOOSE:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				var h := _actor_at(event.position)
				if h >= 0:
					_pick(h)
			elif event is InputEventKey and event.pressed and not event.echo:
				var n := _actors.size()
				match event.keycode:
					KEY_LEFT, KEY_A:
						_sel = posmod(_sel - 1, n) if _sel >= 0 else 0
					KEY_RIGHT, KEY_D:
						_sel = posmod(_sel + 1, n) if _sel >= 0 else 0
					KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
						if _sel >= 0:
							_pick(_sel)
						elif n == 1:
							_pick(0)
		S.STRIP:
			_strip_input(event)
		S.WAIT_ROLL:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				if _ball_hot_at(event.position):
					_go_roll()
			elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and _ball_hot_at(event.position - event.relative * 3.0):
				# a drag from the ball towards the gap
				_drag_px += event.relative.length()
				if _drag_px > 40.0:
					_go_roll()
			elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				_go_roll()
		S.SETTLED:
			if (event is InputEventMouseButton and event.pressed) or (event is InputEventKey and event.pressed and not event.echo):
				_line_skip = true
		S.CREDITS:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				if _back and _back.get_global_rect().has_point(event.position):
					_finish()
			elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				_finish()
			elif event is InputEventMouseMotion and _back:
				_back.add_theme_color_override("font_color", GRAPHITE if _back.get_global_rect().has_point(event.position) else TEXT)


func _pick(i: int) -> void:
	if state != S.CHOOSE:
		return
	state = S.HOP
	for a: Dictionary in _actors:
		a.lift = 0.0
	_name.modulate.a = 0.0
	TableSound.play("sfx_press", 1.2, -10.0)
	_picked.emit(i)


func _go_roll() -> void:
	if state != S.WAIT_ROLL:
		return
	_rock = 0.0
	_view.rotation.z = 0.0
	_picked.emit(0)


func _ball_hot_at(screen: Vector2) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _view == null:
		return false
	var c := to_global(_view.position + Vector3(0, 0.55, 0))
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	var t := (c - o).dot(d)
	return t > 0.0 and (o + d * t).distance_to(c) < 0.62


# ------------------------------------------------------------------------------------------------ the strip

func _strip_input(event: InputEvent) -> void:
	if _view == null or _busy:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _held.is_empty():
			var h := _view.part_at(cam.project_ray_origin(mm.position), cam.project_ray_normal(mm.position))
			var g: int = h.gene if h.kind == "part" else -1
			if g != int(_held_hover):
				if int(_held_hover) >= 0:
					_view.glow(int(_held_hover), CreatureView.WARM, 0.0)
				_held_hover = g
				if g >= 0:
					_view.glow(g, CreatureView.WARM, 0.22)
		elif _held.mode == "drag":
			_drag_px += mm.relative.length()
			_held.screen = mm.position
			_drag_update(cam)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed and _held.is_empty():
			var h := _view.part_at(cam.project_ray_origin(mb.position), cam.project_ray_normal(mb.position))
			if h.kind == "part":
				_begin_pull(int(h.gene), int(h.slot), mb.position, cam)
		elif not mb.pressed and not _held.is_empty() and _held.mode == "drag":
			_release_pull()


var _held_hover := -1


func _begin_pull(gene: int, slot: int, screen: Vector2, cam: Camera3D) -> void:
	var slots := _view.slots_of(gene)
	_drag_px = 0.0
	_view.glow(gene, CreatureView.WARM, 0.0)
	_held_hover = -1
	if slots.is_empty():
		# shell and spikes come off whole, on a click
		_busy = true
		_unslotted(gene)
		return
	var outs := {}
	for s in slots:
		var j := _view.joint_slot(s)
		j.take(true)
		outs[s] = j.out
	var s0 := slot if slot in slots else slots[0]
	var j0 := _view.joint_slot(s0)
	var anchor_w := _view.body.global_transform * j0.anchor
	var plane := Plane(-cam.global_transform.basis.z, anchor_w)
	var hit: Variant = plane.intersects_ray(cam.project_ray_origin(screen), cam.project_ray_normal(screen))
	_held = {"gene": gene, "slots": slots, "s0": s0, "outs": outs, "plane": plane, "start": hit if hit != null else anchor_w,
		"mode": "drag", "d": 0.0, "vec": Vector3.ZERO, "screen": screen, "t": 0.0}


func _drag_update(cam: Camera3D) -> void:
	var hit: Variant = (_held.plane as Plane).intersects_ray(cam.project_ray_origin(_held.screen), cam.project_ray_normal(_held.screen))
	if hit == null:
		return
	var off_w: Vector3 = (hit as Vector3) - (_held.start as Vector3)
	var off := _view.body.global_transform.basis.inverse() * off_w
	if off.length() > 0.7:
		off = off.normalized() * 0.7
	_held.vec = off


func _release_pull() -> void:
	if _drag_px < 6.0 and float(_held.d) < 0.05:
		_held.mode = "auto"      # a click: it comes off by itself
		_held.t = 0.0
		return
	if _snapped():
		return
	_held.mode = "back"


func _snapped() -> bool:
	for s in _held.slots:
		if not _view.joint_slot(s).joined:
			return true
	return false


func _update_pull(delta: float) -> void:
	if _held.is_empty() or _view == null:
		return
	var slots: Array = _held.slots
	var vec := Vector3.ZERO
	var len := 0.0
	match _held.mode:
		"drag":
			vec = _held.vec
			len = vec.length()
		"auto":
			_held.t += delta
			var k := clampf(_held.t / 0.35, 0.0, 1.0)
			len = PULL_TO * k * k * k
			vec = (_held.outs[_held.s0] as Vector3) * len
		"back":
			_held.d = lerpf(_held.d, 0.0, 1.0 - exp(-14.0 * delta))
			len = _held.d
			vec = (_held.vec as Vector3).normalized() * len
			if len < 0.01:
				for s in slots:
					_view.away[s] = Vector3.ZERO
					_view.joint_slot(s).let_go(true)
				_held = {}
				return
	_held.d = len
	if _held.mode == "drag" or _held.mode == "auto":
		_held.vec = vec if _held.mode == "drag" else _held.vec
	for s in slots:
		_view.away[s] = vec if s == _held.s0 else (_held.outs[s] as Vector3) * len
	if _snapped() and _held.mode != "gone":
		_held.mode = "gone"
		_busy = true
		_finish_part(int(_held.gene), slots.duplicate(), _view.body.global_transform * (_view.joint_slot(_held.s0).anchor + _view.away[_held.s0]))


func _unslotted(gene: int) -> void:
	var from := _view.global_position + Vector3(0, 0.5, 0)
	var tw := create_tween()
	if gene == CreatureView.SHELL:
		tw.tween_method(func(k: float) -> void: _view.set_shell_amount(1.0 - k), 0.0, 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		tw.tween_method(func(k: float) -> void: _view.set_spike_amount(1.0 - k), 0.0, 1.0, 0.3)
	tw.tween_callback(func() -> void:
		TableSound.play("sfx_pull", 1.0, -4.0)
		_view.kick(-0.1)
		_finish_part(gene, [], from))


func _finish_part(gene: int, slots: Array, from_world: Vector3) -> void:
	if not slots.is_empty():
		TableSound.play("sfx_pull", 1.0, -4.0)
	# the part itself shrinks away while a copy flies to its place in the row
	var token := PartToken.make(gene, _view.looks)
	add_child(token)
	var from_local := to_local(from_world)
	var k := _tokens.size()
	var to := _row_pos(k)
	token.position = from_local
	token.scale = Vector3.ZERO
	_tokens.append(token)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(f: float) -> void:
		token.position = from_local.lerp(to, f) + Vector3(0, sin(f * PI) * 0.7, 0)
		token.scale = Vector3.ONE * (0.2 + 0.4 * minf(f * 3.0, 1.0)), 0.0, 1.0, 0.8).set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(f: float) -> void:
		_view.gscale[gene] = 1.0 - f
		for s in slots:
			_view.away[s] = _view.away[s] + Vector3(0, 0.02, 0), 0.0, 1.0, 0.3)
	tw.chain().tween_callback(func() -> void:
		var bit := 1 << gene
		_view.set_worn(_view.shown & ~bit)
		_view.gscale[gene] = 1.0
		if gene == CreatureView.SHELL:
			_view.set_shell_amount(1.0)
		if gene == CreatureView.SPIKES:
			_view.set_spike_amount(1.0)
		for s in slots:
			_view.away[s] = Vector3.ZERO
			_view.joint_slot(s).let_go(false)
		_view.looks.lid += 0.1
		_parts_off += 1
		_held = {}
		_busy = false
		_say("")
		part_off.emit(gene)
		TableSound.play("sfx_press", 0.9, -14.0)
		if _view.shown == 0:
			_stripped.emit())


# ---------------------------------------------------------------------------------------- ball and roll

func _morph_ball() -> void:
	var from: Array[Vector4] = []
	from.assign(_view.field.ball)
	var to: Array[Vector4] = []
	for k in 4:
		to.append(Vector4(float(TableView.BALL_FORM[k * 4]), float(TableView.BALL_FORM[k * 4 + 1]), float(TableView.BALL_FORM[k * 4 + 2]), float(TableView.BALL_FORM[k * 4 + 3])))
	var lump0 := _view.field.lump
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		var e := f * f * (3.0 - 2.0 * f)
		var cur: Array[Vector4] = []
		for k in 4:
			cur.append(from[k].lerp(to[k], e))
		_view.set_form(cur, false)
		for m in _view.kit.body_mats:
			m.set_shader_parameter("lump", lerpf(lump0, 0.008, e))
		_view.kit.field.lump = lerpf(lump0, 0.008, e), 0.0, 1.0, 1.6)
	var was := {}
	for m: ShaderMaterial in _view.kit.mats.values():
		if m != _view.kit.mats["eye"]:
			was[m] = [Color(m.get_shader_parameter("base_colour")), Color(m.get_shader_parameter("second_colour"))]
	var tw2 := create_tween()
	tw2.tween_method(func(f: float) -> void:
		for m: ShaderMaterial in was:
			m.set_shader_parameter("base_colour", (was[m][0] as Color).lerp(TableView.UNWORKED, f))
			m.set_shader_parameter("second_colour", (was[m][1] as Color).lerp(TableView.UNWORKED, f)), 0.0, 1.0, 2.0)
	var pat := create_tween()
	pat.tween_interval(1.9)
	pat.tween_callback(func() -> void: TableView.paint_bare(_view))


func _roll() -> void:
	_ball_roll = true
	var start := _actor.pos as Vector3
	var a0 := atan2(start.z, start.x)
	_cam_fit(-20.0, 38.0, 190.0, 860.0, 0.8, 1.6)
	TableSound.play("sfx_press", 0.8, -10.0)
	var path_time := 3.6
	var turns := 1.25
	var ground := TableShape.THICK + 0.04
	var prev := start
	var dirn := 1.0
	var ball := _view
	ball.scale = Vector3.ONE
	var tw := create_tween()
	if less_motion:
		ball.position = Vector3(0.0, TableView.BALL_SUNK, 0.0)
		_actor.scale = TableView.BALL_FIT
		_actor.lift = TableView.BALL_SUNK
		ball_in.emit()
		TableSound.play("sfx_home", 1.0, -7.0)
		_ball_roll = false
		_actor.pos = Vector3.ZERO
		_actor.target = Vector3.ZERO
		_actor.y = 0.0
		return
	tw.tween_method(func(s: float) -> void:
		var r := lerpf(1.5, 0.62, 1.0 - (1.0 - s) * (1.0 - s))
		var ang := a0 + dirn * TAU * turns * s
		var p := Vector3(cos(ang) * r, ground, sin(ang) * r)
		var blend := 1.0 - smoothstep(0.0, 0.18, s)
		var pos := p.lerp(Vector3(start.x, _actor.y, start.z), blend)
		var dv := pos - prev
		var moved := Vector2(dv.x, dv.z).length()
		if moved > 0.0001:
			_ball_heading = atan2(-dv.x, -dv.z)
		prev = pos
		ball.position = pos
		ball.rotation.y = lerp_angle(ball.rotation.y, _ball_heading, 0.3)
		ball.pose({"dt": 0.016, "time": _t, "moved": moved, "kind": "roll", "speed": moved / 0.016, "state": RunRecord.State.WALK}), 0.0, 1.0, path_time)
	await tw.finished
	if _stop: return
	# over the edge, down, up a little, settle
	var rim := Vector3(ball.position.x, 0.0, ball.position.z)
	var drop := create_tween()
	drop.tween_property(ball, "position", Vector3(rim.x * 0.5, ground * 0.5, rim.z * 0.5), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drop.tween_property(ball, "position", Vector3(0, TableView.BALL_SUNK - 0.04, 0), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	create_tween().tween_property(ball, "scale", Vector3.ONE * TableView.BALL_FIT, 0.35)
	drop.tween_callback(func() -> void:
		TableSound.play("sfx_press", 0.7, -5.0)
		ball.kick(-0.5))
	drop.tween_property(ball, "position:y", TableView.BALL_SUNK + 0.04, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	drop.tween_property(ball, "position:y", TableView.BALL_SUNK, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drop.tween_callback(func() -> void: TableSound.play("sfx_home", 1.0, -7.0))
	await drop.finished
	_actor.scale = TableView.BALL_FIT
	_actor.lift = TableView.BALL_SUNK
	_ball_roll = false
	_actor.pos = Vector3.ZERO
	_actor.target = Vector3.ZERO
	_actor.y = 0.0
	_actor.walk = false


func _ripple() -> void:
	for i in 5:
		var holder := table.piece_node(i)
		if holder == null:
			continue
		var delay := 0.13 * i
		var tw := create_tween()
		tw.tween_interval(delay)
		tw.tween_property(holder, "position:y", 0.04, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(holder, "position:y", 0.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for k in _actors.size():
		var a: Dictionary = _actors[k]
		if a.idx == _actor.idx:
			continue
		var ang := atan2(a.pos.z, a.pos.x)
		var piece := 0
		var best := 9.0
		for i in 5:
			var d := absf(wrapf(ang - TableShape.angle_of(i), -PI, PI))
			if d < best:
				best = d
				piece = i
		var tw := create_tween()
		tw.tween_interval(0.13 * piece + 0.1)
		tw.tween_method(func(f: float) -> void: a.lift = 0.16 * f, 0.0, 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_method(func(f: float) -> void: a.lift = 0.16 * (1.0 - f), 0.0, 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# ------------------------------------------------------------------------------------------------ the ones that came before

const LINE_R := 1.85                    # the row walks round the front of the table at this distance from the middle (kept inside the rim)
const LINE_SCALE := 0.3                 # the size of one when there are seven or fewer; more of them are smaller, so the row still fits the front of the table
const LINE_FACE := -20.0                # where the camera stands (degrees): those who stand still face it
const LINE_AZ_FROM := 165.0             # degrees on the table plan: from the screen's left ...
const LINE_AZ_TO := 55.0                # ... to its right
const LINE_MAX_S := 5.0                 # seconds the walk may take
const LINE_STAND_S := 2.5               # and how long they just stand there when motion is turned down


## The generations in order, oldest first, then the species as it ends up: {seed, key, balls, places, generation}.
func line_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in line:
		var d := e.duplicate(true)
		d["seed"] = line_seed
		out.append(d)
	if not out.is_empty():
		var now := line_now.duplicate(true)
		now["generation"] = int(out[-1].get("generation", 1)) + 1
		now["seed"] = line_seed
		out.append(now)
	return out


func _line_pos(az: float) -> Vector3:
	var r := minf(LINE_R, TableShape.rim(az) - 0.28)
	var p := Vector3(cos(az) * r, 0.0, sin(az) * r)
	p.y = TableView.surface_y(Vector2(p.x, p.z))
	return p


## The line of ancestors walks past in a row, generation 1 first, small. Ends by itself in LINE_MAX_S, or at a click or a key. With motion turned down they stand still.
func _walk_line() -> void:
	var row := line_entries()
	var n := row.size()
	if n < 2:
		return
	_line_skip = false
	_line_views.clear()
	for e in row:
		var v := TableView.make_view(e)
		v.scale = Vector3.ONE * 0.001
		add_child(v)
		_line_views.append(v)
	var a0 := deg_to_rad(LINE_AZ_FROM)
	var a1 := deg_to_rad(LINE_AZ_TO)
	var arc := (a0 - a1) * LINE_R
	var scale := minf(LINE_SCALE, 2.1 / float(n))
	var gap := scale * 1.5
	var total := arc + gap * float(n - 1)
	var speed := maxf(1.2, total / LINE_MAX_S)
	var dur := LINE_STAND_S if less_motion else total / speed
	if less_motion:
		for k in n:
			var az := (a0 + a1) * 0.5 + (float(k) - float(n - 1) * 0.5) * gap / LINE_R * -1.0
			var v := _line_views[k]
			v.position = _line_pos(az)
			v.rotation.y = atan2(-sin(deg_to_rad(LINE_FACE)), -cos(deg_to_rad(LINE_FACE)))
			v.scale = Vector3.ONE * scale
			v.pose({"dt": 0.0, "time": _t, "moved": 0.0, "speed": 0.0, "state": RunRecord.State.WAIT})
	var t := 0.0
	while t < dur and not _line_skip and not _stop:
		await get_tree().process_frame
		if _stop or not is_inside_tree():
			return
		var dt := get_process_delta_time()
		t += dt
		if less_motion:
			continue
		for k in n:
			var s := speed * t - float(k) * gap
			var v := _line_views[k]
			var on := s > 0.0 and s < arc
			v.visible = on
			if not on:
				continue
			var az := a0 - s / LINE_R
			v.position = _line_pos(az)
			v.rotation.y = atan2(-sin(az), cos(az))
			var grow := smoothstep(0.0, 0.35, s) * smoothstep(0.0, 0.35, arc - s)
			v.scale = Vector3.ONE * scale * maxf(grow, 0.001)
			v.pose({"dt": dt, "time": _t, "moved": speed * dt, "speed": speed, "state": RunRecord.State.WALK})
	for v in _line_views:
		if is_instance_valid(v):
			v.queue_free()
	_line_views.clear()


# ------------------------------------------------------------------------------------------------ credits

func _show_credits() -> void:
	var lines: Array[String] = ["Null Gene", "Made for the Digis brief, The Missing Piece"]
	if FileAccess.file_exists("res://assets/credits.txt"):
		var f := FileAccess.open("res://assets/credits.txt", FileAccess.READ)
		if f:
			for l in f.get_as_text().split("\n"):
				if l.strip_edges() != "":
					lines.append(l.strip_edges())
	for l in lines:
		var lab := _label(22, _font)
		lab.text = l
		_credits.add_child(lab)
	_back = _label(26, _font_medium)
	_back.text = "Back to the table"
	_back.mouse_filter = Control.MOUSE_FILTER_STOP
	_back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_credits.add_child(gap)
	_credits.add_child(_back)
	# the table pulls back so the words have paper to sit on
	_cam(Vector3(-0.27, 0.3, 0.75), 8.6, -20.0, 28.0, 2.0)
	create_tween().tween_property(_credits, "modulate:a", 1.0, 1.0)


func _finish() -> void:
	if state != S.CREDITS:
		return
	state = S.DONE
	var entry := picked.duplicate()
	PaperFade.run(self, func() -> void:
		table.set_ending_ball(entry)
		table.input_enabled = true
		table.frame_table(rig, 0.0)
		_clear_all(), 0.6)
	await get_tree().create_timer(0.7).timeout
	finished.emit()


func _clear_all() -> void:
	for a: Dictionary in _actors:
		if is_instance_valid(a.view):
			a.view.queue_free()
	_actors.clear()
	_view = null
	for t in _tokens:
		t.queue_free()
	_tokens.clear()
	_credits.modulate.a = 0.0
	_big.modulate.a = 0.0
	_main.modulate.a = 0.0
	_name.modulate.a = 0.0
	for c in _credits.get_children():
		c.queue_free()
