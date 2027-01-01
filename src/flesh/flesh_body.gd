class_name FleshBody
extends Node3D
## One animal: a baked Flesh with its bones moved every frame. Nothing is a recorded animation: feet are planted on the ground and stepped by the
## distance walked, knees and elbows follow, tails and feelers trail behind. Works for any number of legs, also none (then it hops).
## The view sets `at`, `yaw`, `vel` and the moods, then calls step(dt).

const FIDGETS := {                    # seconds, weight
	"ear": [0.42, 3.0], "tail": [0.8, 2.0], "tilt": [0.9, 2.0], "wings": [1.1, 1.5],
	"shiver": [0.5, 1.0], "scratch": [0.7, 1.5], "yawn": [1.2, 1.0]}

var flesh: Flesh
var skel: Skeleton3D
var mi: MeshInstance3D
var size := 0.4                      # metres per unit of the body

# what the view tells it
var at := Vector3.ZERO               # the point of ground it stands over, metres
var yaw := 0.0                       # 0 looks along -z
var vel := Vector2.ZERO              # metres a second, world x and z
var air := 0.0                       # metres above the ground (jumping, gliding)
var ground: Callable                 # (x, z) -> height; empty = flat at `at`
var crouch := 0.0
var teeter := 0.0                    # 1 while it sways on the rim of a hole: the body leans back
var roll := 0.0                      # 1 while it rolls as a ball: it winds up, curls, turns over and settles
var dig := 0.0                       # 1 while nose and hands are in the ground
var skim := 0.0                      # 1 while it is out of the water in one piece: long, fins folded
var perk := 0.0                      # 1 with the ears turned forward
var swim := 0.0
var glide := 0.0
var asleep := 0.0
var scared := 0.0
var angry := 0.0
var pant := 0.0
var chew := 0.0                      # 1 while eating
var gape := 0.0                      # mouth held open
var look := Vector3.INF              # a place in the world it looks at
var hold := 0.0                      # hands held up in front of the mouth
var wag := 0.0
var limp := 0.0                      # 1 = no strength left: melts to the ground
var less_motion := false
var wade := 0.0                      # 0 dry .. 1 as deep as it can stand
var on_step := Callable()            # (world place, limb index, strength) when a foot lands
var on_shake := Callable()           # (world place of the back) once in the middle of a shake

var phase := 0.0
var time := 0.0
var _bob := 0.0
var _squash := 1.0
var _squash_v := 0.0
var _turn := 0.0
var _yaw_was := 0.0
var _vel_was := Vector2.ZERO
var _acc := Vector2.ZERO
var _pitch := 0.0
var _roll := 0.0
var _slope := Vector2.ZERO           # how the ground lies under it: tip and roll
var _lie := Basis()                  # the same as a turn, for the soles
var _tilt := 1.0                     # how much of the slope the body takes: all of it, less when it stands on one pair of legs
var _drop := 0.0                     # lowered by this much, so that the feet downhill reach the ground
var _lean := 0.0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _blink := 0.0
var _next_blink := 1.5
var _gape := 0.0
var _voice := 0.0
var _voice_len := 0.0
var _sp: Array[Transform3D] = []
var _feet: Array[Dictionary] = []    # legs, and arms that walk
var _hands: Array[Dictionary] = []
var _chains: Array[Dictionary] = []
var _wing := 0.0
var _fresh := true
var _seed := 0.0
# a bite: crouch and draw the head back, fly stretched with the jaws wide, snap, spring back
const BITE_WIND := 0.06
const BITE_SNAP := 0.24
const BITE_END := 0.44
var _bite_t := -1.0
var _curl := 0.0                     # how far it has rolled up
var _spin := 0.0                     # the turn of the ball
var _rolling := false
var _pluck_t := -1.0                 # a hand going back to the spikes
var _dug := 0.0
var _perked := 0.0
var _skimmed := 0.0
var _lunge := 0.0                    # the front of the body: ahead above 0, drawn back below
var _long := 1.0                     # stretched along the way
var _arc := 0.0                      # off the ground, metres
var _open := 0.0                     # the jaws
var _tip := 0.0                      # the whole body nose down (below 0) or nose up
var _sway := 0.0
# one mouthful: down to the food, jaws wide, shut, and the gulp that runs through the body
const MUNCH := 0.52
var _munch_t := -1.0
var _dip := 0.0
var _gulped := false

# the flinch: offsets are world directions in body units, so that a turning body keeps them
var _f_t := -1.0
var _f_hard := 0.0
var _f_h := 0.0
var _f_from := Vector2.ZERO
var _f_p := Vector2.ZERO
var _f_r := Vector2.ZERO
var _f_p0 := Vector2.ZERO
var _f_r0 := Vector2.ZERO
var _shove := Vector3.ZERO           # what a blow does to ears and tail

# small things nobody asked for
var _fid := ""
var _fid_t := 0.0
var _fid_d := 1.0
var _fid_w := 1.0                    # fades a fidget out when the animal has to move on
var _fid_i := 0                      # which ear or foot
var _idle := 3.0

var _shake_t := -1.0
var _land_t := -1.0
var _land_a := 0.0
var _land_from := 0.0
var _land_c := 0.0

var _goal := Vector2.ZERO            # where the head wants to point (yaw, pitch)
var _head_v := Vector2.ZERO
var _paddle := 0.0
var _beat := 0.0                     # the tail in water
var _flap := 0.0
var _fly := 0.0
var _gl := 0.0
var _hop_p := 0.0

var _back := 0.3                     # how high the back is above the middle of the body
var _belly := 0.3                    # how low the belly is under it
var _tail_n := 0
var _ears: Array[int] = []           # chains that are ears
var _hind: Array[int] = []           # the two rearmost feet, of an animal with four or more


static func materials(looks: Looks, shock := false) -> Array[ShaderMaterial]:
	var m := ShaderMaterial.new()
	m.shader = Look.shader("flesh")
	m.set_shader_parameter("tex_clay", load("res://assets/textures/tex_clay.png"))
	var e := ShaderMaterial.new()
	e.shader = Look.shader("eye")
	var out: Array[ShaderMaterial] = [m, e]
	paint(out, looks, shock)
	return out


## The flat strong colour of fresh modelling clay.
static func vivid(c: Color) -> Color:
	return Color.from_hsv(c.h, clampf(c.s * 1.18 + 0.03, 0.0, 0.92), clampf(c.v * 0.97, 0.0, 1.0)) if c.s > 0.12 else c


static func paint(mats: Array[ShaderMaterial], looks: Looks, shock := false) -> void:
	var m := mats[0]
	m.set_shader_parameter("base_colour", vivid(looks.base))
	m.set_shader_parameter("second_colour", vivid(looks.second if looks.pattern < 4 else Looks.mark(looks.base, looks.second)))
	m.set_shader_parameter("pattern", float(looks.pattern))
	m.set_shader_parameter("fuzz", 1.0 if looks.fur > 0.5 else 0.0)       # Kin.furry()
	m.set_shader_parameter("pale_colour", looks.base.lerp(Color("efe0c0"), 0.80))
	m.set_shader_parameter("paw_colour", looks.base.lerp(looks.second, 0.35).darkened(0.22))
	m.set_shader_parameter("gland_colour", Color("ffd21f") if shock else (Color("e8327c") if absf(looks.base.h - 0.93) > 0.10 else Color("8fe02a")))
	m.set_shader_parameter("gland_glow", 0.35 if shock else 0.0)


## The short hair on the outline of a furry animal: a second pass over its skin `skin`. comb() gives it the skin's colours again.
static func fringe(skin: ShaderMaterial, design: Design) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Look.shader("fringe")
	m.set_shader_parameter("long", 0.032)
	comb(m, skin, design)
	return m


static func comb(hair: ShaderMaterial, skin: ShaderMaterial, design: Design) -> void:
	for q: String in ["base_colour", "second_colour", "pattern"]: hair.set_shader_parameter(q, skin.get_shader_parameter(q))
	hair.set_shader_parameter("tail_z", design.spine[design.spine.size() - 1].y if not design.spine.is_empty() else 0.62)


func setup(f: Flesh, mats: Array[ShaderMaterial]) -> void:
	flesh = f
	f.finish()
	for c in get_children(): c.queue_free()
	skel = Skeleton3D.new()
	add_child(skel)
	for k in f.rest.size():
		skel.add_bone("b%d" % k)
		skel.set_bone_rest(k, Transform3D(Basis(), f.rest[k]))
	mi = MeshInstance3D.new()
	mi.mesh = f.mesh
	mi.skin = f.skin
	skel.add_child(mi)
	mi.skeleton = NodePath("..")
	set_mats(mats)
	_sp.resize(f.nodes.size())
	_feet = []
	_hands = []
	_chains = []
	_seed = randf() * 100.0
	var n := 0
	for l in f.legs: _feet.append(_limb(l))
	for a in f.arms:
		if a.walks: _feet.append(_limb(a))
		else: _hands.append(_limb(a))
	# which part of the walk every foot is in: diagonal feet go together, the rows follow one another
	var rows := {}
	for q in _feet:
		var key := snappedf((q.l.foot as Vector3).z, 0.12)
		rows[key] = true
	var keys := rows.keys()
	keys.sort()
	_tilt = 0.45 if keys.size() == 1 else 1.0
	_drop = 0.0
	var lag := 0.58 if keys.size() < 4 else 0.17                # many pairs of legs step in a wave, or they would walk into each other
	for q in _feet:
		var r := keys.find(snappedf((q.l.foot as Vector3).z, 0.12))
		var side: float = q.l.side
		q.off = fposmod((0.0 if side > 0.0 else (0.5 if side < 0.0 else 0.25)) + r * lag, 1.0)
		n += 1
	for t in f.tails: _chains.append(_chain_of(t, 5.0))
	for t in f.stalks: _chains.append(_chain_of(t, 9.0 + 14.0 * float(t.stiff)))
	_measure()
	_fresh = true


# what the movements need to know about this body
func _measure() -> void:
	_back = 0.05
	_belly = 0.05
	for i in flesh.nodes.size():
		var r: float = flesh.design.spine[i].z if i < flesh.design.spine.size() else 0.3
		_back = maxf(_back, flesh.nodes[i].y + r)
		_belly = maxf(_belly, r - flesh.nodes[i].y)
	_ears = []
	_tail_n = 0
	for k in _chains.size():
		var c: Dictionary = _chains[k]
		if c.t.has("ear"): _ears.append(k)
		if c.tail and _tail_n == 0: _tail_n = (c.rest as PackedVector3Array).size()
	# which feet paddle together in water: diagonal pairs
	var rows: Array = []
	for q in _feet + _hands:
		var z := snappedf((q.l.foot as Vector3).z, 0.12)
		if not z in rows: rows.append(z)
	rows.sort()
	for q in _feet + _hands:
		var row := rows.find(snappedf((q.l.foot as Vector3).z, 0.12))
		q.pair = 0.5 * float((row + (1 if float(q.l.side) < 0.0 else 0)) % 2)
	_hind = []
	if _feet.size() >= 4:
		for side: float in [-1.0, 1.0]:
			var best := -1
			for k in _feet.size():
				if float(_feet[k].l.side) != side: continue
				if best < 0 or (_feet[k].l.foot as Vector3).z > (_feet[best].l.foot as Vector3).z: best = k
			if best >= 0: _hind.append(best)


func set_mats(mats: Array[ShaderMaterial]) -> void:
	mi.set_surface_override_material(0, mats[0])
	if mi.mesh.get_surface_count() > 1: mi.set_surface_override_material(1, mats[1])


static func _limb(l: Dictionary) -> Dictionary:
	return {"l": l, "off": 0.0, "plant": Vector3.ZERO, "from": Vector3.ZERO, "swing": false, "now": Vector3.ZERO, "d1": ((l.knee as Vector3) - (l.root as Vector3)).normalized(), "d2": ((l.foot as Vector3) - (l.knee as Vector3)).normalized()}


func _chain_of(t: Dictionary, k: float) -> Dictionary:
	var pts: Array = t.pts
	var dirs := PackedVector3Array()
	var lens := PackedFloat32Array()
	for i in pts.size() - 1:
		var v: Vector3 = pts[i + 1] - pts[i]
		lens.append(v.length())
		dirs.append(v.normalized())
	return {"t": t, "rest": dirs, "dir": dirs.duplicate(), "len": lens, "k": k, "at": PackedVector3Array(pts), "tail": not t.has("side") and float(t.stiff) == 0.0}


## Put on a new skin without a jump: the phase, the breath and the place stay, only the mesh and the bones are new.
func swap(f: Flesh, mats: Array[ShaderMaterial]) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var was := _seed
	setup(f, mats)
	_seed = was
	step(1.0 / 60.0)


## World place of a point of the body that hangs on the spine at u, as it stands this frame.
func place(u: float, x: Vector3) -> Vector3:
	return global_transform * _att(u, x)


## Turn every eye to a place in the world without turning the head. Call after step().
func eyes_to(to_world: Vector3) -> void:
	var back := global_transform.affine_inverse()
	for e in flesh.eyes:
		var pose := skel.get_bone_pose(e.b)
		var b := _att_basis(e.u).orthonormalized()
		var face: Vector3 = e.face
		var want := b * face
		var to := (back * to_world - pose.origin).normalized()
		var ang := want.angle_to(to)
		var lim := 0.62
		want = to if ang < lim else want.slerp(to, lim / ang)
		skel.set_bone_pose(e.b, Transform3D(_turn_to(face, want), pose.origin))


## Show a change of the spine at once, before the new skin is baked: every ball's bone moves by its difference
## and swells by its ratio. spine: the shape as it is now. Call after step().
func nudge_spine(spine: Array[Vector4]) -> void:
	var was := flesh.design.spine
	if was.size() != spine.size(): return
	for i in spine.size():
		var d := spine[i] - was[i]
		if d.is_zero_approx(): continue
		var pose := skel.get_bone_pose(flesh.spine[i])
		pose.origin += pose.basis * Vector3(0, d.x, d.y)
		pose.basis = pose.basis * Basis.from_scale(Vector3(spine[i].z * spine[i].w / maxf(was[i].z * was[i].w, 0.01), spine[i].z / was[i].z, 1.0))
		skel.set_bone_pose(flesh.spine[i], pose)


## A sudden squeeze: landing (below 0) or a jump (above).
func poke(v: float) -> void:
	_squash_v += v


## Open the mouth and make a sound for this long.
func speak(t := 0.35) -> void:
	_voice = t
	_voice_len = t


func bite() -> void:
	_bite_t = 0.0


## A hand reaches to the back for a spike.
func pluck() -> void:
	_pluck_t = 0.0


## The ball: it squashes down before it goes over, turns as far as the ground goes by, and lands with a bounce on its feet.
func _rolls(dt: float, speed: float) -> void:
	var on := roll > 0.5
	if on != _rolling:
		_rolling = on
		_squash_v -= 9.0 if on else 6.5                  # down before it goes, and down again when it comes out
	_curl = move_toward(_curl, 1.0 if on else 0.0, dt * (7.0 if on else 4.5))
	if on: _spin = fposmod(_spin + dt * clampf(speed / maxf(flesh.ride * 1.2, 0.2), 5.0, 14.0) * smoothstep(0.25, 0.9, _curl), TAU)
	elif _spin != 0.0:
		# on round to its feet, never back the way it came
		_spin = minf(_spin + dt * maxf((TAU - _spin) * 9.0, 3.0), TAU)
		if _spin >= TAU - 0.001: _spin = 0.0


## It has hit: the jaws shut now.
func snap() -> void:
	if _bite_t >= 0.0 and _bite_t < BITE_SNAP: _bite_t = BITE_SNAP


func munch() -> void:
	_munch_t = 0.0
	_gulped = false


func _jaws(dt: float) -> void:
	var calm := 0.4 if less_motion else 1.0
	_lunge = 0.0
	_long = 1.0
	_arc = 0.0
	_open = 0.0
	_dip = 0.0
	_tip = 0.0
	if _bite_t >= 0.0:
		_bite_t += dt
		var t := _bite_t
		if t < BITE_WIND:
			var k := sin(t / BITE_WIND * PI * 0.5)
			_lunge = -0.16 * k
			_long = 1.0 - 0.24 * k * calm
			_tip = 0.20 * k * calm
			_open = 0.7 * k
		elif t < BITE_SNAP:
			var k := (t - BITE_WIND) / (BITE_SNAP - BITE_WIND)
			var out := smoothstep(0.0, 0.35, k)
			_lunge = lerpf(-0.16, 0.42, out)
			_long = 1.0 + lerpf(-0.24, 0.48, out) * calm
			_tip = lerpf(0.20, -0.16, k) * calm
			_arc = sin(PI * k) * 0.14 * calm
			_open = 1.3
		elif t < BITE_END:
			var k := (t - BITE_SNAP) / (BITE_END - BITE_SNAP)
			# back, a little past, and to rest
			var spring := cos(k * PI * 1.5) * (1.0 - k)
			_lunge = 0.36 * spring
			_long = 1.0 + 0.36 * spring * calm
			_tip = -0.16 * spring * calm
		else: _bite_t = -1.0
	if _munch_t >= 0.0:
		_munch_t += dt
		var t := _munch_t
		_dip = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.26, 0.36, t))
		_tip -= 0.42 * _dip * calm
		if t < 0.30: _open = maxf(_open, 1.25 * smoothstep(0.02, 0.14, t) * (1.0 - smoothstep(0.24, 0.30, t)))
		if t >= 0.32 and not _gulped:
			_gulped = true
			_squash_v -= 7.5 * calm
		if t > MUNCH: _munch_t = -1.0


func snap_feet() -> void:
	_fresh = true


## A blow. from: the world direction it came from. The body draws back towards it, is thrown the other way and springs back.
func flinch(from: Vector2, hard := 1.0) -> void:
	var h := clampf(hard, 0.0, 2.0) * (0.4 if less_motion else 1.0)
	if _f_t >= 0.0 and _f_t < 0.12:
		_f_hard = maxf(_f_hard, h)
		return
	_f_from = from.normalized() if from.length_squared() > 1e-6 else Vector2(-sin(yaw), -cos(yaw))
	_f_hard = h
	_f_h = h
	_f_p0 = _f_p
	_f_r0 = _f_r
	_f_t = 0.0


## The body meets the ground at this speed, metres a second: it squashes and comes back with a small overshoot.
func land(speed: float) -> void:
	_land_a = lerpf(0.10, 0.20, clampf(speed / 6.0, 0.0, 1.0)) * (0.5 if less_motion else 1.0)
	_land_from = _land_c
	_land_t = 0.0


## Shake the water off.
func shake_off() -> void:
	if _shake_t < 0.0: _shake_t = 0.0


## Do one small thing now: "ear", "tail", "tilt", "wings", "shiver", "scratch", "yawn". Empty: whatever comes to mind.
func fidget(what := "") -> void:
	if _fid != "" or flesh == null: return
	if what == "":
		var all: Array[String] = []
		var weight: Array[float] = []
		var sum := 0.0
		for k: String in FIDGETS:
			if not _can(k): continue
			all.append(k)
			sum += float(FIDGETS[k][1])
			weight.append(sum)
		if all.is_empty(): return
		var r := randf() * sum
		for i in all.size():
			what = all[i]
			if r <= weight[i]: break
	if not FIDGETS.has(what) or not _can(what): return
	_fid = what
	_fid_t = 0.0
	_fid_d = float(FIDGETS[what][0])
	_fid_w = 1.0
	_fid_i = 0
	if what == "ear": _fid_i = _ears[randi() % _ears.size()]
	elif what == "scratch": _fid_i = _hind[randi() % _hind.size()]


func _can(what: String) -> bool:
	match what:
		"ear": return not _ears.is_empty()
		"tail": return _tail_n > 0
		"wings": return not flesh.wings.is_empty()
		"scratch": return not _hind.is_empty()
		"yawn": return not flesh.jaw.is_empty()
	return true


# in and out again: 0 at both ends, 1 between, k is 0..1 and edge the part of it the easing takes
static func _ease(k: float, edge := 0.3) -> float:
	return smoothstep(0.0, edge, k) * (1.0 - smoothstep(1.0 - edge, 1.0, k))


# the timers of everything that comes and goes by itself
func _moods(dt: float, v: float) -> void:
	_shove = Vector3.ZERO
	if _f_t >= 0.0:
		_f_t += dt
		_f_h = move_toward(_f_h, _f_hard, dt * 12.0)
		var back_to := _f_from * _f_h
		if _f_t < 0.10:
			var e := smoothstep(0.0, 1.0, _f_t / 0.10)
			_f_p = _f_p0.lerp(back_to * 0.06, e)
			_f_r = _f_r0 * (1.0 - e)
			_shove = Vector3(back_to.x, 0, back_to.y) * 0.12 * sin(PI * e)
		elif _f_t < 0.25:
			var e := smoothstep(0.0, 1.0, (_f_t - 0.10) / 0.15)
			_f_p = back_to * lerpf(0.06, -0.16, e)
			_f_r = -back_to * 0.22 * e
			_shove = -Vector3(back_to.x, 0, back_to.y) * 0.45 * sin(PI * e)
		else:
			var t := _f_t - 0.25
			var wd := 9.0 * sqrt(1.0 - 0.45 * 0.45)
			var x := exp(-0.45 * 9.0 * t) * (cos(wd * t) + 0.45 / sqrt(1.0 - 0.45 * 0.45) * sin(wd * t)) * (1.0 - smoothstep(0.25, 0.5, t))
			_f_p = -back_to * 0.16 * x
			_f_r = -back_to * 0.22 * x
			if t >= 0.5:
				_f_t = -1.0
				_f_p = Vector2.ZERO
				_f_r = Vector2.ZERO
	if _land_t >= 0.0:
		_land_t += dt
		if _land_t < 0.05: _land_c = lerpf(_land_from, 1.0, smoothstep(0.0, 0.05, _land_t))
		elif _land_t < 0.2: _land_c = 1.0 - 1.25 * smoothstep(0.05, 0.2, _land_t)
		else: _land_c = -0.25 * (1.0 - smoothstep(0.2, 0.3, _land_t))
		if _land_t >= 0.3:
			_land_t = -1.0
			_land_c = 0.0
	if _shake_t >= 0.0:
		var was := _shake_t
		_shake_t += dt
		if was < 0.35 and _shake_t >= 0.35 and on_shake.is_valid():
			on_shake.call(place(0.35, flesh.nodes[0].lerp(flesh.nodes[flesh.nodes.size() - 1], 0.35) + Vector3(0, _back * 0.8, 0)))
		if _shake_t >= 0.9: _shake_t = -1.0
	var free := asleep < 0.1 and swim < 0.1 and limp <= 0.0 and air < 0.02 and v < 0.4
	if _fid != "":
		_fid_t += dt
		if not free: _fid_w = move_toward(_fid_w, 0.0, dt * 6.0)
		if _fid_t >= _fid_d or _fid_w <= 0.0: _fid = ""
	elif free and _f_t < 0.0 and _shake_t < 0.0:
		_idle -= dt
		if _idle <= 0.0:
			_idle = 1.2 - log(maxf(randf(), 0.001)) * 3.8
			fidget()


# how far into the fidget this is, if it is running
func _doing(what: String, edge := 0.3) -> float:
	if _fid != what: return 0.0
	return _ease(_fid_t / _fid_d, edge) * _fid_w * (0.5 if less_motion else 1.0)


## World place of the mouth, for crumbs and carried food.
func mouth_at() -> Vector3:
	return global_transform * _att(flesh.mouth_u, flesh.mouth)


func head_at() -> Vector3:
	return global_transform * _att(1.0, flesh.head)


# the skin at u, moved with the spine. x: a resting place in body space
func _att(u: float, x: Vector3) -> Vector3:
	var n := _sp.size()
	var q := clampf(u, 0.0, 1.0) * (n - 1)
	var i := mini(int(q), n - 2)
	var f := q - i
	f = f * f * (3.0 - 2.0 * f)
	return (_sp[i] * (x - flesh.nodes[i])).lerp(_sp[i + 1] * (x - flesh.nodes[i + 1]), f)


func _att_basis(u: float) -> Basis:
	return _sp[clampi(roundi(clampf(u, 0.0, 1.0) * (_sp.size() - 1)), 0, _sp.size() - 1)].basis


static func _turn_to(a: Vector3, b: Vector3) -> Basis:
	var c := a.dot(b)
	if c > 0.99999: return Basis()
	if c < -0.9999: return Basis(Vector3.UP.cross(a).normalized() if absf(a.y) < 0.9 else Vector3.RIGHT, PI)
	return Basis(Quaternion(a, b))


func _g(x: float, z: float) -> float:
	if ground.is_valid(): return ground.call(x, z)
	return global_position.y - air if is_inside_tree() else at.y      # feet are placed in the world, whatever this hangs under


func step(dt: float) -> void:
	if flesh == null or dt <= 0.0: return
	time += dt
	var ds := 1.0 / size
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	if _fresh:
		_yaw_was = yaw
		_vel_was = vel
	var dyaw := wrapf(yaw - _yaw_was, -PI, PI)
	_yaw_was = yaw
	_turn = lerpf(_turn, clampf(dyaw / dt, -9.0, 9.0), 1.0 - exp(-10.0 * dt))
	var acc := (vel - _vel_was) / dt
	_vel_was = vel
	_acc = _acc.lerp(acc.limit_length(14.0), 1.0 - exp(-9.0 * dt))
	var v := vel.length() * ds
	var ahead := vel.dot(fwd) * ds
	position = Vector3(at.x, at.y + air, at.z)
	basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size)
	var legs := not _feet.is_empty()
	var flying := clampf(air * 6.0, 0.0, 1.0)
	var calm := 0.5 if less_motion else 1.0
	# nearly always nothing comes and goes, and then only the idle timer counts
	if _f_t >= 0.0 or _land_t >= 0.0 or _shake_t >= 0.0 or _fid != "": _moods(dt, v)
	elif _idle > 0.0:
		if v < 0.4 and asleep < 0.1 and swim < 0.1 and limp <= 0.0 and air < 0.02: _idle -= dt
	else: _moods(dt, v)
	var busy := _fid != ""

	# ---- the lie of the land
	var span := maxf(absf(flesh.nodes[0].z - flesh.nodes[flesh.nodes.size() - 1].z), 0.5) * size * 0.5
	var tp := 0.0
	var tr := 0.0
	if flying < 0.5 and ground.is_valid():
		var f := _g(at.x + fwd.x * span, at.z + fwd.y * span)
		var b := _g(at.x - fwd.x * span, at.z - fwd.y * span)
		var side := Vector2(-fwd.y, fwd.x)
		var r := _g(at.x + side.x * span * 0.6, at.z + side.y * span * 0.6)
		var l := _g(at.x - side.x * span * 0.6, at.z - side.y * span * 0.6)
		tp = clampf(atan2(f - b, 2.0 * span), -1.15, 1.15) * (1.0 - swim)      # in deep water the body lies level
		tr = clampf(atan2((r - l) * cos(tp), 1.2 * span), -1.0, 1.0) * (1.0 - swim)          # above 0 the animal's right side is the high one
	var ks := 1.0 if _fresh else 1.0 - exp(-14.0 * dt)
	var push := clampf(-_acc.dot(fwd) * ds * 0.010, -0.16, 0.16)
	_slope = _slope.lerp(Vector2(tp, tr), ks)
	_lie = Basis(Vector3.RIGHT, _slope.x) * Basis(Vector3.BACK, _slope.y)
	_pitch = lerpf(_pitch, tp * _tilt - push + (-0.18 * glide), ks)
	_roll = lerpf(_roll, tr * _tilt, ks)
	_lean = lerpf(_lean, clampf(_turn * minf(v, 4.0) * 0.035, -0.30, 0.30) * (1.0 + 0.6 * glide), ks)

	# ---- steps
	var mean := 0.4
	if legs:
		mean = 0.0
		for q in _feet: mean += float(q.l.len)
		mean /= _feet.size()
	var fast := clampf((v - 2.6) / 3.5, 0.0, 1.0)
	var cyc := clampf(mean * lerpf(1.35, 2.3, fast), 0.34, 2.4) * (1.0 - 0.15 * wade) if legs else 0.85
	var still := v < 0.12
	var restless := false
	if legs and still and flying < 0.1:
		for q in _feet:
			if q.swing: restless = true
			elif Vector2(q.plant.x - q.home.x, q.plant.z - q.home.z).length() * ds > 0.10 if q.has("home") else false: restless = true
	phase += (v / cyc if not still else (1.9 if restless else 0.0)) * dt
	var hop := 0.0
	if not legs and v > 0.1 and swim < 0.5:
		var p := fposmod(phase, 1.0)
		hop = maxf(sin(PI * clampf((p - 0.22) / 0.78, 0.0, 1.0)), 0.0) * 0.26 * (0.5 if less_motion else 1.0)
		if p < 0.22: _squash_v -= 26.0 * dt
		elif p < 0.4: _squash_v += 14.0 * dt
		# the hop has come down when the beat starts again
		if p < _hop_p - 0.5 and flying < 0.1 and on_step.is_valid() and not _fresh:
			on_step.call(Vector3(at.x, _g(at.x, at.z), at.z), 0, lerpf(0.4, 1.0, fast) * size / 0.4)
		_hop_p = p

	# ---- the body as a whole
	_jaws(dt)
	_rolls(dt, v)
	_dug = move_toward(_dug, dig, dt * 4.0)
	_perked = move_toward(_perked, perk, dt * 3.0)
	_skimmed = move_toward(_skimmed, skim, dt * 5.0)
	if _pluck_t >= 0.0:
		_pluck_t += dt
		if _pluck_t > 0.45: _pluck_t = -1.0
	_tip -= 0.30 * _dug * (0.7 + 0.3 * sin(time * 11.0))
	_sway = move_toward(_sway, teeter, dt * 6.0)
	_tip += _sway * (0.42 + (0.0 if less_motion else 0.10 * sin(time * 13.0)))
	# seen from behind a lean back hardly shows, so it also rocks from side to side
	var rock := _sway * (0.14 if less_motion else 0.30 * sin(time * 9.0))
	_long *= 1.0 + 0.22 * _skimmed
	_squash_v += (1.0 - _squash) * 190.0 * dt
	_squash_v *= exp(-13.0 * dt)
	_squash = clampf(_squash + _squash_v * dt, 0.62, 1.4)
	var breath := sin(time * (2.0 + 7.0 * pant) + _seed) * (0.012 + 0.022 * pant)
	var sq := _squash * (1.0 + breath) * (1.0 - 0.42 * limp)
	var flinched := 0.0
	if _f_t >= 0.0 and _f_t < 0.25: flinched = smoothstep(0.0, 0.10, _f_t) * (1.0 - smoothstep(0.10, 0.25, _f_t))
	sq *= (1.0 - 0.04 * _f_h * flinched) * (1.0 - _land_a * _land_c)
	var wide := 1.0 / sqrt(sq)
	var low := 1.0 - 0.40 * crouch - 0.55 * asleep - 0.55 * limp - 0.25 * _dug
	var high := flesh.ride * low
	if legs and v > 0.12: high += (cos(phase * TAU * 2.0) * 0.022 * (1.0 + fast)) * flesh.ride
	elif not legs: high = maxf(flesh.ride * sq, 0.02) + hop
	high += flesh.ride * 0.04 * wade
	if legs: high -= _drop
	# the water stands 0.12 above the point it swims over: the back stays out
	if swim > 0.0: high = lerpf(high, 0.12 - _back * 0.45 + 0.03 * calm * sin(time * 7.0 + _seed), swim)
	# wings: the beat, and the body that goes down as they go up
	_gl = lerpf(_gl, glide, 1.0 - exp(-6.0 * dt))
	_fly = lerpf(_fly, clampf(glide + flying * 0.7, 0.0, 1.0), 1.0 - exp(-10.0 * dt))
	if not flesh.wings.is_empty():
		_flap = fposmod(_flap + lerpf(2.4, 0.5, _gl) * dt, 1.0)
		high -= 0.05 * calm * _fly * (1.0 - _gl) * sin(TAU * _flap)
	if _land_t >= 0.0:
		var dip := high - flesh.ride * _land_a * _land_c * (0.7 if legs else 0.0)
		high = maxf(dip, minf(high, _belly * sq + 0.02))
	# blows, scratching and tilting of the whole body
	var push_l := Vector3.ZERO
	var tilt_x := 0.0
	var tilt_z := 0.0
	if _f_t >= 0.0:
		var inv := Basis(Vector3.UP, -yaw)
		push_l = inv * Vector3(_f_p.x, 0, _f_p.y)
		var lean_l := inv * Vector3(_f_r.x, 0, _f_r.y)
		tilt_x = lean_l.z
		tilt_z = -lean_l.x
		_shove = inv * _shove
	if swim > 0.0: tilt_z += 0.06 * calm * sin(TAU * 0.8 * time + _seed) * swim
	var scratch := _doing("scratch", 0.25) if busy else 0.0
	if scratch > 0.0:
		var away := signf(float(_feet[_fid_i].l.side)) if _fid_i < _feet.size() else 1.0
		tilt_z += 0.12 * scratch * away
		push_l.x -= 0.05 * scratch * away
	# a body without legs has to come up a little or its ends go into the ground
	if not legs: high += (absf(tilt_z) * flesh.box.size.x + absf(tilt_x) * flesh.box.size.z) * 0.3 * (1.0 - swim)
	var bas := Basis(Vector3.RIGHT, _pitch + tilt_x + _tip) * Basis(Vector3(0, 0, 1), _roll + _lean + tilt_z + rock) * Basis.from_scale(Vector3(wide, sq, wide))
	if legs and v > 0.12: bas = bas * Basis(Vector3(0, 0, 1), sin(phase * TAU) * 0.035) * Basis(Vector3.UP, sin(phase * TAU) * 0.05)
	# it leans with the slope about the place it stands on, so hips and feet keep their distance
	var stand := Basis(Vector3.RIGHT, _slope.x * _tilt) * Basis(Vector3.BACK, _slope.y * _tilt)
	var body := Transform3D(bas, stand * Vector3(0, high + _arc * ds, 0) + Vector3(push_l.x, 0, push_l.z - _lunge * 0.45))
	var turned := Transform3D()                    # the ball turns about its own middle
	if _spin != 0.0:
		var c := stand * Vector3(0, high, 0)
		var over := Basis(Vector3.RIGHT, -_spin)
		turned = Transform3D(over, c - over * c)
		body = turned * body

	# ---- where it looks
	var ly := clampf(_turn * 0.10, -0.6, 0.6)
	var lp := 0.0
	if look.is_finite():
		var to := (look - (position + Vector3(0, (flesh.ride + flesh.head.y) * size, 0)))
		ly = clampf(wrapf(atan2(-to.x, -to.z) - yaw, -PI, PI), -1.15, 1.15)
		lp = clampf(atan2(to.y, Vector2(to.x, to.z).length()) - _pitch * 0.6, -0.7, 0.7)
	elif not less_motion and v < 0.3 and asleep < 0.5:
		ly += 0.35 * sin(time * 0.43 + _seed) * sin(time * 0.17 + _seed * 2.0)
	if chew > 0.0:
		lp -= 0.55 * chew
	lp -= 0.45 * _dip + 0.75 * _dug
	if asleep > 0.0: lp = lerpf(lp, -0.35, asleep)
	# small changes of the wish are left to the eyes; a bigger one turns the head, softly at both ends
	var wish := Vector2(ly, lp)
	if wish.distance_squared_to(_goal) > 0.068: _goal = wish
	var d := Vector2(_look_yaw, _look_pitch) - _goal
	var tmp := (_head_v + d * 15.0) * dt
	var fall := exp(-15.0 * dt)
	_head_v = (_head_v - tmp * 15.0) * fall
	d = (d + tmp) * fall
	_look_yaw = _goal.x + d.x
	_look_pitch = _goal.y + d.y

	# ---- the spine
	var nn := flesh.nodes.size()
	var mid := (nn - 1) / 2
	var wave := (0.05 * clampf(v, 0.0, 1.0) + 0.20 * swim * clampf(0.4 + v, 0.0, 1.0)) * (1.0 if legs else 1.6)
	var chain := float(maxi(mid + _tail_n, 1))          # from the hips to the tip of the tail, one whole wave
	var curl := _curl * _curl * (3.0 - 2.0 * _curl)
	var head_up := 0.25 * swim + (0.18 * _doing("yawn", 0.35) if busy else 0.0)
	var r := Basis()
	var p0 := flesh.nodes[mid]
	_sp[mid] = body * Transform3D(r, p0)
	var pos := p0
	var fronts := nn - 1 - mid
	var lunge := _lunge * 0.6 + 0.12 * _dip
	var drop := lunge * 0.3 + 0.22 * _dip
	for i in range(mid + 1, nn):
		var w := (0.5 if i == nn - 1 else 0.5 / maxf(fronts - 1, 1)) if fronts > 1 else 1.0
		var wv := sin(phase * TAU + (i - mid) / chain * TAU) * wave * 0.5
		r = r * Basis(Vector3.UP, _look_yaw * w + wv) * Basis(Vector3.RIGHT, (_look_pitch + head_up) * w - 1.7 * curl / maxf(fronts, 1))
		pos += r * (flesh.nodes[i] - flesh.nodes[i - 1])
		_sp[i] = body * Transform3D(r, pos + Vector3(0, -drop, -lunge) * float(i - mid) / fronts)
	r = Basis()
	pos = p0
	for i in range(mid - 1, -1, -1):
		var q := (mid - i) / chain
		var wv := sin(phase * TAU - q * TAU) * wave * lerpf(0.5, 1.6, q)
		r = r * Basis(Vector3.UP, clampf(_turn * 0.05, -0.35, 0.35) / maxf(mid, 1) + wv) * Basis(Vector3.RIGHT, 1.7 * curl / maxf(mid, 1))
		pos += r * (flesh.nodes[i] - flesh.nodes[i + 1])
		_sp[i] = body * Transform3D(r, pos)
	if busy or _shake_t >= 0.0: _wriggle(body)
	if _long != 1.0:
		var at_hips := (body * p0).z
		for i in nn: _sp[i].origin.z = at_hips + (_sp[i].origin.z - at_hips) * _long
	for i in nn: skel.set_bone_pose(flesh.spine[i], _sp[i])

	# ---- feet
	var t := global_transform if is_inside_tree() else transform
	var back := t.affine_inverse()
	var duty := lerpf(0.64, 0.46, fast)
	var sw := 1.0 - duty
	var lead := Vector3(vel.x, 0, vel.y).normalized() * minf(cyc * duty * 0.5, mean * 0.75) * size if v > 0.05 else Vector3.ZERO
	if swim > 0.0:
		_paddle = fposmod(_paddle + (0.9 + 0.35 * minf(v, 4.0)) * dt, 1.0)
		_beat = fposmod(_beat + (1.6 + 0.4 * minf(v, 4.0)) * dt, 1.0)
	var foot_i := -1
	var need := 0.0
	for q in _feet:
		foot_i += 1
		var l: Dictionary = q.l
		var foot: Vector3 = l.foot
		var hf: float = l.hf if l.has("hf") else 0.05
		var home := t * (stand * Vector3(foot.x * (1.0 + 0.12 * crouch + 0.5 * limp), 0, foot.z * (1.0 + 0.06 * crouch)))
		q["home"] = home                       # its height is worked out where it is needed
		var w: Vector3
		if _fresh:
			home.y = _g(home.x, home.z)
			q.plant = home
			q.from = home
			q.swing = false
		var ph := fposmod(phase + float(q.off), 1.0)
		var lift := 0.0
		if ph < sw and (v > 0.12 or restless):
			if not q.swing:
				q.swing = true
				q.from = q.plant
			var s := ph / sw
			var to := home + lead
			to.y = _g(to.x, to.z)
			var e := s * s * (3.0 - 2.0 * s)
			w = (q.from as Vector3).lerp(to, e)
			w.y = lerpf(q.from.y, to.y, e)
			lift = sin(PI * s) * (0.16 + 0.22 * fast) * float(l.len) * (1.0 + 0.6 * wade)
			q.plant = to
		else:
			if q.swing:
				q.swing = false
				if on_step.is_valid() and not _fresh and flying < 0.1 and swim < 0.5:
					on_step.call(q.plant, foot_i, lerpf(0.4, 1.0, fast) * size / 0.4)
			w = q.plant
			if Vector2(w.x - home.x, w.z - home.z).length() > float(l.len) * size * 1.05: w = home
			w.y = _g(w.x, w.z)                 # the land may have risen or sunk since the foot came down
			q.plant = w
		var loc := back * w + _lie.y * hf
		loc.y += lift
		if flying > 0.0:
			var kick := phase * TAU + float(q.off) * TAU
			loc = loc.lerp(Vector3(foot.x * 0.95, high - flesh.ride * 0.72 + 0.05 * sin(kick), foot.z + 0.12), flying)
		if swim > 0.0:
			loc = loc.lerp(_stroke(q, high), swim)
		if curl > 0.0: loc = loc.lerp(turned * Vector3(foot.x * 0.55, high * 0.55, foot.z * 0.4), curl)       # folded in under it
		if maxf(maxf(flying, swim), curl) > 0.5:          # off the ground: it comes down under itself
			q.plant = home
			q.from = home
			q.swing = false
		if scratch > 0.0 and foot_i == _fid_i:
			var rub := sin(TAU * 8.0 * _fid_t) * 0.07
			# out beside the flank, where it can be seen, and forward towards the neck
			var spot := Vector3(signf(foot.x) * maxf(absf(foot.x) * 1.25, _belly + 0.10), maxf(high - _belly * 0.2, 0.12) + rub, lerpf(foot.z, 0.0, 0.55) + rub * 1.4)
			loc = loc.lerp(spot, scratch / (0.5 if less_motion else 1.0))
		q.now = q.now.lerp(loc, 1.0 if _fresh else 1.0 - exp(-38.0 * dt))
		_solve(q, q.now, bas, lift)
		if lift <= 0.0 and flying <= 0.0 and swim <= 0.0:
			var root := _att(l.u, l.root)
			var reach := (float(l.l1) + float(l.l2)) * 0.985
			var flat := Vector2(root.x - q.now.x, root.z - q.now.z).length_squared()
			need = maxf(need, root.y + _drop - q.now.y - sqrt(maxf(reach * reach - flat, 0.0)))
	_drop = lerpf(_drop, clampf(need, 0.0, flesh.ride * 0.3), 1.0 - exp(-14.0 * dt))

	# ---- hands
	for q in _hands:
		var l: Dictionary = q.l
		var rest: Vector3 = _att(l.u, l.foot)
		var swing := sin(phase * TAU + (PI if float(l.side) > 0.0 else 0.0)) * clampf(v * 0.25, 0.0, 1.0) * 0.16 * float(l.len)
		var to := rest + Vector3(0, absf(swing) * 0.3 + 0.012 * sin(time * 1.7 + _seed), swing)
		if _dug > 0.0:
			# both hands shovel in the ground in front, one after the other
			var stroke := sin(time * 13.0 + (PI if float(l.side) > 0.0 else 0.0))
			to = to.lerp(Vector3(float(l.side) * 0.16, 0.06 + 0.14 * maxf(stroke, 0.0), flesh.mouth.z - 0.06 + 0.14 * stroke), _dug)
		if _pluck_t >= 0.0 and float(l.side) > 0.0:
			var reach := sin(PI * clampf(_pluck_t / 0.45, 0.0, 1.0))
			to = to.lerp(_att(0.4, Vector3(0.05, flesh.ride + 0.55, 0.0)), reach)
		if curl > 0.0: to = to.lerp(turned * (rest * 0.6 + Vector3(0, high * 0.4, 0)), curl)
		if hold > 0.0:
			var m := _att(flesh.mouth_u, flesh.mouth) + Vector3(float(l.side) * 0.09, -0.10 + 0.03 * sin(time * 9.0) * chew, -0.10)
			to = to.lerp(m, hold)
		if flying > 0.0: to = to.lerp(rest + Vector3(float(l.side) * 0.12, 0.16, 0.05), flying * (1.0 - hold))
		if swim > 0.0: to = to.lerp(_stroke(q, high), swim * (1.0 - hold))
		q.now = q.now.lerp(to, 1.0 if _fresh else 1.0 - exp(-16.0 * dt))
		_solve(q, q.now, _att_basis(l.u), 0.0)

	# ---- things that trail behind
	var pull := back.basis * Vector3(_acc.x, 0, _acc.y) * 0.012 + _shove
	var sh := sin(PI * _shake_t / 0.9) * calm if _shake_t >= 0.0 else 0.0
	var swish := _doing("tail", 0.3) if busy else 0.0
	var flick := 0.0
	var waving := swim > 0.0 or swish > 0.0 or sh > 0.0 or v > 0.05
	if _fid == "ear": flick = sin(PI * fposmod(minf(_fid_t / 0.21, 1.999), 1.0)) * 0.55 * _fid_w * calm
	var chain_i := -1
	for c in _chains:
		chain_i += 1
		var ch: Dictionary = c.t
		var bones: Array = ch.b
		var base := _att_basis(ch.u).orthonormalized()
		var dirs: PackedVector3Array = c.dir
		var rest: PackedVector3Array = c.rest
		var lens: PackedFloat32Array = c.len
		var pts: PackedVector3Array = c.at
		var kk: float = 1.0 if _fresh else 1.0 - exp(-float(c.k) * dt)
		var where := _att(ch.u, ch.pts[0])
		var bend := Basis()
		for i in rest.size():
			var want := base * rest[i]
			if ch.has("ear") and _perked > 0.0: want = want.lerp(Vector3(0, 0.35, -0.95), 0.8 * _perked)
			if c.tail and _curl > 0.0: want = want.lerp(base * Vector3(0, -0.85, -0.5), 0.75 * _curl)
			if c.tail:
				want = want.rotated(Vector3.UP, sin(time * (2.0 + 9.0 * wag) - i * 0.7 + _seed) * (0.05 + 0.13 * wag))
				if scared > 0.0: want = want.lerp(Vector3(0, -0.9, 0.5), scared * 0.6)
			else:
				want = want.rotated(base.x, sin(time * 1.9 + i + _seed) * 0.05 - 0.25 * scared * (1.0 if ch.has("ear") else 0.3))
			want = (want - pull * (0.4 + i * 0.35) * (0.3 if ch.has("ear") else 1.0)).normalized()
			var now := dirs[i].rotated(Vector3.UP, -dyaw * (0.85 if c.tail else 0.35))
			now = now.lerp(want, kk).normalized() if now.dot(want) > -0.95 else want
			dirs[i] = now
			# waves, flicks and shakes lie on top and are not remembered, so they keep their full size
			if c.tail and waving:
				var q := (mid + i + 1) / chain
				var a := sin(phase * TAU - q * TAU) * 0.07 * clampf(v, 0.0, 1.5) * lerpf(0.5, 1.6, q) * (1.0 if legs else 1.6)
				if swim > 0.0: a += sin(TAU * _beat - q * 2.5) * 0.30 * calm * swim * lerpf(0.4, 1.3, q)
				if swish > 0.0: a += sin(TAU * 2.0 * _fid_t / _fid_d - i * 0.5) * 0.7 * swish * float(i + 1) / rest.size()
				if sh > 0.0: a += sin(TAU * 9.0 * _shake_t - 2.0 - i * 0.8) * 0.55 * sh
				now = now.rotated(Vector3.UP, a)
			elif sh > 0.0:
				now = now.rotated(base.z, sin(TAU * 9.0 * _shake_t - 1.6 - i * 0.7) * (0.75 if ch.has("ear") else 0.3) * sh)
			elif flick != 0.0 and chain_i == _fid_i:
				now = now.rotated(base.z, flick * (float(i) + 1.0) * (signf(where.x) if where.x != 0.0 else 1.0))
			if i < bones.size():
				bend = _turn_to(rest[i], now)
				skel.set_bone_pose(bones[i], Transform3D(bend, where))
			pts[i] = where
			where += now * lens[i]
		pts[rest.size()] = where
		c.dir = dirs
		c.at = pts
	_face(dt, back)

	# ---- fins and wings
	for f in flesh.fins:
		var a := sin(time * (2.2 + 5.0 * swim) + _seed) * (0.10 + 0.35 * swim) * float(f.side)
		var b := _att_basis(f.u)
		skel.set_bone_pose(f.b, Transform3D(b * Basis(Vector3(0, 0, 1), a * (1.0 - _skimmed)) * Basis(Vector3.UP, lerpf(0.25 * float(f.side) * clampf(v * 0.2, 0.0, 1.0), -1.1 * float(f.side), _skimmed)), _att(f.u, f.at)))
	var stretch := _doing("wings", 0.4) if busy else 0.0
	var held := 0.25 * wade * (1.0 - swim)
	_wing = maxf(_fly, maxf(held, 0.7 * stretch))
	var droop := 0.25 * clampf(v / 8.0, 0.0, 1.0) * _gl
	for w in flesh.wings:
		var s: float = w.side
		var b := _att_basis(w.u)
		# the outer half follows a fifth of a beat behind the inner one
		var full := minf(_fly / 0.7, 1.0) * calm      # 0.7 is what flying without gliding reaches
		var beat := sin(TAU * _flap) * lerpf(0.60, 0.07, _gl) * full
		var tip := sin(TAU * (_flap - 0.20)) * lerpf(0.45, 0.05, _gl) * full - droop
		# at rest they stand half open on the back, their hollow side to the tail: seen from behind they are wings. In the air they lie flat
		var fold := 1.0 - _wing
		var up := 0.25 * held + 0.35 * stretch + fold * (0.34 + 0.07 * calm * sin(phase * TAU * 2.0) * clampf(v * 0.3, 0.0, 1.0))
		var in1 := b * Basis(Vector3.UP, -s * 0.50 * fold) * Basis(Vector3(0, 0, 1), s * (beat + up + 0.05 * sin(time * 1.3))) * Basis(w.way, s * 1.0 * fold)
		var root := _att(w.u, w.at)
		var arm: Vector3 = w.mid - w.at
		skel.set_bone_pose(w.b[0], Transform3D(in1, root))
		skel.set_bone_pose(w.b[1], Transform3D(in1 * Basis(Vector3.UP, -s * 0.45 * fold) * Basis(Vector3(0, 0, 1), s * tip), root + in1 * arm))
	_fresh = false


# where a paddling foot is: a slow push back and a quick return a little higher
func _stroke(q: Dictionary, high: float) -> Vector3:
	var l: Dictionary = q.l
	var foot: Vector3 = l.foot
	var ph := fposmod(_paddle + float(q.pair), 1.0)
	var z := 0.0
	var up := 0.0
	if ph < 0.65: z = -cos(PI * ph / 0.65)
	else:
		var k := (ph - 0.65) / 0.35
		z = cos(PI * k)
		up = sin(PI * k)
	var reach: float = l.len
	return Vector3(foot.x * 1.05, high - flesh.ride * 0.6 + 0.16 * reach * up, foot.z + z * reach * 0.38)


# what moves single balls of the spine: a tilted head, a shiver from nose to tail, the shake of a wet animal
func _wriggle(body: Transform3D) -> void:
	var nn := _sp.size()
	var tilt := _doing("tilt", 0.35)
	if tilt > 0.0: _sp[nn - 1] = _sp[nn - 1] * Transform3D(Basis(Vector3(0, 0, 1), 0.25 * tilt), Vector3.ZERO)
	if _fid == "shiver":
		var k := _fid_t / _fid_d
		var amp := 0.03 * _ease(k, 0.2) * _fid_w * (0.5 if less_motion else 1.0)
		var side := body.basis.x.normalized() * sin(TAU * 14.0 * _fid_t)
		for i in nn:
			var off := (float(i) / (nn - 1) - (1.2 - 1.4 * k)) / 0.35
			_sp[i].origin += side * amp * exp(-off * off)
	if _shake_t >= 0.0:
		var amp := 0.20 * sin(PI * _shake_t / 0.9) * (0.5 if less_motion else 1.0)
		for i in nn:
			var u := float(i) / (nn - 1)
			var a := amp * lerpf(1.0, 0.45, u) * sin(TAU * 9.0 * _shake_t + u * 2.0)
			_sp[i] = _sp[i] * Transform3D(Basis(Vector3(0, 0, 1), a), Vector3.ZERO)


# a bone made longer along its own direction
static func _longer(d: Vector3, k: float) -> Basis:
	var a := d * (k - 1.0)
	return Basis(Vector3.RIGHT + a * d.x, Vector3.UP + a * d.y, Vector3.BACK + a * d.z)


func _solve(q: Dictionary, foot: Vector3, bas: Basis, lift: float) -> void:
	var l: Dictionary = q.l
	var root := _att(l.u, l.root)
	var l1: float = l.l1
	var l2: float = l.l2
	var to := foot - root
	var most := (l1 + l2) * 0.998
	# soft clay: a leg pulled beyond its length stretches a little instead of leaving the ground
	var far := to.length()
	var long := 1.0
	if far > most:
		long = minf(far / most, 1.3)
		l1 *= long
		l2 *= long
		if far > most * long: foot = root + to / far * most * long
	var knee := FleshBaker.knee_of(root, foot, l1, l2, bas * (l.pole as Vector3))
	var b: Array = l.b
	var r1 := _turn_to(q.d1, (knee - root).normalized())
	var r2 := _turn_to(q.d2, (foot - knee).normalized())
	var shin := r2
	if long > 1.0:
		r1 = r1 * _longer(q.d1, long)
		r2 = r2 * _longer(q.d2, long)
	skel.set_bone_pose(b[0], Transform3D(r1, root))
	skel.set_bone_pose(b[1], Transform3D(r2, knee))
	var toe := Basis(Vector3.RIGHT, -minf(lift * 3.2, 0.9)) if l.has("knee") and lift > 0.0 else Basis()
	if not l.has("walks") or l.walks: skel.set_bone_pose(b[2], Transform3D(_lie * toe, foot))
	else: skel.set_bone_pose(b[2], Transform3D(shin, foot))


func _face(dt: float, back: Transform3D) -> void:
	_next_blink -= dt
	if _next_blink < 0.0:
		_next_blink = randf_range(1.4, 5.0)
		_blink = 1.0
	_blink = maxf(_blink - dt * 6.5, 0.0)
	var shut := sin(_blink * PI)
	var close := clampf(maxf(shut, asleep) - 0.35 * scared + 0.18 * angry + 0.4 * limp, -0.35, 1.0)
	if _f_t >= 0.0: close = lerpf(close, 1.0, smoothstep(0.0, 0.03, _f_t) * (1.0 - smoothstep(0.18, 0.26, _f_t)))
	var yawn := _doing("yawn", 0.35) * (2.0 if less_motion else 1.0) if _fid != "" else 0.0
	if yawn > 0.0: close = lerpf(close, 1.0, yawn)
	for e in flesh.eyes:
		var pos: Vector3
		var b := _att_basis(e.u).orthonormalized()
		if e.on >= 0:
			var pose := skel.get_bone_pose(e.on)
			pos = pose * ((e.at as Vector3) - flesh.rest[e.on])
			b = pose.basis
		else: pos = _att(e.u, e.at)
		var face: Vector3 = e.face
		var want := b * face
		if look.is_finite():
			var to := (back * look - pos).normalized()
			var lim := 0.62
			var ang := want.angle_to(to)
			want = to if ang < lim else want.slerp(to, lim / ang)
		elif not less_motion:
			var k := floorf(time * 0.9 + _seed)
			want = (want + b * Vector3(sin(k * 12.9) * 0.28, cos(k * 7.7) * 0.16, 0)).normalized()
		skel.set_bone_pose(e.b, Transform3D(_turn_to(face, want), pos))
		var x := Vector3.UP.cross(-face).normalized()
		skel.set_bone_pose(e.lid, Transform3D(b * Basis(x, -1.15 * close), pos))
	if flesh.jaw.is_empty(): return
	_voice = maxf(_voice - dt, 0.0)
	var open := maxf(gape, 0.8 * yawn)
	if _voice > 0.0: open = maxf(open, 0.35 + 0.55 * sin(PI * _voice / _voice_len))
	if chew > 0.0: open = maxf(open, (0.28 + 0.28 * sin(time * 17.0)) * chew)
	open = maxf(open, _open)
	# a snap shuts at once
	if (_bite_t >= BITE_SNAP or _munch_t >= 0.27) and open <= _open + 0.001: _gape = minf(_gape, open + 0.15)
	open = maxf(open, 0.25 * pant + 0.06 * pant * sin(time * 9.0))
	_gape = lerpf(_gape, open, 1.0 - exp(-26.0 * dt))
	var j := flesh.jaw
	var base := _att_basis(j.u)
	var s: float = j.sgn
	skel.set_bone_pose(j.b, Transform3D(base * Basis(Vector3.RIGHT, s * (_gape * 0.85 - FleshBaker.JAW_OPEN * 0.94)), _att(j.u, j.at)))
