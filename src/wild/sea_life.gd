class_name SeaLife
extends Node3D
## The mussels in the shallows (food of kind 3): a flat stone with four pairs of blue black half shells. An eaten pair is gone,
## and swells back when it has grown again.

const PAIRS := 4
const KIND := 3
const STONE := Color("#857a78")
const SHELL := Color("#232c4e")
const EDGE := Color("#5b6c9c")
const PEARL := Color("#c9c4dc")

static var _meshes: Array[ArrayMesh] = []       # stone, pair of shells

var isl: Island
var ground: Callable                      # the final height of the land, unseen or not

var _spots := PackedInt32Array()                # indices into isl.food
var _shells: MultiMesh
var _base: Array[Transform3D] = []
var _size := PackedFloat32Array()


## With `land` they stay hidden until the land by them has been seen.
func setup(p_isl: Island, p_ground: Callable, land: IslandView = null) -> void:
	isl = p_isl
	ground = p_ground
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_spots.clear()
	_base.clear()
	for i in isl.food.size():
		if isl.food_kind[i] == KIND: _spots.append(i)
	_size.resize(_spots.size() * PAIRS)
	_size.fill(-1.0)
	if _spots.is_empty(): return
	if _meshes.is_empty(): _meshes = [_stone(), _pair()]
	var mat := BigFish._marks_mat(false)
	var wet := BigFish._marks_mat(false)
	wet.set_shader_parameter("rough", 0.34)
	if land:
		HomeMarks.rises(mat, land)
		HomeMarks.rises(wet, land)
	var had: Variant = isl.get("sea")
	var shore: Sea = had if had is Sea else null
	var stones := _pool(_meshes[0], mat, _spots.size())
	_shells = _pool(_meshes[1], wet, _spots.size() * PAIRS)
	var r := RandomNumberGenerator.new()
	r.seed = 9
	for n in _spots.size():
		var p := isl.food[_spots[n]]
		# the stone sits on the bed, but its top always shows above the water
		var bed := float(ground.call(p))
		if shore != null and shore.beyond(p) > -Sea.LIP: bed = shore.floor_at(p, shore.beyond(p))
		var y := maxf(bed, Sea.LEVEL - 0.09)
		var turn := r.randf() * TAU
		stones.set_instance_transform(n, Transform3D(Basis(Vector3.UP, turn), Vector3(p.x, y, p.y)))
		for k in PAIRS:
			var a := turn + TAU * k / PAIRS + r.randf_range(-0.25, 0.25)
			var out := r.randf_range(0.06, 0.12)
			var at := Vector3(p.x + cos(a) * out, y + 0.14 - out * 0.12, p.y + sin(a) * out)
			var basis := Basis(Vector3.UP, -a + r.randf_range(-0.6, 0.6)) * Basis(Vector3(0, 0, 1), r.randf_range(-0.25, 0.1))
			_base.append(Transform3D(basis.scaled(Vector3.ONE * r.randf_range(1.25, 1.5)), at))


func show_at(dt: float, food_left: PackedInt32Array) -> void:
	if _shells == null: return
	for n in _spots.size():
		var i := _spots[n]
		var left := food_left[i] if i < food_left.size() else 0
		for k in PAIRS:
			var j := n * PAIRS + k
			var want := 1.0 if k < left else 0.0
			var was := _size[j]
			if was < 0.0: _size[j] = want
			elif want < was: _size[j] = 0.0
			else: _size[j] = move_toward(was, want, dt * 1.6)
			if _size[j] == was: continue
			var s := _size[j]
			s *= 1.0 + 0.35 * sin(s * PI)        # it swells back
			var t := _base[j]
			_shells.set_instance_transform(j, Transform3D(t.basis.scaled_local(Vector3.ONE * s), t.origin))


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
	mi.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 14, 80))
	add_child(mi)
	return mm


static func _stone() -> ArrayMesh:
	var clay := BirdView.Clay.new()
	HomeMarks._lump(clay, Vector3(0, 0.02, 0), Vector3(0.40, 0.115, 0.34), BigFish._paint(STONE), 1.3)
	HomeMarks._lump(clay, Vector3(0.30, -0.01, 0.20), Vector3(0.14, 0.07, 0.13), BigFish._paint(STONE.darkened(0.15)), 4.0)
	return clay.mesh()


## Two half shells on a hinge at the origin, opening along +x.
static func _pair() -> ArrayMesh:
	var clay := BirdView.Clay.new()
	for side: float in [1.0, -1.0]:
		var basis := Basis(Vector3.RIGHT, side * 0.55)
		var ico := BodyField.icosphere(3)
		var base := clay.v.size()
		for q: Vector3 in ico[0]:
			# a long drop, flat on the inner face
			var x := (q.x + 1.0) * 0.5
			var round_y := q.y * (0.062 if q.y * side > 0.0 else 0.012)
			var p := Vector3(x * 0.21, round_y, q.z * 0.078 * (0.35 + 0.65 * sqrt(x)))
			var col := SHELL.lerp(EDGE, smoothstep(0.55, 0.95, x))
			if q.y * side < -0.05: col = PEARL
			var normal := Vector3(q.x / 0.105, q.y / 0.04, q.z / 0.078).normalized()
			clay.point(basis * p + Vector3(0, side * 0.008 + 0.05 * (1.0 if side < 0.0 else 0.6), 0), basis * normal, BigFish._paint(col))
		var ix: PackedInt32Array = ico[1]
		for i in range(0, ix.size(), 3):
			clay.tri(base + ix[i], base + ix[i + 1], base + ix[i + 2])
	return clay.mesh()
