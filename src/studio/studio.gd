class_name Studio
extends Node3D
## A photo studio: a pale warm-grey seamless backdrop with no horizon, one big soft key light from the upper left,
## a gentle fill from the environment and soft contact shadows. Quiet, like product photography.

const TABLE_Y := -2.4
const PAPER := Color("#E7E3DB")
## what the tone mapper is fed so that PAPER comes out on screen, for the backdrop and the table alike
const PAPER_IN := Look.PAPER_IN

var rig: CameraRig
var key: DirectionalLight3D
var env: Environment
var table: MeshInstance3D
var look: Look                              # the only one who sets env, key and what the shaders share


func _ready() -> void:
	env = Environment.new()
	env.ssao_detail = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	key = DirectionalLight3D.new()
	key.shadow_enabled = true
	key.shadow_bias = 0.04
	key.shadow_normal_bias = 1.4
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 140.0
	key.rotation_degrees = Vector3(-46.0, -78.0, 0.0)  # from the upper left; shadows fall to the right and a little back
	add_child(key)

	var plane := PlaneMesh.new()
	plane.size = Vector2(400.0, 400.0)
	table = MeshInstance3D.new()
	table.mesh = plane
	table.position.y = TABLE_Y
	var sm := ShaderMaterial.new()
	sm.shader = load("res://src/island/shaders/table.gdshader")
	table.material_override = sm
	add_child(table)

	rig = CameraRig.new()
	rig.name = "CameraRig"
	rig.key = key
	add_child(rig)

	look = Look.new()
	look.name = "Look"
	add_child(look)
	look.setup(self)


## Many small things on the table: their shadows get a wide even edge.
func small_things(on: bool) -> void:
	key.shadow_blur = 3.0 if on else 1.6


## The creator: the creature is close and its eye stalks, lids and horns shade each other. A narrow even edge:
## through a wide one light leaks as speckles.
func close_up() -> void:
	key.shadow_blur = 1.2


## The window's own quality (see Look.quality).
func apply_quality(_shadow_size := 4096) -> void:
	look.quality(look.level)
