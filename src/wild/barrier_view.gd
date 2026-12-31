class_name BarrierView
extends Node3D
## The barrier across the island, one look for each of the ten, and the streaks of the weather.
## It reads the sim and decides nothing: setup() once, then take() with the events and step() every frame.

const SHADERS := "res://src/wild/shaders/"
const STREAKS := 90
const HEDGE_VARIANTS := 3

var _bent := {}                         # bush -> {lean, vel, to, hold}: the ones somebody has pushed aside
var _shaking := {}                      # bush or stone -> seconds of shaking left
var _hp_was := PackedFloat32Array()
var _bits: MultiMesh                    # what a bush or a stone breaks into
var _bit: Array[Dictionary] = []        # {at, vel, t, size, spin}
var _next_bit := 0
var _stone_left := {}                   # how much of every stone is left
var sim: WildSim
var land: IslandView
var isl: Island
var kind := -1
var less_motion := false

var _time := 0.0
var _seen := 0.0                      # how much the mist has been thinned, 0..1
var _r := RandomNumberGenerator.new()
# mist
var _mist: Array[ShaderMaterial] = []
var _pit_holes: Array[Node3D] = []
# hedge and stones
var _wall_mm: Array[MultiMesh] = []
var _wall_state := PackedInt32Array()
var _wall_was := PackedVector2Array()
var _wall_turn := PackedFloat32Array()
# canyon
var _crumbs: MultiMesh
var _crumb_t := PackedFloat32Array()
var _crumb_at := PackedVector3Array()
var _next_crumb := 0.5
# storm
var _grass: ShaderMaterial
# snappers
var _snappers: Array[Dictionary] = []   # {node, jaws, t}
var _steam: MultiMesh                    # what a nose smells rising from the buried ones
# streaks of the wind
var _streaks: MultiMesh
var _streak_p := PackedVector3Array()


func setup(p_sim: WildSim, p_land: IslandView) -> void:
	sim = p_sim
	land = p_land
	isl = sim.isl
	kind = isl.barrier
	_r.seed = (isl.seed_text + ":barrier").hash()
	match kind:
		Kin.EYES: _build_mist()
		Kin.MOUTH: _build_hedge()
		Kin.LEGS: _build_drape(-2.2, 1.6, 0)
		Kin.ARMS: _build_stones()
		Kin.TAIL: _build_drape(-3.4, 3.8, 1)
		Kin.FINS: _build_lake()
		Kin.WINGS:
			_build_drape(-2.4, 2.4, 2)
			_build_canyon_crumbs()
		Kin.SPIKES: _build_grass()
		Kin.FEELERS: _build_snappers()
	_build_streaks()


func take(events: Array) -> void:
	for e: Array in events:
		if int(e[0]) == WildSim.Ev.SNAP and int(e[1]) < _snappers.size():
			_snappers[int(e[1])].t = 0.0


const SMELL_R := 4.0
const STEAM := 48


## Thin steam in the colour of the pack over every buried mound a nose can reach.
func _step_steam(centre: Vector3, nose: Color) -> void:
	if _steam == null:
		if nose.a <= 0.0: return
		var ball := SphereMesh.new()
		ball.radius = 1.0
		ball.height = 2.0
		ball.radial_segments = 8
		ball.rings = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ball.material = mat
		_steam = MultiMesh.new()
		_steam.transform_format = MultiMesh.TRANSFORM_3D
		_steam.use_colors = true
		_steam.mesh = ball
		_steam.instance_count = STEAM
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = _steam
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	var n := 0
	for s in _snappers:
		var at: Vector3 = (s.node as Node3D).position
		var near := Vector2(at.x - centre.x, at.z - centre.z).length()
		if nose.a <= 0.0 or near > SMELL_R: continue
		for k in 4:
			if n >= STEAM: break
			var f := fposmod(_time * (0.25 if less_motion else 0.5) + k * 0.25 + at.x, 1.0)
			var size := 0.035 + 0.045 * f
			var drift := Vector3(sin(f * 6.0 + k + at.z) * 0.07, 0.08 + 0.55 * f, cos(f * 5.0 + k) * 0.05)
			_steam.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * size), at + drift))
			_steam.set_instance_color(n, Color(nose.r, nose.g, nose.b, 0.55 * sin(PI * f)))
			n += 1
	for i in range(n, STEAM): _steam.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))


## `eyes` and `feel`: the steps of the leader in those families. `gust`: 0..1 of the weather, `warn`: 0..1 before it.
func step(dt: float, centre: Vector3, eyes: int, feel: int, gust: float, warn: float, nose := Color(0, 0, 0, 0)) -> void:
	_time += dt
	var see := 1.0 if eyes >= 2 or sim.echo > 0.0 else 0.0
	_seen = move_toward(_seen, see, dt * 1.2)
	match kind:
		Kin.EYES:
			for m in _mist: m.set_shader_parameter("density", lerpf(1.0, 0.33, _seen))
			for h in _pit_holes: h.visible = _seen > 0.35
		Kin.MOUTH: _step_hedge(dt)
		Kin.ARMS: _step_stones(dt)
		Kin.WINGS: _step_crumbs(dt)
		Kin.SPIKES:
			_grass.set_shader_parameter("gust", 0.7 + 0.3 * sin(_time * 3.1) * (0.4 if less_motion else 1.0))
		Kin.FEELERS: _step_snappers(dt, feel, centre, nose)
	_step_streaks(dt, centre, gust, warn)


# ------------------------------------------------------------------ shared

func _clay_mat(base: Color, second: Color, rough := 0.72) -> ShaderMaterial:
	var m := land.make_prop_mat(base, second, rough)
	m.set_shader_parameter("pop", true)
	return m


func _mm(mesh: Mesh, count: int, mat: Material, shadows := true, colours := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = not colours
	mm.use_colors = colours
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
		if not colours: mm.set_instance_custom_data(i, Color(_r.randf(), 0, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.custom_aabb = AABB(Vector3(-28, -5, -22), Vector3(56, 18, 44))
	if not shadows: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _shader_mat(name: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADERS + name + ".gdshader")
	return m


func _on_land(p: Vector2, inside := 0.2) -> bool:
	return isl.coast[isl.node_at(p.x, p.y)] > inside


## A flat round mouth of a pit, facing up.
static func _disc(clay: BirdView.Clay, y: float, r: float, col: Color) -> void:
	const SIDES := 18
	var base := clay.v.size()
	clay.point(Vector3(0, y, 0), Vector3.UP, col)
	for k in SIDES:
		var a := TAU * k / SIDES
		clay.point(Vector3(cos(a) * r, y, sin(a) * r), Vector3.UP, col)
	for k in SIDES: clay.tri(base, base + 1 + k, base + 1 + (k + 1) % SIDES)


## Upright on the ground at `q`.
func _lie(q: Vector2) -> Basis:
	var gx := land.real_ground(q + Vector2(0.3, 0)) - land.real_ground(q - Vector2(0.3, 0))
	var gz := land.real_ground(q + Vector2(0, 0.3)) - land.real_ground(q - Vector2(0, 0.3))
	return Basis(Quaternion(Vector3.UP, Vector3(-gx / 0.6, 1.0, -gz / 0.6).normalized()))


# ------------------------------------------------------------------ mist: soft layers over the band

func _build_mist() -> void:
	for layer: float in [-2.7, -1.0, 0.7, 2.4]:
		_mist_sheet(layer, false, 2.5 if absf(layer) < 1.5 else 2.0, 0.62)
	_mist_sheet(0.22, true, 0.0, 0.85)
	_mist_sheet(0.62, true, 0.0, 0.55)
	var hole := BirdView.Clay.new()
	for i in 18:
		var a := TAU * i / 18.0
		var b := TAU * (i + 1) / 18.0
		hole.sausage([Vector3(cos(a), 0.0, sin(a)) * 0.34, Vector3(cos(b), 0.0, sin(b)) * 0.34], [0.07, 0.07], Vector2.ONE, Color(1, 0, 0), Color(1, 0, 0))
	_disc(hole, 0.01, 0.32, Color(0, 0, 0))
	var mesh := hole.mesh()
	var mat := _clay_mat(Color(0.14, 0.09, 0.10), Color(0.62, 0.44, 0.34), 0.9)
	for q in isl.pits:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.transform = Transform3D(_lie(q), Vector3(q.x, land.real_ground(q) + 0.03, q.y))
		mi.visible = false
		add_child(mi)
		_pit_holes.append(mi)


## A strip that follows the band: upright from the ground (`off` metres across), or lying flat at `off` metres above it.
func _mist_sheet(off: float, flat: bool, high: float, alpha: float) -> void:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var rows := 6
	var along := 0.0
	var was := Vector3.ZERO
	var cols := 0
	var z := -15.5
	while z <= 15.51:
		var x := isl.band_x(z) + (0.0 if flat else off + 0.35 * sin(z * 0.9 + off * 2.0))
		var p := Vector3(x, 0, z)
		if cols > 0: along += p.distance_to(was)
		was = p
		for k in rows + 1:
			var f := float(k) / rows
			if flat:
				var q := Vector2(x + lerpf(-3.9, 3.9, f), z)
				v.append(Vector3(q.x, land.real_ground(q) + off + 0.12 * sin(q.x * 1.7 + z), q.y))
			else:
				var y := land.real_ground(Vector2(x, z)) - 0.25
				v.append(Vector3(x + 0.25 * sin(f * 3.0 + z), y + f * high, z))
			uv.append(Vector2(along, f))
		cols += 1
		z += 0.5
	for c in cols - 1:
		for k in rows:
			var a := c * (rows + 1) + k
			var b := a + rows + 1
			idx.append_array([a, b, a + 1, a + 1, b, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := _shader_mat("mist")
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("phase", off * 3.7)
	m.set_shader_parameter("drift", 0.05 if less_motion else 0.11)
	m.set_shader_parameter("flat_layer", 1.0 if flat else 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_mist.append(m)


# ------------------------------------------------------------------ hedge: thorn bushes of curled clay

static func _cone(clay: BirdView.Clay, at: Vector3, way: Vector3, ln: float, r: float, col: Color) -> void:
	const SIDES := 6
	var t := way.normalized()
	var side := t.cross(Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(t)
	var base := clay.v.size()
	for k in SIDES:
		var a := TAU * k / SIDES
		var out := side * cos(a) + up * sin(a)
		clay.point(at + out * r, (out * ln + t * r).normalized(), col)
	clay.point(at + t * ln, t, col)
	for k in SIDES: clay.tri(base + k, base + (k + 1) % SIDES, base + SIDES)


static func _bush_mesh(variant: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = 40 + variant
	var clay := BirdView.Clay.new()
	var branches: int = [9, 6, 4][variant]
	var tall: float = [1.0, 0.7, 0.35][variant]
	for i in branches:
		var a0 := TAU * i / branches + r.randf_range(-0.3, 0.3)
		var start := Vector3(cos(a0) * 0.12, -0.03, sin(a0) * 0.12)
		var path: Array = [start]
		var turn := r.randf_range(0.5, 1.2) * (1.0 if i % 2 == 0 else -1.0)
		var reach := r.randf_range(0.30, 0.50)
		var h := r.randf_range(0.45, 0.88) * tall
		for j in range(1, 6):
			var f := j / 5.0
			var a := a0 + turn * f * 2.2
			var rr := 0.12 + reach * sin(f * PI * 0.8)
			path.append(Vector3(cos(a) * rr, h * sin(f * 1.9) * 0.95 + 0.04 * f, sin(a) * rr))
		var radii: Array = [0.075, 0.066, 0.058, 0.050, 0.042, 0.022]
		clay.sausage(path, radii, Vector2.ONE, Color(0, 0, 0), Color(0.15, 0, 0))
		for j in range(1, 6):
			for s in 2:
				var at: Vector3 = (path[j] as Vector3).lerp(path[j - 1], r.randf() * 0.7)
				var out := Vector3(r.randf_range(-1, 1), r.randf_range(-0.2, 1.0), r.randf_range(-1, 1)).normalized()
				_cone(clay, at, out, r.randf_range(0.11, 0.18), 0.040, Color(1, 0, 0))
	return clay.mesh()


func _build_hedge() -> void:
	var mat := _clay_mat(Color(0.36, 0.20, 0.30), Color(0.96, 0.89, 0.70), 0.66)
	for k in HEDGE_VARIANTS:
		_wall_mm.append(_mm(_bush_mesh(k), sim.wall_at.size(), mat).multimesh)
	_wall_state.resize(sim.wall_at.size())
	_wall_state.fill(-9)
	_build_bits(mat)


func _step_hedge(dt: float) -> void:
	var eye := get_viewport().get_camera_3d() if is_inside_tree() else null
	for i in sim.wall_at.size():
		var hp := sim.wall_hp[i]
		var p := sim.wall_at[i]
		var was := _hp_was[i]
		_hp_was[i] = hp
		if hp < was - 0.001: _shaking[i] = 0.2
		# a shell pushes through: only what it touches leans away, stays so a moment and swings back up
		if hp > 0.0:
			var most := deg_to_rad(40.0 if less_motion else 65.0)
			for q in sim.pack():
				if q.kin.step(Kin.SHELL) < 2: continue
				var d := p - q.pos
				var far := d.length()
				if far >= 0.95 or far < 0.01: continue
				_push(i, d / far * most * smoothstep(0.95, 0.7, far))
			# what hangs between the eye and the leader inside the hedge parts to the side, or nobody would see where it is
			var l := sim.leader
			if eye != null and l != null and l.kin.step(Kin.SHELL) >= 2 and absf(l.pos.x - isl.band_x(l.pos.y)) < Island.BAND_HALF[Kin.MOUTH] + 0.4:
				var back := Vector2(eye.global_position.x, eye.global_position.z) - l.pos
				var way := back.normalized()
				var d := p - l.pos
				var along := d.dot(way)
				var side := d.dot(way.orthogonal())
				if along > -0.35 and along < minf(back.length(), 2.4) and absf(side) < 1.15:
					_push(i, way.orthogonal() * (1.0 if side >= 0.0 else -1.0) * most * 1.2 * (1.0 - smoothstep(0.9, 1.15, absf(side))))
		var moving := _bent.has(i) or _shaking.has(i)
		var lean := Vector2.ZERO
		var rustle := 0.0
		if _bent.has(i):
			var b: Dictionary = _bent[i]
			b.hold = float(b.hold) - dt
			var to: Vector2 = b.to if float(b.hold) > 0.0 else Vector2.ZERO
			var step := minf(dt, 0.03)
			var vel: Vector2 = b.vel
			vel += ((to - (b.lean as Vector2)) * 110.0 - vel * (21.0 if less_motion else 11.0)) * step
			b.vel = vel
			b.lean = (b.lean as Vector2) + vel * step
			lean = b.lean
			rustle = minf(vel.length() * 0.05, 0.08)
			if float(b.hold) <= 0.0 and lean.length() < 0.01 and vel.length() < 0.05:
				_bent.erase(i)
				lean = Vector2.ZERO
		var shake := 0.0
		if _shaking.has(i):
			_shaking[i] = float(_shaking[i]) - dt
			shake = sin(_time * 55.0 + i) * (0.08 if less_motion else 0.22)
			if float(_shaking[i]) <= 0.0:
				_shaking.erase(i)
				shake = 0.0
				if hp <= 0.0: _break(p, 0.3)
		var st := 0 if hp > 0.66 else (1 if hp > 0.33 else 2)
		if hp <= 0.0 and not _shaking.has(i): st = -1
		if st == _wall_state[i] and not moving: continue
		_wall_state[i] = st
		var y := land.real_ground(p)
		var sc: float = [1.0, 0.92, 0.85][maxi(st, 0)]
		var basis := Basis(Vector3.UP, i * 2.4).scaled(Vector3(sc * 1.06, sc, sc * 1.06))
		if lean.length() > 0.001: basis = Basis(Vector3(lean.y, 0, -lean.x).normalized(), lean.length() + rustle * sin(_time * 31.0 + i)) * basis
		if shake != 0.0: basis = Basis(Vector3(cos(i * 1.7), 0, sin(i * 1.7)), shake) * basis
		for k in HEDGE_VARIANTS:
			_wall_mm[k].set_instance_transform(i, Transform3D(basis if k == st else Basis().scaled(Vector3.ZERO), Vector3(p.x, y - 0.02, p.y)))
	_step_bits(dt)


func _push(i: int, to: Vector2) -> void:
	if not _bent.has(i): _bent[i] = {"lean": Vector2.ZERO, "vel": Vector2.ZERO, "to": Vector2.ZERO, "hold": 0.0}
	var b: Dictionary = _bent[i]
	if float(b.hold) < 0.38 or to.length() >= (b.to as Vector2).length(): b.to = to
	b.hold = 0.4


# ------------------------------------------------------------------ what falls when a bush or a stone gives way

func _build_bits(mat: Material) -> void:
	var clay := BirdView.Clay.new()
	clay.ball(Vector3.ZERO, 1.0, Color(0, 0, 0), Vector2.ZERO, 1)
	_bits = _mm(clay.mesh(), 48, mat).multimesh
	_bit.resize(48)
	for i in 48: _bit[i] = {"t": 9.0}
	_hp_was = sim.wall_hp.duplicate()


func _break(p: Vector2, high: float) -> void:
	for j in (5 if less_motion else 9):
		var way := Vector3(cos(j * 2.4), 0.0, sin(j * 2.4))
		_bit[_next_bit] = {"at": Vector3(p.x, land.real_ground(p) + high * _r.randf_range(0.5, 1.4), p.y) + way * 0.18,
			"vel": way * _r.randf_range(0.5, 1.4) * (0.5 if less_motion else 1.0) + Vector3.UP * _r.randf_range(0.6, 2.0) * (0.4 if less_motion else 1.0),
			"t": 0.0, "size": _r.randf_range(0.07, 0.14)}
		_next_bit = (_next_bit + 1) % _bit.size()


func _step_bits(dt: float) -> void:
	for i in _bit.size():
		var b := _bit[i]
		if float(b.t) >= 8.0: continue
		b.t = float(b.t) + dt
		b.vel = (b.vel as Vector3) + Vector3.DOWN * 9.0 * dt
		b.at = (b.at as Vector3) + (b.vel as Vector3) * dt
		var s := float(b.size) * (1.0 - smoothstep(0.25, 0.5, float(b.t))) if float(b.t) < 0.5 else 0.0
		if float(b.t) >= 0.5: b.t = 9.0
		_bits.set_instance_transform(i, Transform3D(Basis(Vector3(0.6, 0.8, 0), float(b.t) * 9.0 + i).scaled(Vector3.ONE * s), b.at))


# ------------------------------------------------------------------ rockfall: big stones that can be dragged away

func _build_stones() -> void:
	var mat := _clay_mat(Color(0.55, 0.45, 0.40), Color(0.78, 0.68, 0.58), 0.8)
	mat.set_shader_parameter("rocky", 1.0)
	var n := sim.wall_at.size()
	for k in 3:
		var fallback := SphereMesh.new()
		fallback.radius = 1.0
		fallback.height = 1.6
		_wall_mm.append(_mm(land.load_mesh(["rock_a", "rock_b", "rock_c"][k], fallback), n * 2, mat).multimesh)
	_wall_was.resize(n)
	_wall_was.fill(Vector2.INF)
	_wall_turn.resize(n)
	for i in n: _wall_turn[i] = _r.randf() * TAU
	_build_bits(mat)


func _step_stones(dt: float) -> void:
	for i in sim.wall_at.size():
		var p := sim.wall_at[i]
		var hp := sim.wall_hp[i]                               # jaws take a bit off it every time, until it falls apart
		var left := 0.0 if hp <= 0.0 else lerpf(0.55, 1.0, ceilf(hp * 5.0) / 5.0)
		if hp < _hp_was[i] - 0.001: _shaking[i] = 0.2
		_hp_was[i] = hp
		var shake := 0.0
		var moving := _shaking.has(i)
		if moving:
			_shaking[i] = float(_shaking[i]) - dt
			shake = sin(_time * 55.0 + i) * (0.02 if less_motion else 0.06)
			if float(_shaking[i]) <= 0.0:
				_shaking.erase(i)
				shake = 0.0
				if left <= 0.0: _break(p, 0.4)
			elif left <= 0.0: left = 0.55                      # it stands, shaking, before it falls apart
		if not moving and p.distance_squared_to(_wall_was[i]) < 0.0001 and is_equal_approx(left, _stone_left.get(i, 1.0)): continue
		_stone_left[i] = left
		_wall_turn[i] += 0.0 if not _wall_was[i].is_finite() else _wall_was[i].distance_to(p) * 1.4
		_wall_was[i] = p
		var k := i % 3
		var y := land.real_ground(p)
		var sc := (0.50 + 0.06 * sin(i * 7.3)) * maxf(left, 0.001)
		var b := Basis(Vector3.UP, _wall_turn[i]).scaled(Vector3(sc, sc * (1.25 + 0.3 * sin(i * 3.1)), sc))
		for j in 3:
			_wall_mm[j].set_instance_transform(i, Transform3D(b if j == k else Basis().scaled(Vector3.ZERO), Vector3(p.x + shake, y, p.y)))
			# a small stone leaning on the big one
			var q := p + Vector2.from_angle(_wall_turn[i] + i) * 0.42
			var small := Basis(Vector3.UP, i * 1.7).scaled(Vector3.ONE * (0.17 + 0.05 * sin(i * 5.0)) * (1.0 if left > 0.0 else 1.5))      # of a stone that fell apart only the small one stays
			_wall_mm[j].set_instance_transform(sim.wall_at.size() + i, Transform3D(small if j == (k + 1) % 3 else Basis().scaled(Vector3.ZERO), Vector3(q.x, land.real_ground(q), q.y)))

	_step_bits(dt)


# ------------------------------------------------------------------ cliff, glaze, canyon: a skin on the land

func _build_drape(u0: float, u1: float, mode: int) -> void:
	# cut out of the slab's own triangles: it lies on the land everywhere, so it need not be pulled far in front of it (that hid the legs)
	const NA := IslandView.NA
	const RINGS := IslandView.TOP_RINGS
	var at := PackedVector2Array()
	at.resize((RINGS + 1) * NA)
	var u := PackedFloat32Array()
	u.resize((RINGS + 1) * NA)
	for j in RINGS + 1:
		for a in NA:
			var p := land.slab_corner(j, a)
			at[j * NA + a] = p
			u[j * NA + a] = p.x - isl.band_x(p.y)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var cu := PackedFloat32Array()
	var idx := PackedInt32Array()
	var number := PackedInt32Array()       # corner of the slab -> corner here, -1 not used yet
	number.resize((RINGS + 1) * NA)
	number.fill(-1)
	for j in RINGS:
		for a in NA:
			var b := (a + 1) % NA
			var quad: Array[int] = [j * NA + a, (j + 1) * NA + a, (j + 1) * NA + b, j * NA + b]
			if maxf(maxf(u[quad[0]], u[quad[1]]), maxf(u[quad[2]], u[quad[3]])) < u0: continue
			if minf(minf(u[quad[0]], u[quad[1]]), minf(u[quad[2]], u[quad[3]])) > u1: continue
			for q in quad:
				if number[q] >= 0: continue
				number[q] = v.size()
				var p := at[q]
				var y := land.real_ground(p)
				v.append(Vector3(p.x, y, p.y))
				var gx := land.real_ground(p + Vector2(0.15, 0)) - land.real_ground(p - Vector2(0.15, 0))
				var gz := land.real_ground(p + Vector2(0, 0.15)) - land.real_ground(p - Vector2(0, 0.15))
				n.append(Vector3(-gx / 0.3, 1.0, -gz / 0.3).normalized())
				cu.append_array([y, p.x, p.y, u[q]])
			idx.append_array([number[quad[0]], number[quad[1]], number[quad[2]], number[quad[0]], number[quad[2]], number[quad[3]]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_CUSTOM0] = cu
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var m := land.make_ground_mat("gaze")
	m.shader = Look.shader("drape")
	m.set_shader_parameter("mode", mode)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-28, -5, -22), Vector3(56, 18, 44))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_canyon_crumbs() -> void:
	var clay := BirdView.Clay.new()
	clay.ball(Vector3.ZERO, 1.0, Color(0, 0, 0), Vector2.ZERO, 1)
	_crumbs = _mm(clay.mesh(), 16, _clay_mat(Color(0.52, 0.28, 0.18), Color(0.7, 0.45, 0.3))).multimesh
	_crumb_t.resize(16)
	_crumb_t.fill(9.0)
	_crumb_at.resize(16)


func _step_crumbs(dt: float) -> void:
	_next_crumb -= dt
	if _next_crumb <= 0.0:
		_next_crumb = _r.randf_range(0.2, 0.7)
		for i in 16:
			if _crumb_t[i] < 2.0: continue
			var z := _r.randf_range(-12.0, 12.0)
			var side := -1.0 if _r.randf() < 0.5 else 1.0
			var x := isl.band_x(z) + side * _r.randf_range(1.25, 1.45)
			_crumb_at[i] = Vector3(x - side * 0.15, land.real_ground(Vector2(x, z)) - 0.1, z)
			_crumb_t[i] = 0.0
			break
	for i in 16:
		if _crumb_t[i] >= 2.0: continue
		_crumb_t[i] += dt
		var t := _crumb_t[i]
		var p := _crumb_at[i] + Vector3(0, -2.2 * t * t, 0)
		var s := 0.05 + 0.03 * sin(i * 9.0)
		if p.y < -1.2 or t >= 2.0:
			s = 0.0
			_crumb_t[i] = 9.0
		_crumbs.set_instance_transform(i, Transform3D(Basis(Vector3(0.6, 0.8, 0), t * 7.0).scaled(Vector3.ONE * s), p))


# ------------------------------------------------------------------ lake: slow rings on the water

func _build_lake() -> void:
	var v := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var nu := 33
	var nz := int(31.0 / 0.35) + 1
	for j in nz:
		var z := -15.5 + j * 0.35
		var mid := isl.band_x(z)
		for i in nu:
			var p := Vector2(mid - 3.4 + i * 6.8 / (nu - 1), z)
			v.append(Vector3(p.x, Island.BOG_Y + 0.08, p.y))
			var deep := isl.bog[isl.node_at(p.x, p.y)]
			var coast := isl.coast[isl.node_at(p.x, p.y)]
			col.append(Color(1, 1, 1, smoothstep(0.05, 0.45, deep) * smoothstep(0.4, 1.4, coast)))
	for j in nz - 1:
		for i in nu - 1:
			var a := j * nu + i
			if col[a].a + col[a + 1].a + col[a + nu].a + col[a + nu + 1].a <= 0.0: continue
			idx.append_array([a, a + nu, a + 1, a + 1, a + nu, a + nu + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = col
	var nor := PackedVector3Array()
	nor.resize(v.size())
	nor.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = nor
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := ShaderMaterial.new()
	m.shader = Look.shader("ripple")
	m.render_priority = 1                          # over the bog's own skin
	m.set_shader_parameter("calm", 1.0 if less_motion else 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# clay lily pads, so the far bank is easy to judge
	var pad := CylinderMesh.new()
	pad.top_radius = 1.0
	pad.bottom_radius = 0.9
	pad.height = 0.22
	pad.radial_segments = 18
	var leaf := _clay_mat(Color(0.30, 0.58, 0.26), Color(0.60, 0.74, 0.30), 0.55)
	leaf.set_shader_parameter("thin", 1.0)
	leaf.set_shader_parameter("turns", 1.0)
	var pads := _mm(pad, 46, leaf, false)
	var at := 0
	for k in 400:
		if at >= 46: break
		var z := _r.randf_range(-14.0, 14.0)
		var p := Vector2(isl.band_x(z) + _r.randf_range(-2.6, 2.6), z)
		if isl.bog[isl.node_at(p.x, p.y)] < 0.4: continue
		var s := _r.randf_range(0.14, 0.34)
		pads.multimesh.set_instance_transform(at, Transform3D(Basis(Vector3.UP, _r.randf() * TAU).scaled(Vector3(s, 0.16, s)), Vector3(p.x, Island.BOG_Y + 0.11, p.y)))
		at += 1


# ------------------------------------------------------------------ storm: bent grass and dust

func _build_grass() -> void:
	var fallback := SphereMesh.new()
	fallback.radius = 0.2
	fallback.height = 0.7
	_grass = land.make_prop_mat(Color(0.58, 0.66, 0.30), Color(0.94, 0.86, 0.48), 0.7)
	_grass.set_shader_parameter("pop", true)
	_grass.set_shader_parameter("bend", 1.0)
	_grass.set_shader_parameter("thin", 1.0)
	_grass.set_shader_parameter("turns", 1.0)
	var mm := _mm(land.load_mesh("tuft", fallback), 420, _grass, false)
	var at := 0
	for k in 1600:
		if at >= 420: break
		var z := _r.randf_range(-15.0, 15.0)
		var p := Vector2(isl.band_x(z) + _r.randf_range(-3.3, 3.3), z)
		if not _on_land(p, 0.8) or isl.bog[isl.node_at(p.x, p.y)] > 0.02: continue
		var s := _r.randf_range(0.55, 1.0)
		mm.multimesh.set_instance_transform(at, Transform3D(Basis(Vector3.UP, _r.randf() * TAU).scaled(Vector3(s, s * 1.3, s)), Vector3(p.x, land.real_ground(p) - 0.01, p.y)))
		mm.multimesh.set_instance_custom_data(at, Color(_r.randf(), 0, 1.0, 0))
		at += 1


# ------------------------------------------------------------------ streaks of dust on the wind

func _build_streaks() -> void:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var segs := 8
	for i in segs + 1:
		var f := float(i) / segs
		var w := sin(f * PI)
		var bend := 0.05 * sin(f * TAU)
		v.append(Vector3(f - 0.5, w * 0.5, bend))
		v.append(Vector3(f - 0.5, -w * 0.5, bend))
		uv.append(Vector2(f, 0))
		uv.append(Vector2(f, 1))
	for i in segs:
		var a := i * 2
		idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_streaks = _mm(mesh, STREAKS, _shader_mat("streak"), false, true).multimesh
	_streak_p.resize(STREAKS)
	for i in STREAKS:
		_streak_p[i] = Vector3(_r.randf_range(-8.0, 8.0), _r.randf_range(0.08, 1.7), _r.randf_range(-8.0, 8.0))


## The first two thirds follow the leader in a gust, the rest lie over the band of a storm island.
func _step_streaks(dt: float, centre: Vector3, gust: float, warn: float) -> void:
	var way := Vector3(isl.wind_dir.x, 0, isl.wind_dir.y).normalized()
	var along := Basis(way, Vector3.UP, way.cross(Vector3.UP).normalized())
	var near := maxf(gust, warn * 0.35)
	var storm := kind == Kin.SPIKES
	var half := 0.5 if less_motion else 1.0
	for i in STREAKS:
		var band := storm and i >= 40
		var k := 0.9 if band else near * (0.6 if i >= 40 and storm else 1.0)
		if k <= 0.02:
			_streaks.set_instance_color(i, Color(1, 1, 1, 0))
			continue
		var p := _streak_p[i] + way * (5.5 + 2.0 * sin(i * 3.7)) * dt * (0.55 if less_motion else 1.0)
		p.x = fposmod(p.x + 8.0, 16.0) - 8.0
		p.z = fposmod(p.z + 8.0, 16.0) - 8.0
		_streak_p[i] = p
		var at := centre + p
		if band:
			var z := fposmod(p.z * 2.0 + i * 1.3 + _time * way.z * 6.0, 30.0) - 15.0
			at = Vector3(isl.band_x(z) + p.x * 0.45, 0, z)
		at.y = land.ground(Vector2(at.x, at.z)) + p.y
		var ln := (0.34 + 0.22 * sin(i * 5.1)) * (1.0 + 0.6 * k)
		var b := along * Basis(Vector3.RIGHT, 0.6 * sin(i)) * Basis.from_scale(Vector3(ln, 0.011 + 0.006 * sin(i * 2.0) * half, 1.0))
		_streaks.set_instance_transform(i, Transform3D(b, at))
		var c := Color(0.80, 0.66, 0.48) if i % 3 != 0 else Color(0.97, 0.94, 0.86)
		c.a = 0.62 * clampf(k, 0.0, 1.0) * (0.7 + 0.3 * sin(i * 1.7))
		_streaks.set_instance_color(i, c)


# ------------------------------------------------------------------ snappers: lips in the ground, jaws that jump

## One half of the jaws: a fat half rim with pebble teeth, hinged along the x axis, reaching towards +z.
static func _jaw_mesh() -> ArrayMesh:
	var clay := BirdView.Clay.new()
	var path: Array = []
	var radii: Array = []
	for i in 9:
		var a := PI * i / 8.0
		path.append(Vector3(cos(a) * 0.34, 0.0, sin(a) * 0.34))
		radii.append(0.075)
	clay.sausage(path, radii, Vector2(1.0, 0.8), Color(0, 0, 0), Color(0, 0, 0))
	for i in 3:
		var k := 0.34 * (0.25 + 0.3 * i)
		var row: Array = []
		var thick: Array = []
		for j in 7:
			var a := PI * j / 6.0
			row.append(Vector3(cos(a) * k, -0.02, sin(a) * k))
			thick.append(0.06)
		clay.sausage(row, thick, Vector2(1.0, 0.45), Color(0, 0, 0), Color(0, 0, 0))
	for i in 6:
		var a := PI * (i + 0.5) / 6.0
		var p := Vector3(cos(a) * 0.30, 0.07, sin(a) * 0.30)
		clay.ball(p, 0.052, Color(1, 0, 0), Vector2.ZERO, 1)
	return clay.mesh()


func _build_snappers() -> void:
	var lip := BirdView.Clay.new()
	var path: Array = []
	var radii: Array = []
	for i in 25:
		var a := TAU * i / 24.0
		path.append(Vector3(cos(a) * 0.38, 0.0, sin(a) * 0.38))
		radii.append(0.065)
	lip.sausage(path, radii, Vector2(1.0, 0.6))
	_disc(lip, 0.01, 0.36, Color(1, 0, 0))
	var lip_mesh := lip.mesh()
	var jaw := _jaw_mesh()
	var lip_mat := _clay_mat(Color(0.83, 0.36, 0.42), Color(0.16, 0.06, 0.09), 0.5)
	var jaw_mat := _clay_mat(Color(0.83, 0.36, 0.42), Color(0.95, 0.90, 0.78), 0.55)
	for q in isl.pits:
		var node := Node3D.new()
		node.transform = Transform3D(_lie(q) * Basis(Vector3.UP, q.x * 7.0 + q.y), Vector3(q.x, land.real_ground(q) + 0.03, q.y))
		add_child(node)
		var lips := MeshInstance3D.new()
		lips.mesh = lip_mesh
		lips.material_override = lip_mat
		node.add_child(lips)
		var jaws: Array[Node3D] = []
		for s in 2:
			var j := MeshInstance3D.new()
			j.mesh = jaw
			j.material_override = jaw_mat
			j.visible = false
			node.add_child(j)
			jaws.append(j)
		node.visible = false
		_snappers.append({"node": node, "jaws": jaws, "t": 9.0})


func _step_snappers(dt: float, feel: int, centre: Vector3, nose: Color) -> void:
	var know := feel >= 2 or sim.echo > 0.0
	_step_steam(centre, nose)
	for s in _snappers:
		var t := float(s.t) + dt
		s.t = t
		var node: Node3D = s.node
		var up := t < 1.3
		node.visible = know or up or (nose.a > 0.0 and Vector2(node.position.x - centre.x, node.position.z - centre.z).length() < SMELL_R)
		var jaws: Array[Node3D] = s.jaws
		for k in 2:
			jaws[k].visible = up
			if not up: continue
			# up in a tenth of a second, shut, held, and down again
			var rise := 0.40 * smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.75, 1.25, t))
			var shut := smoothstep(0.04, 0.16, t) * (1.0 - smoothstep(0.75, 1.1, t))
			var turn := PI if k == 1 else 0.0
			jaws[k].basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -1.42 * shut)
			jaws[k].position = Vector3(0, rise, 0) + Basis(Vector3.UP, turn) * Vector3(0, 0, -0.05 * (1.0 - shut))
