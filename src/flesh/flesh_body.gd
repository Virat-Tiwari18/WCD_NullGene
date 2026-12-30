class_name FleshBody
extends Node3D
## One animal: a baked Flesh with its bones moved every frame. Nothing is a recorded animation: feet are planted on the ground and stepped by the
## distance walked, knees and elbows follow, tails and feelers trail behind. Works for any number of legs, also none (then it hops).
## The view sets `at`, `yaw`, `vel` and the moods, then calls step(dt).

const SHADERS := "res://src/flesh/shaders/"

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
var _bite := 0.0


static func materials(looks: Looks, shock := false) -> Array[ShaderMaterial]:
	var m := ShaderMaterial.new()
	m.shader = load(SHADERS + "flesh.gdshader")
	m.set_shader_parameter("tex_clay", load("res://assets/textures/tex_clay.png"))
	var e := ShaderMaterial.new()
	e.shader = load(SHADERS + "flesh_eye.gdshader")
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
	m.set_shader_parameter("pale_colour", looks.base.lerp(Color("efe0c0"), 0.80))
	m.set_shader_parameter("paw_colour", looks.base.lerp(looks.second, 0.35).darkened(0.22))
	m.set_shader_parameter("gland_colour", Color("ffd21f") if shock else (Color("e8327c") if absf(looks.base.h - 0.93) > 0.10 else Color("8fe02a")))
	m.set_shader_parameter("gland_glow", 0.35 if shock else 0.0)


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
	for q in _feet:
		var r := keys.find(snappedf((q.l.foot as Vector3).z, 0.12))
		var side: float = q.l.side
		q.off = fposmod((0.0 if side > 0.0 else (0.5 if side < 0.0 else 0.25)) + r * (0.5 + 0.08) , 1.0)
		n += 1
	for t in f.tails: _chains.append(_chain_of(t, 5.0))
	for t in f.stalks: _chains.append(_chain_of(t, 9.0 + 14.0 * float(t.stiff)))
	_fresh = true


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
	_bite = 1.0


func snap_feet() -> void:
	_fresh = true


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
		tp = clampf(atan2(f - b, 2.0 * span), -0.9, 0.9)
		tr = clampf(atan2(l - r, 1.2 * span), -0.6, 0.6)
	var ks := 1.0 if _fresh else 1.0 - exp(-9.0 * dt)
	var push := clampf(-_acc.dot(fwd) * ds * 0.010, -0.16, 0.16)
	_pitch = lerpf(_pitch, tp * 0.85 - push + (-0.18 * glide), ks)
	_roll = lerpf(_roll, tr * 0.55, ks)
	_lean = lerpf(_lean, clampf(_turn * minf(v, 4.0) * 0.035, -0.30, 0.30), ks)

	# ---- steps
	var mean := 0.4
	if legs:
		mean = 0.0
		for q in _feet: mean += float(q.l.len)
		mean /= _feet.size()
	var fast := clampf((v - 2.6) / 3.5, 0.0, 1.0)
	var cyc := clampf(mean * lerpf(1.35, 2.3, fast), 0.34, 2.4) if legs else 0.85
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

	# ---- the body as a whole
	_squash_v += (1.0 - _squash) * 190.0 * dt
	_squash_v *= exp(-13.0 * dt)
	_squash = clampf(_squash + _squash_v * dt, 0.62, 1.4)
	var breath := sin(time * (2.0 + 7.0 * pant) + _seed) * (0.012 + 0.022 * pant)
	var sq := _squash * (1.0 + breath) * (1.0 - 0.42 * limp)
	var wide := 1.0 / sqrt(sq)
	var low := 1.0 - 0.40 * crouch - 0.55 * asleep - 0.55 * limp
	var high := flesh.ride * low
	if legs and v > 0.12: high += (cos(phase * TAU * 2.0) * 0.022 * (1.0 + fast)) * flesh.ride
	elif not legs: high = maxf(flesh.ride * sq, 0.02) + hop
	if swim > 0.0: high = lerpf(high, flesh.ride * 0.35 + 0.05 * sin(time * 2.1 + _seed), swim)
	var bas := Basis(Vector3.RIGHT, _pitch) * Basis(Vector3(0, 0, 1), _roll + _lean) * Basis.from_scale(Vector3(wide, sq, wide))
	if legs and v > 0.12: bas = bas * Basis(Vector3(0, 0, 1), sin(phase * TAU) * 0.035) * Basis(Vector3.UP, sin(phase * TAU) * 0.05)
	var body := Transform3D(bas, Vector3(0, high, 0))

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
	if asleep > 0.0: lp = lerpf(lp, -0.35, asleep)
	_look_yaw = lerpf(_look_yaw, ly, 1.0 - exp(-7.0 * dt))
	_look_pitch = lerpf(_look_pitch, lp, 1.0 - exp(-7.0 * dt))

	# ---- the spine
	var nn := flesh.nodes.size()
	var mid := (nn - 1) / 2
	var wave := 0.05 * clampf(v, 0.0, 1.0) + 0.20 * swim * clampf(0.4 + v, 0.0, 1.0)
	var r := Basis()
	var p0 := flesh.nodes[mid]
	_sp[mid] = body * Transform3D(r, p0)
	var pos := p0
	var fronts := nn - 1 - mid
	_bite = maxf(_bite - dt * 3.4, 0.0)
	var lunge := sin(_bite * PI) * 0.20
	for i in range(mid + 1, nn):
		var w := (0.5 if i == nn - 1 else 0.5 / maxf(fronts - 1, 1)) if fronts > 1 else 1.0
		var wv := sin(phase * TAU - i * 0.9) * wave
		r = r * Basis(Vector3.UP, _look_yaw * w + wv) * Basis(Vector3.RIGHT, _look_pitch * w)
		pos += r * (flesh.nodes[i] - flesh.nodes[i - 1])
		_sp[i] = body * Transform3D(r, pos + Vector3(0, -lunge * 0.3, -lunge) * float(i - mid) / fronts)
	r = Basis()
	pos = p0
	for i in range(mid - 1, -1, -1):
		var wv := sin(phase * TAU + (mid - i) * 0.9) * wave
		r = r * Basis(Vector3.UP, clampf(_turn * 0.05, -0.35, 0.35) / maxf(mid, 1) + wv)
		pos += r * (flesh.nodes[i] - flesh.nodes[i + 1])
		_sp[i] = body * Transform3D(r, pos)
	for i in nn: skel.set_bone_pose(flesh.spine[i], _sp[i])

	# ---- feet
	var t := global_transform if is_inside_tree() else transform
	var back := t.affine_inverse()
	var duty := lerpf(0.64, 0.46, fast)
	var sw := 1.0 - duty
	var lead := Vector3(vel.x, 0, vel.y).normalized() * minf(cyc * duty * 0.5, mean * 0.75) * size if v > 0.05 else Vector3.ZERO
	for q in _feet:
		var l: Dictionary = q.l
		var foot: Vector3 = l.foot
		var hf: float = l.hf if l.has("hf") else 0.05
		var home := t * Vector3(foot.x * (1.0 + 0.12 * crouch + 0.5 * limp), 0, foot.z * (1.0 + 0.06 * crouch))
		home.y = _g(home.x, home.z)
		q["home"] = home
		var w: Vector3
		if _fresh:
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
			lift = sin(PI * s) * (0.16 + 0.22 * fast) * float(l.len)
			q.plant = to
		else:
			q.swing = false
			w = q.plant
			if Vector2(w.x - home.x, w.z - home.z).length() > float(l.len) * size * 1.05:
				q.plant = home
				w = home
		var loc := back * w
		loc.y += hf + lift
		var free := maxf(flying, swim)
		if free > 0.0:
			var kick := phase * TAU + float(q.off) * TAU + time * (5.0 if swim > 0.5 else 0.0)
			var f2 := Vector3(foot.x * 0.95, high - flesh.ride * lerpf(0.72, 0.62, swim) + 0.05 * sin(kick), foot.z + (0.10 * cos(kick) if swim > 0.3 else 0.12))
			loc = loc.lerp(f2, free)
		q.now = q.now.lerp(loc, 1.0 if _fresh else 1.0 - exp(-38.0 * dt))
		_solve(q, q.now, bas, lift)

	# ---- hands
	for q in _hands:
		var l: Dictionary = q.l
		var rest: Vector3 = _att(l.u, l.foot)
		var swing := sin(phase * TAU + (PI if float(l.side) > 0.0 else 0.0)) * clampf(v * 0.25, 0.0, 1.0) * 0.16 * float(l.len)
		var to := rest + Vector3(0, absf(swing) * 0.3 + 0.012 * sin(time * 1.7 + _seed), swing)
		if hold > 0.0:
			var m := _att(flesh.mouth_u, flesh.mouth) + Vector3(float(l.side) * 0.09, -0.10 + 0.03 * sin(time * 9.0) * chew, -0.10)
			to = to.lerp(m, hold)
		if flying > 0.0: to = to.lerp(rest + Vector3(float(l.side) * 0.12, 0.16, 0.05), flying * (1.0 - hold))
		q.now = q.now.lerp(to, 1.0 if _fresh else 1.0 - exp(-16.0 * dt))
		_solve(q, q.now, _att_basis(l.u), 0.0)

	# ---- things that trail behind
	var pull := back.basis * Vector3(_acc.x, 0, _acc.y) * 0.012
	for c in _chains:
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
			if c.tail:
				want = want.rotated(Vector3.UP, sin(time * (2.0 + 9.0 * wag) - i * 0.7 + _seed) * (0.05 + 0.13 * wag + 0.06 * clampf(v, 0.0, 1.5)) + sin(phase * TAU - i * 0.8) * 0.05)
				if scared > 0.0: want = want.lerp(Vector3(0, -0.9, 0.5), scared * 0.6)
			else:
				want = want.rotated(base.x, sin(time * 1.9 + i + _seed) * 0.05 - 0.25 * scared * (1.0 if ch.has("ear") else 0.3))
			want = (want - pull * (0.4 + i * 0.35) * (0.3 if ch.has("ear") else 1.0)).normalized()
			var now := dirs[i].rotated(Vector3.UP, -dyaw * (0.85 if c.tail else 0.35))
			now = now.lerp(want, kk).normalized() if now.dot(want) > -0.95 else want
			dirs[i] = now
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
		skel.set_bone_pose(f.b, Transform3D(b * Basis(Vector3(0, 0, 1), a) * Basis(Vector3.UP, 0.25 * float(f.side) * clampf(v * 0.2, 0.0, 1.0)), _att(f.u, f.at)))
	_wing = lerpf(_wing, clampf(glide + flying * 0.7, 0.0, 1.0), 1.0 - exp(-10.0 * dt))
	for w in flesh.wings:
		var s: float = w.side
		var b := _att_basis(w.u)
		var beat := sin(time * (15.0 if glide < 0.5 else 3.0)) * (0.55 if glide < 0.5 else 0.07) * _wing
		var fold := 1.0 - _wing
		var in1 := b * Basis(Vector3.UP, -s * 1.05 * fold) * Basis(Vector3(0, 0, 1), s * (beat - 0.25 * fold + 0.05 * sin(time * 1.3)))
		var root := _att(w.u, w.at)
		var arm: Vector3 = w.mid - w.at
		skel.set_bone_pose(w.b[0], Transform3D(in1, root))
		skel.set_bone_pose(w.b[1], Transform3D(in1 * Basis(Vector3.UP, -s * 0.9 * fold) * Basis(Vector3(0, 0, 1), s * beat * 0.6), root + in1 * arm))
	_fresh = false


func _solve(q: Dictionary, foot: Vector3, bas: Basis, lift: float) -> void:
	var l: Dictionary = q.l
	var root := _att(l.u, l.root)
	var l1: float = l.l1
	var l2: float = l.l2
	var to := foot - root
	var most := (l1 + l2) * 0.998
	if to.length() > most: foot = root + to.normalized() * most
	var knee := FleshBaker.knee_of(root, foot, l1, l2, bas * (l.pole as Vector3))
	var b: Array = l.b
	var r1 := _turn_to(q.d1, (knee - root).normalized())
	var r2 := _turn_to(q.d2, (foot - knee).normalized())
	skel.set_bone_pose(b[0], Transform3D(r1, root))
	skel.set_bone_pose(b[1], Transform3D(r2, knee))
	var toe := Basis(Vector3.RIGHT, -minf(lift * 3.2, 0.9)) if l.has("knee") and lift > 0.0 else Basis()
	if not l.has("walks") or l.walks: skel.set_bone_pose(b[2], Transform3D(Basis(Vector3.RIGHT, _pitch) * toe, foot))
	else: skel.set_bone_pose(b[2], Transform3D(r2, foot))


func _face(dt: float, back: Transform3D) -> void:
	_next_blink -= dt
	if _next_blink < 0.0:
		_next_blink = randf_range(1.4, 5.0)
		_blink = 1.0
	_blink = maxf(_blink - dt * 6.5, 0.0)
	var shut := sin(_blink * PI)
	var close := clampf(maxf(shut, asleep) - 0.35 * scared + 0.18 * angry + 0.4 * limp, -0.35, 1.0)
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
	var open := gape
	if _voice > 0.0: open = maxf(open, 0.35 + 0.55 * sin(PI * _voice / _voice_len))
	if chew > 0.0: open = maxf(open, (0.28 + 0.28 * sin(time * 17.0)) * chew)
	if _bite > 0.0: open = maxf(open, 1.15 * smoothstep(0.45, 0.8, _bite))
	open = maxf(open, 0.25 * pant + 0.06 * pant * sin(time * 9.0))
	_gape = lerpf(_gape, open, 1.0 - exp(-26.0 * dt))
	var j := flesh.jaw
	var base := _att_basis(j.u)
	var s: float = j.sgn
	skel.set_bone_pose(j.b, Transform3D(base * Basis(Vector3.RIGHT, s * (_gape * 0.85 - FleshBaker.JAW_OPEN * 0.94)), _att(j.u, j.at)))
