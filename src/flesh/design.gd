class_name Design
extends RefCounted
## The shape of a species: a spine of soft balls and a list of parts stuck on it. Free to mould, any number of parts, uneven ones too.
## Body space: x right, y up, z towards the tail. The spine lies in the x = 0 plane, from the rear (u = 0) to the head (u = 1).

const MAX_NODES := 9
const MIN_NODES := 3
const MAX_PARTS := 16
const LOAD_PARTS := 48                      # a rolled animal carries sleeping parts of every family
const FOOT_FAR := 0.5                       # how far a hand can set a foot from where it would stand by itself
const R_MIN := 0.07
const R_MAX := 0.62

enum Side { PAIR, RIGHT, LEFT, MIDDLE }

## y, z, radius, width (x against the round) of each ball of the spine, rear first.
var spine: Array[Vector4] = []
## {f: family, k: form, u: along the spine, d: direction off the spine (x right, y up, z back), s: Side, l: longer, t: thicker, b: bend}
## and, when a hand has done it, {x: 1 for one more of a family, fx, fz: how far out and back the foot of a leg stands}
var parts: Array[Dictionary] = []
var target: Array[Vector4] = []      # what the body grows towards by itself, until it is moulded by hand
var moulded := false
var plan := 0

## How many forms each family has. What a form looks like is decided in FleshBaker.
const FORMS: Array = [
	["ball", "stalk", "sleepy"], ["snout", "beak", "shovel", "grin"], ["paw", "hoof", "sucker", "frog"], ["fingers", "pincer", "mitt"], ["knob", "spade", "hook", "plain"],
	["dome", "bands", "saddle"], ["fan", "paddle", "wing"], ["sail", "leaf"], ["thorn", "knob", "plate"], ["bob", "leaf"],
	["leaf", "bat", "floppy", "trumpet"], ["button", "pig", "trunk"], ["bubbles", "chimneys"],
]
const PLAN_NAMES: Array[String] = ["climber", "stack", "flyer", "hunter", "brute", "blob", "row", "fold", "suitcase"]
const ROLLS: Array[int] = [0, 1, 2, 3, 5, 6, 7, 8]      # the brute is out: it looked borrowed


static func roll(text: String, p_plan := -1) -> Design:
	var r := Island.stream(text, "design")
	var d := Design.new()
	d.plan = ROLLS[r.randi_range(0, ROLLS.size() - 1)] if p_plan < 0 else p_plan
	match d.plan:
		0: d.target = [Vector4(0.02, 0.60, 0.17, 0.95), Vector4(0.10, 0.32, 0.23, 0.95), Vector4(0.13, 0.0, 0.24, 0.92), Vector4(0.08, -0.32, 0.24, 0.95), Vector4(0.18, -0.60, 0.15, 1.0), Vector4(0.27, -0.84, 0.20, 1.15)]
		1: d.target = [Vector4(-0.30, 0.06, 0.32, 1.0), Vector4(-0.05, 0.03, 0.37, 1.0), Vector4(0.24, 0.0, 0.31, 1.0), Vector4(0.52, -0.03, 0.23, 1.0), Vector4(0.76, -0.07, 0.20, 1.0)]
		2: d.target = [Vector4(-0.02, 0.46, 0.17, 1.0), Vector4(0.02, 0.20, 0.24, 1.0), Vector4(0.12, -0.08, 0.23, 1.0), Vector4(0.36, -0.24, 0.14, 1.0), Vector4(0.62, -0.28, 0.12, 1.0), Vector4(0.80, -0.42, 0.18, 1.05)]
		3: d.target = [Vector4(-0.04, 0.60, 0.19, 1.05), Vector4(0.02, 0.28, 0.27, 1.05), Vector4(0.02, -0.06, 0.26, 1.05), Vector4(0.24, -0.26, 0.24, 1.1), Vector4(0.54, -0.34, 0.20, 1.1), Vector4(0.74, -0.50, 0.24, 1.2)]
		4: d.target = [Vector4(-0.10, 0.44, 0.22, 1.1), Vector4(0.06, 0.20, 0.31, 1.15), Vector4(0.20, -0.12, 0.37, 1.2), Vector4(0.22, -0.44, 0.27, 1.1), Vector4(0.14, -0.72, 0.24, 1.15)]
		6: d.target = [Vector4(0.0, 1.02, 0.16, 1.0), Vector4(0.03, 0.72, 0.21, 1.0), Vector4(0.04, 0.38, 0.22, 1.0), Vector4(0.04, 0.02, 0.22, 1.0), Vector4(0.03, -0.34, 0.22, 1.0), Vector4(0.05, -0.68, 0.21, 1.0), Vector4(0.10, -1.0, 0.21, 1.15)]
		7: d.target = [Vector4(0.10, 0.70, 0.17, 1.05), Vector4(0.50, 0.62, 0.17, 1.0), Vector4(0.86, 0.32, 0.17, 1.0), Vector4(0.92, -0.06, 0.18, 1.0), Vector4(0.70, -0.42, 0.18, 1.05), Vector4(0.40, -0.60, 0.22, 1.1)]
		8: d.target = [Vector4(0.02, 0.36, 0.13, 1.0), Vector4(0.06, 0.14, 0.18, 1.0), Vector4(0.18, -0.12, 0.21, 1.05), Vector4(0.30, -0.42, 0.28, 1.1), Vector4(0.30, -0.74, 0.29, 1.15)]
		_: d.target = [Vector4(-0.04, 0.24, 0.32, 1.05), Vector4(0.03, 0.05, 0.44, 1.1), Vector4(0.08, -0.16, 0.42, 1.15)]
	var squash := r.randf_range(0.9, 1.12)
	for i in d.target.size():
		var q := d.target[i]
		q.x = q.x * r.randf_range(0.85, 1.15) + r.randf_range(-0.02, 0.02)
		q.y *= squash
		q.z *= r.randf_range(0.88, 1.12)
		q.w *= r.randf_range(0.93, 1.08)
		d.target[i] = q
	d.spine = d.infant()
	return d


## The body it hatches with in the first generation: the same number of balls, pushed together into one lump.
func infant() -> Array[Vector4]:
	var out: Array[Vector4] = []
	var n := target.size()
	for i in n:
		var u := float(i) / (n - 1)
		var q := target[i]
		out.append(Vector4(q.x * 0.10, lerpf(0.22, -0.24, u), lerpf(0.32, 0.34, u) - 0.06 * absf(u - 0.5), 1.05))
	return out


## One generation older: the body stretches a little towards what it wants to be.
func grow_up(k := 0.3) -> void:
	if moulded or target.size() != spine.size(): return
	for i in spine.size(): spine[i] = spine[i].lerp(target[i], k)


func copy() -> Design:
	var d := Design.new()
	d.spine = spine.duplicate()
	d.target = target.duplicate()
	d.parts = parts.duplicate(true)
	d.moulded = moulded
	d.plan = plan
	return d


# --------------------------------------------------------------------- parts

func of_family(f: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in parts:
		if int(p.f) == f: out.append(p)
	return out


func drop_family(f: int) -> void:
	for i in range(parts.size() - 1, -1, -1):
		if int(parts[i].f) == f: parts.remove_at(i)


static func part(f: int, k: int, u: float, dir: Vector3, side := Side.PAIR, l := 1.0, t := 1.0, b := 0.0) -> Dictionary:
	return {"f": f, "k": k, "u": u, "d": dir.normalized(), "s": side, "l": l, "t": t, "b": b}


## The direction off the spine at u that looks along `way` in body space.
func local_dir(u: float, way: Vector3) -> Vector3:
	var fr := frame(u)
	return Vector3(way.x, way.dot(fr.y), way.dot(fr.z)).normalized()


## Put the parts of a family on the body the way this species would. Called when a family is grown for the first time.
func sprout(f: int, text: String) -> void:
	drop_family(f)
	var r := Island.stream(text, "sprout%d" % f)
	var upright := plan == 1
	var form := r.randi_range(0, (FORMS[f] as Array).size() - 1)
	match f:
		Kin.EYES:
			if plan == 6:
				parts.append(part(f, form, 0.97, local_dir(0.97, Vector3(0.5, 0.7, -0.72)), Side.PAIR, 1.0, 1.05))
				for k in 5: parts.append(part(f, 0, 0.76 - 0.14 * k, Vector3(0, 1, 0), Side.MIDDLE, 1.0, 0.72))
			elif upright and r.randf() < 0.7:
				for k in 3: parts.append(part(f, form, [0.95, 0.72, 0.45][k], local_dir([0.95, 0.72, 0.45][k], Vector3([0.45, 0.75, 0.55][k], 0.15, [-0.9, -0.7, -0.85][k])), Side.PAIR, 1.0, [0.95, 0.62, 0.78][k]))
			else:
				parts.append(part(f, form, 0.97, local_dir(0.97, Vector3(r.randf_range(0.42, 0.62), r.randf_range(0.55, 0.8), -0.72)), Side.PAIR, 1.0, r.randf_range(0.85, 1.25)))
				if r.randf() < 0.22: parts.append(part(f, form, 0.95, local_dir(0.95, Vector3(0, 0.95, -0.4)), Side.MIDDLE, 1.0, r.randf_range(0.7, 1.0)))
		Kin.MOUTH:
			parts.append(part(f, 3 if plan == 5 else (0 if plan == 8 else form), 1.0, local_dir(1.0, Vector3(0, -0.22, -1.0)), Side.MIDDLE, r.randf_range(0.8, 1.25), r.randf_range(0.85, 1.2) * (1.35 if plan == 8 else 1.0)))
		Kin.LEGS:
			match plan:
				1:
					for k in 2: parts.append(part(f, form, 0.06, Vector3(0.75, [0.55, -0.7][k], 0.45), Side.PAIR, 1.0, 1.0, 0.6))
					parts.append(part(f, form, 0.04, Vector3(0, 0.9, 0.5), Side.MIDDLE, 1.0, 1.0, 0.6))
				6:
					for k in 4: parts.append(part(f, form, 0.84 - 0.25 * k, Vector3(0.75, -0.65, 0.0), Side.PAIR, 0.62, 0.95, -0.5 if k < 2 else 0.6))
				7:
					parts.append(part(f, form, 0.80, local_dir(0.80, Vector3(0.95, 0.1, 0.1)), Side.PAIR, 1.9, 1.15, -0.4))
					parts.append(part(f, form, 0.05, local_dir(0.05, Vector3(0.9, -0.3, 0.1)), Side.PAIR, 1.2, 1.2, 0.8))
				8: parts.append(part(f, form, 0.30, Vector3(0.75, -0.6, 0.1), Side.PAIR, 1.75, 0.8, -0.9))
				2, 5: parts.append(part(f, form, 0.32 if plan == 2 else 0.35, Vector3(0.75, -0.6, 0.1), Side.PAIR, 1.15 if plan == 2 else 0.85, 1.1, -0.8))
				_:
					parts.append(part(f, form, 0.66 if plan == 0 else 0.55, Vector3(0.75, -0.62, 0.0), Side.PAIR, 1.05, 1.0 if plan != 4 else 0.9, -0.5))
					parts.append(part(f, form, 0.12, Vector3(0.75, -0.62, 0.1), Side.PAIR, 1.0 if plan != 4 else 0.75, 1.1, 0.8))
					if r.randf() < 0.18: parts.append(part(f, form, 0.38, Vector3(0.8, -0.6, 0.0), Side.PAIR, 0.9, 0.9, 0.2))
		Kin.ARMS:
			var au: float = [0.8, 0.55, 0.52, 0.72, 0.72, 0.6, 0.9, 0.62, 0.45][plan]
			parts.append(part(f, form, au, local_dir(au, Vector3(0.95, -0.1, -0.3)), Side.PAIR, 1.45 if plan == 4 else 1.0, 1.5 if plan == 4 else 1.0, 0.3))
		Kin.TAIL:
			parts.append(part(f, form, 0.0, Vector3(0, 0.25 if not upright else 0.8, 1.0) if plan != 7 else Vector3(0, 1.0, 0.15), Side.MIDDLE, r.randf_range(0.8, 1.3), r.randf_range(0.85, 1.15), r.randf_range(-0.2, 1.0)))
		Kin.SHELL:
			parts.append(part(f, form, 0.42, Vector3(0, 1, 0), Side.MIDDLE, r.randf_range(0.9, 1.15), 1.0))
		Kin.FINS:
			parts.append(part(f, form, 0.5, local_dir(0.5, Vector3(1.0, 0.0, 0.15)), Side.PAIR, 1.0, 1.0, r.randf_range(-0.4, 0.4)))
			if r.randf() < 0.5: parts.append(part(f, form, 0.45, Vector3(0, 1, 0.2), Side.MIDDLE, 0.9, 1.0))
		Kin.WINGS:
			parts.append(part(f, form, 0.6, local_dir(0.6, Vector3(0.7, 0.75, 0.1)), Side.PAIR, 1.0, 1.0))
			if plan == 2: parts.append(part(f, form, 0.34, local_dir(0.34, Vector3(0.7, 0.75, 0.2)), Side.PAIR, 0.75, 0.9))
		Kin.SPIKES:
			parts.append(part(f, form, 0.45, Vector3(0, 1, 0), Side.MIDDLE, 1.0, 1.0))
		Kin.FEELERS:
			parts.append(part(f, form, 0.98, local_dir(0.98, Vector3(0.34, 0.9, -0.25)), Side.PAIR, r.randf_range(0.85, 1.25), 1.0, r.randf_range(-0.3, 0.6)))
		Kin.EARS:
			parts.append(part(f, form, 0.95, local_dir(0.95, Vector3(0.68, 0.72, 0.28)), Side.PAIR, r.randf_range(0.85, 1.35), r.randf_range(0.85, 1.25), r.randf_range(-0.3, 0.6)))
		Kin.NOSE:
			parts.append(part(f, form, 1.0, local_dir(1.0, Vector3(0, 0.05, -1.0)), Side.MIDDLE, r.randf_range(0.85, 1.25), r.randf_range(0.85, 1.25)))
		Kin.GLANDS:
			parts.append(part(f, form, 0.4, Vector3(0, 1, 0), Side.MIDDLE, 1.0, r.randf_range(0.85, 1.2)))


# --------------------------------------------------------------------- the spine as a curve

func node_f(u: float) -> float:
	return clampf(u, 0.0, 1.0) * (spine.size() - 1)


static func _cr(a: Vector4, b: Vector4, c: Vector4, d: Vector4, f: float) -> Vector4:
	return 0.5 * (2.0 * b + (c - a) * f + (2.0 * a - 5.0 * b + 4.0 * c - d) * f * f + (3.0 * b - a - 3.0 * c + d) * f * f * f)


## y, z, radius, width at u.
func at(u: float) -> Vector4:
	var n := spine.size()
	var x := node_f(u)
	var i := mini(int(x), n - 2)
	var b := spine[i]
	var c := spine[i + 1]
	var a := spine[i - 1] if i > 0 else 2.0 * b - c
	var e := spine[i + 2] if i < n - 2 else 2.0 * c - b
	var q := _cr(a, b, c, e, x - i)
	q.z = maxf(q.z, R_MIN * 0.8)
	return q


## Columns: x right, y off the back, z towards the tail along the spine.
func frame(u: float) -> Basis:
	var a := at(u - 0.04)
	var b := at(u + 0.04)
	var t := Vector3(0, b.x - a.x, b.y - a.y)
	t = t.normalized() if t.length() > 1e-4 else Vector3(0, 0, -1)
	return Basis(Vector3.RIGHT, Vector3.RIGHT.cross(t), -t)


func length() -> float:
	var s := 0.0
	for i in spine.size() - 1: s += Vector2(spine[i].x, spine[i].y).distance_to(Vector2(spine[i + 1].x, spine[i + 1].y))
	return s


## How much clay the body is: about 1 for the lump it hatches with.
func bulk() -> float:
	var v := 0.0
	for i in spine.size() - 1:
		var a := spine[i]
		var b := spine[i + 1]
		var r := (a.z + b.z) * 0.5
		v += PI * r * r * (a.w + b.w) * 0.5 * Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y))
	var e0 := spine[0].z
	var e1 := spine[spine.size() - 1].z
	return (v + 2.1 * (e0 * e0 * e0 + e1 * e1 * e1)) / 0.32


# --------------------------------------------------------------------- saving

func to_dict() -> Dictionary:
	var s: Array = []
	for q in spine: s.append([snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001), snappedf(q.w, 0.001)])
	var g: Array = []
	for q in target: g.append([snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001), snappedf(q.w, 0.001)])
	var p: Array = []
	for q in parts:
		p.append([int(q.f), int(q.k), snappedf(q.u, 0.001), snappedf(q.d.x, 0.001), snappedf(q.d.y, 0.001), snappedf(q.d.z, 0.001), int(q.s), snappedf(q.l, 0.001), snappedf(q.t, 0.001), snappedf(q.b, 0.001), int(q.get("x", 0))])
		if q.has("fx"): (p[-1] as Array).append_array([snappedf(q.fx, 0.001), snappedf(q.fz, 0.001)])
	return {"spine": s, "target": g, "parts": p, "moulded": moulded, "plan": plan}


static func from_dict(d: Dictionary) -> Design:
	var out := Design.new()
	out.spine = _nodes(d.get("spine", null))
	if out.spine.size() < MIN_NODES: return null
	out.target = _nodes(d.get("target", null))
	out.moulded = bool(d.get("moulded", false))
	out.plan = clampi(int(d.get("plan", 0)), 0, PLAN_NAMES.size() - 1)
	var p: Variant = d.get("parts", [])
	if p is Array:
		for q: Variant in p:
			if not (q is Array) or (q as Array).size() not in [10, 11, 13] or out.parts.size() >= LOAD_PARTS: continue
			var ok := true
			for x: Variant in q:
				if not (x is int or x is float) or not is_finite(float(x)): ok = false
			if not ok: continue
			var f := clampi(int(q[0]), 0, Kin.COUNT - 1)
			var dir := Vector3(q[3], q[4], q[5])
			if dir.length() < 0.1: continue
			out.parts.append(part(f, clampi(int(q[1]), 0, (FORMS[f] as Array).size() - 1), clampf(q[2], 0.0, 1.0), dir, clampi(int(q[6]), 0, 3), clampf(q[7], 0.4, 2.2), clampf(q[8], 0.4, 2.2), clampf(q[9], -1.0, 1.0)))
			if q.size() >= 11 and int(q[10]) != 0: out.parts[-1]["x"] = 1         # one more of its family
			if q.size() == 13:
				out.parts[-1]["fx"] = clampf(q[11], -FOOT_FAR, FOOT_FAR)
				out.parts[-1]["fz"] = clampf(q[12], -FOOT_FAR, FOOT_FAR)
	return out


static func _nodes(v: Variant) -> Array[Vector4]:
	var out: Array[Vector4] = []
	if not (v is Array): return out
	for q: Variant in v:
		if not (q is Array) or (q as Array).size() != 4 or out.size() >= MAX_NODES: continue
		var n := Vector4(float(q[0]), float(q[1]), float(q[2]), float(q[3]))
		if not n.is_finite(): continue
		out.append(Vector4(clampf(n.x, -1.6, 1.6), clampf(n.y, -1.8, 1.8), clampf(n.z, R_MIN, R_MAX), clampf(n.w, 0.5, 1.8)))
	return out
