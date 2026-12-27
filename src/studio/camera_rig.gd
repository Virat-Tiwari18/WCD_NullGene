class_name CameraRig
extends Node3D
## Orbit camera for the diorama. Drag with the right or middle mouse button, wheel to zoom.
## A long lens (field of view 28) for the model look. `frame` moves it somewhere in one smooth glide.

const FOV := 28.0

var camera: Camera3D
var key: DirectionalLight3D        # its shadow range follows the camera, see _apply
var locked := false

var target := Vector3.ZERO        # what we look at (smoothed)
var yaw := deg_to_rad(-24.0)      # radians
var pitch := deg_to_rad(38.0)
var dist := 70.0

var _target_g := Vector3.ZERO     # goals the smoothing runs towards
var _yaw_g := deg_to_rad(-24.0)
var _pitch_g := deg_to_rad(38.0)
var _dist_g := 70.0
var _dist_min := 18.0
var _dist_max := 110.0
var _tween: Tween
var smooth := 9.0
var drag_speed := 0.0055
var zoom_step := 1.10


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 1.0
	camera.far = 600.0
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.current = true
	add_child(camera)
	_apply()


## Where the camera sits when `size` metres should fit across the width of the screen.
func fit_distance(size: float) -> float:
	var aspect := 16.0 / 9.0
	var vp := get_viewport()
	if vp:
		var r := vp.get_visible_rect().size
		if r.y > 0.0:
			aspect = minf(r.x / r.y, 16.0 / 9.0)      # a wider screen shows more at the sides, it does not cut off the top
	var half_v := tan(deg_to_rad(FOV) * 0.5)
	var half_h := half_v * aspect
	return size * 0.5 / half_h


## Glide to a view: centre of interest, how many metres should fit across the screen width, yaw and pitch in degrees.
func frame(centre: Vector3, size: float, p_yaw: float, p_pitch: float, time := 0.8) -> void:
	var d := fit_distance(size)
	_dist_min = d * 0.22
	_dist_max = d * 1.45
	var ty := deg_to_rad(p_yaw)
	var tp := deg_to_rad(clampf(p_pitch, 8.0, 85.0))
	if _tween:
		_tween.kill()
	if time <= 0.0:
		target = centre; yaw = ty; pitch = tp; dist = d
		_target_g = centre; _yaw_g = ty; _pitch_g = tp; _dist_g = d
		_apply()
		return
	var from_t := _target_g
	var from_y := _yaw_g
	var from_p := _pitch_g
	var from_d := _dist_g
	var dy := wrapf(ty - from_y, -PI, PI)
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(func(k: float) -> void:
		_target_g = from_t.lerp(centre, k)
		_yaw_g = from_y + dy * k
		_pitch_g = lerpf(from_p, tp, k)
		_dist_g = lerpf(from_d, d, k), 0.0, 1.0, time)


func _unhandled_input(event: InputEvent) -> void:
	if locked:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			_yaw_g -= mm.relative.x * drag_speed
			_pitch_g = clampf(_pitch_g + mm.relative.y * drag_speed, deg_to_rad(10.0), deg_to_rad(82.0))
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist_g = clampf(_dist_g / zoom_step, _dist_min, _dist_max)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist_g = clampf(_dist_g * zoom_step, _dist_min, _dist_max)


func _process(delta: float) -> void:
	var k := 1.0 - exp(-smooth * delta)
	target = target.lerp(_target_g, k)
	yaw = lerp_angle(yaw, _yaw_g, k)
	pitch = lerpf(pitch, _pitch_g, k)
	dist = lerpf(dist, _dist_g, k)
	_apply()


func _apply() -> void:
	if camera == null:
		return
	var dir := Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
	camera.global_position = target + dir * dist
	camera.look_at(target, Vector3.UP)
	camera.near = clampf(dist * 0.1, 0.05, 1.0)
	# One shadow map covers everything up to this distance. Close to a creature it must be short, or each shadow texel
	# is centimetres wide and the clay looks speckled.
	if key:
		key.directional_shadow_max_distance = clampf(dist * 1.8 + 12.0, 12.0, 140.0)
