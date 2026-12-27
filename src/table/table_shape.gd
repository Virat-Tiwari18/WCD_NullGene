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
