class_name PlanetModel
extends Node3D
## The whole planet as a clay ball of radius 1, under one sea (scale the node for any size), for between the islands, the title and the
## ending. Five islands lie on it as raised patches with their own outline and height. One not reached yet is only a dashed
## outline pressed into the blank clay: a missing piece of the planet. It turns slowly, small clay clouds drift round it.

const COUNT := 5
const METRE := 1.0 / 38.0          # radians of the ball per metre of island
const RELIEF := 0.045              # radius per metre of height
const FOOT := 0.062                 # how thick the thinnest land stands
const NA := 144                    # points round an outline
const TOP := 30                    # rings from the middle to the lip
const LIP := 0.9                   # metres of rounded edge
## where each island sits: latitude, longitude in degrees
const PLACES: Array[Vector2] = [Vector2(24, -144), Vector2(-20, -72), Vector2(20, 0), Vector2(-24, 72), Vector2(22, 144)]
const SEA := 1.026                   # the radius of the water the islands stand in
const CHALK := Color("#f7f1e6")      # the dashes of a missing island, drawn on the water

var less_motion := false
var spin := 0.07                   # radians a second while nobody has turned it to an island
var face := Vector3(0.0, 0.5, 0.866)   # turn_to() brings an island to face this way (model space): up and towards the camera

var _globe: Node3D
var _water: ShaderMaterial
var _isles: Array[Island] = []
var _land: Array[Node3D] = []
var _mats: Array[ShaderMaterial] = []
var _dash: Array[MeshInstance3D] = []
var _extras: Array[Node3D] = []
var _clouds: Array[Node3D] = []
var _grown := PackedFloat32Array()
var _rate := PackedFloat32Array()
var _from := Quaternion.IDENTITY
var _to := Quaternion.IDENTITY
var _turn := 1.0
var _turn_time := 1.0
var _shown := COUNT                # islands this run does not reach are not drawn


## Builds the ball and the five islands of this run. All of them are still missing.
func setup(plan: RunPlan) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_land.clear()
	_mats.clear()
	_dash.clear()
	_extras.clear()
	_clouds.clear()
	_shown = plan.length
	_grown.resize(COUNT)
	_grown.fill(0.0)
	_rate.resize(COUNT)
	_rate.fill(0.0)
	_isles.resize(COUNT)
	var work := func(i: int) -> void: _isles[i] = plan.island(i, Tuning.new())
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, COUNT))

	_globe = Node3D.new()
	add_child(_globe)
	_water = ShaderMaterial.new()
	_water.shader = Look.shader("globe_sea")
	_solid(Planet.ball_mesh(128, 96, 1.0), _water, _globe).scale = Vector3.ONE * SEA
	# the sea draws its shallows and foam from the outlines of the islands, one row each
	var coasts := Image.create_empty(NA, COUNT, false, Image.FORMAT_RF)
	var ups := PackedVector3Array()
	var easts := PackedVector3Array()
	for i in COUNT:
		var out := _outline(_isles[i])
		for a in NA: coasts.set_pixel(a, i, Color(out[a], 0.0, 0.0))
		ups.append(_frame(i).y)
		easts.append(_frame(i).x)
		_build_island(i, out)
	_water.set_shader_parameter("coasts", ImageTexture.create_from_image(coasts))
	_water.set_shader_parameter("ups", ups)
	_water.set_shader_parameter("easts", easts)
	_water.set_shader_parameter("grown", _grown)
	_build_clouds(plan.seed_text)


## The first `count` islands stand, in their colours; the others are missing.
func set_done(count: int, colours: Array[Color]) -> void:
	for i in COUNT:
		if i < colours.size():
			_mats[i].set_shader_parameter("own", colours[i])
			_mats[i].set_shader_parameter("own_amt", 0.55)
		_rate[i] = 0.0
		_set_grown(i, 1.0 if i < count else 0.0)


## The island's land rises out of the ball and takes its colours.
func grow(island: int, seconds: float) -> void:
	_set_grown(island, 0.0)
	if seconds <= 0.0:
		_set_grown(island, 1.0)
	else:
		_rate[island] = 1.0 / seconds


## Turns the ball until the island faces `face`, and holds it there.
func turn_to(island: int, seconds: float) -> void:
	var want := Basis(Vector3.RIGHT, face.normalized(), Vector3.RIGHT.cross(face.normalized())).orthonormalized()
	_from = _globe.quaternion
	_to = (want * _frame(island).transposed()).get_rotation_quaternion()
	spin = 0.0
	_turn = 0.0
	_turn_time = seconds
	if seconds <= 0.0:
		_turn = 1.0
		_globe.quaternion = _to


## A place on the island's surface for a figure to stand on, in the world. Its up is spot_up().
func spot(island: int) -> Vector3:
	var isl := _isles[island]
	var p := isl.standable(Vector2(-7.0, 0.0))
	var r := 1.0 if _grown[island] <= 0.0 else lerpf(1.0, _radius(isl, p), _grown[island])
	return _globe.global_transform * (_dir(island, p) * r)


## Which way is up at spot(island), in the world.
func spot_up(island: int) -> Vector3:
	return (spot(island) - _globe.global_position).normalized()


func _process(delta: float) -> void:
	var calm := 0.5 if less_motion else 1.0
	if _turn < 1.0:
		_turn = minf(1.0, _turn + delta / _turn_time)
		_globe.quaternion = _from.slerp(_to, smoothstep(0.0, 1.0, _turn))
	elif spin != 0.0:
		_globe.quaternion = Quaternion(Vector3.UP, spin * calm * delta) * _globe.quaternion
	for i in _clouds.size():
		_clouds[i].rotate_object_local(Vector3.UP, (0.006 + 0.003 * (i % 3)) * calm * delta)          # hardly more than the ground below them
	for i in COUNT:
		if i < _rate.size() and _rate[i] > 0.0:
			_set_grown(i, minf(1.0, _grown[i] + delta * _rate[i]))
			if _grown[i] >= 1.0:
				_rate[i] = 0.0


func _set_grown(i: int, g: float) -> void:
	_grown[i] = g
	_water.set_shader_parameter("grown", _grown)
	_mats[i].set_shader_parameter("grown", g)
	_land[i].visible = g > 0.0
	_dash[i].visible = g < 0.3 and i < _shown
	_dash[i].transparency = smoothstep(0.0, 0.3, g)
	# rocks and berries pop up once the land is nearly there
	var up := smoothstep(0.7, 1.0, g)
	_extras[i].visible = up > 0.0
	for c: Node3D in _extras[i].get_children():
		var home: Transform3D = c.get_meta("home")
		c.transform = Transform3D(home.basis.scaled(Vector3.ONE * maxf(0.01, up + 0.2 * sin(PI * up))), home.origin)


# ------------------------------------------------------------------ building

## The island's own frame on the ball: x east (the way goes that way), y up out of the ball, z south.
func _frame(i: int) -> Basis:
	var lat := deg_to_rad(PLACES[i].x)
	var lon := deg_to_rad(PLACES[i].y)
	var up := Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
	var east := Vector3(cos(lon), 0.0, -sin(lon))
	return Basis(east, up, east.cross(up))


## The way out of the ball at a point of the island, metres from its middle.
func _dir(i: int, p: Vector2) -> Vector3:
	var b := _frame(i)
	var d := p.length() * METRE
	if d < 0.0001:
		return b.y
	var t := (b.x * p.x + b.z * p.y).normalized()
	return b.y * cos(d) + t * sin(d)


func _radius(isl: Island, p: Vector2) -> float:
	return 1.0 + maxf(FOOT + (isl.height_at(p.x, p.y) - 0.9) * RELIEF, 0.012)


func _coast(isl: Island, p: Vector2) -> float:
	var fx := clampf(p.x + Island.HX, 0.0, Island.NX - 1.001)
	var fz := clampf(p.y + Island.HZ, 0.0, Island.NZ - 1.001)
	var n := int(fz) * Island.NX + int(fx)
	fx -= int(fx)
	fz -= int(fz)
	return lerpf(lerpf(isl.coast[n], isl.coast[n + 1], fx), lerpf(isl.coast[n + Island.NX], isl.coast[n + Island.NX + 1], fx), fz)


## Distance from the middle to the coast in each of NA directions.
func _outline(isl: Island) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(NA)
	for a in NA:
		var way := Vector2.from_angle(TAU * a / NA)
		var lim := minf(21.9 / maxf(absf(way.x), 0.0001), 15.9 / maxf(absf(way.y), 0.0001))
		var r := 0.0
		while r < lim and _coast(isl, way * (r + 0.25)) > 0.0:
			r += 0.25
		out[a] = r
	for _pass in 3:
		var was := out.duplicate()
		for a in NA:
			out[a] = was[a] * 0.5 + (was[(a + 1) % NA] + was[(a + NA - 1) % NA]) * 0.25
	return out


## The colour of the land, as the big island draws it.
func _colour(isl: Island, p: Vector2) -> Color:
	var n := isl.node_at(p.x, p.y)
	var c := Color(0.80, 0.70, 0.56)
	c = c.lerp(Color(0.36, 0.70, 0.65), smoothstep(0.15, 0.6, isl.w_wind[n]))
	c = c.lerp(Color(0.80, 0.52, 0.12), smoothstep(0.15, 0.6, isl.w_bog[n]))
	c = c.lerp(Color(0.52, 0.16, 0.22), smoothstep(0.15, 0.6, isl.w_ash[n]))
	if isl.bog[n] > 0.05:
		c = Color(0.95, 0.62, 0.10)
	var y := isl.height_at(p.x, p.y)
	if y < 0.0:
		c = Color(0.30, 0.17, 0.14)                               # the bottom of the crack
	return c * clampf(0.86 + (y - 0.9) * 0.14, 0.7, 1.2)          # higher ground is paler, so the shape reads


func _build_island(i: int, out: PackedFloat32Array) -> void:
	var isl := _isles[i]
	var rings := TOP + 6
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	for j in rings:
		for a in NA:
			var way := Vector2.from_angle(TAU * a / NA)
			var edge := out[a]
			var lip := way * (edge - LIP)
			var p: Vector2
			var r: float
			var col: Color
			var inward: float
			if j <= TOP:
				p = way * (edge - LIP) * float(j) / TOP
				r = _radius(isl, p)
				col = _colour(isl, p)
				inward = 1.0 - float(j) / TOP
			else:
				# a rounded edge and a short side that goes down into the ball
				var q := float(j - TOP) / 5.0
				var phi := q * PI * 0.5
				p = way * (edge - LIP + LIP * sin(phi))
				r = lerpf(0.985, _radius(isl, lip), cos(phi))
				col = _colour(isl, lip) * lerpf(1.0, 0.62, q)
				inward = 0.0
			verts.append(_dir(i, p) * r)
			col = col.srgb_to_linear()
			col.a = inward
			cols.append(col)
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	var idx := PackedInt32Array()
	for j in rings:
		for a in NA:
			var pu := verts[mini(j + 1, rings - 1) * NA + a] - verts[maxi(j - 1, 0) * NA + a]
			var pv := verts[j * NA + (a + 1) % NA] - verts[j * NA + (a + NA - 1) % NA]
			var n := pv.cross(pu)
			normals[j * NA + a] = n.normalized() if n.length_squared() > 1e-14 else verts[j * NA + a].normalized()
			if j < rings - 1:
				var qa := j * NA + a
				var qd := j * NA + (a + 1) % NA
				idx.append_array([qa, qa + NA, qd + NA, qa, qd + NA, qd])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := ShaderMaterial.new()
	m.shader = Look.shader("globe_land")
	_mats.append(m)
	_land.append(_solid(mesh, m, _globe))
	_dash.append(_build_dashes(i, out))
	_extras.append(_build_extras(i))


## The coast of a missing island, cut into dashes and pressed into the blank clay.
func _build_dashes(i: int, out: PackedFloat32Array) -> MeshInstance3D:
	var pts := PackedVector3Array()
	var cum := PackedFloat32Array([0.0])
	for a in NA + 1:
		pts.append(_dir(i, Vector2.from_angle(TAU * a / NA) * out[a % NA]))
		if a > 0:
			cum.append(cum[a - 1] + pts[a].distance_to(pts[a - 1]))
	var total := cum[NA]
	var count := roundi(total / 0.080)
	var period := total / count
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	var seg := 0
	for d in count:
		var base := verts.size()
		var steps := 6
		for s in steps + 1:
			var at := period * (d + 0.6 * s / steps)
			while seg < NA - 1 and cum[seg + 1] < at:
				seg += 1
			var c := pts[seg].lerp(pts[seg + 1], clampf((at - cum[seg]) / maxf(cum[seg + 1] - cum[seg], 0.00001), 0.0, 1.0)).normalized()
			var across := (pts[seg + 1] - pts[seg]).cross(c).normalized()
			# round ends, like a mark made with the end of a tool
			var half := 0.0032 * (0.55 if s == 0 or s == steps else 1.0)
			for side: float in [-1.0, 1.0]:
				verts.append((c + across * half * side).normalized() * 1.004)
				normals.append(c)
		for s in steps:
			var q := base + s * 2
			idx.append_array([q, q + 2, q + 1, q + 1, q + 2, q + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(CHALK, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := _solid(mesh, m, _globe)
	mi.scale = Vector3.ONE * SEA
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## The island's boulders and berry bushes, tiny, so it reads as a place.
func _build_extras(i: int) -> Node3D:
	var isl := _isles[i]
	var root := Node3D.new()
	_globe.add_child(root)
	var rock := _clay(Color(0.78, 0.71, 0.62))
	var berry := _clay(Color(0.88, 0.26, 0.32))
	var ball := _ball(1.0, 12)
	for b in isl.boulders:
		_pebble(root, ball, rock, i, Vector2(b.x, b.y), b.z * 0.03)
	for f in isl.food:
		_pebble(root, ball, berry, i, f, 0.014)
	return root


func _pebble(root: Node3D, mesh: Mesh, mat: Material, i: int, p: Vector2, size: float) -> void:
	var mi := _solid(mesh, mat, root)
	var up := _dir(i, p)
	var t := Transform3D(Basis(Quaternion(Vector3.UP, up)).scaled_local(Vector3(size, size * 0.85, size)), up * (_radius(_isles[i], p) + size * 0.3))
	mi.transform = t
	mi.set_meta("home", t)


func _build_clouds(text: String) -> void:
	var r := Island.stream(text, "clouds")
	var mat := _clay(Color(0.97, 0.95, 0.91))
	var ball := _ball(1.0, 24)
	for i in 6:
		var pivot := Node3D.new()
		_globe.add_child(pivot)                            # they turn with the ball, not with the eye
		pivot.basis = Basis(Vector3(r.randf_range(-1, 1), 0.0, r.randf_range(-1, 1)).normalized(), r.randf_range(-0.6, 0.6))
		var lat := r.randf_range(-0.7, 0.7)
		var lon := TAU * i / 6.0 + r.randf_range(-0.3, 0.3)
		var up := Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
		var side := up.cross(Vector3.UP).normalized()
		var size := r.randf_range(0.045, 0.065)
		for j in 4:
			var s := size * ([1.0, 0.78, 0.62, 0.5][j] as float)
			var off := side * ([0.0, 0.95, -0.95, 1.6][j] as float) * size + up.cross(side) * r.randf_range(-0.4, 0.4) * size
			var mi := _solid(ball, mat, pivot)
			mi.transform = Transform3D(Basis(side, up, side.cross(up)).scaled_local(Vector3(s * 1.15, s * 0.7, s)), up * 1.27 + off)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_clouds.append(pivot)


func _ball(radius: float, segments: int) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = segments
	s.rings = segments / 2
	return s


func _clay(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Look.shader("clay")
	m.set_shader_parameter("colour", c)
	m.set_shader_parameter("weathered", 0.0)
	return m


func _solid(mesh: Mesh, mat: Material, under: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	under.add_child(mi)
	return mi
