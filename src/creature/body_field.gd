class_name BodyField
extends RefCounted
## The body is a function: a chain of four clay balls from tail to head, melted together.
## Every point of a unit sphere has a home on the spine and a direction; it slides out along it until it meets the skin.
## So the drawn mesh is always the same sphere, closed and even, whatever the player moulds, and nothing is ever rebuilt.
## Same maths as clay_lib.gdshaderinc, so picking and sockets agree with what is drawn. Change both or neither.
## Model space: forward is -Z, up is +Y, right is +X. Units: metres, about 1.1 across.

const K := 0.26       # how softly the links of the chain melt together
const KJ := 0.17      # how softly a limb melts into the body
const STEPS := 16
const REST: Array[Vector4] = [Vector4(-0.01, 0.17, 0.47, 1.0), Vector4(0.0, 0.06, 0.52, 1.0), Vector4(0.01, -0.06, 0.52, 1.0), Vector4(0.03, -0.17, 0.47, 1.0)]

var ball: Array[Vector4] = REST.duplicate() # tail to head: x = height, y = along (+ is the tail), z = radius, w = width (1 round, 1.6 flat)
var joint: Array[Vector4] = []              # collars: xyz, w radius, 0 = off. At most 12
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


func sdf(p: Vector3) -> float:
	var d := smin(smin(_link(p, ball[0], ball[1]), _link(p, ball[1], ball[2]), K), _link(p, ball[2], ball[3]), K)
	for j in joint:
		if j.w > 0.0: d = smin(d, p.distance_to(Vector3(j.x, j.y, j.z)) - j.w, KJ)
	return d


func grad(p: Vector3) -> Vector3:
	const E := 0.01
	return Vector3(sdf(p + Vector3(E, 0, 0)) - sdf(p - Vector3(E, 0, 0)), sdf(p + Vector3(0, E, 0)) - sdf(p - Vector3(0, E, 0)), sdf(p + Vector3(0, 0, E)) - sdf(p - Vector3(0, 0, E))).normalized()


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
	var o := home(n)
	var t := 0.12
	for i in STEPS: t = maxf(t - sdf(o[0] + o[1] * t) * 0.92, 0.02)
	return o[0] + o[1] * (t + bumps(n) + extra)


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
	var lo := Vector2(9, 9)
	var hi := Vector2(-9, -9)
	var a := 0.0
	var w := 0.0
	for b in ball:
		lo = lo.min(Vector2(b.x - b.z, b.y - b.z))
		hi = hi.max(Vector2(b.x + b.z, b.y + b.z))
		a += b.z * b.z
		w += b.z * b.z * b.z * b.w
	var out := Vector3i.ZERO
	var size := [(hi.y - lo.y) / 1.28, (hi.x - lo.x) / 1.05, w / a / 0.4976]
	for k in 3:
		var s := log(size[k]) / log(1.22)
		out[k] = was[k] if absf(s - was[k]) < 0.62 else clampi(roundi(s), -2, 2)
	return out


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
