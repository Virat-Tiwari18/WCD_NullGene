class_name TableShape
extends RefCounted
## The world as a thing on a table: five clay pieces round one round gap. Neighbours share the same wavy edge, so they fit.
## Piece i is centred on angle_of(i). Units: metres in the creator's scale, the bare body is about .56 in radius.

const GAP := 0.60       # radius of the round gap
const PIECES := 5
const THICK := 0.42
const LIP := 0.07       # how softly the edges roll over
const NU := 28          # points across a piece
const NV := 18          # points outwards


static func angle_of(i: float) -> float:
	return TAU * (i + 0.5) / PIECES - PI * 0.5


## The cut between piece i - 1 and piece i, v from the gap (0) to the rim (1).
static func cut(i: int, v: float) -> float:
	var k := float(posmod(i, PIECES))
	return TAU * i / PIECES - PI * 0.5 + sin(PI * v) * 0.16 * sin(v * 5.0 + k * 2.4)


static func rim(a: float) -> float:
	return 2.35 + 0.22 * sin(a * 2.0 + 0.7) + 0.12 * sin(a * 3.0 + 2.0) + 0.05 * sin(a * 7.0)


## Point of the plan for piece i, u 0..1 across, v 0..1 outwards.
static func plan(i: int, u: float, v: float) -> Vector2:
	var a := lerpf(cut(i, v), cut(i + 1, v), u)
	return Vector2(cos(a), sin(a)) * lerpf(GAP, rim(a), v)


## Height of the top. Lower at every edge, so the joins read as soft grooves.
static func top(i: int, u: float, v: float) -> float:
	var p := plan(i, u, v)
	var side := minf(u, 1.0 - u) * TAU / PIECES * p.length()
	var out := minf(v, 1.0 - v) * (rim(p.angle()) - GAP)
	var e := clampf(minf(side, out) / LIP, 0.0, 1.0)
	var hills := 0.05 * sin(p.x * 3.1 + i) * sin(p.y * 2.7 + 1.3) + 0.03 * sin(p.x * 6.3) * sin(p.y * 5.7 + i)
	return THICK - LIP * (1.0 - sqrt(1.0 - (1.0 - e) * (1.0 - e))) + hills * smoothstep(0.0, 1.0, clampf(minf(side, out) / 0.35, 0.0, 1.0))


## Closed mesh of piece i, in table space, ready for clay_part (black vertex colour). Rebuild never; five in all.
static func piece(i: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for b in NV + 1:
		for a in NU + 1:
			# points crowd towards the edges, where the lip bends
			var uu := 0.5 - 0.5 * cos(PI * a / NU)
			var vv := 0.5 - 0.5 * cos(PI * b / NV)
			var p := plan(i, uu, vv)
			v.append(Vector3(p.x, top(i, uu, vv), p.y))
	var w := NU + 1
	for b in NV:
		for a in NU:
			var q := b * w + a
			idx.append_array([q, q + w, q + 1, q + 1, q + w, q + w + 1])
	# walls and floor
	var ring := PackedInt32Array()
	for a in NU: ring.append(a)
	for b in NV: ring.append(b * w + NU)
	for a in NU: ring.append(NV * w + NU - a)
	for b in NV: ring.append((NV - b) * w)
	var n := ring.size()
	var from := v.size()
	for r in 5:
		var y := [0.75, 0.45, 0.18, 0.03, 0.0][r] as float
		var grow := [0.012, 0.020, 0.010, -0.02, -0.06][r] as float
		for k in n:
			var c := v[ring[k]]
			var side := (v[ring[(k + 1) % n]] - v[ring[posmod(k - 1, n)]])
			var o := Vector3(-side.z, 0.0, side.x).normalized() # outwards for this ring's direction
			var lumps := 1.0 + 0.6 * sin(k * 0.9 + r * 1.7)
			v.append(Vector3(c.x, 0.0, c.z) - o * grow * lumps + Vector3(0.0, y * (THICK - LIP), 0.0))
	for r in 5:
		for k in n:
			var a0 := ring[k] if r == 0 else from + (r - 1) * n + k
			var a1 := ring[(k + 1) % n] if r == 0 else from + (r - 1) * n + (k + 1) % n
			var b0 := from + r * n + k
			var b1 := from + r * n + (k + 1) % n
			idx.append_array([a0, a1, b0, a1, b1, b0])
	var mid := Vector3.ZERO
	for k in n: mid += v[from + 4 * n + k] / n
	v.append(mid)
	for k in n: idx.append_array([from + 4 * n + k, from + 4 * n + (k + 1) % n, v.size() - 1])
	var nor := PackedVector3Array()
	nor.resize(v.size())
	for k in range(0, idx.size(), 3):
		var f := (v[idx[k + 2]] - v[idx[k]]).cross(v[idx[k + 1]] - v[idx[k]])
		for e in 3: nor[idx[k + e]] += f
	var col := PackedColorArray()
	col.resize(v.size())
	col.fill(Color.BLACK)
	for k in nor.size(): nor[k] = nor[k].normalized()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Outline of piece i on the table, for its dashed gap. Closed, evenly walkable.
static func outline(i: int, points := 96) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in points:
		var s := 4.0 * k / points
		var f := s - floorf(s)
		match int(s):
			0: out.append(plan(i, f, 0.0))
			1: out.append(plan(i, 1.0, f))
			2: out.append(plan(i, 1.0 - f, 1.0))
			3: out.append(plan(i, 0.0, 1.0 - f))
	return out


const PEBBLE_R := 0.34         # radius of a pebble, a loose island set into the table beyond the rim
const PEBBLE_H := 0.17         # and its height
const PEBBLE_K := 32           # points round
## radius as a share of PEBBLE_R and height in metres: from the top middle outwards, round the lip and under to the bottom
const PEBBLE_RINGS: Array = [[0.0, 0.170], [0.45, 0.172], [0.78, 0.160], [0.92, 0.135], [1.0, 0.092], [1.0, 0.048], [0.94, 0.012], [0.72, 0.0]]


## A small, rounded and slightly irregular clay disc, the same every time for one word. Black vertex colour; with `swirl` the red
## channel carries soft swirls, for the second colour of clay_part.
static func pebble(word: String, swirl := false) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = hash("pebble-" + word)
	var p1 := r.randf() * TAU
	var p2 := r.randf() * TAU
	var p3 := r.randf() * TAU
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	v.append(Vector3(0.0, (PEBBLE_RINGS[0][1] as float) * (1.0 + 0.05 * sin(p3)), 0.0))
	var n := PEBBLE_RINGS.size()
	for ring in range(1, n):
		var frac := PEBBLE_RINGS[ring][0] as float
		var y := PEBBLE_RINGS[ring][1] as float
		for k in PEBBLE_K:
			var a := TAU * k / PEBBLE_K
			var rad := PEBBLE_R * (1.0 + 0.07 * sin(2.0 * a + p1) + 0.05 * sin(3.0 * a + p2) + 0.025 * sin(5.0 * a + p3)) * frac
			var h := y * (1.0 + 0.06 * sin(2.0 * a + p3)) if y > 0.02 else y
			v.append(Vector3(cos(a) * rad, h, sin(a) * rad))
	v.append(Vector3(0.0, 0.0, 0.0))
	var bottom := v.size() - 1
	for k in PEBBLE_K:
		idx.append_array([0, 1 + k, 1 + (k + 1) % PEBBLE_K])
	for ring in range(1, n - 1):
		for k in PEBBLE_K:
			var p0 := 1 + (ring - 1) * PEBBLE_K + k
			var p1b := 1 + (ring - 1) * PEBBLE_K + (k + 1) % PEBBLE_K
			var q0 := p0 + PEBBLE_K
			var q1 := p1b + PEBBLE_K
			idx.append_array([p0, q0, p1b, p1b, q0, q1])
	var last := 1 + (n - 2) * PEBBLE_K
	for k in PEBBLE_K:
		idx.append_array([bottom, last + (k + 1) % PEBBLE_K, last + k])
	var nor := PackedVector3Array()
	nor.resize(v.size())
	for k in range(0, idx.size(), 3):
		var f := (v[idx[k + 2]] - v[idx[k]]).cross(v[idx[k + 1]] - v[idx[k]])
		for e in 3:
			nor[idx[k + e]] += f
	var col := PackedColorArray()
	col.resize(v.size())
	for k in v.size():
		nor[k] = nor[k].normalized()
		var s := smoothstep(-0.2, 0.5, sin(v[k].x * 7.0 + 0.6 + p1) + sin(v[k].z * 8.0 + p2)) if swirl else 0.0
		col[k] = Color(s, 0.0, 0.0, 1.0)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
