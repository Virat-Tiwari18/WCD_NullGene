class_name BodyField
extends RefCounted
## The body is a function: a chain of four clay balls from tail to head, melted together.
## Every point of a unit sphere has a home on the spine and a direction; it slides out along it until it meets the skin.
## So the drawn mesh is always the same sphere, closed and even, whatever the player moulds, and nothing is ever rebuilt.
## Same maths as clay_lib.gdshaderinc, so picking and sockets agree with what is drawn. Change both or neither.
## Model space: forward is -Z, up is +Y, right is +X. Units: metres, about 1.1 across.

const K := 0.26       # how softly the links of the chain melt together
const KJ := 0.17      # how softly a limb melts into the body
const KB := 0.18      # how softly a pulled-out bump melts into the body
const MAX_BUMPS := 6
const STEPS := 24
const REST: Array[Vector4] = [Vector4(-0.01, 0.17, 0.47, 1.0), Vector4(0.0, 0.06, 0.52, 1.0), Vector4(0.01, -0.06, 0.52, 1.0), Vector4(0.03, -0.17, 0.47, 1.0)]

var ball: Array[Vector4] = REST.duplicate() # tail to head: x = height, y = along (+ is the tail), z = radius, w = width (1 round, 1.6 flat)
var joint: Array[Vector4] = []              # collars: xyz, w radius, 0 = off. At most 12
var bump_a := PackedVector4Array([Vector4(), Vector4(), Vector4(), Vector4(), Vector4(), Vector4()])   # pulled-out clay, right side: root xyz + radius, 0 = off
var bump_b := PackedVector4Array([Vector4(), Vector4(), Vector4(), Vector4(), Vector4(), Vector4()])   # and its tip xyz + radius. Seen mirrored left and right
var lump := 0.028                           # size of the hand-made unevenness
var phase := Vector3.ZERO                   # where the lumps are, from the species seed


static func smin(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25


static func _link(p: Vector3, a: Vector4, b: Vector4) -> float:
	var ab := Vector2(b.x - a.x, b.y - a.y)
	var len2 := maxf(ab.length_squared(), 1e-5)
	var h := clampf(((p.y - a.x) * ab.x + (p.z - a.y) * ab.y) / len2, 0.0, 1.0)
	# pulled far apart, the clay between two balls thins into a neck
	var thin := clampf(sqrt(len2) / (a.z + b.z) - 0.55, 0.0, 0.8) * 0.55
	var r := lerpf(a.z, b.z, h) * (1.0 - thin * 4.0 * h * (1.0 - h))
	var w := lerpf(a.w, b.w, h)
	return (Vector3(p.x / w, p.y - a.x - ab.x * h, p.z - a.y - ab.y * h).length() - r) * minf(w, 1.0)


## A capsule whose radius changes along its length: root a, tip b (xyz + radius each).
static func _capsule(p: Vector3, a: Vector4, b: Vector4) -> float:
	var pa := Vector3(p.x - a.x, p.y - a.y, p.z - a.z)
	var ba := Vector3(b.x - a.x, b.y - a.y, b.z - a.z)
	var h := clampf(pa.dot(ba) / maxf(ba.dot(ba), 1e-6), 0.0, 1.0)
	return (pa - ba * h).length() - lerpf(a.w, b.w, h)


func _sdf_with(p: Vector3, with_bumps: bool) -> float:
	var d := smin(smin(_link(p, ball[0], ball[1]), _link(p, ball[1], ball[2]), K), _link(p, ball[2], ball[3]), K)
	if with_bumps:
		var q := Vector3(absf(p.x), p.y, p.z)
		for i in MAX_BUMPS:
			if bump_a[i].w > 0.0:
				d = smin(d, _capsule(q, bump_a[i], bump_b[i]), KB)
	for j in joint:
		if j.w > 0.0: d = smin(d, p.distance_to(Vector3(j.x, j.y, j.z)) - j.w, KJ)
	return d


func sdf(p: Vector3) -> float:
	return _sdf_with(p, true)


func grad(p: Vector3) -> Vector3:
	return _grad_with(p, true)


func _grad_with(p: Vector3, with_bumps: bool) -> Vector3:
	const E := 0.01
	return Vector3(_sdf_with(p + Vector3(E, 0, 0), with_bumps) - _sdf_with(p - Vector3(E, 0, 0), with_bumps), _sdf_with(p + Vector3(0, E, 0), with_bumps) - _sdf_with(p - Vector3(0, E, 0), with_bumps), _sdf_with(p + Vector3(0, 0, E), with_bumps) - _sdf_with(p - Vector3(0, 0, E), with_bumps)).normalized()


func bumps(n: Vector3) -> float:
	var q := n * 2.3 + phase
	return (sin(q.x + 1.7 * sin(q.y)) * sin(q.y + 1.3 * sin(q.z)) + 0.6 * sin(q.z * 1.9 + q.x * 1.3)) * lump


## Where unit direction n lives: a point on the spine and the way out from it.
func home(n: Vector3) -> Array[Vector3]:
	var u := (1.0 - n.z) * 1.5
	var i := clampi(int(u), 0, 2)
	var t := u - i
	var b := Vector2(ball[i].x, ball[i].y)
	var c := Vector2(ball[i + 1].x, ball[i + 1].y)
	var a := Vector2(ball[i - 1].x, ball[i - 1].y) if i > 0 else b * 2.0 - c
	var d := Vector2(ball[i + 2].x, ball[i + 2].y) if i < 2 else c * 2.0 - b
	var m0 := (c - a) * 0.5
	var m1 := (d - b) * 0.5
	var t2 := t * t
	var t3 := t2 * t
	var p := b * (2.0 * t3 - 3.0 * t2 + 1.0) + m0 * (t3 - 2.0 * t2 + t) + c * (3.0 * t2 - 2.0 * t3) + m1 * (t3 - t2)
	var v := b * (6.0 * t2 - 6.0 * t) + m0 * (3.0 * t2 - 4.0 * t + 1.0) + c * (6.0 * t - 6.0 * t2) + m1 * (3.0 * t2 - 2.0 * t)
	var ax := (Vector2(0.0, 0.10) - v).normalized() # towards the tail
	var dir := Vector3(n.x, n.y * ax.y + n.z * ax.x, n.z * ax.y - n.y * ax.x)
	return [Vector3(0.0, p.x, p.y), dir]


## Point of the skin for unit direction n, `extra` metres above it.
func skin(n: Vector3, extra := 0.0) -> Vector3:
	return _skin(n, extra, true)


## The same without the pulled-out bumps: where a bump stands on the body, wherever it is moulded to.
func skin_plain(n: Vector3, extra := 0.0) -> Vector3:
	return _skin(n, extra, false)


func _skin(n: Vector3, extra: float, with_bumps: bool) -> Vector3:
	var o := home(n)
	var t := 0.12
	for i in STEPS: t = maxf(t - _sdf_with(o[0] + o[1] * t, with_bumps) * 0.92, 0.02)
	return o[0] + o[1] * (t + bumps(n) + extra)


## Where direction n meets the body without bumps, and the frame there: [point, way out, across (to the right of the way out), towards the tail].
func root_frame(n: Vector3) -> Array[Vector3]:
	var p0 := skin_plain(n)
	var g := _grad_with(p0, false)
	if g.dot(home(n)[1]) < 0.0:
		g = -g
	var z := Vector3(0, 0, 1) - g * g.z
	z = z.normalized() if z.length() > 0.05 else Vector3.UP
	return [p0, g, g.cross(z).normalized(), z]


## How far body-space point p is from the surface of bump i (mirrored), negative inside it. 1e5 when that bump is off.
func bump_distance(i: int, p: Vector3) -> float:
	if bump_a[i].w <= 0.0:
		return 1e5
	return _capsule(Vector3(absf(p.x), p.y, p.z), bump_a[i], bump_b[i])


## Put the pulled-out bumps (Looks.bumps) on the body as it is now. Centres come from the body without them, so they ride along when it is moulded.
func set_bumps(list: Array) -> void:
	for i in MAX_BUMPS:
		bump_a[i] = Vector4()
		bump_b[i] = Vector4()
	for i in mini(list.size(), MAX_BUMPS):
		var b: Dictionary = list[i]
		var n: Vector3 = b.n
		var fr := root_frame(n)
		var p0: Vector3 = fr[0]
		var g: Vector3 = fr[1]
		var x: Vector3 = fr[2]
		var z: Vector3 = fr[3]
		var l: Vector2 = b.lean
		if n.x == 0.0:
			l.x = 0.0                                         # on the middle line it would grow two
		var r: float = b.r
		var tip := p0 + (g + x * l.x + z * l.y).normalized() * float(b.out)
		var root := p0 - g * (r * 0.3)
		bump_a[i] = Vector4(root.x, root.y, root.z, r)
		bump_b[i] = Vector4(tip.x, tip.y, tip.z, r * 0.7)


func normal(n: Vector3) -> Vector3:
	var a := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var b := n.cross(a)
	const E := 0.03
	var p0 := skin(n)
	var v := (skin((n + b * E).normalized()) - p0).cross(skin((n + a * E).normalized()) - p0)
	return v.normalized() if v.dot(home(n)[1]) > 0.0 else -v.normalized()


## Which unit direction ends up nearest to body-space point p. The inverse of skin(), for sliding parts.
func direction_of(p: Vector3) -> Vector3:
	var lo := -1.0
	var hi := 1.0
	for i in 18:
		var z := (lo + hi) * 0.5
		if (p - home(Vector3(0.0, 0.0, z))[0]).normalized().dot(_axis(z)) > z: lo = z
		else: hi = z
	var z1 := (lo + hi) * 0.5
	var al1 := _axis(z1)
	var up := Vector3(0.0, al1.z, -al1.y)
	var q := p - home(Vector3(0.0, 0.0, z1))[0]
	var side := Vector2(q.x, q.dot(up))
	side = side.normalized() * sqrt(maxf(0.0, 1.0 - z1 * z1)) if side.length() > 1e-4 else Vector2.ZERO
	return Vector3(side.x, side.y, z1).normalized()


func _axis(z: float) -> Vector3:
	# home() turns (0, 0, 1) into the axis when asked at the same place on the spine
	var s := sqrt(maxf(0.0, 1.0 - z * z))
	var d := home(Vector3(0.0, s, z))[1]
	# d = up * s + axis * z with up = (0, az, -ay): solve for the axis
	return Vector3(0.0, d.y * z - d.z * s, d.y * s + d.z * z)


## The form as the sim wants it: long, tall and wide against the resting lump, in whole steps from -2 to 2.
## One step is about a fifth bigger. `was` gives a little stickiness, so a step does not flicker while you drag.
func measure(was := Vector3i.ZERO) -> Vector3i:
	var size := _sizes()
	var out := Vector3i.ZERO
	for k in 3:
		var s := log(size[k]) / log(1.22)
		out[k] = was[k] if absf(s - was[k]) < 0.62 else clampi(roundi(s), -2, 2)
	return out


## The same, before it is rounded to whole steps: long, tall, wide in steps of a fifth.
func steps() -> Vector3:
	var size := _sizes()
	return Vector3(log(size[0]) / log(1.22), log(size[1]) / log(1.22), log(size[2]) / log(1.22))


func _sizes() -> PackedFloat64Array:
	var lo := Vector2(9, 9)
	var hi := Vector2(-9, -9)
	var a := 0.0
	var w := 0.0
	for b in ball:
		lo = lo.min(Vector2(b.x - b.z, b.y - b.z))
		hi = hi.max(Vector2(b.x + b.z, b.y + b.z))
		a += b.z * b.z
		w += b.z * b.z * b.z * b.w
	return PackedFloat64Array([(hi.y - lo.y) / 1.28, (hi.x - lo.x) / 1.05, w / a / 0.4976])


## First point where a ray meets the body, or INF. Body space.
func hit(from: Vector3, dir: Vector3, far := 40.0) -> Vector3:
	var t := maxf(0.0, from.length() - 4.0)
	while t < far:
		var d := sdf(from + dir * t)
		if d < 0.004: return from + dir * t
		t += maxf(d * 0.9, 0.004)
	return Vector3.INF


## Unit sphere of evenly spread triangles. Drawn once, shared by every creature.
static func icosphere(level: int) -> Array:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v := PackedVector3Array()
	for q in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		v.append(q.normalized())
	var f := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	for l in level:
		var mid := {}
		var g := PackedInt32Array()
		for i in range(0, f.size(), 3):
			var m := [0, 0, 0]
			for e in 3:
				var a := f[i + e]
				var b := f[i + (e + 1) % 3]
				var key := mini(a, b) * 100000 + maxi(a, b)
				if not mid.has(key):
					mid[key] = v.size()
					v.append(((v[a] + v[b]) * 0.5).normalized())
				m[e] = mid[key]
			g.append_array([f[i], m[0], m[2], f[i + 1], m[1], m[0], f[i + 2], m[2], m[1], m[0], m[1], m[2]])
		f = g
	f.reverse() # Godot draws clockwise faces as the front
	return [v, f]
