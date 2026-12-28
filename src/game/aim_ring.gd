class_name AimRing
extends MeshInstance3D
## A plain dashed ring on the ground, 1.1 m from the middle to the line. It follows the cursor while the whistle is being aimed,
## one more stays where the herd was called, and a smaller one lies under the animal that was chosen on the result. Every vertex is lifted to the ground under it, so it reads on a slope too.

const RADIUS := 1.1
const MOVE := 0.15                       # the ring is rebuilt only when the point has moved this far
const LIFT := 0.06

var at := Vector2.INF
var radius := RADIUS                      # set before setup()
var pulse := true                        # the ink breathes a little; with less motion it does not

var _view: IslandView
var _flat: ArrayMesh
var _mats: Array[StandardMaterial3D] = []
var _t := 0.0
var _since := 0.0


func setup(p_view: IslandView) -> void:
	_view = p_view
	transform = p_view.transform
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pts: Array[Vector2] = []
	for k in 48:
		pts.append(Vector2.from_angle(TAU * k / 48.0) * radius)
	_flat = IslandView.dashed_loop(pts, 0.45)
	_mats = IslandView.dress_dashes(_flat, true)
	visible = false


## Put the ring at `p` (island coordinates) and lay it over the ground there.
func put(p: Vector2) -> void:
	at = p
	_drape()
	visible = true


## Follow the cursor: `p` is where the ray hit the land, or INF when it is off the island.
func follow(p: Vector2) -> void:
	if not p.is_finite():
		visible = false
		at = Vector2.INF
		return
	if not visible or not at.is_finite() or at.distance_to(p) > MOVE:
		put(p)


func hide_ring() -> void:
	visible = false
	at = Vector2.INF


## Call every frame: the breathing, and for a ring that stays, a new draping now and then (the land rises as it is seen).
func update(dt: float, relay := false) -> void:
	_t += dt
	_since += dt
	if relay and visible and at.is_finite() and _since > 0.3:
		_drape()
	if _mats.size() > 1:
		_mats[1].albedo_color.a = 0.8 + 0.2 * sin(_t * 4.0) if pulse else 1.0


func _drape() -> void:
	_since = 0.0
	var base := _view.ground(at)
	position = Vector3(at.x, base + LIFT, at.y)
	var out := ArrayMesh.new()
	for s in _flat.get_surface_count():
		var arr := _flat.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for k in v.size():
			v[k].y += _view.ground(at + Vector2(v[k].x, v[k].z)) - base
		arr[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(s, _mats[s])
	mesh = out
