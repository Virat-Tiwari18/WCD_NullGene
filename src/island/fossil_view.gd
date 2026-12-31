class_name FossilView
extends Node3D
## What lies buried on a campaign island: a part of the species in pale bone clay, 60 % sunk in the ground with a dashed line round it, or
## (spot 1) an old skin: a thin flat piece of clay with a marking pressed into it.
## It rises out of the clay like the props where the land has been seen. When a creature reaches it, `dig()` lifts it, turns it once,
## paints it in the species' colours and lets it shrink away over the finder. No text, no marker, no arrow. View only.
##
## Use:  var f := FossilView.new(); parent.add_child(f); f.setup(island_view, isl, island_index, spot)
##       every frame: f.update(delta)       f.dig(finder, looks) when a creature touches it
## The shapes and the dashed silhouette are also made for the table: `silhouette(gene)`, `bone_looks(gene)`.

const BONE := Color("#E9DFCF")
const BONE_DARK := Color("#D6C9B2")
const ACROSS := 1.6                      # metres, the widest side
const SUNK := 0.6                        # how much of its height is under the ground
const GROW := 1.15                       # the dashed line is this much larger than the part
const LIFT := 2.0
const DIG_TIME := 2.6                    # the camera needs the first 0.7 s to get there
const SKIN := 10                         # the "gene" of the old skin of island 0 (the next four follow)
const SKIN_DARK := Color("#A08F76")      # the marking pressed into it
const INK := Color("#7F725E")            # the pupil of the eye fossil

static var _built := {}                  # gene -> {"mesh": ArrayMesh, "loop": Array[Vector2]}

var island := 0
var gene := 0
var pos := Vector2.ZERO
var spot_index := 0                      # 0 the part, 1 the old skin
var dug := false                         # the dig has begun: nothing else may start it
var body: MeshInstance3D
var ring: MeshInstance3D

var _view: IslandView
var _mats: Array[ShaderMaterial] = []
var _ring_mats: Array[StandardMaterial3D] = []
var _rest := Basis()
var _foot := Vector3.ZERO
var _t := -1.0
var _finder: CreatureView
var _head := Vector3.ZERO
var _looks: Looks
var _reduced := false
var _sounds := 0


func setup(p_view: IslandView, p_isl: Island, p_island: int, p_spot := 0) -> void:
	_view = p_view
	island = p_island
	spot_index = p_spot
	gene = Fossils.GENE[clampi(island, 0, 4)] if p_spot == 0 else SKIN + clampi(island, 0, 4)
	pos = p_isl.fossils[p_spot]
	transform = p_view.transform
	var made := make(gene)
	body = MeshInstance3D.new()
	body.name = "Fossil"
	body.mesh = made.mesh
	for s in (made.mesh as ArrayMesh).get_surface_count():
		var m := p_view.make_prop_mat(_tone(s), INK if s == 2 else _dark(), 0.85)
		m.set_shader_parameter("pop", true)
		_mats.append(m)
		body.set_surface_override_material(s, m)
	add_child(body)
	var yaw := Island.stream(p_isl.seed_text, ["fossil", "old skin"][p_spot]).randf() * TAU
	if gene == 0:
		yaw = deg_to_rad(p_view.best_yaw())      # an eye reads as one only when it looks at you
	var y := _top(pos)
	# lie along the slope, not level
	var e := 0.4
	var gx := _top(pos + Vector2(e, 0)) - _top(pos - Vector2(e, 0))
	var gz := _top(pos + Vector2(0, e)) - _top(pos - Vector2(0, e))
	var up := Vector3(-gx, 2.0 * e, -gz).normalized()
	if gene == 0:
		up = Vector3.UP                          # tipped with the slope, its pupil would lie in the clay
	_rest = Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)
	_foot = Vector3(pos.x, y, pos.y)
	body.transform = Transform3D(_rest, _foot)
	ring = MeshInstance3D.new()
	ring.name = "FossilOutline"
	ring.mesh = _drape(IslandView.dashed_loop(made.loop, 0.45), yaw)
	_ring_mats = IslandView.dress_dashes(ring.mesh, true)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	update(0.0)


## The top of what is there: the land, or the bog where it covers the land.
func _top(at: Vector2) -> float:
	return maxf(_view.real_ground(at), Island.BOG_Y) if _view.is_bog(at) else _view.real_ground(at)


## Bend the dashed line over the ground, point by point: on a steep knoll a flat ring would sink into the clay.
func _drape(flat: ArrayMesh, yaw: float) -> ArrayMesh:
	var turn := Basis(Vector3.UP, yaw)
	var y0 := _top(pos)
	var out := ArrayMesh.new()
	for s in flat.get_surface_count():
		var arr := flat.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for k in v.size():
			var p := turn * v[k]
			v[k] = Vector3(p.x, v[k].y + _top(pos + Vector2(p.x, p.z)) - y0, p.z)
		arr[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## The bone colour of a surface: the part, its darker second piece, the pupil.
static func _tone(s: int) -> Color:
	return [BONE, BONE_DARK, INK][mini(s, 2)]


func _dark() -> Color:
	return SKIN_DARK if gene >= SKIN else BONE_DARK


## Where the fossil lies, world space.
func spot() -> Vector3:
	return _foot


## Call every frame. Before the dig only the dashed line needs it (the body rises by its shader).
func update(delta: float) -> void:
	if _view == null:
		return
	if _t >= 0.0:
		_dig_step(delta)
		return
	var k := smoothstep(0.55, 0.95, _view.revealed(pos))
	ring.visible = k > 0.01
	ring.scale = Vector3.ONE * k
	ring.position = Vector3(pos.x, _view.ground(pos) + 0.06, pos.y)


# ---------------------------------------------------------------------------------------------- the dig

## The finder looks at it, it comes up, turns once, takes the colours of the species and shrinks over the finder.
func dig(finder: CreatureView, looks: Looks, less_motion := false) -> void:
	if dug:
		return
	dug = true
	_t = 0.0
	_finder = finder
	_looks = looks
	_reduced = less_motion
	_head = _foot + Vector3(0, 1.0, 0)


func _dig_step(delta: float) -> void:
	_t += delta
	var u := clampf(_t / DIG_TIME, 0.0, 1.0)
	if is_instance_valid(_finder):
		_head = _finder.global_position + Vector3(0, 1.0, 0)
	var up := minf(_t / (DIG_TIME * 0.5), 1.0)
	var lift := 0.0 if _reduced else LIFT * (1.0 - pow(1.0 - up, 3.0))
	var turn := 0.0 if _reduced else TAU * u * u * (3.0 - 2.0 * u)
	var gone := smoothstep(0.7, 1.0, u) if not _reduced else smoothstep(0.1, 1.0, u)
	var over := Vector3(_foot.x, _foot.y + lift, _foot.z).lerp(_head, gone) if not _reduced else _foot
	var spin := Basis(Vector3.UP, turn)
	if gene >= SKIN and not _reduced and get_viewport().get_camera_3d() != null:
		# a flat thing shows nothing from the side: it tips its face towards the player as it comes up
		var to := get_viewport().get_camera_3d().global_position - over
		to.y = 0.0
		if to.length() > 0.1:
			spin = Basis(Vector3.UP.cross(to.normalized()), deg_to_rad(52.0) * smoothstep(0.0, 0.8, up)) * spin
	body.transform = Transform3D(spin * _rest * Basis.from_scale(Vector3.ONE * maxf(1.0 - gone, 0.0001)), over)
	var paint := smoothstep(0.1, 0.6, u)
	for s in _mats.size():
		if s == 2:
			continue
		var from := _tone(s)
		_mats[s].set_shader_parameter("base_c", from.lerp(_looks.second if s == 1 else _looks.base, paint))
		_mats[s].set_shader_parameter("second_c", _dark().lerp(Looks.mark(_looks.base, _looks.second) if gene >= SKIN else _looks.second, paint))
	for m in _ring_mats:
		m.albedo_color.a = (IslandView.LINE_PALE if m == _ring_mats[0] else IslandView.LINE_INK) * (1.0 - u)
	if _sounds == 0 and _t >= 0.9:
		_sounds = 1
		Sfx.play("sfx_pull", 1.0, -8.0)
	if _sounds == 1 and _t >= 2.0:
		_sounds = 2
		Sfx.play("sfx_home", 1.0, -10.0)
	if u >= 1.0:
		queue_free()


# ---------------------------------------------------------------------------------------------- the shapes

## A Looks with the fossil's own shape of this gene, in bone clay (for the part token on the table).
static func bone_looks(g: int) -> Looks:
	var l := Looks.roll("fossil")
	l.shape[g] = Fossils.SHAPE
	l.base = BONE
	l.second = BONE_DARK
	return l


## The dashed line of the part, metres round (0, 0), as it is drawn on the island: about 15 % larger than the part.
static func silhouette(g: int) -> Array[Vector2]:
	if g < SKIN or _built.has(g):
		return make(g).loop
	# the edge alone: the table draws the lines of skins nobody has seen yet, and the pressed-in marks take a while to make
	var flat := PackedVector2Array()
	for s in 132:
		flat.append(_rim(g - SKIN, TAU * s / 132))
	var lo := flat[0]
	var hi := flat[0]
	for q in flat:
		lo = lo.min(q)
		hi = hi.max(q)
	var k := ACROSS / maxf(hi.x - lo.x, hi.y - lo.y)
	for s in flat.size():
		flat[s] = (flat[s] - (lo + hi) * 0.5) * k
	return _loop(flat)


## {"mesh": ArrayMesh in the ground's frame (origin on the ground below the middle, the part 60 % sunk), "loop": the dashed line}.
static func make(g: int) -> Dictionary:
	if not _built.has(g):
		_built[g] = _bake(_pieces(g), true, 0.35) if g >= SKIN else _bake(_pieces(g), g in [0, 2])
	return _built[g]


## The parts of the shape as arrays in the part's own space: [{"arrays": Array, "dark": bool}].
static func _pieces(g: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if g >= SKIN:
		return [{"arrays": _hide(g - SKIN), "dark": false}]
	match g:
		0:
			var ball := SphereMesh.new()
			ball.radius = 0.5
			ball.height = 1.0
			ball.radial_segments = 32
			ball.rings = 16
			out.append({"arrays": ball.get_mesh_arrays(), "dark": false})
			var lid := SphereMesh.new()
			lid.radius = 0.53
			lid.height = 1.06
			lid.is_hemisphere = true
			lid.radial_segments = 32
			lid.rings = 16
			out.append({"arrays": _turned(lid.get_mesh_arrays(), Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-78.0)), Vector3(0, 0.02, 0))), "dark": true})
			var pupil := SphereMesh.new()
			pupil.radius = 0.2
			pupil.height = 0.4
			out.append({"arrays": _turned(pupil.get_mesh_arrays(), Transform3D(Basis(), Vector3(0, 0.80, 0.60) * 0.345)), "dark": true})
		1:
			# the foot and the clay leg above it, as on the part token
			var foot := SpeciesKit.part_mesh("foot_" + Looks.SHAPES["legs"][Fossils.SHAPE]).surface_get_arrays(0)
			out.append({"arrays": _turned(foot, Transform3D(Basis.from_scale(Vector3.ONE * 1.3), Vector3(0, 0.2, 0))), "dark": false})
			var tube := CapsuleMesh.new()
			tube.radius = 0.075
			tube.height = 0.5
			out.append({"arrays": _turned(tube.get_mesh_arrays(), Transform3D(Basis(Vector3.BACK, deg_to_rad(-12.0)), Vector3(0.02, 0.42, 0))), "dark": true})
		2:
			out.append({"arrays": _dome(), "dark": false})
		4:
			out.append({"arrays": SpeciesKit.part_mesh("spike_" + Looks.SHAPES["spikes"][Fossils.SHAPE]).surface_get_arrays(0), "dark": false})
		5:
			out.append({"arrays": SpeciesKit.part_mesh("tip_" + Looks.SHAPES["antennae"][Fossils.SHAPE]).surface_get_arrays(0), "dark": false})
		_:
			out.append({"arrays": SpeciesKit.part_mesh("fin_" + Looks.SHAPES["fins"][Fossils.SHAPE]).surface_get_arrays(0), "dark": false})
	return out


## A low dome with ridges, for the shell (it has no mesh file: the shell is grown from the body).
static func _dome() -> Array:
	const R := 0.8
	const H := 0.7
	const RINGS := 18
	const SEG := 48
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var at := func(i: int, k: int) -> Array:
		var u := float(i) / RINGS
		var a := TAU * (k % SEG) / SEG
		var rib := 0.5 + 0.5 * cos(a * 10.0)
		var y := H * pow(maxf(1.0 - u * u, 0.0), 0.6)
		y *= 1.0 + 0.10 * (rib - 0.5) * sin(minf(u, 1.0) * PI)
		y += 0.03 * sin(u * 30.0) * (1.0 - u)
		return [Vector3(cos(a) * R * u, y, sin(a) * R * u), Color(rib * 0.7 * sin(u * PI), 0.0, 0.0, 1.0)]
	for i in RINGS:
		for k in SEG:
			var q: Array = [at.call(i, k), at.call(i + 1, k), at.call(i + 1, k + 1), at.call(i, k + 1)]
			for t in [0, 1, 2, 0, 2, 3]:
				st.set_color(q[t][1])
				st.add_vertex(q[t][0])
	st.generate_normals()
	return st.commit_to_arrays()


## An old skin: a thin flat piece with a soft uneven edge, the marking pressed in and darker (vertex colour red). `k` is 0..4, the marks are those
## of Looks.pattern 4..8 laid flat (see pattern_at in clay_surface.gdshaderinc).
static func _hide(k: int) -> Array:
	const RINGS := 44
	const SEG := 132
	var v := PackedVector3Array([Vector3(0, 0.13 - 0.022 * _mark(k, Vector2.ZERO), 0)])
	var c := PackedColorArray([Color(_mark(k, Vector2.ZERO), 0.0, 0.0, 1.0)])
	var idx := PackedInt32Array()
	for i in range(1, RINGS + 1):
		var u := float(i) / RINGS
		for s in SEG:
			var p := _rim(k, TAU * s / SEG) * u
			var m := _mark(k, p) * smoothstep(1.0, 0.88, u)
			v.append(Vector3(p.x, 0.13 * sqrt(maxf(1.0 - pow(u, 5.0), 0.0)) + 0.05 * sin(p.x * 2.6) * (1.0 - u) - 0.022 * m, p.y))
			c.append(Color(m, 0.0, 0.0, 1.0))
			var here := 1 + (i - 1) * SEG + s
			var next := 1 + (i - 1) * SEG + (s + 1) % SEG
			if i == 1:
				idx.append_array([0, here, next])
			else:
				idx.append_array([here - SEG, here, next, here - SEG, next, next - SEG])
	var n := PackedVector3Array()
	n.resize(v.size())
	for t in range(0, idx.size(), 3):
		var q := (v[idx[t + 2]] - v[idx[t]]).cross(v[idx[t + 1]] - v[idx[t]])
		for j in 3:
			n[idx[t + j]] += q
	for j in n.size():
		n[j] = n[j].normalized()
	# the underside, flat
	var mid := v.size()
	for s in SEG + 1:
		v.append(Vector3.ZERO if s == SEG else v[1 + (RINGS - 1) * SEG + s])
		n.append(Vector3.DOWN)
		c.append(Color(0.0, 0.0, 0.0, 1.0))
		if s < SEG:
			idx.append_array([mid + SEG, mid + (s + 1) % SEG, mid + s])
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_COLOR] = c
	out[Mesh.ARRAY_INDEX] = idx
	return out


## The edge of old skin k in direction a, seen from above.
static func _rim(k: int, a: float) -> Vector2:
	return Vector2(cos(a) * 1.12, sin(a) * 0.92) * (0.72 + 0.07 * sin(a * 2.0 + k) + 0.05 * sin(a * 3.0 + 1.7 * k) + 0.03 * sin(a * 5.0))


## How much of marking k (0 rings, 1 cracks, 2 dipped, 3 zigzag, 4 swirls) lies at p, 0..1.
static func _mark(k: int, p: Vector2) -> float:
	if k <= 1:
		var near := 9.0
		var next := 9.0
		var w := p * (3.0 if k == 0 else 2.9)
		var c := w.floor()
		for x in range(-1, 2):
			for y in range(-1, 2):
				var q := c + Vector2(x, y)
				var h := Vector2(fposmod(sin(q.dot(Vector2(127.1, 311.7))) * 43758.5453, 1.0), fposmod(sin(q.dot(Vector2(269.5, 183.3))) * 43758.5453, 1.0))
				var d := w.distance_to(q + Vector2(0.2, 0.2) + 0.6 * h)
				if d < near:
					next = near
					near = d
				else:
					next = minf(next, d)
		if k == 0:
			return maxf(1.0 - smoothstep(0.06, 0.13, absf(near - 0.34)), 1.0 - smoothstep(0.09, 0.15, near))
		return 1.0 - smoothstep(0.08, 0.18, next - near)
	if k == 2:
		return smoothstep(-0.12, -0.19, p.x + 0.05 * sin(p.y * 9.0))
	if k == 3:
		return smoothstep(0.0, 0.3, sin(p.x * 12.0 + 3.6 * absf(fposmod(p.y * 1.8, 1.0) - 0.5) * 2.0))
	var q := Vector3(p.x, 0.0, p.y) * 2.4 + 0.75 * Vector3(0.0, sin(p.y * 4.1 + 1.7), sin(p.x * 4.1 + 3.1))
	q += 0.45 * Vector3(sin(q.z * 2.3 + 1.0), sin(q.x * 2.3 + 1.0), sin(q.y * 2.3 + 1.0))
	return smoothstep(0.08, 0.38, sin((q.x + q.y + q.z) * 3.2))


static func _turned(arrays: Array, xf: Transform3D) -> Array:
	var out := arrays.duplicate()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var v2 := PackedVector3Array()
	var n2 := PackedVector3Array()
	for k in v.size():
		v2.append(xf * v[k])
		n2.append(xf.basis * n[k])
	out[Mesh.ARRAY_VERTEX] = v2
	out[Mesh.ARRAY_NORMAL] = n2
	return out


## Lay the pieces on their flattest side (unless `upright`), scale to ACROSS, sink them, and find the outline from above.
static func _bake(pieces: Array[Dictionary], upright: bool, sunk := SUNK) -> Dictionary:
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for p in pieces:
		for v: Vector3 in p.arrays[Mesh.ARRAY_VERTEX]:
			lo = lo.min(v)
			hi = hi.max(v)
	var size := hi - lo
	var lay := Basis()
	if not upright:
		if size.x < size.y and size.x < size.z:
			lay = Basis(Vector3.BACK, PI * 0.5)
		elif size.z < size.y and size.z < size.x:
			lay = Basis(Vector3.RIGHT, -PI * 0.5)
	lo = Vector3(INF, INF, INF)
	hi = -lo
	for p in pieces:
		for v: Vector3 in p.arrays[Mesh.ARRAY_VERTEX]:
			lo = lo.min(lay * v)
			hi = hi.max(lay * v)
	var s := ACROSS / maxf(maxf(hi.x - lo.x, hi.z - lo.z), 0.01)
	var h := (hi.y - lo.y) * s
	var shift := Vector3(-(lo.x + hi.x) * 0.5 * s, -(lo.y * s + sunk * h), -(lo.z + hi.z) * 0.5 * s)
	var xf := Transform3D(lay.scaled(Vector3.ONE * s), shift)
	var mesh := ArrayMesh.new()
	var flat := PackedVector2Array()
	for p in pieces:
		var a := _turned(p.arrays, xf)
		for n in (a[Mesh.ARRAY_NORMAL] as PackedVector3Array).size():
			(a[Mesh.ARRAY_NORMAL] as PackedVector3Array)[n] = (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)[n].normalized()
		for v: Vector3 in a[Mesh.ARRAY_VERTEX]:
			flat.append(Vector2(v.x, v.z))
		if a[Mesh.ARRAY_COLOR] == null:
			var cols := PackedColorArray()
			cols.resize((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
			cols.fill(Color(1.0 if p.dark else 0.0, 0.0, 0.0, 1.0))
			a[Mesh.ARRAY_COLOR] = cols
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return {"mesh": mesh, "loop": _loop(flat)}


## The hull of the points from above, rounded off and made larger, as evenly spaced points on a closed line (5 cm apart).
static func _loop(flat: PackedVector2Array) -> Array[Vector2]:
	var hull := Geometry2D.convex_hull(flat)
	if hull.size() > 1 and hull[0] == hull[hull.size() - 1]:
		hull.remove_at(hull.size() - 1)
	var mid := Vector2.ZERO
	for p in hull:
		mid += p
	mid /= maxf(hull.size(), 1.0)
	var pts := PackedVector2Array()
	for p in hull:
		pts.append(mid + (p - mid) * GROW)
	for _pass in 3:                      # corner cutting: a hull of many vertices becomes one soft line
		var cut := PackedVector2Array()
		for k in pts.size():
			var a := pts[k]
			var b := pts[(k + 1) % pts.size()]
			cut.append(a.lerp(b, 0.25))
			cut.append(a.lerp(b, 0.75))
		pts = cut
	var total := 0.0
	for k in pts.size():
		total += pts[k].distance_to(pts[(k + 1) % pts.size()])
	var count := maxi(int(total / 0.05), 16)
	var out: Array[Vector2] = []
	var seg := 0
	var along := 0.0
	for i in count:
		var want := total * i / count
		while seg < pts.size() - 1 and along + pts[seg].distance_to(pts[(seg + 1) % pts.size()]) < want:
			along += pts[seg].distance_to(pts[(seg + 1) % pts.size()])
			seg += 1
		var a := pts[seg]
		var b := pts[(seg + 1) % pts.size()]
		out.append(a.lerp(b, clampf((want - along) / maxf(a.distance_to(b), 0.0001), 0.0, 1.0)))
	return out
