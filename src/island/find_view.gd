class_name FindView
extends Node3D
## A find off the safe way: a small speckled egg (it brings one of the fallen back) or a lump of the species' plain clay with a
## thumb print in it. Each stands in a soft ring of light so the far camera finds it. Origin on the ground under it.
##
## Use:  var f := FindView.make(kind, looks); parent.add_child(f); f.position = the ground point
##       every frame: f.update(delta, less_motion)        f.take(less_motion) when a creature reaches it (it frees itself)

enum Kind { EGG, LUMP }

const EGG_SIZE := 0.5                     # metres high
const TAKE_TIME := 0.45
const ROCK_EVERY := 2.9
const ROCK_TIME := 0.8

static var _lump: ArrayMesh

var kind := Kind.EGG

var _clock := 0.0
var _taken := false
var _calm := false
var _body: Node3D                         # rocks about its foot
var _upper: MeshInstance3D
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _egg_mat: ShaderMaterial


static func make(p_kind: int, looks: Looks) -> FindView:
	var f := FindView.new()
	f.name = "FindEgg" if p_kind == Kind.EGG else "FindLump"
	f.kind = p_kind as Kind
	f._build(looks if looks else GoalView.golden_looks())
	return f


func _build(looks: Looks) -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	if kind == Kind.EGG:
		_egg_mat = GoalView.egg_material(looks.base.darkened(0.12), looks.second.darkened(0.22))
		_egg_mat.set_shader_parameter("cell", 0.32)
		_egg_mat.set_shader_parameter("shell_c", Color(0.96, 0.93, 0.85))
		var s := EGG_SIZE / GoalView.EGG_H
		for top in 2:
			var half := MeshInstance3D.new()
			half.name = "Upper" if top == 1 else "Lower"
			half.mesh = GoalView.egg_half(top == 1)
			half.material_override = _egg_mat
			half.scale = Vector3.ONE * s
			_body.add_child(half)
			if top == 1:
				_upper = half
	else:
		if _lump == null:
			_lump = _lump_mesh()
		var mi := MeshInstance3D.new()
		mi.name = "Clay"
		mi.mesh = _lump
		var mat := PartToken.material(looks.base, looks.second)
		mat.shader = Look.shader("clay_part")
		mat.set_shader_parameter("glow", Color(looks.base.r, looks.base.g, looks.base.b, 0.08))
		mi.material_override = mat
		_body.add_child(mi)

	_ring = MeshInstance3D.new()
	_ring.name = "Light"
	_ring.mesh = GoalView.ring_mesh(0.22, 0.90)
	_ring_mat = GoalView.warm_light(Color(1.0, 0.93, 0.62), 0.95, 0.22)
	_ring.material_override = _ring_mat
	_ring.position.y = 0.03
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	update(0.0, false)


func update(dt: float, less_motion: bool) -> void:
	_calm = less_motion
	_clock += dt
	if _taken:
		return
	var rock := 0.0
	if not less_motion:
		var ph := fposmod(_clock, ROCK_EVERY)
		if ph < ROCK_TIME:
			rock = sin(ph * 20.0) * sin(PI * ph / ROCK_TIME)
	if kind == Kind.EGG:
		_body.basis = Basis(Vector3.BACK, 0.13 + rock * 0.20) * Basis(Vector3.RIGHT, -0.08)
		_body.position = Vector3(0, absf(rock) * 0.05, 0)
	else:
		# it settles and swells like something soft
		var breath := 0.0 if less_motion else sin(_clock * 2.2) * 0.025
		_body.scale = Vector3(1.0 - breath * 0.6 + absf(rock) * 0.04, 1.0 + breath - absf(rock) * 0.08, 1.0 - breath * 0.6 + absf(rock) * 0.04)
	var pulse := 0.0 if less_motion else sin(_clock * 2.4)
	_ring_mat.set_shader_parameter("strength", 0.82 + 0.16 * pulse)
	_ring.scale = Vector3.ONE * (1.0 + 0.04 * pulse)


## The egg cracks and is gone; the lump hops and is gone. It frees itself.
func take(less_motion: bool) -> void:
	if _taken:
		return
	_taken = true
	_calm = less_motion
	if not is_inside_tree():
		queue_free()
		return
	var t := create_tween()
	t.tween_method(_take_pose, 0.0, 1.0, TAKE_TIME)
	t.tween_callback(queue_free)


func _take_pose(u: float) -> void:
	var gone := smoothstep(0.55, 1.0, u)
	var jump := 0.0 if _calm else sin(PI * minf(u / 0.8, 1.0))
	if kind == Kind.EGG:
		_egg_mat.set_shader_parameter("crack", smoothstep(0.0, 0.3, u))
		_egg_mat.set_shader_parameter("glow", smoothstep(0.0, 0.3, u))
		var k := smoothstep(0.22, 0.75, u)
		var s := EGG_SIZE / GoalView.EGG_H
		var turn := Basis(Vector3.BACK, -1.6 * k * (0.0 if _calm else 1.0))
		var mid := Vector3(0, EGG_SIZE * 0.78, 0)
		var at := mid + Vector3(0.22 * k, 0.45 * jump, 0) * (0.0 if _calm else 1.0)
		_upper.transform = Transform3D(turn * Basis.from_scale(Vector3.ONE * s), at - turn * mid)
		_body.scale = Vector3.ONE * maxf(1.0 - gone, 0.001)
		_body.position = Vector3(0, 0.12 * jump, 0)
	else:
		_body.position = Vector3(0, 0.75 * jump, 0)
		_body.basis = Basis(Vector3.UP, (0.0 if _calm else TAU * u)) * Basis.from_scale(Vector3.ONE * maxf(1.0 - gone, 0.001) * (1.0 + 0.2 * sin(PI * u)))
	_ring_mat.set_shader_parameter("strength", (1.0 - u) * (1.0 + 1.2 * sin(PI * u)))
	_ring.scale = Vector3.ONE * (1.0 + 0.9 * u)


## A fist of clay: a lumpy ball, flat underneath, the ridges of the fingers round one side and a thumb print on top, towards +Z.
static func _lump_mesh() -> ArrayMesh:
	var clay := GoalView.Clay.new()
	var rows := 30
	var cols := 40
	var pts := PackedVector3Array()
	var col := PackedColorArray()
	var thumb := Vector3(0.05, 0.80, 0.60).normalized()
	var side := thumb.cross(Vector3.RIGHT).normalized()
	for s in rows:
		var f := PI * s / (rows - 1)
		for k in cols:
			var a := TAU * k / cols
			var d := Vector3(sin(a) * sin(f), -cos(f), cos(a) * sin(f))
			var w := 1.0 + 0.09 * sin(d.x * 4.1 + d.z * 2.3 + 0.7) + 0.07 * sin(d.y * 5.3 - d.x * 3.1) + 0.04 * sin(d.z * 8.0)
			# three creases where the fingers closed, low on the back
			var fingers := pow(absf(sin(d.x * 7.5)), 6.0) * clampf(-d.z * 1.4, 0.0, 1.0) * clampf(1.0 - absf(d.y) * 1.3, 0.0, 1.0)
			# the thumb: a hollow with rings in it, longer than it is wide
			var from := d - thumb
			var e := Vector2(from.dot(Vector3.RIGHT) / 0.40, from.dot(side) / 0.56).length()
			var hollow := 1.0 - smoothstep(0.55, 1.05, e)
			var ridge := (0.5 + 0.5 * cos(e * 17.0)) * hollow
			w -= 0.22 * hollow + 0.11 * fingers
			w += 0.035 * ridge
			var p := d * w * Vector3(0.30, 0.23, 0.27)
			p.y = maxf(p.y, -0.15) + 0.15
			pts.append(p)
			col.append(Color(0.0, clampf(0.75 * fingers + 0.75 * hollow * (1.0 - ridge) + 0.16 * hollow, 0.0, 1.0), 0.0, 1.0))
	clay.grid(pts, col, rows, cols, true)
	return clay.mesh()
