class_name BirdView
extends Node3D
## The big bird: a fat plum-grey clay bird with a crimson belly, a great orange beak and two small cross eyes.
## It decides nothing: the caller says where it is, what it does and how far through that it is (show_at, every frame).
## AWAY nothing. CIRCLE a small soft shadow glides. AIM the shadow stops and grows to REACH. DIVE it drops beak first.
## STUCK beak in the clay, paddling, then it pops out and flies off. CARRY it heaves itself up and away along `heading`.
## Every pose follows from state, k and a running clock; a new state eases in from the last pose.
## `pos` is the strike point: leave it there through DIVE, STUCK and CARRY, the flight away is made here.
## Add the node at the origin, and call setup() once the island is built (a later build is followed by itself).

enum State { AWAY, CIRCLE, AIM, DIVE, STUCK, CARRY }

const REACH := 2.2                 # metres: the radius of the shadow when it is full grown = who is hit

signal landed                      # once, when DIVE ends

const EASE := 0.12                 # seconds to ease from the last pose when the state changes
const DROP := 11.0                 # how high the dive starts
const PITCH := 1.34                # nose down, radians, when it hits
const BACK := 0.45                 # the middle of the bird stands this far behind the point the beak hits
const HANG := 1.15                 # a carried animal's feet hang this far under the bird's
const CRUMBS := 18
const PUFF_TIME := 0.9
const CLAY := "res://src/creature/shaders/clay_part.gdshader"

# the colours of its clay
const PLUM := Color("#4E3B55")
const PLUM_DARK := Color("#2E2235")
const CRIMSON := Color("#8E2F33")
const ORANGE := Color("#CB7D30")
const ORANGE_DARK := Color("#94501F")
const CRUMB_C := Color("#C4A988")

# what a pose is made of
enum { X, Y, Z, YAW, PITCH_, ROLL, SIZE, LEN, WIDE, WING, SWEEP, BEAK, FOOT_R, FOOT_L, BROW, DIZZY,
	SX, SZ, SR, SA, DARK, ZONE, RIM, SOFT, SPAN, UPEND, CHANNELS }

static var _meshes := {}

var view: IslandView
var less_motion := false

var _state := State.AWAY
var _k := 0.0
var _clock := 0.0
var _blend := 1.0
var _cur := PackedFloat32Array()
var _from := PackedFloat32Array()
var _to := PackedFloat32Array()
var _hit_done := false
var _pop_done := false
var _puff_t := PUFF_TIME
var _puff_at := Vector3.ZERO
var _puff_k := 1.0

var _bird: Node3D
var _wings: Array[MeshInstance3D] = []     # right, left
var _feet: Array[MeshInstance3D] = []
var _beak_lo: MeshInstance3D
var _face_mat: ShaderMaterial
var _shadow: MeshInstance3D
var _shadow_mat: ShaderMaterial
var _crumbs: MultiMeshInstance3D
var _crumb_v := PackedVector3Array()


func _init() -> void:
	_cur.resize(CHANNELS)
	_from.resize(CHANNELS)
	_to.resize(CHANNELS)


func setup(island_view: IslandView, p_less_motion := false) -> void:
	less_motion = p_less_motion
	if view != null and view != island_view and view.built.is_connected(_dress_ground):
		view.built.disconnect(_dress_ground)
	view = island_view
	if not view.built.is_connected(_dress_ground):
		view.built.connect(_dress_ground)
	if _bird == null:
		_make_bird()
		_make_shadow()
		_make_crumbs()
	_dress_ground()
	hide_now()


func hide_now() -> void:
	_state = State.AWAY
	_blend = 1.0
	_puff_t = PUFF_TIME
	_cur.fill(0.0)
	if _bird:
		_bird.visible = false
		_shadow.visible = false
		_crumbs.visible = false


## Where the caller hangs the animal it carries: put the animal's origin (its feet) here, turned like this (scale it as usual).
func claws() -> Transform3D:
	if _bird == null:
		return Transform3D()
	var at := _bird.transform * Vector3(0.0, -0.98, 0.0) - Vector3(0.0, HANG * _cur[SIZE], 0.0)
	if view:
		at.y = maxf(at.y, view.ground(Vector2(at.x, at.z)))
	var swing := 0.0 if less_motion else 0.22 * sin(_clock * 4.3)
	return global_transform * Transform3D(Basis(Vector3.UP, _cur[YAW]) * Basis(Vector3.RIGHT, swing), at)


## One frame. pos: the ground point under it; heading: where it faces, as atan2(z, x); k: 0..1 how far through the state.
func show_at(dt: float, pos: Vector2, heading: float, state: int, k: float) -> void:
	if view == null:
		return
	_clock += dt
	k = clampf(k, 0.0, 1.0)
	var was := _state
	var changed := state != was
	if changed:
		_state = state as State
		if state == State.DIVE:
			_hit_done = false
		if state == State.STUCK:
			_pop_done = false
		if was == State.DIVE and (state == State.STUCK or state == State.CARRY) and not _hit_done:
			_hit(pos)
	_k = k
	_target(pos, heading, k)

	if changed:
		_blend = 0.0
		if was == State.AWAY:
			# come in where it belongs, only fading and growing
			for i in CHANNELS:
				_from[i] = _to[i]
			_from[DARK] = 0.0
			_from[ZONE] = 0.0
			_from[RIM] = 0.0
			_from[SIZE] = 0.0
		else:
			for i in CHANNELS:
				_from[i] = _cur[i]
	if state == State.AWAY:
		# go out where it is
		for i in CHANNELS:
			_to[i] = _from[i]
		_to[DARK] = 0.0
		_to[ZONE] = 0.0
		_to[RIM] = 0.0
		_to[SIZE] = 0.0
		_puff_t = PUFF_TIME

	_blend = minf(_blend + dt / EASE, 1.0)
	var s := _blend * _blend * (3.0 - 2.0 * _blend)
	if _blend >= 1.0:
		for i in CHANNELS:
			_cur[i] = _to[i]
	else:
		for i in CHANNELS:
			_cur[i] = lerpf(_from[i], _to[i], s)
		_cur[YAW] = lerp_angle(_from[YAW], _to[YAW], s)
		_cur[SA] = lerp_angle(_from[SA], _to[SA], s)

	if state == State.DIVE and k >= 0.999 and not _hit_done:
		_hit(pos)
	if state == State.STUCK and k >= 0.77 and not _pop_done:
		_pop_done = true
		_puff(pos, 0.6)
	_apply(dt)


func _hit(pos: Vector2) -> void:
	_hit_done = true
	_puff(pos, 1.0)
	landed.emit()


func _puff(pos: Vector2, strength: float) -> void:
	_puff_t = 0.0
	_puff_k = strength
	_puff_at = Vector3(pos.x, view.ground(pos), pos.y)


# ------------------------------------------------------------------ poses

func _target(pos: Vector2, heading: float, k: float) -> void:
	var fwd := Vector3(cos(heading), 0.0, sin(heading))
	var base := Vector3(pos.x, view.ground(pos), pos.y)
	var t := _clock
	var still := less_motion
	for i in CHANNELS:
		_to[i] = 0.0
	_to[YAW] = -heading - PI * 0.5
	_to[LEN] = 1.0
	_to[WIDE] = 1.0
	_to[SX] = pos.x
	_to[SZ] = pos.y
	_to[SR] = REACH
	_to[SA] = heading
	_to[SPAN] = 1.0
	_to[SOFT] = 0.02
	# unseen, it waits where the dive starts
	var at := base - fwd * 2.6 + Vector3(0.0, DROP, 0.0)
	_to[PITCH_] = 1.2

	match _state:
		State.CIRCLE:
			_to[SR] = 1.35
			_to[DARK] = 0.76
			_to[SOFT] = 0.11
			_to[SPAN] = 1.0 if still else 0.84 + 0.16 * sin(t * 3.4)
		State.AIM:
			_to[SR] = lerpf(0.5, REACH, pow(k, 0.85))
			_to[SA] = heading - (0.0 if still else (1.0 - k) * PI * 1.25)
			_to[DARK] = lerpf(0.62, 0.87, k)
			_to[ZONE] = lerpf(0.20, 0.47, k * k)
			_to[RIM] = lerpf(0.62, 1.0, k)
			if not still and k > 0.65:
				_to[RIM] = _to[RIM] * (0.86 + 0.14 * sin(t * 22.0))
			_to[SOFT] = lerpf(0.12, 0.02, k)
			_to[SPAN] = 1.0 if still else 1.0 - 0.07 * (0.5 + 0.5 * sin(t * 7.0))
		State.DIVE:
			var hit := smoothstep(0.86, 1.0, k)
			var y := lerpf(DROP, _rest_height(1.0 if still else 0.76), pow(k, 1.8))
			at = base + fwd * lerpf(-2.6, -BACK, k) + Vector3(0.0, y, 0.0)
			_to[PITCH_] = lerpf(1.12, PITCH, k)
			_to[SIZE] = lerpf(0.7, 1.0, smoothstep(0.0, 0.35, k))
			_to[LEN] = 1.0 if still else lerpf(1.18, 0.76, hit)
			_to[WIDE] = 1.0 if still else lerpf(0.92, 1.22, hit)
			_to[WING] = lerpf(0.55, -0.1, hit)
			_to[SWEEP] = lerpf(1.05, 0.15, hit)
			_to[FOOT_R] = -0.8
			_to[FOOT_L] = -0.8
			_to[DARK] = 0.87 * (1.0 - hit)
			_to[ZONE] = 0.47 * (1.0 - hit)
			_to[RIM] = 1.0 - smoothstep(0.92, 1.0, k)
		State.STUCK:
			_to[SIZE] = 1.0
			# the squash of the landing rings out, then it tugs
			var ring := 0.0 if still else exp(-k * 20.0) * cos(k * 52.0)
			var tug := 0.0 if still else pow(maxf(sin(t * 6.4), 0.0), 4.0) * smoothstep(0.12, 0.6, k)
			_to[LEN] = 1.0 - 0.24 * ring + 0.16 * tug
			_to[WIDE] = 1.0 + 0.22 * ring - 0.08 * tug
			at = base - fwd * BACK + Vector3(0.0, _rest_height(_to[LEN]) + 0.12 * tug, 0.0)
			_to[PITCH_] = PITCH
			_to[BROW] = 1.0
			_to[DIZZY] = 0.0 if still else 1.0
			_to[WING] = 0.35
			_to[UPEND] = 1.0                                  # legs in the air behind it
			_to[FOOT_R] = -1.25
			_to[FOOT_L] = -1.95
			if not still:
				_to[PITCH_] += 0.08 * sin(t * 7.3)
				_to[ROLL] = 0.14 * sin(t * 5.1)
				_to[YAW] += 0.10 * sin(t * 3.3)
				_to[WING] = 0.25 + 0.75 * sin(t * 17.0)
				_to[FOOT_R] = -1.6 + 0.65 * sin(t * 13.0)
				_to[FOOT_L] = -1.6 - 0.65 * sin(t * 13.0)
			var u := clampf((k - 0.76) / 0.24, 0.0, 1.0)     # out it pops, and off
			if u > 0.0:
				var out := smoothstep(0.0, 0.3, u)
				at = base + fwd * (-BACK + 17.0 * u * u) + Vector3(0.0, _rest_height(1.0) + 2.0 * out + 11.0 * u * u, 0.0)
				_to[PITCH_] = lerpf(PITCH, -0.25, out)
				_to[ROLL] = 0.0
				_to[YAW] = -heading - PI * 0.5
				_to[LEN] = 1.0 if still else 1.0 + 0.3 * sin(out * PI)
				_to[WIDE] = 1.0
				_to[WING] = 0.3 if still else 0.15 + 0.85 * sin(t * 12.0)
				_to[BEAK] = 0.6
				_to[BROW] = 1.0 - out
				_to[DIZZY] = 0.0
				_to[UPEND] = 1.0 - out
				_to[FOOT_R] = lerpf(-1.6, -0.5, out)
				_to[FOOT_L] = lerpf(-1.6, -0.5, out)
				_to[SIZE] = 1.0 - smoothstep(0.82, 1.0, u)
		State.CARRY:
			var up := smoothstep(0.0, 0.22, k)                 # it rights itself
			var v := clampf((k - 0.10) / 0.90, 0.0, 1.0)       # and heaves away
			var beat := 0.35 if still else sin(t * TAU * 1.9)
			var bob := 0.0 if still else -0.16 * cos(t * TAU * 1.9) * up
			var y := lerpf(_rest_height(0.8), 2.5, up) + 11.0 * v * v + bob
			at = base + fwd * (-BACK * (1.0 - up) + 20.0 * v * v) + Vector3(0.0, y, 0.0)
			_to[PITCH_] = lerpf(PITCH, -0.12, up)
			_to[ROLL] = 0.0 if still else 0.09 * sin(t * 2.3)
			_to[SIZE] = 1.0 - smoothstep(0.86, 1.0, k)
			_to[LEN] = 1.0 if still else lerpf(0.8, 1.0, up)
			_to[WIDE] = 1.0 if still else lerpf(1.18, 1.0, up)
			_to[WING] = 0.15 + 0.8 * beat
			_to[BEAK] = 0.3
			_to[BROW] = 0.15
			_to[FOOT_R] = 0.1
			_to[FOOT_L] = -0.1

	_to[X] = at.x
	_to[Y] = at.y
	_to[Z] = at.z


## How high the middle stands when the beak is in the clay up to the eyes.
func _rest_height(length: float) -> float:
	return 0.16 + 0.60 * length


func _apply(dt: float) -> void:
	var size := _cur[SIZE]
	_bird.visible = size > 0.02
	if _bird.visible:
		var basis := Basis(Vector3.UP, _cur[YAW]) * Basis(Vector3.RIGHT, -_cur[PITCH_]) * Basis(Vector3.BACK, _cur[ROLL])
		basis *= Basis.from_scale(Vector3(_cur[WIDE], _cur[WIDE], _cur[LEN]) * size)
		_bird.transform = Transform3D(basis, Vector3(_cur[X], _cur[Y], _cur[Z]))
		for i in 2:
			var side := 1.0 if i == 0 else -1.0
			_wings[i].basis = Basis(Vector3.UP, -side * _cur[SWEEP]) * Basis(Vector3.BACK, side * _cur[WING])
			_feet[i].position = Vector3(side * 0.30, -0.62, 0.02).lerp(Vector3(side * 0.31, -0.24, 0.76), _cur[UPEND])
			_feet[i].basis = Basis(Vector3.RIGHT, _cur[FOOT_R + i]) * Basis.from_scale(Vector3.ONE * (1.0 + 0.3 * _cur[UPEND]))
		_beak_lo.basis = Basis(Vector3.RIGHT, -_cur[BEAK] * 0.55)
		_face_mat.set_shader_parameter("brow_lift", _cur[BROW])
		_face_mat.set_shader_parameter("dizzy", _cur[DIZZY])
		_face_mat.set_shader_parameter("spin", _clock * 9.0)

	var puffing := _puff_t < PUFF_TIME
	if puffing:
		_puff_t += dt
	_shadow.visible = maxf(maxf(_cur[DARK], _cur[ZONE]), _cur[RIM]) > 0.01 or puffing
	if _shadow.visible:
		var centre := Vector2(_cur[SX], _cur[SZ])
		if maxf(maxf(_cur[DARK], _cur[ZONE]), _cur[RIM]) <= 0.01:
			centre = Vector2(_puff_at.x, _puff_at.z)
		_shadow.position = Vector3(centre.x, view.ground(centre), centre.y)
		_shadow_mat.set_shader_parameter("centre", centre)
		_shadow_mat.set_shader_parameter("radius", _cur[SR])
		_shadow_mat.set_shader_parameter("angle", _cur[SA])
		_shadow_mat.set_shader_parameter("dark", _cur[DARK])
		_shadow_mat.set_shader_parameter("zone", _cur[ZONE])
		_shadow_mat.set_shader_parameter("rim", _cur[RIM])
		_shadow_mat.set_shader_parameter("soft", _cur[SOFT])
		_shadow_mat.set_shader_parameter("span", _cur[SPAN])
		_shadow_mat.set_shader_parameter("puff", clampf(_puff_t / PUFF_TIME, 0.0, 1.0) if _puff_k >= 1.0 else 1.0)

	_crumbs.visible = _puff_t < PUFF_TIME
	if _crumbs.visible:
		var mm := _crumbs.multimesh
		var t := _puff_t
		var shrink := 1.0 - smoothstep(0.55, PUFF_TIME, t)
		for i in CRUMBS:
			var v := _crumb_v[i] * _puff_k
			var p := Vector3(v.x * t, v.y * t - 7.0 * t * t, v.z * t)
			p.y = maxf(p.y, -0.05)
			var s := (0.55 + 0.09 * float(i % 7)) * shrink * _puff_k
			mm.set_instance_transform(i, Transform3D(Basis(Vector3(0.6, 0.0, 0.8), t * 9.0 + i).scaled(Vector3.ONE * maxf(s, 0.001)), _puff_at + p))


# ------------------------------------------------------------------ building it, once

func _make_bird() -> void:
	_bird = Node3D.new()
	_bird.name = "Bird"
	add_child(_bird)
	var body_mat := _clay(PLUM, CRIMSON)
	var wing_mat := _clay(PLUM.lerp(PLUM_DARK, 0.25), PLUM_DARK)
	var horn_mat := _clay(ORANGE, ORANGE_DARK)
	_part("Body", _cached("body", _body_mesh), body_mat, Vector3.ZERO, true)
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var w := _part("Wing" + str(i), _cached("wing" + str(i), _wing_mesh.bind(side)), wing_mat, Vector3(side * 0.66, 0.14, -0.04), true)
		_wings.append(w)
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		_feet.append(_part("Foot" + str(i), _cached("foot", _foot_mesh), horn_mat, Vector3(side * 0.30, -0.62, 0.02), false))
	_part("BeakUp", _cached("beak_up", _beak_up_mesh), horn_mat, Vector3.ZERO, true)
	_beak_lo = _part("BeakLo", _cached("beak_lo", _beak_lo_mesh), horn_mat, Vector3(0.0, 0.27, -0.70), false)
	_face_mat = ShaderMaterial.new()
	_face_mat.shader = load("res://src/run/shaders/bird_face.gdshader")
	_face_mat.set_shader_parameter("tex_clay", load("res://assets/textures/tex_clay.png"))
	_face_mat.set_shader_parameter("base_colour", PLUM_DARK)
	_part("Face", _cached("face", _face_mesh), _face_mat, Vector3.ZERO, false)


func _part(p_name: String, mesh: Mesh, mat: Material, at: Vector3, shadows: bool) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = p_name
	m.mesh = mesh
	m.material_override = mat
	m.position = at
	if not shadows:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bird.add_child(m)
	return m


func _clay(base: Color, second: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(CLAY)
	m.set_shader_parameter("tex_clay", load("res://assets/textures/tex_clay.png"))
	m.set_shader_parameter("base_colour", base)
	m.set_shader_parameter("second_colour", second)
	return m


func _make_shadow() -> void:
	_shadow = MeshInstance3D.new()
	_shadow.name = "Shadow"
	var box := BoxMesh.new()
	box.size = Vector3((REACH + 0.8) * 2.0, 9.0, (REACH + 0.8) * 2.0)
	_shadow.mesh = box
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)


## The ground material holds the island's own height and reveal textures, which change when it is built again.
func _dress_ground() -> void:
	_shadow_mat = view.make_ground_mat("gaze")
	_shadow_mat.shader = load("res://src/run/shaders/bird_shadow.gdshader")
	_shadow_mat.set_shader_parameter("reach", REACH)
	_shadow_mat.set_shader_parameter("bog_y", Island.BOG_Y)
	_shadow.material_override = _shadow_mat


func _make_crumbs() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _cached("crumb", _crumb_mesh)
	mm.instance_count = CRUMBS
	_crumbs = MultiMeshInstance3D.new()
	_crumbs.name = "Crumbs"
	_crumbs.multimesh = mm
	_crumbs.material_override = _clay(CRUMB_C, CRUMB_C)
	_crumbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crumbs.custom_aabb = AABB(Vector3(-30, -6, -24), Vector3(60, 20, 48))
	_crumbs.visible = false
	add_child(_crumbs)
	var r := RandomNumberGenerator.new()
	r.seed = 7
	_crumb_v.resize(CRUMBS)
	for i in CRUMBS:
		var a := TAU * i / CRUMBS + r.randf_range(-0.2, 0.2)
		var out := r.randf_range(1.6, 3.6)
		_crumb_v[i] = Vector3(cos(a) * out, r.randf_range(2.2, 5.0), sin(a) * out)


# ------------------------------------------------------------------ meshes

static func _cached(key: String, make: Callable) -> ArrayMesh:
	if not _meshes.has(key):
		_meshes[key] = make.call()
	return _meshes[key]


## Lists that grow into one mesh. COLOR.r = second colour, COLOR.g = crease shade, as clay_part wants them.
class Clay:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()

	func point(p: Vector3, normal: Vector3, col := Color(0, 0, 0), tex := Vector2.ZERO) -> void:
		v.append(p)
		n.append(normal)
		c.append(col)
		uv.append(tex)

	## Godot's front faces wind clockwise: turn the triangle to agree with its normals.
	func tri(a: int, b: int, d: int) -> void:
		if (v[b] - v[a]).cross(v[d] - v[a]).dot(n[a] + n[b] + n[d]) > 0.0:
			idx.append_array([a, d, b])
		else:
			idx.append_array([a, b, d])

	## A rounded clay sausage along `path` with a radius at each point, pressed to `flat` (x across, y up).
	func sausage(path: Array, radii: Array, flat := Vector2.ONE, col := Color(0, 0, 0), tip := Color(0, 0, 0), tex := Vector2.ZERO) -> void:
		const SIDES := 14
		var pts: Array[Vector3] = []
		var rad: Array[float] = []
		var tan: Array[Vector3] = []
		var lean: Array[float] = []      # angle of a cap ring: its normal leans along the path
		var cols: Array[Color] = []
		var last := path.size() - 1
		var t0: Vector3 = ((path[1] as Vector3) - (path[0] as Vector3)).normalized()
		var t1: Vector3 = ((path[last] as Vector3) - (path[last - 1] as Vector3)).normalized()
		for q: float in [1.5708, 1.05, 0.52]:
			pts.append((path[0] as Vector3) - t0 * float(radii[0]) * sin(q) * minf(flat.x, flat.y))
			rad.append(maxf(float(radii[0]) * cos(q), 0.001))
			tan.append(t0)
			lean.append(-q)
			cols.append(col)
		for i in path.size():
			var t := t0 if i == 0 else t1
			if i > 0 and i < last:
				t = ((path[i + 1] as Vector3) - (path[i - 1] as Vector3)).normalized()
			pts.append(path[i])
			rad.append(radii[i])
			tan.append(t)
			lean.append(0.0)
			cols.append(col.lerp(tip, float(i) / last))
		for q: float in [0.52, 1.05, 1.5708]:
			pts.append((path[last] as Vector3) + t1 * float(radii[last]) * sin(q) * minf(flat.x, flat.y))
			rad.append(maxf(float(radii[last]) * cos(q), 0.001))
			tan.append(t1)
			lean.append(q)
			cols.append(tip)
		var base := v.size()
		for i in pts.size():
			var t := tan[i]
			var ref := Vector3.UP if absf(t.y) < 0.92 else Vector3.BACK
			var side := t.cross(ref).normalized()
			var up := side.cross(t)
			for k in SIDES:
				var a := TAU * k / SIDES
				var p := pts[i] + (side * cos(a) * flat.x + up * sin(a) * flat.y) * rad[i]
				var out := (side * cos(a) / flat.x + up * sin(a) / flat.y).normalized()
				point(p, (out * cos(lean[i]) + t * sin(lean[i])).normalized(), cols[i], tex)
		for i in pts.size() - 1:
			for k in SIDES:
				var a := base + i * SIDES + k
				var b := base + i * SIDES + (k + 1) % SIDES
				tri(a, b, a + SIDES)
				tri(b, b + SIDES, a + SIDES)

	func ball(centre: Vector3, r: float, col := Color(0, 0, 0), tex := Vector2.ZERO, level := 3) -> void:
		var ico := BodyField.icosphere(level)
		var base := v.size()
		for q: Vector3 in ico[0]:
			point(centre + q * r, q, col, tex)
		var ix: PackedInt32Array = ico[1]
		for i in range(0, ix.size(), 3):
			tri(base + ix[i], base + ix[i + 1], base + ix[i + 2])

	func mesh() -> ArrayMesh:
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


static func _smin(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25


## The lump of the bird: a fat belly, the head and the rump melted into one.
static func _body_d(p: Vector3) -> float:
	var q := p - Vector3(0.0, -0.06, 0.08)
	var r := Vector3(0.78, 0.70, 0.76)
	var k0 := (q / r).length()
	var belly := k0 * (k0 - 1.0) / maxf((q / (r * r)).length(), 0.001)
	var head := (p - Vector3(0.0, 0.42, -0.36)).length() - 0.50
	var rump := (p - Vector3(0.0, 0.06, 0.55)).length() - 0.38
	return _smin(_smin(belly, head, 0.22), rump, 0.25)


static func _body_mesh() -> ArrayMesh:
	var m := Clay.new()
	var ico := BodyField.icosphere(4)
	var mid := Vector3(0.0, 0.08, 0.0)
	var low := Vector3(0.0, -0.66, -0.75).normalized()
	const E := 0.01
	for d: Vector3 in ico[0]:
		var t := 1.8
		for i in 28:
			t -= _body_d(mid + d * t) * 0.85
		var p := mid + d * t
		var g := Vector3(
			_body_d(p + Vector3(E, 0, 0)) - _body_d(p - Vector3(E, 0, 0)),
			_body_d(p + Vector3(0, E, 0)) - _body_d(p - Vector3(0, E, 0)),
			_body_d(p + Vector3(0, 0, E)) - _body_d(p - Vector3(0, 0, E))).normalized()
		# thumbed clay
		p += g * 0.018 * sin(p.x * 7.0 + 1.3 * sin(p.y * 6.0)) * sin(p.y * 8.0 + p.z * 5.0)
		var belly := smoothstep(0.50, 0.62, d.dot(low)) * (1.0 - smoothstep(0.14, 0.24, p.y))
		m.point(p, g, Color(belly, 0, 0))
	var ix: PackedInt32Array = ico[1]
	for i in range(0, ix.size(), 3):
		m.tri(ix[i], ix[i + 1], ix[i + 2])
	# a fan of tail feathers
	for s: float in [-1.0, 0.0, 1.0]:
		var end := Vector3(s * 0.36, 0.40 + 0.10 * (1.0 - absf(s)), 1.16 - 0.10 * absf(s))
		m.sausage([Vector3(s * 0.08, 0.14, 0.72), Vector3(s * 0.22, 0.27, 0.94), end], [0.13, 0.13, 0.10], Vector2(1.0, 0.40))
	# a tuft that never lies flat
	m.sausage([Vector3(0.0, 0.85, -0.36), Vector3(0.0, 1.03, -0.35), Vector3(0.0, 1.11, -0.21)], [0.11, 0.085, 0.060])
	m.sausage([Vector3(0.05, 0.84, -0.30), Vector3(0.14, 0.97, -0.23), Vector3(0.19, 0.98, -0.10)], [0.090, 0.070, 0.048])
	m.sausage([Vector3(-0.05, 0.84, -0.30), Vector3(-0.14, 0.95, -0.21), Vector3(-0.18, 0.93, -0.08)], [0.085, 0.065, 0.044])
	return m.mesh()


## A stubby wing from the shoulder outwards: a pad and three finger feathers.
static func _wing_mesh(side: float) -> ArrayMesh:
	var m := Clay.new()
	var f := func(x: float, y: float, z: float) -> Vector3: return Vector3(x * side, y, z)
	var none := Color(0, 0, 0)
	var dark := Color(1, 0, 0)
	m.sausage([f.call(0.0, 0.0, -0.02), f.call(0.24, 0.02, 0.0), f.call(0.48, 0.02, 0.04)], [0.25, 0.31, 0.25], Vector2(1.0, 0.50))
	m.sausage([f.call(0.38, 0.03, -0.12), f.call(0.68, 0.02, -0.12), f.call(0.90, 0.01, -0.06)], [0.15, 0.14, 0.11], Vector2(1.0, 0.60), none, dark)
	m.sausage([f.call(0.36, 0.00, 0.06), f.call(0.64, -0.01, 0.12), f.call(0.85, -0.02, 0.22)], [0.15, 0.14, 0.11], Vector2(1.0, 0.60), none, dark)
	m.sausage([f.call(0.28, -0.03, 0.17), f.call(0.48, -0.04, 0.30), f.call(0.64, -0.05, 0.43)], [0.15, 0.14, 0.11], Vector2(1.0, 0.60), none, dark)
	return m.mesh()


## A dangling leg and a foot with three fat toes, its origin at the hip. The same for both sides.
static func _foot_mesh() -> ArrayMesh:
	var m := Clay.new()
	m.sausage([Vector3.ZERO, Vector3(0.0, -0.18, 0.03), Vector3(0.0, -0.34, -0.01)], [0.085, 0.062, 0.070])
	for s: float in [-1.0, 0.0, 1.0]:
		m.sausage([Vector3(0.0, -0.34, -0.02), Vector3(s * 0.11, -0.37, -0.16), Vector3(s * 0.17, -0.42, -0.25 + 0.04 * absf(s))], [0.075, 0.062, 0.045])
	m.sausage([Vector3(0.0, -0.33, 0.02), Vector3(0.0, -0.36, 0.14)], [0.055, 0.035])
	return m.mesh()


static func _beak_up_mesh() -> ArrayMesh:
	var m := Clay.new()
	m.sausage([Vector3(0.0, 0.37, -0.70), Vector3(0.0, 0.38, -0.98), Vector3(0.0, 0.33, -1.22), Vector3(0.0, 0.22, -1.40), Vector3(0.0, 0.07, -1.47)],
		[0.27, 0.23, 0.17, 0.10, 0.035], Vector2(1.05, 0.78), Color(0, 0, 0), Color(0.75, 0, 0))
	for s: float in [-1.0, 1.0]:    # nostrils
		m.ball(Vector3(s * 0.11, 0.535, -0.98), 0.032, Color(1, 0.6, 0), Vector2.ZERO, 1)
	return m.mesh()


## The lower half, its origin at the hinge.
static func _beak_lo_mesh() -> ArrayMesh:
	var m := Clay.new()
	m.sausage([Vector3(0.0, -0.08, -0.02), Vector3(0.0, -0.11, -0.28), Vector3(0.0, -0.09, -0.50)],
		[0.20, 0.14, 0.050], Vector2(1.05, 0.62), Color(0.45, 0.15, 0), Color(0.8, 0, 0))
	return m.mesh()


static func _face_mesh() -> ArrayMesh:
	var m := Clay.new()
	for s: float in [1.0, -1.0]:
		m.ball(Vector3(s * 0.185, 0.64, -0.775), 0.150, Color(0, 0, 0), Vector2(0.0, s), 3)
		# the brow: low in the middle, high outside
		m.sausage([Vector3(s * 0.045, 0.715, -0.945), Vector3(s * 0.19, 0.80, -0.925), Vector3(s * 0.355, 0.845, -0.80)],
			[0.055, 0.068, 0.045], Vector2.ONE, Color(0, 0, 0), Color(0, 0, 0), Vector2(1.0, s))
	return m.mesh()


static func _crumb_mesh() -> ArrayMesh:
	var m := Clay.new()
	m.ball(Vector3.ZERO, 0.12, Color(0, 0, 0), Vector2.ZERO, 1)
	return m.mesh()
