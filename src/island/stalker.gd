class_name IslandStalker
extends Node3D
## The stalker: one huge heavy-lidded eye on a bent dark crimson stalk, on a mound.
## The head turns to the gaze angle (0 = +X, towards +Z, as atan2(z, x)), sways, blinks, and opens wide when it locks on.
## Its gaze is a soft warm cone on the ground, and faintly in the air.

const EYE := Vector3(1.75, 3.35, 0.0)        # eyeball centre relative to the foot of the stalk (see island_props.py)
const EYE_R := 0.72
const SECTOR := 1.35
const SCALE := 1.4                            # drawn a little bigger than life so it reads from across the table

var view: IslandView
var _pivot: Node3D
var _lid_up: Node3D
var _lid_lo: Node3D
var _eye: MeshInstance3D
var _ground_cone: MeshInstance3D
var _air_cone: MeshInstance3D
var _cone_root: Node3D
var _gaze_mat: ShaderMaterial
var _air_mat: ShaderMaterial
var _eye_mat: ShaderMaterial

var _angle := 0.0
var _angle_set := 0.0
var _locked := false
var _lock_amt := 0.0
var _t := 0.0
var _blink := 0.0
var _next_blink := 2.5
var _blinking := -1.0
var _have_angle := false
var glare := 0.0                         # 0..1: its eye opens for a glare, and the cone spreads over all it can see
var _glare := 0.0


func setup(p_view: IslandView) -> void:
	view = p_view
	var isl := view.isl
	var half := view.tuning.gaze_half
	position = Vector3(isl.stalker.x, view.ground(isl.stalker), isl.stalker.y)

	var mound := MeshInstance3D.new()
	mound.name = "Mound"
	mound.mesh = view.load_mesh("stalker_mound", _stand_in_cone())
	var mm := view.make_prop_mat(Color(0.30, 0.13, 0.15), Color(0.44, 0.20, 0.22), 0.8)
	mm.set_shader_parameter("foot_h", 0.9)
	mm.set_shader_parameter("foot_c", Color(0.40, 0.10, 0.17))
	mound.material_override = mm
	mound.position.y = -0.06
	mound.scale = Vector3.ONE * SCALE
	add_child(mound)

	_pivot = Node3D.new()
	_pivot.name = "Stalk"
	_pivot.position = Vector3(0, 0.45 * SCALE, 0)
	_pivot.scale = Vector3.ONE * SCALE
	add_child(_pivot)
	var stalk := MeshInstance3D.new()
	stalk.mesh = view.load_mesh("stalker_stalk", CapsuleMesh.new())
	stalk.material_override = view.make_prop_mat(Color(0.55, 0.12, 0.20), Color(0.70, 0.22, 0.28), 0.62)
	_pivot.add_child(stalk)

	_eye = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = EYE_R
	sph.height = EYE_R * 2.0
	sph.radial_segments = 32
	sph.rings = 16
	_eye.mesh = sph
	_eye.position = EYE
	_eye_mat = ShaderMaterial.new()
	_eye_mat.shader = load("res://src/island/shaders/eye.gdshader")
	_eye.material_override = _eye_mat
	_pivot.add_child(_eye)

	var lid_mat := view.make_prop_mat(Color(0.50, 0.10, 0.18), Color(0.64, 0.20, 0.26), 0.6)
	_lid_up = Node3D.new()
	_lid_up.position = EYE
	_pivot.add_child(_lid_up)
	var lu := MeshInstance3D.new()
	lu.mesh = view.load_mesh("stalker_lid_up", _stand_in_cone())
	lu.material_override = lid_mat
	_lid_up.add_child(lu)
	_lid_up.scale = Vector3.ONE
	_lid_lo = Node3D.new()
	_lid_lo.position = EYE
	_pivot.add_child(_lid_lo)
	var ll := MeshInstance3D.new()
	ll.mesh = view.load_mesh("stalker_lid_lo", _stand_in_cone())
	ll.material_override = lid_mat
	_lid_lo.add_child(ll)
	_lid_lo.scale = Vector3.ONE

	# the gaze on the ground and in the air
	_cone_root = Node3D.new()
	_cone_root.name = "Gaze"
	add_child(_cone_root)
	_gaze_mat = view.make_ground_mat("gaze")
	_gaze_mat.set_shader_parameter("half_angle", half)
	_gaze_mat.set_shader_parameter("reach", Island.GAZE_RANGE)
	_ground_cone = MeshInstance3D.new()
	_ground_cone.mesh = _make_ground_fan(half, Island.GAZE_RANGE)
	_ground_cone.material_override = _gaze_mat
	_ground_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_cone.extra_cull_margin = 12.0
	_ground_cone.custom_aabb = AABB(Vector3(-2, -6, -20), Vector3(40, 14, 40))
	_cone_root.add_child(_ground_cone)
	_air_mat = ShaderMaterial.new()
	_air_mat.shader = load("res://src/island/shaders/air.gdshader")
	_air_cone = MeshInstance3D.new()
	_air_cone.mesh = _make_air_cone(half, Island.GAZE_RANGE)
	_air_cone.material_override = _air_mat
	_air_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cone_root.add_child(_air_cone)

	_angle = isl.stalker_face
	_angle_set = _angle
	_apply(0.0)


func set_gaze(angle: float, locked: bool) -> void:
	_angle_set = angle
	_locked = locked
	if not _have_angle:
		_angle = angle
		_have_angle = true


func _process(delta: float) -> void:
	if view == null:
		return
	_t += delta
	_angle = lerp_angle(_angle, _angle_set, 1.0 - exp(-10.0 * delta))
	_lock_amt = move_toward(_lock_amt, 1.0 if _locked else glare, delta * 3.5)
	_glare = move_toward(_glare, glare, delta * 2.5)
	# blinks, now and then; none while it is locked on
	if _blinking < 0.0:
		_next_blink -= delta
		if _next_blink <= 0.0 and not _locked:
			_blinking = 0.0
	else:
		_blinking += delta
		var f := _blinking / 0.28
		_blink = sin(clampf(f, 0.0, 1.0) * PI)
		if f >= 1.0:
			_blinking = -1.0
			_blink = 0.0
			_next_blink = randf_range(3.0, 7.0)
	_apply(delta)


func _apply(_delta: float) -> void:
	var isl := view.isl
	position.y = view.ground(isl.stalker)
	var yaw := -_angle
	var sway_z := 0.035 * sin(_t * 0.55) + 0.02 * sin(_t * 1.3 + 1.0)
	var sway_x := 0.03 * sin(_t * 0.43 + 2.0)
	_pivot.basis = Basis(Vector3.UP, yaw) * Basis(Vector3(0, 0, 1), sway_z) * Basis(Vector3(1, 0, 0), sway_x) * Basis.from_scale(Vector3.ONE * SCALE)
	# heavy lids: half shut at rest, wide open when locked, shut in a blink
	var up_rest := -0.02
	var up_open := 0.55
	var lo_rest := 0.02
	var lo_open := -0.28
	var up := lerpf(up_rest, up_open, _lock_amt)
	var lo := lerpf(lo_rest, lo_open, _lock_amt)
	up = lerpf(up, -0.62, _blink)
	lo = lerpf(lo, 0.42, _blink)
	_lid_up.basis = Basis(Vector3(0, 0, 1), up) * Basis.from_scale(Vector3.ONE)
	_lid_lo.basis = Basis(Vector3(0, 0, 1), lo) * Basis.from_scale(Vector3.ONE)
	_eye_mat.set_shader_parameter("lock_amt", _lock_amt)
	_cone_root.rotation.y = yaw
	_cone_root.scale.z = 1.0 + 7.0 * _glare * _glare
	_gaze_mat.set_shader_parameter("lock_amt", _lock_amt)
	_air_mat.set_shader_parameter("lock_amt", _lock_amt)


# ------------------------------------------------------------------ meshes

func _make_ground_fan(half: float, reach: float) -> ArrayMesh:
	var rows := 90
	var cols := 44
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var wide := 2.6
	for j in rows + 1:
		var f := float(j) / rows
		var r := f * reach
		for i in cols + 1:
			var u := float(i) / cols * 2.0 - 1.0
			var a := u * half * wide
			verts.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
			uvs.append(Vector2(u * wide, f))
	for j in rows:
		for i in cols:
			var qa := j * (cols + 1) + i
			var qb := (j + 1) * (cols + 1) + i
			idx.append_array([qa, qb, qb + 1, qa, qb + 1, qa + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_air_cone(half: float, reach: float) -> ArrayMesh:
	var rings := 14
	var around := 14
	var eye := Vector3(EYE.x * SCALE + 0.3, EYE.y * SCALE + 0.45 * SCALE - 0.1, 0.0)
	var far := Vector3(reach, 0.0, 0.0)
	var axis := (far - eye).normalized()
	var side := Vector3(0, 0, 1)
	var up := axis.cross(side).normalized()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in rings + 1:
		var f := float(j) / rings
		var c := eye.lerp(far, f)
		var rad := f * (far - eye).length() * tan(half)
		for i in around + 1:
			var a := float(i) / around * TAU
			verts.append(c + (side * cos(a) + up * sin(a)) * rad)
			uvs.append(Vector2(float(i) / around, f))
	for j in rings:
		for i in around:
			var qa := j * (around + 1) + i
			var qb := (j + 1) * (around + 1) + i
			idx.append_array([qa, qb, qb + 1, qa, qb + 1, qa + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _stand_in_cone() -> Mesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.3
	c.bottom_radius = 1.2
	c.height = 1.2
	return c
