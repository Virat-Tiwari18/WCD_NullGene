class_name BigFish
extends Node3D
## The invisible wall of the game: a fish much too big, looking bored, that eats whoever swims too far out.
## Its own clay, built once when the island is (a few tens of ms, see bake_ms). Gets the sim's `fish` entry from outside:
## a shadow under water, then a fin and a lamp going round, then jaws that come up and shut.

signal burst(p: Vector2, strength: float)      ## the water breaks: rings, splashes, the knock of the camera

const HINGE := -0.75               # where the jaws turn, metres along the body (head at -z, 4.5 m long)
const WIDE := 1.10                 # half width of the head
const HIGH := 0.95                 # half height above the middle
const LOW := 0.80                  # and below
const JAW := 1.5                   # length of the upper jaw
const TAIL := 2.5                  # length of the body behind the hinge
const OPEN := 0.80                 # radians each jaw opens
const UNDER := -3.4                # the middle of the body when it is out of sight
const CRUISE := -1.06              # fin and lamp out, the back just under
const RING := 1.5                  # FISH_JAW
const DROPS := 72
const RINGS := 24

const BACK := Color("#1c5f66")
const SPOT := Color("#123f4c")
const BELLY := Color("#d6dcc2")
const LIP := Color("#2b8279")
const GUM := Color("#b94a4e")
const THROAT := Color("#2e0a12")
const TOOTH := Color("#f1e8cf")
const FOAM := Color("#f7f4ea")
const WATER := Color("#74c6c6")
const LAMP := Color("#a5ffbd")

static var _meshes: Array[ArrayMesh] = []       # trunk, upper jaw, lower jaw, shadow
static var bake_ms := 0.0

var ground: Callable
var less_motion := false
var own_shadow := true                       ## off when the sea draws the long shadow itself (see shade())
var own_rings := true                        ## off when the sea takes the small rings

var _body: Node3D
var _upper: Node3D
var _lower: Node3D
var _mat: ShaderMaterial
var _shadow: MeshInstance3D
var _shadow_mat: ShaderMaterial
var _bulge: MeshInstance3D
var _ring_mm: MultiMesh
var _drop_mm: MultiMesh
var _wake: ImmediateMesh
var _rings: Array[Dictionary] = []
var _drops: Array[Dictionary] = []
var _trail: Array[Vector3] = []
var _r := RandomNumberGenerator.new()

var _state := 0
var _t := 0.0                      # seconds in this state
var _clock := 0.0
var _strike := -1.0                # seconds since it came up, below 0 when not striking
var _said := 0                     # which moments of the strike have happened
var _at := Vector2.ZERO
var _strike_at := Vector2.ZERO
var _yaw := 0.0
var _side := 0.0                   # yaw of the strike
var _y := UNDER
var _shade := 0.0
var _glow := 0.0
var _wake_t := 0.0


func setup(p_ground: Callable, p_less_motion := false) -> void:
	ground = p_ground
	less_motion = p_less_motion
	_r.seed = 5
	if _body: return
	if _meshes.is_empty(): bake()
	_mat = ShaderMaterial.new()
	_mat.shader = Look.shader("fish")
	_mat.set_shader_parameter("tex_clay", load("res://assets/textures/tex_clay.png"))
	_body = Node3D.new()
	add_child(_body)
	_piece(_meshes[0], _mat, _body)
	_upper = Node3D.new()
	_upper.position.z = HINGE
	_body.add_child(_upper)
	_piece(_meshes[1], _mat, _upper)
	_lower = Node3D.new()
	_lower.position.z = HINGE
	_body.add_child(_lower)
	_piece(_meshes[2], _mat, _lower)

	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = load("res://src/wild/shaders/fish_shadow.gdshader")
	_shadow_mat.render_priority = 4
	_shadow = _piece(_meshes[3], _shadow_mat, self)
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var marks := _marks_mat(false)
	marks.set_shader_parameter("shine", 0.8)                  # foam and drops are wet
	var dome := BirdView.Clay.new()
	dome.ball(Vector3.ZERO, 1.0, _paint(WATER), Vector2.ZERO, 3)
	_bulge = _piece(dome.mesh(), marks, self)
	_ring_mm = _pool(_torus(), _marks_mat(true), RINGS)
	var drop := BirdView.Clay.new()
	drop.ball(Vector3.ZERO, 1.0, _paint(Color("#cfeee8")), Vector2.ZERO, 2)
	_drop_mm = _pool(drop.mesh(), marks, DROPS)
	_wake = ImmediateMesh.new()
	var wake := MeshInstance3D.new()
	wake.mesh = _wake
	wake.material_override = marks
	wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wake)
	_hide_all()


## Where the mouth is now.
func mouth() -> Transform3D:
	return _body.global_transform * Transform3D(Basis(), Vector3(0, 0, HINGE - JAW * 0.5))


## For the sea's shader: x, z, the way the nose points (atan2(z, x)), and how well the shadow shows 0..1.
func shade() -> Vector4:
	var at := _strike_at if _strike >= 0.0 else _at
	return Vector4(at.x, at.y, atan2(-cos(_yaw), -sin(_yaw)), clampf(_shade / 0.72, 0.0, 1.0))


## Clay drops thrown up round p: n of them, from `from` metres round it, `up` and `out` metres a second, starting at `height`.
## Small beginnings make small drops.
func splash(p: Vector2, n: int, from: float, up: float, out: float, height := Sea.LEVEL) -> void:
	var size := lerpf(0.36, 1.0, clampf((from - 0.1) / 0.8, 0.0, 1.0))
	for i in n:
		if _drops.size() >= DROPS or (less_motion and i % 2 == 1): continue
		var a := TAU * i / n + _r.randf_range(-0.2, 0.2)
		var way := Vector3(cos(a), 0, sin(a))
		_drops.append({
			"at": Vector3(p.x, height, p.y) + way * from * _r.randf_range(0.8, 1.15),
			"v": way * out * _r.randf_range(0.5, 1.3) + Vector3.UP * up * _r.randf_range(0.7, 1.25),
			"r": _r.randf_range(0.045, 0.11) * size,
			"floor": minf(Sea.LEVEL, height - 0.05)})


func show_at(dt: float, fish: Dictionary, _isl: Island) -> void:
	if _body == null: return
	var state := int(fish.state)
	var p: Vector2 = fish.p
	if state != _state:
		if state == 3:
			_strike = 0.0
			_said = 0
			_strike_at = p
			_side = _profile_yaw(p)
			burst.emit(p, 0.35)
		elif _state == 0:
			_at = p
			var d := float(fish.dir)
			_yaw = atan2(-cos(d), -sin(d))
			_trail.clear()
		if state == 4 and _state != 3 and own_rings: _ring(_at, 0.4, 2.0, 0.09, 1.2)
		_state = state
		_t = 0.0
	_t += dt
	_clock += dt

	# gliding after the place the sim gives, nose first
	if state == 1 or state == 2:
		var was := _at
		_at = p if _at.distance_to(p) > 3.0 else _at.lerp(p, 1.0 - exp(-12.0 * dt))
		var way := _at - was
		if way.length() > 0.2 * dt:
			_yaw = lerp_angle(_yaw, atan2(-way.x, -way.y), 1.0 - exp(-6.0 * dt))

	if _strike >= 0.0:
		_strike += dt
		_do_strike(dt)
	else:
		_cruise(dt, state)
	_effects(dt, state)


# ------------------------------------------------------------------ what it does

func _cruise(dt: float, state: int) -> void:
	var goal := CRUISE if state == 2 else UNDER
	_y = move_toward(_y, goal, dt * 1.7)
	var bob := 0.04 * sin(_clock * 1.7) * (0.5 if less_motion else 1.0)
	_body.visible = _y > -2.2
	_body.position = Vector3(_at.x, Sea.LEVEL + _y + bob, _at.y)
	_body.basis = Basis(Vector3.UP, _yaw) * Basis(Vector3(0, 0, 1), 0.05 * sin(_clock * 1.1))
	_body.scale = Vector3.ONE
	var yawn := 0.0
	_upper.rotation.x = yawn
	_lower.rotation.x = -0.04 - 0.03 * sin(_clock * 0.9)
	var want := 0.0
	var light := 0.0
	match state:
		1:
			want = 0.66
			light = 1.0
		2:
			want = 0.46
			light = 0.35
		4:
			want = 0.5 * clampf(1.0 - _t / 2.2, 0.0, 1.0)
			light = 1.0 if _t < 0.5 else 0.0
	_shade = move_toward(_shade, want, dt * 0.9)
	_glow = move_toward(_glow, light, dt * (3.0 if state == 4 else 0.8))


## Bulge, rise, shut at 0.9 s, fall back. Runs by its own clock, whatever the sim says after the bite.
func _do_strike(dt: float) -> void:
	var s := _strike
	var calm := 0.5 if less_motion else 1.0
	var y := UNDER
	var open := 0.0
	var tip := 0.0               # falls on its back afterwards
	if s < 0.35:
		y = lerpf(UNDER, -3.2, s / 0.35)
		open = OPEN * 0.4
		_shade = move_toward(_shade, 0.72, dt * 3.0)
	elif s < 0.78:
		var k := (s - 0.35) / 0.43
		k = 1.0 - pow(1.0 - k, 2.2)
		y = lerpf(-3.2, -0.20, k)
		open = lerpf(OPEN * 0.4, OPEN, minf(k * 1.6, 1.0))
		_shade = move_toward(_shade, 0.0, dt * 2.0)
	elif s < 0.9:
		var k := (s - 0.78) / 0.12
		y = lerpf(-0.20, 0.0, k)
		open = OPEN * (1.0 - k * k)
	elif s < 1.14:
		var k := (s - 0.9) / 0.24
		y = 0.06 * sin(PI * k)
		open = 0.07 * maxf(sin(k * PI * 2.0), 0.0) * calm
		_shade = 0.0
	else:
		var k := clampf((s - 1.14) / 0.44, 0.0, 1.0)
		y = lerpf(0.0, UNDER, k * k)
		tip = k * k * 0.75
	_glow = 1.0 if s < 1.6 else move_toward(_glow, 0.0, dt * 2.0)
	_y = y
	_body.visible = s >= 0.3 and y > -3.3
	_body.position = Vector3(_strike_at.x, Sea.LEVEL + y, _strike_at.y)
	_body.basis = Basis(Vector3.UP, _side) * Basis(Vector3.RIGHT, PI * 0.5 - tip)
	# the gulp: short and fat for a moment
	var gulp := sin(clampf((s - 0.9) / 0.22, 0.0, 1.0) * PI) * 0.09 * calm
	_body.basis = _body.basis.scaled_local(Vector3(1.0 + gulp, 1.0 + gulp, 1.0 - gulp))
	_upper.rotation.x = open
	_lower.rotation.x = -open * 1.08 - 0.03

	if s >= 0.02 and _said < 1:
		_said = 1
		_ring(_strike_at, RING, RING * 1.06, 0.14, 0.9)
		_ring(_strike_at, 0.3, RING, 0.06, 0.4)
	if s >= 0.45 and _said < 2:
		_said = 2
		splash(_strike_at, 18, 0.9, 2.6, 1.0)
		_ring(_strike_at, 1.0, 2.4, 0.16, 0.8)
	if s >= 0.9 and _said < 3:
		_said = 3
		burst.emit(_strike_at, 1.0)
		splash(_strike_at, 8, 1.3, 1.6, 0.7)
	if s >= 1.42 and _said < 4:
		_said = 4
		burst.emit(_strike_at, 0.6)
		splash(_strike_at, 16, 1.1, 3.4, 1.0)
		for i in 3: _ring(_strike_at, 0.8 + 0.3 * i, 2.6 + 0.9 * i, 0.17 - 0.03 * i, 1.0 + 0.35 * i)
	if s >= 2.1 and _said < 5:
		_said = 5
		_ring(_strike_at, 0.2, 1.4, 0.07, 1.0)
	if s > 2.2:
		_strike = -1.0
		_at = _strike_at
		_y = UNDER


## Turned so that the one who looks sees it from the side, the open mouth a little towards them.
func _profile_yaw(p: Vector2) -> float:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null: return _yaw
	var to := Vector2(cam.global_position.x, cam.global_position.z) - p
	# upright, its back points where +z of the yaw does: square to the look, turned a touch away so the face shows
	return atan2(to.x, to.y) + PI * 0.5 * (1.0 if sin(p.x * 3.7 + p.y) > 0.0 else -1.0) * 1.12


# ------------------------------------------------------------------ water

func _effects(dt: float, state: int) -> void:
	var cam_side := Vector3(_at.x, Sea.LEVEL, _at.y)
	# the shadow, lying flat where it swims
	var at := _strike_at if _strike >= 0.0 else _at
	_shadow.visible = (own_shadow and _shade > 0.01) or (_glow > 0.01 and state != 0 and _strike < 0.0)
	_shadow.position = Vector3(at.x, Sea.LEVEL + 0.05, at.y)
	_shadow.rotation = Vector3(0, _yaw, 0)
	var grow := 1.0 if _strike < 0.0 else lerpf(0.55, 0.95, clampf(_strike / 0.35, 0.0, 1.0))
	_shadow.scale = Vector3.ONE * grow
	_shadow_mat.set_shader_parameter("strength", _shade if own_shadow else 0.0)
	_shadow_mat.set_shader_parameter("lamp", _glow * (0.0 if _body.visible else 1.0) * (0.8 + 0.2 * sin(_clock * 2.3)))
	var speed := 2.0 if state == 2 else 1.0
	_shadow_mat.set_shader_parameter("swim_t", _clock * speed)
	_shadow_mat.set_shader_parameter("sway", 0.26 * (0.5 if less_motion else 1.0))
	_mat.set_shader_parameter("swim_t", _clock * speed)
	_mat.set_shader_parameter("sway", (0.24 if _strike < 0.0 else 0.08) * (0.5 if less_motion else 1.0))
	_mat.set_shader_parameter("lamp", _glow)

	# the bulge
	var s := _strike
	_bulge.visible = s >= 0.0 and s < 0.55
	if _bulge.visible:
		var k := clampf(s / 0.35, 0.0, 1.0)
		var high := 0.30 * sin(k * PI * 0.5) * (1.0 - clampf((s - 0.35) / 0.2, 0.0, 1.0))
		high *= 0.5 if less_motion else 1.0
		var wide := 0.35 + 0.8 * k
		_bulge.position = Vector3(_strike_at.x, Sea.LEVEL - 0.03, _strike_at.y)
		_bulge.scale = Vector3(wide, maxf(high, 0.001), wide)

	# the wake behind the fin, and foam round it
	_wake.clear_surfaces()
	if state == 2 and _strike < 0.0 and _y > -1.5:
		var fin := cam_side + Basis(Vector3.UP, _yaw) * Vector3(0, 0, 0.55)
		if _trail.is_empty() or _trail[0].distance_to(fin) > 0.14:
			_trail.push_front(fin)
			if _trail.size() > 22: _trail.resize(22)
		_wake_t -= dt
		if _wake_t <= 0.0:
			_wake_t = 0.5
			if own_rings: _ring(Vector2(fin.x, fin.z), 0.25, 0.9, 0.05, 0.9)
	elif not _trail.is_empty():
		_wake_t -= dt
		if _wake_t <= 0.0:
			_wake_t = 0.06
			_trail.pop_back()
	if _trail.size() > 2: _draw_wake()

	for i in range(_rings.size() - 1, -1, -1):
		_rings[i].t += dt
		if _rings[i].t >= _rings[i].life: _rings.remove_at(i)
	for i in RINGS:
		if i >= _rings.size():
			_ring_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		var q := _rings[i]
		var k: float = q.t / q.life
		var rad: float = lerpf(q.r0, q.r1, 1.0 - (1.0 - k) * (1.0 - k))
		var w: float = q.w * (1.0 - k * k) * minf(k * 8.0, 1.0)
		_ring_mm.set_instance_transform(i, Transform3D(Basis(), Vector3(q.p.x, Sea.LEVEL + 0.03, q.p.y)))
		_ring_mm.set_instance_custom_data(i, Color(rad, w, 0, 0))
	for i in range(_drops.size() - 1, -1, -1):
		var q := _drops[i]
		q.v.y -= 9.0 * dt
		q.at += q.v * dt
		if q.at.y < q.floor and q.v.y < 0.0:
			if own_rings and q.floor == Sea.LEVEL and _r.randf() < 0.25: _ring(Vector2(q.at.x, q.at.z), 0.05, 0.35, 0.03, 0.6)
			_drops.remove_at(i)
	for i in DROPS:
		if i >= _drops.size():
			_drop_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		var q := _drops[i]
		var v: Vector3 = q.v
		var along := v.normalized() if v.length() > 0.01 else Vector3.UP
		var side := along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.UP).normalized()
		var stretch := 1.0 + minf(v.length() * 0.18, 0.9)
		var rad: float = q.r
		_drop_mm.set_instance_transform(i, Transform3D(Basis(side * rad, along * rad * stretch, side.cross(along) * rad), q.at))


func _ring(p: Vector2, r0: float, r1: float, w: float, life: float) -> void:
	if _rings.size() >= RINGS: _rings.remove_at(0)
	_rings.append({"p": p, "r0": r0, "r1": r1, "w": w * 1.55, "life": life, "t": 0.0})


## Two lines of foam that open out behind.
func _draw_wake() -> void:
	_wake.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := _trail.size()
	var col := _paint(FOAM)
	for side: float in [-1.0, 1.0]:
		var rows: Array[PackedVector3Array] = []
		for i in n:
			var dirn := _trail[maxi(i - 1, 0)] - _trail[mini(i + 1, n - 1)]
			var out := Vector3(-dirn.z, 0, dirn.x).normalized() * side
			var k := float(i) / (n - 1)
			var mid := _trail[i] + out * (0.14 + 0.85 * k)
			var half := 0.14 * (1.0 - k) * (0.75 + 0.35 * sin(i * 2.1))
			mid.y = Sea.LEVEL + 0.02
			rows.append(PackedVector3Array([mid - out * half, mid + Vector3(0, half * 0.7, 0), mid + out * half]))
		for i in n - 1:
			for k in 2:
				var quad := [rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i][k], rows[i + 1][k + 1], rows[i + 1][k]]
				if side < 0.0: quad.reverse()
				for v: Vector3 in quad:
					_wake.surface_set_normal(Vector3.UP)
					_wake.surface_set_color(col)
					_wake.surface_add_vertex(v)
	_wake.surface_end()


func _hide_all() -> void:
	_body.visible = false
	_shadow.visible = false
	_bulge.visible = false


# ------------------------------------------------------------------ building it

## The paint as a vertex colour, not to be taken from the instance.
static func _paint(c: Color) -> Color:
	var l := c.srgb_to_linear()
	l.a = 0.0
	return l


static func _piece(mesh: Mesh, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.extra_cull_margin = 1.0
	parent.add_child(mi)
	return mi


static func _marks_mat(ring: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Look.shader("marks")
	m.set_shader_parameter("tex_clay", load("res://assets/textures/tex_clay.png"))
	m.set_shader_parameter("ring", ring)
	return m


func _pool(mesh: Mesh, mat: Material, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 14, 80))
	add_child(mi)
	return mm


## A torus the vertex shader lays out: UV is (round the ring, round the tube).
static func _torus() -> ArrayMesh:
	const AROUND := 64
	const TUBE := 7
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var col := _paint(FOAM)
	for i in AROUND + 1:
		for k in TUBE + 1:
			var a := TAU * i / AROUND
			var b := TAU * k / TUBE
			v.append(Vector3(cos(a), 0, sin(a)))
			n.append(Vector3.UP)
			c.append(col)
			uv.append(Vector2(a, b))
	for i in AROUND:
		for k in TUBE:
			var q := i * (TUBE + 1) + k
			var w := q + TUBE + 1
			idx.append_array([q, q + 1, w, q + 1, w + 1, w])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## A surface from a function of (i, j), with normals off its neighbours turned `inward` or outward from the long axis.
static func _sheet(clay: BirdView.Clay, rows: int, cols: int, at: Callable, col: Callable, inward := false) -> void:
	var pts: Array[Vector3] = []
	for i in rows + 1:
		for k in cols + 1:
			pts.append(at.call(float(i) / rows, float(k) / cols))
	var base := clay.v.size()
	var w := cols + 1
	for i in rows + 1:
		for k in cols + 1:
			var du := pts[mini(i + 1, rows) * w + k] - pts[maxi(i - 1, 0) * w + k]
			var dv := pts[i * w + mini(k + 1, cols)] - pts[i * w + maxi(k - 1, 0)]
			var nn := du.cross(dv)
			var p := pts[i * w + k]
			var out := Vector3(p.x, p.y, 0.0)
			if nn.length() < 1e-7: nn = out if out.length() > 0.01 else Vector3(0, 0, -1)
			if nn.dot(out) < 0.0: nn = -nn
			if inward: nn = -nn
			clay.point(p, nn.normalized(), col.call(float(i) / rows, float(k) / cols, p))
	for i in rows:
		for k in cols:
			var a := base + i * w + k
			clay.tri(a, a + 1, a + w)
			clay.tri(a + 1, a + w + 1, a + w)


static func _head_w(s: float) -> float:
	return WIDE * pow(maxf(1.0 - pow(s, 2.6), 0.0), 0.52)


static func _head_h(s: float, h: float) -> float:
	return h * pow(maxf(1.0 - pow(s, 2.2), 0.0), 0.50)


## The corners of the mouth hang: that is what makes it look so bored.
static func _droop(s: float) -> float:
	return -0.24 * pow(1.0 - s, 2.0)


## One point of a jaw's outside. s from the hinge to the nose, t from one side over to the other; up = 1 above, -1 below.
static func _jaw_point(s: float, t: float, up: float) -> Vector3:
	var a := PI * t
	var h := HIGH if up > 0.0 else LOW
	var long := JAW if up > 0.0 else JAW + 0.14        # the underbite
	var y := up * sin(a) * _head_h(s, h) + _droop(s) * (1.0 - sin(a))
	# the back edge laps a little over the body, so that no seam shows
	return Vector3(-cos(a) * _head_w(s), y, 0.05 - s * (long + 0.05))


## Countershaded paint with a few darker blots on the back.
static func _skin(y: float, h: float, z: float, x: float) -> Color:
	var c := BACK
	var blot := sin(z * 5.3 + x * 2.0) * sin(x * 6.1 + 1.3) + sin(z * 8.7 - y * 5.0) * 0.45
	if y > 0.15: c = c.lerp(SPOT, smoothstep(0.45, 0.62, blot))
	c = c.lerp(BELLY, smoothstep(-0.22, -0.44, y / maxf(h, 0.05)))
	return _paint(c)


static func _head_mesh(up: float) -> ArrayMesh:
	var clay := BirdView.Clay.new()
	var h := HIGH if up > 0.0 else LOW
	_sheet(clay, 24, 32,
		func(s: float, t: float) -> Vector3: return _jaw_point(s, t, up),
		func(s: float, _t: float, p: Vector3) -> Color:
			return _skin(p.y - _droop(s), h, p.z, p.x))
	# the inside: a shallow roof or floor, red in front and black down the throat
	_sheet(clay, 16, 20,
		func(s: float, t: float) -> Vector3:
			var a := PI * t
			var w := _head_w(s) * 0.94
			return Vector3(-cos(a) * w, up * sin(a) * _head_h(s, h) * 0.30 + _droop(s), -s * (JAW - 0.06)),
		func(s: float, _t: float, _p: Vector3) -> Color: return _paint(THROAT.lerp(GUM, smoothstep(0.08, 0.62, s))),
		true)
	# the lip, a roll of clay all round
	var path: Array = []
	var thick: Array = []
	for i in 33:
		var u := absf(i / 16.0 - 1.0)
		var s := 1.0 - u * u * 0.98
		var side := -1.0 if i < 16 else 1.0
		var p := _jaw_point(s, 0.0, up)
		p.x = side * absf(p.x) * 0.99
		if i == 16: p.x = 0.0
		path.append(p)
		thick.append(0.085 if up > 0.0 else 0.11)
	var lip := _paint(LIP if up > 0.0 else BELLY.lerp(LIP, 0.35))
	clay.sausage(path, thick, Vector2.ONE, lip, lip)
	# blunt clay teeth, no two alike
	var r := RandomNumberGenerator.new()
	r.seed = 41 if up > 0.0 else 17
	var along: Array = [0.30, 0.47, 0.64, 0.79, 0.91] if up > 0.0 else [0.22, 0.40, 0.57, 0.73, 0.87]
	var spots: Array[Vector2] = []
	for s: float in along:
		spots.append(Vector2(s, -1.0))
		spots.append(Vector2(s, 1.0))
	if up < 0.0:
		spots.append(Vector2(0.985, -0.45))
		spots.append(Vector2(0.985, 0.45))
	else: spots.append(Vector2(0.99, 0.0))
	for q in spots:
		var s := q.x
		var long := JAW if up > 0.0 else JAW + 0.14
		var x := q.y * _head_w(minf(s, 0.97)) * (0.90 if up > 0.0 else 1.04)
		var base := Vector3(x, _droop(s) - up * 0.02 + up * 0.04, -s * long * (0.97 if up > 0.0 else 1.0))
		if up < 0.0 and absf(q.y) < 0.6: base.z = -long - 0.03
		var ln := r.randf_range(0.20, 0.34) * (1.0 if up < 0.0 else 0.86)
		var lean := Vector3(r.randf_range(-0.04, 0.04) + q.y * 0.02 * -up, -up * ln, r.randf_range(-0.05, 0.05))
		var tooth := _paint(TOOTH.darkened(r.randf_range(0.0, 0.08)))
		clay.sausage([base, base + lean * 0.6, base + lean], [0.095, 0.075, 0.046], Vector2(0.8, 1.0), tooth, tooth)
	if up > 0.0:
		_eyes(clay)
		_lamp(clay)
	return clay.mesh()


## Small, tired: a heavy lid, a bag under it, a pupil looking somewhere else.
static func _eyes(clay: BirdView.Clay) -> void:
	for side: float in [-1.0, 1.0]:
		var t := 0.26 if side < 0.0 else 0.74
		var s := 0.34
		var at := _jaw_point(s, t, 1.0)
		var out := Vector3(at.x / WIDE, at.y / HIGH, -0.25).normalized()
		var c := at + out * 0.05
		const R := 0.27
		clay.ball(c, R, _paint(Color("#efe9d4")), Vector2.ZERO, 3)
		var look := (out + Vector3(0.0, -0.22, -0.30)).normalized()
		clay.ball(c + look * R * 0.86, 0.09, _paint(Color("#101015")), Vector2.ZERO, 2)
		# the lid, a cap that comes down to just over the pupil
		var up := (Vector3.UP - out * out.y).normalized()
		var right := up.cross(out)
		var lid_col := _paint(BACK.darkened(0.06))
		_sheet_cap(clay, c, up, right, out, R * 1.08, lid_col)
		var roll: Array = []
		var bag: Array = []
		for i in 9:
			var a := (i / 8.0 - 0.5) * 2.5
			roll.append(c + (right * sin(a) + out * cos(a)) * R * 1.07 + up * (R * 0.10 - 0.05 * absf(a)))
			bag.append(c + (right * sin(a) * 1.06 + out * cos(a)) * R * 1.02 - up * R * (0.82 - 0.14 * a * a))
		clay.sausage(roll, [0.02, 0.045, 0.05, 0.052, 0.052, 0.052, 0.05, 0.045, 0.02], Vector2.ONE, lid_col, lid_col)
		var bag_col := _paint(SPOT)
		clay.sausage(bag, [0.015, 0.035, 0.045, 0.05, 0.05, 0.05, 0.045, 0.035, 0.015], Vector2.ONE, bag_col, bag_col)


## The part of a ball above a little more than its middle.
static func _sheet_cap(clay: BirdView.Clay, c: Vector3, up: Vector3, right: Vector3, out: Vector3, r: float, col: Color) -> void:
	const ROWS := 8
	const COLS := 20
	var base := clay.v.size()
	for i in ROWS + 1:
		var a := 1.42 * i / ROWS
		for k in COLS + 1:
			var b := TAU * k / COLS
			var d := up * cos(a) + (right * cos(b) + out * sin(b)) * sin(a)
			clay.point(c + d * r, d, col)
	for i in ROWS:
		for k in COLS:
			var q := base + i * (COLS + 1) + k
			clay.tri(q, q + 1, q + COLS + 1)
			clay.tri(q + 1, q + COLS + 2, q + COLS + 1)


static func _lamp(clay: BirdView.Clay) -> void:
	var stalk := _paint(LIP)
	var path: Array = []
	var radii: Array = []
	for i in 19:
		var t := i / 18.0
		var p := Vector3(0, 0.74, -0.55).bezier_interpolate(Vector3(0, 1.55, -0.42), Vector3(0, 2.02, -1.40), Vector3(0, 1.46, -1.76), t)
		path.append(p + Vector3(0.05 * sin(t * PI), 0, 0))
		radii.append(lerpf(0.17, 0.05, sqrt(t)))
	clay.sausage(path, radii, Vector2.ONE, stalk, stalk)
	clay.ball(Vector3(0, 1.31, -1.80), 0.19, _paint(LAMP), Vector2(1, 0), 3)
	clay.ball(Vector3(0, 1.46, -1.76), 0.095, stalk, Vector2.ZERO, 3)


static func _trunk_f(u: float) -> float:
	return lerpf(1.0, 0.11, smoothstep(0.0, 1.0, pow(u, 0.92))) * (1.0 + 0.05 * sin(PI * minf(u * 2.0, 1.0)))


static func _trunk_point(u: float, t: float) -> Vector3:
	var a := TAU * t
	var f := _trunk_f(u)
	var h := HIGH if sin(a) > 0.0 else LOW
	return Vector3(cos(a) * WIDE * f, sin(a) * h * f + 0.12 * u * u, HINGE + u * TAIL)


static func _trunk_mesh() -> ArrayMesh:
	var clay := BirdView.Clay.new()
	_sheet(clay, 34, 44,
		func(u: float, t: float) -> Vector3: return _trunk_point(u, t),
		func(u: float, _t: float, p: Vector3) -> Color:
			return _skin(p.y - 0.12 * u * u, LOW * _trunk_f(u), p.z, p.x))
	# the throat
	_sheet(clay, 8, 36,
		func(r: float, t: float) -> Vector3:
			var a := TAU * t
			var h := HIGH if sin(a) > 0.0 else LOW
			return Vector3(cos(a) * WIDE * r * 0.99, sin(a) * h * r * 0.99, HINGE + 0.55 * (1.0 - r * r)),
		func(r: float, _t: float, _p: Vector3) -> Color: return _paint(THROAT.lerp(GUM, smoothstep(0.55, 0.92, r) - smoothstep(0.95, 1.0, r))),
		true)
	var back := _paint(BACK)
	var dark := _paint(SPOT)
	# one stubby back fin, far too small for all that, with a bite out of its edge
	_flap(clay, Vector3(0, 0.55, 0.40), Vector3(0, 1.30, 0.52), Vector3(0, 1.80, 1.20), Vector3(0, -0.45, 0.89), [0.56, 0.44, 0.24], 0.12, back, dark, 0.45)
	# the little side fins
	for side: float in [-1.0, 1.0]:
		var root := Vector3(side * 0.82, -0.28, -0.20)
		_flap(clay, root, root + Vector3(side * 0.52, -0.08, 0.10), root + Vector3(side * 0.78, -0.30, 0.48), Vector3(side * -0.35, 0.0, 0.94), [0.17, 0.31, 0.19], 0.085, back, dark)
	# the tail
	var end := Vector3(0, 0.12, HINGE + TAIL - 0.12)
	_flap(clay, end, end + Vector3(0, 0.34, 0.30), end + Vector3(0, 0.78, 0.46), Vector3(0, -0.45, 0.89), [0.15, 0.25, 0.13], 0.085, back, dark)
	_flap(clay, end, end + Vector3(0, -0.28, 0.30), end + Vector3(0, -0.58, 0.48), Vector3(0, 0.45, 0.89), [0.15, 0.22, 0.12], 0.085, back, dark)
	return clay.mesh()


## A thick flap of rolled clay: it runs along a bend from a over b to c, opens sideways along `across`, is round at the rim and
## has three grooves pressed into it from root to tip. `bite` takes a piece out of the hind edge.
static func _flap(clay: BirdView.Clay, a: Vector3, b: Vector3, c: Vector3, across: Vector3, wide: Array, thick: float, col: Color, tip: Color, bite := 0.0) -> void:
	const ROWS := 18
	const COLS := 40
	var pts: Array[Vector3] = []
	var mids: Array[Vector3] = []
	for i in ROWS + 1:
		var u := float(i) / ROWS
		var mid := a.lerp(b, u).lerp(b.lerp(c, u), u)
		var way := (b - a).lerp(c - b, u).normalized()
		var side := (across - way * across.dot(way)).normalized()
		var face := way.cross(side).normalized()
		var w: float = lerpf(lerpf(wide[0], wide[1], u), lerpf(wide[1], wide[2], u), u)
		var end := sqrt(maxf(1.0 - pow(u, 5.0), 0.0))
		mids.append(mid)
		for k in COLS + 1:
			var g := TAU * k / COLS
			var x := sin(g)
			var y := signf(cos(g)) * pow(absf(cos(g)), 0.6)
			var groove := 0.0
			for at: float in [-0.48, 0.0, 0.48]: groove = maxf(groove, exp(-pow((x - at) / 0.085, 2.0)))
			groove *= smoothstep(0.12, 0.35, u) * (1.0 - smoothstep(0.75, 0.95, u))
			var cut := bite * exp(-pow((u - 0.62) / 0.11, 2.0)) * maxf(x, 0.0)
			pts.append(mid + side * x * w * end * (1.0 - cut) + face * y * thick * (1.0 - 0.3 * u) * end * (1.0 - 0.5 * groove))
	var base := clay.v.size()
	var n := COLS + 1
	for i in ROWS + 1:
		for k in n:
			var du := pts[mini(i + 1, ROWS) * n + k] - pts[maxi(i - 1, 0) * n + k]
			var dv := pts[i * n + (k + 1) % COLS] - pts[i * n + (k + COLS - 1) % COLS]
			var p := pts[i * n + k]
			var normal := du.cross(dv)
			if normal.length() < 1e-7: normal = (c - b).normalized()
			elif normal.dot(p - mids[i]) < 0.0: normal = -normal
			var g := TAU * k / COLS
			var pressed := 0.0
			for at: float in [-0.48, 0.0, 0.48]: pressed = maxf(pressed, exp(-pow((sin(g) - at) / 0.085, 2.0)))
			clay.point(p, normal.normalized(), col.lerp(tip, clampf(float(i) / ROWS * 0.8 + pressed * 0.6, 0.0, 1.0)))
	for i in ROWS:
		for k in COLS:
			var q := base + i * n + k
			clay.tri(q, q + 1, q + n)
			clay.tri(q + 1, q + n + 1, q + n)


## The shape as it shows from above: flat strips across, soft at the edges, plus the dot of the lamp.
static func _shadow_mesh() -> ArrayMesh:
	var z: Array[float] = []
	var w: Array[float] = []
	for i in 13:
		var s := 1.0 - i / 12.0
		z.append(HINGE - s * (JAW + 0.1))
		w.append(_head_w(s * 0.985) + 0.02)
	for i in range(1, 17):
		var u := i / 16.0
		var zz := HINGE + u * TAIL
		var ww := WIDE * _trunk_f(u)
		# side fins and tail stick out of the outline
		ww += 0.55 * maxf(1.0 - absf(zz - 0.05) / 0.32, 0.0)
		z.append(zz)
		w.append(ww)
	for k: Array in [[1.85, 0.20], [2.15, 0.52], [2.40, 0.66], [2.46, 0.20]]:
		z.append(k[0])
		w.append(k[1])
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	const SOFT := 0.22
	for i in z.size():
		for k in 6:
			var x: float = [-w[i] - SOFT, -w[i] * 0.9, -w[i] * 0.35, w[i] * 0.35, w[i] * 0.9, w[i] + SOFT][k]
			var a: float = [0.0, 0.85, 1.0, 1.0, 0.85, 0.0][k]
			if i == 0 or i == z.size() - 1: a *= 0.25
			v.append(Vector3(x, 0, z[i]))
			c.append(Color(0, 0, 0, a))
			uv.append(Vector2.ZERO)
			uv2.append(Vector2.ZERO)
	for i in z.size() - 1:
		for k in 5:
			var q := i * 6 + k
			idx.append_array([q, q + 1, q + 6, q + 1, q + 7, q + 6])
	# the lamp, just ahead of the nose
	var base := v.size()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		v.append(Vector3(corner.x * 0.55, 0.01, HINGE - JAW - 0.35 + corner.y * 0.55))
		c.append(Color(0, 0, 0, 1))
		uv.append(Vector2(1, 0))
		uv2.append(corner)
	idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func bake() -> void:
	var from := Time.get_ticks_usec()
	_meshes = [_trunk_mesh(), _head_mesh(1.0), _head_mesh(-1.0), _shadow_mesh()]
	bake_ms = (Time.get_ticks_usec() - from) / 1000.0


## Triangles of the whole fish.
static func triangles() -> int:
	var n := 0
	for m in _meshes: n += (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n
