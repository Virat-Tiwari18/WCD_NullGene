class_name Flow
extends RefCounted
## Cheapest way home from every grid point, as this species understands the island.
## Dial's bucket queue: integer costs, one pass, no heap.

const Q := 8.0 # cost units per metre

var dist := PackedInt32Array()
var fx := PackedFloat32Array()
var fz := PackedFloat32Array()


static func make(isl: Island, sp: Species, t: Tuning, target: Vector2) -> Flow:
	var f := Flow.new()
	f._solve(isl, f._costs(isl, sp, t), target)
	return f


## Cost of a metre at each node. A species only pays for what it can sense.
func _costs(isl: Island, sp: Species, t: Tuning) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(Island.N)
	var sees := sp.mask & Species.EYES != 0
	var senses := sp.mask & Species.ANTENNAE != 0
	var gaze_cost := t.know_gaze_eyes if sees else t.know_gaze
	var has_wind := isl.windy
	for n in Island.N:
		if isl.land[n] == 0 or isl.rock[n] == 1:
			out[n] = -1
			continue
		var c := 1.0
		if isl.coast[n] < 1.4: c += (1.4 - isl.coast[n]) * 3.0
		if sees:
			c += 60.0 if isl.steep[n] >= sp.climb else 1.0 / maxf(1.0 - isl.steep[n] / sp.climb, 0.12) - 1.0
			if isl.bog[n] > 0.02:
				c += 1.0 / sp.bog_speed - 1.0
				c += t.know_bog_risk * isl.bog[n] * sp.sink_rate / (sp.speed * sp.bog_speed)
		if senses:
			if has_wind:
				var ex := isl.gale[n] * (1.0 - clampf((isl.lee[n] - sp.tall * 0.6) / 0.5, 0.0, 1.0))
				c += 1.0 * ex + t.know_wind * maxf(0.0, t.wind_k * ex * sp.sail * sp.duck - sp.hold)
			if isl.watcher and isl.hide[n] < sp.tall:
				c += gaze_cost
		out[n] = clampi(int(c * Q), 1, 640)
	return out


func _solve(isl: Island, cost: PackedInt32Array, target: Vector2) -> void:
	const NX := Island.NX
	const NZ := Island.NZ
	const BIG := 1 << 29
	const RING := 2000
	dist.resize(Island.N)
	dist.fill(BIG)
	var g := isl.node_at(target.x, target.y)
	dist[g] = 0
	var buckets: Array[PackedInt32Array] = []
	buckets.resize(RING)
	buckets[0].append(g)
	var open := 1
	var d := 0
	while open > 0:
		var b := d % RING
		var k := 0
		while k < buckets[b].size():
			var n := buckets[b][k]
			k += 1
			open -= 1
			if dist[n] != d: continue
			var i := n % NX
			var j := n / NX
			var cn := cost[n]
			for dj in range(-1, 2):
				var jj := j + dj
				if jj < 0 or jj >= NZ: continue
				for di in range(-1, 2):
					var ii := i + di
					if ii < 0 or ii >= NX: continue
					var m := jj * NX + ii
					var cm := cost[m]
					if cm < 0 or m == n: continue
					var step := (cn + cm) >> 1
					if di != 0 and dj != 0: step = (step * 181) >> 7
					if step < 1: step = 1
					var nd := d + step
					if nd < dist[m]:
						dist[m] = nd
						buckets[nd % RING].append(m)
						open += 1
		if k > 0: buckets[b].clear()
		d += 1

	fx.resize(Island.N)
	fz.resize(Island.N)
	for j in NZ:
		for i in NX:
			var n := j * NX + i
			var dn := dist[n]
			var sx := 0.0
			var sz := 0.0
			if dn < BIG:
				for dj in range(-1, 2):
					for di in range(-1, 2):
						if di == 0 and dj == 0: continue
						var ii := i + di
						var jj := j + dj
						if ii < 0 or jj < 0 or ii >= NX or jj >= NZ: continue
						var dm := dist[jj * NX + ii]
						if dm >= dn: continue
						var w := float(dn - dm) / (1.0 if di == 0 or dj == 0 else 1.41421)
						w = w * w * w
						sx += di * w
						sz += dj * w
			var len := sqrt(sx * sx + sz * sz)
			if len > 0.0:
				fx[n] = sx / len
				fz[n] = sz / len
