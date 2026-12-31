class_name Island
extends RefCounted
## Everything about one island, made from a seed text and four dials. No nodes.
## Data lives on grid vertices, 1 m apart. World x = i - HX, z = j - HZ, y is up.

const NX := 45
const NZ := 33
const HX := 22.0
const HZ := 16.0
const N := NX * NZ

const BOG_Y := 0.30          # height of the bog surface
const GAZE_RANGE := 16.0
const GAZE_SECTOR := 1.35    # half of the sweep, radians

## What guards a fossil. Each one needs a different absence.
enum Guard { LEDGE, GALE, RAMP, POINT, ISLET, LAP }
const GUARD_NAMES := ["ledge", "gale", "ramp", "point", "islet", "lap"]

var seed_text := ""
var wind := 0.0
var water := 0.0
var slope := 0.0
var watcher := false
var windy := false                   # wind blows somewhere here

var h := PackedFloat32Array()        # ground height (bog floor where there is bog)
var land := PackedByteArray()        # 1 = land
var coast := PackedFloat32Array()    # rough distance to the edge, metres
var bog := PackedFloat32Array()      # bog depth, 0..1
var gale := PackedFloat32Array()     # wind strength here before shelter, 0..1
var lee := PackedFloat32Array()      # height you must stay under to be sheltered (metres above ground)
var hide := PackedFloat32Array()     # height you must stay under to be hidden from the stalker; 99 = out of range
var rock := PackedByteArray()        # 1 = boulder stands here
var steep := PackedFloat32Array()    # slope size
var gx := PackedFloat32Array()
var gz := PackedFloat32Array()
var w_wind := PackedFloat32Array()   # biome weights, for colour
var w_bog := PackedFloat32Array()
var w_ash := PackedFloat32Array()

var nest := Vector2.ZERO
var goal := Vector2.ZERO
var wind_dir := Vector2(0, 1)
var stalker := Vector2.ZERO
var stalker_y := 0.0
var stalker_face := 0.0              # centre of the sweep, radians, atan2(z, x)
var boulders: Array[Vector3] = []    # x, z, radius
var food := PackedVector2Array()
var fossils: Array[Vector2] = []
var guards: Array[int] = []
var gust_start := PackedFloat32Array()
var gust_power := PackedFloat32Array()
var _centre: Array
var _radius: Array

# the wild islands of the leader version: one barrier across the land, coast to coast
const BAND_X := 3.5
## half width per family (see Kin) that gets you through: mist, hedge, cliff, rockfall, glaze, stare, lake, canyon, storm, snappers
const BAND_HALF: Array[float] = [3.8, 0.9, 1.6, 1.0, 3.0, 4.2, 2.7, 1.25, 3.2, 3.8]
var barrier := -1                    # the family (0..9) this island asks for, -1 = an island of the herd version
var sites: Array[Vector2] = []       # where a nest can be built: two before the barrier, one behind it
var pits := PackedVector2Array()     # what lies hidden in the mist or under the ground
var wall := PackedVector2Array()     # the bushes of the hedge, the stones of the rockfall
var things: Array[Vector3] = []      # x, z, kind: 0 a stone, 1 a stick
var food_kind := PackedInt32Array()  # per food spot: 0 low berries, 1 high ones, 2 nuts, 3 mussels
var surf := PackedFloat32Array()    # wild islands: the ground per grid point, ready for feet
var sea: Sea = null                  # wild islands: the water round it (see Sea)
var _bend := 0.0


static func stream(p_seed: String, tag: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = (p_seed + ":" + tag).hash()
	return r


static func make(p_seed: String, p_wind: float, p_water: float, p_slope: float, p_watcher: bool, t: Tuning) -> Island:
	var s := Island.new()
	s.seed_text = p_seed
	s.wind = p_wind
	s.water = p_water
	s.slope = p_slope
	s.watcher = p_watcher
	s._layout_and_height()
	s.windy = p_wind > 0.0 or s.guards.has(Guard.GALE)
	s._gradients()
	s._place_boulders()
	s._shelter()
	s._sight()
	s._place_food(t)
	s._plan_gusts(t)
	return s


## An island for the leader version. `p_barrier`: the family that gets a pack through.
static func make_wild(p_seed: String, p_wind: float, p_water: float, p_slope: float, p_barrier: int, t: Tuning) -> Island:
	var s := Island.new()
	s.seed_text = p_seed
	s.wind = p_wind
	s.water = p_water
	s.slope = p_slope
	s.barrier = p_barrier
	s.watcher = p_barrier == 5
	s._layout_and_height()
	s._beach()
	s.windy = p_wind > 0.0 or p_barrier == 8 or s.guards.has(Guard.GALE)
	s._gradients()
	s._place_boulders()
	s._shelter()
	s._sight()
	s._place_wild(t)
	s.surf.resize(N)
	for n in N: s.surf[n] = s.surface(n)
	s.sea = Sea.make(s)
	# mussels come last, so nothing that places things by food changes
	for p in s.sea.mussels:
		s.food.append(p)
		s.food_kind.append(3)
	return s


## Where the middle of the barrier runs at this z.
func band_x(z: float) -> float:
	return BAND_X + 1.3 * sin(z * 0.23 + _bend)


## 0 outside the barrier, 1 in it.
func band(x: float, z: float) -> float:
	if barrier < 0: return 0.0
	var w := BAND_HALF[barrier]
	return 1.0 - smoothstep(w - 0.7, w + 0.5, absf(x - band_x(z)))


## Before (-1), in (0) or behind (1) the barrier.
func side_of(p: Vector2) -> int:
	if barrier < 0: return -1
	var u := p.x - band_x(p.y)
	return 0 if absf(u) < BAND_HALF[barrier] else (-1 if u < 0.0 else 1)


func _layout_and_height() -> void:
	var r := stream(seed_text, "layout")
	var n1 := FastNoiseLite.new()
	n1.seed = (seed_text + ":ground").hash() & 0x7fffffff
	n1.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n1.frequency = 0.075
	n1.fractal_octaves = 2
	var n2 := FastNoiseLite.new()
	n2.seed = (seed_text + ":warp").hash() & 0x7fffffff
	n2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n2.frequency = 0.11
	n2.fractal_octaves = 1

	nest = Vector2(-17.0, r.randf_range(-5.0, 5.0))
	goal = Vector2(17.0, r.randf_range(-5.0, 5.0))
	var side := 1.0 if r.randf() < 0.5 else -1.0
	var ang := side * PI * 0.5 + r.randf_range(-0.5, 0.5)
	wind_dir = Vector2(cos(ang), sin(ang))
	if barrier >= 0:
		_bend = (seed_text + ":bend").hash() % 628 * 0.01
		if barrier == 8: wind_dir = Vector2(-0.88, 0.47 * side)     # the storm throws you back where you came from

	# where each pressure sits. Slots are staggered, so there is ground to go round.
	var kinds: Array[int] = []
	if wind > 0.15: kinds.append(0)
	if water > 0.15: kinds.append(1)
	if watcher: kinds.append(2)
	for i in range(kinds.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var tmp := kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = tmp
	var zs := 1.0 if r.randf() < 0.5 else -1.0
	_centre = [Vector2(99, 99), Vector2(99, 99), Vector2(99, 99)]
	_radius = [Vector2.ONE, Vector2.ONE, Vector2.ONE]
	var centre := _centre
	var radius := _radius
	var slots: Array
	match kinds.size():
		1: slots = [[Vector2(0, 0), Vector2(11.5, 14.0)]]
		2: slots = [[Vector2(-6, 2.5 * zs), Vector2(8.0, 11.5)], [Vector2(6, -2.5 * zs), Vector2(8.0, 11.5)]]
		3: slots = [[Vector2(-8.5, 3.0 * zs), Vector2(6.5, 10.0)], [Vector2(0.0, -3.5 * zs), Vector2(6.5, 10.0)], [Vector2(8.5, 3.0 * zs), Vector2(6.5, 10.0)]]
		_: slots = []
	for i in kinds.size():
		centre[kinds[i]] = slots[i][0] + Vector2(r.randf_range(-1.5, 1.5), r.randf_range(-1.5, 1.5))
		radius[kinds[i]] = slots[i][1]
	var crest_bend := r.randf_range(0.0, TAU)
	var crest_lean := r.randf_range(-0.25, 0.25)
	if watcher:
		var c: Vector2 = centre[2]
		var ss := zs if absf(c.y) < 0.5 else signf(c.y)
		stalker = Vector2(c.x, clampf(c.y + ss * 5.5, -10.5, 10.5))
		stalker_face = atan2(-stalker.y, -stalker.x * 0.35)
		if barrier >= 0:                                            # it stands behind the barrier and looks at it
			stalker = Vector2(BAND_X + 6.4, clampf(c.y * 0.3, -3.0, 3.0))
			stalker_face = PI

	for a in [h, coast, bog, gale, lee, hide, steep, gx, gz, w_wind, w_bog, w_ash]:
		a.resize(N)
	land.resize(N)
	rock.resize(N)
	_hide_fossils(n2)

	for j in NZ:
		var z := float(j) - HZ
		for i in NX:
			var x := float(i) - HX
			var n := j * NX + i
			var warp := n2.get_noise_2d(x, z)
			var e := pow(pow(absf(x) / 21.0, 3.2) + pow(absf(z) / 15.0, 3.2), 1.0 / 3.2)
			e += n2.get_noise_2d(x * 1.3 + 300.0, z * 1.3) * 0.07
			coast[n] = (1.0 - e) * 15.0
			land[n] = 1 if e < 1.0 else 0

			var g := n1.get_noise_2d(x, z)
			var y := 0.9 + (0.35 + slope * 1.5) * g

			var ww := _weight(x, z, centre[0], radius[0], warp)
			var wb := _weight(x, z, centre[1], radius[1], warp)
			var wa := _weight(x, z, centre[2], radius[2], warp)

			if ww > 0.0:
				# a long crest across the way, with saddles in it
				var c0: Vector2 = centre[0]
				var u := (x - c0.x) + crest_lean * (z - c0.y) + 1.6 * sin(z * 0.28 + crest_bend)
				var saddle := 0.62 + 0.55 * n1.get_noise_2d(z * 1.7 + 90.0, 40.0)
				y += ww * (0.7 + 2.3 * slope) * exp(-pow(u / 3.4, 2.0)) * clampf(saddle, 0.25, 1.0)
			if wa > 0.0:
				# rings of low dunes round the stalker: places to hide
				var d := Vector2(x, z).distance_to(stalker)
				var ring := 0.5 + 0.5 * cos(TAU * d / 4.6 + 1.4 * warp)
				var gap := clampf(0.75 + 1.1 * n1.get_noise_2d(x * 1.5 + 500.0, z * 1.5), 0.0, 1.0)
				y += wa * (0.75 + 0.9 * slope) * ring * gap * smoothstep(2.0, 4.0, d)

			var depth := 0.0
			if wb > 0.0:
				var m := wb + 0.55 * n1.get_noise_2d(x * 1.6 - 200.0, z * 1.6) - (0.95 - 0.75 * water)
				depth = clampf(m * 2.6, 0.0, 1.0)
				y = lerpf(y, BOG_Y + 0.18, smoothstep(0.0, 0.55, wb))

			# nest and goal are flat, dry and calm
			var calm := minf(smoothstep(2.6, 5.0, Vector2(x, z).distance_to(nest)), smoothstep(2.6, 5.0, Vector2(x, z).distance_to(goal)))
			y = lerpf(0.8, y, calm)
			depth *= calm
			var blow := wind * calm * (0.22 + 0.78 * ww)
			for k in fossils.size():
				var fd := Vector2(x, z).distance_to(fossils[k])
				if fd > 10.0: continue
				match guards[k]:
					Guard.LEDGE:
						# a table with even, steep sides: only legs get up
						var top := 0.9 + 2.5
						var up := clampf((3.7 - fd) / 2.5, 0.0, 1.0)
						if up > 0.0:
							y = lerpf(minf(y, 1.2), top, up)
							depth = 0.0
							blow *= 0.35
					Guard.RAMP:
						# a cliff nobody climbs, with one gentle ramp on the side away from the nest
						var back := (fossils[k] - nest).normalized()
						var to := Vector2(x, z) - fossils[k]
						var along := to.dot(back)
						var across := absf(to.cross(back))
						var cliff := clampf((2.7 - fd) / 1.0, 0.0, 1.0)
						var ramp := clampf((9.2 - along) / 7.4, 0.0, 1.0) * (1.0 - smoothstep(1.3, 2.3, across)) if along > 0.0 else 0.0
						var up := maxf(cliff, ramp)
						if up > 0.0:
							y = lerpf(minf(y, 1.0), 4.2, up)
							depth = 0.0
							blow *= 0.35
					Guard.GALE:
						# a bald knoll where it never stops blowing: only the heavy stay put
						var bald := 1.0 - smoothstep(3.4, 4.4, fd)
						if bald > 0.0:
							y = lerpf(y, 1.5 - 0.10 * fd, bald)
							depth *= 1.0 - bald
							blow = lerpf(blow, 1.9, bald)
					Guard.POINT:
						y = lerpf(y, 1.3, 1.0 - smoothstep(1.0, 2.6, fd))
						depth *= smoothstep(1.0, 2.6, fd)
						blow = maxf(blow, wind * (1.0 - smoothstep(2.0, 4.0, fd)))
					Guard.ISLET:
						var moat := smoothstep(1.0, 1.5, fd) * (1.0 - smoothstep(4.6, 5.4, fd))
						if fd < 5.4:
							y = lerpf(y, BOG_Y + 0.18, 1.0 - smoothstep(4.6, 5.4, fd))
							depth = maxf(depth * smoothstep(1.0, 1.5, fd), moat)
					Guard.LAP:
						y = lerpf(y, 1.0, 1.0 - smoothstep(1.0, 3.0, fd))
						depth *= smoothstep(1.0, 3.0, fd)
			if barrier >= 0:
				# a ford from the nest to the goal: water never cuts a wild island in two
				var mid := lerpf(nest.y, goal.y, clampf((x - nest.x) / (goal.x - nest.x), 0.0, 1.0))
				depth *= smoothstep(1.0, 2.6, absf(z - mid))
				var b := band(x, z)
				var u := x - band_x(z)
				match barrier:
					Kin.EYES:
						y = lerpf(y, 1.0 + 0.35 * n1.get_noise_2d(x * 2.0, z * 2.0), b)
						depth *= 1.0 - b
						wb = maxf(wb, b * 0.7)
						wa = maxf(wa, b * 0.35)
					Kin.MOUTH, Kin.ARMS:
						var flat := 1.0 - smoothstep(1.6, 3.4, absf(u))
						y = lerpf(y, 0.95, flat)
						depth *= 1.0 - flat
					Kin.LEGS:
						# a wall: steep where you come from, easy behind
						var up := smoothstep(-1.2, 0.3, u) * (1.0 - smoothstep(0.9, 6.0, u))
						y = maxf(y, lerpf(y, 3.9, up))
						depth *= 1.0 - minf(1.0, up * 3.0)
					Kin.TAIL:
						# a glazed back of clay: you slide off it the way you came
						var up := smoothstep(-3.2, 0.9, u) * (1.0 - smoothstep(1.2, 3.6, u))
						y = lerpf(y, 0.9 + 2.0 * up, b)
						depth *= 1.0 - b
						wa = maxf(wa, b * 0.5)
						ww = maxf(ww, b * 0.6)
					Kin.SHELL:
						y = lerpf(y, 0.95, b * 0.8)
						depth *= 1.0 - b
						wa = maxf(wa, b)
					Kin.FINS:
						# the lake has low shores: whoever swam over can walk out anywhere, no hill ends in it
						y = lerpf(y, minf(y, 0.75), 1.0 - smoothstep(BAND_HALF[Kin.FINS] + 0.6, BAND_HALF[Kin.FINS] + 5.0, absf(u)))
						depth = maxf(depth * (1.0 - b), b)
						ww *= 1.0 - b
						wb = maxf(wb, b)
					Kin.WINGS:
						# a crack through the whole island
						var near := 1.0 - smoothstep(2.2, 4.0, absf(u))
						depth *= 1.0 - near
						y = lerpf(y, 1.35, near)
						if absf(u) < 1.35: y = -1.3
					Kin.SPIKES:
						y = lerpf(y, 1.5 + 0.3 * n1.get_noise_2d(x * 2.0, z * 2.0), b)
						depth *= 1.0 - b
						blow = lerpf(blow, 1.9, b)
						ww = maxf(ww, b)
					Kin.FEELERS:
						y = lerpf(y, 1.05 + 0.25 * n1.get_noise_2d(x * 2.0, z * 2.0), b)
						depth *= 1.0 - b
						wa = maxf(wa, b * 0.8)
			if depth > 0.02:
				y = BOG_Y - 0.15 - depth * 0.9
			h[n] = y
			bog[n] = depth
			w_wind[n] = ww
			w_bog[n] = wb
			w_ash[n] = wa
			gale[n] = blow


## The land runs down to the water: wide sand here, a low bank there. The ends of the barrier stay high, a reef lies before them.
func _beach() -> void:
	var nz := FastNoiseLite.new()
	nz.seed = seed_text.hash() & 0x7fffffff
	nz.frequency = 0.09
	for n in N:
		if coast[n] > 3.5 or bog[n] > 0.02: continue
		var p := Vector2(n % NX - HX, floori(float(n) / NX) - HZ)
		var bank := smoothstep(0.05, 0.35, nz.get_noise_2d(p.x, p.y))
		var low := minf(lerpf(0.17, 0.40, bank), h[n])
		var keep := 1.0 - smoothstep(2.0, 3.4, minf(p.distance_to(nest), p.distance_to(goal)))
		if barrier >= 0: keep = maxf(keep, 1.0 - smoothstep(BAND_HALF[barrier] + 0.4, BAND_HALF[barrier] + 2.4, absf(p.x - band_x(p.y))))
		h[n] = lerpf(lerpf(low, h[n], smoothstep(0.0, lerpf(3.4, 1.4, bank), coast[n])), h[n], keep)


## Two fossils off the way home. The first needs the very part this island punishes,
## the second needs one more thing to be missing.
func _hide_fossils(warp_noise: FastNoiseLite) -> void:
	var r := stream(seed_text, "fossils")
	var kinds: Array[int] = []
	if wind > 0.15: kinds.append(0)
	if water > 0.15: kinds.append(1)
	if watcher: kinds.append(2)
	if kinds.is_empty(): kinds.append(0)
	var a: int = kinds[r.randi_range(0, kinds.size() - 1)]
	var b: int = kinds[r.randi_range(0, kinds.size() - 1)]
	if kinds.size() > 1 and b == a: b = kinds[(kinds.find(a) + 1) % kinds.size()]
	var pick: Array[int] = [[Guard.LEDGE, Guard.GALE, Guard.RAMP][a], [Guard.POINT, Guard.ISLET, Guard.LAP][b]]
	var line := (goal - nest).normalized()
	for g in pick:
		var best := Vector2.ZERO
		var score := -1e9
		for k in 220:
			var p := Vector2(r.randf_range(-13, 14), r.randf_range(-11, 11))
			var e := pow(pow(absf(p.x) / 21.0, 3.2) + pow(absf(p.y) / 15.0, 3.2), 1.0 / 3.2)
			if e > (0.86 if g == Guard.POINT else 0.76): continue
			var off := absf((p - nest).cross(line))
			if off < 5.5 or p.distance_to(nest) < 8.0 or p.distance_to(goal) < 7.0: continue
			if not fossils.is_empty() and fossils[0].distance_to(p) < 11.0: continue
			var w := [0.0, 0.0, 0.0]
			for q in 3:
				w[q] = _weight(p.x, p.y, _centre[q], _radius[q], warp_noise.get_noise_2d(p.x, p.y))
			var s := 0.0
			match g:
				Guard.LEDGE, Guard.GALE: s = -4.0 * (w[0] + w[1] + w[2])
				Guard.RAMP: s = -4.0 * (w[0] + w[1]) + (0.35 * minf(p.distance_to(stalker), 20.0) if watcher else 0.0)
				Guard.POINT: s = 6.0 * w[0] + 4.0 * e
				Guard.ISLET: s = 4.0 * w[1] - 4.0 * w[2]
				Guard.LAP: s = -absf(p.distance_to(stalker) - 5.5)
			if watcher and p.distance_to(stalker) < 4.5: continue
			if barrier >= 0 and absf(p.x - BAND_X) < 7.5: continue
			if g == Guard.RAMP:
				var foot := p + (p - nest).normalized() * 9.0
				var fe := pow(pow(absf(foot.x) / 21.0, 3.2) + pow(absf(foot.y) / 15.0, 3.2), 1.0 / 3.2)
				if fe > 0.86 or foot.distance_to(goal) < 5.0: continue
				if watcher and foot.distance_to(stalker) < 4.0: continue
			s += r.randf() * 0.8
			if s > score:
				score = s
				best = p
		if score > -1e8:
			fossils.append(best)
			guards.append(g)


static func _weight(x: float, z: float, c: Vector2, rad: Vector2, warp: float) -> float:
	var d := Vector2((x - c.x) / rad.x, (z - c.y) / rad.y).length() + warp * 0.30
	return 1.0 - smoothstep(0.62, 1.08, d)


## What you stand on: the bog surface counts as ground.
func surface(n: int) -> float:
	return BOG_Y if bog[n] > 0.02 else h[n]


func _gradients() -> void:
	for j in NZ:
		for i in NX:
			var n := j * NX + i
			var ia := maxi(i - 1, 0)
			var ib := mini(i + 1, NX - 1)
			var ja := maxi(j - 1, 0)
			var jb := mini(j + 1, NZ - 1)
			gx[n] = (surface(j * NX + ib) - surface(j * NX + ia)) / float(ib - ia)
			gz[n] = (surface(jb * NX + i) - surface(ja * NX + i)) / float(jb - ja)
			steep[n] = sqrt(gx[n] * gx[n] + gz[n] * gz[n])


func _place_boulders() -> void:
	var r := stream(seed_text, "rocks")
	var want := 7 + int(slope * 5.0)
	for k in 90:
		if boulders.size() >= want: break
		var p := Vector2(r.randf_range(-19, 19), r.randf_range(-13, 13))
		var rad := r.randf_range(0.55, 1.0)
		var n := node_at(p.x, p.y)
		if coast[n] < 2.0 or bog[n] > 0.0: continue
		if p.distance_to(nest) < 4.5 or p.distance_to(goal) < 4.5: continue
		if watcher and p.distance_to(stalker) < 3.0: continue
		if barrier >= 0 and band(p.x, p.y) > 0.0: continue
		var ok := true
		for q in fossils:
			if q.distance_to(p) < 5.5: ok = false
		for b in boulders:
			if Vector2(b.x, b.y).distance_to(p) < 3.2: ok = false
		if not ok: continue
		boulders.append(Vector3(p.x, p.y, rad))
		for j in NZ:
			for i in NX:
				if Vector2(i - HX, j - HZ).distance_to(p) < rad + 0.25:
					rock[j * NX + i] = 1


func _tall_ground(n: int) -> float:
	return surface(n) + (1.5 if rock[n] else 0.0)


## Lee: walk upwind and find how high the ground (or a boulder) shields you.
func _shelter() -> void:
	for j in NZ:
		for i in NX:
			var n := j * NX + i
			var best := 0.0
			var y0 := surface(n)
			for k in range(1, 6):
				var ii := roundi(i - wind_dir.x * k)
				var jj := roundi(j - wind_dir.y * k)
				if ii < 0 or jj < 0 or ii >= NX or jj >= NZ: break
				best = maxf(best, _tall_ground(jj * NX + ii) - y0 - 0.16 * k)
			lee[n] = best


## Hide: how tall you may be here before the stalker's line of sight reaches you.
func _sight() -> void:
	hide.fill(99.0)
	if not watcher: return
	stalker_y = surface(node_at(stalker.x, stalker.y)) + 3.1
	for j in NZ:
		for i in NX:
			var n := j * NX + i
			if land[n] == 0: continue
			var dx := (i - HX) - stalker.x
			var dz := (j - HZ) - stalker.y
			var d := sqrt(dx * dx + dz * dz)
			if d > GAZE_RANGE or d < 0.5: continue
			var off := absf(wrapf(atan2(dz, dx) - stalker_face, -PI, PI))
			if off > GAZE_SECTOR: continue
			var y0 := surface(n)
			var need := 0.0
			var steps := int(d)
			for k in range(1, steps):
				var f := float(k) / d
				var m := node_at(stalker.x + dx * f, stalker.y + dz * f)
				if m == n: continue
				var th := (_tall_ground(m) - stalker_y) / f + stalker_y - y0
				if th > need: need = th
			hide[n] = need


func _place_food(t: Tuning) -> void:
	var r := stream(seed_text, "food")
	for k in 400:
		if food.size() >= t.food_spots: break
		var p := Vector2(r.randf_range(-15, 15), r.randf_range(-12.5, 12.5))
		var n := node_at(p.x, p.y)
		if coast[n] < 1.6 or bog[n] > 0.0 or rock[n]: continue
		if p.distance_to(nest) < 5.0 or p.distance_to(goal) < 3.5: continue
		if watcher and p.distance_to(stalker) < 2.5: continue
		var ok := true
		for q in fossils:
			if q.distance_to(p) < 3.0: ok = false
		for q in food:
			if q.distance_to(p) < 4.2: ok = false
		if ok: food.append(p)


## Food, places for a nest, and what lies hidden, for the leader version.
func _place_wild(t: Tuning) -> void:
	var r := stream(seed_text, "wild")
	for want: Vector3 in [Vector3(-7.5, 0, -1), Vector3(-3.0, 0, 1), Vector3(10.0, 0, 0)]:
		var sgn := 1.0 if (seed_text + ":sites").hash() % 2 == 0 else -1.0
		var best := Vector2.INF
		var score := -1e9
		for k in 160:
			var p := Vector2(want.x + r.randf_range(-2.2, 2.2), r.randf_range(-9.5, 9.5))
			var n := node_at(p.x, p.y)
			if coast[n] < 2.4 or bog[n] > 0.0 or rock[n] == 1 or steep[n] > 0.45 or band(p.x, p.y) > 0.0: continue
			if p.distance_to(nest) < 7.0 or p.distance_to(goal) < 5.0: continue
			if watcher and p.distance_to(stalker) < 4.0: continue
			var sc := -steep[n] * 4.0 + (p.y * want.z * sgn * 0.25 if want.z != 0.0 else 0.0) + r.randf()
			for q in sites:
				if q.distance_to(p) < 6.0: sc -= 5.0
			for q in fossils:
				if q.distance_to(p) < 3.0: sc -= 5.0
			if sc > score:
				score = sc
				best = p
		if best.is_finite(): sites.append(best)
	for k in 900:
		if food.size() >= 18: break
		var far_side := food.size() % 4 == 3
		var p := Vector2(r.randf_range(7.0, 19.0) if far_side else r.randf_range(-20.0, 0.5), r.randf_range(-13.5, 13.5))
		var n := node_at(p.x, p.y)
		if coast[n] < 1.4 or bog[n] > 0.0 or rock[n] or steep[n] > 0.8 or band(p.x, p.y) > 0.0: continue
		if p.distance_to(nest) < 3.4 or p.distance_to(goal) < 3.5: continue
		if watcher and p.distance_to(stalker) < 2.5: continue
		var ok := true
		for q in fossils + sites:
			if q.distance_to(p) < 1.8: ok = false
		for q in food:
			if q.distance_to(p) < 3.0: ok = false
		if ok: food.append(p)
	for i in food.size(): food_kind.append([0, 0, 1, 0, 2, 0, 0, 1][i % 8])
	for k in 400:
		if things.size() >= 9: break
		var p := Vector2(r.randf_range(-19.0, 1.0), r.randf_range(-12.5, 12.5))
		var n := node_at(p.x, p.y)
		if coast[n] < 1.6 or bog[n] > 0.0 or rock[n] or steep[n] > 0.7 or band(p.x, p.y) > 0.0 or p.distance_to(nest) < 2.6: continue
		things.append(Vector3(p.x, p.y, things.size() % 2))
	if barrier == Kin.MOUTH or barrier == Kin.ARMS:
		var z := -16.0
		while z < 16.2:
			var p := Vector2(band_x(z), z)
			if coast[node_at(p.x, p.y)] > -0.6: wall.append(p)
			z += 0.8
	if barrier == Kin.EYES or barrier == Kin.FEELERS:
		for k in 2600:
			var z := r.randf_range(-15.0, 15.0)
			var p := Vector2(band_x(z) + r.randf_range(-3.0, 3.0), z)
			if coast[node_at(p.x, p.y)] < 0.6: continue
			var ok := true
			for q in pits:
				if q.distance_to(p) < 1.45: ok = false
			if ok: pits.append(p)


func _plan_gusts(t: Tuning) -> void:
	var r := stream(seed_text, "wind")
	var at := 3.5
	while at < Tuning.MAX_TICKS * Tuning.DT + 10.0:
		gust_start.append(at)
		gust_power.append(r.randf_range(0.88, 1.0))
		at += t.gust_gap + r.randf_range(-0.8, 0.8)


func node_at(x: float, z: float) -> int:
	return clampi(roundi(z + HZ), 0, NZ - 1) * NX + clampi(roundi(x + HX), 0, NX - 1)


## A pointed place, moved to the nearest ground a creature can stand on.
func standable(p: Vector2) -> Vector2:
	var n := node_at(p.x, p.y)
	if land[n] == 1 and rock[n] == 0: return p
	var best := 1e9
	var out := nest
	for j in NZ:
		for i in NX:
			var m := j * NX + i
			if land[m] == 0 or rock[m] == 1: continue
			var q := Vector2(i - HX, j - HZ)
			var d := q.distance_squared_to(p)
			if d < best:
				best = d
				out = q
	return out


## Smooth ground height for feet and meshes.
func height_at(x: float, z: float) -> float:
	var fx := clampf(x + HX, 0.0, NX - 1.001)
	var fz := clampf(z + HZ, 0.0, NZ - 1.001)
	var i := int(fx)
	var j := int(fz)
	fx -= i
	fz -= j
	var n := j * NX + i
	return lerpf(lerpf(surface(n), surface(n + 1), fx), lerpf(surface(n + NX), surface(n + NX + 1), fx), fz)
