class_name HomeMarks
extends Node3D
## Where a hunter lives, so that nobody walks in by mistake: a ring of little cairns with its colour on top and a claw mark,
## and a patch of trodden bare ground in the middle. Gets the sim's `homes` from outside.

const CAIRNS := 9
const SINK := 2.0                  # seconds to go into the ground when nobody lives there any more
const SHAKE := 0.5
const STONE := Color("#b9aa9b")
const STONE_DARK := Color("#8d7f76")
const TRODDEN := Color("#a5794f")
const PRINT := Color("#7a5436")

static var _meshes: Array[ArrayMesh] = []

var isl: Island
var ground: Callable                      # the final height of the land, unseen or not
var shore: Sea                          # the island's sea, when it has one

var _mm: Array[MultiMesh] = []          # three stones, four stones
var _patches: Array[MeshInstance3D] = []
var _state: Array[Dictionary] = []      # per home: {up 0..1, shake, colour}
var _mat: ShaderMaterial
var _flat: ShaderMaterial                 # for the trodden patches
var _growl := -1
var _clock := 0.0
var less_motion := false


## With `land` they stay hidden on land nobody has seen and rise with it.
func setup(p_isl: Island, p_ground: Callable, land: IslandView = null) -> void:
	isl = p_isl
	var had: Variant = isl.get("sea")
	shore = had if had is Sea else null
	ground = p_ground
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_mm.clear()
	_patches.clear()
	_state.clear()
	_growl = -1
	if _meshes.is_empty(): _meshes = [_cairn(3), _cairn(4)]
	_mat = BigFish._marks_mat(false)
	_mat.set_shader_parameter("rough", 0.72)
	_flat = BigFish._marks_mat(false)
	_flat.set_shader_parameter("rough", 0.8)
	_flat.set_shader_parameter("slab", true)
	if land:
		rises(_mat, land)
		rises(_flat, land)


func show_at(dt: float, homes: Array[Dictionary], growling: int) -> void:
	_clock += dt
	if homes.size() != _state.size(): _build(homes)
	if growling != _growl:
		_growl = growling
		if growling >= 0 and growling < _state.size(): _state[growling].shake = SHAKE
	for h in homes.size():
		var st := _state[h]
		var home := homes[h]
		var lived := int(home.id) >= 0
		var was: float = st.up
		st.up = move_toward(was, 1.0 if lived else 0.0, dt / SINK)
		if lived and home.kin != null and st.kin != home.kin:
			st.kin = home.kin
			st.fresh = true
		var shaking: float = st.shake
		st.shake = maxf(shaking - dt, 0.0)
		if was == st.up and shaking <= 0.0 and not st.fresh: continue
		_place(h, home, st)
		st.fresh = false


func _place(h: int, home: Dictionary, st: Dictionary) -> void:
	var mid: Vector2 = home.p
	var reach: float = home.r
	var up: float = st.up
	var shake: float = st.shake
	var colour := Color(0.5, 0.5, 0.5)
	if st.kin != null: colour = FleshBody.vivid((st.kin as Kin).looks.base).srgb_to_linear()
	var r := RandomNumberGenerator.new()
	r.seed = 71 + h
	var sunk := 1.0 - smoothstep(0.0, 1.0, up)
	var used := [0, 0]
	for i in CAIRNS:
		var a := TAU * i / CAIRNS + r.randf_range(-0.14, 0.14)
		var p := mid + Vector2.from_angle(a) * (reach + r.randf_range(-0.18, 0.18))
		var kind := r.randi() % 2
		var size := r.randf_range(1.0, 1.3)
		var turn := atan2(mid.x - p.x, mid.y - p.y) + r.randf_range(-0.4, 0.4)      # the claw mark looks outward
		var q := Vector3(p.x, float(ground.call(p)) - 0.02 - sunk * 0.62 * size, p.y)
		var basis := Basis(Vector3.UP, turn)
		if shake > 0.0:
			var k := shake / SHAKE * (0.5 if less_motion else 1.0)
			basis = basis * Basis(Vector3(0, 0, 1), sin(_clock * 46.0 + i * 1.7) * 0.16 * k) * Basis(Vector3.RIGHT, sin(_clock * 37.0 + i) * 0.11 * k)
			q.y += absf(sin(_clock * 29.0 + i * 2.3)) * 0.06 * k
		# a place where nobody can stand gets no cairn: the sea takes none
		if up <= 0.0 or (shore != null and shore.beyond(p) > -0.35):
			basis = basis.scaled(Vector3.ZERO)
		else:
			basis = basis.scaled(Vector3.ONE * size)
		var slot: int = h * CAIRNS + used[kind]
		used[kind] += 1
		_mm[kind].set_instance_transform(slot, Transform3D(basis, q))
		_mm[kind].set_instance_custom_data(slot, colour)
	_patches[h].visible = up > 0.02
	_patches[h].position.y = -sunk * 0.06


func _build(homes: Array[Dictionary]) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_mm.clear()
	_patches.clear()
	_state.clear()
	var n := maxi(homes.size(), 1) * CAIRNS
	for kind in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _meshes[kind]
		mm.instance_count = n
		for i in n:
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			mm.set_instance_custom_data(i, Color(0.5, 0.5, 0.5, 1))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _mat
		mi.custom_aabb = AABB(Vector3(-28, -5, -22), Vector3(56, 18, 44))
		add_child(mi)
		_mm.append(mm)
	for h in homes.size():
		var patch := MeshInstance3D.new()
		patch.mesh = _patch(homes[h].p, h)
		patch.material_override = _flat
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(patch)
		_patches.append(patch)
		var lived := int(homes[h].id) >= 0
		_state.append({"up": 1.0 if lived else 0.0, "shake": 0.0, "kin": null, "fresh": true})


## Hand a marks material what prop.gdshader knows about the land that has been seen.
static func rises(mat: ShaderMaterial, land: IslandView) -> void:
	var like := land.make_prop_mat(Color.WHITE, Color.WHITE)
	for k: String in ["seen", "grid", "blank_y"]: mat.set_shader_parameter(k, like.get_shader_parameter(k))
	mat.set_shader_parameter("coast_r", land.coast_tex)
	mat.set_shader_parameter("pop", true)


## Stones on top of one another, the last in the owner's colour with three claw strokes pressed into its face (-z).
static func _cairn(stones: int) -> ArrayMesh:
	var clay := BirdView.Clay.new()
	var r := RandomNumberGenerator.new()
	r.seed = 3 + stones
	var y := 0.0
	var wide := 0.25
	for i in stones:
		var top := i == stones - 1
		var high := wide * (0.62 if not top else 0.82)
		var off := Vector3(r.randf_range(-0.03, 0.03), 0, r.randf_range(-0.03, 0.03))
		var col := BigFish._paint(STONE if i % 2 == 0 else STONE_DARK)
		if top: col.a = 1.0            # takes the hunter's colour
		_lump(clay, Vector3(off.x, y + high * 0.8, off.z), Vector3(wide, high, wide * 0.92), col, r.randf() * TAU)
		if top:
			var mark := BigFish._paint(Color("#2b1b22"))
			var c := Vector3(off.x, y + high * 0.8, off.z)
			for k in 3:
				var x := (k - 1) * wide * 0.34
				var path: Array = []
				for j in 5:
					var v := j / 4.0 - 0.5
					var px := x + v * wide * 0.34
					var py := v * high * -1.2 + high * 0.28
					var depth := sqrt(maxf(1.0 - pow(px / wide, 2.0) - pow(py / high, 2.0), 0.05))
					path.append(c + Vector3(px, py, -depth * wide * 0.93))
				clay.sausage(path, [0.014, 0.032, 0.036, 0.028, 0.008], Vector2.ONE, mark, mark)
		y += high * 1.45
		wide *= 0.82
	return clay.mesh()


## A pebble: a ball squashed to `size`, a little out of true.
static func _lump(clay: BirdView.Clay, c: Vector3, size: Vector3, col: Color, phase: float) -> void:
	var ico := BodyField.icosphere(2)
	var base := clay.v.size()
	for q: Vector3 in ico[0]:
		var k := 1.0 + 0.09 * sin(q.x * 3.1 + phase) * sin(q.z * 2.7 + phase * 2.0) + 0.05 * sin(q.y * 4.0 + phase)
		clay.point(c + q * size * k, (q / size).normalized(), col)
	var ix: PackedInt32Array = ico[1]
	for i in range(0, ix.size(), 3):
		clay.tri(base + ix[i], base + ix[i + 1], base + ix[i + 2])


## The trodden middle: a thin ragged slab that lies on the land, with prints in it.
func _patch(mid: Vector2, h: int) -> ArrayMesh:
	var clay := BirdView.Clay.new()
	var r := RandomNumberGenerator.new()
	r.seed = 131 + h
	const AROUND := 36
	var rings: Array[float] = [0.0, 0.35, 0.65, 0.88, 1.0]
	var edge: Array[float] = []
	for k in AROUND:
		edge.append(1.55 * (1.0 + 0.16 * sin(k * TAU * 3.0 / AROUND + h) + r.randf_range(-0.08, 0.08)))
	var col := BigFish._paint(TRODDEN)
	for i in rings.size():
		for k in AROUND:
			var a := TAU * k / AROUND
			var p := mid + Vector2.from_angle(a) * edge[k] * rings[i]
			var y := float(ground.call(p)) + (0.035 if i < rings.size() - 1 else -0.015)
			var normal := Vector3.UP if i < 3 else Vector3(cos(a) * 0.5, 1.0, sin(a) * 0.5).normalized()
			clay.point(Vector3(p.x, y, p.y), normal, col)
	for i in rings.size() - 1:
		for k in AROUND:
			var a := i * AROUND + k
			var b := i * AROUND + (k + 1) % AROUND
			clay.tri(a, b, a + AROUND)
			clay.tri(b, b + AROUND, a + AROUND)
	var print_col := BigFish._paint(PRINT)
	for n in 9:
		var p := mid + Vector2.from_angle(r.randf() * TAU) * sqrt(r.randf()) * 1.15
		var way := Vector2.from_angle(r.randf() * TAU)
		var side := Vector2(-way.y, way.x)
		for toe in 3:
			var from := p + side * (toe - 1) * 0.035
			var to := p + way * 0.13 + side * (toe - 1) * 0.09
			var y0 := float(ground.call(from)) + 0.036
			var y1 := float(ground.call(to)) + 0.036
			clay.sausage([Vector3(from.x, y0, from.y), Vector3(to.x, y1, to.y)], [0.030, 0.016], Vector2(1.0, 0.3), print_col, print_col)
	return clay.mesh()
