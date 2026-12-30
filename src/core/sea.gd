class_name Sea
extends RefCounted
## The water round one island: where the shore runs, how deep the bed lies, which rocks stand in it. No nodes.
## The rules and the picture both read it here, so nobody swims through a rock you can see.

const LEVEL := 0.10                  # height of the water
const N := 360                       # points of the shore, one a degree
const LIP := 0.6                     # the rounded edge of the land, as wide as on the slab (IslandView.LIP)
const OUT := 13.0                    # nobody gets further from the shore than this, metres
const REEF := 2.6                    # how far a reef reaches out
const AWASH := 0.12                  # a rock whose top is less than this under water is in the way

var rim := PackedFloat32Array()      # metres from the middle of the island to the shore
var edge := PackedFloat32Array()     # height of the land where its rounded edge begins
var rocks: Array[Vector4] = []       # x, z, radius, height of the top
var reef := 0                        # the first so many rocks are the two reefs at the ends of the barrier
var mussels: Array[Vector2] = []     # where shellfish sit in the shallows


## Metres of water over the bed, `d` metres beyond the shore. Below 0 the bed lies dry.
static func depth(d: float) -> float:
	if d < 0.0: return 0.03 + 0.15 * d
	return 0.03 + 0.08 * d + 1.9 * smoothstep(2.0, 11.0, d)


## The height of the bed there.
static func bed(d: float) -> float:
	return LEVEL - depth(d)


## How far out the water is this deep.
static func reach(deep: float) -> float:
	var a := -LIP
	var b := OUT
	for i in 14:
		var m := (a + b) * 0.5
		if depth(m) < deep: a = m
		else: b = m
	return a


func _at(list: PackedFloat32Array, p: Vector2) -> float:
	var q := fposmod(atan2(p.y, p.x), TAU) * N / TAU
	var i := int(q) % N
	return lerpf(list[i], list[(i + 1) % N], q - floorf(q))


## Metres beyond the shore, straight out from the middle of the island. Below 0 on land.
func beyond(p: Vector2) -> float:
	return p.length() - _at(rim, p)


## The place `d` metres beyond the shore on the same way out.
func place(p: Vector2, d: float) -> Vector2:
	return p.normalized() * (_at(rim, p) + d)


## What feet stand on from the rounded edge of the land outwards: the land bends down, then the bed takes over. Only for d > -LIP.
func floor_at(p: Vector2, d: float) -> float:
	var low := bed(d)
	if d >= 0.0: return low
	var k := clampf((d + LIP) / LIP, 0.0, 1.0)
	return maxf(low, _at(edge, p) - LIP * (1.0 - sqrt(1.0 - k * k)))


## Whether this rock reaches the surface, so that nobody gets past it.
static func in_the_way(q: Vector4) -> bool:
	return q.w > LEVEL - AWASH


static func make(isl: Island) -> Sea:
	var s := Sea.new()
	s._find_shore(isl)
	var r := Island.stream(isl.seed_text, "sea")
	if isl.barrier >= 0: s._lay_reefs(isl, r)
	s._lay_mussels(isl, r)
	s._lay_rocks(isl, r)
	return s


## How far from the edge of the land this is, smoothly.
static func _coast(isl: Island, x: float, z: float) -> float:
	var fx := clampf(x + Island.HX, 0.0, Island.NX - 1.001)
	var fz := clampf(z + Island.HZ, 0.0, Island.NZ - 1.001)
	var n := int(fz) * Island.NX + int(fx)
	fx -= int(fx)
	fz -= int(fz)
	var c := isl.coast
	return lerpf(lerpf(c[n], c[n + 1], fx), lerpf(c[n + Island.NX], c[n + Island.NX + 1], fx), fz)


func _find_shore(isl: Island) -> void:
	rim.resize(N)
	edge.resize(N)
	for a in N:
		var way := Vector2.from_angle(TAU * a / N)
		var lim := minf(21.9 / maxf(absf(way.x), 0.0001), 15.9 / maxf(absf(way.y), 0.0001))
		var good := 0.0
		var r := 0.0
		while r < lim and _coast(isl, way.x * r, way.y * r) > 0.0:
			good = r
			r += 0.1
		var bad := minf(r, lim)
		for i in 10:
			var m := (good + bad) * 0.5
			if _coast(isl, way.x * m, way.y * m) > 0.0: good = m
			else: bad = m
		rim[a] = good
	for pass_n in 3:
		var was := rim.duplicate()
		for a in N: rim[a] = was[a] * 0.5 + (was[(a + 1) % N] + was[(a + N - 1) % N]) * 0.25
	for a in N:
		rim[a] -= 0.05
		var q := Vector2.from_angle(TAU * a / N) * (rim[a] - LIP)
		edge[a] = isl.height_at(q.x, q.y)


## Rocks shoulder to shoulder before both ends of the barrier: too close to wade through, short enough to swim round.
func _lay_reefs(isl: Island, r: RandomNumberGenerator) -> void:
	var half := Island.BAND_HALF[isl.barrier] + 0.25
	for s: float in [-1.0, 1.0]:
		var z := 0.0
		while absf(z) < 18.0 and beyond(Vector2(isl.band_x(z), z)) < 0.0: z += 0.1 * s
		var x := isl.band_x(z)
		var rows := maxi(ceili(half * 2.0 / 0.85), 2)
		for i in rows + 1:
			var u := lerpf(-half, half, float(i) / rows)
			for k in 4:
				var p := Vector2(x + u + r.randf_range(-0.12, 0.12), z)
				# along the shore the edge is not straight: every column starts at its own shore
				p = place(p, 0.0) + Vector2(0.0, s) * (-0.25 + 0.93 * k + r.randf_range(-0.10, 0.10))
				var big := r.randf_range(0.50, 0.62) * (1.12 if (i + k) % 3 == 0 else 1.0)
				rocks.append(Vector4(p.x, p.y, big, LEVEL + r.randf_range(0.05, 0.42) * (1.0 if k < 3 else 0.6)))
	reef = rocks.size()


## Shellfish at wading depth, two or three where you begin and one behind the barrier.
func _lay_mussels(isl: Island, r: RandomNumberGenerator) -> void:
	for want in 4:
		for k in 60:
			var a := PI + r.randf_range(-1.25, 1.25) if want < 3 else r.randf_range(-0.9, 0.9)
			var p := place(Vector2.from_angle(a), r.randf_range(0.55, 1.1))
			if isl.barrier >= 0 and absf(p.x - isl.band_x(p.y)) < Island.BAND_HALF[isl.barrier] + 3.0: continue
			var ok := true
			for q in mussels: if q.distance_to(p) < 5.0: ok = false
			if not ok: continue
			mussels.append(p)
			break


## What else lies in the water. Most of it is only to look at.
func _lay_rocks(isl: Island, r: RandomNumberGenerator) -> void:
	for k in 260:
		if rocks.size() >= reef + 64: break
		var d := r.randf_range(0.5, 6.5)
		var p := place(Vector2.from_angle(r.randf() * TAU), d)
		var big := r.randf_range(0.16, 0.42) * (1.0 if d < 2.5 else 1.8)
		if r.randf() < 0.14: big *= 1.7
		var top := bed(d) + big * r.randf_range(0.5, 1.15)
		var stands := top > LEVEL - AWASH
		var ok := true
		for i in rocks.size():
			var q := rocks[i]
			var gap := Vector2(q.x, q.y).distance_to(p) - q.z - big
			if gap < (1.3 if stands and in_the_way(q) else -0.1): ok = false
		for q in mussels: if q.distance_to(p) < big + 0.8: ok = false
		if isl.barrier >= 0 and stands and absf(p.x - isl.band_x(p.y)) < Island.BAND_HALF[isl.barrier] + 3.0: ok = false      # the way round the reef stays open
		if ok: rocks.append(Vector4(p.x, p.y, big, top))
