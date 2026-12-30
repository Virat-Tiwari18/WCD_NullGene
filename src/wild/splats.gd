class_name Splats
extends MultiMeshInstance3D
## What is left of the dead: a flat drop of their own clay on the ground with six small blobs round it. It grows out and stays.

const MAX := 60
const BLOBS := 7                     # the drop and six small ones
const GROW := 0.25

var _ground: Callable                # (Vector2) -> height
var _spots: Array[Dictionary] = []   # {p, t}
var _next := 0


func setup(ground: Callable) -> void:
	_ground = ground
	var clay := BirdView.Clay.new()
	clay.ball(Vector3.ZERO, 1.0, Color(1, 1, 1), Vector2.ZERO, 2)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = clay.mesh()
	mm.instance_count = MAX * BLOBS
	for i in mm.instance_count: mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
	multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load("res://src/wild/shaders/splat.gdshader")
	material_override = m
	custom_aabb = AABB(Vector3(-26, -4, -20), Vector3(52, 16, 40))


## A drop of clay at p, `size` metres across, in `colour`.
func add(p: Vector2, colour: Color, size := 0.32) -> void:
	var slot := _next % MAX
	_next += 1
	var r := RandomNumberGenerator.new()
	r.seed = _next * 977
	var parts: Array[Vector4] = [Vector4(0, 0, size * 0.5, 0.20)]
	for k in BLOBS - 1:
		var a := TAU * k / (BLOBS - 1) + r.randf_range(-0.4, 0.4)
		var d := size * r.randf_range(0.55, 0.95)
		parts.append(Vector4(cos(a) * d, sin(a) * d, size * r.randf_range(0.06, 0.16), 0.45))
	var spot := {"p": p, "t": 0.0, "slot": slot, "parts": parts}
	if _spots.size() < MAX: _spots.append(spot)
	else: _spots[slot] = spot
	for k in BLOBS:
		multimesh.set_instance_color(slot * BLOBS + k, colour.darkened(0.06 * float(k % 2)))
	_place(spot)


func step(dt: float) -> void:
	for s in _spots:
		if float(s.t) >= GROW: continue
		s.t = float(s.t) + dt
		_place(s)


func _place(s: Dictionary) -> void:
	var u := clampf(float(s.t) / GROW, 0.0, 1.0)
	var e := 1.0 - (1.0 - u) * (1.0 - u)
	var parts: Array[Vector4] = s.parts
	for k in BLOBS:
		var q := parts[k]
		var p: Vector2 = s.p + Vector2(q.x, q.y) * e
		var y: float = _ground.call(p)
		var sc := q.z * maxf(e, 0.05)
		multimesh.set_instance_transform(int(s.slot) * BLOBS + k, Transform3D(Basis().scaled(Vector3(sc, sc * q.w, sc)), Vector3(p.x, y + 0.005, p.y)))
