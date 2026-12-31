class_name FleshBaker
extends RefCounted
## Turns a Design into one skin of clay with bones in it. The soft parts (spine, limbs, jaws, tail, toes) are one field of round cones that melt
## into each other (smooth minimum, the way metaballs do); a net is laid over the surface of that field. The hard parts (claws, teeth, horns, fins, lids) are swept shapes.
## bake() touches no nodes and no rendering, so it can run on a worker thread. Flesh.finish() makes the mesh afterwards.

const HERD := 0.046
const FINE := 0.031
const DRAFT := 0.066
const JAW_OPEN := 0.42           # the jaws are baked open, or the lips would melt shut
const K_SPINE := 0.06

enum Kind { MOUND, LEG, FOOT, ARM, HAND, TAIL, SNOUT, JAW }

var d: Design
var steps := PackedInt32Array()
var branch := 0
var cell := HERD
var o: Flesh

# the spine, cut into short round cones
var _sa := PackedVector3Array()
var _sba := PackedVector3Array()
var _sinv := PackedFloat32Array()
var _sr := PackedFloat32Array()
var _sdr := PackedFloat32Array()
var _sw := PackedFloat32Array()
var _su := PackedFloat32Array()
var _sdu := 0.0
# round cones of the limbs, in the space of their group
var _pa := PackedVector3Array()
var _pba := PackedVector3Array()
var _pinv := PackedFloat32Array()
var _pr := PackedFloat32Array()
var _pdr := PackedFloat32Array()
var _pb := PackedInt32Array()
var _pn := PackedInt32Array()
var _pp := PackedInt32Array()
# groups of them
var _gf := PackedInt32Array()
var _gn := PackedInt32Array()
var _gc := PackedVector3Array()
var _gs := PackedVector3Array()
var _gm := PackedFloat32Array()
var _gr := PackedFloat32Array()
var _g0 := PackedFloat32Array()
var _g1 := PackedFloat32Array()
var _gk := PackedInt32Array()
var _gl := PackedInt32Array()    # which leg or arm it belongs to, below 0 for everything else
var _limb := -1
# the shell: a cap over the back
var _shell := false
var _sh_u := 0.4
var _sh_half := 0.3
var _sh_ang := 1.2
var _sh_lift := 0.07
var _sh_form := 0
# the surfaces
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _b := PackedInt32Array()
var _w := PackedFloat32Array()
var _h := PackedFloat32Array()   # 1 = a hard piece
var _i := PackedInt32Array()
var _soft_only := false


static func bake(design: Design, p_steps: PackedInt32Array, p_branch: int, p_cell := HERD, draft := false) -> Flesh:
	var k := FleshBaker.new()
	k.d = design.copy()
	k.steps = p_steps.duplicate()
	k.branch = p_branch
	k.cell = p_cell
	k.o = Flesh.new()
	k._soft_only = draft
	k._run()
	return k.o


func _hunter(f: int) -> bool:
	return branch & (1 << f) != 0


func _run() -> void:
	o.design = d
	o.steps = steps
	o.cell = cell
	_make_spine()
	for i in d.spine.size():
		var q := d.spine[i]
		o.nodes.append(Vector3(0, q.x, q.y))
		o.spine.append(_bone(Vector3(0, q.x, q.y)))
	_shell_on()
	_limbs()
	_head()
	_eyes()
	_tails()
	_net()
	_hard_parts()
	o.pack(_v, _n, _c, _b, _w, _h, _i)


func _bone(at: Vector3) -> int:
	o.rest.append(at)
	return o.rest.size() - 1


# --------------------------------------------------------------------- the field

func _make_spine() -> void:
	var spans := d.spine.size() - 1
	var cuts := spans * 2
	_sdu = 1.0 / cuts
	for i in cuts:
		var a := d.at(float(i) / cuts)
		var b := d.at(float(i + 1) / cuts)
		var pa := Vector3(0, a.x, a.y)
		var ba := Vector3(0, b.x, b.y) - pa
		_sa.append(pa)
		_sba.append(ba)
		_sinv.append(1.0 / maxf(ba.length_squared(), 1e-6))
		_sr.append(a.z)
		_sdr.append(b.z - a.z)
		_sw.append(2.0 / (a.w + b.w))
		_su.append(float(i) / cuts)


## A chain of round cones. pts in body space; bones: one per cone; scale squeezes the group round its first point (0.5 = half as thick that way).
func _chain(pts: Array[Vector3], radii: Array[float], bones: Array[int], k0: float, k1: float, kind: int, squeeze := Vector3.ONE) -> int:
	var c := Vector3.ZERO
	for p in pts: c += p
	c /= pts.size()
	var inv := Vector3(1.0 / squeeze.x, 1.0 / squeeze.y, 1.0 / squeeze.z)
	_gf.append(_pa.size())
	var far := 0.0
	var cones := maxi(pts.size() - 1, 1)
	for i in cones:
		var a := (pts[i] - c) * inv
		var b := (pts[mini(i + 1, pts.size() - 1)] - c) * inv
		var ra := radii[i]
		var rb := radii[mini(i + 1, radii.size() - 1)]
		_pa.append(a)
		_pba.append(b - a)
		_pinv.append(1.0 / maxf((b - a).length_squared(), 1e-6))
		_pr.append(ra)
		_pdr.append(rb - ra)
		_pb.append(bones[i])
		_pn.append(bones[i + 1] if i + 1 < bones.size() else -1)
		_pp.append(bones[i - 1] if i > 0 else -1)
		far = maxf(far, maxf((a * squeeze).length() + ra * _max3(squeeze), (b * squeeze).length() + rb * _max3(squeeze)))
	_gn.append(cones)
	_gc.append(c)
	_gs.append(inv)
	_gm.append(minf(squeeze.x, minf(squeeze.y, squeeze.z)))
	_gr.append(far)
	_g0.append(k0)
	_g1.append(k1)
	_gk.append(kind)
	_gl.append(_limb if _limb >= 0 else -1 - kind)
	return _gf.size() - 1


static func _max3(v: Vector3) -> float:
	return maxf(v.x, maxf(v.y, v.z))


var _near_u := 0.0
func _spine_sdf(p: Vector3) -> float:
	var best := 1e9
	for i in _sa.size():
		var q := p - _sa[i]
		q.x *= _sw[i]
		var ba := _sba[i]
		var h := clampf(q.dot(ba) * _sinv[i], 0.0, 1.0)
		var e := (q - ba * h).length() - _sr[i] - _sdr[i] * h
		if e < best:
			var gap := best - e
			best = e
			_near_u = _su[i] + _sdu * h
			if gap < K_SPINE: best -= (K_SPINE - gap) * (K_SPINE - gap) / (4.0 * K_SPINE)
		elif e - best < K_SPINE:
			best -= (K_SPINE - e + best) * (K_SPINE - e + best) / (4.0 * K_SPINE)
	return best


## Whether p is under the shell: below 0 inside the cap.
func _shell_sdf(p: Vector3, ds: float) -> float:
	var u := _near_u
	var c := d.at(u)
	var fr := d.frame(u)
	var q := p - Vector3(0, c.x, c.y)
	var ang := absf(atan2(q.x, q.dot(fr.y)))
	var x := (u - _sh_u) / _sh_half
	var edge := maxf(absf(x) - 1.0, 0.0) * _sh_half * 1.6
	var side := (ang - _sh_ang * sqrt(maxf(1.0 - x * x * 0.72, 0.0))) * (c.z + _sh_lift)
	var lift := _sh_lift * (1.0 - 0.35 * x * x)
	match _sh_form:
		1: lift *= 0.62 + 0.5 * fposmod(u * 7.0 / maxf(_sh_half * 2.0, 0.2), 1.0)
		2: lift *= 0.8 + 0.35 * absf(sin(ang * 3.0))
	return maxf(ds - lift, maxf(edge, side))


func _sdf(p: Vector3) -> float:
	var ds := _spine_sdf(p)
	var r := ds
	for g in _gf.size():
		var q := p - _gc[g]
		if q.length() - _gr[g] > r + _g0[g]: continue
		q *= _gs[g]
		var best := 1e9
		var t := 0.0
		var f := _gf[g]
		var n := _gn[g]
		for i in range(f, f + n):
			var z := q - _pa[i]
			var ba := _pba[i]
			var h := clampf(z.dot(ba) * _pinv[i], 0.0, 1.0)
			var e := (z - ba * h).length() - _pr[i] - _pdr[i] * h
			if e < best:
				best = e
				t = (i - f + h) / n
		best *= _gm[g]
		var k := lerpf(_g0[g], _g1[g], t)
		var m := k - absf(r - best)
		r = minf(r, best)
		if m > 0.0: r -= m * m / (4.0 * k)
	if _shell and ds < _sh_lift + cell * 3.0: r = minf(r, _shell_sdf(p, ds))
	return r


## The place on the skin of the spine in the local direction dir at u. Fills _pn3 with the normal.
var _normal := Vector3.UP
func skin_at(u: float, dir: Vector3) -> Vector3:
	var c := d.at(u)
	var way := (d.frame(u) * dir).normalized()
	var p := Vector3(0, c.x, c.y)
	for k in 40:
		var s := _spine_sdf(p)
		if s > -0.002: break
		p += way * maxf(-s * 0.9, 0.004)
	var e := 0.01
	var s0 := _spine_sdf(p)
	_normal = Vector3(_spine_sdf(p + Vector3(e, 0, 0)) - s0, _spine_sdf(p + Vector3(0, e, 0)) - s0, _spine_sdf(p + Vector3(0, 0, e)) - s0).normalized()
	if absf(p.x) < 0.004:
		p.x = 0.0
		_normal.x = 0.0
		_normal = _normal.normalized()
	return p


## Right, left or both sides of a part: [[mirror sign, direction]].
static func _sides(p: Dictionary) -> Array:
	var v: Vector3 = p.d
	match int(p.s):
		Design.Side.PAIR: return [[1.0, Vector3(maxf(absf(v.x), 0.05), v.y, v.z)], [-1.0, Vector3(-maxf(absf(v.x), 0.05), v.y, v.z)]]
		Design.Side.RIGHT: return [[1.0, Vector3(absf(v.x), v.y, v.z)]]
		Design.Side.LEFT: return [[-1.0, Vector3(-absf(v.x), v.y, v.z)]]
	return [[0.0, Vector3(0, v.y, v.z)]]


# --------------------------------------------------------------------- pointing at a body

## The field of the spine alone, built once for a design, so a pointer can be laid on the skin without baking.
static func spine_field(design: Design) -> FleshBaker:
	var k := FleshBaker.new()
	k.d = design.copy()
	k._make_spine()
	return k


## Where a ray meets the skin of the spine, in body space: {hit, at, u, t}. When it misses, the point of the ray that passed closest.
## Only on a baker made by spine_field. dir must be of length 1.
func skin_ray(from: Vector3, dir: Vector3) -> Dictionary:
	var t := 0.0
	var best := 1e9
	var best_t := 0.0
	var best_u := 0.5
	var far := from.length() + 6.0
	for k in 200:
		var s := _spine_sdf(from + dir * t)
		if s < best:
			best = s
			best_t = t
			best_u = _near_u
		if s < 0.002: break
		t += maxf(s * 0.8, 0.008)
		if t > far: break
	return {"hit": best < 0.002, "at": from + dir * best_t, "u": best_u, "t": best_t}


# --------------------------------------------------------------------- limbs

static func knee_of(root: Vector3, foot: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var to := foot - root
	var dist := clampf(to.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var dir := to.normalized() if to.length() > 1e-5 else Vector3.DOWN
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var side := (pole - dir * pole.dot(dir))
	side = side.normalized() if side.length() > 1e-4 else Vector3(0, 0, -1)
	return root + dir * a + side * sqrt(maxf(l1 * l1 - a * a, 0.0))


func _limbs() -> void:
	var legs: Array[Dictionary] = []
	var s := steps[Kin.LEGS]
	if s > 0:
		var row := 0
		for p in d.of_family(Kin.LEGS):
			for sd: Array in _sides(p):
				var at := skin_at(p.u, sd[1])
				legs.append({"p": p, "side": sd[0], "row": row, "at": at, "out": _normal, "len": [0.46, 0.68, 0.78][s - 1] * float(p.l)})
			row += 1
		for l in legs:
			# legs that stand close together are thinner: they stay legs and do not melt into a curtain
			var room := 1.0
			for q in legs: if not is_same(q, l) and q.side == l.side: room = minf(room, (q.at as Vector3).distance_to(l.at))
			l.th = minf([0.105, 0.095, 0.10][s - 1] * float(l.p.t), maxf(room * 0.26, 0.055))
			l.root = (l.at as Vector3) - (l.out as Vector3) * float(l.th) * 0.7
			l.wide = _foot_out(l.p, l.side, l.root, l.out, l.len, l.th)
		_apart(legs)
	# how high it stands: the shorter legs decide, long ones bend
	var low := 0.0
	for q in d.spine: low = minf(low, q.x - q.z)
	var ride := -low
	if not legs.is_empty():
		var reach: Array[float] = []
		for l in legs:
			var wide := (l.wide as Vector3).length()                                             # set wide it stands lower
			reach.append(sqrt(maxf(pow(float(l.len) * (0.86 if s > 1 else 0.95), 2.0) - wide * wide, 0.01)) - (l.root as Vector3).y)
		reach.sort()
		ride = maxf(reach[reach.size() / 3], -low + [0.15, 0.20, 0.24][s - 1])
		# a leg gets down to the ground from wherever a hand has put it
		for l in legs: l.len = maxf(float(l.len), Vector2((l.wide as Vector3).length(), (l.root as Vector3).y + ride - float(l.th) * 0.8).length() * 1.05)
	o.ride = ride
	var n := 0
	for l in legs:
		_limb = n
		n += 1
		_leg(l, s, -ride)
	s = steps[Kin.ARMS]
	if s > 0:
		for p in d.of_family(Kin.ARMS):
			for sd: Array in _sides(p):
				var at := skin_at(p.u, sd[1])
				_limb = n
				n += 1
				_arm(p, sd[0], at, _normal, s, -ride)
	_limb = -1


# Feet stand beside each other and never in each other, or they would grow together and tear with the first step.
func _apart(legs: Array[Dictionary]) -> void:
	for k in 8:
		var moved := false
		for i in legs.size():
			for j in range(i + 1, legs.size()):
				var a := legs[i]
				var b := legs[j]
				if float(a.side) * float(b.side) < 0.0: continue
				var off: Vector3 = (b.root as Vector3) + (b.wide as Vector3) - (a.root as Vector3) - (a.wide as Vector3)
				var need := (float(a.th) + float(b.th)) * 1.3
				var gap := sqrt(maxf(need * need - off.x * off.x, 0.0))
				if absf(off.z) >= gap - 0.002: continue
				var hips := (b.root as Vector3).z - (a.root as Vector3).z
				var way := signf(hips) if absf(hips) > 0.02 else (1.0 if float(b.p.u) < float(a.p.u) else -1.0)      # the head is at -z
				var by := (gap - off.z * way) * 0.5 * way
				a.wide = (a.wide as Vector3) - Vector3(0.0, 0.0, by)
				b.wide = (b.wide as Vector3) + Vector3(0.0, 0.0, by)
				moved = true
		if not moved: return


# how far beside its root a foot stands: a little outwards, past the belly if that is in the way, and where a hand has put it
func _foot_out(p: Dictionary, sg: float, root: Vector3, out: Vector3, ln: float, th: float) -> Vector3:
	var to := Vector3(sg * ln * 0.10 + out.x * ln * 0.16, 0.0, out.z * ln * 0.10)
	if sg != 0.0:
		var belly := 0.0
		for q in d.spine: if q.x < root.y and absf(q.y - root.z) < q.z + 0.1: belly = maxf(belly, q.z * q.w)
		to.x = sg * maxf(absf(root.x + to.x), minf(belly, absf(root.x) + 0.3) + th * 0.5) - root.x
	to += Vector3((sg if sg != 0.0 else 1.0) * float(p.get("fx", 0.0)), 0.0, float(p.get("fz", 0.0)))
	if sg != 0.0: to.x = sg * maxf(sg * (root.x + to.x), th * 1.2) - root.x               # left stays left, right stays right
	return to


func _leg(l: Dictionary, s: int, floor_y: float) -> void:
	var p: Dictionary = l.p
	var root: Vector3 = l.root
	var out: Vector3 = l.out
	var sg: float = l.side
	var ln: float = l.len
	var th: float = l.th
	var hf := th * (0.75 if s > 1 else 0.9)
	var spread := Vector3(out.x, 0, out.z * 0.6)
	var foot := Vector3(root.x, floor_y + hf, root.z) + (l.wide as Vector3)
	if foot.distance_to(root) > ln * 0.99: foot = root + (foot - root).normalized() * ln * 0.99
	var bend: float = p.b
	var pole := Vector3(sg * 0.45 + spread.x * 0.3, 0.1, -bend * 1.2 if absf(bend) > 0.12 else -0.15).normalized()
	var l1 := ln * 0.52
	var l2 := ln * 0.50
	var knee := knee_of(root, foot, l1, l2, pole)
	var b0 := _bone(root)
	var b1 := _bone(knee)
	var b2 := _bone(foot)
	var melt := clampf(th / 0.08, 0.5, 1.0)
	if s == 1:
		_chain([root, knee, foot], [th * 1.25, th * 1.05, th * 1.0], [b0, b1], 0.13 * melt, 0.05 * melt, Kind.LEG)
	else:
		_chain([root, root.lerp(knee, 0.45), knee, knee.lerp(foot, 0.4), foot], [th * 1.35, th * 1.18, th * 0.80, th * 0.82, th * 0.58], [b0, b0, b1, b1], 0.15 * melt, 0.035 * melt, Kind.LEG)
	var way := Vector3(sg * 0.22, 0, -1).normalized()
	var left := Vector3(way.z, 0, -way.x)
	var gy := foot.y - hf
	var form := int(p.k)
	var claw := s == 3 and _hunter(Kin.LEGS)
	var spring := s == 3 and not claw
	var big := 1.0 if s > 1 else 0.7
	var tips: Array[Vector3] = []
	if s > 1:
		match form:
			0, 3:
				var toes := 3
				var tl := th * (1.55 if form == 0 else 2.3) * (1.35 if spring else 1.0)
				var tr := th * (0.52 if form == 0 else 0.36)
				_chain([foot + Vector3(0, -hf * 0.15, 0) + way * th * 0.1, foot + Vector3(0, -hf * 0.35, 0) + way * th * 0.75], [th * 0.72, th * 0.66], [b2], 0.05, 0.05, Kind.FOOT)
				for k in toes:
					var a := (k - 1) * (0.42 if form == 0 else 0.62)
					var dir := (way * cos(a) + left * sin(a)).normalized()
					var base := foot + Vector3(0, -hf * 0.35, 0) + way * th * 0.45
					var tip := Vector3(foot.x, gy + tr * 0.92, foot.z) + dir * tl
					if form == 0: _chain([base, tip], [tr * 1.05, tr], [b2], 0.035, 0.02, Kind.FOOT)
					else: _chain([base, base.lerp(tip, 0.75), tip], [tr, tr * 0.8, tr * 1.6], [b2, b2], 0.035, 0.015, Kind.FOOT)
					tips.append(tip + dir * tr * 0.95 + Vector3(0, tr * 0.25, 0))
					tips.append(dir)
			1:
				_chain([foot, Vector3(foot.x, gy + th * 0.55, foot.z) + way * th * 0.22], [th * 0.66, th * 1.12], [b2], 0.04, 0.02, Kind.FOOT, Vector3(1, 1, 1))
			2:
				_chain([Vector3(foot.x, gy + th * 0.42, foot.z)], [th * 1.75], [b2], 0.05, 0.05, Kind.FOOT, Vector3(1, 0.36, 1))
	else:
		_chain([Vector3(foot.x, gy + th * 0.62, foot.z) + way * th * 0.35], [th * 1.12], [b2], 0.05, 0.05, Kind.FOOT, Vector3(1, 0.72, 1.1))
	if not tips.is_empty() and (form == 0 or claw):
		for k in range(0, tips.size(), 2):
			var cl := th * (0.95 if claw else 0.42) * big
			_claws.append([tips[k] - tips[k + 1] * th * 0.2, tips[k + 1], cl, th * (0.30 if claw else 0.24), b2])
	o.legs.append({"u": float(p.u), "root": root, "b": [b0, b1, b2], "l1": root.distance_to(knee), "l2": knee.distance_to(foot), "knee": knee, "foot": foot, "pole": pole, "hf": hf, "side": sg, "row": l.row, "len": ln, "spring": spring})


var _claws: Array = []           # [at, way, length, radius, bone]


func _arm(p: Dictionary, sg: float, at: Vector3, out: Vector3, s: int, floor_y: float) -> void:
	var ln: float = [0.30, 0.58, 0.66][s - 1] * p.l
	var th: float = [0.085, 0.072, 0.078][s - 1] * p.t
	var root := at - out * th * 0.6
	var walks: bool = s > 1 and root.y - floor_y < ln * 0.97 and p.t > 1.25
	var hand := root + Vector3(sg * ln * 0.20, -ln * 0.78, -ln * 0.26)
	if walks: hand = Vector3(root.x + sg * ln * 0.12, floor_y + th * 1.0, root.z - ln * 0.10)
	elif hand.y < floor_y + 0.12: hand.y = floor_y + 0.12
	var pole := Vector3(sg * 0.6, -0.1, 0.8).normalized()
	var l1 := ln * 0.5
	var l2 := ln * 0.5
	if hand.distance_to(root) > ln * 0.98: hand = root + (hand - root).normalized() * ln * 0.98
	var elbow := knee_of(root, hand, l1, l2, pole)
	var b0 := _bone(root)
	var b1 := _bone(elbow)
	var b2 := _bone(hand)
	var big := 1.35 if walks else 1.0
	_chain([root, elbow, elbow.lerp(hand, 0.5), hand], [th * 1.25, th * 0.85, th * 0.95 * big, th * 0.75 * big], [b0, b1, b1], 0.12, 0.03, Kind.ARM)
	var fwd := (hand - elbow).normalized()
	if walks: fwd = Vector3(sg * 0.1, -0.25, -1).normalized()
	var side := fwd.cross(Vector3.UP).normalized() if absf(fwd.y) < 0.95 else Vector3.RIGHT
	var up := side.cross(fwd).normalized()
	var claw := s == 3 and _hunter(Kin.ARMS)
	if s == 1:
		_chain([hand + fwd * th * 0.3], [th * 1.15], [b2], 0.04, 0.04, Kind.HAND)
	else:
		match int(p.k):
			0:
				_chain([hand, hand + fwd * th * 0.7], [th * 0.95 * big, th * 1.0 * big], [b2], 0.03, 0.03, Kind.HAND)
				for k in 4:
					var a := (k - 1) * 0.5
					var dir := (fwd * cos(a) + side * sin(a) - up * 0.18).normalized()
					var root2 := hand + fwd * th * 0.8
					if k == 3:
						dir = (fwd * 0.55 - side * sg * 0.9 - up * 0.3).normalized()
						root2 = hand + fwd * th * 0.25
					var tip := root2 + dir * th * (1.9 if k < 3 else 1.3)
					_chain([root2, tip], [th * 0.46 * big, th * 0.44 * big], [b2], 0.025, 0.012, Kind.HAND)
					if claw or walks: _claws.append([tip + dir * th * 0.2, (dir - up * 0.4).normalized(), th * 1.0, th * 0.28 * big, b2])
			1:
				_chain([hand, hand + fwd * th * 0.5], [th * 0.95, th * 1.05], [b2], 0.03, 0.03, Kind.HAND)
				for k in 2:
					var y := side * (1.0 if k == 0 else -1.0)
					var m := hand + fwd * th * 1.4 + y * th * 1.05
					_chain([hand + fwd * th * 0.5 + y * th * 0.4, m, hand + fwd * th * (3.0 if k == 0 else 2.6) + y * th * 0.35], [th * 0.62, th * 0.58, th * 0.26], [b2, b2], 0.03, 0.012, Kind.HAND)
			2:
				_chain([hand, hand + fwd * th * 1.3], [th * 0.9 * big, th * 1.35 * big], [b2], 0.04, 0.03, Kind.HAND, Vector3(1, 1, 1))
				_chain([hand + fwd * th * 0.4, hand + fwd * th * 1.1 - side * sg * th * 1.5], [th * 0.55, th * 0.55], [b2], 0.03, 0.015, Kind.HAND)
	o.arms.append({"u": float(p.u), "root": root, "b": [b0, b1, b2], "l1": root.distance_to(elbow), "l2": elbow.distance_to(hand), "knee": elbow, "foot": hand, "pole": pole, "hf": hand.y - floor_y, "side": sg, "row": o.arms.size() / 2, "len": ln, "walks": walks, "spring": false})


func _tails() -> void:
	var s := steps[Kin.TAIL]
	if s > 0:
		for p in d.of_family(Kin.TAIL):
			for sd: Array in _sides(p):
				var at := skin_at(p.u, sd[1])
				var out := _normal
				var r0: float = minf(d.at(p.u).z * 0.62, 0.17) * p.t
				var ln: float = [0.24, 0.86, 1.02][s - 1] * p.l
				var segs := 2 if s == 1 else 5
				var pts: Array[Vector3] = [at - out * r0 * 0.9]
				var radii: Array[float] = [r0 * 1.15]
				var bones: Array[int] = []
				var dir := out
				var curl: float = p.b
				for k in segs:
					var f := float(k + 1) / segs
					bones.append(_bone(pts[k]))
					pts.append(pts[k] + dir * (ln / segs + (r0 * 0.9 if k == 0 else 0.0)))
					radii.append(lerpf(r0, 0.045 * p.t + 0.012, pow(f, 0.8)))
					var axis := Vector3.RIGHT
					var bend := (0.10 + curl * 0.62) * (0.5 + f) - (0.55 if k == 0 and dir.y > -0.2 and curl < 0.3 else 0.0)
					dir = dir.rotated(axis, -bend).normalized()
				_chain(pts, radii, bones, 0.14, 0.03, Kind.TAIL)
				var tip := pts[segs]
				var tb := bones[segs - 1]
				if s > 1:
					var way := (tip - pts[segs - 1]).normalized()
					match int(p.k):
						0: _chain([tip + way * 0.05], [0.115 * p.t * (1.25 if s == 3 else 1.0)], [tb], 0.03, 0.03, Kind.TAIL)
						1: _hard.append(["fan", tip - way * 0.03, way, Vector3.RIGHT, 0.26 * p.t, 0.17 * p.t, tb, 1])
						2: _claws.append([tip - way * 0.03, way, 0.24 * p.t, 0.06 * p.t, tb])
				o.tails.append({"u": float(p.u), "b": bones, "pts": pts, "stiff": 0.0})


var _hard: Array = []


# --------------------------------------------------------------------- the head

func _head() -> void:
	var hq := d.at(1.0)
	var hc := Vector3(0, hq.x, hq.y)
	var r := hq.z
	var s := steps[Kin.MOUTH]
	o.head = hc
	o.head_r = r
	var list := d.of_family(Kin.MOUTH)
	var p: Dictionary = list[0] if not list.is_empty() else Design.part(Kin.MOUTH, 0, 1.0, d.local_dir(1.0, Vector3(0, -0.22, -1.0)), Design.Side.MIDDLE)
	var fr := d.frame(p.u)
	var f := (fr * Vector3(0, (p.d as Vector3).y, (p.d as Vector3).z)).normalized()
	var at := skin_at(p.u, Vector3(0, (p.d as Vector3).y, (p.d as Vector3).z))
	if p.u < 0.9:
		hc = Vector3(0, d.at(p.u).x, d.at(p.u).y)
		r = d.at(p.u).z
	var up := (Vector3.UP - f * f.y).normalized() if absf(f.y) < 0.98 else Vector3(0, 0, 1)
	o.mouth = at
	o.mouth_way = f
	o.mouth_u = p.u
	if s == 0 or list.is_empty(): return                    # nothing stands in for a mouth that has not been grown
	var size: float = [0.72, 1.0, 1.12][s - 1]
	var form := int(p.k)
	var ln: float = [0.26, 0.15, 0.16, 0.07][form] * p.l * size
	var ru: float = [0.115, 0.10, 0.13, 0.15][form] * p.t * size
	var wide: float = [1.12, 0.95, 1.35, 1.55][form]
	var jl: float = [0.0, -0.03, 0.10, 0.02][form]
	var jr: float = [0.085, 0.075, 0.13, 0.13][form] * p.t * size
	var rb := minf(r * 0.62, 0.30)
	var hinge := hc + f * r * 0.10 - up * r * 0.30
	var tip_u := at + f * ln + up * ru * (0.35 if form != 3 else 0.55)
	var hb := -2                                                  # rides on the spine
	_chain([hc + f * r * 0.25 + up * r * 0.05, tip_u], [rb, ru], [hb], 0.10, 0.05, Kind.SNOUT, Vector3(wide, 1, 1))
	var jd := f.rotated(Vector3.RIGHT, JAW_OPEN * _pitch_sign(f, up))
	o.snout_tip = tip_u + f * ru * 0.72 + up * ru * 0.55
	var reach := (tip_u - hinge).dot(f) + jl
	var tip_j := hinge + jd * reach
	var jb := _bone(hinge)
	_chain([hinge + jd * r * 0.12, tip_j], [rb * 0.72, jr], [jb], 0.05, 0.02, Kind.JAW, Vector3(wide, 1, 1))
	o.jaw = {"b": jb, "at": hinge, "way": jd, "up": up, "tip": tip_j, "r": jr, "wide": wide, "u": float(p.u), "sgn": _pitch_sign(f, up)}
	var ju := jd.cross(Vector3.RIGHT) * -1.0
	if ju.dot(up) < 0.0: ju = -ju
	_hard.append(["tongue", hinge + jd * reach * 0.25 + ju * jr * 0.7, tip_j + ju * jr * 0.55 - jd * jr * 0.3, jr * 0.6 * wide, jb, ju])
	if form == 1:
		_claws.append([tip_u - f * ru * 1.1, (f - up * 0.12).normalized(), ru * 3.7 * p.l, ru * 1.28, hb, -up * 0.9, 1.1])
		_claws.append([tip_j - jd * jr * 0.7, jd, jr * 2.6 * p.l, jr * 1.0, jb, up * 0.3, 1.1])
	elif s >= 2:
		var hunt := s == 3 and _hunter(Kin.MOUTH)
		var graze := s == 3 and not hunt
		var count := 5 if s == 2 else (6 if hunt else 7)
		for k in count:
			var a := (float(k) / (count - 1) - 0.5) * 2.0
			var th := a * 1.75
			var big := 1.0
			if hunt: big = 2.3 if (k == 1 or k == count - 2) else 1.25
			var pos := tip_j + (Vector3.RIGHT * sin(th) * wide + jd * cos(th)) * jr * 0.80 + ju * jr * 0.40
			if absf(th) > 1.45: pos -= jd * jr * 0.5
			_hard.append(["tooth", pos, ju, jr * (0.52 if hunt else 0.46) * big, jr * (0.22 if hunt else 0.27), jb, graze or s == 2])
			if hunt and (k == 1 or k == count - 2):
				_hard.append(["tooth", tip_u + (Vector3.RIGHT * sin(th * 0.9) * wide + f * cos(th * 0.9)) * ru * 0.80 - up * ru * 0.45, -up, ru * 1.0, ru * 0.22, hb, false])


## Which way round x turns f away from up.
static func _pitch_sign(f: Vector3, up: Vector3) -> float:
	return -1.0 if f.rotated(Vector3.RIGHT, 0.1).dot(up) > f.dot(up) else 1.0


func _eyes() -> void:
	var s := steps[Kin.EYES]
	var list := d.of_family(Kin.EYES)
	if s == 0 or list.is_empty(): return
	for p in list:
		for sd: Array in _sides(p):
			var at := skin_at(p.u, sd[1])
			var out := _normal
			var hunt := s == 3 and _hunter(Kin.EYES)
			var re: float = [0.100, 0.122, 0.128 if hunt else 0.155][s - 1] * p.t
			re = minf(re, d.at(p.u).z * 0.72)
			var fwd := o.mouth_way if p.u > 0.8 else Vector3(0, 0, -1)
			var face := (out * 0.75 + fwd * 0.75 + Vector3.UP * 0.05).normalized()
			var c := at + out * re * 0.22
			var b := -2
			var stalk := int(p.k) == 1 and s > 1
			if stalk:
				var ln: float = 0.26 * p.l
				var way := (out + Vector3.UP * 0.7).normalized()
				var a0 := at - out * 0.03
				var a1 := a0 + way * ln * 0.55
				var a2 := a1 + (way + Vector3.UP * 0.4).normalized() * ln * 0.45
				b = _bone(a0)
				var b2 := _bone(a1)
				_chain([a0, a1, a2], [re * 0.72, re * 0.50, re * 0.62], [b, b2], 0.07, 0.03, Kind.TAIL)
				o.stalks.append({"u": float(p.u), "b": [b, b2], "pts": [a0, a1, a2], "stiff": 0.6})
				b = b2
				c = a2 + way * re * 0.5
				face = (fwd * 0.9 + out * 0.35 + Vector3.UP * 0.05).normalized()
			_chain([c - face * re * 0.62], [re * 0.98], [b], 0.07, 0.07, Kind.MOUND)
			var eb := _bone(c)
			var lb := _bone(c)
			o.eyes.append({"b": eb, "lid": lb, "at": c, "r": re, "face": face, "u": float(p.u), "on": b, "side": sd[0], "sleepy": 0.34 if int(p.k) == 2 else 0.0, "brow": 0.35 if hunt else 0.0})
			_hard.append(["eye", o.eyes.size() - 1])


func _shell_on() -> void:
	var s := steps[Kin.SHELL]
	var list := d.of_family(Kin.SHELL)
	if s < 2 or list.is_empty(): return
	var p := list[0]
	_shell = true
	_sh_u = clampf(p.u, 0.25, 0.7)
	_sh_half = clampf(0.34 * p.l, 0.15, 0.5)
	_sh_ang = clampf(1.25 * p.t, 0.7, 1.9)
	_sh_lift = 0.075 if s == 2 else 0.105
	_sh_form = int(p.k)


# --------------------------------------------------------------------- the net over the field

func _net() -> void:
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := -lo
	for i in _sa.size():
		for c: Vector3 in [_sa[i], _sa[i] + _sba[i]]:
			var r := maxf(_sr[i], _sr[i] + _sdr[i]) * 1.15
			lo = lo.min(c - Vector3(r / minf(_sw[i], 1.0), r, r))
			hi = hi.max(c + Vector3(r / minf(_sw[i], 1.0), r, r))
	for g in _gc.size():
		lo = lo.min(_gc[g] - Vector3.ONE * _gr[g])
		hi = hi.max(_gc[g] + Vector3.ONE * _gr[g])
	var pad := cell * 3.0 + (_sh_lift if _shell else 0.0)
	lo -= Vector3.ONE * pad
	hi += Vector3.ONE * pad
	# an even number of cells left and right of the middle, so both halves are laid the same
	var hx := int(ceil(maxf(-lo.x, hi.x) / cell)) + 1
	var nx := hx * 2 + 1
	var ny := int(ceil((hi.y - lo.y) / cell)) + 2
	var nz := int(ceil((hi.z - lo.z) / cell)) + 2
	var org := Vector3(-hx * cell, lo.y, lo.z)
	var even := _even()
	var sy := nx
	var sz := nx * ny
	var val := PackedFloat32Array()
	val.resize(nx * ny * nz)
	val.fill(1e20)
	var vid := PackedInt32Array()
	vid.resize(nx * ny * nz)
	vid.fill(-1)
	var stack := PackedInt32Array()
	# seeds: from the middle of every cone straight out until the skin is crossed
	var from: Array[Vector3] = []
	for i in _sa.size(): from.append(_sa[i])
	for g in _gf.size():
		for i in range(_gf[g], _gf[g] + _gn[g]):
			from.append(_gc[g] + (_pa[i] + _pba[i]) / _gs[g])
	for p in from:
		for way: int in [1, -1]:
			var i := clampi(int((p.x - org.x) / cell), 0, nx - 2)
			var j := clampi(int((p.y - org.y) / cell), 0, ny - 2)
			var k := clampi(int((p.z - org.z) / cell), 0, nz - 2)
			var was := 1e20
			while j >= 0 and j < ny:
				var n := i + j * sy + k * sz
				var x := val[n]
				if x > 1e19:
					x = _sdf(org + Vector3(i, j, k) * cell)
					val[n] = x
				if x > 0.0:
					if was < 0.0: stack.append(i + (j - (1 if way > 0 else 0)) * sy + k * sz)
					break
				was = x
				j += way
	var off := PackedInt32Array([0, 1, sy, sy + 1, sz, sz + 1, sz + sy, sz + sy + 1])
	var ea := PackedInt32Array([0, 2, 4, 6, 0, 1, 4, 5, 0, 1, 2, 3])
	var eb := PackedInt32Array([1, 3, 5, 7, 2, 3, 6, 7, 4, 5, 6, 7])
	var cor := PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1)])
	var face_mask := PackedInt32Array([0b01010101, 0b10101010, 0b00110011, 0b11001100, 0b00001111, 0b11110000])
	var face_step := PackedInt32Array([-1, 1, -sy, sy, -sz, sz])
	var cells := PackedInt32Array()
	var x8 := PackedFloat32Array()
	x8.resize(8)
	var total := nx * ny * nz
	while not stack.is_empty():
		var n := stack[stack.size() - 1]
		stack.remove_at(stack.size() - 1)
		if n < 0 or n >= total or vid[n] != -1: continue
		var i := n % nx
		var j := (n / nx) % ny
		var k := n / sz
		if i >= nx - 1 or j >= ny - 1 or k >= nz - 1:
			vid[n] = -2
			continue
		var mask := 0
		for c in 8:
			var m := n + off[c]
			var x := val[m]
			if x > 1e19:
				var ci := i + (c & 1)
				var q := org + Vector3(ci, j + ((c >> 1) & 1), k + (c >> 2)) * cell
				x = _sdf(q)
				val[m] = x
				# only where nobody has been: a value changed after its cell was laid would leave a hole in the skin
				if even and val[m - ci + (nx - 1 - ci)] > 1e19: val[m - ci + (nx - 1 - ci)] = x
			x8[c] = x
			if x < 0.0: mask |= 1 << c
		if mask == 0 or mask == 255:
			vid[n] = -2
			continue
		var at := Vector3.ZERO
		var cnt := 0
		for e in 12:
			var a := ea[e]
			var b := eb[e]
			if ((mask >> a) ^ (mask >> b)) & 1:
				var va := x8[a]
				at += cor[a].lerp(cor[b], va / (va - x8[b]))
				cnt += 1
		at /= cnt
		var g := Vector3(lerpf(lerpf(x8[1] - x8[0], x8[3] - x8[2], at.y), lerpf(x8[5] - x8[4], x8[7] - x8[6], at.y), at.z),
			lerpf(lerpf(x8[2] - x8[0], x8[3] - x8[1], at.x), lerpf(x8[6] - x8[4], x8[7] - x8[5], at.x), at.z),
			lerpf(lerpf(x8[4] - x8[0], x8[5] - x8[1], at.x), lerpf(x8[6] - x8[2], x8[7] - x8[3], at.x), at.y))
		vid[n] = _v.size()
		_v.append(org + (Vector3(i, j, k) + at) * cell)
		_n.append(g.normalized() if g.length() > 1e-9 else Vector3.UP)
		cells.append(n)
		for f in 6:
			var fm := mask & face_mask[f]
			if fm != 0 and fm != face_mask[f]: stack.append(n + face_step[f])
	for t in cells.size():
		var n := cells[t]
		var a := val[n] < 0.0
		if (val[n + 1] < 0.0) != a: _quad(vid[n], vid[n - sy], vid[n - sy - sz], vid[n - sz], a)
		if (val[n + sy] < 0.0) != a: _quad(vid[n], vid[n - sz], vid[n - 1 - sz], vid[n - 1], a)
		if (val[n + sz] < 0.0) != a: _quad(vid[n], vid[n - 1], vid[n - 1 - sy], vid[n - sy], a)
	o.soft_count = _v.size()
	for t in _v.size(): _weigh(_v[t], _n[t])


func _quad(a: int, b: int, c: int, e: int, flip: bool) -> void:
	if a < 0 or b < 0 or c < 0 or e < 0: return
	if flip: _i.append_array([a, b, c, a, c, e])
	else: _i.append_array([a, c, b, a, e, c])


## Both halves of the body are the same: then only one has to be worked out.
func _even() -> bool:
	for p in d.parts:
		if steps[int(p.f)] > 0 and int(p.s) in [Design.Side.RIGHT, Design.Side.LEFT]: return false
	return true


## Which bones move this piece of skin, and what colour it is.
func _weigh(p: Vector3, n: Vector3) -> void:
	var ds := _spine_sdf(p)
	var u := _near_u
	var under_shell := _shell and _shell_sdf(p, ds) < cell * 0.6 and ds > cell * 0.4
	var bg := -1
	var bd := 1e9
	var bi := -1
	var bh := 0.0
	var bt := 0.0
	# The two nearest things that move: between a leg and another leg, or a leg and the jaw, the skin goes with both, or it would tear.
	var l1 := 1e9
	var l2 := 1e9
	var l1_id := -99
	var l2_id := -99
	var l1_i := -1
	var l2_i := -1
	var l1_g := -1
	var l1_h := 0.0
	var fixed := ds                                        # what rides on the spine: the trunk, the snout
	for g in _gf.size():
		var q := p - _gc[g]
		if q.length() - _gr[g] > cell * 2.0 + 0.05: continue
		q *= _gs[g]
		var gd := 1e9
		var gi := -1
		var gh := 0.0
		for i in range(_gf[g], _gf[g] + _gn[g]):
			var z := q - _pa[i]
			var ba := _pba[i]
			var h := clampf(z.dot(ba) * _pinv[i], 0.0, 1.0)
			var e := ((z - ba * h).length() - _pr[i] - _pdr[i] * h) * _gm[g]
			if e < gd:
				gd = e
				gi = i
				gh = h
			if e < bd:
				bd = e
				bg = g
				bi = i
				bh = h
				bt = (i - _gf[g] + h) / _gn[g]
		if gi < 0: continue
		if _pb[gi] == -2:
			fixed = minf(fixed, gd)
			continue
		var id := _gl[g]
		if gd < l1:
			if id != l1_id:
				l2 = l1
				l2_id = l1_id
				l2_i = l1_i
			l1 = gd
			l1_id = id
			l1_i = gi
			l1_g = g
			l1_h = gh
		elif id != l1_id and gd < l2:
			l2 = gd
			l2_id = id
			l2_i = gi
	var x := d.node_f(u)
	var i0 := mini(int(x), d.spine.size() - 2)
	var f := x - i0
	f = f * f * (3.0 - 2.0 * f)
	var col := Color(0, 0, 0, 0)
	var belly := smoothstep(-0.25, -0.75, n.y) if d.plan != 1 else smoothstep(-0.35, -0.8, n.z) * 0.6
	var wg := 0.0
	if bg >= 0:
		if l1_i >= 0 and not under_shell and (l1_id >= 0 or _pb[bi] != -2):
			var kk := maxf(_g0[l1_g] * 0.5, 0.03)
			wg = smoothstep(0.0, 1.0, clampf(0.5 + ((fixed if l1_id >= 0 else ds) - l1) / (2.0 * kk), 0.0, 1.0))
		var on := smoothstep(0.0, 1.0, clampf(0.5 + (ds - bd) / 0.13, 0.0, 1.0))      # over a few corners of the mesh, or the edge is a saw
		match _gk[bg]:
			Kind.LEG, Kind.ARM:
				col.a = on * smoothstep(0.72, 1.0, bt)
				belly *= 1.0 - on
			Kind.FOOT, Kind.HAND:
				col.a = on
				belly *= 1.0 - on
			Kind.JAW:
				belly = maxf(belly, on)
				var ju: Vector3 = o.jaw.up
				col.b = on * smoothstep(0.25, 0.7, n.dot(ju)) * smoothstep(0.05, 0.3, bt)
				if l2_id >= 0: col.b *= smoothstep(0.04, 0.14, l2)                             # the lip ends where a leg begins
			Kind.SNOUT:
				col.b = on * smoothstep(0.45, 0.8, -n.dot(o.jaw.up)) * smoothstep(0.1, 0.35, bt)
			Kind.MOUND: belly *= 1.0 - on
	if under_shell:
		col = Color(1, 0, 0, 0)
		belly = 0.0
	col.g = belly * (1.0 - col.b)
	_c.append(col)
	_h.append(0.0)
	if wg <= 0.001:
		_b.append_array([o.spine[i0], o.spine[i0 + 1], 0, 0])
		_w.append_array([1.0 - f, f, 0.0, 0.0])
		return
	var b1 := _pb[l1_i]
	var b2 := b1
	var w2 := 0.0
	if _pn[l1_i] >= 0 and _pn[l1_i] != b1 and l1_h > 0.6:
		b2 = _pn[l1_i]
		w2 = 0.5 * smoothstep(0.6, 1.0, l1_h)
	elif _pp[l1_i] >= 0 and _pp[l1_i] != b1 and l1_h < 0.4:
		b2 = _pp[l1_i]
		w2 = 0.5 * (1.0 - smoothstep(0.0, 0.4, l1_h))
	if l2_i >= 0 and (l1_id >= 0 or l2_id >= 0):
		var both := 0.5 * (1.0 - smoothstep(0.0, 0.11 if l1_id >= 0 and l2_id >= 0 else 0.15, l2 - l1))
		if both > w2:
			b2 = _pb[l2_i]
			w2 = both
	if f > 0.5: _b.append_array([b1, b2, o.spine[i0 + 1], o.spine[i0]])
	else: _b.append_array([b1, b2, o.spine[i0], o.spine[i0 + 1]])
	var a := maxf(f, 1.0 - f)
	_w.append_array([wg * (1.0 - w2), wg * w2, (1.0 - wg) * a, (1.0 - wg) * (1.0 - a)])


# --------------------------------------------------------------------- hard parts

## The bone pair and weights that carry a hard piece: a bone of its own, or the spine at u when b is -2.
func _hold(b: int, u: float) -> Array:
	if b >= 0: return [b, 0, 0.0]
	var x := d.node_f(u)
	var i0 := mini(int(x), d.spine.size() - 2)
	var f := x - i0
	f = f * f * (3.0 - 2.0 * f)
	return [o.spine[i0], o.spine[i0 + 1], f]


## A swept shape with round ends: claws, teeth, horns, whiskers, ears. wide: the direction it is flat in, and how much wider than thick.
func _sweep(pts: Array[Vector3], radii: Array[float], col: Color, holds: Array, sides := 8, wide := Vector3.ZERO, ratio := 1.0, hard := 1.0) -> void:
	var first := _v.size()
	var rings := pts.size()
	var ref := wide if wide.length() > 0.1 else Vector3(0.3, 0.9, 0.31)
	for k in rings:
		var t := (pts[mini(k + 1, rings - 1)] - pts[maxi(k - 1, 0)]).normalized()
		var x := (ref - t * ref.dot(t)).normalized()
		var y := t.cross(x)
		var slope := (radii[mini(k + 1, rings - 1)] - radii[maxi(k - 1, 0)]) / maxf(pts[mini(k + 1, rings - 1)].distance_to(pts[maxi(k - 1, 0)]), 1e-4)
		var hd: Array = holds[mini(k, holds.size() - 1)]
		for a in sides:
			var g := TAU * a / sides
			var e := x * cos(g) * ratio + y * sin(g)
			var m := (x * cos(g) / ratio + y * sin(g)).normalized()
			_v.append(pts[k] + e * radii[k])
			_n.append((m - t * clampf(slope, -3.0, 3.0)).normalized())
			_c.append(col)
			_h.append(hard)
			_b.append_array([hd[0], hd[1], 0, 0])
			_w.append_array([1.0 - hd[2], hd[2], 0.0, 0.0])
	for k in rings - 1:
		for a in sides:
			var q := first + k * sides + a
			var w := first + k * sides + (a + 1) % sides
			_i.append_array([q, w, q + sides, w, w + sides, q + sides])
	# close the far end
	var last := first + (rings - 1) * sides
	for a in range(1, sides - 1): _i.append_array([last, last + a, last + a + 1])


func _cone(at: Vector3, way: Vector3, ln: float, r: float, col: Color, hold: Array, curve := Vector3.ZERO, flat := Vector3.ZERO, ratio := 1.0) -> void:
	var pts: Array[Vector3] = []
	var radii: Array[float] = []
	for k in 6:
		var t: float = [0.0, 0.25, 0.5, 0.75, 0.93, 1.0][k]
		pts.append(at + way * ln * t + curve * ln * t * t * 0.5)
		radii.append(r * [1.0, 0.86, 0.66, 0.42, 0.20, 0.03][k])
	_sweep(pts, radii, col, [hold], 8, flat, ratio)


## A thin fan of clay with rays pressed into it: fins, wings, leaves. along: where it points, across: the way it opens.
func _fan(at: Vector3, along: Vector3, across: Vector3, ln: float, half: float, holds: Array, rays := 4, col := Color(1, 0, 0, 0), sweep := 0.0) -> void:
	const S := 8
	var t_n := rays * 3
	across = (across - along * across.dot(along)).normalized()
	var nor := along.cross(across).normalized()
	var first := _v.size()
	for side: float in [1.0, -1.0]:
		for k in S + 1:
			var s := float(k) / S
			for a in t_n + 1:
				var t := float(a) / t_n * 2.0 - 1.0
				var ray := cos((t * 0.5 + 0.5) * rays * TAU)                          # 1 on a ray
				var edge := (0.90 + 0.10 * ray) * (1.0 - 0.22 * t * t)
				var open := lerpf(0.34, 1.0, pow(s, 0.7)) * half
				var pos := at + along * ln * s * edge + across * (t * open + sweep * ln * s * s)
				pos += nor * 0.05 * ln * sin(s * 2.2) * (1.0 - t * t)
				var thick := (0.020 + 0.016 * maxf(ray, 0.0)) * (1.0 - 0.75 * s) * (1.0 - 0.7 * t * t) + 0.003
				_v.append(pos + nor * thick * side)
				_n.append((nor * side + across * t * 0.25 + across * sin((t * 0.5 + 0.5) * rays * TAU) * 0.28).normalized())
				_c.append(Color(col.r, col.g + 0.25 * maxf(ray, 0.0) * s, col.b, col.a))
				_h.append(0.5)
				var hd: Array = holds[mini(int(s * holds.size()), holds.size() - 1)]
				if holds.size() == 2:
					var f := smoothstep(0.3, 0.7, s)
					_b.append_array([holds[0][0], holds[1][0], 0, 0])
					_w.append_array([1.0 - f, f, 0.0, 0.0])
				else:
					_b.append_array([hd[0], hd[1], 0, 0])
					_w.append_array([1.0 - hd[2], hd[2], 0.0, 0.0])
	var row := t_n + 1
	var half_n := (S + 1) * row
	for k in S:
		for a in t_n:
			var q := first + k * row + a
			_i.append_array([q, q + 1, q + row, q + 1, q + row + 1, q + row])
			var z := q + half_n
			_i.append_array([z, z + row, z + 1, z + 1, z + row, z + row + 1])
	# the rim
	for a in t_n:
		var q := first + S * row + a
		_i.append_array([q, q + 1, q + half_n, q + 1, q + half_n + 1, q + half_n])
	for k in S:
		for e: int in [0, t_n]:
			var q := first + k * row + e
			if e == 0: _i.append_array([q, q + row, q + half_n, q + row, q + half_n + row, q + half_n])
			else: _i.append_array([q, q + half_n, q + row, q + row, q + half_n, q + half_n + row])


func _stud(u: float, dir: Vector3, r: float, col := Color(0, 1, 0, 0), high := 0.75, hard := 1.0) -> void:
	var at := skin_at(u, dir)
	if _shell and _shell_sdf(at + _normal * 0.01, 0.01) < 0.0: at += _normal * _sh_lift * 0.8
	var n := _normal
	var pts: Array[Vector3] = []
	var radii: Array[float] = []
	for k in 6:
		var a: float = [-0.4, 0.0, 0.5, 0.95, 1.3, 1.54][k]
		pts.append(at + n * r * high * sin(a))
		radii.append(r * cos(a))
	_sweep(pts, radii, col, [_hold(-2, u)], 9, Vector3.ZERO, 1.0, hard)


func _hard_parts() -> void:
	const PALE := Color(0, 1, 0, 0)
	const MARK := Color(1, 0, 0, 0)
	for c: Array in _claws:
		var hold := _hold(c[4], o.mouth_u)
		_cone(c[0], c[1], c[2], c[3], PALE, hold, c[5] if c.size() > 5 else Vector3.DOWN * 0.7, Vector3.RIGHT if c.size() > 6 else Vector3.ZERO, c[6] if c.size() > 6 else 1.0)
	for h: Array in _hard:
		match h[0]:
			"fan": _fan(h[1], h[2], h[3], h[4], h[5], [_hold(h[6], 0.0)], 3)
			"tooth":
				if h[6]:
					var pts: Array[Vector3] = [h[1] - h[2] * h[3] * 0.4, h[1], h[1] + h[2] * h[3] * 0.6, h[1] + h[2] * h[3] * 0.9, h[1] + h[2] * h[3]]
					_sweep(pts, [h[4], h[4], h[4] * 0.95, h[4] * 0.7, h[4] * 0.2], PALE, [_hold(h[5], o.mouth_u)], 7)
				else: _cone(h[1] - h[2] * h[3] * 0.3, h[2], h[3] * 1.3, h[4], PALE, _hold(h[5], o.mouth_u))
			"tongue":
				var a: Vector3 = h[1]
				var b: Vector3 = h[2]
				var up: Vector3 = h[5]
				_sweep([a, a.lerp(b, 0.35) + up * 0.01, a.lerp(b, 0.7) + up * 0.012, a.lerp(b, 0.92), b], [h[3] * 0.35, h[3] * 0.45, h[3] * 0.42, h[3] * 0.28, h[3] * 0.05], Color(0, 0, 0.5, 0), [_hold(h[4], 1.0)], 9, Vector3.RIGHT, 2.0, 0.0)
			"eye": _eye(o.eyes[h[1]])
	_feelers()
	_ears()
	_nose()
	_glands()
	_fins_and_wings()
	_spikes()
	if steps[Kin.SHELL] == 1:
		for p in d.of_family(Kin.SHELL):
			for k in 7:
				var u := clampf(p.u + (k / 6.0 - 0.5) * 0.62 * p.l, 0.03, 0.95)
				for a: float in ([0.0] if k % 2 == 1 else [0.62, -0.62]):
					_stud(u, Vector3(sin(a), cos(a), 0), 0.062 * p.t * (1.15 - absf(k - 3.0) * 0.12), PALE, 0.55)


static var eye_fine := 1              # portraits for the icon and the splash screen are taken with rounder eyes
func _eye(e: Dictionary) -> void:
	var c: Vector3 = e.at
	var r: float = e.r
	var face: Vector3 = e.face
	var back := -face
	var x := Vector3.UP.cross(back).normalized()
	var y := back.cross(x)
	var bas := Basis(x, y, back)
	# the ball itself goes to a surface of its own
	var RINGS := 9 * eye_fine
	var SEG := 14 * eye_fine
	var first := o.eye_v.size()
	for i in RINGS + 1:
		var a := PI * i / RINGS
		for k in SEG:
			var g := TAU * k / SEG
			var q := Vector3(sin(a) * cos(g), sin(a) * sin(g), -cos(a))
			o.eye_v.append(c + bas * q * r)
			o.eye_n.append(bas * q)
			o.eye_d.append(q)
			o.eye_b.append(e.b)
	for i in RINGS:
		for k in SEG:
			var q := first + i * SEG + k
			var w := first + i * SEG + (k + 1) % SEG
			o.eye_i.append_array([q, w, q + SEG, w, w + SEG, q + SEG])
	# upper lid: a cap of clay that turns round the ball. Lower lid: a lip that stays.
	var open := 0.62 + float(e.sleepy) * 1.0
	var axis := (y * cos(open) + back * sin(open)).normalized() if open < 0.62 else (y * 0.86 + back * 0.52).normalized()
	var lean := x * float(e.side) * -float(e.brow)
	_cap(c, (axis + lean).normalized(), r * 1.13, r * 0.985, 1.12 + float(e.sleepy) * 0.75, [e.lid, 0, 0.0], Color(0, 0, 0, 0))
	var on := _hold(e.on, e.u)
	_cap(c, (-y * 0.80 + back * 0.60).normalized(), r * 1.09, r * 0.985, 0.92, on, Color(0, 0, 0, 0))


## Part of a ball with a soft rim: an eyelid.
func _cap(c: Vector3, axis: Vector3, r1: float, r0: float, reach: float, hold: Array, col: Color) -> void:
	var x := axis.cross(Vector3(0.31, 0.2, 0.93)).normalized()
	var y := axis.cross(x)
	var pts: Array[Vector3] = []
	var radii: Array[float] = []
	for k in 7:
		var a: float = reach * [0.02, 0.25, 0.5, 0.75, 0.93, 1.0, 1.02][k]
		var r: float = [r1, r1, r1, r1, r1 * 0.998, (r1 + r0) * 0.5, r0][k]
		pts.append(c + axis * cos(a) * r)
		radii.append(sin(a) * r)
	var first := _v.size()
	const SIDES := 14
	for k in 7:
		for s in SIDES:
			var g := TAU * s / SIDES
			var e := x * cos(g) + y * sin(g)
			_v.append(pts[k] + e * radii[k])
			var n := (axis * cos(reach * k / 6.0) + e * sin(reach * k / 6.0))
			if k == 5: n = (e * cos(reach) - axis * sin(reach) + n * 0.5).normalized()
			if k == 6: n = (e * cos(reach) - axis * sin(reach)).normalized()
			_n.append(n)
			_c.append(col)
			_h.append(0.0)
			_b.append_array([hold[0], hold[1], 0, 0])
			_w.append_array([1.0 - hold[2], hold[2], 0.0, 0.0])
	for k in 6:
		for s in SIDES:
			var q := first + k * SIDES + s
			var w := first + k * SIDES + (s + 1) % SIDES
			_i.append_array([w, q, q + SIDES, w + SIDES, w, q + SIDES])


func _feelers() -> void:
	var s := steps[Kin.FEELERS]
	if s == 0: return
	const PALE := Color(0, 1, 0, 0)
	const MARK := Color(1, 0, 0, 0)
	for p in d.of_family(Kin.FEELERS):
		if s == 1:
			for sg: float in [1.0, -1.0]:
				for k in 3:
					var way := (o.mouth_way * 0.75 + Vector3(sg * 0.75, 0.02 + (k - 1) * 0.20, 0)).normalized()
					var at := skin_at(1.0, d.local_dir(1.0, way))
					var out := (_normal + Vector3(sg * 0.5, (k - 1) * 0.35, 0.1)).normalized()
					var ln: float = 0.30 * p.l
					_sweep([at - out * 0.01, at + out * ln * 0.4, at + out * ln * 0.75 + Vector3.DOWN * 0.012, at + out * ln + Vector3.DOWN * 0.04], [0.011, 0.009, 0.007, 0.003], PALE, [_hold(-2, 1.0)], 5)
			continue
		for sd: Array in _sides(p):
			var at := skin_at(p.u, sd[1])
			var out := _normal
			var big := 1.18 if s == 3 else 1.0
			if true:
				var ln: float = 0.52 * p.l * big
				var way := (out + Vector3(sd[0] * 0.10, 0.45, -0.15)).normalized()
				var pts: Array[Vector3] = [at - out * 0.02]
				var bones: Array[int] = []
				for k in 4:
					bones.append(_bone(pts[k]))
					pts.append(pts[k] + way * ln / 4.0)
					way = (way + Vector3(sd[0] * 0.12, -0.20 - 0.2 * p.b, -0.30 - 0.25 * p.b)).normalized()
				var fine: Array[Vector3] = []
				var radii: Array[float] = []
				var holds: Array = []
				for k in 13:
					var t := k / 3.0
					var a := mini(int(t), 3)
					fine.append(pts[a].lerp(pts[a + 1], t - a))
					radii.append(lerpf(0.030, 0.014, k / 12.0) * p.t)
					var f := clampf((t - a - 0.5) * 2.0, 0.0, 1.0) * 0.5
					holds.append([bones[a], bones[mini(a + 1, 3)], f])
				_sweep(fine, radii, Color(0, 0, 0, 0), holds, 7, Vector3.ZERO, 1.0, 0.0)
				var tip := pts[4]
				if int(p.k) == 0:
					var r: float = 0.055 * p.t * big
					var ball: Array[Vector3] = []
					var br: Array[float] = []
					for k in 7:
						var a := -PI * 0.5 + PI * k / 6.0
						ball.append(tip + way * (r * 0.6 + sin(a) * r))
						br.append(maxf(cos(a) * r, 0.002))
					_sweep(ball, br, MARK, [[bones[3], 0, 0.0]], 9)
				else: _fan(tip - way * 0.02, way, Vector3.RIGHT, 0.17 * p.t * big, 0.085 * p.t * big, [[bones[3], 0, 0.0]], 1)
				o.stalks.append({"u": float(p.u), "b": bones, "pts": pts, "stiff": 0.25, "side": sd[0]})


func _ears() -> void:
	var s := steps[Kin.EARS]
	if s == 0: return
	for p in d.of_family(Kin.EARS):
		for sd: Array in _sides(p):
			var at := skin_at(p.u, sd[1])
			var out := _normal
			var sg: float = sd[0]
			if s == 1:
				_stud(p.u, sd[1], 0.055 * p.t, Color(0, 0, 0, 0), 0.55)
				_dot(at + out * 0.030 * p.t, out, 0.030 * p.t, _hold(-2, p.u))
				continue
			var big := 1.0 if s == 2 else 1.45
			var form := int(p.k)
			var b := _bone(at)
			var hold := [[b, 0, 0.0]]
			var ln: float = [0.36, 0.40, 0.44, 0.26][form] * p.l * big
			var fat: float = [1.0, 1.05, 1.15, 0.9][form] * p.t * big
			var way := (out + Vector3(sg * 0.25, [0.35, 0.65, 0.15, 0.2][form], 0.05)).normalized()
			var flat := way.cross(Vector3(0, 0, 1)).normalized()
			if form == 3:
				var tp: Array[Vector3] = []
				for t: float in [-0.1, 0.2, 0.5, 0.8, 0.97, 1.0, 0.92, 0.72]: tp.append(at + way * ln * t)
				_sweep(tp, _scaled([0.040, 0.042, 0.055, 0.088, 0.115, 0.104, 0.080, 0.020], fat), Color(0, 0, 0, 0), hold, 12, Vector3.ZERO, 1.0, 0.0)
				_dot(at + way * ln * 0.93, way, 0.082 * fat, hold[0])
				o.stalks.append({"u": float(p.u), "b": [b], "pts": [at, at + way * ln], "stiff": 0.8, "ear": true, "side": sg})
				continue
			var curve: Vector3 = Vector3(sg * 0.05, 0, 0.10) * float(p.b) * 2.0
			if form == 2: curve = Vector3(sg * 0.30, -1.35, -0.10)
			if form == 1: curve = Vector3(sg * 0.35, 0.10, 0)
			_lobe(at - way * ln * 0.07, way, Vector3(-sg * 0.15, 0, -1), ln, float([0.40, 0.56, 0.42][form]) * ln * (0.6 + 0.4 * p.t), 0.030 * fat, curve, form, hold[0])
			o.stalks.append({"u": float(p.u), "b": [b], "pts": [at, at + way * ln], "stiff": 0.75 if form != 2 else 0.45, "ear": true, "side": sg})


## A cupped lobe with a fat round rim, as if a thumb had been pressed into a ball of clay: an ear.
func _lobe(at: Vector3, way: Vector3, face: Vector3, ln: float, half: float, fat: float, curve: Vector3, form: int, hold: Array) -> void:
	const SIDES := 24
	const R: Array[float] = [0.001, 0.34, 0.62, 0.75, 0.87, 0.96, 1.0, 0.95, 0.72, 0.38, 0.001]          # from the middle of the cup over the rim to the middle of the back
	const H: Array[float] = [-0.35, -0.30, -0.10, 0.62, 1.0, 0.68, 0.0, -0.72, -1.25, -1.55, -1.65]
	var first := _v.size()
	for k in R.size():
		for a in SIDES:
			var g := TAU * a / SIDES
			var t := 0.5 + 0.5 * cos(g)                    # where this spoke meets the outline: 0 at the root, 1 at the tip
			var w := absf(sin(g)) * [1.18 - 0.42 * t, 1.12 - 0.30 * t, 0.72 + 0.46 * t][form] as float
			var x := 0.5 + (t - 0.5) * R[k]
			var tan := (way + curve * 2.0 * x).normalized()
			var front := (face - tan * face.dot(tan)).normalized()
			var across := tan.cross(front)
			var y := signf(sin(g)) * w * R[k]
			_v.append(at + way * ln * x + curve * ln * x * x + across * y * half + front * (H[k] * fat + 0.22 * half * y * y))
			_n.append(Vector3.ZERO)
			_c.append(Color(0, 0, 0.30 * (1.0 - smoothstep(0.60, 0.80, R[k])) if k < 5 else 0.0, 0))
			_h.append(0.0)
			_b.append_array([hold[0], hold[1], 0, 0])
			_w.append_array([1.0 - hold[2], hold[2], 0.0, 0.0])
	for k in R.size() - 1:
		for a in SIDES:
			var q := first + k * SIDES + a
			var w := first + k * SIDES + (a + 1) % SIDES
			for tri: Array in [[q, w, q + SIDES], [w, w + SIDES, q + SIDES]]:
				_i.append_array(tri)
				var n := (_v[tri[1]] - _v[tri[0]]).cross(_v[tri[2]] - _v[tri[0]])
				for i: int in tri: _n[i] += n
	for i in range(first, _v.size()): _n[i] = _n[i].normalized()


## A flat dark spot: a nostril, an ear hole.
func _dot(at: Vector3, n: Vector3, r: float, hold: Array) -> void:
	_sweep([at - n * 0.004, at + n * 0.004, at + n * 0.006], [r, r * 0.95, r * 0.2], Color(0, 0, 1, 0), [hold], 9, Vector3.ZERO, 1.0, 0.0)


func _nose() -> void:
	var s := steps[Kin.NOSE]
	var list := d.of_family(Kin.NOSE)
	if s == 0 or list.is_empty(): return
	var p := list[0]
	var fr := d.frame(p.u)
	var way := (fr * (p.d as Vector3)).normalized()
	var at := skin_at(p.u, p.d)
	var out := _normal
	var hold := _hold(-2, p.u)
	if p.u > 0.85 and way.angle_to(o.mouth_way) < 0.7:
		out = o.mouth_way
		if not o.jaw.is_empty(): at = o.snout_tip
		else: at = skin_at(o.mouth_u, d.local_dir(o.mouth_u, (o.mouth_way + Vector3.UP * 0.32).normalized()))
	var side := out.cross(Vector3.UP).normalized()
	var up := side.cross(out).normalized()
	var trunk := s == 3 and not _hunter(Kin.NOSE) or (int(p.k) == 2 and s == 2)
	if s == 1:
		for k: float in [1.0, -1.0]: _dot(at + side * k * 0.032 * p.t + out * 0.006, (out + side * k * 0.4).normalized(), 0.017 * p.t, hold)
	elif trunk:
		var ln: float = (0.42 if s == 2 else 0.68) * p.l
		var pts: Array[Vector3] = [at - out * 0.05]
		var bones: Array[int] = []
		var dir := out
		for k in 4:
			bones.append(_bone(pts[k]))
			pts.append(pts[k] + dir * ln / 4.0)
			dir = (dir + Vector3.DOWN * [0.9, 0.5, -0.35, -0.6][k] + out * [0.0, 0.0, 0.3, 0.3][k]).normalized()
		var fine: Array[Vector3] = []
		var radii: Array[float] = []
		var holds: Array = []
		for k in 17:
			var t := k / 4.0
			var a := mini(int(t), 3)
			fine.append(pts[a].lerp(pts[a + 1], t - a) + Vector3.DOWN * 0.02 * sin(PI * (t - a)))
			radii.append((lerpf(0.078, 0.048, k / 16.0) + 0.004 * sin(k * 2.6)) * p.t)
			holds.append([bones[a], bones[mini(a + 1, 3)], clampf((t - a - 0.5) * 2.0, 0.0, 1.0) * 0.5])
		_sweep(fine, radii, Color(0, 0, 0, 0), holds, 10, Vector3.ZERO, 1.0, 0.0)
		var end := (pts[4] - pts[3]).normalized()
		var s2 := end.cross(Vector3.UP).normalized()
		for k: float in [1.0, -1.0]: _dot(pts[4] + s2 * k * 0.021 * p.t + end * 0.004, end, 0.015 * p.t, [bones[3], 0, 0.0])
		o.stalks.append({"u": float(p.u), "b": bones, "pts": pts, "stiff": 0.35, "side": 0.0})
	else:
		var big := 1.0 if s == 2 else 1.5
		var r: float = (0.062 if int(p.k) == 0 else 0.078) * p.t * big
		var flat := 1.0 if int(p.k) == 0 else 0.55
		var pts: Array[Vector3] = []
		var radii: Array[float] = []
		for k in 7:
			var a := -0.9 + (0.9 + PI * 0.5) * k / 6.0
			pts.append(at + (out + up * 0.25).normalized() * (r * 0.35 + sin(a) * r * flat))
			radii.append(maxf(cos(a) * r, 0.002))
		_sweep(pts, radii, Color(0.0, 0, 0, 1), [hold], 11, side, 1.18, 0.0)
		var tip := at + (out + up * 0.25).normalized() * (r * 0.35 + r * flat * 0.93)
		for k: float in [1.0, -1.0]: _dot(tip + side * k * r * 0.40 - up * r * 0.08, (out + side * k * 0.3).normalized(), r * 0.20, hold)


## Poison, stink and sparks: bubbles, chimneys, prongs. Drawn in a colour of their own (hard = 2).
func _glands() -> void:
	var s := steps[Kin.GLANDS]
	if s == 0: return
	const C := Color(0, 0, 0, 0)
	for p in d.of_family(Kin.GLANDS):
		var r := Island.stream("%d%d" % [int(p.u * 100.0), int(p.k)], "gland")
		var shock := s == 3 and not _hunter(Kin.GLANDS)
		var many: int = [9, 8, 13][s - 1]
		if shock: many = 5
		for k in many:
			var u := clampf(p.u + (float(k) / (many - 1) - 0.5) * 0.75, 0.04, 0.92)
			var a := (0.35 + 0.75 * r.randf()) * (1.0 if k % 2 == 0 else -1.0)
			var size: float = ([0.022, 0.052, 0.060][s - 1] + 0.022 * r.randf() * s) * p.t
			_stud(u, Vector3(sin(a), cos(a), 0), size, C, 0.95, 2.0)
		if s == 1: continue
		if shock:
			for sg: float in [1.0, -1.0]:
				var at := skin_at(0.88, d.local_dir(0.88, Vector3(sg * 0.42, 0.9, 0.2)))
				var n := _normal
				var pts: Array[Vector3] = [at - n * 0.03, at + n * 0.13 + Vector3(sg * 0.05, 0, 0), at + n * 0.26 + Vector3(sg * 0.02, 0.02, 0), at + n * 0.36 + Vector3(-sg * 0.05, 0.03, 0)]
				_sweep(pts, [0.034, 0.028, 0.024, 0.020], Color(1, 0, 0, 0), [_hold(-2, 0.88)], 8)
				_ball(pts[3], 0.055 * p.t, C, _hold(-2, 0.88), 2.0)
		elif int(p.k) == 1 or s == 3:
			for k in 3:
				var u := clampf(p.u + (k - 1) * 0.17, 0.05, 0.9)
				var at := skin_at(u, Vector3(0, 1, 0))
				var n := (_normal + d.frame(u).z * 0.25).normalized()
				var h: float = 0.13 * p.l * (1.15 if k == 1 else 0.9)
				_sweep([at - n * 0.03, at + n * h * 0.5, at + n * h * 0.92, at + n * h, at + n * h * 0.94, at + n * h * 0.7], [0.052, 0.040, 0.050, 0.046, 0.034, 0.010], Color(1, 0, 0, 0), [_hold(-2, u)], 10)
				_dot(at + n * h * 0.95, n, 0.034, _hold(-2, u))


func _ball(c: Vector3, r: float, col: Color, hold: Array, hard := 1.0) -> void:
	var pts: Array[Vector3] = []
	var radii: Array[float] = []
	for k in 8:
		var a := -PI * 0.5 + PI * k / 7.0
		pts.append(c + Vector3(0, sin(a) * r, 0))
		radii.append(maxf(cos(a) * r, 0.002))
	_sweep(pts, radii, col, [hold], 10, Vector3.ZERO, 1.0, hard)


static func _scaled(a: Array, k: float) -> Array[float]:
	var out: Array[float] = []
	for x: float in a: out.append(x * k)
	return out


func _fins_and_wings() -> void:
	var s := steps[Kin.FINS]
	if s > 0:
		for p in d.of_family(Kin.FINS):
			var size: float = [0.62, 1.0, 1.15][s - 1]
			for sd: Array in _sides(p):
				var at := skin_at(p.u, sd[1])
				var b := _bone(at)
				var way := _normal
				var mid := int(p.s) == Design.Side.MIDDLE
				var across := Vector3(0, 0, 1) if mid or int(p.k) == 2 else Vector3(0, 0.35, 1).normalized()
				if not mid: way = (way + Vector3(0, -0.25 + 0.4 * p.b, 0.35)).normalized()
				else: way = (way + Vector3(0, 0, 0.45)).normalized()
				var form := int(p.k)
				var ln: float = [0.36, 0.40, 0.52][form] * p.l * size
				var half: float = [0.24, 0.14, 0.16][form] * p.t * size
				_fan(at - way * 0.05, way, across, ln, half, [[b, 0, 0.0]], [4, 2, 3][form], Color(1, 0, 0, 0), 0.25 if form == 2 else 0.0)
				o.fins.append({"u": float(p.u), "b": b, "at": at, "way": way, "side": sd[0]})
	s = steps[Kin.WINGS]
	if s > 0:
		for p in d.of_family(Kin.WINGS):
			var size: float = [0.45, 1.0, 1.2][s - 1]
			for sd: Array in _sides(p):
				var at := skin_at(p.u, sd[1])
				var way := (_normal * 0.6 + Vector3(sd[0] * 0.8, 0.25, 0.25)).normalized() if sd[0] != 0.0 else _normal
				var b0 := _bone(at)
				var ln: float = (0.92 if int(p.k) == 0 else 1.05) * p.l * size
				var wide: float = (0.62 if int(p.k) == 0 else 0.42) * p.t * size
				var mid := _wing(at, way, ln, wide, b0, 1 if int(p.k) != 0 else 0, sqrt(size))
				o.wings.append({"u": float(p.u), "b": [b0, o.rest.size() - 1], "at": at, "mid": mid, "way": way, "side": sd[0], "len": ln})


## A wing of clay: an arm, fingers that spread from its wrist, and a skin between them, hollow between two fingers and at the edge.
## way: along the arm. The outer half hangs on a bone of its own at the wrist, whose place it returns. form 1: longer and narrower.
func _wing(at: Vector3, way: Vector3, ln: float, wide: float, b0: int, form: int, thick: float) -> Vector3:
	var back := (Vector3(0, 0.08, 1) - way * (way.z + 0.08 * way.y)).normalized()
	var nor := way.cross(back).normalized()
	if nor.y < 0.0: nor = -nor
	# in its own plane: x along the arm, y to the tail
	var shoulder := Vector2(-0.05, 0.0)
	var wrist := Vector2(0.42, -0.20)
	var ends: Array[Vector2] = [Vector2(1.0, 0.06), Vector2(0.93, 0.56), Vector2(0.68, 0.92), Vector2(0.36, 0.98)]
	var hip := Vector2(0.02, 0.62)
	if form == 1:
		ends = [Vector2(1.0, 0.34), Vector2(0.80, 0.72), Vector2(0.46, 0.92)]
		hip = Vector2(0.02, 0.70)
	var put := func(q: Vector2) -> Vector3: return at + way * q.x * ln + back * q.y * wide + nor * 0.09 * ln * sin(PI * clampf(q.x, 0.0, 1.0))
	var held := func(q: Vector2) -> Array: return [b0, 0, smoothstep(0.28, 0.58, q.x)]
	var joint: Vector3 = put.call(wrist)
	var b1 := _bone(joint)
	# the skin: one hollow piece between every two fingers, and one between the last finger and the flank
	const S := 5
	const T := 4
	const SKIN := Color(0.85, 0, 0, 0)
	for piece in ends.size():
		var first := _v.size()
		for side: float in [1.0, -1.0]:
			for k in S + 1:
				var s := float(k) / S
				for a in T + 1:
					var t := float(a) / T
					var bow := sin(PI * t)
					var q: Vector2
					if piece < ends.size() - 1: q = wrist + ((ends[piece] - wrist).lerp(ends[piece + 1] - wrist, t)) * s * (1.0 - 0.20 * bow * s)
					else:
						var v := s * (1.0 - 0.18 * bow)
						q = (wrist + (ends[piece] - wrist) * v).lerp(shoulder + (hip - shoulder) * v, t)
					var over := lerpf(0.011, 0.005, s)
					_v.append((put.call(q) as Vector3) - nor * (0.07 * wide * bow * s) + nor * over * side)
					var tilt := cos(PI * t) * 0.42 * s
					var go := (ends[mini(piece + 1, ends.size() - 1)] - ends[piece]) if piece < ends.size() - 1 else Vector2(-1.0, 0.0)
					_n.append((nor * side + (way * go.x * ln + back * go.y * wide).normalized() * tilt * side).normalized())
					_c.append(SKIN)
					_h.append(0.5)
					var f: float = held.call(q)[2]
					_b.append_array([b0, b1, 0, 0])
					_w.append_array([1.0 - f, f, 0.0, 0.0])
		var row := T + 1
		var under := (S + 1) * row
		for k in S:
			for a in T:
				var q := first + k * row + a
				_face3(q, q + 1, q + row, nor)
				_face3(q + 1, q + row + 1, q + row, nor)
				_face3(q + under, q + under + 1, q + under + row, -nor)
				_face3(q + under + 1, q + under + row + 1, q + under + row, -nor)
		for a in T:                                               # the edge
			var q := first + S * row + a
			var out := (_v[q] - joint).normalized()
			_face3(q, q + 1, q + under, out)
			_face3(q + 1, q + under + 1, q + under, out)
	# the arm goes on into the first finger; the others start at the wrist
	const BONE := Color(0, 0, 0, 0)
	for i in ends.size():
		var line: Array[Vector2] = [wrist, wrist.lerp(ends[i], 0.35), wrist.lerp(ends[i], 0.7), ends[i]]
		var fat: Array[float] = [0.034, 0.029, 0.021, 0.010]
		if i == 0:
			line = [shoulder, Vector2(0.20, -0.17), wrist, wrist.lerp(ends[0], 0.35) + Vector2(0.0, -0.05), wrist.lerp(ends[0], 0.7) + Vector2(0.0, -0.03), ends[0]]
			fat = [0.082, 0.064, 0.056, 0.043, 0.029, 0.012]
		var pts: Array[Vector3] = []
		var holds: Array = []
		for q in line:
			pts.append(put.call(q))
			holds.append([b0, b1, held.call(q)[2]])
		_sweep(pts, _scaled(fat, thick), BONE, holds, 7, Vector3.ZERO, 1.0, 0.0)
	_cone(joint - back * 0.03 * thick, (way * 0.35 - back).normalized(), 0.12 * thick, 0.024 * thick, Color(0, 1, 0, 0), [b0, b1, 1.0], way * 0.6)
	return joint


## A triangle that is seen from the side n points to.
func _face3(a: int, b: int, c: int, n: Vector3) -> void:
	if (_v[b] - _v[a]).cross(_v[c] - _v[a]).dot(n) > 0.0: _i.append_array([a, c, b])
	else: _i.append_array([a, b, c])


func _spikes() -> void:
	var s := steps[Kin.SPIKES]
	if s == 0: return
	const PALE := Color(0, 1, 0, 0)
	var horns := s == 3 and _hunter(Kin.SPIKES)
	for p in d.of_family(Kin.SPIKES):
		var many: int = [6, 7, 7][s - 1]
		var ln: float = [0.13, 0.21, 0.22][s - 1] * p.l
		var r: float = [0.030, 0.058, 0.060][s - 1] * p.t
		var base: Vector3 = p.d
		var rows: Array[float] = [0.0]
		if s == 3 and not horns: rows = [0.0, 0.6, -0.6]
		for a in rows:
			for k in many:
				var t := float(k) / (many - 1)
				var u := clampf(p.u + (t - 0.5) * 0.78, 0.02, 0.97)
				var dir := Vector3(base.x, base.y, 0).normalized().rotated(Vector3(0, 0, 1), a)
				var at := skin_at(u, dir)
				var n := _normal
				if _shell: at += n * _sh_lift * 0.8 * (1.0 if _shell_sdf(at + n * 0.01, 0.01) < 0.0 else 0.0)
				var k2 := (0.55 + 0.6 * sin(PI * (0.12 + 0.8 * t))) * (1.0 if a == 0.0 else 0.75)
				var back := d.frame(u).z
				match int(p.k):
					0: _cone(at - n * 0.02, (n + back * 0.35).normalized(), ln * k2, r * k2, PALE, _hold(-2, u), back * 0.5)
					1: _stud(u, dir, r * 1.35 * k2, PALE, 1.1)
					2: _cone(at - n * 0.03, (n + back * 0.15).normalized(), ln * 1.05 * k2, r * 1.0 * k2, PALE, _hold(-2, u), back * 0.3, back, 2.0)
				if int(p.s) == Design.Side.PAIR and a == 0.0 and absf(base.x) > 0.1:
					var at2 := skin_at(u, Vector3(-dir.x, dir.y, dir.z))
					_cone(at2 - _normal * 0.02, (_normal + back * 0.35).normalized(), ln * k2, r * k2, PALE, _hold(-2, u), back * 0.5)
	if horns:
		for sg: float in [1.0, -1.0]:
			var at := skin_at(0.95, d.local_dir(0.95, Vector3(sg * 0.55, 0.85, 0.15)))
			var n := _normal
			_cone(at - n * 0.05, (n + Vector3(sg * 0.35, 0.1, 0.1)).normalized(), 0.44, 0.085, PALE, _hold(-2, 0.95), Vector3(-sg * 0.35, 0.75, -0.75))
