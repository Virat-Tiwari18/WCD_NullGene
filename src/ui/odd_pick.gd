class_name OddPick
extends Node3D
## The choice of an oddity, on the empty table: three of your own side by side, each acting out what the line picked up,
## its name and its price under it. No boxes, no icons, no numbers. The one you pick hops forward and the other two walk off.
##
## Use:  var p := OddPick.new(); parent.add_child(p); p.setup(studio.rig, looks, build, balls, Odd.offer(...), less_motion); p.begin()
## `picked(id)` comes once, 1 s after the choice; free the node after it. The camera belongs to this node from begin() to picked.
## The caller hides the table's own things. Keys 1 2 3, Left/Right and Enter, or the mouse.

signal picked(id: int)

enum S { IDLE, CHOOSE, LEAVE, DONE }

const TEXT := Color("#2B2B2E")
const HALO := Color("#E7E3DB")
const LIGHT := 0.70                     # the ink of the others while one is hovered (still 4.5:1 on the paper)
const SPACING := 2.75                   # metres between the three
const VIEW_WIDTH := 8.6                 # metres across a 16:9 screen
const EYE_HEIGHT := 0.75                # the camera looks this far above the table, so the feet sit under the middle
const PITCH := 16.0
const LEAVE_TIME := 1.0
const TURN: Array[float] = [0.28, 0.14, -0.28]     # each turns a little to the middle; PI faces the camera
const CRUMB := Color("#C98E4A")

var state := S.IDLE
var less_motion := false
var manual_time := false                # tests: the clock only moves through step()
var rig: CameraRig
var looks: Looks
var build: Build
var balls: Array = []
var options: Array[int] = []

var _actors: Array[Actor] = []
var _t := 0.0
var _leave_t := 0.0
var _chosen := -1
var _hover := -1
var _key_sel := -1
var _mouse := Vector2.INF
var _by_keys := false
var _was_locked := false
var _was_zoom := Vector2.ZERO           # the camera's zoom limits before this took it
var _layer: CanvasLayer
var _title: Label
var _font: Font
var _font_medium: Font


## One of the three, with whatever it needs for its act.
class Actor:
	var id := 0
	var at := Vector3.ZERO              # its place on the table
	var holder: Node3D                  # moves for the hop, the step back and the walk off; everything of this actor hangs on it
	var view: CreatureView
	var size := 1.0                     # how big it is drawn
	var friends: Array[CreatureView] = []
	var props: Array[MeshInstance3D] = []
	var t := 0.0
	var name_label: Label
	var line_label: Label
	var yaw := PI                       # where it faces when nothing turns it
	var hop := 9.0                      # seconds since the hover began
	var back := 0.0                     # 0..1, stepped back for another one
	var warm := 0.0
	var side := 0.0                     # -1 or 1: the way it walks off
	var beat := 0                       # for the things that happen once a cycle
	# the pose of this frame, filled by the act
	var pos := Vector3.ZERO
	var roll := 0.0                     # tilt about the camera's axis, + = head to the left
	var pitch := 0.0                    # + = head towards the camera
	var turn := PI
	var scl := Vector3.ONE
	var walk := 0.0                     # metres per second of walking on the spot
	var lids := 0.0
	var wide := 0.0
	var look := Vector3.INF             # world point to look at, INF = straight ahead
	var sink := 0.0                     # lifts or lowers the whole animal while it is tipped over

	func neutral() -> void:
		pos = Vector3.ZERO
		roll = 0.0
		pitch = 0.0
		turn = yaw
		scl = Vector3.ONE
		walk = 0.0
		lids = 0.0
		wide = 0.0
		look = Vector3.INF
		sink = 0.0


func setup(p_rig: CameraRig, p_looks: Looks, p_build: Build, p_balls: Array, p_options: Array[int], p_less_motion := false) -> void:
	rig = p_rig
	looks = p_looks
	build = p_build
	balls = p_balls
	options.assign(p_options.slice(0, 3))
	less_motion = p_less_motion


func _ready() -> void:
	position.y = Studio.TABLE_Y
	_font = load("res://assets/fonts/DMMono-Regular.ttf")
	_font_medium = load("res://assets/fonts/DMMono-Medium.ttf")
	_layer = CanvasLayer.new()
	_layer.layer = 6
	add_child(_layer)


func begin(title := "Something in them has changed. Pick one.") -> void:
	if state != S.IDLE or rig == null or options.is_empty():
		return
	state = S.CHOOSE
	_t = 0.0
	_title = _label(title, 26, _font)
	var n := options.size()
	for k in n:
		_actors.append(_make_actor(k, options[k], (k - (n - 1) * 0.5) * SPACING))
	_was_locked = rig.locked
	rig.locked = true
	_was_zoom = Vector2(rig._dist_min, rig._dist_max)
	rig.frame(to_global(Vector3(0.0, EYE_HEIGHT, 0.0)), VIEW_WIDTH, 0.0, PITCH, 0.0 if less_motion else 0.8)
	step(0.0)


func _exit_tree() -> void:
	_cursor(false)
	if state == S.CHOOSE or state == S.LEAVE:
		_give_back()


func _give_back() -> void:
	if is_instance_valid(rig):
		rig.locked = _was_locked
		rig._dist_min = _was_zoom.x
		rig._dist_max = _was_zoom.y


func _cursor(hand: bool) -> void:
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if hand else Input.CURSOR_ARROW)


func _label(text: String, px: int, font: Font) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", TEXT)
	l.add_theme_color_override("font_outline_color", Color(HALO, 0.8))
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_constant_override("line_spacing", 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = text
	l.modulate.a = 0.0
	_layer.add_child(l)
	return l


## Words into rows of at most `most` characters, evened out so no word is left alone at the end.
static func rows_of(text: String, most := 24) -> String:
	var out := _fill(text, most)
	for narrow in range(most - 1, 11, -1):
		var next := _fill(text, narrow)
		if next.size() > out.size():
			break
		out = next
	return "\n".join(out)


static func _fill(text: String, most: int) -> PackedStringArray:
	var rows: PackedStringArray = []
	var row := ""
	for w in text.split(" ", false):
		if row != "" and row.length() + 1 + w.length() > most:
			rows.append(row)
			row = w
		else:
			row = w if row == "" else row + " " + w
	if row != "":
		rows.append(row)
	return rows


# ----------------------------------------------------------------------------------------------- making the three

func _make_actor(k: int, id: int, x: float) -> Actor:
	var a := Actor.new()
	a.id = id
	a.at = Vector3(x, 0.0, 0.0)
	a.yaw = PI + TURN[k % 3]
	a.t = [0.0, 1.1, 2.3][k % 3]
	a.holder = Node3D.new()
	a.holder.position = a.at
	add_child(a.holder)
	var form := _balls_of(balls)
	if id == Odd.FAT:
		if form.is_empty():
			form = BodyField.REST.duplicate()
		for i in 4:
			form[i] = Vector4(form[i].x, form[i].y, form[i].z * 1.24, form[i].w * 1.14)
	a.view = _creature(a, looks, CreatureView.Detail.STAR, form)
	a.view.look_range = 40.0
	match id:
		Odd.BURST:
			for i in 14:
				a.props.append(_thing(a.holder, _clay(looks.base if i % 3 else looks.second), 100 + i, 0.09))
			if build.mask & Species.EYES:
				for i in 2:
					var e := MeshInstance3D.new()
					e.mesh = SpeciesKit.eyeball_mesh()
					e.material_override = a.view.kit.mats["eye"]
					a.holder.add_child(e)
					a.props.append(e)
		Odd.STICKY:
			a.size = 0.78
			a.friends.append(_friend(a, 3, CreatureView.Detail.HERD))
			var neck := MeshInstance3D.new()
			neck.mesh = _neck_mesh()
			neck.material_override = _clay(looks.base)
			a.holder.add_child(neck)
			a.props.append(neck)
		Odd.QUICK:
			for i in 10:
				a.props.append(_thing(a.holder, _clay(Color("#C9BCA6")), 200 + i))
		Odd.LOUD:
			a.props.append(_thing(a.view.body, _clay(Color("#3B1D22")), 7, 0.03))       # the mouth
			a.props.append(_thing(a.view.body, _clay(Color("#C4616B")), 8, 0.05))       # the tongue
			for i in 12:
				a.props.append(_thing(a.holder, _clay(looks.second if i % 2 else looks.base), 300 + i))
		Odd.NOSE:
			var nose := MeshInstance3D.new()
			nose.mesh = SpeciesKit.tube_mesh()
			nose.material_override = a.view.kit.mats["tube"]
			nose.custom_aabb = SpeciesKit.BIG
			a.view.body.add_child(nose)
			a.props.append(nose)
			a.props.append(_thing(a.view.body, _clay(looks.base.darkened(0.28)), 9, 0.06))
			a.props.append(_thing(a.holder, _clay(CRUMB), 11, 0.3))
		Odd.BROOD:
			a.size = 0.84
			for i in 3:
				a.friends.append(_friend(a, i + 1, CreatureView.Detail.HERD))
		Odd.SLEEP:
			a.props.append(_thing(a.holder, _clay(Color("#C5DCE4")), 13, 0.04))          # the bubble
	var info: Dictionary = Odd.ALL[id]
	a.name_label = _label(info.name, 34, _font_medium)
	a.line_label = _label(rows_of(info.line), 22, _font)
	return a


static func _balls_of(flat: Array) -> Array[Vector4]:
	var out: Array[Vector4] = []
	if flat.size() == 16:
		for i in 4:
			out.append(Vector4(float(flat[i * 4]), float(flat[i * 4 + 1]), float(flat[i * 4 + 2]), float(flat[i * 4 + 3])))
	return out


func _creature(a: Actor, l: Looks, detail: CreatureView.Detail, form: Array[Vector4]) -> CreatureView:
	var v := CreatureView.new()
	a.holder.add_child(v)
	v.setup(build, l, detail)
	if not form.is_empty():
		v.set_form(form)
	return v


## Another of the same species, not quite the same.
func _friend(a: Actor, i: int, detail: CreatureView.Detail) -> CreatureView:
	var text := "%s:odd" % looks.seed_text
	return _creature(a, looks.vary(text, i, build.mask), detail, _balls_of(Looks.vary_balls(text, i, balls, build.form)))


# ----------------------------------------------------------------------------------------------- small clay things

static var _lumps := {}
static var _neck: ArrayMesh


func _clay(colour: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SpeciesKit.SHADERS + "clay_part.gdshader")
	m.set_shader_parameter("tex_clay", load("res://assets/textures/tex_clay.png"))
	m.set_shader_parameter("base_colour", colour)
	m.set_shader_parameter("second_colour", colour)
	return m


func _thing(parent: Node3D, mat: Material, seed_no: int, rough := 0.18) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = _lump(seed_no, rough)
	m.material_override = mat
	m.visible = false
	parent.add_child(m)
	return m


## A thumb-made ball of radius 1.
static func _lump(seed_no: int, rough: float) -> ArrayMesh:
	var key := "%d/%.2f" % [seed_no % 6, rough]
	if _lumps.has(key):
		return _lumps[key]
	var ico := BodyField.icosphere(3)
	var dirs: PackedVector3Array = ico[0]
	var v := PackedVector3Array()
	var p := float(seed_no % 6) * 1.7
	for q in dirs:
		var bump := sin(q.x * 3.1 + p) * sin(q.y * 2.7 + p * 2.0) + sin(q.z * 4.3 - p) * 0.5
		v.append(q * (1.0 + rough * bump))
	var mesh := _smooth_mesh(v, ico[1])
	_lumps[key] = mesh
	return mesh


## A rope of clay with a thin waist, along X from -0.5 to 0.5, radius 1 at the ends.
static func _neck_mesh() -> ArrayMesh:
	if _neck != null:
		return _neck
	const RINGS := 17
	const AROUND := 16
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in RINGS:
		var u := float(i) / (RINGS - 1)
		var r := 1.0 - 0.55 * sin(PI * u) + 0.05 * sin(u * 17.0)
		for k in AROUND:
			var g := TAU * k / AROUND
			v.append(Vector3(u - 0.5, cos(g) * r, sin(g) * r))
	for i in RINGS - 1:
		for k in AROUND:
			var q := i * AROUND + k
			var w := i * AROUND + (k + 1) % AROUND
			idx.append_array([q, q + AROUND, w, w, q + AROUND, w + AROUND])
	_neck = _smooth_mesh(v, idx)
	return _neck


## Vertices and triangles into a mesh with smooth normals and black vertex colour (no second colour, no crease shade).
static func _smooth_mesh(v: PackedVector3Array, idx: PackedInt32Array) -> ArrayMesh:
	var n := PackedVector3Array()
	n.resize(v.size())
	for t in range(0, idx.size(), 3):
		var a := idx[t]
		var b := idx[t + 1]
		var c := idx[t + 2]
		var face := (v[c] - v[a]).cross(v[b] - v[a])
		n[a] += face
		n[b] += face
		n[c] += face
	for i in n.size():
		n[i] = n[i].normalized()
	var cols := PackedColorArray()
	cols.resize(v.size())
	cols.fill(Color(0, 0, 0, 1))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Show a thing at `at` (its parent's space), `r` big.
static func _put(m: MeshInstance3D, at: Vector3, r: float, stretch := Vector3.ONE) -> void:
	m.visible = r > 0.004
	if m.visible:
		m.transform = Transform3D(Basis.from_scale(stretch * r), at)


# ----------------------------------------------------------------------------------------------- choosing

## 0, 1 or 2. Only the first call counts.
func choose(k: int) -> void:
	if state != S.CHOOSE or k < 0 or k >= _actors.size():
		return
	state = S.LEAVE
	_chosen = k
	_leave_t = 0.0
	_hover = -1
	_cursor(false)
	Sfx.play("sfx_press", 1.2, -10.0)
	for i in _actors.size():
		var a := _actors[i]
		a.side = -1.0 if i < k else 1.0
		for p in a.props:                                  # the act is over; the sticky pair stays stuck
			if not (a.id == Odd.STICKY):
				p.visible = false
		a.view.visible = true
		a.view.glow(-1, CreatureView.WARM, 0.0)
		a.warm = 0.0


func _input_ready() -> bool:
	return state == S.CHOOSE and (_t > 0.4 or manual_time)          # a click that ended the island must not pick


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = (event as InputEventMouseMotion).position
		_by_keys = false
	if state != S.CHOOSE:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse = mb.position
			_by_keys = false
			var k := actor_at(mb.position)
			if k >= 0 and _input_ready():
				choose(k)
				get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var n := _actors.size()
		var used := true
		match (event as InputEventKey).keycode:
			KEY_1, KEY_KP_1:
				if _input_ready(): choose(0)
			KEY_2, KEY_KP_2:
				if _input_ready(): choose(1)
			KEY_3, KEY_KP_3:
				if _input_ready(): choose(2)
			KEY_LEFT:
				_key_sel = posmod(_key_sel - 1, n) if _key_sel >= 0 else n - 1
				_by_keys = true
			KEY_RIGHT:
				_key_sel = posmod(_key_sel + 1, n) if _key_sel >= 0 else 0
				_by_keys = true
			KEY_ENTER, KEY_KP_ENTER:
				if _hover >= 0 and _input_ready(): choose(_hover)
			_:
				used = false
		if used:
			get_viewport().set_input_as_handled()


## Which of the three is under a screen point: its whole column, from over its head to under its words.
func actor_at(screen: Vector2) -> int:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not screen.is_finite():
		return -1
	for k in _actors.size():
		var a := _actors[k]
		var foot := cam.unproject_position(to_global(a.at))
		var half := foot.distance_to(cam.unproject_position(to_global(a.at + Vector3(SPACING * 0.48, 0.0, 0.0))))
		var low := a.line_label.position.y + a.line_label.get_minimum_size().y
		if absf(screen.x - foot.x) < half and screen.y > foot.y - half * 1.5 and screen.y < low + 12.0:
			return k
	return -1


# ----------------------------------------------------------------------------------------------- the frame

func _process(delta: float) -> void:
	if not manual_time:
		step(minf(delta, 0.05))


func step(dt: float) -> void:
	if state == S.IDLE or state == S.DONE:
		return
	_t += dt
	var cam := get_viewport().get_camera_3d()
	if state == S.CHOOSE:
		var h := _key_sel if _by_keys else actor_at(_mouse)
		if h != _hover:
			_hover = h
			if h >= 0:
				_actors[h].hop = 0.0
				Sfx.play("sfx_chirp", 1.0 + 0.1 * h, -12.0)
			_cursor(h >= 0 and not _by_keys)
	else:
		_leave_t += dt

	var shout := 0.0                         # how hard the loud one is shouting, and from where
	var shout_x := 0.0
	for a in _actors:
		a.t += dt
		if state == S.CHOOSE:
			a.neutral()
			call("_act_" + _ACTS[a.id], a, dt, cam)
			if a.id == Odd.LOUD:
				shout = _loud_level(a)
				shout_x = a.at.x
	for i in _actors.size():
		var a := _actors[i]
		if state == S.CHOOSE:
			if shout > 0.0 and a.id != Odd.LOUD:
				_shaken(a, shout, signf(a.at.x - shout_x))
			_hovered(a, i, dt, cam)
		else:
			_leaving(a, i, dt, cam)
		_apply(a, dt)
		_after(a, cam)
	_words(dt, cam)
	if state == S.LEAVE and _leave_t >= LEAVE_TIME:
		state = S.DONE
		_give_back()
		picked.emit(options[_chosen])


## The one under the cursor looks at you and hops once; the others give it room.
func _hovered(a: Actor, i: int, dt: float, cam: Camera3D) -> void:
	a.hop += dt
	a.back = lerpf(a.back, 1.0 if _hover >= 0 and i != _hover else 0.0, 1.0 - exp(-dt * 9.0))
	var at := a.at + Vector3(0.0, 0.0, -0.40 * a.back)
	if i == _hover:
		if less_motion:
			a.scl *= 1.05
		elif a.hop < 0.42:
			at.y += 0.24 * _arc(a.hop / 0.42)
		if cam:
			a.look = cam.global_position
	a.holder.position = at


func _leaving(a: Actor, i: int, dt: float, cam: Camera3D) -> void:
	var k := 1.0 - exp(-dt * 16.0)                       # out of the act and back to standing
	a.pos = a.pos.lerp(Vector3.ZERO, k)
	a.roll = lerpf(a.roll, 0.0, k)
	a.pitch = lerpf(a.pitch, 0.0, k)
	a.scl = a.scl.lerp(Vector3.ONE, k)
	a.sink = lerpf(a.sink, 0.0, k)
	a.lids = 0.0
	a.wide = 0.0
	a.walk = 0.0
	if i == _chosen:
		a.turn = lerp_angle(a.turn, PI, k * 0.6)
		var u := clampf(_leave_t / 0.5, 0.0, 1.0)
		var at := a.at + Vector3(0.0, 0.0, 0.55 * _ease(u))
		if not less_motion:
			at.y += 0.42 * _arc(u)
			var land := _bell(_leave_t, 0.5, 0.75)
			a.scl *= Vector3(1.0 + 0.16 * land, 1.0 - 0.2 * land, 1.0 + 0.16 * land)
		a.holder.position = at
		if cam:
			a.look = cam.global_position
	else:
		var dir := Vector3(a.side, 0.0, -0.45).normalized()
		var want := atan2(-dir.x, -dir.z)
		a.turn = lerp_angle(a.turn, want, 1.0 - exp(-dt * 14.0))
		var speed := 4.6 * _ease(clampf((_leave_t - 0.12) / 0.3, 0.0, 1.0))
		a.holder.position += dir * speed * dt
		a.walk = speed * 0.55
		a.look = Vector3.INF
		for n in a.friends.size():
			var f := a.friends[n]
			f.rotation = Vector3(0.0, a.turn, 0.0)
			f.pose({"dt": dt, "time": _t + n, "moved": speed * dt / maxf(f.scale.x, 0.1), "speed": speed})


func _apply(a: Actor, dt: float) -> void:
	var v := a.view
	var tip := Basis(Vector3.BACK, a.roll) * Basis(Vector3.RIGHT, a.pitch)
	var mid := Vector3(0.0, v.kit.height * a.size, 0.0)              # tipping turns it about its middle, not its feet
	v.transform = Transform3D(tip * Basis(Vector3.UP, a.turn) * Basis.from_scale(a.scl * a.size), a.pos + mid - tip * mid + Vector3(0.0, a.sink, 0.0))
	v.lid_add = a.lids
	v.wide = a.wide
	if a.look.is_finite():
		v.look_at_point(a.look)
	else:
		v.look_at_point(v.global_transform * Vector3(0.0, 0.5, -5.0))
	v.pose({"dt": maxf(dt, 0.001), "time": a.t, "moved": a.walk * dt, "speed": a.walk, "state": RunRecord.State.WALK if a.walk > 0.0 else RunRecord.State.WAIT})


## What hangs on the body has to be placed after the pose.
func _after(a: Actor, cam: Camera3D) -> void:
	if state != S.CHOOSE:
		if a.id == Odd.STICKY:
			_stretch_neck(a)
		return
	match a.id:
		Odd.STICKY: _stretch_neck(a)
		Odd.LOUD: _mouth(a)
		Odd.NOSE: _nose(a)
		Odd.SLEEP: _bubble(a)
		Odd.BURST: _eyes_left(a, cam)


func _words(dt: float, cam: Camera3D) -> void:
	if cam == null:
		return
	var came := 1.0 if less_motion else clampf((_t - 0.45) / 0.4, 0.0, 1.0)
	if manual_time and _t > 0.85:
		came = 1.0
	var gone := clampf(1.0 - _leave_t / 0.3, 0.0, 1.0)
	_title.size = Vector2(get_viewport().get_visible_rect().size.x, 0.0)
	_title.position = Vector2(0.0, 58.0)
	_title.modulate.a = came * gone
	for i in _actors.size():
		var a := _actors[i]
		var p := cam.unproject_position(to_global(a.at + Vector3(0.0, 0.0, 1.0)))
		var ink := 1.0 if _hover < 0 or _hover == i else LIGHT
		if state != S.CHOOSE:
			ink = 1.0 if i == _chosen else gone
		var alpha := lerpf(a.name_label.modulate.a, came * ink, 1.0 - exp(-maxf(dt, 0.001) * 14.0))
		if manual_time:
			alpha = came * ink
		var width := 460.0
		a.name_label.size = Vector2(width, 0.0)
		a.name_label.position = Vector2(p.x - width * 0.5, p.y + 14.0)
		a.line_label.size = Vector2(width, 0.0)
		a.line_label.position = Vector2(p.x - width * 0.5, p.y + 14.0 + a.name_label.get_minimum_size().y + 6.0)
		a.name_label.modulate.a = alpha
		a.line_label.modulate.a = alpha


# ----------------------------------------------------------------------------------------------- the acts

const _ACTS: Array[String] = ["burst", "sticky", "rubber", "quick", "hollow", "loud", "dull", "second", "nose", "fat", "brood", "sleep"]


static func _ease(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


static func _seg(u: float, a: float, b: float) -> float:
	return clampf((u - a) / (b - a), 0.0, 1.0)


static func _arc(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return 4.0 * c * (1.0 - c)


## One swell from 0 to 1 and back between a and b.
static func _bell(u: float, a: float, b: float) -> float:
	return sin(PI * _seg(u, a, b)) if u > a and u < b else 0.0


## Swells and shakes, pops into drops, the drops run back together. Two eyes lie there watching.
func _act_burst(a: Actor, _dt: float, _cam: Camera3D) -> void:
	var u := fposmod(a.t / 3.4, 1.0)
	var swell := _ease(_seg(u, 0.0, 0.40)) if u < 0.42 else 0.0
	var popped := u >= 0.42 and u < 0.84
	a.view.visible = not popped
	var k := 0.2 if less_motion else 0.48
	a.scl = Vector3(1.0 + k * swell, 1.0 + k * 0.7 * swell, 1.0 + k * 0.45 * swell)
	a.wide = swell
	a.lids = -0.3 * swell
	if not less_motion:
		a.pos.x = sin(a.t * 47.0) * 0.035 * swell * swell
	if u >= 0.84:
		var back := _ease(_seg(u, 0.84, 0.97))
		var over := 0.0 if less_motion else 0.18 * _bell(u, 0.90, 1.0)
		a.scl = Vector3.ONE * lerpf(0.3, 1.0, back)
		a.scl *= Vector3(1.0 + over, 1.0 - over, 1.0 + over)
		a.lids = 1.4 * (1.0 - back)
	var warm := 0.28 * swell * swell
	if absf(warm - a.warm) > 0.004:
		a.warm = warm
		a.view.glow(-1, CreatureView.WARM, warm)
	var middle := a.view.kit.height
	for i in 14:
		var m := a.props[i]
		if not popped:
			m.visible = false
			continue
		var g := TAU * i / 14.0 + 0.3 * sin(i * 5.0)
		var far := 0.55 + 0.55 * fposmod(i * 0.618, 1.0)
		var r := 0.11 + 0.09 * fposmod(i * 0.382, 1.0)
		var land := Vector3(cos(g) * far, r * 0.35, sin(g) * far * 0.6)
		var f := _seg(u, 0.42, 0.58)
		var home := _ease(_seg(u, 0.72, 0.84))
		var at := Vector3(0.0, middle, 0.0).lerp(land, _ease(f) if less_motion else f)
		if not less_motion:
			at.y += _arc(f) * (0.45 + 0.5 * fposmod(i * 0.77, 1.0))
		var flat := Vector3(1.45, 0.42, 1.45) if f >= 1.0 else Vector3(0.85, 1.25, 0.85)
		flat = flat.lerp(Vector3.ONE, home)
		at = at.lerp(Vector3(0.0, middle * 0.6, 0.0), home)
		_put(m, at, r, flat)


## The two eyes that are left when it pops: they fly, land in front and look at you.
func _eyes_left(a: Actor, cam: Camera3D) -> void:
	if a.props.size() < 16:
		return
	var u := fposmod(a.t / 3.4, 1.0)
	var popped := u >= 0.42 and u < 0.84
	for i in 2:
		var e := a.props[14 + i]
		e.visible = popped
		if not popped:
			continue
		var side := -1.0 if i == 0 else 1.0
		var r := 0.17
		var f := _seg(u, 0.42, 0.60)
		var from := Vector3(side * 0.2, a.view.kit.height + 0.35, 0.3)
		var at := from.lerp(Vector3(side * (0.22 + 0.05 * i), r, 0.55 + 0.1 * i), f)
		if not less_motion:
			at.y += _arc(f) * 0.55 + 0.16 * _bell(u, 0.60, 0.68)
		at = at.lerp(Vector3(side * 0.18, a.view.kit.height + 0.3, 0.35), _ease(_seg(u, 0.74, 0.84)))
		e.transform = Transform3D(Basis.from_scale(Vector3.ONE * r), at)
		if cam:
			var to := (cam.global_position - e.global_position).normalized()
			e.set_instance_shader_parameter("look", Vector4(to.x, to.y, to.z, CreatureView.PUPIL_COS))


## Two of them stuck together: they strain apart, hold, and snap back.
func _act_sticky(a: Actor, dt: float, _cam: Camera3D) -> void:
	var u := fposmod(a.t / 2.8, 1.0)
	var pull := _ease(_seg(u, 0.05, 0.60)) * (1.0 - _seg(u, 0.72, 0.80) * _seg(u, 0.72, 0.80))
	var bump := 0.0 if less_motion else _bell(u, 0.79, 0.93)
	var strain := clampf((pull - 0.7) / 0.3, 0.0, 1.0)
	var far := 0.46 + (0.16 if less_motion else 0.36) * pull
	if not less_motion:
		far += 0.035 * sin(a.t * 26.0) * strain
	var squash := Vector3(1.0 - 0.14 * bump, 1.0 + 0.10 * bump, 1.0)
	a.pos.x = -far
	a.roll = 0.22 * pull
	a.turn = PI - 0.45 + 0.85 * (1.0 - pull) * 0.4
	a.scl = squash
	a.lids = 0.9 * strain
	a.walk = 0.9 if u < 0.72 and u > 0.1 else 0.0
	var f := a.friends[0]
	var tip := Basis(Vector3.BACK, -0.22 * pull)
	var mid := Vector3(0.0, f.kit.height * a.size, 0.0)
	var turn := PI + 0.45 - 0.85 * (1.0 - pull) * 0.4
	f.transform = Transform3D(tip * Basis(Vector3.UP, turn) * Basis.from_scale(squash * a.size), Vector3(far, 0.0, 0.0) + mid - tip * mid)
	f.lid_add = a.lids
	f.pose({"dt": maxf(dt, 0.001), "time": a.t + 1.3, "moved": a.walk * dt, "speed": a.walk,
		"state": RunRecord.State.WALK if a.walk > 0.0 else RunRecord.State.WAIT})


func _stretch_neck(a: Actor) -> void:
	var f := a.friends[0]
	var from := a.holder.to_local(a.view.body.global_position)
	var to := a.holder.to_local(f.body.global_position)
	var way := to - from
	var long := way.length()
	var x := way / maxf(long, 0.001)
	var y := Vector3.BACK.cross(x).normalized()
	var thin := clampf(0.92 / maxf(long, 0.5), 0.45, 1.0)
	var r := 0.30 * thin
	var neck := a.props[0]
	neck.visible = true
	neck.transform = Transform3D(Basis(x * long * 0.82, y * r, x.cross(y) * r), (from + to) * 0.5 + Vector3(0.0, -0.06, 0.0))


## Drops, bounces, bounces lower, gathers itself and springs up again.
func _act_rubber(a: Actor, _dt: float, _cam: Camera3D) -> void:
	if less_motion:
		var s := sin(a.t * 3.0)
		a.scl = Vector3(1.0 + 0.09 * s, 1.0 - 0.15 * s, 1.0 + 0.09 * s)
		return
	var u := fposmod(a.t / 2.4, 1.0)
	var squash := _bell(u, 0.0, 0.22) * 0.38 + _bell(u, 0.56, 0.66) * 0.45 + _bell(u, 0.84, 0.90) * 0.25 + _bell(u, 0.95, 1.0) * 0.1
	var air := _arc(_seg(u, 0.20, 0.58)) * 1.0 + _arc(_seg(u, 0.64, 0.86)) * 0.42 + _arc(_seg(u, 0.89, 0.96)) * 0.12
	var stretch := _bell(u, 0.18, 0.34) * 0.22 + _bell(u, 0.46, 0.58) * 0.18
	a.pos.y = air
	a.scl = Vector3(1.0 + 0.7 * squash - 0.4 * stretch, 1.0 - squash + stretch, 1.0 + 0.7 * squash - 0.4 * stretch)
	a.roll = 0.22 * sin(TAU * _seg(u, 0.20, 0.58))
	a.wide = clampf(air, 0.0, 1.0)
	a.lids = 1.6 * clampf(squash * 2.0, 0.0, 1.0)


## Legs going like mad on the spot, then across and back before you can follow.
func _act_quick(a: Actor, _dt: float, _cam: Camera3D) -> void:
	const RIGHT := -PI * 0.5 - 0.38        # facing screen right, a little to the camera
	const LEFT := PI * 0.5 + 0.38
	var u := fposmod(a.t / 3.0, 1.0)
	var x := 0.0
	var facing := RIGHT
	var zip := 0.0
	if not less_motion:
		x = 0.62 * _ease(_seg(u, 0.42, 0.50)) - 1.24 * _ease(_seg(u, 0.57, 0.66)) + 0.62 * _ease(_seg(u, 0.80, 0.88))
		zip = _bell(u, 0.42, 0.50) + _bell(u, 0.57, 0.66) + _bell(u, 0.80, 0.88)
		facing = lerp_angle(RIGHT, LEFT, _ease(_seg(u, 0.51, 0.57)))
		facing = lerp_angle(facing, RIGHT, _ease(_seg(u, 0.69, 0.76)))
	var dir := signf(-sin(facing))
	a.turn = facing
	a.pos.x = x
	a.walk = 1.1 if less_motion else 3.2
	a.roll = -0.20 * dir * (0.3 if less_motion else 1.0)
	a.scl = Vector3(1.0 - 0.14 * zip, 1.0 - 0.16 * zip, 1.0 + 0.42 * zip)
	a.wide = 0.8
	for i in a.props.size():
		var life := fposmod(a.t * (0.9 if less_motion else 2.1) + i * 0.1, 1.0)
		var back := 0.45 + life * (0.45 if less_motion else 0.95)
		var at := Vector3(x - dir * back, 0.06 + _arc(life) * (0.12 + 0.22 * fposmod(i * 0.618, 1.0)), 0.18 * sin(i * 3.7) + 0.1)
		_put(a.props[i], at, (0.035 + 0.05 * fposmod(i * 0.382, 1.0)) * (1.0 - life))


## Lets go of the table, drifts up, looks down at it and sinks back.
func _act_hollow(a: Actor, _dt: float, _cam: Camera3D) -> void:
	var u := fposmod(a.t / 3.9, 1.0)
	var up := _ease(_seg(u, 0.06, 0.40)) - _ease(_seg(u, 0.60, 0.94))
	var high := 0.28 if less_motion else 0.80
	a.pos = Vector3(sin(a.t * 1.6) * 0.14 * up, high * up + (0.0 if less_motion else 0.05 * sin(a.t * 3.1) * up), 0.0)
	a.roll = (0.05 if less_motion else 0.22) * sin(a.t * 2.2) * up
	a.scl = Vector3.ONE * (1.0 + 0.08 * up)
	a.wide = up
	var land := 0.0 if less_motion else _bell(u, 0.93, 1.0)
	a.scl *= Vector3(1.0 + 0.08 * land, 1.0 - 0.1 * land, 1.0 + 0.08 * land)
	if up > 0.4:
		a.look = a.view.global_position + Vector3(0.0, -2.0, 1.2)


func _loud_level(a: Actor) -> float:
	var u := fposmod(a.t / 3.0, 1.0)
	return _ease(_seg(u, 0.30, 0.38)) * (1.0 - _ease(_seg(u, 0.70, 0.80)))


## Takes a breath, opens wide and lets it out: crumbs fly and the other two shake.
func _act_loud(a: Actor, _dt: float, _cam: Camera3D) -> void:
	var u := fposmod(a.t / 3.0, 1.0)
	var out := _loud_level(a)
	var breath := _ease(_seg(u, 0.0, 0.28)) * (1.0 - _ease(_seg(u, 0.28, 0.36)))
	var k := 0.4 if less_motion else 1.0
	a.scl = Vector3(1.0 - 0.04 * breath * k + 0.14 * out * k, 1.0 + 0.16 * breath * k - 0.04 * out * k, 1.0 + 0.10 * out * k)
	a.pitch = (-0.16 * breath + 0.10 * out) * k
	if not less_motion:
		a.pos.x = sin(a.t * 63.0) * 0.03 * out
	a.lids = 1.5 * out
	a.turn = PI + 0.05


func _shaken(a: Actor, shout: float, away: float) -> void:
	if less_motion:
		a.roll += -0.06 * away * shout
		return
	a.pos.x += (sin(a.t * 58.0) * 0.05 + away * 0.12) * shout
	a.roll += -0.20 * away * shout + 0.05 * sin(a.t * 47.0) * shout
	a.scl *= Vector3(1.0 + 0.06 * shout, 1.0 - 0.10 * shout, 1.0 + 0.06 * shout)
	a.lids = maxf(a.lids, 1.7 * shout)


func _mouth(a: Actor) -> void:
	var out := _loud_level(a)
	var field := a.view.field
	var q := Vector3(0.0, -0.26, -1.0).normalized()
	var p := field.skin(q)
	var n := field.grad(p).normalized()
	if n.z > 0.0:
		n = -n
	var x := n.cross(Vector3.UP).normalized()
	var basis := Basis(x, x.cross(n), -n)
	var open := 0.035 + 0.235 * out
	var mouth := a.props[0]
	mouth.visible = true
	mouth.transform = Transform3D(basis * Basis.from_scale(Vector3(0.17 + 0.11 * out, open, 0.11)), p - n * 0.05)
	var tongue := a.props[1]
	tongue.visible = out > 0.3
	tongue.transform = Transform3D(basis * Basis.from_scale(Vector3(0.16, 0.07, 0.09) * out), p + n * 0.015 - basis.y * open * 0.52)
	# the noise, as crumbs thrown out of the mouth
	var from := a.holder.to_local(a.view.body.global_transform * (p + n * 0.1))
	for i in 12:
		var life := fposmod(a.t * (1.0 if less_motion else 2.2) + i / 12.0, 1.0)
		var g := PI * (i + 0.5) / 12.0              # a fan over the top and the sides
		var way := Vector3(cos(g) * 1.25, sin(g) * 0.75 - 0.1, 0.35)
		var at := from + way * (0.42 + 0.80 * life)
		_put(a.props[2 + i], at, (0.0 if out < 0.5 else 0.07 * (1.0 - life * 0.7)) * out, Vector3(1.0, 0.8, 1.0))


## Goes grey, stops, and stares at you. One slow blink. The colour comes back.
func _act_dull(a: Actor, _dt: float, cam: Camera3D) -> void:
	var u := fposmod(a.t / 4.4, 1.0)
	var grey := _ease(_seg(u, 0.14, 0.34)) * (1.0 - _ease(_seg(u, 0.90, 1.0)))
	_paint(a.view.kit, grey)
	a.turn = lerp_angle(a.yaw, PI, grey)
	a.scl = Vector3(1.0 + 0.07 * grey, 1.0 - 0.11 * grey, 1.0 + 0.07 * grey)
	a.wide = grey
	a.lids = 2.6 * _bell(u, 0.62, 0.76)
	if grey > 0.3:
		if cam:
			a.look = cam.global_position
		a.view._blink_t = 0.0                  # no quick blinking while it stares
	else:
		a.look = a.view.global_position + Vector3(sin(a.t * 2.3) * 3.0, 0.8, 4.0)


## The species' colours, pulled towards a flat grey clay.
func _paint(kit: SpeciesKit, grey: float) -> void:
	var flat := Color("#8B8884")
	for n in kit.mats:
		if n == "eye":
			continue
		var m: ShaderMaterial = kit.mats[n]
		var base: Color = kit.looks.second if n == "spike" else kit.looks.base
		var second := kit.looks.second
		if n == "body" and kit.looks.pattern >= Fossils.SKIN_PATTERN:
			second = Looks.mark(kit.looks.base, kit.looks.second)
		m.set_shader_parameter("base_colour", base.lerp(flat, grey))
		m.set_shader_parameter("second_colour", second.lerp(flat.darkened(0.08), grey))


## Keels over on its back, lies there, and is up again.
func _act_second(a: Actor, _dt: float, _cam: Camera3D) -> void:
	var u := fposmod(a.t / 3.3, 1.0)
	a.turn = PI + 0.12
	var down := _seg(u, 0.14, 0.26)
	var up := _ease(_seg(u, 0.66, 0.78))
	var flat := down * down * (1.0 - up)
	if less_motion:
		var s := _ease(_seg(u, 0.14, 0.34)) * (1.0 - _ease(_seg(u, 0.64, 0.84)))
		a.scl = Vector3(1.0 + 0.34 * s, 1.0 - 0.56 * s, 1.0 + 0.34 * s)
		a.lids = 2.6 * s
		a.sink = 0.0
		return
	a.roll = 0.12 * sin(u * 90.0) * _bell(u, 0.0, 0.14) + 1.52 * flat
	a.pos.x = -0.12 * flat
	var lie := maxf(-a.view.kit.low * 0.95, 0.42)
	a.sink = (lie - a.view.kit.height) * flat
	var thud := _bell(u, 0.26, 0.36)
	var crouch := _bell(u, 0.60, 0.68)
	var land := _bell(u, 0.78, 0.88)
	var squash := 0.22 * thud + 0.16 * crouch + 0.28 * land
	a.scl = Vector3(1.0 + 0.6 * squash, 1.0 - squash, 1.0 + 0.6 * squash)
	a.pos.y = 0.32 * _arc(_seg(u, 0.13, 0.27)) + 0.75 * _arc(_seg(u, 0.66, 0.80)) + 0.14 * _bell(u, 0.26, 0.34)      # off the table while it turns over
	a.lids = 2.8 if u > 0.22 and u < 0.64 else 0.0
	a.wide = 1.0 if u > 0.66 else 0.0
	if u > 0.40 and u < 0.62:                       # a twitch: not quite gone
		a.roll += 0.06 * sin(a.t * 40.0) * _bell(u, 0.46, 0.56)


## Faces a crumb, grows its nose out to it and sniffs.
func _act_nose(a: Actor, _dt: float, _cam: Camera3D) -> void:
	var u := fposmod(a.t / 3.6, 1.0)
	a.turn = -PI * 0.5 - 0.50
	a.pos = Vector3(-0.50, 0.0, -0.1)
	var out := _ease(_seg(u, 0.08, 0.36)) * (1.0 - _ease(_seg(u, 0.72, 0.90)))
	a.roll = -0.12 * out
	a.wide = 0.6 * out
	a.lids = 1.4 * _seg(u, 0.44, 0.50) * (1.0 - _seg(u, 0.66, 0.72))
	var crumb := a.props[2]
	var hop := 0.0 if less_motion else 0.10 * _bell(u, 0.54, 0.62) + 0.06 * _bell(u, 0.62, 0.68)
	_put(crumb, Vector3(0.90, 0.10 + hop, 0.42), 0.14, Vector3(1.0, 0.75, 1.0))
	a.look = a.holder.to_global(Vector3(0.90, 0.1, 0.42))


func _nose(a: Actor) -> void:
	var u := fposmod(a.t / 3.6, 1.0)
	var out := _ease(_seg(u, 0.08, 0.36)) * (1.0 - _ease(_seg(u, 0.72, 0.90)))
	var field := a.view.field
	var q := Vector3(0.0, -0.08, -1.0).normalized()
	var root := field.skin(q, -0.08)
	var face := field.skin(q)
	var near := face + Vector3(0.0, 0.0, -0.12)
	var far := a.view.body.global_transform.affine_inverse() * a.holder.to_global(Vector3(0.74, 0.24, 0.40))
	var tip := near.lerp(far, out)
	var sniff := 0.0
	if not less_motion and u > 0.38 and u < 0.70:
		sniff = sin(a.t * 24.0)
	tip.y += 0.045 * sniff
	var mid := (face + tip) * 0.5 + Vector3(0.0, 0.16 * out, -0.05)
	var tube := a.props[0]
	tube.visible = true
	tube.set_instance_shader_parameter("p0", Vector4(root.x, root.y, root.z, 0.20))
	tube.set_instance_shader_parameter("p1", Vector4(mid.x, mid.y, mid.z, 0.085))
	tube.set_instance_shader_parameter("p2", Vector4(tip.x, tip.y, tip.z, 0.095))
	tube.set_instance_shader_parameter("how", Vector4(0.13, 0.0, 0.0, 0.0))
	_put(a.props[1], tip, 0.14 * (1.0 + 0.12 * sniff), Vector3(1.1, 1.0, 1.0))


## Great big and slow, rolling its weight from side to side.
func _act_fat(a: Actor, _dt: float, _cam: Camera3D) -> void:
	var s := sin(a.t * 2.7)
	var k := 0.3 if less_motion else 1.0
	a.roll = 0.15 * s * k
	a.pos.x = -0.12 * s * k
	var jiggle := sin(a.t * 5.4 + 0.8) * 0.06 * k
	a.scl = Vector3(1.08 + jiggle, 0.95 - jiggle, 1.05)
	a.walk = 0.35
	a.lids = 0.8
	var beat := int(floor(a.t * 2.7 / PI - 0.5))
	if beat != a.beat:
		a.beat = beat
		if not less_motion:
			a.view.kick(0.07)


## Three small ones run round and round it.
func _act_brood(a: Actor, dt: float, _cam: Camera3D) -> void:
	const RX := 1.08
	const RZ := 0.66
	var speed := 0.7 if less_motion else 2.0
	var small := 0.40
	var lead := a.t * speed
	for i in a.friends.size():
		var g := lead + TAU * i / 3.0
		var at := Vector3(cos(g) * RX, 0.0, sin(g) * RZ)
		var way := Vector3(-sin(g) * RX, 0.0, cos(g) * RZ)
		var f := a.friends[i]
		var v := way.length() * speed
		if not less_motion:
			at.y = 0.07 * absf(sin(a.t * 11.0 + i * 2.0))
		f.transform = Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)) * Basis.from_scale(Vector3.ONE * small), at)
		f.pose({"dt": maxf(dt, 0.001), "time": a.t + i, "moved": v * dt / small * 0.6, "speed": v, "state": RunRecord.State.WALK})
	a.turn = PI + 0.5 * cos(lead)
	a.look = a.friends[0].global_position + Vector3(0.0, 0.3, 0.0)
	a.wide = 0.5
	a.pos.y = 0.0 if less_motion else 0.04 * absf(sin(a.t * 4.0))


## Shuts its eyes and keeps walking. Nods off, jerks up.
func _act_sleep(a: Actor, _dt: float, _cam: Camera3D) -> void:
	var u := fposmod(a.t / 2.6, 1.0)
	var go := a.t * (0.5 if less_motion else 0.95)
	var way := cos(go)
	a.pos.x = sin(go) * (0.20 if less_motion else 0.62)
	a.turn = PI + clampf(way * 4.0, -1.0, 1.0) * 0.85
	a.walk = 0.45
	var nod := _ease(_seg(u, 0.1, 0.78)) * (1.0 - _ease(_seg(u, 0.80, 0.88)))
	a.pitch = (0.16 if less_motion else 0.42) * nod
	a.roll = 0.07 * sin(a.t * 1.4)
	a.scl = Vector3(1.0 + 0.04 * nod, 1.0 - 0.06 * nod, 1.0)
	a.lids = 3.0
	a.view._blink_t = 0.0


func _bubble(a: Actor) -> void:
	var u := fposmod(a.t / 2.6, 1.0)
	var field := a.view.field
	var p := a.view.body.global_transform * field.skin(Vector3(0.45, -0.15, -1.0).normalized())
	var at := a.holder.to_local(p)
	var grow := _ease(_seg(u, 0.12, 0.76))
	var r := 0.04 + 0.19 * grow
	if u > 0.80 or u < 0.12:
		r = 0.0
	at += Vector3(signf(at.x - a.pos.x) * r * 0.7, r * 0.35, r * 0.9)
	_put(a.props[0], at, r)
