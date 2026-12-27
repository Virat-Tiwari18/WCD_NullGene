class_name ClayJoin
extends RefCounted
## One place where a part meets the body: the collar, the neck that stretches, the snap, the healing, the fusing.
## It only works out numbers. CreatureView hands `ball` to the body shader and `neck` to a tube, so nothing is rebuilt.
## Everything is in body space. Lengths in metres.

enum Mode { FULL, COLLAR }          # COLLAR: no neck and no reaching, for less motion or if FULL misbehaves
enum Phase { OFF, ON, HELD, HEAL }  # HELD: in the player's hand (or in the air), joined or not

const SNAP := 0.55                  # the neck gives at this length
const REACH := 0.26                 # surfaces start to reach for each other here

static var mode := Mode.FULL

var phase := Phase.ON
var thick := 0.075                  # collar radius at rest: about .95 of the limb's root radius
var anchor := Vector3.ZERO          # point on the skin
var out := Vector3.UP               # skin normal there
var joined := true                  # a neck connects part and body
var away := Vector3.ZERO            # where the part's root is, relative to the anchor

var ball := Vector4.ZERO            # for BodyField.joint and the body shader
var neck_on := false
var neck: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO] # p0, p1, p2 with radii
var how := Vector4(0.14, 1.0, 0.0, 0.0) # for the tube shader: fuse, taffy, cut from, cut to
var stub_on := false                # after the snap: the piece of neck left on the part
var stub_how := Vector4(0.0, 1.0, 0.0, 0.0)

var _t := 0.0                       # seconds since the last snap or join
var _r := 0.075                     # collar radius now
var _rv := 0.0
var _lean := Vector3.ZERO           # how far the collar has moved off its seat, eased
var _cut: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var snapped_now := false            # true for one tick: play sfx_pull, kick the body wobble
var joined_now := false             # true for one tick: play sfx_press, kick the body wobble


func rest() -> void:
	phase = Phase.ON
	joined = true
	away = Vector3.ZERO
	_r = thick
	_rv = 0.0
	_lean = Vector3.ZERO
	_t = 9.0


func take(connected: bool) -> void:
	phase = Phase.HELD
	joined = connected
	_t = 9.0


func let_go(on: bool) -> void:
	# on: pressed into the skin. off: dropped, the body heals
	phase = Phase.ON if on else Phase.HEAL


## Call every frame, also at rest. `offset` is how far the part's root is from the anchor.
func tick(dt: float, offset: Vector3) -> void:
	snapped_now = false
	joined_now = false
	away = offset if phase == Phase.HELD else away.lerp(Vector3.ZERO, 1.0 - exp(-dt * 16.0))
	_t += dt
	var far := away.length()
	var want := thick
	var bulge := 0.0
	if phase == Phase.HELD:
		if joined and far > SNAP:
			joined = false
			snapped_now = true
			_t = 0.0
			_cut = neck.duplicate()
		elif not joined and far < 0.06 and _t > 0.25:
			joined = true
			joined_now = true
			_rv += 1.2 # swells past its size, then settles
	if phase == Phase.HEAL or phase == Phase.OFF: want = 0.0
	elif phase == Phase.HELD:
		if joined:
			# clay is drawn out: the collar leans after the part and gets thinner
			var s := clampf(far / SNAP, 0.0, 1.0)
			want = thick * (1.0 - 0.25 * s)
			bulge = 0.10 * sin(minf(s * 1.4, 1.0) * PI * 0.5) * s
		else:
			# not touching yet: the skin rises to meet it
			var s := 1.0 - clampf(far / REACH, 0.0, 1.0)
			want = thick * s * s if mode == Mode.FULL else 0.0
			bulge = 0.09 * s * s if mode == Mode.FULL else 0.0
	# springy radius: a snap or a join makes the skin ring once or twice
	_rv += ((want - _r) * 260.0 - _rv * 18.0) * minf(dt, 0.033)
	_r = maxf(0.0, _r + _rv * minf(dt, 0.033))
	if phase == Phase.HEAL and _r < 0.004 and absf(_rv) < 0.05: phase = Phase.OFF
	var lean := away.normalized() if far > 0.001 else out
	_lean = _lean.lerp(lean * bulge, 1.0 - exp(-dt * 26.0))
	var sit := anchor - out * 0.02 + _lean
	ball = Vector4(sit.x, sit.y, sit.z, _r if phase != Phase.OFF else 0.0)

	# the neck itself
	neck_on = mode == Mode.FULL and phase != Phase.OFF and joined and far > 0.03
	stub_on = false
	if neck_on:
		var s := clampf(far / SNAP, 0.0, 1.0)
		var root := anchor - out * 0.06
		var tip := anchor + away
		var mid := (root + tip) * 0.5 + Vector3(0.0, -0.05 * s, 0.0)
		var waist := lerpf(thick, 0.011, pow(s, 0.7))
		neck[0] = Vector4(root.x, root.y, root.z, thick * 1.12)
		neck[1] = Vector4(mid.x, mid.y, mid.z, waist)
		neck[2] = Vector4(tip.x, tip.y, tip.z, thick)
		how = Vector4(0.14, 1.0, 0.0, 0.0)
	elif mode == Mode.FULL and _t < 0.22 and not joined:
		# snapped: both ends curl back into the clay they came from
		var k := _t / 0.22
		k = 1.0 - pow(1.0 - k, 3.0)
		neck_on = true
		stub_on = true
		for i in 3: neck[i] = _cut[i]
		var tip := anchor + away
		neck[2] = Vector4(tip.x, tip.y, tip.z, _cut[2].w)
		how = Vector4(0.14, 1.0, 0.0, maxf(0.01, 0.5 * (1.0 - k)))
		stub_how = Vector4(0.0, 1.0, minf(0.99, 1.0 - 0.5 * (1.0 - k)), 1.0)
