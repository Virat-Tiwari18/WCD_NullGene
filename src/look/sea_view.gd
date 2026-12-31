class_name SeaView
extends Node3D
## The sea round an island and what one sees over it: the water with its mirror, the sand and the rocks under it, other islands on
## the horizon, clouds. The shape of shore and bed comes from Sea, the colours from Look. setup() once, step() every frame.
## The surface moves by the same sum here (level()) and in water.gdshader (swell()).

const LAYER := 2                           # the sea and its bed: the mirrored camera does not see them
const RINGS := 16
const BODIES := 8
const SHELF_ROWS := 52
const SPOKES := 360
const GROUP := &"sea_view"                  # whoever has to know that there is a sea

static var _disc: ArrayMesh                # these are the same for every island: made once, on a worker, while the title is up
static var _cloud_meshes: Array[ArrayMesh] = []
static var _far_meshes: Array[ArrayMesh] = []

const FAR_COLOURS: Array = [[Color(0.36, 0.70, 0.62), Color(0.88, 0.78, 0.60)], [Color(0.82, 0.55, 0.20), Color(0.90, 0.76, 0.52)],
	[Color(0.50, 0.20, 0.24), Color(0.86, 0.70, 0.56)], [Color(0.91, 0.87, 0.78), Color(0.91, 0.87, 0.78)]]

var isl: Island
var land: IslandView
var look: Look
var eye: Camera3D                          # the camera of the game
var coast: ImageTexture                    # the reach of the shore by angle, for every shader that wants to know how far the sea is

var _mat: ShaderMaterial
var _mirror: SubViewport
var _mirror_eye: Camera3D
var _cloud_mat: ShaderMaterial
var _far: Array[Node3D] = []
var _clouds: Array[Node3D] = []
var _time := 0.0


## What needs a moment. Safe on a worker, once.
static func bake() -> void:
	if _disc: return
	_disc = _make_disc(700.0)
	_cloud_meshes = _make_clouds()
	_far_meshes = _make_far()


static func coast_texture(rim: PackedFloat32Array) -> ImageTexture:
	var img := Image.create_empty(rim.size(), 1, false, Image.FORMAT_RF)
	for i in rim.size(): img.set_pixel(i, 0, Color(rim[i], 0, 0))
	return ImageTexture.create_from_image(img)


func setup(p_isl: Island, p_land: IslandView, p_look: Look, p_eye: Camera3D) -> void:
	isl = p_isl
	land = p_land
	look = p_look
	eye = p_eye
	bake()
	add_to_group(GROUP)
	coast = land.coast_tex
	_mat = _shaded("water")
	_mat.render_priority = -20                                  # before everything else that is see-through
	var sea := _put(_disc, _mat, LAYER)
	sea.position.y = Sea.LEVEL
	_put(_shelf(), _shaded("shelf"), LAYER)
	_rocks()
	_horizon()
	_make_mirror()
	look.changed.connect(_quality)
	_quality(look.level)


func _exit_tree() -> void:
	if look and look.changed.is_connected(_quality): look.changed.disconnect(_quality)


## Put away with the island: the mirror must not go on drawing a world nobody sees.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _mirror and not is_visible_in_tree():
		_mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED


## The height of the water at p, `sd` metres from the shore: the same sum as swell() in water.gdshader.
static func level(p: Vector2, sd: float, t: float) -> float:
	var h := 0.034 * sin(p.x * 0.55 + p.y * 0.30 + t * 0.9) + 0.026 * sin(p.y * 0.71 - p.x * 0.42 + t * 0.7 + 1.0)
	return Sea.LEVEL + h * (0.25 + 1.75 * smoothstep(0.0, 12.0, sd)) + 0.007 * sin(p.x * 1.7 - p.y * 1.2 + t * 1.4)


## rings: x, z, age, strength. bodies: x, z, radius, speed, with the way each one goes. fish: x, z, heading, how well it shows.
func step(dt: float, rings: Array[Vector4], bodies: Array[Vector4], ways: Array[Vector2], fish: Vector4) -> void:
	_time += dt
	var now := look.now
	_mat.set_shader_parameter("shallow_c", now.shallow)
	_mat.set_shader_parameter("mid_c", now.water)
	_mat.set_shader_parameter("deep_c", now.deep)
	_mat.set_shader_parameter("mirror_max", now.mirror)
	_mat.set_shader_parameter("ring_n", mini(rings.size(), RINGS))
	if not rings.is_empty(): _mat.set_shader_parameter("rings", rings.slice(0, RINGS))
	_mat.set_shader_parameter("body_n", mini(bodies.size(), BODIES))
	if not bodies.is_empty():
		var w: Array[Vector4] = []
		for i in mini(ways.size(), BODIES): w.append(Vector4(ways[i].x, ways[i].y, 0, 0))
		_mat.set_shader_parameter("bodies", bodies.slice(0, BODIES))
		_mat.set_shader_parameter("ways", w)
	_mat.set_shader_parameter("fish", fish)
	_cloud_mat.set_shader_parameter("emit", now.white)
	for i in _clouds.size(): _clouds[i].rotate_y(dt * (0.0010 + 0.0004 * (i % 3)))         # they drift round the whole sky
	# bent into a ball there is no mirror, and the horizon goes under
	var flat := look.bend <= 0.001
	for n in _far: n.visible = look.bend < 0.35
	for n in _clouds: n.visible = look.bend < 0.02
	var on := flat and look.level > Look.Q.LIGHT and is_visible_in_tree()
	_mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_mat.set_shader_parameter("mirror_amt", 1.0 if on else 0.0)
	if on: _follow()


# ------------------------------------------------------------------ the mirror

func _make_mirror() -> void:
	_mirror = SubViewport.new()
	_mirror.size = Vector2i(960, 540)
	_mirror.world_3d = get_viewport().find_world_3d()
	_mirror.use_hdr_2d = true
	_mirror.positional_shadow_atlas_size = 0
	add_child(_mirror)
	_mirror_eye = Camera3D.new()
	_mirror.add_child(_mirror_eye)
	_mirror_eye.cull_mask = (0xFFFFF & ~LAYER) | Look.MIRROR_BIT
	_mirror_eye.current = true
	_mat.set_shader_parameter("mirror_tex", _mirror.get_texture())


## The camera turned over at the surface. The picture comes out upside down; the sea reads it that way.
func _follow() -> void:
	var t := eye.global_transform
	var over := Vector3(1, -1, 1)
	_mirror_eye.global_transform = Transform3D(Basis(t.basis.x * over, -(t.basis.y * over), t.basis.z * over), Vector3(t.origin.x, 2.0 * Sea.LEVEL - t.origin.y, t.origin.z))
	_mirror_eye.fov = eye.fov
	_mirror_eye.near = eye.near
	_mirror_eye.far = eye.far


func _quality(q: int) -> void:
	_mirror.size = Vector2i(960, 540) if q == Look.Q.FULL else Vector2i(480, 270)


# ------------------------------------------------------------------ what lies under the water

func _shelf() -> ArrayMesh:
	var v := PackedVector3Array()
	var lump := FastNoiseLite.new()
	lump.frequency = 0.35
	for q in SHELF_ROWS:
		var d := -0.55 + 13.5 * pow(float(q) / (SHELF_ROWS - 1), 1.45)
		var rough := lerpf(0.03, 0.16, smoothstep(3.0, 7.0, d)) * smoothstep(-0.2, 0.8, d)
		var bed := Sea.bed(d)
		for a in SPOKES:
			var p := Vector2.from_angle(TAU * a / SPOKES) * (isl.sea.rim[a] + d)
			v.append(Vector3(p.x, bed + lump.get_noise_2d(p.x, p.y) * rough, p.y))
	return _array_mesh(v, _ring_normals(v, SHELF_ROWS, SPOKES), _ring_faces(SHELF_ROWS, SPOKES))


## The rocks of Sea, each a boulder of the island pulled to the height the rules know.
func _rocks() -> void:
	var m := _plain(Color(0.60, 0.53, 0.47), Color(0.80, 0.73, 0.64))
	m.set_shader_parameter("rocky", 1.0)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var meshes: Array[Mesh] = []
	for k: String in ["rock_a", "rock_b", "rock_c"]: meshes.append(land.load_mesh(k, SphereMesh.new()))
	var lists: Array = [[], [], []]
	for i in isl.sea.rocks.size():
		var q := isl.sea.rocks[i]
		var box := meshes[i % 3].get_aabb()
		var wide := q.z / ((box.size.x + box.size.z) * 0.25)
		var foot := Sea.bed(isl.sea.beyond(Vector2(q.x, q.y))) - q.z * 0.25
		var high := clampf((q.w - foot) / box.size.y, wide * 0.6, wide * 1.7)
		lists[i % 3].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(wide, high, wide)), Vector3(q.x, q.w - box.end.y * high, q.y)))
	for k in 3:
		if lists[k].is_empty(): continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = meshes[k]
		mm.instance_count = lists[k].size()
		for i in lists[k].size():
			mm.set_instance_transform(i, lists[k][i])
			mm.set_instance_custom_data(i, Color(r.randf(), 0, 0, 0))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.custom_aabb = AABB(Vector3(-40, -4, -40), Vector3(80, 10, 80))
		add_child(mi)


# ------------------------------------------------------------------ the horizon

## Other islands far out, paler the further away; one in four has no colour yet. And clouds.
func _horizon() -> void:
	var r := Island.stream(isl.seed_text, "horizon")
	var mats: Array[ShaderMaterial] = []
	for pair: Array in FAR_COLOURS: mats.append(_plain(pair[0], pair[1]))
	var turn := r.randf() * TAU
	for i in _far_meshes.size():
		var th := turn + TAU * i / _far_meshes.size() + r.randf_range(-0.25, 0.25)
		var far := r.randf_range(85.0, 190.0)
		var mi := _put(_far_meshes[i], mats[r.randi() % mats.size()])
		mi.position = Vector3(cos(th) * far, Sea.LEVEL, sin(th) * far)
		_far.append(mi)
	_cloud_mat = _plain(Color(0.97, 0.94, 0.90), Color(0.97, 0.94, 0.90))
	for i in 13:
		var th := TAU * i / 13.0 + r.randf_range(-0.15, 0.15)
		var far := r.randf_range(90.0, 170.0)
		var pivot := Node3D.new()
		add_child(pivot)
		var mi := _put(_cloud_meshes[i % _cloud_meshes.size()], _cloud_mat)
		mi.reparent(pivot)
		mi.position = Vector3(cos(th) * far, far * r.randf_range(0.12, 0.34), sin(th) * far)
		mi.rotation.y = -th + PI * 0.5 + r.randf_range(-0.4, 0.4)
		mi.scale = Vector3.ONE * far * r.randf_range(0.055, 0.10)
		_clouds.append(pivot)


static func _make_far() -> Array[ArrayMesh]:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var out: Array[ArrayMesh] = []
	for i in 9:
		var wide := r.randf_range(11.0, 24.0)
		var high := r.randf_range(3.5, 9.0)
		var bump := FastNoiseLite.new()
		bump.seed = i * 31 + 3
		bump.frequency = 0.07
		var n := 72
		var rows := 26
		var v := PackedVector3Array()
		var c := PackedColorArray()
		for q in rows:
			var u := float(q) / (rows - 1)
			for a in n:
				var t := TAU * a / n
				var p := Vector2(cos(t), sin(t)) * wide * (1.0 + 0.35 * bump.get_noise_2d(cos(t) * 12.0, sin(t) * 12.0)) * u
				var y := high * pow(1.0 - u, 0.8) * (0.55 + 0.9 * bump.get_noise_2d(p.x + 50.0, p.y)) + 0.5 * smoothstep(1.0, 0.9, u) - 0.25
				v.append(Vector3(p.x, y, p.y))
				c.append(Color(smoothstep(0.80, 0.93, u), 0, 0))
		out.append(_array_mesh(v, _ring_normals(v, rows, n), _ring_faces(rows, n), c))
	return out


## Balls of pale clay pressed into one another: the outside of all of them, taken along rays from the middle, then rubbed smooth.
static func _make_clouds() -> Array[ArrayMesh]:
	var r := RandomNumberGenerator.new()
	r.seed = 9
	var ico := BodyField.icosphere(4)
	var dirs: PackedVector3Array = ico[0]
	var tris: PackedInt32Array = ico[1]
	var near: Array[PackedInt32Array] = []
	near.resize(dirs.size())
	for t in range(0, tris.size(), 3):
		for e in 3: near[tris[t + e]].append(tris[t + (e + 1) % 3])
	var out: Array[ArrayMesh] = []
	for i in 7:
		var balls: Array[Vector4] = []
		var n := r.randi_range(5, 8)
		for k in n:
			var x := lerpf(-1.0, 1.0, (k + 0.5) / n)
			balls.append(Vector4(x * 1.5 + r.randf_range(-0.1, 0.1), r.randf_range(-0.05, 0.22) + 0.25 * (1.0 - x * x), r.randf_range(-0.25, 0.25), r.randf_range(0.38, 0.62) * (1.0 - 0.35 * absf(x))))
		var v := PackedVector3Array()
		for d in dirs:
			var best := 0.05
			for b in balls:
				var o := Vector3(b.x, b.y, b.z)
				var along := d.dot(o)
				var q := b.w * b.w - (o.length_squared() - along * along)
				if q > 0.0: best = maxf(best, along + sqrt(q))
			var p := d * best
			if p.y < -0.22: p.y = -0.22 + (p.y + 0.22) * 0.25
			v.append(p)
		for pass_no in 3:
			var w := v.duplicate()
			for k in v.size():
				var s := Vector3.ZERO
				for q in near[k]: s += w[q]
				v[k] = w[k].lerp(s / near[k].size(), 0.5)
		var nn := PackedVector3Array()
		nn.resize(v.size())
		var idx := tris.duplicate()
		for t in range(0, tris.size(), 3):
			var a := v[tris[t]]
			var f := (v[tris[t + 2]] - a).cross(v[tris[t + 1]] - a)
			if f.dot(a) < 0.0:                                         # Godot's front faces wind clockwise
				f = -f
				idx[t + 1] = tris[t + 2]
				idx[t + 2] = tris[t + 1]
			for e in 3: nn[tris[t + e]] += f
		for k in nn.size(): nn[k] = nn[k].normalized()
		out.append(_array_mesh(v, nn, idx))
	return out


# ------------------------------------------------------------------ building

func _shaded(what: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Look.shader(what)
	m.set_shader_parameter("coast_r", coast)
	return m


## A prop that does not wait to be seen.
func _plain(base: Color, second: Color) -> ShaderMaterial:
	var m := land.make_prop_mat(base, second)
	m.set_shader_parameter("pop", false)
	m.set_shader_parameter("coast_r", coast)
	return m


func _put(mesh: Mesh, mat: Material, layer := 1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = layer
	mi.extra_cull_margin = 60.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


static func _make_disc(r_max: float) -> ArrayMesh:
	var radii: Array[float] = [0.0]
	var r := 0.0
	while r < r_max:
		r += 0.45 if r < 34.0 else maxf(0.45, (r - 34.0) * 0.10 + 0.6)
		radii.append(minf(r, r_max))
	var n := 288
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	for q in radii.size():
		for a in n:
			var t := TAU * a / n
			v.append(Vector3(cos(t) * radii[q], 0.0, sin(t) * radii[q]))
			nn.append(Vector3.UP)
	return _array_mesh(v, nn, _ring_faces(radii.size(), n))


## Triangles between rings of n points, facing up.
static func _ring_faces(rows: int, n: int) -> PackedInt32Array:
	var idx := PackedInt32Array()
	idx.resize((rows - 1) * n * 6)
	var k := 0
	for q in rows - 1:
		for a in n:
			var a2 := (a + 1) % n
			idx[k] = q * n + a
			idx[k + 1] = (q + 1) * n + a
			idx[k + 2] = (q + 1) * n + a2
			idx[k + 3] = q * n + a
			idx[k + 4] = (q + 1) * n + a2
			idx[k + 5] = q * n + a2
			k += 6
	return idx


static func _ring_normals(v: PackedVector3Array, rows: int, n: int) -> PackedVector3Array:
	var nn := PackedVector3Array()
	nn.resize(v.size())
	for q in rows:
		for a in n:
			var pu := v[mini(q + 1, rows - 1) * n + a] - v[maxi(q - 1, 0) * n + a]
			var pv := v[q * n + (a + 1) % n] - v[q * n + (a + n - 1) % n]
			var k := pv.cross(pu).normalized()
			nn[q * n + a] = Vector3.UP if k.length_squared() < 0.1 else (k if k.y > 0.0 else -k)
	return nn


static func _array_mesh(v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array, c := PackedColorArray()) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_INDEX] = idx
	if c.size() == v.size(): arrays[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
