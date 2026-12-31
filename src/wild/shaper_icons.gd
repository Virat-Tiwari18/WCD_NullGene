class_name ShaperIcons
extends RefCounted
## The thirteen little clay pictures of the parts: each is sculpted from tubes and balls, all are rendered once into one
## transparent strip. After render() `pictures` holds one texture per family and `edges` its outline in 0..1 of the picture.

const CELL := 2.3                  # metres between two sculptures
const PIXELS := 192                # of one picture

const RED := Color("#e0584b")
const ORANGE := Color("#e8912d")
const GREEN := Color("#8fb23c")
const BLUE := Color("#2f9fc4")
const VIOLET := Color("#8a6fd1")
const PINK := Color("#e59aa6")
const MAGENTA := Color("#d8387c")
const WHITE := Color("#f1ede4")
const CREAM := Color("#efe3c4")
const DARK := Color("#26211f")

var pictures: Array[Texture2D] = []
var edges: Array = []              # per family: Array[PackedVector2Array]

var _root: Node3D
var _mats := {}
var _painted := false              # clay of the island, not of the little pictures


## Sculpt and photograph them. host: any node in the tree, the viewport hangs on it for two frames.
func render(host: Node, body: Color, second: Color) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(PIXELS * Kin.COUNT, PIXELS)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.add_child(view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.93, 0.90, 0.86)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	view.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.96, 0.90)
	key.light_energy = 0.85
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 40.0
	key.rotation_degrees = Vector3(-42.0, -38.0, 0.0)
	view.add_child(key)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = CELL
	cam.position = Vector3(CELL * (Kin.COUNT - 1) * 0.5, 0.0, 12.0)
	cam.current = true
	Look.plain_eye(cam)
	view.add_child(cam)
	for f in Kin.COUNT:
		_root = Node3D.new()
		_root.position.x = f * CELL
		_root.rotation_degrees = Vector3(-6.0, 0.0, 0.0)
		view.add_child(_root)
		_sculpt(f, body, second)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await host.get_tree().process_frame
	await RenderingServer.frame_post_draw
	if not is_instance_valid(view): return        # the table was cleared meanwhile
	var img := view.get_texture().get_image()
	view.queue_free()
	if img == null: return
	pictures = []
	edges = []
	for f in Kin.COUNT:
		var part := img.get_region(Rect2i(f * PIXELS, 0, PIXELS, PIXELS))
		part.generate_mipmaps()
		pictures.append(ImageTexture.create_from_image(part))
		var bits := BitMap.new()
		bits.create_from_image_alpha(part, 0.5)
		var loops: Array = []
		for poly: PackedVector2Array in bits.opaque_to_polygons(Rect2i(0, 0, PIXELS, PIXELS), 2.0):
			var loop := PackedVector2Array()
			for q in poly: loop.append(q / PIXELS)
			loops.append(loop)
		edges.append(loops)


## The same sculpture as a thing that stands on an island: about 1.9 high, its middle at the origin, its face to +Z.
## `mats` takes its materials, so that whoever shows it can make it glow (`emit`).
static func figure(f: int, body: Color, second: Color, mats: Array[Material]) -> Node3D:
	var me := ShaperIcons.new()
	me._painted = true
	me._root = Node3D.new()
	me._root.name = "Figure"
	me._sculpt(f, body, second)
	for m: Material in me._mats.values(): mats.append(m)
	return me._root


func _mat(c: Color) -> Material:
	if not _mats.has(c) and _painted:
		var clay := ShaderMaterial.new()
		clay.shader = Look.shader("clay")
		clay.set_shader_parameter("colour", c)
		clay.set_shader_parameter("print_scale", 1.6)
		_mats[c] = clay
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.72
		m.metallic_specular = 0.3
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[c] = m
	return _mats[c]


func _ball(at: Vector3, r: float, c: Color, scale := Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 32
	s.rings = 16
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.material_override = _mat(c)
	mi.position = at
	mi.scale = scale
	_root.add_child(mi)
	return mi


## A smooth tube through the points, round at both ends. closed: a ring.
func _tube(pts: Array, radii: Array, c: Color, closed := false) -> void:
	var path: Array[Vector3] = []
	var wide: Array[float] = []
	var n := pts.size()
	var spans := n if closed else n - 1
	for i in spans:
		var a: Vector3 = pts[posmod(i - 1, n) if closed else maxi(i - 1, 0)]
		var b: Vector3 = pts[i]
		var d: Vector3 = pts[(i + 1) % n if closed else mini(i + 1, n - 1)]
		var e: Vector3 = pts[(i + 2) % n if closed else mini(i + 2, n - 1)]
		for k in 8:
			var t := k / 8.0
			path.append(0.5 * (2.0 * b + (d - a) * t + (2.0 * a - 5.0 * b + 4.0 * d - e) * t * t + (3.0 * b - a - 3.0 * d + e) * t * t * t))
			wide.append(lerpf(radii[i % radii.size()], radii[(i + 1) % radii.size() if closed else mini(i + 1, radii.size() - 1)], t))
	if closed:
		path.append(path[0])
		wide.append(wide[0])
	else:
		path.append(pts[n - 1])
		wide.append(radii[radii.size() - 1])
	const SIDES := 16
	var v := PackedVector3Array()
	var norm := PackedVector3Array()
	var idx := PackedInt32Array()
	var side := Vector3(0.0, 0.0, 1.0)
	for k in path.size():
		var t := (path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]).normalized()
		side = side - t * side.dot(t)
		if side.length() < 0.05: side = t.cross(Vector3.RIGHT)
		side = side.normalized()
		var up := t.cross(side)
		for s in SIDES:
			var g := TAU * s / SIDES
			var e := side * cos(g) + up * sin(g)
			v.append(path[k] + e * wide[k])
			norm.append(e)
	for k in path.size() - 1:
		for s in SIDES:
			var q := k * SIDES + s
			var w := k * SIDES + (s + 1) % SIDES
			idx.append_array([q, q + SIDES, w, w, q + SIDES, w + SIDES])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = norm
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	_root.add_child(mi)
	if not closed:
		_ball(path[0], wide[0], c)
		_ball(path[path.size() - 1], wide[wide.size() - 1], c)


## A flat slab of clay with a rolled edge.
func _slab(outline: PackedVector2Array, z: float, rim: float, c: Color) -> void:
	var tris := Geometry2D.triangulate_polygon(outline)
	var v := PackedVector3Array()
	var norm := PackedVector3Array()
	var idx := PackedInt32Array()
	for face: float in [1.0, -1.0]:                      # front and back, each wound so that it looks outwards
		var base := v.size()
		for q in outline:
			v.append(Vector3(q.x, q.y, z + rim * 0.55 * face))
			norm.append(Vector3(0, 0, face))
		for k in range(0, tris.size(), 3):
			var a := outline[tris[k]]
			var b := outline[tris[k + 1]]
			var d := outline[tris[k + 2]]
			var clockwise := (b - a).cross(d - a) < 0.0
			if clockwise == (face > 0.0): idx.append_array([base + tris[k], base + tris[k + 1], base + tris[k + 2]])
			else: idx.append_array([base + tris[k], base + tris[k + 2], base + tris[k + 1]])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = norm
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	_root.add_child(mi)
	var pts: Array = []
	var radii: Array = []
	for q in outline:
		pts.append(Vector3(q.x, q.y, z))
		radii.append(rim)
	_tube(pts, radii, c, true)


static func _p(x: float, y: float, z := 0.0) -> Vector3:
	return Vector3(x, y, z)


func _sculpt(f: int, body: Color, second: Color) -> void:
	match f:
		Kin.EYES:
			_tube([_p(0.0, -0.82), _p(0.04, -0.45), _p(0.0, -0.1)], [0.2, 0.15, 0.2], GREEN)
			_ball(_p(0.0, 0.22), 0.6, WHITE)
			_ball(_p(0.0, 0.18, 0.56), 0.21, DARK, Vector3(1, 1, 0.55))
			var lid := _ball(_p(0.0, 0.42, -0.02), 0.62, body, Vector3(1.02, 0.66, 1.02))
			lid.rotation_degrees.x = -16.0
		Kin.MOUTH:
			_ball(_p(0.0, 0.0, -0.12), 0.7, Color("#4a1c1c"), Vector3(1.1, 0.6, 0.25))
			var loop: Array = []
			for k in 12:
				var a := TAU * k / 12.0
				loop.append(_p(cos(a) * 0.82, sin(a) * 0.48 + (0.09 if absf(sin(a)) < 0.3 else 0.0)))
			_tube(loop, [0.17], RED, true)
			for k in 6:
				var x := (k - 2.5) * 0.21
				_ball(_p(x, 0.27 - x * x * 0.16, 0.05), 0.115, CREAM, Vector3(0.95, 1.1, 0.8))
				_ball(_p(x, -0.27 + x * x * 0.16, 0.05), 0.11, CREAM, Vector3(0.95, 1.0, 0.8))
		Kin.LEGS:
			_tube([_p(0.1, 0.82), _p(-0.08, 0.2), _p(0.04, -0.3), _p(0.0, -0.55)], [0.3, 0.22, 0.17, 0.19], body)
			_ball(_p(-0.05, 0.18, 0.18), 0.14, body)
			_ball(_p(0.0, -0.62, 0.05), 0.3, body, Vector3(1.2, 0.62, 1.0))
			for k in 3:
				var x := (k - 1) * 0.26
				_tube([_p(x * 0.8, -0.65, 0.12), _p(x, -0.82, 0.3), _p(x * 1.25, -0.95, 0.3)], [0.14, 0.09, 0.02], second)
		Kin.ARMS:
			_tube([_p(-0.1, 0.85), _p(0.1, 0.32), _p(0.0, -0.22)], [0.21, 0.17, 0.16], body)
			_ball(_p(0.0, -0.36), 0.28, body, Vector3(1.05, 0.9, 0.75))
			for k in 4:
				var a := (k - 1.5) * 0.52
				var tip := _p(sin(a) * 0.62, -0.36 - cos(a) * 0.56, 0.06)
				_tube([_p(sin(a) * 0.18, -0.4, 0.04), tip], [0.1, 0.115], body)
		Kin.TAIL:
			_tube([_p(-0.78, -0.55), _p(-0.15, -0.68), _p(0.42, -0.34), _p(0.42, 0.12), _p(0.15, 0.44), _p(0.34, 0.66)], [0.29, 0.22, 0.17, 0.13, 0.11, 0.1], body)
			_ball(_p(0.4, 0.68), 0.24, second)
		Kin.SHELL:
			_ball(_p(0.0, 0.0), 0.8, VIOLET, Vector3(1.08, 0.78, 0.55))
			var rim: Array = []
			for k in 12:
				var a := TAU * k / 12.0
				rim.append(_p(cos(a) * 0.84, sin(a) * 0.55 - 0.08, 0.02))
			_tube(rim, [0.11], Color("#3d8fb5"), true)
			for q: Vector3 in [_p(-0.34, 0.12, 0.38), _p(0.18, 0.28, 0.36), _p(0.38, -0.12, 0.35), _p(-0.08, -0.22, 0.4)]:
				_ball(q, 0.12, VIOLET.lightened(0.18), Vector3(1.2, 1.0, 0.6))
		Kin.FINS:
			var fan := PackedVector2Array([Vector2(0.0, -0.86), Vector2(0.34, -0.5), Vector2(0.78, -0.02), Vector2(0.56, 0.22), Vector2(0.72, 0.58), Vector2(0.26, 0.5), Vector2(0.0, 0.9), Vector2(-0.26, 0.5), Vector2(-0.72, 0.58), Vector2(-0.56, 0.22), Vector2(-0.78, -0.02), Vector2(-0.34, -0.5)])
			_slab(fan, -0.05, 0.07, BLUE)
			for q: Vector2 in [Vector2(0.0, 0.82), Vector2(0.62, 0.5), Vector2(-0.62, 0.5), Vector2(0.68, 0.0), Vector2(-0.68, 0.0)]:
				_tube([_p(0.0, -0.78, 0.08), _p(q.x * 0.55, q.y * 0.45 - 0.2, 0.11), _p(q.x, q.y, 0.06)], [0.1, 0.075, 0.035], BLUE.lightened(0.16))
		Kin.WINGS:
			var wing := PackedVector2Array([Vector2(-0.9, -0.45), Vector2(-0.55, 0.35), Vector2(0.0, 0.72), Vector2(0.9, 0.82), Vector2(0.7, 0.3), Vector2(0.78, -0.08), Vector2(0.34, -0.08), Vector2(0.28, -0.55), Vector2(-0.14, -0.36), Vector2(-0.36, -0.76), Vector2(-0.55, -0.45)])
			_slab(wing, -0.06, 0.06, VIOLET)
			_tube([_p(-0.86, -0.46, 0.06), _p(-0.5, 0.26, 0.1), _p(0.0, 0.66, 0.08), _p(0.86, 0.8, 0.04)], [0.16, 0.13, 0.09, 0.04], body)
			for q: Vector2 in [Vector2(0.76, -0.05), Vector2(0.28, -0.52), Vector2(-0.35, -0.72)]:
				_tube([_p(-0.42, 0.22, 0.1), _p((q.x - 0.42) * 0.5, (q.y + 0.22) * 0.5 + 0.05, 0.1), _p(q.x, q.y, 0.04)], [0.1, 0.065, 0.035], body)
		Kin.SPIKES:
			_tube([_p(-0.56, -0.62), _p(-0.68, 0.1), _p(-0.46, 0.78)], [0.3, 0.19, 0.025], ORANGE)
			_tube([_p(0.22, -0.66), _p(0.3, 0.0), _p(0.62, 0.66)], [0.34, 0.21, 0.025], ORANGE)
		Kin.FEELERS:
			for s: float in [-1.0, 1.0]:
				_tube([_p(s * 0.14, -0.85), _p(s * 0.2, -0.15), _p(s * 0.45, 0.5)], [0.12, 0.085, 0.09], GREEN)
				_ball(_p(s * 0.47, 0.6), 0.21, GREEN.lightened(0.12))
		Kin.EARS:
			for s: float in [-1.0, 1.0]:
				var ear := PackedVector2Array([Vector2(s * 0.1, -0.7), Vector2(s * 0.62, -0.62), Vector2(s * 0.82, 0.0), Vector2(s * 0.86, 0.84), Vector2(s * 0.42, 0.36), Vector2(s * 0.12, -0.14)])
				if s < 0.0: ear.reverse()
				_slab(ear, -0.05, 0.11, body)
				var inner := PackedVector2Array([Vector2(s * 0.34, -0.46), Vector2(s * 0.56, -0.38), Vector2(s * 0.66, 0.06), Vector2(s * 0.7, 0.46), Vector2(s * 0.46, 0.18), Vector2(s * 0.32, -0.18)])
				if s < 0.0: inner.reverse()
				_slab(inner, 0.1, 0.04, PINK)
		Kin.NOSE:
			_tube([_p(0.0, 0.72, -0.35), _p(0.0, 0.34, -0.15), _p(0.0, -0.05)], [0.3, 0.34, 0.52], body)
			_ball(_p(0.0, -0.12, 0.2), 0.62, ORANGE, Vector3(1.14, 0.82, 0.62))
			for s: float in [-1.0, 1.0]:
				_ball(_p(s * 0.24, -0.12, 0.57), 0.14, DARK, Vector3(0.8, 1.15, 0.45))
		Kin.GLANDS:
			for q: Array in [[_p(-0.3, -0.24, 0.1), 0.46], [_p(0.38, -0.36, 0.0), 0.36], [_p(0.28, 0.24, 0.0), 0.33], [_p(-0.22, 0.4, -0.05), 0.25], [_p(0.62, 0.08, -0.1), 0.18], [_p(0.08, 0.66, -0.1), 0.17], [_p(-0.7, 0.16, -0.1), 0.15]]:
				_ball(q[0], q[1], MAGENTA)
				_ball((q[0] as Vector3) + _p(-0.3, 0.34, 0.86).normalized() * float(q[1]) * 0.92, float(q[1]) * 0.18, MAGENTA.lightened(0.45))
