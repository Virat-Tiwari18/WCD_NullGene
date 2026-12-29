class_name SpeciesKit
extends RefCounted
## What every animal of one species shares: the materials, the meshes, and where each part stands on the body.
## All places are directions on the unit sphere turned into points by BodyField.skin(), so they ride along when the clay is moulded.
## One kit per species. Never one material per animal: per-animal differences go through instance uniforms.

const SHADERS := "res://src/creature/shaders/"
const PARTS := "res://assets/models/parts/"
const BIG := AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
const SIZE_K: Array[float] = [0.75, 1.0, 1.3]
const SHELL_REACH: Array[float] = [0.85, 1.0, 1.12]
const SHELL_STYLE := {"dome": 0, "bands": 1, "snail": 2, "plates": 3}
const SIDES: Array[float] = [1.0, -1.0]   # right, then left. +X is right.
const LEG_ROOT := 0.13
const KNEE_R := 0.10
const SHELL_LIFT := 0.155

static var _meshes := {}
static var _warned := {}

var build: Build
var looks: Looks
var field := BodyField.new()
var level := 4
var worn := 0                        # mask of what is on the body now (changes in the creator)
var exact := true                    # herd: measure the lowest point exactly. Creator: a cheap estimate

var mats := {}                       # name -> ShaderMaterial
var body_mats: Array[ShaderMaterial] = []   # the ones that take ball, joint, lump, phase

# ---- places, all in body space (origin = middle of the lump, front -Z, up +Y)
var height := 0.6                    # how far above the ground the origin stands
var low := -0.5
var legs: Array[Dictionary] = []     # front right, front left, back right, back left
var eyes: Array[Dictionary] = []     # right, left
var fins: Array[Dictionary] = []
var ants: Array[Dictionary] = []
var spikes: Array[Transform3D] = []
var shell := {"axis": Vector3(0, 0.9, 0.4), "reach": 1.2}
var rest_joints := PackedVector4Array()


func _init(p_build: Build, p_looks: Looks, p_level := 4, p_exact := true) -> void:
	build = p_build
	looks = p_looks
	level = p_level
	exact = p_exact
	worn = build.mask
	field.phase = looks.phase
	_make_materials()
	layout()


func k_of(gene: int) -> float:
	return SIZE_K[build.size[gene] + 1]


# --------------------------------------------------------------------- meshes (static, made once)

static func skin_mesh(lvl: int) -> ArrayMesh:
	var key := "skin%d" % lvl
	if _meshes.has(key):
		return _meshes[key]
	var ico := BodyField.icosphere(lvl)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = ico[0]
	arrays[Mesh.ARRAY_NORMAL] = ico[0]
	arrays[Mesh.ARRAY_INDEX] = ico[1]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.custom_aabb = BIG
	_meshes[key] = m
	return m


static func tube_mesh() -> ArrayMesh:
	if _meshes.has("tube"):
		return _meshes["tube"]
	const RINGS := 15
	const SIDES_N := 13
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in RINGS:
		var tilt := 0.0
		if i < 3:
			tilt = -(3 - i) / 3.0
		elif i > 11:
			tilt = (i - 11) / 3.0
		for k in SIDES_N:
			v.append(Vector3.ZERO)
			n.append(Vector3.UP)
			uv.append(Vector2(float(k) / (SIDES_N - 1), clampf((i - 3) / 8.0, 0.0, 1.0)))
			uv2.append(Vector2(tilt, 0.0))
	for i in RINGS - 1:
		for k in SIDES_N - 1:
			var q := i * SIDES_N + k
			var w := q + 1
			idx.append_array([q, w, q + SIDES_N, w, w + SIDES_N, q + SIDES_N])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.custom_aabb = BIG
	_meshes["tube"] = m
	return m


static func shell_mesh() -> ArrayMesh:
	if _meshes.has("shell"):
		return _meshes["shell"]
	const R := 24
	const A := 48
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in R + 1:
		for k in A:
			v.append(Vector3.ZERO)
			n.append(Vector3.UP)
			uv.append(Vector2(float(k) / A, float(i) / R))
	for i in R:
		for k in A:
			var u := i * A + k
			var w := i * A + (k + 1) % A
			idx.append_array([u, w, u + A, w, w + A, u + A])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.custom_aabb = BIG
	_meshes["shell"] = m
	return m


static func eyeball_mesh() -> SphereMesh:
	if _meshes.has("eyeball"):
		return _meshes["eyeball"]
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 24
	m.rings = 12
	_meshes["eyeball"] = m
	return m


## A part from assets/models/parts/<name>.glb, or a plain stand-in if it is not there.
static func part_mesh(name: String) -> Mesh:
	if _meshes.has(name):
		return _meshes[name]
	var mesh: Mesh = null
	var path := PARTS + name + ".glb"
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		if ps:
			var root := ps.instantiate()
			var found := _first_mesh(root)
			if found:
				mesh = found.mesh
			root.free()
	if mesh == null:
		if not _warned.has(name):
			_warned[name] = true
			push_warning("part mesh missing: " + name)
		mesh = _stand_in(name)
	_meshes[name] = mesh
	return mesh


static func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var f := _first_mesh(c)
		if f:
			return f
	return null


static func _stand_in(name: String) -> Mesh:
	var src: PrimitiveMesh
	var move := Vector3.ZERO
	if name.begins_with("foot"):
		var s := SphereMesh.new()
		s.radius = 0.25
		s.height = 0.28
		src = s
		move = Vector3(0, -0.16, 0)
	elif name.begins_with("fin"):
		var s := SphereMesh.new()
		s.radius = 0.4
		s.height = 0.08
		src = s
		move = Vector3(0, 0.4, 0)
	elif name.begins_with("tip"):
		var s := SphereMesh.new()
		s.radius = 0.09
		s.height = 0.18
		src = s
	elif name.begins_with("spike"):
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = 0.09
		c.height = 0.3
		src = c
		move = Vector3(0, 0.15, 0)
	else:
		var s := SphereMesh.new()
		s.radius = 0.2
		s.height = 0.2
		src = s
	var arr := src.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		verts[i] += move
	arr[Mesh.ARRAY_VERTEX] = verts
	var cols := PackedColorArray()
	cols.resize(verts.size())
	cols.fill(Color(0, 0, 0, 1))
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# --------------------------------------------------------------------- materials

static func _shader(name: String) -> Shader:
	return load(SHADERS + name + ".gdshader")


func _make_materials() -> void:
	var tex: Texture2D = load("res://assets/textures/tex_clay.png")
	for n in ["body", "tube", "fused", "shell"]:
		var m := ShaderMaterial.new()
		m.shader = _shader("clay_" + n)
		mats[n] = m
		body_mats.append(m)
	for n in ["part", "spike"]:
		var m := ShaderMaterial.new()
		m.shader = _shader("clay_part")
		mats[n] = m
	var e := ShaderMaterial.new()
	e.shader = _shader("eye")
	mats["eye"] = e
	for m: ShaderMaterial in mats.values():
		if m == e:
			continue
		m.set_shader_parameter("tex_clay", tex)
		m.set_shader_parameter("base_colour", looks.base)
		m.set_shader_parameter("second_colour", looks.second)
		m.set_shader_parameter("pattern", float(looks.pattern))
	mats["spike"].set_shader_parameter("base_colour", looks.second)   # spikes and the shell are the second colour
	for m in body_mats:
		m.set_shader_parameter("lump", 0.028)
		m.set_shader_parameter("phase", looks.phase)
	if looks.pattern >= Fossils.SKIN_PATTERN:
		mats["body"].set_shader_parameter("second_colour", Looks.mark(looks.base, looks.second))
	var sh: ShaderMaterial = mats["shell"]
	sh.set_shader_parameter("style", SHELL_STYLE[Looks.SHAPES["shell"][looks.shape[2]]])
	push_body()


## Write the balls and the collars to every material that works in body space.
func push_body() -> void:
	var b := PackedVector4Array(field.ball)
	var j := PackedVector4Array()
	j.resize(12)
	for i in mini(12, rest_joints.size()):
		j[i] = rest_joints[i]
	for m in body_mats:
		m.set_shader_parameter("ball", b)
		m.set_shader_parameter("joint", j)
		m.set_shader_parameter("bump_a", field.bump_a)
		m.set_shader_parameter("bump_b", field.bump_b)


func push_joints(j: PackedVector4Array) -> void:
	for m in body_mats:
		m.set_shader_parameter("joint", j)


func push_shell(axis: Vector3, reach: float, lift: float) -> void:
	var m: ShaderMaterial = mats["shell"]
	m.set_shader_parameter("axis", axis)
	m.set_shader_parameter("reach", reach)
	m.set_shader_parameter("lift", lift)


func set_balls(balls: Array[Vector4]) -> void:
	field.ball.assign(balls)
	field.set_bumps(looks.bumps)
	push_body()


## How long and how thick a part is by hand (Looks.part_long / part_wide), 1 = as rolled.
func lng(gene: int) -> float:
	return looks.part_long[gene]


func thk(gene: int) -> float:
	return looks.part_wide[gene]


func shell_lift() -> float:
	return SHELL_LIFT * lng(2)


# --------------------------------------------------------------------- places

func has_shell() -> bool:
	return worn & Species.SHELL != 0


func shell_reach() -> float:
	return minf(looks.shell_reach * SHELL_REACH[build.size[2] + 1] * thk(2), 1.75)


func under_shell(q: Vector3) -> bool:
	return has_shell() and q.dot(looks.shell_axis) > cos(shell_reach())


func _lowest() -> float:
	if exact:
		var lo := INF
		var ico := BodyField.icosphere(2)
		for q: Vector3 in ico[0]:
			if q.y < 0.1:
				lo = minf(lo, field.skin(q).y)
		return lo
	var m := INF
	for b in field.ball:
		m = minf(m, b.x - b.z)
	return m - 0.015


func _frame(n: Vector3) -> Basis:
	# +Y along the skin normal, +Z towards the tail
	var tail := Vector3(0, 0, 1)
	var z := tail - n * tail.dot(n)
	z = z.normalized() if z.length() > 0.05 else Vector3.UP
	return Basis(n.cross(z).normalized(), n, z)


func _n(q: Vector3, p: Vector3) -> Vector3:
	# the surface normal at the point p of direction q: the gradient of the distance field is cheaper than three more skins
	var g := field.grad(p)
	return g if g.dot(field.home(q)[1]) > 0.0 else -g


func layout(with_spikes := true) -> void:
	var f := field
	f.set_bumps(looks.bumps)
	low = _lowest()
	var lk := looks
	var kl := k_of(1)
	height = -low + (0.30 * lk.leg_long * lng(1) * kl if worn & Species.LEGS else -0.02)
	var ground_y := -height

	# legs
	legs.clear()
	var w := 0.8 * lk.leg_thick * thk(1) * kl
	for pair in 2:
		var hd: Vector3 = lk.hip_front if pair == 0 else lk.hip_back
		for s in SIDES:
			var q := Vector3(hd.x * s, hd.y, hd.z).normalized()
			var hip := f.skin(q, -0.05)
			var anchor := f.skin(q, -0.02)
			var ankle := Vector3(hip.x * 1.15, ground_y + 0.30 * w, hip.z * 1.15)
			var knee := (hip + ankle) * 0.5 + Vector3(s * lk.knee_out, lk.knee_out * 0.5, 0.0)
			legs.append({"q": q, "side": s, "pair": pair, "hip": hip, "anchor": anchor, "out": _n(q, anchor), "ankle": ankle, "knee": knee, "w": w})

	# eyes
	eyes.clear()
	var ke := k_of(0) * lk.eye_size * thk(0)
	var sl := lng(0)
	var lift_on := 0.10 * maxf(1.0, lng(2))
	var stalk: bool = Looks.SHAPES["eyes"][lk.shape[0]] == "stalk"
	var cyclops := absf(lk.eye.x) < 0.10
	for s in ([1.0] if cyclops else SIDES):
		var q := Vector3(lk.eye.x * s, lk.eye.y, lk.eye.z).normalized()
		if cyclops:
			q.x = 0.0
			q = q.normalized()
		var sh := lift_on if under_shell(q) else 0.0
		var sp := f.skin(q, sh)
		var n := _n(q, sp)
		var e := {"q": q, "side": s, "n": n, "k": ke, "stalk": stalk, "anchor": sp}
		if stalk:
			var u := (n + Vector3.UP * 0.9).normalized()
			var root := sp - n * 0.03
			e["root"] = root
			e["mid"] = root + u * 0.25 * ke * sl + n * 0.04
			e["pos"] = root + u * 0.5 * ke * sl
			e["r"] = 0.144 * ke
		else:
			e["pos"] = sp + n * maxf(0.075 * ke + (sl - 1.0) * 0.12, 0.02)
			e["r"] = 0.18 * ke
		eyes.append(e)

	# fins
	fins.clear()
	var kf := k_of(3)
	var fl := lng(3)
	var fw := thk(3)
	for s in SIDES:
		var q := Vector3(lk.fin.x * s, lk.fin.y, lk.fin.z).normalized()
		var sp := f.skin(q)
		var n := _n(q, sp)
		var lay := (n + Vector3(0, lk.fin_droop, 0.25)).normalized()
		var x := lay.cross(Vector3(0, 0.75, 0.65)).normalized()
		fins.append({"q": q, "side": s, "n": n, "lay": lay, "x": x, "at": sp - n * 0.01, "anchor": sp, "k": kf, "long": fl, "wide": fw})

	# antennae
	ants.clear()
	var ka := k_of(5)
	var al := lng(5)
	for s in SIDES:
		var q := Vector3(lk.antenna.x * s, lk.antenna.y, lk.antenna.z).normalized()
		var sp := f.skin(q, lift_on if under_shell(q) else 0.0)
		var n := (_n(q, sp) + Vector3.UP * 0.5).normalized()
		var p0 := sp - n * 0.03
		var p1 := p0 + n * 0.34 * ka * al + Vector3(0, 0, 0.05)
		var p2 := p1 + (n + Vector3(-s * 0.25, 0.3, -0.35)).normalized() * 0.26 * ka * al
		ants.append({"q": q, "side": s, "n": n, "anchor": sp, "p0": p0, "p1": p1, "p2": p2, "k": ka, "w": thk(5)})

	# the collars at rest, in joint order
	rest_joints = PackedVector4Array()
	rest_joints.resize(12)
	for i in 4:
		var a: Vector3 = legs[i].anchor
		rest_joints[i] = Vector4(a.x, a.y, a.z, 0.124) if worn & Species.LEGS else Vector4.ZERO
	for i in 2:
		var a: Vector3 = fins[i].anchor
		rest_joints[4 + i] = Vector4(a.x, a.y, a.z, 0.071) if worn & Species.FINS else Vector4.ZERO
		var b: Vector3 = ants[i].anchor
		rest_joints[6 + i] = Vector4(b.x, b.y, b.z, 0.062) if worn & Species.ANTENNAE else Vector4.ZERO
		if stalk and i < eyes.size():
			var c: Vector3 = eyes[i].anchor
			rest_joints[8 + i] = Vector4(c.x, c.y, c.z, 0.085) if worn & Species.EYES else Vector4.ZERO
	if with_spikes:
		layout_spikes()
	push_body()


func layout_spikes() -> void:
	spikes.clear()
	var gold := PI * (3.0 - sqrt(5.0))
	var ks := k_of(4) * 0.9
	var sb := Basis.from_scale(Vector3(thk(4), lng(4), thk(4))) * ks
	var avoid: Array[Vector3] = []
	for e in eyes:
		avoid.append(e.q)
	for a in ants:
		avoid.append(a.q)
	for i in 46:
		var y := 1.0 - i / 23.0
		var rr := sqrt(maxf(0.0, 1.0 - y * y))
		var q := Vector3(cos(gold * i) * rr, y, sin(gold * i) * rr)
		if q.dot(Vector3(0, 0.75, 0.66)) < 0.05 or absf(q.x) < 0.08:
			continue
		if under_shell(q):
			continue
		var close := false
		for a in avoid:
			if q.angle_to(a) < 0.35:
				close = true
				break
		if close:
			continue
		var p := field.skin(q)
		var n := _n(q, p)
		spikes.append(Transform3D(_frame(n) * sb, p))
