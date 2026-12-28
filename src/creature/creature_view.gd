class_name CreatureView
extends Node3D
## One animal, drawn. The body is the same icosphere for everybody and a vertex shader slides it to the skin,
## so nothing is ever rebuilt: moulding, pulling and walking only change a few uniforms and transforms.
## Everything below `Body` is in body space: origin = middle of the lump, front -Z, up +Y.

enum Detail { HERD, STAR }                  # icosphere level 4 or 5
const EYES := 0
const LEGS := 1
const SHELL := 2
const FINS := 3
const SPIKES := 4
const ANTENNAE := 5
const WARM := Color("FFC36B")
const BIG := AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))

signal kicked(kind: String)                 # "pull" or "press": the owner plays the sound

var build: Build
var looks: Looks
const PUPIL_COS := 0.84                  # cosine of the pupil edge (about 33 degrees)
var kit: SpeciesKit
var field: BodyField
var detail := Detail.HERD
var joints := {}                            # "eyes", "legs_f", "legs_b", "fins", "antennae" -> Array[ClayJoin], right then left
var body: Node3D
var skin_mi: MeshInstance3D
var shell_mi: MeshInstance3D
var spike_mm: MultiMeshInstance3D

var shown := 0                              # which genes are drawn (bit per gene)
var gscale := [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]   # a part shrinks to nothing as it flies away
var away: Array[Vector3] = []               # per joint slot: where the hand holds the part's root, relative to its anchor
var lid_add := 0.0                          # asked for by the owner: 0 wide, 2.4 shut
var wide := 0.0                             # eyes opened wider, 0..1
var shell_lift := SpeciesKit.SHELL_LIFT
var shell_reach_k := 1.0
var spike_k := 1.0
var phase := 0.0                            # gait phase in whole cycles

var _slots: Array = []                      # 12 ClayJoin or null
var _slot_gene := [1, 1, 1, 1, 3, 3, 5, 5, 0, 0, -1, -1]
var _legs_t: Array[MeshInstance3D] = []
var _feet: Array[MeshInstance3D] = []
var _eye_mi: Array[MeshInstance3D] = []
var _lid_mi: Array[MeshInstance3D] = []
var _stalk_t: Array[MeshInstance3D] = []
var _ant_t: Array[MeshInstance3D] = []
var _tip_mi: Array[MeshInstance3D] = []
var _fin_mi: Array[MeshInstance3D] = []
var _neck: Array = []
var _stub: Array = []
var _gene_nodes: Array = [[], [], [], [], [], []]
var _all: Array[GeometryInstance3D] = []
var _eye_set := {}

var _time := 0.0
var _seed_off := 0.0
var _spring := 1.0
var _spring_v := 0.0
var _blink_t := 0.0
var _blink_next := 3.0
var _glance_t := 0.0
var _glance := Vector3(0, 0, -1)
var look_range := 24.0                  # degrees the pupil may leave the camera direction (showcase creature only)
var _look_world := Vector3.INF
var _look_age := 9.0
var _look_cur: Array[Vector3] = [Vector3(0, 0, -1), Vector3(0, 0, -1)]
var _tint := 1.0
var _foot_cur: Array[Vector4] = [Vector4(), Vector4(), Vector4(), Vector4()]
var _offsets := PackedFloat32Array()
var _reach := 0.4
var _roll := 0.0
var _tumble := 0.0
var _eat := 0.0
var _duck := 0.0
var _lean := 0.0
var _creep := 0.0
var _moving := 0.0
var _last_spike_k := 1.0
var _ankle_b: Array[Vector3] = [Vector3(), Vector3(), Vector3(), Vector3()]
var _ground := Callable()
var _gait := "roll"
var _hop_land := false
var _hgt := -1.0
var _rng := RandomNumberGenerator.new()


func setup(p_build: Build, p_looks: Looks, p_detail: Detail, p_kit: SpeciesKit = null) -> void:
	build = p_build
	looks = p_looks
	detail = p_detail
	kit = p_kit if p_kit != null else SpeciesKit.new(build, looks, 4 if detail == Detail.HERD else 5, detail == Detail.HERD)
	field = kit.field
	shown = build.mask
	away.resize(12)
	_slots.resize(12)
	_neck.resize(12)
	_stub.resize(12)
	_rng.randomize()
	_seed_off = _rng.randf() * 20.0
	_blink_next = _rng.randf_range(2.0, 5.0)
	_blink_t = _rng.randf() * 2.0
	_tint = _rng.randf_range(0.94, 1.06)
	_build_nodes()
	_make_joints()
	_measure_gait()
	_set_tint()
	_spikes_transforms(1.0)
	_apply_shell()
	pose({"dt": 0.0, "time": 0.0})


func _want(g: int) -> bool:
	return detail == Detail.STAR or build.mask & (1 << g) != 0


func _mi(mesh: Mesh, mat: Material, gene: int, moved_by_shader := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	if moved_by_shader:
		m.custom_aabb = BIG
	body.add_child(m)
	_all.append(m)
	if gene >= 0:
		_gene_nodes[gene].append(m)
	return m


func _build_nodes() -> void:
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	skin_mi = _mi(SpeciesKit.skin_mesh(kit.level), kit.mats["body"], -1, true)
	skin_mi.name = "Skin"
	var tube := SpeciesKit.tube_mesh()
	var tmat: ShaderMaterial = kit.mats["tube"]
	var pmat: ShaderMaterial = kit.mats["part"]
	if _want(SHELL):
		shell_mi = _mi(SpeciesKit.shell_mesh(), kit.mats["shell"], SHELL, true)
		shell_mi.name = "Shell"
	if _want(LEGS):
		for i in 4:
			_legs_t.append(_mi(tube, tmat, LEGS, true))
			_feet.append(_mi(SpeciesKit.part_mesh("foot_" + Looks.SHAPES["legs"][looks.shape[1]]), pmat, LEGS))
	if _want(ANTENNAE):
		for i in 2:
			_ant_t.append(_mi(tube, tmat, ANTENNAE, true))
			_tip_mi.append(_mi(SpeciesKit.part_mesh("tip_" + Looks.SHAPES["antennae"][looks.shape[5]]), pmat, ANTENNAE))
	if _want(FINS):
		for i in 2:
			_fin_mi.append(_mi(SpeciesKit.part_mesh("fin_" + Looks.SHAPES["fins"][looks.shape[3]]), kit.mats["fused"], FINS, true))
	if _want(EYES):
		var stalk: bool = Looks.SHAPES["eyes"][looks.shape[0]] == "stalk"
		for i in kit.eyes.size():
			if stalk:
				_stalk_t.append(_mi(tube, tmat, EYES, true))
			_eye_mi.append(_mi(SpeciesKit.eyeball_mesh(), kit.mats["eye"], EYES))
			_eye_set[_eye_mi[-1]] = true
			_lid_mi.append(_mi(SpeciesKit.part_mesh("lid_plain"), pmat, EYES))
			_lid_mi[-1].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF     # it only speckles the eyeball it lies on, and that casts the same shadow
	if _want(SPIKES):
		spike_mm = MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = SpeciesKit.part_mesh("spike_" + Looks.SHAPES["spikes"][looks.shape[4]])
		mm.instance_count = 0
		spike_mm.multimesh = mm
		spike_mm.material_override = kit.mats["spike"]
		body.add_child(spike_mm)
		_all.append(spike_mm)
		_gene_nodes[SPIKES].append(spike_mm)
	if detail == Detail.STAR:
		for s in 12:
			if _slot_gene[s] < 0:
				continue
			_neck[s] = _mi(tube, tmat, _slot_gene[s], true)
			_stub[s] = _mi(tube, tmat, _slot_gene[s], true)
			(_neck[s] as MeshInstance3D).visible = false
			(_stub[s] as MeshInstance3D).visible = false


func _make_joints() -> void:
	if detail != Detail.STAR:
		return
	var thick := [0.124, 0.124, 0.124, 0.124, 0.071, 0.071, 0.062, 0.062, 0.085, 0.085]
	for s in 10:
		var j := ClayJoin.new()
		j.thick = thick[s]
		var g: int = _slot_gene[s]
		if shown & (1 << g):
			j.rest()
		else:
			j.phase = ClayJoin.Phase.OFF
			j.joined = false
		_slots[s] = j
	joints = {
		"legs_f": [_slots[0], _slots[1]], "legs_b": [_slots[2], _slots[3]], "fins": [_slots[4], _slots[5]],
		"antennae": [_slots[6], _slots[7]], "eyes": [_slots[8], _slots[9]], "spikes": [], "shell": [],
	}


func slots_of(gene: int) -> Array[int]:
	var out: Array[int] = []
	for s in 10:
		if _slot_gene[s] == gene:
			out.append(s)
	return out


func joint_slot(s: int) -> ClayJoin:
	return _slots[s]


func _measure_gait() -> void:
	_gait = Species.gait(kit.worn)
	if kit.legs.is_empty():
		return
	var feet := PackedVector2Array()
	var zmin := INF
	var zmax := -INF
	var hip_y := 0.0
	for L in kit.legs:
		var a: Vector3 = L.ankle
		feet.append(Vector2(a.x, a.z))
		zmin = minf(zmin, a.z)
		zmax = maxf(zmax, a.z)
		hip_y += (L.hip as Vector3).y + kit.height
	_offsets = Gait.offsets(feet)
	_reach = Gait.reach_of(hip_y / 4.0, zmax - zmin)


## After the clay was moulded or a part came on or off: the places moved, so redo what depends on them.
func refresh(with_spikes := true) -> void:
	kit.layout(with_spikes)
	_measure_gait()
	if with_spikes:
		_spikes_transforms(spike_k)
	_apply_shell()


func set_form(balls: Array[Vector4], with_spikes := true) -> void:
	kit.set_balls(balls)
	refresh(with_spikes)


## `draw`: also show exactly these parts. The creator passes false while a part is still flying.
func set_worn(mask: int, draw := true) -> void:
	if draw:
		shown = mask
	kit.worn = mask
	refresh()


func _spikes_transforms(k: float) -> void:
	if spike_mm == null:
		return
	var mm := spike_mm.multimesh
	var n := kit.spikes.size()
	if mm.instance_count != n:
		mm.instance_count = n
	for i in n:
		var t: Transform3D = kit.spikes[i]
		if k < 0.999:
			# k = how much is left. A wave from the front to the back: each one is gone by the time the wave reaches it
			var f := clampf(inverse_lerp(-0.9, 0.9, t.origin.z), 0.0, 1.0)
			var s := clampf(1.0 - ((1.0 - k) * 1.6 - f * 0.6), 0.0, 1.0)
			t = Transform3D(t.basis.scaled(Vector3.ONE * s), t.origin)
		mm.set_instance_transform(i, t)
	_last_spike_k = k


func _apply_shell() -> void:
	if shell_mi == null:
		return
	kit.push_shell(looks.shell_axis, kit.shell_reach() * shell_reach_k, shell_lift * kit.lng(2))


func _set_tint() -> void:
	for n in _all:
		if _eye_set.has(n):
			continue
		n.set_instance_shader_parameter("tint", Color(_tint, _tint, _tint, 1.0))
		n.set_instance_shader_parameter("glow", Color(0, 0, 0, 0))
	for n in _eye_mi:
		n.set_instance_shader_parameter("glow", Color(0, 0, 0, 0))


func set_tint(v: float) -> void:
	_tint = v
	for n in _all:
		if _eye_set.has(n):
			continue
		n.set_instance_shader_parameter("tint", Color(v, v, v, 1.0))


## Shine for one gene (0..5) or the whole animal (-1).
func glow(gene: int, colour: Color, amount: float) -> void:
	var c := Color(colour.r, colour.g, colour.b, amount)
	if gene < 0:
		for n in _all:
			n.set_instance_shader_parameter("glow", c)
	else:
		for n: GeometryInstance3D in _gene_nodes[gene]:
			n.set_instance_shader_parameter("glow", c)
		if gene == SHELL and shell_mi:
			shell_mi.set_instance_shader_parameter("glow", c)


## 1 = all spikes on, 0 = none (they go in a wave from the front to the back).
func set_spike_amount(k: float) -> void:
	spike_k = k
	_spikes_transforms(k)


## 1 = the shell on the body, 0 = lifted off and gone.
func set_shell_amount(k: float) -> void:
	shell_reach_k = maxf(0.001, k)
	shell_lift = lerpf(0.5, SpeciesKit.SHELL_LIFT, k)
	_apply_shell()


func kick(amount: float) -> void:
	_spring_v += amount * 14.0


func blink_now() -> void:
	_blink_t = 0.0
	_blink_next = _rng.randf_range(2.0, 5.0)


func look_at_point(world: Vector3) -> void:
	_look_world = world
	_look_age = 0.0


func ground_height() -> float:
	return kit.height


# ------------------------------------------------------------------------------------ the frame

## One frame. `p`: dt, time, moved (metres since last frame), speed, kind (gait), state (RunRecord.State), sink 0..1,
## wind 0..1, ground (Callable(Vector2) -> float), axis (tumble axis, creature frame), death {cause, t}.
func pose(p: Dictionary) -> void:
	var dt: float = p.get("dt", 0.016)
	var time: float = p.get("time", _time + dt)
	_time = time + _seed_off
	var state: int = p.get("state", RunRecord.State.WALK)
	var moved: float = p.get("moved", 0.0)
	var speed: float = p.get("speed", moved / maxf(dt, 0.001))
	var sink: float = p.get("sink", 0.0)
	var wind: float = p.get("wind", 0.0)
	var kind: String = p.get("kind", _gait)
	if p.has("ground"):
		_ground = p["ground"]
	if _hgt < 0.0 or detail == Detail.HERD:
		_hgt = kit.height
	else:
		_hgt = lerpf(_hgt, kit.height, 1.0 - exp(-dt * 12.0))
	var half := -kit.low
	var gap := kit.height - half
	var dead: bool = state == RunRecord.State.DEAD
	var dtt := p.get("death", {}) as Dictionary

	# ---- life
	_spring_v += (-180.0 * (_spring - 1.0) - 9.0 * _spring_v) * dt
	_spring += _spring_v * dt
	_spring = clampf(_spring, 0.55, 1.6)
	var breath := 1.0 + 0.012 * sin(_time * 2.1)
	_blink_t += dt
	var blink := 0.0
	if _blink_t > _blink_next:
		var u := _blink_t - _blink_next
		blink = 2.4 * (u / 0.05 if u < 0.05 else maxf(0.0, 1.0 - (u - 0.05) / 0.09))
		if u > 0.14:
			_blink_t = 0.0
			_blink_next = _rng.randf_range(2.0, 5.0)
	_look_age += dt
	_glance_t -= dt
	if _glance_t <= 0.0:
		_glance_t = _rng.randf_range(1.5, 4.0)
		_glance = Vector3(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-0.15, 0.35), -1.0).normalized()

	# ---- how it moves
	var on := clampf(speed / 0.2, 0.0, 1.0)
	_moving = lerpf(_moving, 1.0 if speed > 0.12 else 0.0, 1.0 - exp(-dt * 12.0))
	var move := Vector3.ZERO
	var turn := Vector3.ZERO
	var sc := Vector3.ONE
	var squash_walk := false
	var creeping := kind == "roll" and build.form.x >= 1
	match kind:
		"stride":
			phase += moved / Gait.cycle("stride", _reach)
		"hop":
			phase += moved / Gait.cycle("hop", _reach)
		"glide":
			phase += moved / Gait.cycle("glide", _reach)
		"roll":
			if creeping:
				phase += moved / 0.6
				squash_walk = true
			else:
				_roll -= moved / maxf(half, 0.2)
				if on < 0.05 and not dead:         # standing: rock back until the face is up
					_roll = lerpf(_roll, roundf(_roll / TAU) * TAU, 1.0 - exp(-dt * 3.0))
	if kind != "roll" or not squash_walk:
		var g := Gait.body(kind, phase, 2.0 * half, on)
		move = g[0]
		turn = g[1]
		sc = g[2]
	if squash_walk:
		var s := sin(phase * TAU) * on
		sc = Vector3(1.0, 1.0 - 0.08 * s, 1.0 + 0.12 * s)

	# states
	var duck_goal := 1.0 if state == RunRecord.State.DUCK else 0.0
	_duck = lerpf(_duck, duck_goal, 1.0 - exp(-dt * 14.0))
	var lid_state := 0.0
	var tumbling := state == RunRecord.State.TUMBLE
	var axis: Vector3 = p.get("axis", Vector3.RIGHT)
	var tumble_rot := Basis.IDENTITY
	if tumbling:
		_tumble += maxf(speed, 0.6) / 0.5 * dt
		tumble_rot = Basis(axis, _tumble)
		move.y += absf(sin(_tumble)) * 0.25
		lid_state = -0.3
	else:
		_tumble = lerpf(_tumble, roundf(_tumble / TAU) * TAU, 1.0 - exp(-dt * 6.0))
		tumble_rot = Basis(axis, _tumble) if absf(_tumble) > 0.01 else Basis.IDENTITY
	var eat_pitch := 0.0
	if state == RunRecord.State.EAT:
		_eat += dt
		eat_pitch = -0.28 * maxf(0.0, sin(_eat * TAU / 0.9)) if _eat < 1.8 else 0.0
		lid_state = 0.6
	else:
		_eat = 0.0
	if _duck > 0.02:
		lid_state = maxf(lid_state, 1.6 * _duck)
	var death_scale := Vector3.ONE
	var death_lift := 0.0
	var death_rot := Basis.IDENTITY
	if dead:
		var t: float = dtt.get("t", 0.0)
		var cause: int = dtt.get("cause", 0)
		var melt := clampf((t - 0.5) / 0.7, 0.0, 1.0)
		match cause:
			RunRecord.Cause.KNOCKS:
				death_rot = Basis(Vector3.RIGHT, PI * (1.0 - pow(1.0 - clampf(t / 0.5, 0.0, 1.0), 2.0)))
				death_lift = half * 0.2
				lid_state = 2.0
			RunRecord.Cause.HUNGER:
				var sit := clampf(t / 0.5, 0.0, 1.0)
				death_scale = Vector3.ONE * lerpf(1.0, 0.7, clampf(t / 1.0, 0.0, 1.0))
				death_rot = Basis(Vector3.RIGHT, 0.15 * sit) * Basis(Vector3.BACK, 1.4 * clampf((t - 0.5) / 0.5, 0.0, 1.0))
				lid_state = 2.4 * clampf(t / 0.4, 0.0, 1.0)
			RunRecord.Cause.GAZE:
				set_tint(lerpf(_tint, 0.25, clampf(t / 0.8, 0.0, 1.0)))
				death_scale = Vector3(1.0 + 0.1 * melt, 1.0 - 0.97 * melt, 1.0 + 0.1 * melt)      # melts flat like the others, so the drop it leaves takes over without a pop
				lid_state = 1.0
			RunRecord.Cause.BOG:
				lid_state = -0.3
			_:
				lid_state = 1.0
		if cause != RunRecord.Cause.GAZE:
			death_scale *= Vector3(1.0 + 0.12 * melt, 1.0 - 0.97 * melt, 1.0 + 0.12 * melt) if cause == RunRecord.Cause.KNOCKS or cause == RunRecord.Cause.HUNGER else Vector3.ONE
		_moving = 0.0

	# lean with the slope, from the ground in front and behind
	var lean := 0.0
	if _ground.is_valid() and not dead:
		var fwd := -global_transform.basis.z
		var o := Vector2(global_position.x, global_position.z)
		var f := Vector2(fwd.x, fwd.z)
		lean = atan2(float(_ground.call(o + f * 0.45)) - float(_ground.call(o - f * 0.45)), 0.9)
		lean = clampf(lean, -0.35, 0.35)
	_lean = lerpf(_lean, lean, 1.0 - exp(-dt * 8.0))

	var sy := _spring
	var wob := Vector3(1.0 / sqrt(sy), sy, 1.0 / sqrt(sy))
	var scale_all := sc * wob * death_scale * Vector3(1.0, breath, 1.0)
	scale_all.y *= 1.0 - 0.3 * _duck
	var sunk := sink * 0.9 * 2.0 * half
	var origin := Vector3(0.0, _hgt + move.y - _duck * (gap * 0.9 + 0.3 * half) + death_lift - sunk, move.z)
	if kit.legs.is_empty() or not (kit.worn & Species.LEGS):
		origin.y -= 0.0
	var rot := Basis.from_euler(Vector3(turn.x + _lean + eat_pitch, turn.y, turn.z)) * death_rot
	if wind > 0.02 and not tumbling and not dead and p.has("axis"):      # the gust pushes at whoever still stands
		rot = Basis(axis, wind * (0.16 + 0.05 * sin(_time * 11.0))) * rot
	rot = tumble_rot * rot
	body.transform = Transform3D(rot * Basis.from_scale(scale_all), origin)
	skin_mi.set_instance_shader_parameter("asleep", 0.0 if shown & Species.EYES else 1.0)
	if kind == "roll" and not creeping and skin_mi:
		var rb := Basis(Vector3.RIGHT, _roll)
		skin_mi.transform = Transform3D(rb, Vector3.ZERO)
		if shell_mi:
			shell_mi.transform = Transform3D(rb, Vector3.ZERO)
	elif skin_mi and skin_mi.transform != Transform3D.IDENTITY:
		skin_mi.transform = Transform3D.IDENTITY
		if shell_mi:
			shell_mi.transform = Transform3D.IDENTITY

	# ---- joints (creator only): they decide the collars and necks
	var jarr := PackedVector4Array()
	var any_joint := false
	if detail == Detail.STAR:
		jarr.resize(12)
		for s in 10:
			var j: ClayJoin = _slots[s]
			var g: int = _slot_gene[s]
			_joint_place(j, s)
			j.tick(dt, away[s])
			var b := j.ball
			if g == EYES and not (_stalk_t.size() > 0) and j.phase == ClayJoin.Phase.ON:
				b.w = 0.0
			jarr[s] = b
			if j.snapped_now:
				kick(-0.10)
				kicked.emit("pull")
			if j.joined_now:
				kick(0.12)
				kicked.emit("press")
			_show_neck(s, j)
		kit.push_joints(jarr)

	# ---- feet
	var bt_inv := body.transform.affine_inverse()
	var feet_dy := [0.0, 0.0, 0.0, 0.0]
	if _ground.is_valid() and not kit.legs.is_empty():
		var gy := global_position.y
		for i in 4:
			var a: Vector3 = kit.legs[i].ankle
			var w := global_transform * Vector3(a.x, 0.0, a.z)
			feet_dy[i] = float(_ground.call(Vector2(w.x, w.z))) - gy
	var tumble_limp := tumbling or dead
	for i in (4 if not kit.legs.is_empty() else 0):
		var L: Dictionary = kit.legs[i]
		var rest: Vector3 = L.ankle
		var target := Vector4()
		if kind == "stride" and not tumble_limp:
			target = Gait.foot(phase, _offsets[i], _reach, 0.16)
		if _moving > 0.5 or tumble_limp:
			_foot_cur[i] = target
		else:
			var rate := 1.0 - exp(-dt * (9.0 - 1.5 * i))
			var c := _foot_cur[i]
			c.z = lerpf(c.z, 0.0, rate)
			c.w = lerpf(c.w, 0.0, rate)
			c.y = 0.07 * minf(1.0, absf(c.z) / maxf(_reach * 0.5, 0.05)) if absf(c.z) > 0.004 else 0.0
			_foot_cur[i] = c
		var fc := _foot_cur[i]
		var ankle_c := Vector3(rest.x, rest.y + _hgt + float(feet_dy[i]), rest.z) + Vector3(fc.x, fc.y, fc.z)
		var ankle_b := bt_inv * ankle_c
		if tumble_limp:
			ankle_b = rest + Vector3(0.05 * sin(_time * 9.0 + i), 0.04 * sin(_time * 7.0 + i * 2.0), 0.0) * (1.0 if tumbling else 0.0)
		_ankle_b[i] = ankle_b
		_foot_pitch[i] = fc.w
	_apply_parts(dt, time, kind, wind, lid_state, blink)


var _foot_pitch := [0.0, 0.0, 0.0, 0.0]


func _joint_place(j: ClayJoin, s: int) -> void:
	match s:
		0, 1, 2, 3:
			var L: Dictionary = kit.legs[s]
			j.anchor = L.anchor
			j.out = L.out
		4, 5:
			var F: Dictionary = kit.fins[s - 4]
			j.anchor = F.anchor
			j.out = F.n
		6, 7:
			var A: Dictionary = kit.ants[s - 6]
			j.anchor = A.anchor
			j.out = A.n
		8, 9:
			if s - 8 < kit.eyes.size():
				var E: Dictionary = kit.eyes[s - 8]
				j.anchor = E.anchor
				j.out = E.n


func _show_neck(s: int, j: ClayJoin) -> void:
	var nk: MeshInstance3D = _neck[s]
	var sb: MeshInstance3D = _stub[s]
	if nk == null:
		return
	nk.visible = j.neck_on
	if j.neck_on:
		nk.set_instance_shader_parameter("p0", j.neck[0])
		nk.set_instance_shader_parameter("p1", j.neck[1])
		nk.set_instance_shader_parameter("p2", j.neck[2])
		nk.set_instance_shader_parameter("how", j.how)
	sb.visible = j.stub_on
	if j.stub_on:
		sb.set_instance_shader_parameter("p0", j.neck[0])
		sb.set_instance_shader_parameter("p1", j.neck[1])
		sb.set_instance_shader_parameter("p2", j.neck[2])
		sb.set_instance_shader_parameter("how", j.stub_how)


func _v4(v: Vector3, r: float) -> Vector4:
	return Vector4(v.x, v.y, v.z, r)


func _tube(n: MeshInstance3D, a: Vector3, ra: float, b: Vector3, rb: float, c: Vector3, rc: float, fuse: float) -> void:
	n.set_instance_shader_parameter("p0", _v4(a, ra))
	n.set_instance_shader_parameter("p1", _v4(b, rb))
	n.set_instance_shader_parameter("p2", _v4(c, rc))
	n.set_instance_shader_parameter("how", Vector4(fuse, 0.0, 0.0, 0.0))


func _apply_parts(dt: float, time: float, kind: String, wind: float, lid_state: float, blink: float) -> void:
	# legs and feet
	if not _legs_t.is_empty():
		var vis: bool = (shown & Species.LEGS) != 0 and float(gscale[LEGS]) > 0.01
		var gs: float = gscale[LEGS]
		for i in 4:
			_legs_t[i].visible = vis
			_feet[i].visible = vis
			if not vis:
				continue
			var L: Dictionary = kit.legs[i]
			var a := away[i]
			var held := a.length() > 0.01
			var hip: Vector3 = L.hip
			var ankle: Vector3 = L.ankle if held else _ankle_b[i]
			var knee_off := Vector3(float(L.side) * looks.knee_out, looks.knee_out * 0.5, 0.0)
			var knee := (hip + ankle) * 0.5 + knee_off
			var w: float = L.w
			hip = hip + a
			knee = hip + (knee + a - hip) * gs if gs < 0.999 else knee + a
			ankle = hip + (ankle + a - hip) * gs if gs < 0.999 else ankle + a
			_tube(_legs_t[i], hip, SpeciesKit.LEG_ROOT * gs, knee, SpeciesKit.KNEE_R * gs, ankle, 0.10 * w * gs, 0.0 if held else 0.13)
			var fb := Basis(Vector3.UP, -float(L.side) * 0.25) * Basis(Vector3.RIGHT, float(_foot_pitch[i]) if not held else 0.0)
			_feet[i].transform = Transform3D(fb.scaled(Vector3.ONE * w * gs), ankle)
	# antennae
	if not _ant_t.is_empty():
		var vis: bool = (shown & Species.ANTENNAE) != 0 and float(gscale[ANTENNAE]) > 0.01
		var gs: float = gscale[ANTENNAE]
		for i in 2:
			_ant_t[i].visible = vis
			_tip_mi[i].visible = vis
			if not vis:
				continue
			var A: Dictionary = kit.ants[i]
			var a := away[6 + i]
			var k: float = A.k * gs
			var kw: float = k * float(A.w)
			var p0: Vector3 = A.p0
			var sway := Vector3(0.02 * sin(_time * 2.3 + i * 2.0) + 0.03 * wind * sin(_time * 14.0 + i), 0.0, 0.015 * sin(_time * 1.7 + i))
			var p1: Vector3 = p0 + (A.p1 - p0) * gs + a + sway * 0.4
			var p2: Vector3 = p0 + (A.p2 - p0) * gs + a + sway
			var q0 := p0 + a
			_tube(_ant_t[i], q0, 0.065 * kw, p1, 0.045 * kw, p2, 0.040 * kw, 0.0 if a.length() > 0.01 else 0.10)
			var y := (p2 - p1).normalized()
			var x := y.cross(Vector3(0, 0, 1)).normalized()
			_tip_mi[i].transform = Transform3D(Basis(x, y, x.cross(y)).scaled(Vector3.ONE * kw), p2)
	# fins
	if not _fin_mi.is_empty():
		var vis: bool = (shown & Species.FINS) != 0 and float(gscale[FINS]) > 0.01
		var gs: float = gscale[FINS]
		for i in 2:
			_fin_mi[i].visible = vis
			if not vis:
				continue
			var F: Dictionary = kit.fins[i]
			var a := away[4 + i]
			var side: float = F.side
			var ang := Gait.fin(kind, phase, side, _time, wind) * side
			var lay: Vector3 = (F.lay as Vector3).rotated(Vector3.BACK, ang)
			var x: Vector3 = lay.cross(Vector3(0, 0.75, 0.65)).normalized()
			var fl: float = F.long
			var fw: float = F.wide
			x *= fw
			lay *= fl
			var at: Vector3 = F.at
			var n := _fin_mi[i]
			n.set_instance_shader_parameter("at", Vector4(at.x + a.x, at.y + a.y, at.z + a.z, float(F.k) * gs))
			n.set_instance_shader_parameter("ax", Vector4(x.x, x.y, x.z, 0.0 if a.length() > 0.01 else 0.13))
			n.set_instance_shader_parameter("ay", Vector4(lay.x, lay.y, lay.z, 1.0 / (fl * fw)))
	# shell and spikes
	if shell_mi:
		shell_mi.visible = (shown & Species.SHELL) != 0 and float(gscale[SHELL]) > 0.01
	if spike_mm:
		spike_mm.visible = (shown & Species.SPIKES) != 0
	# eyes
	if not _eye_mi.is_empty():
		var vis: bool = (shown & Species.EYES) != 0 and float(gscale[EYES]) > 0.01
		var gs: float = gscale[EYES]
		var sleepy: bool = Looks.SHAPES["eyes"][looks.shape[0]] == "sleepy"
		var lid: float = looks.lid
		if sleepy:
			lid = maxf(lid, 0.75)
		lid = clampf(lid + lid_state + lid_add - wide * lid, -0.4, 2.4)
		lid = maxf(lid, blink) if lid < blink else lid
		var front := Vector3(0, 0, -1)
		for i in _eye_mi.size():
			_eye_mi[i].visible = vis
			_lid_mi[i].visible = vis
			if not _stalk_t.is_empty():
				_stalk_t[i].visible = vis
			if not vis:
				continue
			var E: Dictionary = kit.eyes[i]
			var a := away[8 + i]
			var r: float = float(E.r) * gs
			var pos: Vector3 = E.pos
			if E.stalk:
				var root: Vector3 = E.root
				var mid: Vector3 = E.mid
				var k: float = E.k
				var p2: Vector3 = root + (pos - root) * gs + a
				_tube(_stalk_t[i], root + a, 0.09 * k * gs, root + (mid - root) * gs + a, 0.055 * k * gs, p2, 0.09 * k * gs, 0.0 if a.length() > 0.01 else 0.10)
				pos = p2
			else:
				pos = pos + a
			# where it looks
			var goal := _glance
			if _look_age < 0.4 and _look_world.is_finite():
				goal = ((body.global_transform.affine_inverse() * _look_world) - pos).normalized()
			elif _moving > 0.5:
				goal = Vector3(0.0, 0.05, -1.0).normalized()
			var cam := get_viewport().get_camera_3d() if detail == Detail.STAR and is_inside_tree() else null
			if cam != null:
				# showcase creature: the pupil stays on the part of the eye the camera can see, and rests on the player
				var cdir := ((body.global_transform.affine_inverse() * cam.global_position) - pos).normalized()
				if _look_age >= 0.4 or not _look_world.is_finite():
					goal = cdir
				var lim := deg_to_rad(look_range)
				var ang := goal.angle_to(cdir)
				if ang > lim:
					goal = cdir.slerp(goal, lim / ang)
			elif goal.angle_to(front) > deg_to_rad(60.0):
				goal = front.slerp(goal, deg_to_rad(60.0) / goal.angle_to(front))
			_look_cur[i] = _look_cur[i].lerp(goal, 1.0 - exp(-dt * 14.0)).normalized()
			var lc := _look_cur[i]
			_eye_mi[i].transform = Transform3D(Basis.from_scale(Vector3.ONE * r), pos)
			_eye_mi[i].set_instance_shader_parameter("look", Vector4(lc.x, lc.y, lc.z, PUPIL_COS))
			var n: Vector3 = E.n
			var face := Vector3(n.x * 0.5, 0.0, -1.0)
			var yaw := atan2(-face.x, -face.z)
			var bs := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.95 - lid) * Basis(Vector3.BACK, float(E.side) * looks.frown)
			_lid_mi[i].transform = Transform3D(bs.scaled(Vector3.ONE * r / 0.18), pos)


# ------------------------------------------------------------------------------------ picking and outlines

func _ray_seg(o: Vector3, d: Vector3, a: Vector3, b: Vector3) -> Vector2:
	# closest approach of the ray to the segment: (distance, t along the ray)
	var u := b - a
	var w0 := a - o
	var bb := u.dot(d)
	var aa := u.dot(u)
	var den := aa - bb * bb
	var s := 0.0
	if den > 1e-8:
		s = clampf((bb * d.dot(w0) - u.dot(w0)) / den, 0.0, 1.0)
	var pa := a + u * s
	var t := maxf((pa - o).dot(d), 0.0)
	return Vector2((o + d * t).distance_to(pa), t)


func _ray_ball(o: Vector3, d: Vector3, c: Vector3, r: float) -> float:
	var oc := o - c
	var b := oc.dot(d)
	var disc := b * b - (oc.dot(oc) - r * r)
	if disc < 0.0:
		return INF
	var t := -b - sqrt(disc)
	return t if t > 0.0 else (-b + sqrt(disc) if -b + sqrt(disc) > 0.0 else INF)


## What is under a world ray: {"kind": "part"|"body"|"", "gene", "side", "leg_pair", "slot", "point", "ball", "q"}.
func part_at(from: Vector3, dir: Vector3) -> Dictionary:
	var inv := body.global_transform.affine_inverse()
	var o := inv * from
	var d := (inv.basis * dir).normalized()
	var best := {"kind": "", "gene": -1, "side": 0.0, "leg_pair": 0, "slot": -1, "point": Vector3.ZERO, "ball": 0, "q": Vector3.ZERO, "tp": INF}
	var cand := func(gene: int, slot: int, t: float, side: float, pair: int) -> void:
		if t < float(best["tp"]):
			best["tp"] = t           # (a lambda gets copies of plain locals, so the nearest hit lives in the dictionary)
			best["kind"] = "part"
			best["gene"] = gene
			best["slot"] = slot
			best["side"] = side
			best["leg_pair"] = pair
	if shown & Species.EYES and not _eye_mi.is_empty():
		for i in kit.eyes.size():
			var E: Dictionary = kit.eyes[i]
			var pos: Vector3 = E.pos
			var t := _ray_ball(o, d, pos, float(E.r) * 1.25)
			if E.stalk:
				var sg := _ray_seg(o, d, E.root, E.pos)
				if sg.x < 0.09 * float(E.k) + 0.05:
					t = minf(t, sg.y)
			if t < INF:
				cand.call(EYES, 8 + i, t, E.side, 0)
	if shown & Species.LEGS and not _legs_t.is_empty():
		for i in 4:
			var L: Dictionary = kit.legs[i]
			var a: Vector3 = L.hip
			var an: Vector3 = _ankle_b[i] if not (away[i].length() > 0.01) else L.ankle
			var k: Vector3 = (a + an) * 0.5 + Vector3(float(L.side) * looks.knee_out, looks.knee_out * 0.5, 0.0)
			var s1 := _ray_seg(o, d, a, k)
			var s2 := _ray_seg(o, d, k, an)
			var tt := INF
			if s1.x < 0.13 + 0.06:
				tt = s1.y
			if s2.x < 0.11 + 0.06:
				tt = minf(tt, s2.y)
			tt = minf(tt, _ray_ball(o, d, an + Vector3(0, -0.08, 0), 0.25 * float(L.w) / 0.8))
			if tt < INF:
				cand.call(LEGS, i, tt, L.side, L.pair)
	if shown & Species.FINS and not _fin_mi.is_empty():
		for i in 2:
			var F: Dictionary = kit.fins[i]
			var t := _ray_ball(o, d, (F.at as Vector3) + (F.lay as Vector3) * 0.35 * float(F.long), 0.3 * float(F.k) * maxf(float(F.long), float(F.wide)))
			if t < INF:
				cand.call(FINS, 4 + i, t, F.side, 0)
	if shown & Species.ANTENNAE and not _ant_t.is_empty():
		for i in 2:
			var A: Dictionary = kit.ants[i]
			var s1 := _ray_seg(o, d, A.p0, A.p1)
			var s2 := _ray_seg(o, d, A.p1, A.p2)
			var tt := INF
			if s1.x < 0.12:
				tt = s1.y
			if s2.x < 0.12:
				tt = minf(tt, s2.y)
			tt = minf(tt, _ray_ball(o, d, A.p2, 0.16 * float(A.k) * float(A.w)))
			if tt < INF:
				cand.call(ANTENNAE, 6 + i, tt, A.side, 0)
	var best_t: float = best["tp"]
	var hit := field.hit(o, d)
	var tb := INF
	if hit.is_finite():
		tb = (hit - o).dot(d)
		var q := field.direction_of(hit)
		best["point"] = hit
		best["q"] = q
		var bi := 0
		var bd := INF
		for i in 4:
			var bb := field.ball[i]
			var dd := hit.distance_to(Vector3(0, bb.x, bb.y))
			if dd < bd:
				bd = dd
				bi = i
		best["ball"] = bi
		if best_t >= tb + 0.1 or best["kind"] == "":
			best["kind"] = "body"
			best["gene"] = -1
			best["slot"] = -1
			if shown & Species.SHELL and shell_mi and q.dot(looks.shell_axis) > cos(kit.shell_reach()):
				best["kind"] = "part"
				best["gene"] = SHELL
			elif shown & Species.SPIKES:
				for sp in kit.spikes:
					if hit.distance_to(sp.origin) < 0.16:
						best["kind"] = "part"
						best["gene"] = SPIKES
						break
	best["t"] = minf(best_t, tb)
	return best


func _mesh_points(name: String, every := 5) -> PackedVector3Array:
	var out := PackedVector3Array()
	var m := SpeciesKit.part_mesh(name)
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in range(0, v.size(), every):
		out.append(v[i])
	return out


func _tube_points(a: Vector3, ra: float, b: Vector3, rb: float, c: Vector3, rc: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 7:
		var t := i / 6.0
		var p := a * (1 - t) * (1 - t) + b * 2.0 * t * (1 - t) + c * t * t
		var r := ra * (1 - t) * (1 - t) + rb * 2.0 * t * (1 - t) + rc * t * t
		for dir in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
			out.append(p + dir * r)
	return out


func _hull(cam: Camera3D, pts: PackedVector3Array) -> PackedVector2Array:
	var flat := PackedVector2Array()
	var xf := body.global_transform
	for p in pts:
		var w := xf * p
		if cam.is_position_behind(w):
			continue
		flat.append(cam.unproject_position(w))
	if flat.size() < 3:
		return PackedVector2Array()
	return Geometry2D.convex_hull(flat)


static var _tri_cache := {}
const SHELL_RINGS := 7
const SHELL_AROUND := 20
var _shell_key := ""
var _shell_pts := PackedVector3Array()


## Triangles of a part mesh: [PackedVector3Array vertices, PackedInt32Array indices].
static func _mesh_tris(name: String) -> Array:
	if _tri_cache.has(name):
		return _tri_cache[name]
	var arr := SpeciesKit.part_mesh(name).surface_get_arrays(0)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var out := [arr[Mesh.ARRAY_VERTEX], idx]
	_tri_cache[name] = out
	return out


## The triangles of part mesh `name`, placed by `at` (mesh space to body space), onto the screen.
func _add_mesh(o: Outline, cam: Camera3D, name: String, at: Transform3D) -> void:
	var m := _mesh_tris(name)
	var verts: PackedVector3Array = m[0]
	var idx: PackedInt32Array = m[1]
	var xf := body.global_transform * at
	var sp := PackedVector2Array()
	sp.resize(verts.size())
	var seen := PackedByteArray()
	seen.resize(verts.size())
	for i in verts.size():
		var w := xf * verts[i]
		if not cam.is_position_behind(w):
			sp[i] = cam.unproject_position(w)
			seen[i] = 1
	for i in verts.size():
		if seen[i] == 1:
			o.add_dot(sp[i])
	for t in floori(idx.size() / 3.0):                    # the vertices are close together on a fine mesh; the edges that are long get a line
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		if seen[a] == 1 and seen[b] == 1 and seen[c] == 1:
			if sp[a].distance_squared_to(sp[b]) > 100.0:
				o.add_line(sp[a], sp[b])
			if sp[b].distance_squared_to(sp[c]) > 100.0:
				o.add_line(sp[b], sp[c])
			if sp[c].distance_squared_to(sp[a]) > 100.0:
				o.add_line(sp[c], sp[a])


func _add_ball(o: Outline, cam: Camera3D, centre: Vector3, r: float) -> void:
	var w := body.global_transform * centre
	if cam.is_position_behind(w):
		return
	var c := cam.unproject_position(w)
	var side := cam.unproject_position(w + cam.global_transform.basis.x * r * body.global_transform.basis.get_scale().x)
	o.add_disc(c, c.distance_to(side))


## A bent tube through three points (a quadratic curve) with a radius at each, as a rope of discs.
func _add_tube(o: Outline, cam: Camera3D, a: Vector3, ra: float, b: Vector3, rb: float, c: Vector3, rc: float) -> void:
	var prev := Vector2.INF
	var prev_r := 0.0
	for i in 8:
		var t := i / 7.0
		var p := a * (1 - t) * (1 - t) + b * 2.0 * t * (1 - t) + c * t * t
		var r := ra * (1 - t) * (1 - t) + rb * 2.0 * t * (1 - t) + rc * t * t
		var w := body.global_transform * p
		if cam.is_position_behind(w):
			prev = Vector2.INF
			continue
		var q := cam.unproject_position(w)
		var pr := q.distance_to(cam.unproject_position(w + cam.global_transform.basis.x * r * body.global_transform.basis.get_scale().x))
		o.add_disc(q, pr)
		if prev.is_finite():
			o.add_capsule(prev, prev_r, q, pr)
		prev = q
		prev_r = pr


func _add_outline(out: Array[PackedVector2Array], o: Outline) -> void:
	for poly in o.polygons():
		out.append(poly)


## The smooth outline of what a part looks like on the screen, as if it were worn: a real silhouette, not the hull, rounded and evenly spaced.
## One or more closed polygons per piece. (part_outline has the generous hulls for hitting.)
func part_silhouette(gene: int, cam: Camera3D) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	match gene:
		LEGS:
			var fname: String = "foot_" + Looks.SHAPES["legs"][looks.shape[1]]
			for L in kit.legs:
				var o := Outline.new()
				var hip: Vector3 = L.hip
				var an: Vector3 = L.ankle
				var kn: Vector3 = (hip + an) * 0.5 + Vector3(float(L.side) * looks.knee_out, looks.knee_out * 0.5, 0.0)
				_add_tube(o, cam, hip, 0.13, kn, 0.10, an, 0.10 * float(L.w))
				var w: float = L.w
				var fb := Basis(Vector3.UP, -float(L.side) * 0.25).scaled(Vector3.ONE * w)
				_add_mesh(o, cam, fname, Transform3D(fb, an))
				_add_outline(out, o)
		EYES:
			for E in kit.eyes:
				var o := Outline.new()
				_add_ball(o, cam, E.pos, float(E.r))
				if E.stalk:
					_add_tube(o, cam, E.root, 0.09 * float(E.k), E.mid, 0.055 * float(E.k), E.pos, 0.09 * float(E.k))
				_add_outline(out, o)
		FINS:
			var fname: String = "fin_" + Looks.SHAPES["fins"][looks.shape[3]]
			for F in kit.fins:
				var o := Outline.new()
				var lay: Vector3 = F.lay
				var x: Vector3 = F.x
				var bs := Basis(x * float(F.wide), lay * float(F.long), x.cross(lay)) * float(F.k)
				_add_mesh(o, cam, fname, Transform3D(bs, F.at))
				_add_outline(out, o)
		ANTENNAE:
			var tname: String = "tip_" + Looks.SHAPES["antennae"][looks.shape[5]]
			for A in kit.ants:
				var o := Outline.new()
				var k: float = float(A.k) * float(A.w)
				_add_tube(o, cam, A.p0, 0.065 * k, A.p1, 0.045 * k, A.p2, 0.04 * k)
				var y: Vector3 = ((A.p2 as Vector3) - (A.p1 as Vector3)).normalized()
				var x := y.cross(Vector3(0, 0, 1)).normalized()
				var bs := Basis(x, y, x.cross(y)).scaled(Vector3.ONE * k)
				_add_mesh(o, cam, tname, Transform3D(bs, A.p2))
				_add_outline(out, o)
		SPIKES:
			var sname: String = "spike_" + Looks.SHAPES["spikes"][looks.shape[4]]
			for side in [1.0, -1.0]:
				var o := Outline.new()
				o.grow = 9.0                    # a row of spikes is one shape
				for t in kit.spikes:
					if signf(t.origin.x) == side:
						_add_mesh(o, cam, sname, t)
				if not o.is_empty():
					_add_outline(out, o)
		SHELL:
			var o := Outline.new()
			var rch := kit.shell_reach()
			var key := "%s|%s|%s|%s" % [str(looks.shell_axis), str(rch), str(kit.shell_lift()), str(field.ball)]
			if key != _shell_key:                 # the dome of the shell on the skin: where it is does not depend on the camera
				_shell_key = key
				_shell_pts.clear()
				var ax := looks.shell_axis
				var u := ax.cross(Vector3.RIGHT).normalized()
				var v := ax.cross(u)
				for ri in SHELL_RINGS:
					var th := rch * float(ri) / float(SHELL_RINGS - 1)
					for k in SHELL_AROUND:
						var g := TAU * k / float(SHELL_AROUND)
						_shell_pts.append(field.skin((ax * cos(th) + (u * cos(g) + v * sin(g)) * sin(th)).normalized(), kit.shell_lift()))
			var xf := body.global_transform
			var sp := PackedVector2Array()
			for q in _shell_pts:
				var w := xf * q
				sp.append(Vector2(INF, INF) if cam.is_position_behind(w) else cam.unproject_position(w))
			for ri in SHELL_RINGS - 1:
				for k in SHELL_AROUND:
					var k2 := (k + 1) % SHELL_AROUND
					var p00 := sp[ri * SHELL_AROUND + k]
					var p01 := sp[ri * SHELL_AROUND + k2]
					var p10 := sp[(ri + 1) * SHELL_AROUND + k]
					var p11 := sp[(ri + 1) * SHELL_AROUND + k2]
					if p00.is_finite() and p01.is_finite() and p10.is_finite() and p11.is_finite():
						o.add_tri(p00, p01, p10)
						o.add_tri(p01, p11, p10)
			_add_outline(out, o)
	return out


## Screen hulls of a part as if it were worn: one per piece, for the dashed ghosts.
func part_outline(gene: int, cam: Camera3D) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	match gene:
		LEGS:
			var foot := _mesh_points("foot_" + Looks.SHAPES["legs"][looks.shape[1]], 4)
			for L in kit.legs:
				var hip: Vector3 = L.hip
				var an: Vector3 = L.ankle
				var kn: Vector3 = (hip + an) * 0.5 + Vector3(float(L.side) * looks.knee_out, looks.knee_out * 0.5, 0.0)
				var pts := _tube_points(hip, 0.13, kn, 0.10, an, 0.10 * float(L.w))
				var w: float = L.w
				var fb := Basis(Vector3.UP, -float(L.side) * 0.25).scaled(Vector3.ONE * w)
				for p in foot:
					pts.append(an + fb * p)
				out.append(_hull(cam, pts))
		EYES:
			for E in kit.eyes:
				var pts := PackedVector3Array()
				var r: float = E.r
				for dir in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK, Vector3(1, 1, 1).normalized(), Vector3(-1, 1, -1).normalized(), Vector3(1, -1, -1).normalized(), Vector3(-1, -1, 1).normalized()]:
					pts.append(E.pos + dir * r)
				if E.stalk:
					pts.append_array(_tube_points(E.root, 0.09 * float(E.k), E.mid, 0.055 * float(E.k), E.pos, 0.09 * float(E.k)))
				out.append(_hull(cam, pts))
		FINS:
			var fp := _mesh_points("fin_" + Looks.SHAPES["fins"][looks.shape[3]], 3)
			for F in kit.fins:
				var lay: Vector3 = F.lay
				var x: Vector3 = F.x
				var z := x.cross(lay)
				var pts := PackedVector3Array()
				for p in fp:
					pts.append((F.at as Vector3) + (x * p.x * float(F.wide) + lay * p.y * float(F.long) + z * p.z) * float(F.k))
				out.append(_hull(cam, pts))
		ANTENNAE:
			var tp := _mesh_points("tip_" + Looks.SHAPES["antennae"][looks.shape[5]], 3)
			for A in kit.ants:
				var k: float = float(A.k) * float(A.w)
				var pts := _tube_points(A.p0, 0.065 * k, A.p1, 0.045 * k, A.p2, 0.04 * k)
				var y: Vector3 = ((A.p2 as Vector3) - (A.p1 as Vector3)).normalized()
				var x := y.cross(Vector3(0, 0, 1)).normalized()
				var bs := Basis(x, y, x.cross(y)).scaled(Vector3.ONE * k)
				for p in tp:
					pts.append((A.p2 as Vector3) + bs * p)
				out.append(_hull(cam, pts))
		SPIKES:
			var sp := _mesh_points("spike_" + Looks.SHAPES["spikes"][looks.shape[4]], 4)
			for side in [1.0, -1.0]:
				var pts := PackedVector3Array()
				for t in kit.spikes:
					if signf(t.origin.x) != side:
						continue
					for p in sp:
						pts.append(t * p)
				if pts.size() > 3:
					out.append(_hull(cam, pts))
		SHELL:
			var pts := PackedVector3Array()
			var ax := looks.shell_axis
			var u := ax.cross(Vector3.RIGHT).normalized()
			var v := ax.cross(u)
			var rch := kit.shell_reach()
			for th in [0.0, rch * 0.5, rch]:
				for k in 12:
					var g := TAU * k / 12.0
					var q := (ax * cos(th) + (u * cos(g) + v * sin(g)) * sin(th)).normalized()
					pts.append(field.skin(q, kit.shell_lift()))
			out.append(_hull(cam, pts))
	return out
