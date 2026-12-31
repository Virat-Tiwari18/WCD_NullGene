class_name Prints
extends Node3D
## Footprints: the last hundred steps, pressed into the clay of the land and rubbed out by the wind. Only the land takes them
## (layer 4), and only while it is flat: a decal does not bend with the planet.

const LAYER := 4
const MANY := 100
const LASTS := 22.0                        # seconds until one is gone

static var _paw: Array[Texture2D] = []     # the ink and the slope of one foot

var _pool: Array[Decal] = []
var _age := PackedFloat32Array()
var _next := 0


## Safe on a worker, once.
static func bake() -> void:
	if not _paw.is_empty(): return
	var n := 96
	var bump := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var ink := Image.create_empty(n, n, true, Image.FORMAT_RGBA8)
	var pads: Array[Vector4] = [Vector4(0.50, 0.62, 0.23, 0.18), Vector4(0.27, 0.34, 0.095, 0.12), Vector4(0.50, 0.25, 0.10, 0.125), Vector4(0.73, 0.34, 0.095, 0.12)]
	for y in n:
		for x in n:
			var p := Vector2((x + 0.5) / n, (y + 0.5) / n)
			var deep := 0.0
			var rim := 0.0
			for q in pads:
				var d := Vector2((p.x - q.x) / q.z, (p.y - q.y) / q.w).length()
				deep = maxf(deep, 1.0 - smoothstep(0.70, 1.05, d))
				rim = maxf(rim, exp(-pow((d - 1.22) / 0.16, 2.0)))
			rim *= 1.0 - deep
			var h := 0.5 - 0.42 * deep + 0.20 * rim
			bump.set_pixel(x, y, Color(h, h, h, 1))
			ink.set_pixel(x, y, Color(0.16, 0.10, 0.07, 0.62 * deep))
	bump.bump_map_to_normal_map(5.0)
	bump.generate_mipmaps(true)
	ink.generate_mipmaps()
	_paw = [ImageTexture.create_from_image(ink), ImageTexture.create_from_image(bump)]


func _ready() -> void:
	bake()
	_age.resize(MANY)
	_age.fill(LASTS)
	for i in MANY:
		var d := Decal.new()
		d.texture_albedo = _paw[0]
		d.texture_normal = _paw[1]
		d.albedo_mix = 0.55
		d.cull_mask = LAYER
		d.visible = false
		add_child(d)
		_pool.append(d)


## A foot has landed at `at`, the animal looking along yaw. wide: the foot in metres.
func press(at: Vector3, yaw: float, wide: float, deep := 1.0) -> void:
	var d := _pool[_next]
	_age[_next] = LASTS * (1.0 - clampf(deep, 0.3, 1.0))
	_next = (_next + 1) % MANY
	d.size = Vector3(wide, 0.30, wide)
	d.global_position = at
	d.rotation.y = yaw


## wet: rain wipes them away faster. flat: false while the land curls up.
func step(dt: float, wet: float, flat: bool) -> void:
	visible = flat
	for i in MANY:
		if _age[i] >= LASTS: continue
		_age[i] += dt * (1.0 + 1.5 * wet)
		var left := 1.0 - _age[i] / LASTS
		_pool[i].visible = left > 0.0
		_pool[i].modulate.a = smoothstep(0.0, 0.5, left)
