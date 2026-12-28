class_name Studio
extends Node3D
## A photo studio: a pale warm-grey seamless backdrop with no horizon, one big soft key light from the upper left,
## a gentle fill from the environment and soft contact shadows. Quiet, like product photography.

const TABLE_Y := -2.4
const PAPER := Color("#E7E3DB")
## the backdrop and the table go through the tone mapper like everything else, so both are lifted by the same
## amount to land on PAPER on screen
const PAPER_BOOST := 1.50
## what the tone mapper is fed so that PAPER comes out on screen
const PAPER_IN := Color(0.962, 0.915, 0.835)

var rig: CameraRig
var key: DirectionalLight3D
var env: Environment
var table: MeshInstance3D


func _ready() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = PAPER_IN
	env.background_energy_multiplier = PAPER_BOOST
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.93, 0.90, 0.86)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 5.0
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssao_light_affect = 0.3
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.04
	env.adjustment_contrast = 1.03
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	key = DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.96, 0.90)
	key.light_energy = 1.25
	key.shadow_enabled = true
	key.light_angular_distance = 1.6
	key.shadow_blur = 1.6
	key.shadow_bias = 0.04
	key.shadow_normal_bias = 1.4
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 140.0
	key.rotation_degrees = Vector3(-46.0, -78.0, 0.0)  # from the upper left; shadows fall to the right and a little back
	add_child(key)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)

	var plane := PlaneMesh.new()
	plane.size = Vector2(400.0, 400.0)
	table = MeshInstance3D.new()
	table.mesh = plane
	table.position.y = TABLE_Y
	var sm := ShaderMaterial.new()
	sm.shader = load("res://src/island/shaders/table.gdshader")
	sm.set_shader_parameter("gain", PAPER_BOOST)
	sm.set_shader_parameter("paper", PAPER_IN)
	table.material_override = sm
	add_child(table)

	rig = CameraRig.new()
	rig.name = "CameraRig"
	rig.key = key
	add_child(rig)


## Near an island the shadows widen with distance. On the table the casters are so small that this method misses them at random
## and leaves speckles, so there the edge is the same soft width everywhere.
func small_things(on: bool) -> void:
	key.light_angular_distance = 0.0 if on else 1.6
	key.shadow_blur = 3.0 if on else 1.6


## The creator: the creature is close and its eye stalks, lids and horns shade each other. A narrow even edge:
## through a wide one light leaks as speckles.
func close_up() -> void:
	key.light_angular_distance = 0.0
	key.shadow_blur = 1.2


func apply_quality(shadow_size := 4096) -> void:
	RenderingServer.directional_shadow_atlas_set_size(shadow_size, true)
