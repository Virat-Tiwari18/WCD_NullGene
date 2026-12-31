class_name Look
extends Node
## The painted-clay look in one place: the lamp, the sky, the air, the weather, the film, and how much of it the machine can take.
## Nobody else writes to Studio.env, Studio.key or the look_* shader globals. The others only say
##   place(p)                          where we are: at the table, on the land, or in front of the planet
##   hour(dark, sun, heat, back)       what time it is, every frame on the land
##   weather(rain, wet, season)        what falls and what has fallen, every frame on the land
##   curl(k)                           how far the land is bent into a ball
##   quality(q)                        how much of it is drawn. It steps down by itself when the machine cannot follow.
## Studio makes one (studio.look), so whoever has a studio has the look.

signal changed(q: int)                     # quality, by hand or by itself
signal stepped(level: int)            # it has drawn less by itself

enum Place { TABLE, LAND, GLOBE }
enum Q { LIGHT, PLAIN, FULL }

const SHADERS := "res://src/look/shaders/"
const PAPER_IN := Color(1.0343, 1.0005, 0.9382)       # what the tone mapper is fed so that the paper, #E7E3DB, comes out on screen
const SHADE := Vector3(0.46, 0.44, 0.66)
const MIRROR_BIT := 1 << 19                # the layer only the mirrored camera of the sea sees
const STEP := 0.012                        # the sky is painted anew when something has changed by this much

## The three hours. Everything between them is mixed.
const DAY := {
	"key": Color(1.0, 0.92, 0.78), "power": 1.95, "ambient": 0.36, "fog": Color(0.80, 0.88, 0.92), "thick": 0.55, "glow": 0.35, "from": 1.1, "rich": 1.20,
	"top": Color(0.33, 0.61, 0.82), "mid": Color(0.60, 0.82, 0.89), "hor": Color(0.98, 0.94, 0.85), "low": Color(0.55, 0.52, 0.42), "sun": Color(1.0, 0.92, 0.74), "stars": 0.0,
	"clouds": 0.38, "ember": 0.0, "white": 0.30,
	"shallow": Color(0.38, 0.80, 0.72), "water": Color(0.06, 0.52, 0.62), "deep": Color(0.02, 0.26, 0.48), "mirror": 0.34}
const DUSK := {
	"key": Color(1.0, 0.60, 0.30), "power": 2.3, "ambient": 0.60, "fog": Color(0.96, 0.66, 0.50), "thick": 0.70, "glow": 0.40, "from": 1.25, "rich": 1.16,
	"top": Color(0.36, 0.40, 0.62), "mid": Color(0.86, 0.58, 0.53), "hor": Color(1.0, 0.78, 0.50), "low": Color(0.45, 0.32, 0.34), "sun": Color(1.0, 0.62, 0.28), "stars": 0.0,
	"clouds": 0.0, "ember": 0.6, "white": 0.10,
	"shallow": Color(0.44, 0.66, 0.62), "water": Color(0.16, 0.42, 0.52), "deep": Color(0.09, 0.22, 0.38), "mirror": 0.62}
const NIGHT := {
	"key": Color(0.62, 0.74, 1.0), "power": 0.62, "ambient": 0.95, "fog": Color(0.17, 0.19, 0.34), "thick": 0.75, "glow": 0.9, "from": 0.7, "rich": 1.0,
	"top": Color(0.055, 0.07, 0.17), "mid": Color(0.13, 0.17, 0.34), "hor": Color(0.30, 0.31, 0.47), "low": Color(0.10, 0.10, 0.18), "sun": Color(0.35, 0.42, 0.62), "stars": 1.6,
	"clouds": 0.0, "ember": 2.6, "white": 0.0,
	"shallow": Color(0.24, 0.46, 0.52), "water": Color(0.08, 0.24, 0.36), "deep": Color(0.04, 0.11, 0.22), "mirror": 0.60}
## What full rain makes of the day, and what the eyes that see warmth make of any hour.
const RAIN := {
	"key": Color(0.92, 0.94, 0.96), "power": 1.05, "ambient": 0.52, "fog": Color(0.70, 0.76, 0.80), "thick": 0.80, "rich": 1.08,
	"top": Color(0.42, 0.52, 0.60), "mid": Color(0.60, 0.69, 0.73), "hor": Color(0.80, 0.82, 0.80), "sun": Color(0.30, 0.30, 0.28), "clouds": 0.12, "white": 0.12,
	"shallow": Color(0.36, 0.66, 0.64), "water": Color(0.10, 0.42, 0.52), "deep": Color(0.05, 0.24, 0.38), "mirror": 0.42}
const HEAT := {
	"key": Color(0.25, 0.35, 0.95), "power": 0.30, "ambient": 1.0, "fog": Color(0.07, 0.10, 0.28), "thick": 0.85, "rich": 1.0,
	"top": Color(0.02, 0.03, 0.10), "mid": Color(0.05, 0.07, 0.22), "hor": Color(0.10, 0.14, 0.36), "low": Color(0.04, 0.05, 0.14), "sun": Color(0.05, 0.06, 0.16), "clouds": 0.0, "ember": 0.0, "white": 0.0,
	"shallow": Color(0.10, 0.16, 0.42), "water": Color(0.05, 0.08, 0.30), "deep": Color(0.02, 0.03, 0.18), "mirror": 0.30}

## One season an island: the colour it stains with, and how much. The last one brings frost.
const SEASONS: Array[Vector4] = [Vector4(0.80, 1.10, 0.62, 0.26), Vector4(1, 1, 1, 0), Vector4(1.25, 1.02, 0.55, 0.30), Vector4(1.42, 0.72, 0.34, 0.50), Vector4(0.86, 0.96, 1.12, 0.40)]
const FROST := 0.6

var studio: Studio
var where := Place.TABLE
var level := Q.FULL
var auto := true                           # may step down by itself
var now := DAY.duplicate()                 # the hour as it is drawn: the sea takes its colours from it
var bend := 0.0
var raining := 0.0
var focus := Vector3(0, -99, 0)            # the leader: what grows between it and the camera bows. Below -50: nobody
var fps := 0.0                        # pictures a second on an island, softly; 0 until one has been seen
var clock := 0.0                          # seconds; the water moves by it, here and in the shaders

var _sky: ShaderMaterial
var _painted := {}                         # the hour the sky was painted with
var _film: ColorRect
var _drops: MultiMeshInstance3D
var _slow := 0.0                           # seconds of late pictures, lately
var _calm := 4.0                           # seconds until it is judged again


static func shader(what: String) -> Shader:
	return load(SHADERS + what + ".gdshader")


## Every camera but the mirrored one must not see the mirror's own layer, or the shaders take it for the mirror.
static func plain_eye(cam: Camera3D) -> void:
	cam.cull_mask &= ~MIRROR_BIT


func setup(p_studio: Studio) -> void:
	studio = p_studio
	plain_eye(studio.rig.camera)
	studio.rig.camera.far = 900.0
	_sky = ShaderMaterial.new()
	_sky.shader = shader("sky")
	var e := studio.env
	e.sky = Sky.new()
	e.sky.sky_material = _sky
	e.sky.radiance_size = Sky.RADIANCE_SIZE_128
	e.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	e.background_energy_multiplier = 1.0
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_white = 5.0
	e.tonemap_exposure = 1.04
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.12
	e.adjustment_saturation = 1.20
	e.ssao_radius = 0.42
	e.ssao_intensity = 3.0
	e.ssao_power = 1.5
	e.ssao_light_affect = 0.30
	e.glow_bloom = 0.0
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_sky_affect = 0.0
	e.fog_light_energy = 1.0
	e.fog_depth_curve = 0.9
	studio.key.light_angular_distance = 0.0
	var m := studio.table.material_override as ShaderMaterial
	m.set_shader_parameter("paper", PAPER_IN)
	m.set_shader_parameter("gain", 1.0)
	RenderingServer.global_shader_parameter_set(&"look_shade", SHADE)
	# the film lies under every word and button
	var layer := CanvasLayer.new()
	layer.layer = -8
	add_child(layer)
	_film = ColorRect.new()
	_film.set_anchors_preset(Control.PRESET_FULL_RECT)
	_film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := ShaderMaterial.new()
	fm.shader = shader("film")
	fm.set_shader_parameter("paper", 0.030)
	fm.set_shader_parameter("grain", 0.015)
	fm.set_shader_parameter("edge", 0.10)
	_film.material = fm
	layer.add_child(_film)
	_make_rain()
	quality(level)
	place(Place.TABLE)


## Where we are. Call it again after somebody else has moved the lamp (the studio table does).
func place(p: Place) -> void:
	where = p
	_calm = 6.0
	var e := studio.env
	var k := studio.key
	studio.table.visible = p == Place.TABLE
	raining = 0.0
	_drops.visible = false
	k.light_angular_distance = 0.0
	k.shadow_blur = 1.8 if p == Place.LAND else 1.6
	k.directional_shadow_max_distance = {Place.TABLE: 24.0, Place.LAND: 40.0, Place.GLOBE: 12.0}[p]
	if p == Place.LAND:
		e.background_mode = Environment.BG_SKY
		e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		e.ambient_light_sky_contribution = 1.0
		e.fog_enabled = true
		curl(0.0)
		return
	now = DAY.duplicate()
	bend = 0.0
	k.rotation_degrees = Vector3(-46.0, -78.0, 0.0)
	e.fog_enabled = false
	_glob(&"look_clouds", 0.0)
	_glob(&"look_ember", 0.0)
	_glob(&"wet", 0.0)
	_glob(&"frost", 0.0)
	_glob(&"season", Vector4(1, 1, 1, 0))
	_lamp()
	_glob(&"look_clouds", 0.0)
	if p == Place.TABLE:
		e.background_mode = Environment.BG_COLOR
		e.background_color = PAPER_IN
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.90, 0.90, 0.94)
		e.ambient_light_energy = 0.50
	else:
		e.background_mode = Environment.BG_SKY
		e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		_sky.set_shader_parameter("ball", 1.0)


## dark 0 day .. 1 night; sun 0 rises .. 1 sets, 1 .. 2 through the night; heat 0..1 the eyes that see warmth;
## back: how many metres the camera is further away than usual.
func hour(dark: float, sun: float, heat: float, back := 0.0) -> void:
	if where != Place.LAND: return
	var gold := maxf(smoothstep(0.74, 1.0, sun), 1.0 - smoothstep(0.0, 0.20, sun)) if sun <= 1.0 else 0.0
	var low := maxf(smoothstep(0.0, 0.42, dark), gold)
	var night := smoothstep(0.50, 1.0, dark)
	now = _mix(_mix(DAY, DUSK, low), NIGHT, night)
	if raining > 0.0: now = _mix(now, _mix(now, RAIN, (1.0 - night) * (1.0 - 0.5 * low)), raining)
	if heat > 0.0: now = _mix(now, HEAT, heat)
	# the lamp goes over the land once a day; while it changes places with the moon it is nearly out
	var a := clampf(sun, 0.0, 1.0) * 2.0 - 1.0 if sun <= 1.0 else (1.0 if sun < 1.5 else -1.0)
	var day := Vector2(-(13.0 + 35.0 * (1.0 - a * a)), -78.0 - 34.0 * a)
	var moon := smoothstep(0.42, 0.62, dark)
	var at := day.lerp(Vector2(-38.0, -60.0), moon)
	studio.key.rotation_degrees = Vector3(at.x, at.y, 0.0)
	now.power = float(now.power) * (1.0 - 0.85 * sin(PI * moon))
	studio.key.directional_shadow_max_distance = 40.0 + back * 2.0
	studio.env.fog_depth_begin = 22.0 + back * 1.5
	studio.env.fog_depth_end = 420.0 + back * 3.0
	_lamp()


## rain 0..1 falling now, wet 0..1 how wet the clay is, season 0 spring .. 4 first frost.
func weather(rain: float, wet: float, season: int) -> void:
	raining = rain
	_drops.visible = rain > 0.01 and bend <= 0.0
	(_drops.material_override as ShaderMaterial).set_shader_parameter("rain", rain)
	_glob(&"wet", wet)
	_glob(&"frost", FROST if season == 4 else 0.0)
	_glob(&"season", SEASONS[clampi(season, 0, 4)])


## 0 flat .. 1 a ball: the sky loses its horizon and the planet hangs in front of it.
func curl(k: float) -> void:
	bend = k
	_sky.set_shader_parameter("ball", smoothstep(0.0, 0.45, k))


func quality(q: int) -> void:
	level = clampi(q, Q.LIGHT, Q.FULL) as Q
	_calm = 8.0
	var vp := get_viewport()
	RenderingServer.directional_shadow_atlas_set_size([2048, 2048, 4096][level], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][level])
	vp.msaa_3d = Viewport.MSAA_DISABLED if level == Q.LIGHT else Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if level == Q.LIGHT else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.scaling_3d_scale = 0.75 if level == Q.LIGHT else 1.0
	studio.env.ssao_enabled = level > Q.LIGHT
	studio.env.glow_enabled = level > Q.LIGHT
	changed.emit(level)


func _process(dt: float) -> void:
	clock += dt
	_glob(&"look_t", clock)
	_glob(&"look_sun", -studio.key.global_basis.z)
	_glob(&"look_eye", studio.rig.camera.global_position)
	_glob(&"look_me", focus if where == Place.LAND and bend <= 0.0 else Vector3(0, -99, 0))
	if _drops.visible: _drops.global_position = studio.rig.camera.global_position
	_judge(dt)


## Three seconds of pictures that come later than 45 a second, and it draws less. A single hitch does not count.
func _judge(dt: float) -> void:
	if where == Place.LAND and dt > 0.0 and DisplayServer.window_is_focused():
		fps = lerpf(fps, 1.0 / dt, minf(dt, 1.0)) if fps > 0.0 else 1.0 / dt
	_calm -= dt
	if _calm > 0.0 or not auto or level == Q.LIGHT or where != Place.LAND or not DisplayServer.window_is_focused():
		_slow = 0.0
		return
	_slow = _slow + minf(dt, 0.1) if dt > 1.0 / 45.0 else maxf(_slow - dt * 2.0, 0.0)
	if _slow > 3.0:
		quality(level - 1)
		stepped.emit(level)


# ------------------------------------------------------------------ inside

static func _glob(what: StringName, v: Variant) -> void:
	RenderingServer.global_shader_parameter_set(what, v)


static func _mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	if k <= 0.0: return a.duplicate()
	var out := a.duplicate()
	for q: String in b: out[q] = lerp(a[q], b[q], k)
	return out


## Lamp, air and sky as `now` says.
func _lamp() -> void:
	var e := studio.env
	studio.key.light_color = now.key
	studio.key.light_energy = now.power
	e.ambient_light_energy = now.ambient
	e.fog_light_color = now.fog
	e.fog_density = now.thick
	e.glow_intensity = now.glow
	e.glow_hdr_threshold = now.from
	e.adjustment_saturation = now.rich
	_glob(&"look_clouds", now.clouds)
	_glob(&"look_ember", now.ember)
	var h := (now.hor as Color).lerp(now.mid, 0.5).srgb_to_linear()
	_glob(&"look_sky", Vector3(h.r, h.g, h.b))
	if not _painted.is_empty() and not _moved(): return
	_painted = now.duplicate()
	for q: String in ["top", "mid", "hor", "low", "sun"]: _sky.set_shader_parameter(q + "_c", now[q])
	_sky.set_shader_parameter("stars", now.stars)


func _moved() -> bool:
	for q: String in ["top", "mid", "hor", "sun"]:
		var a: Color = _painted[q]
		var b: Color = now[q]
		if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > STEP: return true
	return absf(float(_painted.stars) - float(now.stars)) > 0.02


## Drops that fall round the camera. All of it happens in the shader.
func _make_rain() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = 900
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 900:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), r.randf(), r.randf()))
	_drops = MultiMeshInstance3D.new()
	_drops.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = shader("rain")
	_drops.material_override = m
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drops.custom_aabb = AABB(Vector3(-8, -5, -8), Vector3(16, 10, 16))
	_drops.visible = false
	add_child(_drops)
