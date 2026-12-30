class_name Flesh
extends RefCounted
## One baked body: the mesh, where its bones rest, and what each limb is. Shared by every animal of a species.

var design: Design
var steps := PackedInt32Array()
var cell := 0.05
var ride := 0.5                      # how high the middle of the body stands above the ground
var rest: Array[Vector3] = []        # resting place of every bone. All bones hang on the root and rest unturned
var nodes: Array[Vector3] = []
var spine: Array[int] = []
var legs: Array[Dictionary] = []
var arms: Array[Dictionary] = []
var tails: Array[Dictionary] = []
var stalks: Array[Dictionary] = []   # feelers, ears and eye stalks
var fins: Array[Dictionary] = []
var wings: Array[Dictionary] = []
var eyes: Array[Dictionary] = []
var jaw := {}
var head := Vector3.ZERO
var head_r := 0.2
var mouth := Vector3.ZERO
var mouth_way := Vector3(0, 0, -1)
var mouth_u := 1.0
var snout_tip := Vector3.ZERO
var soft_count := 0
var box := AABB()
var ms := 0.0

var eye_v := PackedVector3Array()
var eye_n := PackedVector3Array()
var eye_d := PackedVector3Array()
var eye_b := PackedInt32Array()
var eye_i := PackedInt32Array()

var _arrays := []
var mesh: ArrayMesh
var skin: Skin


func pack(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, b: PackedInt32Array, w: PackedFloat32Array, h: PackedFloat32Array, i: PackedInt32Array) -> void:
	for k in range(0, i.size(), 3):
		var q := i[k]
		i[k] = i[k + 1]
		i[k + 1] = q
	for k in range(0, eye_i.size(), 3):
		var q := eye_i[k]
		eye_i[k] = eye_i[k + 1]
		eye_i[k + 1] = q
	_arrays = []
	_arrays.resize(Mesh.ARRAY_MAX)
	_arrays[Mesh.ARRAY_VERTEX] = v
	_arrays[Mesh.ARRAY_NORMAL] = n
	_arrays[Mesh.ARRAY_COLOR] = c
	_arrays[Mesh.ARRAY_BONES] = b
	_arrays[Mesh.ARRAY_WEIGHTS] = w
	_arrays[Mesh.ARRAY_INDEX] = i
	var r := PackedFloat32Array()
	r.resize(v.size() * 4)
	var q := PackedByteArray()
	q.resize(v.size() * 4)
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := -lo
	for k in v.size():
		var p := v[k]
		r[k * 4] = p.x
		r[k * 4 + 1] = p.y
		r[k * 4 + 2] = p.z
		r[k * 4 + 3] = h[k]
		var m := n[k]
		q[k * 4] = int(clampf(m.x * 0.5 + 0.5, 0.0, 1.0) * 255.0)
		q[k * 4 + 1] = int(clampf(m.y * 0.5 + 0.5, 0.0, 1.0) * 255.0)
		q[k * 4 + 2] = int(clampf(m.z * 0.5 + 0.5, 0.0, 1.0) * 255.0)
		lo = lo.min(p)
		hi = hi.max(p)
	_arrays[Mesh.ARRAY_CUSTOM0] = r
	_arrays[Mesh.ARRAY_CUSTOM1] = q
	box = AABB(lo, hi - lo)


func tris() -> int:
	return ((_arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() + eye_i.size()) / 3


## On the main thread, once.
func finish() -> void:
	if mesh: return
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays, [], {},
		(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	if not eye_v.is_empty():
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = eye_v
		a[Mesh.ARRAY_NORMAL] = eye_n
		a[Mesh.ARRAY_INDEX] = eye_i
		var b := PackedInt32Array()
		b.resize(eye_v.size() * 4)
		var w := PackedFloat32Array()
		w.resize(eye_v.size() * 4)
		var r := PackedFloat32Array()
		r.resize(eye_v.size() * 4)
		for k in eye_v.size():
			b[k * 4] = eye_b[k]
			w[k * 4] = 1.0
			r[k * 4] = eye_d[k].x
			r[k * 4 + 1] = eye_d[k].y
			r[k * 4 + 2] = eye_d[k].z
		a[Mesh.ARRAY_BONES] = b
		a[Mesh.ARRAY_WEIGHTS] = w
		a[Mesh.ARRAY_CUSTOM0] = r
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.custom_aabb = box.grow(0.6)
	skin = Skin.new()
	for k in rest.size(): skin.add_bind(k, Transform3D(Basis(), -rest[k]))
