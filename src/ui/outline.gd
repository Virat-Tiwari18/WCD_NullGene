class_name Outline
extends RefCounted
## The smooth silhouette of something that is drawn from triangles and discs on the screen: the dashed ghosts of the parts that are off.
## It is filled into a coarse grid, the boundary of the grid is followed, and the staircase is smoothed and spaced evenly.
## Only the outer boundaries are kept (a part has no holes worth drawing). Pure geometry: no nodes, no camera.

const CELL := 4.0
const STEP := 4.0                  # the spacing of the points that come out, in pixels
const MAX_TURN := 50.0             # no two neighbouring segments of the result turn more than this, in degrees
const MAX_CELLS := 420             # the grid is never bigger than this each way

# Everything is kept as short lines (the edges of triangles, the rim of a disc, the vertices of a fine mesh as points): the silhouette of a
# shape is made of pieces of those lines, so nothing needs to be filled in.
var _lines := PackedVector2Array()       # pairs of points
var _dots := PackedVector2Array()
var grow := 0.0                          # pixels to swell the shape by and back: gaps up to twice this between pieces close (a row of spikes is one shape)


func add_tri(a: Vector2, b: Vector2, c: Vector2) -> void:
	add_line(a, b)
	add_line(b, c)
	add_line(c, a)


func add_line(a: Vector2, b: Vector2) -> void:
	_lines.append(a)
	_lines.append(b)


## The rim of a disc: points close enough to touch.
func add_disc(c: Vector2, r: float) -> void:
	var n := clampi(ceili(TAU * r / (CELL * 1.1)), 8, 80)
	for i in n:
		_dots.append(c + Vector2.from_angle(TAU * i / n) * r)


## One point of a surface that is sampled finely (the vertices of a mesh).
func add_dot(p: Vector2) -> void:
	_dots.append(p)


## A rope from a to b, radius ra to rb: the two long sides.
func add_capsule(a: Vector2, ra: float, b: Vector2, rb: float) -> void:
	var d := b - a
	if d.length() > 0.5:
		var n := d.normalized().orthogonal()
		add_line(a + n * ra, b + n * rb)
		add_line(a - n * ra, b - n * rb)


func is_empty() -> bool:
	return _lines.is_empty() and _dots.is_empty()


## The outer boundaries, each smooth and evenly spaced (closed, no repeated first point).
func polygons() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if is_empty():
		return out
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in _lines:
		lo = lo.min(p)
		hi = hi.max(p)
	for p in _dots:
		lo = lo.min(p)
		hi = hi.max(p)
	if not (lo.is_finite() and hi.is_finite()):
		return out
	var cell := maxf(CELL, maxf(hi.x - lo.x, hi.y - lo.y) / float(MAX_CELLS - 8))
	lo -= Vector2(3.0, 3.0) * cell
	var w := int(ceil((hi.x - lo.x) / cell)) + 4
	var h := int(ceil((hi.y - lo.y) / cell)) + 4
	var g := PackedByteArray()
	g.resize(w * h)
	var inv := 1.0 / cell
	var half := Vector2(0.5, 0.5)
	for i in floori(_lines.size() / 2.0):
		var pa := (_lines[i * 2] - lo) * inv - half
		var d := (_lines[i * 2 + 1] - lo) * inv - half - pa
		var n := maxi(1, ceili(d.length()))
		var step := d / float(n)
		for k in n + 1:
			var x := int(floor(pa.x))
			var y := int(floor(pa.y))
			if x >= 0 and x < w - 1 and y >= 0 and y < h - 1:
				var at := y * w + x
				g[at] = 1
				g[at + 1] = 1
				g[at + w] = 1
				g[at + w + 1] = 1
			pa += step
	for p in _dots:
		var q := (p - lo) * inv - half
		var x := int(floor(q.x))
		var y := int(floor(q.y))
		if x >= 0 and x < w - 1 and y >= 0 and y < h - 1:
			var at := y * w + x
			g[at] = 1
			g[at + 1] = 1
			g[at + w] = 1
			g[at + w + 1] = 1
	var loops: Array[PackedVector2Array] = []
	for loop in _trace(g, w, h):
		var poly := PackedVector2Array()
		for q in loop:
			poly.append(lo + (Vector2(q) + Vector2(0.5, 0.5)) * cell)
		loops.append(poly)
	if grow > 0.0 and loops.size() > 1:
		loops = _closed(loops, grow)
	for poly in loops:
		var sm := smooth(poly)
		if sm.size() >= 4:
			out.append(sm)
	return out


## Pieces that lie closer than twice `d` become one shape: every loop grown by d, joined, and shrunk by d again.
static func _closed(loops: Array[PackedVector2Array], d: float) -> Array[PackedVector2Array]:
	var parts: Array[PackedVector2Array] = []
	for lp in loops:
		var fixed := lp
		if Geometry2D.is_polygon_clockwise(fixed):
			fixed = PackedVector2Array(Array(fixed).duplicate())
			fixed.reverse()
		for q in Geometry2D.offset_polygon(fixed, d, Geometry2D.JOIN_ROUND):
			if Geometry2D.is_polygon_clockwise(q):
				continue
			var merged: PackedVector2Array = q
			var rest: Array[PackedVector2Array] = []
			for pt in parts:
				var m := Geometry2D.merge_polygons(merged, pt)
				var outer: Array[PackedVector2Array] = []
				for r in m:
					if not Geometry2D.is_polygon_clockwise(r):
						outer.append(r)
				if outer.size() == 1:
					merged = outer[0]
				else:
					rest.append(pt)
			rest.append(merged)
			parts = rest
	var out: Array[PackedVector2Array] = []
	for pt in parts:
		for q in Geometry2D.offset_polygon(pt, -d, Geometry2D.JOIN_ROUND):
			if not Geometry2D.is_polygon_clockwise(q) and q.size() >= 4:
				out.append(q)
	return out


## The outer boundary of every connected piece in the grid, as cell centres (x, y) in order. Only the outside is followed (the inside of a
## piece may have gaps and lines in it: no cost, no harm), one walk round each piece; a piece lying inside another's gap is dropped.
func _trace(g: PackedByteArray, w: int, h: int) -> Array[PackedVector2Array]:
	# runs of filled cells, found by the byte search of the array and not cell by cell
	var runs := PackedInt32Array()                    # y, x0, x1 (end, excluded)
	var row_at := PackedInt32Array()
	for y in h:
		row_at.append(runs.size() / 3)
		var base := y * w
		var end := base + w
		var at := base
		while at < end:
			var s := g.find(1, at)
			if s < 0 or s >= end:
				break
			var e := g.find(0, s)
			if e < 0 or e > end:
				e = end
			runs.append(y)
			runs.append(s - base)
			runs.append(e - base)
			at = e
	row_at.append(runs.size() / 3)
	var n := runs.size() / 3
	var parent := PackedInt32Array()
	parent.resize(n)
	for i in n:
		parent[i] = i
	for y in range(1, h):
		var i := row_at[y - 1]
		var i_end := row_at[y]
		var j := row_at[y]
		var j_end := row_at[y + 1]
		while i < i_end and j < j_end:
			if runs[i * 3 + 1] <= runs[j * 3 + 2] and runs[j * 3 + 1] <= runs[i * 3 + 2]:     # they touch (diagonally too)
				var ra := _root(parent, i)
				var rb := _root(parent, j)
				if ra != rb:
					parent[maxi(ra, rb)] = mini(ra, rb)
			if runs[i * 3 + 2] < runs[j * 3 + 2]:
				i += 1
			else:
				j += 1
	var loops: Array[PackedVector2Array] = []
	for i in n:
		if parent[i] != i:
			continue
		var start := Vector2i(runs[i * 3 + 1], runs[i * 3])          # the first run of a piece (top row, leftmost) starts on its outside
		var loop := _walk(g, w, h, start)
		if loop.size() >= 4 and absf(_area(loop)) >= 24.0:
			loops.append(loop)
	var keep: Array[PackedVector2Array] = []
	for i in loops.size():
		var inside := false
		for j in loops.size():
			if i != j and absf(_area(loops[j])) > absf(_area(loops[i])) and Geometry2D.is_point_in_polygon(loops[i][0], loops[j]):
				inside = true
				break
		if not inside:
			keep.append(loops[i])
	return keep


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


const _DX := [1, 1, 0, -1, -1, -1, 0, 1]
const _DY := [0, 1, 1, 1, 0, -1, -1, -1]


## Moore-neighbour walk round the outside of the piece that has `start` as its top-left cell (cell coordinates, returned as cell centres).
func _walk(g: PackedByteArray, w: int, h: int, start: Vector2i) -> PackedVector2Array:
	var loop := PackedVector2Array()
	var p := start
	var b := 4                                 # the cell to the west is empty: that is where we came from
	var first := Vector2i(-1, -1)
	var guard := 0
	while guard < 20000:
		guard += 1
		loop.append(Vector2(p.x, p.y))
		var found := -1
		for k in range(1, 9):
			var d := (b + k) % 8
			var qx: int = p.x + _DX[d]
			var qy: int = p.y + _DY[d]
			if qx >= 0 and qx < w and qy >= 0 and qy < h and g[qy * w + qx] == 1:
				found = d
				break
		if found < 0:
			return PackedVector2Array()        # a single cell
		var q := Vector2i(p.x + _DX[found], p.y + _DY[found])
		if first.x < 0:
			first = q
		elif p == start and q == first:
			loop.remove_at(loop.size() - 1)
			break
		# the cell we looked at just before q is the new place to come from
		var cd := (found + 7) % 8
		var cx: int = p.x + _DX[cd] - q.x
		var cy: int = p.y + _DY[cd] - q.y
		b = 0
		for k in 8:
			if _DX[k] == cx and _DY[k] == cy:
				b = k
				break
		p = q
	return loop


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		a += p[i].x * q.y - q.x * p[i].y
	return a * 0.5


## A rough closed polygon made round: evenly spaced, averaged with its neighbours, corners cut twice, spaced again. Rounded more until no two
## neighbouring segments turn more than MAX_TURN degrees.
static func smooth(poly: PackedVector2Array, step := STEP) -> PackedVector2Array:
	var p := even(poly, step)
	if p.size() < 4:
		return p
	for _k in 14:
		p = _average(p)
	var out := p
	var st := step
	for attempt in 12:
		out = even(chaikin(chaikin(p)), st)
		if max_turn(out) <= MAX_TURN:
			break
		if attempt >= 2:
			st = maxf(st * 0.8, 0.8)               # a small or thin shape needs its points closer than a big one
		p = even(_average(_average(_average(p))), maxf(st, 0.8))
	return out


static func _average(p: PackedVector2Array) -> PackedVector2Array:
	var n := p.size()
	var o := PackedVector2Array()
	o.resize(n)
	for i in n:
		o[i] = p[(i + n - 1) % n] * 0.25 + p[i] * 0.5 + p[(i + 1) % n] * 0.25
	return o


## One pass of cutting the corners at a quarter and three quarters of each edge.
static func chaikin(p: PackedVector2Array) -> PackedVector2Array:
	var n := p.size()
	var o := PackedVector2Array()
	for i in n:
		var a := p[i]
		var b := p[(i + 1) % n]
		o.append(a.lerp(b, 0.25))
		o.append(a.lerp(b, 0.75))
	return o


## The same polygon with points exactly `step` apart along it (the last gap is a little different so that it closes).
static func even(p: PackedVector2Array, step: float) -> PackedVector2Array:
	var n := p.size()
	if n < 3:
		return p
	var total := 0.0
	for i in n:
		total += p[i].distance_to(p[(i + 1) % n])
	var k := maxi(8, roundi(total / step))
	var d := total / k
	var o := PackedVector2Array()
	var at := 0
	var seg := p[0].distance_to(p[1 % n])
	var used := 0.0                     # length along the polygon where the current edge starts
	for j in k:
		var s := d * j
		while used + seg < s and at < n - 1:
			used += seg
			at += 1
			seg = p[at].distance_to(p[(at + 1) % n])
		var t := 0.0 if seg < 0.0001 else clampf((s - used) / seg, 0.0, 1.0)
		o.append(p[at].lerp(p[(at + 1) % n], t))
	return o


## The sharpest change of direction between two neighbouring segments of the closed polygon, in degrees.
static func max_turn(p: PackedVector2Array) -> float:
	var n := p.size()
	var worst := 0.0
	for i in n:
		var a := p[i] - p[(i + n - 1) % n]
		var b := p[(i + 1) % n] - p[i]
		if a.length() < 0.0001 or b.length() < 0.0001:
			continue
		worst = maxf(worst, rad_to_deg(absf(a.angle_to(b))))
	return worst
