class_name WildEnding
extends Node3D
## The last nest is empty. Every generation of the run walks past the camera, oldest first, each with its name and one thing it brought.
## Then the newest one climbs into the nest, sits down, and is the missing piece. Last the name of the game, whole, with its letter in your clay,
## what the run has cost, and who made what.

signal over

const GAP := 0.9                         # air between two of them
const NEST_X := -6.6
const PACE := 1.15
const CARD := 9.5                        # seconds in the nest before the name of the game comes
const SHOWN := 14                       # so many walk; a longer line is thinned out evenly
const INK := Ink.INK
const BY := "A game by Virat Tiwari for the Winter Capstone Project"
const WITH := "Digis and IITGN"
const LICENCES := "Licences are in the folder beside the game."
const THANKS := [
	"Made with Godot and Blender",
	"AI models: Qwen-Image 2.1 for textures, Stable Audio 3 Small for sound, ACE-Step 1.5 for music",
	"Code written with AI",
	"Fonts: Bagel Fat One, DM Mono (SIL Open Font License)",
	"Godot Engine (MIT License)",
	"Inspired by Spore",
]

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
var _word: Word
var _thanks: VBoxContainer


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
	_small = _label(ui, "DMMono-Medium", 26, 0.835)
	_make_thanks(ui)
	_word = Word.new()
	_word.clay = FleshBody.vivid(plan.you.looks.base)
	_word.set_anchors_preset(Control.PRESET_FULL_RECT)
	_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_word)
	var c := studio.rig.camera
	c.fov = 28.0
	c.near = 0.05


## Who made it, for what, and with what: one block under the nest.
func _make_thanks(ui: Node) -> void:
	_thanks = VBoxContainer.new()
	_thanks.anchor_right = 1.0
	_thanks.anchor_top = 0.70
	_thanks.anchor_bottom = 0.70
	_thanks.add_theme_constant_override("separation", 2)
	_thanks.modulate.a = 0.0
	ui.add_child(_thanks)
	for row: Array in [[BY, 34, Ink.NAME], [WITH, 26, Ink.LINE]]:
		var l := Ink.dress(Label.new(), row[1], row[2])
		l.text = row[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_thanks.add_child(l)
	var gap := Control.new()
	gap.custom_minimum_size.y = 14.0
	_thanks.add_child(gap)
	for t: String in THANKS:
		var l := Ink.dress(Label.new(), 22)
		l.text = t
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_thanks.add_child(l)


static func _brought(k: Kin, was: Kin) -> String:
	if was == null: return "Generation 1"
	for g in Kin.COUNT:
		if k.step(g) > was.step(g): return "Generation %d: %s" % [k.generation, Kin.step_name(g, k.step(g), k.hunter_branch(g))]
	return "Generation %d" % k.generation


func _label(ui: Node, font: String, px: int, y: float) -> Label:
	var l := Label.new()
	Ink.dress(l, px, font)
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
				b.skel.scale = _kins[i].figure()
				b.mi.set_instance_shader_parameter("tint", _kins[i].tint())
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
		2, 3: _sit(dt)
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
	b.yaw = lerpf(PI * 0.5, PI - 0.7, smoothstep(1.6, 2.6, _t))        # half turned, so that an eye is always seen
	b.crouch = smoothstep(2.2, 3.2, _t)
	b.wag = b.crouch
	_nest.hatch(clampf((_t - 3.0) / 1.6, 0.0, 1.0))                # nothing is missing any more: the dashes go
	b.step(dt)
	_big.modulate.a = move_toward(_big.modulate.a, 1.0 if _t > 3.6 else 0.0, dt * 2.0)
	_small.modulate.a = move_toward(_small.modulate.a, 1.0 if _t > 5.4 else 0.0, dt * 2.0)
	if _t > 3.2:
		_big.text = "You were the missing piece"
		_small.text = "The last nest was waiting for the %s." % _kins[_kins.size() - 1].name
	var over_it := smoothstep(0.0, 0.8, _t - CARD)
	_big.modulate.a *= 1.0 - over_it
	_small.modulate.a *= 1.0 - over_it
	_word.come(_t - CARD - 0.6, less_motion)
	_thanks.modulate.a = smoothstep(2.0, 2.9, _t - CARD)
	if _t > CARD + 45.0: _end()


func _camera(dt: float) -> void:
	var goal := 0.0
	if _stage >= 1 and not _all.is_empty(): goal = clampf(_all[_all.size() - 1].at.x, NEST_X, 0.0)
	_cam_x = lerpf(_cam_x, goal, 1.0 - exp(-2.5 * dt))
	var c := _studio.rig.camera
	var back := smoothstep(-0.6, 1.4, _t - CARD)          # a step back and a look up, so the name has the sky and nobody's face
	c.global_position = Vector3(_cam_x - 0.8, Studio.TABLE_Y + 2.3 + 0.2 * back, 9.6 + 2.6 * back)
	c.look_at(Vector3(_cam_x, Studio.TABLE_Y + 0.35 + 0.4 * back, 0))


func _end() -> void:
	if _stage == 3: return
	_stage = 3
	over.emit()


func _unhandled_input(event: InputEvent) -> void:
	# during the walk a key brings on the last of them
	if _stage == 1 and _t >= 2.0 and event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		var far := _all[_all.size() - 1].at.x - 1.0
		if far > 0.0:
			for b in _all: b.at.x -= far
		return
	if _stage != 2 or _t < 4.0 or not event.is_pressed() or event.is_echo(): return
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton): return
	if _t < CARD: _t = CARD                                # first the name, then the way out
	elif _t > CARD + 2.0: _end()


## "Null Gene", whole: the letters stand there, and the missing one comes in from the right as it did on the title.
class Word extends Control:
	const TEXT := "Null Gene"
	const MISSING := 6
	const SIZE := 150
	var clay := Color.WHITE
	var font: Font = load("res://assets/fonts/BagelFatOne-Regular.ttf")
	var _a := 0.0
	var _in := 0.0

	func come(t: float, calm: bool) -> void:
		_a = smoothstep(0.0, 0.6, t)
		var u := clampf((t - 0.9) / 0.5, 0.0, 1.0)
		_in = (1.0 if u > 0.0 else 0.0) if calm else 1.0 + 2.7 * pow(u - 1.0, 3.0) + 1.7 * pow(u - 1.0, 2.0)
		if t > 0.0: queue_redraw()

	func _draw() -> void:
		if _a <= 0.0: return
		var px := roundi(SIZE * minf(size.x / 1920.0, size.y / 1080.0))
		var x := (size.x - font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) * 0.5
		var y := size.y * 0.21
		for k in TEXT.length():
			var at := Vector2(x + font.get_string_size(TEXT.substr(0, k), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, y)
			if k == MISSING: Ink.letter(self, font, at + Vector2((1.0 - _in) * size.x * 0.6, 0), TEXT[k], px, clay, _a)
			else: Ink.write(self, font, TEXT[k], at, px, INK, _a, 0.0, false)
