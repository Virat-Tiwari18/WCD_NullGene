class_name Planet
extends Node3D
## Curls the whole island world into a ball round one point, and shows the clay ball under the island while it does.
## Add one anywhere in the island's scene and call set_curl() every frame: 0 flat, 1 a ball of radius RADIUS.

const RADIUS := 15.0
const MARGIN := 60.0          # metres a curled vertex may land outside the box its mesh was given
const SEGMENTS := 160
const RINGS := 96

var k := 0.0                  # the curl last set

var _ball: MeshInstance3D
var _widening := false
static var _registered := false


## The global shader values the curl lives in. project.godot declares them; this adds any it did not.
static func register() -> void:
	if _registered:
		return
	_registered = true
	_declare("planet_k", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	_declare("planet_c", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)
	_declare("planet_r", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, RADIUS)


static func _declare(what: String, type: RenderingServer.GlobalShaderParameterType, value: Variant) -> void:
	if not ProjectSettings.has_setting("shader_globals/" + what):
		RenderingServer.global_shader_parameter_add(what, type, value)


func _ready() -> void:
	register()
	var m := ShaderMaterial.new()
	m.shader = load("res://src/planet/shaders/ball.gdshader")
	m.set_shader_parameter("tex_clay", load("res://assets/textures/tex_clay.png"))
	m.set_shader_parameter("under", 1.0)
	m.set_shader_parameter("print_scale", 0.11)
	_ball = MeshInstance3D.new()
	_ball.name = "Ball"
	_ball.mesh = ball_mesh(SEGMENTS, RINGS, 1.6)
	_ball.material_override = m
	_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ball.visible = false
	add_child(_ball)


func _exit_tree() -> void:
	set_curl(0.0, Vector3.ZERO)


## p_k: 0 flat .. 1 ball. centre: the point of the world that stays where it is, on top (the leader).
func set_curl(p_k: float, centre: Vector3) -> void:
	k = clampf(p_k, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set(&"planet_k", k)
	RenderingServer.global_shader_parameter_set(&"planet_c", centre)
	RenderingServer.global_shader_parameter_set(&"planet_r", RADIUS)
	_widen(k > 0.0005)
	if _ball == null:
		return
	_ball.visible = k > 0.03 and get_tree().get_first_node_in_group(SeaView.GROUP) == null      # an island with a sea is a ball of water
	if not _ball.visible:
		return
	var r := RADIUS / k
	var under := r - (centre.y - IslandView.BASE_Y) - 0.02      # the slab's foot rests on it
	_ball.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * under), Vector3(centre.x, centre.y - r, centre.z))


## While curled, everything drawn gets a wide cull margin, also what is added later: the engine culls by the flat boxes.
func _widen(on: bool) -> void:
	if on == _widening or not is_inside_tree():
		return
	_widening = on
	if on:
		for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
			_give_margin(n.get_instance_id())
		get_tree().node_added.connect(_on_node_added)
	else:
		get_tree().node_added.disconnect(_on_node_added)


func _on_node_added(n: Node) -> void:
	if n is GeometryInstance3D:
		_give_margin.call_deferred(n.get_instance_id())        # after whoever adds it has set it up


func _give_margin(id: int) -> void:
	var g := instance_from_id(id) as GeometryInstance3D
	if g:
		g.extra_cull_margin = maxf(g.extra_cull_margin, MARGIN)


## A ball of radius 1 with the pole up. `crowd` above 1 puts more rings near the top, where the camera is.
static func ball_mesh(segments: int, rings: int, crowd: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for r in rings + 1:
		var th := PI * pow(float(r) / rings, crowd)
		for a in segments:
			var ph := TAU * a / segments
			verts.append(Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph)))
	for r in rings:
		for a in segments:
			var q := r * segments + a
			var q2 := r * segments + (a + 1) % segments
			idx.append_array([q, q + segments, q2 + segments, q, q2 + segments, q2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
