class_name WildEnding
extends Node3D
## The last nest is empty. Every generation of the run walks past the camera, oldest first, each with its name and one thing it brought.
## Then the newest one climbs into the nest, sits down, and is the missing piece.

signal over

const GAP := 0.9                         # air between two of them
const NEST_X := -6.6
const PACE := 1.15
const SHOWN := 14                       # so many walk; a longer line is thinned out evenly
const INK := Color("#2b2622")

var less_motion := false
var _studio: Studio
var _all: Array[FleshBody] = []
var _says: Array[String] = []
var _nest: GoalView
var _t := 0.0
var _stage := 0
var _big: Label
var _small: Label
var _jobs: Array[int] = []
var _flesh: Array = []
var _kins: Array[Kin] = []
var _cam_x := 0.0
var _named := -1


func begin(kins: Array[Kin], plan: RunPlan, studio: Studio) -> void:
	_studio = studio
	studio.close_up()
	position.y = Studio.TABLE_Y
	var n := mini(kins.size(), SHOWN)
	for i in n: _kins.append(kins[roundi(float(i) / maxi(n - 1, 1) * (kins.size() - 1))])
	_flesh.resize(n)
	for i in n:
		var k := _kins[i]
		_jobs.append(WorkerThreadPool.add_task(func() -> void: _flesh[i] = FleshBaker.bake(k.design, k.steps, k.branch, FleshBaker.HERD)))
		_says.append(_brought(k, _kins[i - 1] if i > 0 else null))
	_nest = GoalView.make(-1, plan.you.looks)
	_nest.position = Vector3(NEST_X, 0, 0)
	_nest.scale = Vector3.ONE * 1.35
	add_child(_nest)
	var ui := CanvasLayer.new()
	add_child(ui)
	_big = _label(ui, "BagelFatOne-Regular", 54, 0.76)
	_small = _label(ui, "DMMono-Medium", 22, 0.835)
	var c := studio.rig.camera
	c.fov = 28.0
	c.near = 0.05


static func _brought(k: Kin, was: Kin) -> String:
	if was == null: return "Generation 1. Two eyes and no plan."
	for g in Kin.COUNT:
		if k.step(g) > was.step(g): return "Generation %d. %s." % [k.generation, Kin.step_name(g, k.step(g), k.hunter_branch(g))]
	return "Generation %d. Changed nothing, and was happy." % k.generation


func _label(ui: Node, font: String, px: int, y: float) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", load("res://assets/fonts/%s.ttf" % font))
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.anchor_right = 1.0
	l.anchor_top = y
	l.anchor_bottom = y
	l.modulate.a = 0.0
	ui.add_child(l)
	return l


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	_nest.update(dt, less_motion)
	match _stage:
		0:
			for j in _jobs:
				if not WorkerThreadPool.is_task_completed(j): return
			for j in _jobs: WorkerThreadPool.wait_for_task_completion(j)
			_jobs.clear()
			var x := 4.0
			for i in _kins.size():
				var b := FleshBody.new()
				add_child(b)
				b.setup(_flesh[i], FleshBody.materials(_kins[i].looks, _kins[i].has(Kin.GLANDS, false)))
				b.size = 1.0
				b.yaw = PI * 0.5
				var half := 0.5 * _kins[i].design.length() + 0.35
				x += half
				b.at = Vector3(x, 0, 0)
				x += half + GAP
				_all.append(b)
			_stage = 1
			_t = 0.0
		1: _walk(dt)
		2: _sit(dt)
	_camera(dt)


func _walk(dt: float) -> void:
	var last := _all[_all.size() - 1]
	var near := -1
	var nd := 1.1
	for i in _all.size():
		var b := _all[i]
		b.vel = Vector2(-PACE, 0)
		b.at.x -= PACE * dt
		if absf(b.at.x + 0.2) < nd:
			nd = absf(b.at.x + 0.2)
			near = i
		if b.at.x < NEST_X + 0.6 and i < _all.size() - 1: b.visible = false
		b.step(dt)
	if near >= 0 and near != _named:
		_named = near
		_big.text = _kins[near].name
		_small.text = _says[near]
	var a := 1.0 if near >= 0 else 0.0
	_big.modulate.a = lerpf(_big.modulate.a, a, 1.0 - exp(-8.0 * dt))
	_small.modulate.a = _big.modulate.a
	if last.at.x < NEST_X + 1.9:
		_stage = 2
		_t = 0.0
		for i in _all.size() - 1: _all[i].visible = false


func _sit(dt: float) -> void:
	var b := _all[_all.size() - 1]
	var u := smoothstep(0.0, 1.6, _t)
	b.vel = Vector2(-PACE * (1.0 - u), 0)
	b.at = Vector3(NEST_X + 1.9 * (1.0 - u), 0.38 * u + 0.55 * sin(PI * u), 0)
	b.yaw = lerpf(PI * 0.5, 0.0, smoothstep(1.6, 2.6, _t)) + PI * smoothstep(1.6, 2.6, _t)
	b.crouch = smoothstep(2.2, 3.2, _t)
	b.wag = b.crouch
	_nest.hatch(clampf((_t - 3.0) / 1.6, 0.0, 1.0))                # nothing is missing any more: the dashes go
	b.step(dt)
	_big.modulate.a = move_toward(_big.modulate.a, 1.0 if _t > 3.6 else 0.0, dt * 2.0)
	_small.modulate.a = move_toward(_small.modulate.a, 1.0 if _t > 5.4 else 0.0, dt * 2.0)
	if _t > 3.2:
		_big.text = "Nothing was missing from the nest."
		_small.text = "It was waiting for %s." % _kins[_kins.size() - 1].name
	if _t > 14.0: _end()


func _camera(dt: float) -> void:
	var goal := 0.0
	if _stage >= 1 and not _all.is_empty(): goal = clampf(_all[_all.size() - 1].at.x, NEST_X, 0.0)
	_cam_x = lerpf(_cam_x, goal, 1.0 - exp(-2.5 * dt))
	var c := _studio.rig.camera
	c.global_position = Vector3(_cam_x - 0.8, Studio.TABLE_Y + 2.3, 9.6)
	c.look_at(Vector3(_cam_x, Studio.TABLE_Y + 0.35, 0))


func _end() -> void:
	if _stage == 3: return
	_stage = 3
	over.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _stage == 2 and _t > 4.0 and event.is_pressed() and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton): _end()
