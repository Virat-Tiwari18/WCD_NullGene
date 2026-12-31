class_name LeadCamera
extends Node
## The camera behind the leader. Close and low by default, pulled out with `zoom`, never under the ground.
## setup() once, step(dt) once a frame after the view has stepped.

signal glimpse_over
signal passed(what: String)                  # the flight over a new island: "egg", "over" (about to pass the barrier), "barrier", "you", then "home": it is behind the leader

const BACK := 1.55                           # behind the leader, metres at the world's scale
const UP := 0.85
const LOOK_UP := 0.35                        # the point it looks at, above and ahead of the leader
const LOOK_AHEAD := 0.8
const FOV := 52.0
const NEAR := 0.03
const PITCH_LOW := deg_to_rad(-10.0)
const PITCH_HIGH := deg_to_rad(55.0)
const FAR_PITCH := deg_to_rad(68.0)
const FAR_DIST := 45.0
const FLOOR := 0.18                          # never closer to the ground than this
const SEA_FLOOR := 0.45                      # nor this close to the water
const SWIM_BACK := 0.15                      # further back behind a swimmer
const SWIM_LOW := deg_to_rad(6.0)            # and never level with the water
const LOOK_NEAR := 0.15                      # pushed right in, it looks at the animal itself
const LIFT := 0.5                            # up this much when something pushes it right in
const CLOSE := 0.8                           # a hill never pulls it nearer to the head than this
const FOLLOW := 10.0                         # how fast it follows, a second
const FLY := 0.6                             # seconds to fly over to the next leader
const GLIDE := 0.8                           # seconds to glide to a glimpse and back
const PACK_BACK := 0.05                      # metres back for every animal
const NEST_BACK := 5.6                       # metres from the far nest when its egg opens
const AIR_UP := 4.0                          # how high the flight over a new island goes
const NEST_LOOK := 1.42                      # it looks at this height over the nest: the part that rises stays in the picture

var yaw := 0.0                               # 0 looks along -z
var pitch := atan2(UP - LOOK_UP, BACK + LOOK_AHEAD)       # positive looks down
var zoom: float:                             # 0 behind the leader, 1 far above; past 0.75 the planet curls
	get: return _zoom
	set(v):
		_zoom = clampf(v, 0.0, 1.0)
		_zoom_to = _zoom
var less_motion := false
var helps := false                           # for somebody who has never played: it turns by itself, and straight on leads to `toward`
var toward := Vector2.INF                    # the place the card at the top sends to
var planet: Node3D = null                    # if set, has set_curl(k, centre)

var cam: Camera3D
var view: WildView
var sim: WildSim = null
var input: WildInput = null

var _zoom := 0.0
var _zoom_to := 0.0
var _focus := Vector3.ZERO                   # the leader's place, followed softly
var _fly := 1.0
var _fly_from := Vector3.ZERO
var _body_id := 0
var _still := 9.0                            # seconds since the player turned the camera
var _reach := 1.0                            # part of the arm left when something is in the way
var _fov := FOV
var _shake := 0.0
var _over := 0.0                         # lifted by this much, to look over whoever stands in front of it
var _swim := 0.0
var _clock := 0.0
var _look_at: Node3D = null
var _glimpse_t := -1.0                       # below 0: none
var _glimpse_hold := 3.0
var _glimpse_pos := Vector3.ZERO
var _glimpse_turn := 0.0                     # how far round the animal it stands, so that no rock is in the way
var _held := 0.0                             # 0 behind the leader .. 1 in front of the nest
var _held_to := 0.0
var _held_nest := Vector3.ZERO
var _held_side := Vector3.BACK               # from the nest to the camera
var _held_t := 0.0
var _air_t := -1.0                           # below 0: no flight
var _air_len := 6.5
var _air_wait := 1.6
var _air_rate := 1.0
var _air_nest := Vector3.ZERO
var _air_over := Vector3.ZERO                # the middle of what lies across the island
var _air_said := 0


## `p_sim` gives pack size, night and running; `p_input` the mouse and the right stick. Left out, the ones set before are kept.
## Calling it again (after the table) snaps straight behind the leader.
func setup(p_cam: Camera3D, p_view: WildView, p_sim: WildSim = null, p_input: WildInput = null) -> void:
	cam = p_cam
	view = p_view
	if p_sim: sim = p_sim
	if p_input: input = p_input
	if sim == null: sim = view.sim
	cam.near = NEAR
	cam.fov = FOV
	_reach = 1.0
	_fly = 1.0
	var body: FleshBody = view.leader_body()
	if body:
		yaw = body.yaw
		_body_id = body.get_instance_id()
		_focus = body.at + Vector3(0, body.air, 0)
	step(0.0)


## Glide over to an animal, hold on it, glide back; glimpse_over when done.
func look_at_for(node: Node3D, seconds: float) -> void:
	if node == null:
		glimpse_over.emit()
		return
	_look_at = node
	_glimpse_t = 0.0
	_glimpse_turn = 0.0
	_glimpse_hold = seconds
	_glimpse_pos = node.global_position


## Glide to a place that shows the far nest, what comes out of its egg and everybody round it. let_go() glides back.
## Returns the direction from the nest to that place.
func behold(nest: Vector3) -> Vector2:
	_held_nest = nest
	_held_to = 1.0
	_held_t = 0.0
	var side := _focus - nest
	side.y = 0.0
	side = side.normalized() if side.length() > 0.1 else Vector3.BACK
	_held_side = side.rotated(Vector3.UP, deg_to_rad(24.0))
	for i in 14:                                       # a little beside the leader, or whatever side is free
		var turn := deg_to_rad(24.0 + 22.0 * floorf(i / 2.0)) * (1.0 if i % 2 == 0 else -1.0)
		var way := side.rotated(Vector3.UP, turn)
		if _clear(nest + Vector3.UP * NEST_LOOK, _held_spot(way)) >= 1.0:
			_held_side = way
			break
	return Vector2(_held_side.x, _held_side.z)


func let_go() -> void:
	_held_to = 0.0


## Shows a new island in one go: from the far egg backwards over the barrier to the pack. `wait` seconds stay on the egg.
func arrive(nest: Vector3, over: Vector3, seconds: float, wait: float) -> void:
	_air_nest = nest
	_air_over = over
	_air_len = seconds
	_air_wait = wait
	_air_rate = 1.0
	_air_said = 0
	_air_t = 0.0


func arriving() -> bool:
	return _air_t >= 0.0


## Somebody has seen enough: the rest of the way takes a moment.
func hurry() -> void:
	_air_rate = 6.0


func _flight(follow: Transform3D, dt: float) -> Transform3D:
	_air_t += dt * _air_rate
	var way := _air_nest - follow.origin
	way.y = 0.0
	way = way.normalized()
	var from := _air_nest - way * NEST_BACK
	from.y = maxf(_air_nest.y + 1.0, _floor(from) + 0.2)
	if _air_said == 0:
		_air_said = 1
		passed.emit("egg")
	var s := clampf((_air_t - _air_wait) / maxf(_air_len - _air_wait, 0.1), 0.0, 1.0)
	if less_motion: s = 0.0 if s < 1.0 else 1.0              # the picture of the nest, then the pack: no flight between them
	s = s * s * s * (s * (6.0 * s - 15.0) + 10.0)
	var p := from.lerp(follow.origin, s)
	p += way * 0.12 * minf(_air_t, _air_wait) * (0.0 if less_motion else 1.0 - s)      # it drifts towards the egg first
	p.y += AIR_UP * sin(PI * pow(s, 0.8))
	p.y = maxf(p.y, _floor(p) + 0.35 * sin(PI * s))
	if _air_said == 1 and ((p - _air_over).dot(way) < 2.5 or s >= 1.0 or less_motion):
		_air_said = 2
		passed.emit("over")
	if _air_said == 2 and ((p - _air_over).dot(way) < -2.5 or s >= 1.0):
		_air_said = 3
		passed.emit("barrier")
	if _air_said == 3 and s > 0.9:
		_air_said = 4
		passed.emit("you")
	if s >= 1.0:
		_air_t = -1.0
		passed.emit("home")
		return follow
	# it looks the way it came from, at the ground some metres ahead, so the barrier slides through the picture with the egg behind it
	var at := p + way * lerpf(NEST_BACK, 6.5, minf(s * 3.0, 1.0))
	at.y = lerpf(_air_nest.y + 0.95, _ground(at) + 0.3, smoothstep(0.0, 0.35, s))
	var t := Transform3D(Basis(), p).looking_at(at, Vector3.UP)
	return t.interpolate_with(follow, smoothstep(0.7, 1.0, s))


func _held_spot(side: Vector3) -> Vector3:
	var p := _held_nest + side * NEST_BACK
	p.y = maxf(_held_nest.y + 1.15, _floor(p) + 0.2)
	return p


## A knock. 1 is a hard one. Nothing with less motion.
func shake(amount: float) -> void:
	if not less_motion: _shake = maxf(_shake, amount)


func step(dt: float) -> void:
	if cam == null: return
	_clock += dt
	if input:
		var turn := input.take_look(dt) if _air_t < 0.0 else input.take_look(dt) * 0.0
		if turn.length() > (0.003 if helps else 0.0005): _still = 0.0      # a hand that only rests on the mouse is not steering
		yaw = wrapf(yaw + turn.x, -PI, PI)
		pitch = clampf(pitch + turn.y, PITCH_LOW, PITCH_HIGH)
		_zoom_to = clampf(_zoom_to + input.take_zoom(dt), 0.0, 1.0)
	_still += dt
	_zoom = lerpf(_zoom, _zoom_to, 1.0 - exp(-7.0 * dt))

	var body: FleshBody = view.leader_body()
	if body:
		_follow(body, dt)
		_swing(body.vel, dt)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))

	var far := smoothstep(0.0, 0.75, _zoom)
	var arm := Vector2(BACK + LOOK_AHEAD, UP - LOOK_UP).length()
	arm += PACK_BACK * _pack_size()
	arm *= 1.0 - 0.10 * (sim.dark if sim else 0.0)
	_swim = lerpf(_swim, body.swim if body else 0.0, 1.0 - exp(-2.5 * dt))
	arm *= 1.0 + SWIM_BACK * _swim
	arm = lerpf(arm, FAR_DIST, _zoom * _zoom)
	var tip := lerpf(maxf(pitch, lerpf(PITCH_LOW, SWIM_LOW, _swim)), FAR_PITCH, far)
	var ahead := lerpf(LOOK_AHEAD, 0.2, smoothstep(deg_to_rad(12.0), PITCH_HIGH, pitch)) * (1.0 - smoothstep(0.0, 0.5, _zoom))
	var pivot := _focus + Vector3.UP * (LOOK_UP - 9.0 * smoothstep(0.75, 1.0, _zoom)) + fwd * ahead
	var at := pivot - fwd * cos(tip) * arm + Vector3.UP * sin(tip) * arm

	# the way to the leader's own head, not to the point ahead: pulled in, it must stay behind the animal
	var head := _focus + Vector3.UP * LOOK_UP
	var reach := _clear(head, at) if _zoom < 0.5 else 1.0
	_reach = reach if dt <= 0.0 else lerpf(_reach, reach, 1.0 - exp(-(18.0 if reach < _reach else 3.0) * dt))
	at = head.lerp(at, _reach)
	at.y += (1.0 - _reach) * LIFT                  # close up it looks over the animal, not into its back
	at = _outside(at)
	var over := _in_the_way(at) if _zoom < 0.5 else 0.0
	_over = over if dt <= 0.0 else lerpf(_over, over, 1.0 - exp(-(6.0 if over > _over else 2.0) * dt))
	at.y += _over
	at.y = maxf(at.y, _floor(at))

	_shake = _shake * exp(-6.0 * dt) if _shake > 0.002 else 0.0
	var knock := Vector3(sin(_clock * 71.0), sin(_clock * 53.0 + 1.0), 0.0) * _shake * 0.05

	var running := false
	if body:
		var fast := sim.leader.kin.speed * 1.2 if sim and sim.leader else 2.0
		running = body.vel.length() > fast
	_fov = lerpf(_fov, FOV + ((2.0 if less_motion else 4.0) if running else 0.0), 1.0 - exp(-6.0 * dt))
	cam.fov = _fov
	cam.near = NEAR if _zoom < 0.5 else 0.5

	# pulled in, it looks nearer too, or the leader would drop out of the picture
	var t := Transform3D(Basis(), at + knock).looking_at((_focus + Vector3.UP * LOOK_NEAR).lerp(pivot, _reach) + knock, Vector3.UP)
	if _glimpse_t >= 0.0: t = _glimpse(t, dt)
	_held = move_toward(_held, _held_to, dt / (1.5 if _held_to > 0.0 else 2.2))
	if _held > 0.0:
		_held_t += dt
		var side := _held_side.rotated(Vector3.UP, 0.0 if less_motion else 0.035 * _held_t)      # it goes on drifting round a little
		var close := Transform3D(Basis(), _held_spot(side) + knock).looking_at(_held_nest + Vector3.UP * NEST_LOOK + knock, Vector3.UP)
		t = t.interpolate_with(close, smoothstep(0.0, 1.0, _held))
		t.origin.y = maxf(t.origin.y, _floor(t.origin))
	if _air_t >= 0.0: t = _flight(t, dt)
	cam.global_transform = t
	if planet: planet.call("set_curl", smoothstep(0.75, 1.0, _zoom), _focus)


func _follow(body: FleshBody, dt: float) -> void:
	var to := body.at + Vector3(0, body.air, 0)
	if body.get_instance_id() != _body_id:
		_body_id = body.get_instance_id()
		_fly_from = _focus
		_fly = 0.0
	if _fly < 1.0:
		_fly = minf(_fly + dt / FLY, 1.0)
		_focus = _fly_from.lerp(to, smoothstep(0.0, 1.0, _fly))
	else:
		_focus = to if dt <= 0.0 else _focus.lerp(to, 1.0 - exp(-FOLLOW * dt))


## Walking with the mouse left alone brings the camera slowly round behind. Walking towards it does not spin it.
func _swing(vel: Vector2, dt: float) -> void:
	if helps:
		_lead(vel, dt)
		return
	if _still < 2.0 or vel.length() < 0.3: return
	var diff := wrapf(atan2(-vel.x, -vel.y) - yaw, -PI, PI)
	var rate := 1.1 * clampf(cos(diff) + 0.35, 0.0, 1.0) * (0.5 if less_motion else 1.0)
	yaw = wrapf(yaw + diff * (1.0 - exp(-rate * dt)), -PI, PI)


## The same for somebody who has never steered a camera: sooner, and holding W is enough to get to the arrow. A hand on the mouse always wins.
func _lead(vel: Vector2, dt: float) -> void:
	if _still < 0.8: return
	pitch = lerpf(pitch, atan2(UP - LOOK_UP, BACK + LOOK_AHEAD), 1.0 - exp(-0.8 * dt))      # looking at the sky or the ground does not last
	if vel.length() < 0.25: return
	var ease_in := smoothstep(0.8, 1.5, _still) * (0.6 if less_motion else 1.0)
	if input and input.straight_on():
		if not toward.is_finite(): return
		var to := toward - Vector2(_focus.x, _focus.z)
		if to.length() < 0.6: return
		var off := wrapf(atan2(-to.x, -to.y) - yaw, -PI, PI)
		var most := lerpf(1.0, 2.4, smoothstep(0.7, 1.8, absf(off)))      # behind you: round quickly, or you walk away from it
		var past := to - vel * dt                 # the place swings round you as you walk by. Without this you would circle a berry close by for ever
		var swing := clampf(wrapf(atan2(-past.x, -past.y) - atan2(-to.x, -to.y), -PI, PI), -3.0 * dt, 3.0 * dt)
		yaw = wrapf(yaw + clampf(off * 1.6, -most, most) * ease_in * dt + swing * smoothstep(0.8, 1.5, _still), -PI, PI)
		return
	var diff := wrapf(atan2(-vel.x, -vel.y) - yaw, -PI, PI)
	yaw = wrapf(yaw + diff * (1.0 - exp(-1.7 * ease_in * clampf(cos(diff) + 0.35, 0.0, 1.0) * dt)), -PI, PI)


func _pack_size() -> int:
	if sim == null: return 0
	var n := 0
	for b in sim.beasts:
		if b.role == WildSim.Role.PACK and b.do != WildSim.Do.DEAD and b.do != WildSim.Do.OLD: n += 1
	return n


## The land, or the water where there is no land.
func _ground(p: Vector3) -> float:
	var h: float = view.ground_at(Vector2(p.x, p.z))
	return maxf(h, Sea.LEVEL) if _over_sea(p) > 0.0 else h


## The lowest the camera may be here.
func _floor(p: Vector3) -> float:
	return _ground(p) + lerpf(FLOOR, SEA_FLOOR, _over_sea(p))


## 0 over land .. 1 over the water.
func _over_sea(p: Vector3) -> float:
	var sea: Sea = view.sim.isl.sea if view and view.sim else null
	return smoothstep(-0.3, 0.7, sea.beyond(Vector2(p.x, p.z))) if sea else 0.0


## How much of the way from the leader's head to the camera is free of hill and boulder. Ten samples. Never closer than CLOSE.
func _clear(from: Vector3, to: Vector3) -> float:
	for i in range(1, 11):
		var p := from.lerp(to, i / 10.0)
		var floor_y := _floor(p) if i == 10 else _ground(p) + 0.06
		var hit := p.y < floor_y
		if sim and not hit:
			for q in sim.isl.boulders:
				if Vector2(p.x - q.x, p.z - q.y).length_squared() < q.z * q.z and p.y < _ground(Vector3(q.x, 0, q.y)) + q.z * 1.45:      # they stand higher than they are wide
					hit = true
					break
		if hit: return clampf(maxf((i - 1) / 10.0, CLOSE / maxf(from.distance_to(to), 0.1)), 0.0, 1.0)
	return 1.0


## One of the pack right in front of the camera would fill the picture: how much higher it has to be to look over that one.
func _in_the_way(p: Vector3) -> float:
	if sim == null: return 0.0
	var most := 0.0
	for b in sim.beasts:
		if b == sim.leader or not b.alive(): continue
		var d := Vector2(p.x, p.z).distance_to(b.pos)
		if d > 1.8: continue
		var body: FleshBody = view.body_of(b.id)
		if body == null or body.flesh == null: continue
		var half := maxf(body.flesh.box.size.x, body.flesh.box.size.z) * 0.5 * body.size
		var near := 1.0 - smoothstep(half + 0.15, half + 0.7, d)
		most = maxf(most, near * (body.at.y + body.air + body.flesh.box.end.y * body.size + 0.25 - p.y))
	return clampf(most, 0.0, 1.3)


## Never inside a boulder, nor so near that one fills the picture: whatever is in there comes out by the shortest way.
func _outside(p: Vector3) -> Vector3:
	if sim == null: return p
	for q in sim.isl.boulders:
		var foot := Vector3(q.x, _ground(Vector3(q.x, 0, q.y)), q.y)
		var d := (p - foot) / Vector3(1.0, 1.45, 1.0)
		var r := q.z * 1.12 + 0.3
		if d.length_squared() < r * r: p = foot + d.normalized() * r * Vector3(1.0, 1.45, 1.0)
	return p


func _glimpse(follow: Transform3D, dt: float) -> Transform3D:
	_glimpse_t += dt
	if is_instance_valid(_look_at): _glimpse_pos = _look_at.global_position
	elif _glimpse_t < GLIDE + _glimpse_hold:
		_glimpse_hold = maxf(_glimpse_t - GLIDE, 0.0)      # it is gone: turn back now
	var total := GLIDE * 2.0 + _glimpse_hold
	if _glimpse_t >= total:
		_glimpse_t = -1.0
		_look_at = null
		glimpse_over.emit()
		return follow
	var k := smoothstep(0.0, 1.0, clampf(minf(_glimpse_t, total - _glimpse_t) / GLIDE, 0.0, 1.0))
	var aim := _glimpse_pos + Vector3.UP * 0.22
	var side := follow.origin - aim
	side.y = 0.0
	side = side.normalized() if side.length() > 0.1 else Vector3.BACK
	if _glimpse_t < GLIDE * 0.5 or not _sees(aim, _glimpse_spot(aim, side, _glimpse_turn)):
		for i in 12:                                   # 0, 30, -30, 60 ... degrees
			var turn := deg_to_rad(30.0) * ceilf(i / 2.0) * (1.0 if i % 2 == 1 else -1.0)
			if _sees(aim, _glimpse_spot(aim, side, turn)):
				_glimpse_turn = turn
				break
	var spot := _glimpse_spot(aim, side, _glimpse_turn)
	var close := Transform3D(Basis(), spot).looking_at(aim, Vector3.UP)
	var out := follow.interpolate_with(close, k)
	out.origin.y += sin(PI * k) * (0.3 if less_motion else 0.6)   # over the hills on the way
	out.origin.y = maxf(out.origin.y, _floor(out.origin))
	return out


## No hill, boulder or far nest between the two.
func _sees(aim: Vector3, spot: Vector3) -> bool:
	if sim:
		for i in range(1, 6):
			var p := aim.lerp(spot, i / 5.0)
			if Vector2(p.x, p.z).distance_to(sim.isl.goal) < 1.9: return false
	return _clear(aim, spot) >= 1.0


func _glimpse_spot(aim: Vector3, side: Vector3, turn: float) -> Vector3:
	var spot := aim + side.rotated(Vector3.UP, turn) * 1.5 + Vector3.UP * 0.55
	spot.y = maxf(spot.y, _floor(spot))
	return spot
