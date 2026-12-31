class_name GoalView
extends Node3D
## Where the herd is going: a big woven nest of clay rolls, and in it the missing part as an egg, the part drawn on it as a
## dashed line. Origin on the ground in the middle of the nest, +Z is the side the camera sees.
##
## Use:  var g := GoalView.make(gene, looks); parent.add_child(g); g.position = the ground point; g.rotation.y = camera yaw
##       every frame: g.update(delta, less_motion)        on the win: g.hatch(u), u from 0 to 1
## Both are a function of `u` and a clock, so any u can be set at any time.

const ROUND := 1.9                        # the animals gather outside this radius
const PEBBLE := -2                        # a loose island: nothing but a pebble in the egg
const OF_FAMILY := 100                    # + a family of Kin: the leader version's parts, as the pictures on the table show them
const EMPTY := -1                         # the empty nest: your species is the missing piece

const FLOOR := 0.13                       # where the egg stands
const EGG_H := 1.7
const EGG_R := 0.64
const SHELL_THICK := 0.055
const CRACK_AT := 0.56                    # of the egg's height
const TEETH := 12                         # points of the crack line round the egg
const SEG := 96
const TILT := Vector2(-0.13, 0.085)       # the egg leans back to the camera and a little to one side
const ROCK_EVERY := 3.6                   # seconds between the knocks from inside
const ROCK_TIME := 0.85
const CRUMBS := 16
const DRAW_Y := 0.88                      # middle of the drawing on the egg
const DRAW_HALF := 0.43
const PERIOD := 0.155                     # one dash and its gap, metres
const INK_HALF := 0.027
const PALE_HALF := 0.056
const RISE_FROM := 0.75
const RISE_TO := 2.45
const PART_ACROSS := 1.15                 # the widest side of the part that comes out
const SHADERS := "res://src/island/shaders/"

static var _meshes := {}                  # name -> Mesh, all made from constants: the same on every island

var gene := PEBBLE
var looks: Looks
var watched := Vector3.INF                # who looks at it: the part that comes out turns its face there

var _u := 0.0
var _clock := 0.0
var _calm := false
var _egg: Node3D                          # rocks about its foot
var _upper: MeshInstance3D
var _line: MeshInstance3D                 # "GoalOutline"
var _line_mats: Array[StandardMaterial3D] = []
var _egg_mat: ShaderMaterial
var _rise: Node3D                         # the part that comes out
var _rise_mats: Array[Material] = []
var _halo: MeshInstance3D
var _halo_mat: ShaderMaterial
var _ring_mat: ShaderMaterial
var _crumbs: MultiMeshInstance3D
var _pivot := Vector3.ZERO                # middle of the upper half
var _land := Quaternion.IDENTITY          # how the upper half lies when it has hopped off
var _land_at := Vector3.ZERO


## gene: 0..5 the part in the egg; -1 the empty nest; -2 a loose island: a pebble in the egg; OF_FAMILY + a family of Kin.
## `p_looks`: whose clay the part is.
static func make(p_gene: int, p_looks: Looks) -> GoalView:
	var g := GoalView.new()
	g.name = "Goal"
	g.gene = p_gene if p_gene >= OF_FAMILY else clampi(p_gene, PEBBLE, 5)
	g.looks = p_looks if p_looks else golden_looks()
	g._build()
	return g


## A plain golden species, for a nest nobody gave a Looks.
static func golden_looks() -> Looks:
	var l := Looks.roll("goal")
	l.base = Color("#F2B441")
	l.second = Color("#F7D98C")
	return l


## The dashes are flat ink and do not bend with the land: put them away while it curls into a ball.
## Call it after update(), every frame: the pose brings the line back by itself.
func show_line(on: bool) -> void:
	if _line: _line.visible = on


func update(dt: float, less_motion: bool) -> void:
	_calm = less_motion
	_clock += dt
	_pose()


## 0..1, the win: it shakes, cracks, the top hops off, the part rises out, turns slowly and glows warm. 0 puts it all back.
func hatch(u: float) -> void:
	_u = clampf(u, 0.0, 1.0)
	_pose()


# ------------------------------------------------------------------ building

func _build() -> void:
	var nest := _mi("NestRolls", _cached("nest", _nest_mesh), _clay("nest"))
	add_child(nest)
	var ring := _mi("NestLight", _cached("nest_ring", func() -> Mesh: return ring_mesh(1.5, 2.75)), null)
	_ring_mat = warm_light(Color(1.0, 0.87, 0.48), 0.75, 0.12)
	ring.material_override = _ring_mat
	ring.position.y = 0.02
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

	_egg = Node3D.new()
	_egg.name = "Egg"
	_egg.position = Vector3(0, FLOOR, 0)
	add_child(_egg)
	_line = _mi("GoalOutline", null, null)
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_egg.add_child(_line)

	if gene == EMPTY:
		# no egg: only its dashed line stands in the nest
		_line.mesh = _cached("line_empty", _empty_line)
		_line_mats = IslandView.dress_dashes(_line.mesh, true)
		_line.scale = Vector3(0.96, 1.16, 1.0)      # seen from above it must still be taller than it is wide
		_pose()
		return

	_egg_mat = egg_material(Color("#E3A238"), Color("#C9752F"))
	var lower := _mi("Lower", egg_half(false), _egg_mat)
	_egg.add_child(lower)
	_upper = _mi("Upper", egg_half(true), _egg_mat)
	_egg.add_child(_upper)
	_line.mesh = _cached("line%d" % gene, _drawing_mesh.bind(gene))
	_line_mats = IslandView.dress_dashes(_line.mesh, true)

	_pivot = Vector3(0, EGG_H * (CRACK_AT + 1.0) * 0.5, 0)
	_land = Quaternion(Vector3.UP, -0.5) * Quaternion(Vector3.BACK, -2.05)
	_land_at = Vector3(1.02, 0.50, -0.20)

	_rise = Node3D.new()
	_rise.name = "Part"
	add_child(_rise)
	_fill_rise()
	_halo = _mi("Halo", _cached("halo", func() -> Mesh:
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		return q), null)
	_halo_mat = warm_light(Color(1.0, 0.70, 0.12), 0.0, -0.9)
	_halo_mat.set_shader_parameter("disc", true)
	_halo.material_override = _halo_mat
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _cached("crumb", _crumb_mesh)
	mm.instance_count = CRUMBS
	_crumbs = MultiMeshInstance3D.new()
	_crumbs.name = "Crumbs"
	_crumbs.multimesh = mm
	_crumbs.material_override = _clay("crumb")
	_crumbs.custom_aabb = AABB(Vector3(-3, 0, -3), Vector3(6, 5, 6))
	add_child(_crumbs)
	_pose()


## The part in the egg, as PartToken makes it, scaled up and centred; or the pebble.
func _fill_rise() -> void:
	if gene == PEBBLE:
		var m := _clay("pebble")
		var stone := _mi("Pebble", _cached("pebble", _pebble_mesh), m)
		_rise.add_child(stone)
		_rise_mats.append(m)
		return
	if gene >= OF_FAMILY:
		var fig := ShaperIcons.figure(gene - OF_FAMILY, FleshBody.vivid(looks.base), FleshBody.vivid(looks.second), _rise_mats)
		fig.scale = Vector3.ONE * PART_ACROSS / 1.8
		_rise.add_child(fig)
		return
	var whole := Node3D.new()
	whole.name = "Whole"
	_rise.add_child(whole)
	var box := AABB()
	if gene == CreatureView.SHELL:
		# the token's shell is a bare half ball, which reads as another egg: a ridged one with a lip, like the drawing
		var mat := PartToken.material(looks.base, looks.second)
		mat.shader = Look.shader("clay_part")
		var shell := _mi("Shell", _cached("shell", _shell_mesh), mat)
		whole.add_child(shell)
		_rise_mats.append(mat)
		box = shell.mesh.get_aabb()
	else:
		box = _merge_parts(whole)
	var s := PART_ACROSS / maxf(box.get_longest_axis_size(), 0.05)
	whole.scale = Vector3.ONE * s
	whole.position = -box.get_center() * s
	for c in whole.get_children():
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for m in _rise_mats:
		if m is StandardMaterial3D and (m as StandardMaterial3D).albedo_color.v > 0.5:      # not the pupils
			(m as StandardMaterial3D).emission_enabled = true
			(m as StandardMaterial3D).emission = Color(1.0, 0.72, 0.3)
			(m as StandardMaterial3D).emission_energy_multiplier = 0.0


## The part as PartToken makes it; eyes, legs and feelers come as a pair, as they are drawn. One mesh for each material.
func _merge_parts(into: Node3D) -> AABB:
	var places: Array[Transform3D] = [Transform3D.IDENTITY]
	match gene:
		CreatureView.EYES:        # both looking out of the nest (a token looks towards -Z)
			places = [Transform3D(Basis(Vector3.UP, PI), Vector3(-0.17, 0, 0)), Transform3D(Basis(Vector3.UP, PI), Vector3(0.17, 0, 0))]
		CreatureView.LEGS:        # toes outwards
			places = [Transform3D(Basis(Vector3.UP, PI * 0.62), Vector3(-0.24, 0, 0)), Transform3D(Basis(Vector3.UP, -PI * 0.62), Vector3(0.24, 0, 0))]
		CreatureView.ANTENNAE:
			places = [Transform3D(Basis(Vector3.BACK, 0.42), Vector3(-0.07, 0, 0)), Transform3D(Basis(Vector3.BACK, -0.42), Vector3(0.07, 0, 0))]
	var tokens: Array[Node3D] = []
	var lots := {}                              # material -> [vertices, normals, colours, indices]
	for place in places:
		var token := PartToken.make(gene, looks)
		tokens.append(token)
		for c in token.get_children():
			var mi := c as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var mat := mi.material_override
			if not lots.has(mat):
				lots[mat] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
			var xf := place * mi.transform
			var turn := xf.basis.inverse().transposed()
			for k in mi.mesh.get_surface_count():
				var a: Array = mi.mesh.surface_get_arrays(k) if not mi.mesh is PrimitiveMesh else (mi.mesh as PrimitiveMesh).get_mesh_arrays()
				var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var lot: Array = lots[mat]
				var base: int = lot[0].size()
				for q in verts.size():
					lot[0].append(xf * verts[q])
					lot[1].append((turn * (a[Mesh.ARRAY_NORMAL][q] as Vector3)).normalized())
					# clay_part reads the vertex colour: a plain sphere or capsule has none, which must be black, not white
					lot[2].append(Color(0, 0, 0, 1) if a[Mesh.ARRAY_COLOR] == null else a[Mesh.ARRAY_COLOR][q])
				if a[Mesh.ARRAY_INDEX] == null:
					for q in verts.size():
						lot[3].append(base + q)
				else:
					for q: int in a[Mesh.ARRAY_INDEX]:
						lot[3].append(base + q)
	var box := AABB()
	var first := true
	for mat: Material in lots:
		var lot: Array = lots[mat]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = lot[0]
		arrays[Mesh.ARRAY_NORMAL] = lot[1]
		arrays[Mesh.ARRAY_COLOR] = lot[2]
		arrays[Mesh.ARRAY_INDEX] = lot[3]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		into.add_child(_mi("Piece%d" % into.get_child_count(), mesh, mat))
		_rise_mats.append(mat)
		box = mesh.get_aabb() if first else box.merge(mesh.get_aabb())
		first = false
	for token in tokens:
		token.free()
	return box


# ------------------------------------------------------------------ posing

func _pose() -> void:
	var u := _u
	var rock := 0.0
	if u <= 0.0 and not _calm:
		var ph := fposmod(_clock, ROCK_EVERY)
		if ph < ROCK_TIME:
			rock = sin(ph * 19.0) * sin(PI * ph / ROCK_TIME)
	var shake := smoothstep(0.0, 0.26, u) * (1.0 - smoothstep(0.36, 0.46, u)) * (0.15 if _calm else 1.0)
	_egg.basis = Basis(Vector3.BACK, TILT.y + rock * 0.085 + sin(u * 170.0) * 0.11 * shake) \
			* Basis(Vector3.RIGHT, TILT.x + rock * 0.02 + sin(u * 131.0 + 1.0) * 0.06 * shake)
	_egg.position = Vector3(0, FLOOR + absf(sin(u * 95.0)) * 0.05 * shake, 0)

	if gene == EMPTY:
		var here := 1.0 - smoothstep(0.55, 1.0, u)
		_fade_line(here)
		_ring_mat.set_shader_parameter("strength", _ring_strength() + 0.25 * smoothstep(0.0, 0.6, u))
		return

	_fade_line(1.0 - smoothstep(0.12, 0.32, u))
	_egg_mat.set_shader_parameter("crack", smoothstep(0.07, 0.33, u))
	_egg_mat.set_shader_parameter("glow", smoothstep(0.12, 0.36, u) * (1.0 - 0.6 * smoothstep(0.6, 0.95, u)))
	_egg_mat.set_shader_parameter("line_ink", 1.0 - 0.8 * smoothstep(0.42, 0.66, u))

	# the top: the crack gapes, then it hops off and lies beside the rest, open side up
	var gape := smoothstep(0.29, 0.38, u)
	var k := clampf((u - 0.38) / 0.24, 0.0, 1.0)
	var settle := sin(PI * clampf((u - 0.62) / 0.09, 0.0, 1.0))
	var at := (_pivot + Vector3(0, gape * 0.09, 0)).lerp(_land_at, k)
	at.y += sin(PI * k) * (0.35 if _calm else 1.25) + settle * (0.0 if _calm else 0.09)
	var turn := Basis(Quaternion.IDENTITY.slerp(_land, smoothstep(0.0, 1.0, k))) * Basis(Vector3.BACK, -0.10 * gape * (1.0 - k))
	_upper.transform = Transform3D(turn, at - turn * _pivot)

	# what was in it
	var r := clampf((u - 0.43) / 0.42, 0.0, 1.0)
	var e := r * r * (3.0 - 2.0 * r)
	var done := smoothstep(0.85, 1.0, u)
	_rise.visible = u > 0.38
	var bob := sin(_clock * 1.9) * 0.07 * done * (0.0 if _calm else 1.0)
	var where := Vector3(0, lerpf(RISE_FROM, RISE_TO, e) + bob, 0)
	var size := 0.42 + 0.58 * e + (0.0 if _calm else 0.16 * sin(PI * r))
	# pairs (eyes, legs, feelers) sway and go on looking at you; the others turn right round
	var turning := sin(_clock * 0.8) * (0.35 if gene == 0 else 0.6) if gene in [0, 1, 5] or gene >= OF_FAMILY else _clock * 0.55
	var yaw := 0.0 if _calm else (e - 1.0) * TAU * 0.75 + turning * done
	var facing := 0.0
	if watched.is_finite() and is_inside_tree():
		var way := global_transform.affine_inverse() * watched
		facing = atan2(way.x, way.z)
	_rise.transform = Transform3D(Basis(Vector3.UP, facing) * Basis(Vector3.RIGHT, 0.22) * Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * size), where)
	for m in _rise_mats:
		if m is StandardMaterial3D:
			(m as StandardMaterial3D).emission_energy_multiplier = 0.18 * e
		elif gene == PEBBLE:
			(m as ShaderMaterial).set_shader_parameter("warm", 0.06 + 0.22 * e)
		elif gene >= OF_FAMILY:
			(m as ShaderMaterial).set_shader_parameter("emit", 0.10 * e)
		else:
			(m as ShaderMaterial).set_shader_parameter("glow", Color(1.0, 0.66, 0.18, 0.22 * e))
	_halo.visible = r > 0.0
	_halo.position = where
	_halo.scale = Vector3.ONE * (0.6 + 2.8 * e)
	_halo_mat.set_shader_parameter("strength", e * (0.95 if _calm else 0.95 + 0.1 * sin(_clock * 2.3)))
	_ring_mat.set_shader_parameter("strength", _ring_strength() + 0.25 * e)
	_pose_crumbs(u)


func _ring_strength() -> float:
	return 0.70 if _calm else 0.70 + 0.14 * sin(_clock * 1.7)


func _fade_line(a: float) -> void:
	_line.visible = a > 0.01
	_line_mats[0].albedo_color.a = 0.55 * a
	_line_mats[1].albedo_color.a = a


## Bits of shell that fly when the top comes off, and stay lying in the nest.
func _pose_crumbs(u: float) -> void:
	_crumbs.visible = u > 0.33
	if not _crumbs.visible:
		return
	var t := clampf((u - 0.33) / 0.30, 0.0, 1.0)
	var mm := _crumbs.multimesh
	var y0 := FLOOR + EGG_H * CRACK_AT
	for i in CRUMBS:
		var a := i * 2.39996                  # spread evenly round
		var far := 0.55 + 0.55 * fposmod(i * 0.618, 1.0)
		var up := 0.5 + 0.8 * fposmod(i * 0.381, 1.0)
		var rad := 0.55 + far * t * (0.3 if _calm else 1.0)
		var y := lerpf(y0, 0.17, t * t) + up * sin(PI * t) * (0.2 if _calm else 1.0)
		var s := 0.6 + 0.8 * fposmod(i * 0.753, 1.0)
		var spin := Basis(Vector3.RIGHT, t * 7.0 + i) * Basis(Vector3.UP, i * 1.7)
		mm.set_instance_transform(i, Transform3D(spin * Basis.from_scale(Vector3.ONE * s), Vector3(sin(a) * rad, y, cos(a) * rad)))


# ------------------------------------------------------------------ materials

static func _mi(node_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	m.mesh = mesh
	m.material_override = mat
	return m


## The meshes every nest shares. The game makes them on a worker while the title is up.
static func bake() -> void:
	_cached("nest", _nest_mesh)
	egg_half(true)
	egg_half(false)
	_cached("shell", _shell_mesh)
	_cached("crumb", _crumb_mesh)


static func _cached(key: String, maker: Callable) -> Mesh:
	if not _meshes.has(key):
		_meshes[key] = maker.call()
	return _meshes[key]


static func _clay(kind: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Look.shader("nest")
	m.set_shader_parameter("tex_clay", load("res://assets/textures/tex_clay.png"))
	m.set_shader_parameter("warm", {"nest": 0.07, "crumb": 0.16}.get(kind, 0.03))
	return m


static func egg_material(speck_a: Color, speck_b: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Look.shader("egg")
	m.set_shader_parameter("tex_clay", load("res://assets/textures/tex_clay.png"))
	m.set_shader_parameter("speck_a", speck_a)
	m.set_shader_parameter("speck_b", speck_b)
	return m


static func warm_light(colour: Color, strength: float, pull: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADERS + "warm_light.gdshader")
	m.set_shader_parameter("colour", colour)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("pull", pull)
	return m


## A flat ring in the xz plane; UV.x runs from the inner edge to the outer one.
static func ring_mesh(inner: float, outer: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var steps := 72
	for k in steps + 1:
		var a := TAU * k / steps
		for q in 4:
			var f := q / 3.0
			var rad := lerpf(inner, outer, f)
			v.append(Vector3(sin(a) * rad, 0, cos(a) * rad))
			uv.append(Vector2(f, float(k) / steps))
	for k in steps:
		for q in 3:
			var p := k * 4 + q
			idx.append_array([p, p + 4, p + 5, p, p + 5, p + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# ------------------------------------------------------------------ meshes

## Collects grids of points into one surface.
class Clay:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var i := PackedInt32Array()

	## rows x cols points, row after row. Columns go round, rows go on so that (next column) x (next row) points out.
	## `wrap`: the last column joins the first. Normals come from the neighbours unless they are given.
	func grid(pts: PackedVector3Array, cols_c: PackedColorArray, rows: int, cols: int, wrap: bool, nrm := PackedVector3Array(), uvs := PackedVector2Array()) -> void:
		var base := v.size()
		v.append_array(pts)
		c.append_array(cols_c)
		if uvs.is_empty():
			uv.resize(v.size())
		else:
			uv.append_array(uvs)
		if not nrm.is_empty():
			n.append_array(nrm)
		else:
			for r in rows:
				var mid := Vector3.ZERO
				for k in cols:
					mid += pts[r * cols + k]
				mid /= cols
				for k in cols:
					var k0 := (k + cols - 1) % cols if wrap else maxi(k - 1, 0)
					var k1 := (k + 1) % cols if wrap else mini(k + 1, cols - 1)
					var round_way := pts[r * cols + k1] - pts[r * cols + k0]
					var on := pts[mini(r + 1, rows - 1) * cols + k] - pts[maxi(r - 1, 0) * cols + k]
					var q := round_way.cross(on)
					if q.length_squared() < 1e-10:
						# a closed end: away from the ring beside it
						var near := 1 if r == 0 else rows - 2
						var other := Vector3.ZERO
						for j in cols:
							other += pts[near * cols + j]
						q = mid - other / cols
					n.append(q.normalized())
		var across := cols if wrap else cols - 1
		for r in rows - 1:
			for k in across:
				var a := base + r * cols + k
				var b := base + (r + 1) * cols + k
				var d := base + r * cols + (k + 1) % cols
				var e := base + (r + 1) * cols + (k + 1) % cols
				i.append_array([a, b, e, a, e, d])

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = i
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out


## A roll of clay along `path`, `thick` in radius, ends rounded off, pressed flat where a thumb was (`presses`: places along it).
## `tone` is its colour; the side that looks into the nest and whatever lies low is darker.
static func _roll(clay: Clay, path: PackedVector3Array, thick: float, tone: Color, presses: PackedFloat32Array, pale: float, phase: float) -> void:
	var rows := path.size()
	var cols := 10
	var pts := PackedVector3Array()
	var col := PackedColorArray()
	var along := PackedFloat32Array()
	along.resize(rows)
	for s in range(1, rows):
		along[s] = along[s - 1] + path[s].distance_to(path[s - 1])
	var total := along[rows - 1]
	for s in rows:
		var t := along[s] / total
		var tg := (path[mini(s + 1, rows - 1)] - path[maxi(s - 1, 0)]).normalized()
		var up := (Vector3.UP - tg * tg.y).normalized()
		var side := tg.cross(up)
		var end := minf(minf(along[s], total - along[s]) / (thick * 1.3), 1.0)
		var rad := thick * sqrt(maxf(end * (2.0 - end), 0.0)) * (0.72 + 0.28 * sin(PI * t)) * (1.0 + 0.07 * sin(along[s] * 7.0 + phase))
		for k in cols:
			var a := TAU * k / cols
			var dir := up * cos(a) + side * sin(a)
			var out := Vector3(path[s].x, 0, path[s].z).normalized()
			var twist := sin(a * 2.0 + along[s] * 12.0 + phase)         # two strands twisted into one roll
			var rr := rad * (1.0 + 0.13 * twist)
			var thumb := 0.0
			for press in presses:
				var d := (t - press) * total / 0.13
				var w := exp(-d * d) * maxf(dir.dot((out + Vector3.UP).normalized()), 0.0)
				thumb = maxf(thumb, w)
			rr *= 1.0 - 0.42 * thumb
			var p := path[s] + dir * rr
			p.y = maxf(p.y, 0.01)
			pts.append(p)
			# shade: what faces down or into the middle, and what is near the ground
			var core := Vector3(path[s].x, 0, path[s].z).normalized() * 1.34 + Vector3(0, 0.3, 0)
			var into := clampf(dir.dot((core - path[s]).normalized()), 0.0, 1.0)
			var shade := 0.34 * into + 0.30 * (1.0 - smoothstep(0.03, 0.34, p.y)) + 0.10 * thumb + 0.24 * maxf(-twist, 0.0)
			var cc := tone.lerp(Color("#FFEDBB"), pale * smoothstep(0.42, 0.72, p.y) * maxf(twist, 0.2))
			cc = cc.lerp(Color("#7A3A1E"), clampf(shade, 0.0, 0.66))
			col.append(cc.srgb_to_linear())
	clay.grid(pts, col, rows, cols, true)


## The nest: a thick core ring, rolls wound round it that cross one another, a few ends that stick out, and a soft floor.
static func _nest_mesh() -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = 2031
	var clay := Clay.new()
	var tones := [Color("#F6BE3E"), Color("#E8962C"), Color("#D2702C"), Color("#FAD776"), Color("#EEAC38")]
	# the core: one closed coil that the others wind round
	var core := PackedVector3Array()
	var cc := PackedColorArray()
	var rows := 64
	var cols := 10
	for s in rows:
		var a := TAU * s / (rows - 1)
		for k in cols:
			var b := TAU * k / cols
			var mid := Vector3(sin(a) * 1.34, 0.24, cos(a) * 1.34)
			var out := Vector3(sin(a), 0, cos(a))
			var p := mid + (Vector3.UP * cos(b) - out * sin(b)) * 0.23
			core.append(p)
			var shade := 0.25 * clampf(sin(b), 0.0, 1.0) + 0.3 * (1.0 - smoothstep(0.03, 0.3, p.y))
			cc.append(Color("#C0702E").lerp(Color("#642F1A"), shade).srgb_to_linear())
	clay.grid(core, cc, rows, cols, true)
	# the woven rolls
	var rolls := 28
	for j in rolls:
		var a0 := TAU * j / rolls + r.randf_range(-0.12, 0.12)
		var span := r.randf_range(1.8, 2.9)
		var phi0 := r.randf_range(-0.4, 1.9) if j % 3 != 0 else r.randf_range(0.0, TAU)
		var twist := r.randf_range(0.9, 1.7) * (1.0 if j % 2 == 0 else -1.0)
		var thick := r.randf_range(0.09, 0.135)
		var path := PackedVector3Array()
		var n := 44
		for s in n:
			var a := a0 + span * s / (n - 1)
			var phi := phi0 + twist * (a - a0)
			var rad := 1.36 + 0.23 * cos(phi) + 0.03 * sin(a * 5.0 + j)
			var y := 0.34 + 0.25 * sin(phi) + 0.025 * sin(a * 7.0 + 2.0 * j)
			path.append(Vector3(sin(a) * rad, maxf(y, 0.11), cos(a) * rad))
		var presses := PackedFloat32Array([r.randf_range(0.18, 0.45), r.randf_range(0.58, 0.85)])
		_roll(clay, path, thick, tones[j % tones.size()], presses, 0.5, r.randf() * TAU)
	# twig ends poking out of the weave
	for j in 11:
		var a := TAU * (j + r.randf_range(-0.3, 0.3)) / 11.0
		var y0 := r.randf_range(0.28, 0.52)
		var from := Vector3(sin(a) * 1.42, y0, cos(a) * 1.42)
		var lean := r.randf_range(0.35, 0.8) * (1.0 if j % 2 == 0 else -1.0)
		var to := Vector3(sin(a + lean * 0.35) * 1.80, y0 + r.randf_range(-0.05, 0.24), cos(a + lean * 0.35) * 1.80)
		var path := PackedVector3Array()
		for s in 8:
			var f := s / 7.0
			path.append(from.lerp(to, f) + Vector3(0, 0.09 * sin(PI * f), 0))
		_roll(clay, path, r.randf_range(0.055, 0.075), tones[(j + 2) % tones.size()], PackedFloat32Array(), 0.3, r.randf() * TAU)
	# the bed: warm and darker than the egg, so the egg stands out; rows go from the rim to the middle
	var bed := PackedVector3Array()
	var bc := PackedColorArray()
	rows = 12
	cols = 48
	for s in rows:
		var f := 1.0 - float(s) / (rows - 1)
		for k in cols:
			var a := TAU * k / cols
			var rad := 1.3 * f
			var y := 0.11 + 0.07 * pow(f, 4.0) + 0.018 * sin(rad * 17.0) * f + 0.012 * sin(a * 7.0 + rad * 6.0) * f
			bed.append(Vector3(sin(a) * rad, y, cos(a) * rad))
			var tone := Color("#AE6332").lerp(Color("#824322"), smoothstep(0.55, 1.0, f) * 0.8)
			tone = tone.lerp(Color("#CE8A3E"), 0.45 * (0.5 + 0.5 * sin(rad * 17.0)) * (1.0 - f * 0.5))
			# the egg's own soft shade
			tone = tone.lerp(Color("#6E3823"), 0.45 * (1.0 - smoothstep(0.25, 0.75, rad)))
			bc.append(tone.srgb_to_linear())
	clay.grid(bed, bc, rows, cols, true)
	return clay.mesh()


## Radius of the egg at u (0 the blunt end below, PI the tip).
static func _egg_radius(u: float) -> float:
	return EGG_R * sin(u) * (1.0 + 0.13 * cos(u))


static func _egg_u(y: float) -> float:
	return acos(clampf(1.0 - 2.0 * y / EGG_H, -1.0, 1.0))


static func _egg_point(u: float, a: float) -> Vector3:
	var r := _egg_radius(u)
	return Vector3(sin(a) * r, EGG_H * 0.5 * (1.0 - cos(u)), cos(a) * r)


static func _egg_normal(u: float, a: float) -> Vector3:
	var dr := EGG_R * (cos(u) * (1.0 + 0.13 * cos(u)) - 0.13 * sin(u) * sin(u))
	var dy := EGG_H * 0.5 * sin(u)
	return Vector3(sin(a) * dy, -dr, cos(a) * dy).normalized()


## Height of the crack in column k of SEG: a jagged line, the same every time.
static func _crack(k: int) -> float:
	var step := float(SEG) / TEETH
	var j := int((k % SEG) / step)
	var f := fposmod(k % SEG, step) / step
	return lerpf(_tooth(j), _tooth((j + 1) % TEETH), f)


static func _tooth(j: int) -> float:
	var jitter := fposmod(sin(j * 91.7 + 3.1) * 437.58, 1.0) - 0.5
	return EGG_H * CRACK_AT + (0.085 if j % 2 == 0 else -0.085) + jitter * 0.07


## One half of the egg, shell thick: outside, inside and the broken edge, in the whole egg's coordinates.
static func egg_half(top: bool) -> Mesh:
	return _cached("egg_top" if top else "egg_bottom", _egg_half_mesh.bind(top))


static func _egg_half_mesh(top: bool) -> ArrayMesh:
	var clay := Clay.new()
	var rows := 22
	var cols := SEG + 1
	for inside in 2:
		var pts := PackedVector3Array()
		var col := PackedColorArray()
		var nrm := PackedVector3Array()
		var uvs := PackedVector2Array()
		for s in rows:
			var f := float(s) / (rows - 1)
			# the inside is the same grid with the columns the other way round, which turns its face inwards
			for c in cols:
				var k: int = c if inside == 0 else SEG - c
				var a := -PI + TAU * k / SEG
				var yc := _crack(k)
				var uc := _egg_u(yc)
				var u := lerpf(uc, PI, f) if top else uc * f
				var p := _egg_point(u, a)
				var nm := _egg_normal(u, a)
				uvs.append(Vector2(float(k) / SEG, p.y - yc))
				if inside == 1:
					p -= nm * SHELL_THICK
					nm = -nm
				pts.append(p)
				nrm.append(nm)
				col.append(Color(float(inside), 0, 0, 1))
		clay.grid(pts, col, rows, cols, false, nrm, uvs)
	var edge := PackedVector3Array()
	var ec := PackedColorArray()
	var en := PackedVector3Array()
	var euv := PackedVector2Array()
	for s in 2:
		var deep := s == (0 if top else 1)
		for c in cols:
			var a := -PI + TAU * c / SEG
			var u := _egg_u(_crack(c))
			var p := _egg_point(u, a)
			if deep:
				p -= _egg_normal(u, a) * SHELL_THICK
			edge.append(p)
			en.append(Vector3.DOWN if top else Vector3.UP)
			ec.append(Color(0.5, 0, 0, 1))
			euv.append(Vector2(float(c) / SEG, 1.0))       # away from the crack line, which is drawn outside only
	clay.grid(edge, ec, 2, cols, false, en, euv)
	return clay.mesh()


## A sliver of shell.
static func _crumb_mesh() -> ArrayMesh:
	var clay := Clay.new()
	var rows := 5
	var cols := 5
	var pts := PackedVector3Array()
	var col := PackedColorArray()
	for s in rows:
		var f := PI * s / (rows - 1)
		for k in cols:
			var a := TAU * k / cols
			var w := 1.0 + 0.35 * sin(a * 2.0 + f * 3.0)
			pts.append(Vector3(sin(a) * sin(f) * 0.085 * w, -cos(f) * 0.028, cos(a) * sin(f) * 0.065 * w))
			col.append(Color("#FCE9BE").srgb_to_linear())
	clay.grid(pts, col, rows, cols, true)
	return clay.mesh()


## A shell for clay_part: a domed back with eight ridges and a growth line, a rolled lip and a flat underside.
static func _shell_mesh() -> ArrayMesh:
	var clay := Clay.new()
	var profile := PackedVector2Array([Vector2(0.001, 0.0), Vector2(0.24, 0.0), Vector2(0.37, 0.004), Vector2(0.425, 0.035),
			Vector2(0.41, 0.082), Vector2(0.365, 0.090)])
	var lip := profile.size()
	for k in 15:
		var t := PI * 0.5 * k / 14.0
		profile.append(Vector2(maxf(0.365 * cos(t), 0.001), 0.09 + 0.31 * sin(t)))
	var rows := profile.size()
	var cols := 64
	var pts := PackedVector3Array()
	var col := PackedColorArray()
	for s in rows:
		for k in cols:
			var a := TAU * k / cols
			var groove := 0.0
			var ring := 0.0
			if s >= lip:
				var t := float(s - lip) / 14.0
				groove = pow(1.0 - absf(sin(a * 4.0)), 3.0) * (1.0 - smoothstep(0.82, 1.0, t))
				ring = exp(-pow((t - 0.40) / 0.06, 2.0))
			var w := 1.0 - 0.11 * groove - 0.07 * ring
			var p := profile[s]
			pts.append(Vector3(sin(a) * p.x * w, p.y * (1.0 - 0.06 * groove), cos(a) * p.x * w))
			var rim := 1.0 if s >= 2 and s < lip else 0.0
			col.append(Color(maxf(rim, maxf(groove, ring) * 0.9), clampf(0.55 * groove + 0.4 * ring + (0.5 if s == lip - 1 else 0.0), 0.0, 1.0), 0.0, 1.0))
	clay.grid(pts, col, rows, cols, true)
	return clay.mesh()


## A lumpy stone about as big as the parts.
static func _pebble_mesh() -> ArrayMesh:
	var clay := Clay.new()
	var rows := 20
	var cols := 28
	var pts := PackedVector3Array()
	var col := PackedColorArray()
	for s in rows:
		var f := PI * s / (rows - 1)
		for k in cols:
			var a := TAU * k / cols
			var d := Vector3(sin(a) * sin(f), -cos(f), cos(a) * sin(f))
			var w := 1.0 + 0.11 * sin(d.x * 3.7 + d.y * 2.1 + 1.0) + 0.08 * sin(d.z * 4.9 - d.y * 3.3) + 0.04 * sin(d.x * 9.0 + d.z * 7.0)
			var p := d * w * Vector3(0.52, 0.38, 0.45)
			pts.append(p)
			var tone := Color("#9C8E86").lerp(Color("#C9BCAE"), clampf(d.y * 0.7 + 0.4 + 0.25 * sin(d.x * 6.0 + d.z * 5.0), 0.0, 1.0))
			col.append(tone.srgb_to_linear())
	clay.grid(pts, col, rows, cols, true)
	return clay.mesh()


# ------------------------------------------------------------------ the dashed drawings
# Strokes in a square from -1 to 1, x to the right and y up, as the camera sees the egg.

static func _round(cx: float, cy: float, rx: float, ry: float, from := 0.0, to := TAU, n := 40) -> PackedVector2Array:
	var out := PackedVector2Array()
	var whole := absf(to - from) >= TAU - 0.001
	for k in n:
		var a := lerpf(from, to, float(k) / (n if whole else n - 1))
		out.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
	return out


## A smooth line through the points (Catmull-Rom).
static func _through(p: Array, closed: bool, n := 8) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count := p.size()
	var segs := count if closed else count - 1
	for s in segs:
		var p0: Vector2 = p[(s - 1 + count) % count] if closed else p[maxi(s - 1, 0)]
		var p1: Vector2 = p[s]
		var p2: Vector2 = p[(s + 1) % count] if closed else p[mini(s + 1, count - 1)]
		var p3: Vector2 = p[(s + 2) % count] if closed else p[mini(s + 2, count - 1)]
		for k in n:
			var t := float(k) / n
			out.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	if not closed:
		out.append(p[count - 1])
	return out


static func _mirror(p: Array) -> Array:
	var out: Array = []
	for q: Vector2 in p: out.append(Vector2(-q.x, q.y))
	return out


## The strokes of one part: [[points, closed], ...].
static func _strokes(g: int) -> Array:
	match g:
		OF_FAMILY + Kin.EYES: return _strokes(0)
		OF_FAMILY + Kin.LEGS: return _strokes(1)
		OF_FAMILY + Kin.SHELL: return _strokes(2)
		OF_FAMILY + Kin.FINS: return _strokes(3)
		OF_FAMILY + Kin.SPIKES: return _strokes(4)
		OF_FAMILY + Kin.FEELERS: return _strokes(5)
		OF_FAMILY + Kin.MOUTH:        # wide lips and the teeth between them
			var bite := PackedVector2Array([Vector2(-0.72, 0.18), Vector2(-0.48, -0.16), Vector2(-0.24, 0.24), Vector2(0.0, -0.18), Vector2(0.24, 0.24), Vector2(0.48, -0.16), Vector2(0.72, 0.18)])
			return [[_round(0.0, 0.0, 1.06, 0.74), true], [bite, false]]
		OF_FAMILY + Kin.ARMS:         # an arm hanging down, the hand spread
			var half := [Vector2(-0.30, 1.04), Vector2(-0.22, 0.50), Vector2(-0.32, 0.14), Vector2(-0.66, -0.08), Vector2(-0.98, -0.30), Vector2(-0.90, -0.58),
					Vector2(-0.62, -0.50), Vector2(-0.42, -0.42), Vector2(-0.52, -0.82), Vector2(-0.30, -1.04), Vector2(-0.12, -0.82), Vector2(0.0, -0.48)]
			return [[_through(half, false), false], [_through(_mirror(half), false), false]]
		OF_FAMILY + Kin.TAIL:         # curled up, with a ball at the end
			return [[_through([Vector2(-1.02, -0.26), Vector2(-0.70, -0.20), Vector2(-0.20, -0.42), Vector2(0.18, -0.30), Vector2(0.26, 0.02), Vector2(0.08, 0.36)], false), false],
					[_through([Vector2(-1.02, -0.82), Vector2(-0.40, -0.98), Vector2(0.28, -0.80), Vector2(0.68, -0.32), Vector2(0.62, 0.14), Vector2(0.48, 0.38)], false), false],
					[_round(0.32, 0.72, 0.34, 0.34), true]]
		OF_FAMILY + Kin.WINGS:        # one wing, spread
			var wing := _through([Vector2(-1.02, -0.58), Vector2(-0.72, 0.22), Vector2(-0.10, 0.74), Vector2(1.02, 0.92)], false)
			wing.append_array(_through([Vector2(1.02, 0.92), Vector2(0.72, 0.34), Vector2(0.88, -0.14)], false))
			wing.append_array(_through([Vector2(0.88, -0.14), Vector2(0.46, -0.10), Vector2(0.30, -0.66)], false))
			wing.append_array(_through([Vector2(0.30, -0.66), Vector2(-0.08, -0.42), Vector2(-0.40, -0.90)], false))
			wing.append_array(_through([Vector2(-0.40, -0.90), Vector2(-0.60, -0.56), Vector2(-1.02, -0.58)], false))
			return [[wing, true], [_through([Vector2(-0.50, 0.12), Vector2(-0.12, -0.10), Vector2(0.20, -0.46)], false), false],
					[_through([Vector2(-0.34, 0.36), Vector2(0.24, 0.24), Vector2(0.70, 0.0)], false), false]]
		0:        # two eyes, looking
			return [[_round(-0.56, 0.02, 0.47, 0.56), true], [_round(0.56, 0.02, 0.47, 0.56), true],
					[_round(-0.46, -0.10, 0.18, 0.20), true], [_round(0.46, -0.10, 0.18, 0.20), true]]
		1:        # a belly on two legs with their feet
			var leg := [Vector2(-0.84, 0.62), Vector2(-0.76, -0.05), Vector2(-0.80, -0.48), Vector2(-1.02, -0.66), Vector2(-1.04, -0.90),
					Vector2(-0.70, -0.97), Vector2(-0.36, -0.90), Vector2(-0.34, -0.55), Vector2(-0.38, -0.05), Vector2(-0.34, 0.45)]
			var other: Array = []
			for q: Vector2 in leg:
				other.append(Vector2(-q.x, q.y))
			return [[_through(leg, false), false], [_through(other, false), false],
					[_through([Vector2(-0.84, 0.62), Vector2(-0.45, 0.95), Vector2(0.0, 1.02), Vector2(0.45, 0.95), Vector2(0.84, 0.62)], false), false],
					[_through([Vector2(-0.34, 0.45), Vector2(0.0, 0.34), Vector2(0.34, 0.45)], false), false]]
		2:        # a shell: a dome with its ridges
			var dome := _round(0.0, -0.55, 0.98, 1.38, 0.0, PI, 48)
			dome.append_array(_through([Vector2(-0.98, -0.55), Vector2(-0.6, -0.72), Vector2(-0.2, -0.62), Vector2(0.2, -0.74), Vector2(0.6, -0.62), Vector2(0.98, -0.55)], false))
			return [[dome, true], [_round(0.0, -0.55, 0.46, 1.30, 0.12, PI - 0.12, 36), false], [_through([Vector2(-0.82, -0.02), Vector2(0.0, -0.2), Vector2(0.82, -0.02)], false), false]]
		3:        # a fin, fanned out on its rays
			var web := _through([Vector2(-0.12, -0.92), Vector2(-0.70, -0.20), Vector2(-0.96, 0.62)], false)
			web.append_array(_through([Vector2(-0.96, 0.62), Vector2(-0.56, 0.50), Vector2(-0.30, 0.95)], false))
			web.append_array(_through([Vector2(-0.30, 0.95), Vector2(0.05, 0.66), Vector2(0.45, 0.93)], false))
			web.append_array(_through([Vector2(0.45, 0.93), Vector2(0.60, 0.55), Vector2(0.98, 0.45)], false))
			web.append_array(_through([Vector2(0.98, 0.45), Vector2(0.70, -0.30), Vector2(0.18, -0.92)], false))
			return [[web, true], [_through([Vector2(-0.04, -0.62), Vector2(-0.26, 0.0), Vector2(-0.52, 0.36)], false), false],
					[_through([Vector2(0.03, -0.60), Vector2(0.06, -0.05), Vector2(0.06, 0.44)], false), false],
					[_through([Vector2(0.10, -0.62), Vector2(0.36, -0.08), Vector2(0.62, 0.32)], false), false]]
		4:        # two thorns side by side, hooked the same way (two, so the dashes have room)
			var thorns := []
			for thorn: Vector3 in [Vector3(-0.40, 0.40, 1.70), Vector3(0.62, 0.34, 1.18)]:   # middle, half width, height
				var root := Vector2(thorn.x - thorn.y, -0.68)
				var foot := Vector2(thorn.x + thorn.y, -0.68)
				var tip := Vector2(thorn.x - 0.24, -0.68 + thorn.z)
				var line := PackedVector2Array()
				for side: Array in [[root, Vector2(thorn.x - 0.24, -0.68 + thorn.z * 0.45), tip], [tip, Vector2(thorn.x + 0.30, -0.68 + thorn.z * 0.70), foot]]:
					var start: Vector2 = side[0]
					var bow: Vector2 = side[1]
					var end: Vector2 = side[2]
					for k in 14:
						line.append(start.lerp(bow, k / 14.0).lerp(bow.lerp(end, k / 14.0), k / 14.0))
				for k in 8:
					line.append(foot.lerp(root, k / 8.0))
				thorns.append([line, true])
			return thorns
		5:        # two feelers with a bob on each, on a brow
			return [[_through([Vector2(-0.20, -0.66), Vector2(-0.24, -0.02), Vector2(-0.52, 0.42)], false), false],
					[_through([Vector2(0.20, -0.66), Vector2(0.24, -0.02), Vector2(0.52, 0.42)], false), false],
					[_round(-0.64, 0.64, 0.30, 0.30), true], [_round(0.64, 0.64, 0.30, 0.30), true],
					[_round(0.0, -1.0, 0.66, 0.40, 0.12, PI - 0.12, 24), false]]
		_:        # a pebble
			var stone := PackedVector2Array([Vector2(-0.94, -0.32), Vector2(-0.66, 0.30), Vector2(-0.12, 0.72), Vector2(0.44, 0.56),
					Vector2(0.94, 0.02), Vector2(0.76, -0.52), Vector2(0.06, -0.72), Vector2(-0.62, -0.64)])
			return [[stone, true], [PackedVector2Array([Vector2(-0.66, 0.30), Vector2(0.02, 0.08), Vector2(0.44, 0.56)]), false],
					[PackedVector2Array([Vector2(0.02, 0.08), Vector2(0.20, -0.34)]), false]]


## Cut one stroke into dashes, as flat ribbons `half` wide in the drawing plane (corners as points).
static func _dash(points: PackedVector2Array, closed: bool, half: float, verts: PackedVector2Array, idx: PackedInt32Array, period: float) -> void:
	var p := points.duplicate()
	if closed:
		p.append(points[0])
	var cum := PackedFloat32Array([0.0])
	for k in range(1, p.size()):
		cum.append(cum[k - 1] + p[k].distance_to(p[k - 1]))
	var total := cum[cum.size() - 1]
	if total < 0.01:
		return
	var count := maxi(5 if closed else 2, roundi(total / period))
	# a closed line is all even; an open one begins and ends with a dash
	var step := total / count if closed else total / (count - 0.4)
	var dash := step * 0.6
	for d in count:
		var s0 := d * step
		var steps := maxi(2, ceili(dash / 0.035))
		var base := verts.size()
		for k in steps + 1:
			var at := minf(s0 + dash * float(k) / steps, total)
			var seg := 0
			while seg < p.size() - 2 and cum[seg + 1] < at:
				seg += 1
			var c := p[seg].lerp(p[seg + 1], clampf((at - cum[seg]) / maxf(cum[seg + 1] - cum[seg], 0.0001), 0.0, 1.0))
			var tg := (p[seg + 1] - p[seg]).normalized()
			var nm := Vector2(-tg.y, tg.x) * half
			verts.append(c + nm)
			verts.append(c - nm)
		for k in steps:
			var q := base + k * 2
			idx.append_array([q, q + 2, q + 1, q + 1, q + 2, q + 3])


## The point of the egg's front that lies behind (x, y) of the drawing, `lift` off the shell.
static func _on_egg(x: float, y: float, lift: float) -> Vector3:
	var u := _egg_u(clampf(y, 0.02, EGG_H - 0.02))
	var r := _egg_radius(u)
	var a := asin(clampf(x / maxf(r, 0.01), -0.98, 0.98))
	return _egg_point(u, a) + _egg_normal(u, a) * lift


## The two surfaces of the drawing (pale underlay, ink) wrapped onto the egg, ready for IslandView.dress_dashes.
static func _drawing_mesh(g: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for pass_k in 2:
		var flat := PackedVector2Array()
		var idx := PackedInt32Array()
		for stroke in _strokes(g):
			var pts := PackedVector2Array()
			for q: Vector2 in stroke[0]:
				pts.append(Vector2(q.x * DRAW_HALF, DRAW_Y + q.y * DRAW_HALF))
			_dash(pts, stroke[1], INK_HALF if pass_k == 1 else PALE_HALF, flat, idx, PERIOD)
		var verts := PackedVector3Array()
		for q in flat:
			verts.append(_on_egg(q.x, q.y, 0.016 if pass_k == 1 else 0.012))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The empty nest: the line of an egg, standing where the egg would.
static func _empty_line() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var line := PackedVector2Array()
	for k in 64:                               # up the right side, down the left
		var t := TAU * k / 64.0
		var u := t if t <= PI else TAU - t
		line.append(Vector2(_egg_radius(u) * (1.0 if t <= PI else -1.0), EGG_H * 0.5 * (1.0 - cos(u))))
	for pass_k in 2:
		var flat := PackedVector2Array()
		var idx := PackedInt32Array()
		_dash(line, true, 0.052 if pass_k == 1 else 0.11, flat, idx, 0.34)
		var verts := PackedVector3Array()
		for q in flat:
			verts.append(Vector3(q.x, q.y, 0.004 if pass_k == 1 else 0.0))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
