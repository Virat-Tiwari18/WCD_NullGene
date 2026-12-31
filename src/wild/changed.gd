class_name Changed
extends Node3D
## A mutation is chosen by looking: three of your own animal stand in front of the planet, and each shows what has changed in it. The name stands
## under each one, the sentence comes for the one you point at. A click, 1 to 3, or left, right and A.
## setup() once; `picked(id)` comes a second after the choice, or -1 at once when there is nothing to choose. The camera is only read.

signal picked(id: int)

const WILD: Array[int] = [Odd.BURST, Odd.STICKY, Odd.QUICK, Odd.HOLLOW, Odd.LOUD, Odd.DULL, Odd.FAT]      # the ones the leader version knows
const SAYS := {Odd.BURST: "Bursts when it dies. The bird stays away for a while.", Odd.STICKY: "Holds on better in the wind, but is easier to bite.", Odd.QUICK: "Much faster, but hungry sooner.",
	Odd.HOLLOW: "Barely sinks in water. The wind pushes it further.", Odd.LOUD: "The pack hears it from much further away. So do the hunters.", Odd.DULL: "The stare burns it half as much, but it does not see as far.", Odd.FAT: "Lasts longer without food, but is slower."}
const ASK := "Your species has mutated. Click the one that lives on."
const ASK_PAD := "Your species has mutated. Choose the one that lives on with A."
const FAR := 3.3                        # metres from the camera
const APART := 0.96
const PATIENCE := 7.0

var less_motion := false
var pad := false                      # the hands are on a gamepad: set by the owner, then by whatever is used
var ids: Array[int] = []
var chosen := -1
var _on := -1
var _t := 0.0
var _left := 0.0
var _bank := FleshBank.new()
var _kin: Kin
var _acts: Array[Act] = []
var _ask: Label
var _line: Label
var _names: Array[Label] = []
var _keys: Array[Label] = []


class Act:
	var id := 0
	var pad := Vector3.ZERO              # the top of its ground
	var body: FleshBody
	var yaw := 0.0                       # looks at us, a little to the side
	var beat := -1
	var bits: Array[Dictionary] = []     # flying balls: {mi, v, age, life, r, fall}
	var things: Array[Node3D] = []
	var lift := 0.0                      # comes forward while it is looked at


func setup(cam: Camera3D, kin: Kin, p_ids: Array) -> void:
	_kin = kin
	ids.assign(p_ids)
	if ids.is_empty():
		(func() -> void: picked.emit(-1)).call_deferred()
		return
	_bank.want(kin)
	var right := cam.global_basis.x.normalized()
	var to_us := Vector3(cam.global_basis.z.x, 0.0, cam.global_basis.z.z).normalized()
	var mid := cam.global_position - cam.global_basis.z * FAR - cam.global_basis.y * 0.20
	var ui := CanvasLayer.new()
	ui.layer = 20
	add_child(ui)
	for k in ids.size():
		var a := Act.new()
		a.id = ids[k]
		var x := k - (ids.size() - 1) * 0.5
		a.pad = mid + right * x * APART + to_us * absf(x) * 0.12
		a.yaw = atan2(-to_us.x, -to_us.z) + [0.75, 0.75, -0.75][k]
		_acts.append(a)
		_ground(a)
		var at := cam.unproject_position(a.pad + to_us * 0.40).x / get_viewport().get_visible_rect().size.x
		_keys.append(_label(ui, str(k + 1), 22, Vector2(at, 0.815)))
		_names.append(_label(ui, str(Odd.ALL[a.id].name), 40, Vector2(at, 0.855), Ink.NAME))
	_line = _label(ui, "", 24, Vector2(0.5, 0.94))
	_ask = _label(ui, ASK_PAD if pad else ASK, 28, Vector2(0.5, 0.07))
	_line.modulate.a = 0.0
	_ask.modulate.a = 0.0


func _exit_tree() -> void:
	_bank.drain()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _label(ui: Node, text: String, px: int, at: Vector2, font := Ink.LINE) -> Label:
	var l := Label.new()
	l.text = text
	Ink.dress(l, px, font, "paper")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.anchor_left = at.x
	l.anchor_right = at.x
	l.anchor_top = at.y
	l.anchor_bottom = at.y
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ui.add_child(l)
	return l


# ------------------------------------------------------------------ what stands there

func _clay(colour: Color) -> ShaderMaterial:
	var m := Shaper._table_clay()
	m.set_shader_parameter("colour", colour)
	return m


func _put(mesh: Mesh, mat: Material, at: Vector3, a: Act = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	mi.global_position = at
	if a: a.things.append(mi)
	return mi


static func _ball(r := 1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = 2.0 * r
	return s


static func _air(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = colour
	return m


## A lump of land under each of them, and the things its change is about.
func _ground(a: Act) -> void:
	var land := _put(_ball(), _clay(Color("7fae58")), a.pad - Vector3(0, 0.13, 0), a)
	land.scale = Vector3(0.44, 0.13, 0.44)
	var under := _put(_ball(), _clay(Color("a9744c")), a.pad - Vector3(0, 0.20, 0), a)
	under.scale = Vector3(0.38, 0.20, 0.38)
	match a.id:
		Odd.HOLLOW:
			land.material_override = _clay(Color("3fa9b8"))
			for i in 9:
				var q := Vector2.from_angle(TAU * i / 9.0) * 0.41
				_put(_ball(0.065), _clay(Color("e9d7a8")), a.pad + Vector3(q.x, -0.07, q.y), a)
		Odd.FAT:
			for i in 5:
				var q := Vector2.from_angle(1.2 * i + 0.4) * 0.05
				_put(_ball(0.045), _clay(Color("d8473a")), a.pad + _ahead(a, 0.36) + Vector3(q.x, 0.02 + 0.05 * (i % 2), q.y), a)
		Odd.STICKY:
			for i in 7:
				var q := Vector2.from_angle(0.9 * i) * (0.10 + 0.03 * (i % 4))
				var goo := _put(_ball(), _clay(FleshBody.vivid(_kin.looks.base).lightened(0.15)), a.pad + Vector3(q.x, 0.0, q.y), a)
				goo.scale = Vector3(0.09, 0.022, 0.08)
		Odd.DULL:
			var cone := CylinderMesh.new()
			cone.top_radius = 0.05
			cone.bottom_radius = 0.40
			cone.height = 1.1
			cone.cap_top = false
			cone.cap_bottom = false
			_put(cone, _air(Color(1.0, 0.55, 0.2, 0.20)), a.pad + Vector3(0, 0.54, 0), a)
		Odd.BURST:
			var bird := BirdView.Clay.new()
			for s: float in [-1.0, 1.0]: bird.sausage([Vector3(0, 0, 0), Vector3(s * 0.09, 0.035, 0.01), Vector3(s * 0.19, 0.0, 0.05)], [0.026, 0.022, 0.006], Vector2(1.0, 0.45))
			bird.sausage([Vector3(0, 0, -0.07), Vector3(0, 0, 0.08)], [0.022, 0.012])
			_put(bird.mesh(), _clay(Color("3a3440")), a.pad + Vector3(0, 0.62, 0), a)
		Odd.LOUD:
			for i in 3:
				var ring := TorusMesh.new()
				ring.inner_radius = 0.90
				ring.outer_radius = 1.0
				_put(ring, _air(Color(Ink.PAPER, 0.0)), a.pad, a)


func _ahead(a: Act, far: float, turn := 0.0) -> Vector3:
	return Vector3(-sin(a.yaw + turn), 0, -cos(a.yaw + turn)) * far


func _bit(a: Act, colour: Color, at: Vector3, v: Vector3, r: float, life: float, fall := 5.0) -> void:
	a.bits.append({"mi": _put(_ball(), _clay(colour), at), "v": v, "age": 0.0, "life": life, "r": r, "fall": fall})


func _process(dt: float) -> void:
	if ids.is_empty(): return
	dt = minf(dt, 0.05)
	if _acts[0].body == null:
		if not _bank.ready(_kin): return
		for a in _acts: _wake(a)
	_t += dt
	for a in _acts: _act(a, dt)
	_words(dt)
	if chosen >= 0:
		_left -= dt
		if _left <= 0.0:
			set_process(false)
			picked.emit(ids[chosen])


func _wake(a: Act) -> void:
	var k := _kin.copy()
	k.odd |= 1 << a.id
	a.body = FleshBody.new()
	add_child(a.body)
	a.body.less_motion = less_motion
	a.body.setup(_bank.flesh(_kin), _bank.mats(_kin))
	a.body.skel.scale = k.figure()
	a.body.mi.set_instance_shader_parameter("tint", k.tint())
	a.body.size = 0.62 / maxf(_kin.design.length() + 0.5, 1.2)
	a.body.at = a.pad
	a.body.yaw = a.yaw


func _act(a: Act, dt: float) -> void:
	var b := a.body
	var t := _t + 0.6 * _acts.find(a)
	var mine := _acts.find(a)
	var alive := chosen < 0 or chosen == mine
	a.lift = move_toward(a.lift, 1.0 if _on == mine and chosen < 0 else 0.0, dt * 5.0)
	b.at = a.pad
	b.yaw = a.yaw
	b.vel = Vector2.ZERO
	var size := 0.62 / maxf(_kin.design.length() + 0.5, 1.2) * (1.0 + 0.10 * a.lift)
	var soft := 0.4 if less_motion else 1.0
	if alive and chosen < 0:
		match a.id:
			Odd.QUICK:
				var w := 6.4 * soft
				var c := Vector2.from_angle(-t * w) * 0.17
				b.at = a.pad + Vector3(c.x, 0, c.y)
				var way := Vector2(sin(-t * w), -cos(-t * w))
				b.yaw = atan2(-way.x, -way.y)
				b.vel = way * w * 0.17 * 1.5
				if _beat(a, t, 0.16): _bit(a, Color("d9c7a4"), b.at - Vector3(way.x, -0.02, way.y) * 0.14, Vector3(-way.x * 0.5, 0.35, -way.y * 0.5), 0.028, 0.45, 1.0)
			Odd.HOLLOW:
				b.swim = 1.0
				b.at.y = a.pad.y - 0.02 + 0.05 * sin(t * 2.2) * soft
			Odd.LOUD:
				if _beat(a, t, 1.7): b.speak(0.8)
				var u := fposmod(t, 1.7) / 1.7
				var from := b.mouth_at()
				for i in 3:
					var ring := a.things[2 + i] as MeshInstance3D
					var q := clampf(u * 1.9 - 0.22 * i, 0.0, 1.0)
					ring.global_position = from + _ahead(a, 0.10 + 0.30 * q)
					ring.basis = Basis(Vector3.UP, a.yaw) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3.ONE * (0.06 + 0.26 * q))
					(ring.material_override as StandardMaterial3D).albedo_color.a = 0.85 * sin(PI * q)
			Odd.STICKY:
				b.crouch = 0.35 + 0.25 * sin(t * 1.3)
				var wind := Vector3(cos(a.yaw), 0, -sin(a.yaw))
				if _beat(a, t, 0.13): _bit(a, Color("f4efe2"), a.pad - wind * 0.55 + Vector3(0, 0.05 + 0.40 * fposmod(t * 7.3, 1.0), 0) + _ahead(a, 0.3 * sin(t * 31.0)), wind * 2.4, 0.016, 0.46, 0.0)
				if fposmod(t, 2.6) < dt: b.flinch(Vector2(-wind.x, -wind.z), 0.7)
			Odd.BURST:
				var u := fposmod(t, 3.4) / 3.4
				var bird := a.things[2]
				if u < 0.72:
					size *= 1.0 + 0.30 * pow(u / 0.72, 2.0)
					var r := TAU * u * 1.6
					bird.global_position = a.pad + Vector3(cos(r) * 0.26, 0.66 + 0.03 * sin(t * 9.0), sin(r) * 0.26)
					bird.rotation.y = -r + PI
					bird.scale = Vector3.ONE * clampf(u * 8.0, 0.01, 1.0)
				else:
					var away := (u - 0.72) / 0.28
					bird.global_position += Vector3(0.7, 0.9, -0.4) * dt * 1.6
					bird.scale = Vector3.ONE * maxf(1.0 - away * 1.6, 0.01)
					size *= lerpf(0.55, 1.0, clampf(away * 1.5, 0.0, 1.0))
				if _beat(a, t + 3.4 * 0.28, 3.4) and t > 1.0:
					for i in 12: _bit(a, FleshBody.vivid(_kin.looks.base), a.pad + Vector3(0, 0.2, 0), Vector3(cos(i * 0.9 + 0.3), 0.9 + 0.35 * (i % 3), sin(i * 0.9 + 0.3)) * 0.9, 0.03 + 0.008 * (i % 3), 0.8)
			Odd.DULL:
				b.chew = 0.0
				(a.things[2].get("material_override") as StandardMaterial3D).albedo_color.a = 0.20 + 0.05 * sin(t * 3.0)
				if _beat(a, t, 0.22): _bit(a, Color("ff9a3c"), a.pad + Vector3(0.05 * sin(t * 9.0), 0.36, 0.05 * cos(t * 7.0)), Vector3(sin(t * 5.0), 0.8, cos(t * 5.0)) * 0.55, 0.02, 0.5, 2.0)
				b.wag = 0.6
			Odd.FAT:
				b.chew = 1.0
				b.wag = 0.5
	elif alive:
		b.swim = 0.0
		b.chew = 0.0
		b.wag = 1.0
		var u := 1.0 - _left / 1.1
		b.air = absf(sin(TAU * u)) * 0.16
		size *= 1.10
	else:
		b.limp = move_toward(b.limp, 1.0, dt * 1.6)
		size *= 1.0 - 0.5 * b.limp
		for q in a.things.slice(2): q.scale = q.scale * (1.0 - 0.1 * b.limp)
	b.size = size
	b.step(dt)
	for i in range(a.bits.size() - 1, -1, -1):
		var q := a.bits[i]
		q.age = float(q.age) + dt
		q.v = (q.v as Vector3) - Vector3(0, float(q.fall), 0) * dt
		var mi: MeshInstance3D = q.mi
		mi.position += (q.v as Vector3) * dt
		mi.scale = Vector3.ONE * float(q.r) * clampf((1.0 - float(q.age) / float(q.life)) * 3.0, 0.01, 1.0)
		if float(q.age) >= float(q.life):
			mi.queue_free()
			a.bits.remove_at(i)


## True once every `every` seconds.
func _beat(a: Act, t: float, every: float) -> bool:
	var n := int(t / every)
	if n == a.beat: return false
	a.beat = n
	return true


# ------------------------------------------------------------------ choosing

func _words(dt: float) -> void:
	_ask.modulate.a = move_toward(_ask.modulate.a, 1.0 if _t > PATIENCE and _on < 0 and chosen < 0 else 0.0, dt * 3.0)
	_line.modulate.a = move_toward(_line.modulate.a, 1.0 if _on >= 0 and chosen < 0 else 0.0, dt * 6.0)


func _to(k: int) -> void:
	if k == _on or chosen >= 0 or _names.is_empty(): return
	_on = k
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if k >= 0 else Input.CURSOR_ARROW)
	for i in _names.size(): Ink.dress(_names[i], 40, Ink.NAME, "ink" if i == k else "paper")
	if k < 0: return
	_line.text = SAYS[ids[k]]
	if _acts[k].body: _acts[k].body.poke(2.0)
	Sfx.play_varied("press", -14.0)


func choose(k: int) -> void:
	if chosen >= 0 or k < 0 or k >= ids.size() or _acts[k].body == null: return
	_to(k)
	chosen = k
	_left = 1.1
	Sfx.play("home", 1.1, -8.0)


func _over(at: Vector2) -> int:
	var view := get_viewport().get_visible_rect().size
	if at.y < view.y * 0.25: return -1
	for k in _names.size():
		if absf(_names[k].anchor_left * view.x - at.x) < view.x * 0.13: return k
	return -1


func _unhandled_input(event: InputEvent) -> void:
	if ids.is_empty(): return
	if event is InputEventJoypadButton or event is InputEventKey or event is InputEventMouseButton:
		pad = event is InputEventJoypadButton
		if _ask: _ask.text = ASK_PAD if pad else ASK
	if event is InputEventMouseMotion: _to(_over(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: choose(_over(event.position))
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode < KEY_1 + ids.size(): choose(event.keycode - KEY_1)
	elif event.is_action_pressed("ui_left"): _to(posmod(_on - 1, ids.size()) if _on >= 0 else 0)
	elif event.is_action_pressed("ui_right"): _to(posmod(_on + 1, ids.size()))
	elif event.is_action_pressed("ui_accept"):
		if _on >= 0: choose(_on)
		else: _to(0)
