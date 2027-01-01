class_name WildSim
extends RefCounted
## The rules of one island with you on it. No nodes. tick() once every DT with what the player wants; the view reads the beasts and drains `events`.
## Food first, then love: berries fill bellies, full bellies give hearts, hearts pay for nests and for the next generation.

const DT := 1.0 / 60.0
const S := 0.32                      # metres per unit of a body
const TRAIL := 0.22
const HUNTER_NERVE := 0.18           # below this share of its health a hunter always runs; hurt, it may run sooner
const HEART_RATE := 0.0082           # hearts a second for every fed animal, up to six

enum Role { PACK, HUNTER, GRAZER }
enum Do { GO, EAT, STAY, POUNCE, TUMBLE, HELD, DEAD, OLD, ROLL, DIG }
enum Mind { ROAM, STALK, RUSH, FEED, FLEE, REST, GUARD }
enum Ev { BITE, DIED, ATE, HEART, JUMP, LAND, POUNCE, CALL, ROAR, HEAT, LASH, CHARGE, DOME, DASH, LURE, WARN, GUST, BIRD, TOOK, MISSING, FAILED, NEST, EGGS, BORN, GREW,
	LEADER, CHEW, GAP, FIND, WIN, OVER, SPLASH, SNAP, FELL, TIRED, BRED, NIGHT, GONE, GRAB, DROP, THROW, HIT, BLOCKED, OLD, MEAT, BURN, GASP, ECHO, BLOW, STINK, SHOCK, POISON,
	WADE, SWIM, ASHORE, FISH, EATEN, GROWL, RAIN, DEEP, SKIM, ROLL, DIG, DUG, PLUCK, EEL, FOOL, TEETER }

class Beast:
	var id := 0
	var role := 0
	var kin: Kin
	var gen := 1
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var yaw := 0.0
	var air := 0.0
	var vy := 0.0
	var up := false                   # off the ground
	var glide := false
	var do := 0
	var t := 0.0                      # time in this state
	var mind := 0
	var mind_t := 0.0
	var goal := Vector2.ZERO
	var prey := -1                    # id it is after
	var hp := 1.0
	var food := 0.7
	var breath := 1.0
	var winded := false
	var age := 1.0                    # below 1: a youngling
	var grown := true
	var sink := 0.0
	var fear := 0.0
	var hurt := 0.0                   # shown, fades
	var burn := 0.0
	var spot := -1                    # the bush it eats from
	var hold := -1                    # index in things
	var stone := -1                   # index in the wall it is dragging
	var trail := 0                    # how far along the leader's way it is
	var rank := 0
	var seed := 0.0
	var crouch := 0.0
	var hidden := 0.0
	var poison := 0.0                 # seconds it still works
	var tag := 0.0                    # seconds the echo or the heat still shows it
	var dash := 0.0
	var home := Vector2.ZERO
	var cool := 0.0
	var hit := false                  # this pounce has landed already
	var aim := Vector2.ZERO
	var size := 1.0
	var why := ""
	var full := 1.0                    # the most health it has
	var want := Vector2.ZERO           # where it wants to go, decided now and then, steered every tick
	var out := -9.0                    # metres beyond the shore, below 0 on land
	var wade := 0.0                    # 0 dry .. 1 as deep as it can stand
	var swims := false                 # in the sea, too deep to stand
	var sea_t := 0.0                   # seconds of swimming, runs back twice as fast
	var teeter := 0.0                  # seconds spent on the rim of a hole, given back slowly
	var rim := 0.0                     # above 0 while it sways on one: for the picture
	var landed := Vector2.ZERO         # the last dry place it stood on
	var leash := false                 # a hunter that only clears its home
	var brisk := false                 # it wants to swim fast
	var den := -1                      # the home a hunter has settled, an index in homes
	var came := -1                     # the side of the barrier it is allowed on: 1 once it has got through
	var moved := Vector2.ZERO          # how fast it really gets on, softly: walls and shoves included. The feet walk to this
	var was := Vector2.ZERO            # where it stood when this tick began
	var rests := false                 # a follower that has found its place while the leader stands
	var big := 1.0                     # how large it is when grown: one of two strong ones, or one of many small ones
	var quick := 1.0                   # how fast it grows up
	var snatched := -1                 # the bush it has just taken from while gliding
	var rest := 0.0                    # seconds until it can roll again
	var kept := -9.0                   # the time of the island when a barrier last threw it back
	var thorn := 0.0                   # seconds until another spike can be thrown
	var call_rest := 0.0              # the time of the island when it can call falsely again
	var fooled := 0                    # times a false call has taken this hunter in
	var decoy := Vector2.ZERO          # where it thinks the call came from
	var decoy_t := 0.0
	var balk := 0.0                    # how long it has not got on; below 0 it is trying round the side
	func alive() -> bool: return do != Do.DEAD
	func young() -> bool: return age < 1.0

## What the player wants this tick.
class Wish:
	var move := Vector2.ZERO          # in the world, length 0..1
	var run := false
	var act := false                  # pressed now: bite, pounce, eat, throw
	var act_held := false
	var jump := false                 # pressed now
	var jump_held := false
	var special := false
	var grab := false
	var call := false
	var crouch := false

var isl: Island
var t := Tuning.new()
var plan: Dictionary
var time := 0.0
var beasts: Array[Beast] = []
var leader: Beast
var kins: Array[Kin] = []            # yours, newest last
var hunter: Kin
var grazer: Kin
var hearts := 0.0
var events: Array = []
var over := ""                       # "", "won", "gone"
var gentle := false
var paid := 0.0                        # hearts the last start-again cost, 0 when it was free
var hour := -1.0                     # the practice island: it is always this second of the day, and it never rains. Below 0 time passes

var food_left := PackedInt32Array()
var food_grow := PackedFloat32Array()
var things: Array[Dictionary] = []   # {p, z, v, vz, kind, by}
var meats: Array[Dictionary] = []    # {p, left, t}
var wall_hp := PackedFloat32Array()  # hedge or stones, 0 = a gap
var wall_at := PackedVector2Array()  # where each stone is now
var nests: Array[Dictionary] = []    # {p, site, kind}
## What a place for a nest is good for. Berries: more hearts for as long as it stands. Shelter: no hunter and no bird takes anybody there.
## Warm: the young grow up in half the time, but hunters smell it. The first nest is none of them.
enum Site { HOME = -1, BERRIES, SHELTER, WARM }
const SHELTER_R := 3.6
var site_kind := PackedInt32Array()
## Two ways to lay: [eggs, size, health, how fast they grow up]
const STRONG: Array = [2, 1.16, 1.9, 2.0]     # they also bite harder, and one heart is left over
const MANY: Array = [5, 0.86, 0.65, 0.85]
var eggs: Array[Dictionary] = []     # {p, t, kin}
var finds: Array[Dictionary] = []    # {p, taken, kind}
var trail := PackedVector2Array()
var trail_jump := PackedByteArray()
var _trail_cut := 0

var dark := 0.0                      # 0 day .. 1 night
var gust := 0.0                      # 0..1
var beat := {"kind": "", "t": 0.0, "warn": 0.0}
var _next_beat := 30.0
var bird := {"state": 0, "p": Vector2.ZERO, "t": 0.0, "id": -1, "dir": 0.0, "stay_away": 0.0}
const FISH_BITE := 0.9               # seconds from "it comes up" to "it has shut"
const FISH_JAW := 1.5                # metres round the point
## 0 away, 1 a shadow under water, 2 circles with its fin out, 3 comes up at p, 4 goes down again. near 0..1: how close it is to striking
var fish := {"state": 0, "p": Vector2.ZERO, "dir": 0.0, "t": 0.0, "id": -1, "near": 0.0, "full": 0.0}
var homes: Array[Dictionary] = []    # {p, r, id: the owner or -1, warn: seconds left to go, calm, kin}: the ground a hunter keeps for itself
var rain := 0.0                      # 0..1, falling now
var wet := 0.0                       # 0..1, how wet the clay is; dries slowly
var by_sea := false                  # the leader passed the barrier through the water
const HOME_R := 3.8
const FISH_WAIT: Array[float] = [12.0, 11.0, 10.0, 9.0, 8.0]   # seconds of swimming until it is sure, by island; gentle +3
const DUSK: Array[float] = [118.0, 126.0, 118.0, 108.0, 104.0]  # when dusk begins in the 190 s day, by season
const GROWTH: Array[float] = [1.25, 1.0, 1.0, 0.95, 0.8]        # how fast bushes grow, by season
const DRY: Array[float] = [1.0, 2.2, 1.5, 0.6, 1.4]             # how long it stays dry, by season
var _fish_since := 0.0               # seconds since the fish showed itself
var _fish_round := 0.0               # where on its circle it is
var _deep_t := 0.0                   # the leader has pushed outwards this long
var _deep_quiet := 0.0
var _flow := Vector2.ZERO              # how the leader gets on, softly
var _heading := 0.0                    # and which way
var _flow_of := -1
var _home_food := PackedInt32Array() # per food spot: the home it lies in, or -1
var _sea_cols: Array[PackedInt32Array] = []    # sea rocks that stand in the way, by x column
var _rain_r := RandomNumberGenerator.new()     # its own stream, so the weather disturbs nothing else
var _rain_t := 0.0                   # seconds until the rain begins or ends
var _raining := false
var gaze := 0.0
var gaze_on := -1
var _gaze_t := 0.0
var heat := 0.0                      # seconds of heat sight left
var lure := 0.0
var echo := 0.0                      # seconds the echo still shows what hides
var clouds: Array[Dictionary] = []   # {p, t}: stink
var _act_t := 0.0                    # seconds the last click still counts
var known := {}                      # pits somebody fell into
var fails := 0
var missing := -1                    # the family you have found out you need
var crossed := false
var marks := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])   # what you did most: the rivals answer it
var meat_eaten := 0.0
var plants_eaten := 0.0
var free_hatch := 2                  # nobody starts over the first two times
var goal_wait := 0.0              # how long the leader has been waiting at the far nest
var win_t := 0.0
var _wait_old := 0.0
var home_nest := 0
var _r := RandomNumberGenerator.new()
var _ids := 0
var _grazer_food := 0.0
var _hunter_food := 0.0
var _spawn_g := 0.0
var larders: Array[Dictionary] = []  # {p, used}: what only a nose and arms together find
var spikes: Array[Dictionary] = []   # thrown spikes in the air: {p, z, v, vz, by}
var _listen := 0.0                   # seconds the leader has crouched without moving
var _meat_ids := 0
var tasted := -1                     # the bush the leader ate from last, if it has stink glands: nobody else eats there
var _heart_id := 0
var _tick := 0
var _by_id := {}
var _pack: Array[Beast] = []       # who is who this tick, so nobody scans everybody
var _hunters: Array[Beast] = []
var _grazers: Array[Beast] = []
var _rock_cols: Array[PackedInt32Array] = []   # boulders by x column
var _wall_rows: Array[PackedInt32Array] = []   # hedge or stones by z row
var _pit_rows: Array[PackedInt32Array] = []
var _sweep: Array[Beast] = []      # everybody, kept nearly in order along x
var _rare := 0.0                   # seconds a rival has been missing


# --------------------------------------------------------------------- setting up

static func make(island: Island, p_plan: Dictionary, you: Array[Kin], p_hunter: Kin, p_grazer: Kin, count := 4, p_hearts := 2.0) -> WildSim:
	var s := WildSim.new()
	s.isl = island
	s.plan = p_plan
	s.kins = you
	s.hunter = p_hunter
	s.grazer = p_grazer
	s.hearts = p_hearts
	s._r.seed = (str(p_plan.get("seed", "x")) + ":life").hash()
	s.food_left.resize(island.food.size())
	s.food_grow.resize(island.food.size())
	for i in island.food.size(): s.food_left[i] = 3 if island.food_kind[i] == 3 or s._r.randf() < 0.75 else 1
	s._home_food.resize(island.food.size())
	s._home_food.fill(-1)
	s._rain_r.seed = (str(p_plan.get("seed", "x")) + ":rain").hash()
	s._rain_t = maxf(40.0, s._rain_r.randf_range(45.0, 95.0) * DRY[s.season()])
	for q in island.things: s.things.append({"p": Vector2(q.x, q.y), "z": 0.0, "v": Vector2.ZERO, "vz": 0.0, "kind": int(q.z), "by": -1})
	s.wall_at = island.wall.duplicate()
	s.wall_hp.resize(island.wall.size())
	s.wall_hp.fill(1.0)
	s.nests.append({"p": island.nest, "site": -1, "kind": Site.HOME})
	var kinds := [Site.BERRIES, Site.SHELTER, Site.WARM]
	var turn := absi((str(p_plan.get("seed", "x")) + ":kinds").hash())
	for i in island.sites.size(): s.site_kind.append(kinds[(turn % 3 + i * (1 + turn / 3 % 2)) % 3])
	s._stand_stones()
	s._bury()
	for f in island.fossils: s.finds.append({"p": f, "taken": false, "kind": 0})
	s._bucket()
	for k in count:
		var b := s._add(Role.PACK, you[you.size() - 1], island.nest + Vector2.from_angle(k * 2.4) * (0.35 + 0.12 * k))
		b.rank = k
		b.yaw = -PI * 0.5
	s.leader = s.beasts[0]
	s.leader.pos = island.nest + Vector2(0.3, 0)
	s._mark_trail(true)
	for k in int(p_plan.get("grazers", 5)): s._new_grazer()
	for k in int(p_plan.get("hunters", 1)): s._new_hunter()
	s._index()
	s._next_beat = 34.0
	return s


func _add(role: int, kin: Kin, at: Vector2) -> Beast:
	var b := Beast.new()
	_ids += 1
	b.id = _ids
	b.role = role
	b.kin = kin
	b.gen = kin.generation
	b.pos = at
	b.home = at
	b.landed = at
	if isl.barrier >= 0 and isl.side_of(at) == 1: b.came = 1
	b.seed = _r.randf() * 100.0
	b.full = most_hp(b)
	b.hp = b.full
	b.food = 0.55 + 0.2 * _r.randf()
	beasts.append(b)
	_sweep.append(b)
	_by_id[b.id] = b
	return b


static func most_hp(b: Beast) -> float:
	var h := 1.0 if b.role != Role.HUNTER else 2.7
	return h * pow(b.kin.bulk, 0.35)


## The sheltered nest place has a half ring of stones round it, as solid as any other. Its open side looks the way the
## journey goes, so nobody who walks towards the far nest is caught in it, and there is room to pass between two stones.
func _stand_stones() -> void:
	for i in isl.sites.size():
		if site_kind[i] != Site.SHELTER: continue
		var p := isl.sites[i]
		var from := (isl.nest - p).angle()
		for k in 5:
			var rad: float = [0.32, 0.40, 0.46, 0.38, 0.30][k]
			var at := p + Vector2.from_angle(from + (k - 2) * 0.80) * 1.85
			var n := isl.node_at(at.x, at.y)
			if isl.land[n] == 0 or isl.coast[n] < 0.8 or isl.bog[n] > 0.05 or isl.band(at.x, at.y) > 0.0: continue
			var free := true
			for f in isl.food: if f.distance_to(at) < rad + 0.55: free = false
			for f in isl.fossils: if f.distance_to(at) < rad + 0.5: free = false
			for q in isl.boulders: if Vector2(q.x, q.y).distance_to(at) < q.z + 0.2: free = false
			if not free: continue
			isl.boulders.append(Vector3(at.x, at.y, rad))
			for j in Island.NZ:
				for x in Island.NX:
					if Vector2(x - Island.HX, j - Island.HZ).distance_to(at) < rad + 0.1: isl.rock[j * Island.NX + x] = 1


## Five larders under the grass, off the way and out of the barrier. Their places come from a stream of their own.
func _bury() -> void:
	var r := Island.stream(str(plan.get("seed", "x")), "larders")
	for k in 600:
		if larders.size() >= 5: break
		var p := Vector2(r.randf_range(-20.0, 20.0), r.randf_range(-14.0, 14.0))
		if not dry(p) or isl.band(p.x, p.y) > 0.0 or isl.land[isl.node_at(p.x, p.y)] == 0: continue
		if Geometry2D.get_closest_point_to_segment(p, isl.nest, isl.goal).distance_to(p) < 5.0: continue
		if larders.any(func(q: Dictionary) -> bool: return (q.p as Vector2).distance_to(p) < 4.0): continue
		larders.append({"p": p, "used": false})


func _larder_near() -> int:
	if leader == null or not leader.kin.pair(Kin.Pair.DIG) or leader.up or leader.swims: return -1
	for i in larders.size():
		if not larders[i].used and leader.pos.distance_to(larders[i].p) < 0.9: return i
	return -1


## Where the boulders, the hedge and the holes are, in strips, so a body only looks at what is near.
func _bucket() -> void:
	_rock_cols.clear()
	for x in Island.NX: _rock_cols.append(PackedInt32Array())
	for i in isl.boulders.size():
		var q := isl.boulders[i]
		var reach := q.z + 0.6
		for x in range(clampi(int(q.x - reach + Island.HX), 0, Island.NX - 1), clampi(int(q.x + reach + Island.HX), 0, Island.NX - 1) + 1): _rock_cols[x].append(i)
	_pit_rows = _rows(isl.pits)
	_wall_rows = _rows(wall_at)
	_sea_cols.clear()
	for x in Island.NX: _sea_cols.append(PackedInt32Array())
	if isl.sea:
		for i in isl.sea.rocks.size():
			var q := isl.sea.rocks[i]
			if not Sea.in_the_way(q): continue
			var reach := q.z + 0.6
			for x in range(clampi(int(q.x - reach + Island.HX), 0, Island.NX - 1), clampi(int(q.x + reach + Island.HX), 0, Island.NX - 1) + 1): _sea_cols[x].append(i)


static func _rows(at: PackedVector2Array) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	for z in Island.NZ: out.append(PackedInt32Array())
	for i in at.size():
		for z in range(clampi(int(at[i].y + Island.HZ) - 1, 0, Island.NZ - 1), clampi(int(at[i].y + Island.HZ) + 2, 0, Island.NZ)): out[z].append(i)
	return out


## Sort the living by what they are.
func _index() -> void:
	_pack.clear()
	_hunters.clear()
	_grazers.clear()
	for b in beasts:
		if b.do == Do.DEAD: continue
		if b.role == Role.PACK:
			if b.do != Do.OLD: _pack.append(b)
		elif b.role == Role.HUNTER: _hunters.append(b)
		else: _grazers.append(b)


func _new_grazer() -> Beast:
	var bushes := isl.food.size() - (isl.sea.mussels.size() if isl.sea else 0)
	for k in 60:
		var f := isl.food[_r.randi_range(0, bushes - 1)]
		var p := f + Vector2.from_angle(_r.randf() * TAU) * 1.4
		if p.distance_to(leader.pos if leader else isl.nest) < 7.0 or not dry(p) or home_at(p) >= 0: continue
		var b := _add(Role.GRAZER, grazer, p)
		b.age = 1.0
		return b
	return null


func _new_hunter() -> Beast:
	for k in 80:
		var p := Vector2(_r.randf_range(-12.0, 18.0), _r.randf_range(-12.0, 12.0))
		if p.distance_to(leader.pos if leader else isl.nest) < 11.0 or not dry(p) or isl.band(p.x, p.y) > 0.0: continue
		var b := _add(Role.HUNTER, hunter, p)
		b.food = 0.4 + 0.4 * _r.randf()
		_settle(b)
		return b
	return null


## The ground a hunter keeps: an empty home, or a new one. None fits: it roams.
func _settle(b: Beast) -> void:
	var at := -1
	for i in homes.size():
		if int(homes[i].id) < 0:
			at = i
			break
	if at < 0:
		var spot := _home_spot(-1 if homes.size() < 2 else 1)
		if not spot.is_finite(): return
		at = homes.size()
		homes.append({"p": spot, "r": HOME_R, "id": -1, "warn": 0.0, "calm": 0.0, "kin": b.kin})
		for i in isl.food.size():
			if isl.food_kind[i] != 3 and isl.food[i].distance_to(spot) < HOME_R: _home_food[i] = at
	var h := homes[at]
	h.id = b.id
	h.kin = b.kin
	h.warn = 0.0
	b.den = at
	b.home = h.p
	for i in _home_food.size():
		if _home_food[i] == at: food_left[i] = 4
	# never out of nowhere next to you: then it walks there
	if leader == null or (h.p as Vector2).distance_to(leader.pos) > 9.0: b.pos = h.p


## A bush far from everything you need: the near side of the barrier or the far one.
func _home_spot(side: int) -> Vector2:
	var way := PackedVector2Array([isl.nest])
	for q in isl.sites:
		if isl.side_of(q) < 0: way.append(q)
	if isl.barrier >= 0: way.append(Vector2(isl.band_x(0.0) - Island.BAND_HALF[isl.barrier], 0.0))
	var fit: Array[Vector2] = []
	for i in isl.food.size():
		if isl.food_kind[i] == 3: continue
		var p := isl.food[i]
		if isl.side_of(p) != side or p.distance_to(isl.nest) <= 9.5 or p.distance_to(isl.goal) < 6.0: continue
		var n := isl.node_at(p.x, p.y)
		if isl.coast[n] <= 2.2 or not dry(p): continue
		if isl.barrier >= 0 and absf(p.x - isl.band_x(p.y)) - Island.BAND_HALF[isl.barrier] < 4.5: continue
		var ok := true
		for q in isl.sites: if q.distance_to(p) < 5.0: ok = false
		for f in finds: if (f.p as Vector2).distance_to(p) < 5.0: ok = false
		for h in homes: if (h.p as Vector2).distance_to(p) < 9.0: ok = false
		if side < 0:
			for k in way.size() - 1:
				if Geometry2D.get_closest_point_to_segment(p, way[k], way[k + 1]).distance_to(p) < 3.9: ok = false
		if ok: fit.append(p)
	return Vector2.INF if fit.is_empty() else fit[_r.randi_range(0, fit.size() - 1)]


## The index of the home with a living owner that this place lies in, or -1.
func home_at(p: Vector2) -> int:
	for i in homes.size():
		if int(homes[i].id) >= 0 and p.distance_to(homes[i].p) < float(homes[i].r): return i
	return -1


# --------------------------------------------------------------------- asking about the land

func ground(p: Vector2) -> float:
	var surf := isl.surf
	if surf.is_empty(): return isl.height_at(p.x, p.y)
	var fx := clampf(p.x + Island.HX, 0.0, Island.NX - 1.001)
	var fz := clampf(p.y + Island.HZ, 0.0, Island.NZ - 1.001)
	var n := int(fz) * Island.NX + int(fx)
	# the land bends down into the sea, and swimmers do not go to the bed
	if isl.coast[n] < 3.0 and isl.sea:
		var d := isl.sea.beyond(p)
		if d > -Sea.LIP: return maxf(isl.sea.floor_at(p, d), Sea.LEVEL - 0.18)
	fx -= int(fx)
	fz -= int(fz)
	var top := surf[n] + (surf[n + 1] - surf[n]) * fx
	var low := surf[n + Island.NX] + (surf[n + Island.NX + 1] - surf[n + Island.NX]) * fx
	return top + (low - top) * fz


func dry(p: Vector2) -> bool:
	var n := isl.node_at(p.x, p.y)
	return isl.coast[n] > 1.0 and isl.bog[n] < 0.05 and isl.rock[n] == 0 and isl.steep[n] < 0.9


func depth(p: Vector2) -> float:
	var deep := isl.bog[isl.node_at(p.x, p.y)]
	return 0.0 if deep > 0.0 and at_sea(p) else deep


func in_band(p: Vector2) -> bool: return isl.barrier >= 0 and isl.band(p.x, p.y) > 0.5 and not at_sea(p)


func at_sea(p: Vector2) -> bool:
	return isl.sea != null and isl.coast[isl.node_at(p.x, p.y)] < 1.2 and isl.sea.beyond(p) > -0.1


## How many steps of FINS it swims with: none for the young, at least one with hollow bones.
func _fins(b: Beast) -> int:
	if b.young(): return 0
	var f := b.kin.step(Kin.FINS)
	return maxi(f, 1) if Odd.has(b.kin.odd, Odd.HOLLOW) else f


## Whether this kind gets through the water once grown.
func _finned(k: Kin) -> bool:
	return k.step(Kin.FINS) > 0 or Odd.has(k.odd, Odd.HOLLOW)


func _stand(b: Beast) -> float:
	return 0.46 * b.kin.tall * b.size


## How far beyond the shore it can go, metres.
func _limit(b: Beast) -> float:
	if b.up: return Sea.OUT
	if b.role == Role.GRAZER: return -0.7
	if b.role == Role.HUNTER: return 0.9
	if _fins(b) > 0: return Sea.OUT
	# never so far that it gets round the reefs on its toes
	return minf(Sea.reach(_stand(b)), 2.6)


## The place itself, or where the same way out ends for this one.
func _reachable(b: Beast, p: Vector2) -> Vector2:
	if isl.sea == null or isl.coast[isl.node_at(p.x, p.y)] >= 2.0: return p
	var lim := _limit(b) - 0.2
	if _fins(b) > 0 and b.role == Role.PACK and not b.swims and b.breath < 0.9: lim = minf(lim, Sea.reach(_stand(b)) - 0.2)
	return isl.sea.place(p, lim) if isl.sea.beyond(p) > lim else p


func pack(grown := false) -> Array[Beast]:
	var out: Array[Beast] = []
	for b in beasts:
		if b.role == Role.PACK and b.alive() and b.do != Do.OLD and (not grown or not b.young()): out.append(b)
	return out


func get_beast(id: int) -> Beast:
	return _by_id.get(id)


## Whether this body has what the island asks for.
func can_pass(k: Kin) -> bool:
	if isl.barrier < 0 or k.passes(isl.barrier) > 0: return true
	if isl.barrier not in [Kin.MOUTH, Kin.ARMS]: return false
	# whoever chews or drags opens the way for all of them
	for i in wall_hp.size(): if wall_hp[i] <= 0.0 or wall_at[i].distance_to(isl.wall[i]) > 1.0: return true
	var how := leader.kin.passes(isl.barrier) if leader else 0
	return how == 1 or (how == 2 and isl.barrier == Kin.ARMS)


## Whether this place lies in the shelter of a nest.
func sheltered(p: Vector2) -> bool:
	for n in nests: if int(n.kind) == Site.SHELTER and p.distance_to(n.p) < SHELTER_R: return true
	return false


## Whether this kind can wade through deep water: with fins it swims, on long legs it walks.
static func _wades(k: Kin) -> bool: return k.step(Kin.FINS) >= 2 or k.step(Kin.LEGS) >= 2


## Whether this kind keeps its feet on wet clay.
static func _steady(k: Kin) -> bool: return k.step(Kin.TAIL) >= 2 or k.has(Kin.LEGS, true)


## Where the nose points: the nearest berries it can eat; with a real nose a find that lies closer. INF when there is no nose or nothing.
func scent() -> Vector2:
	if leader == null or leader.kin.step(Kin.NOSE) < 1: return Vector2.INF
	var best := Vector2.INF
	var bd := 1e9
	for i in isl.food.size():
		if food_left[i] <= 0 or not can_eat(leader.kin, i): continue
		var dd := isl.food[i].distance_to(leader.pos)
		if dd > 1.2 and dd < bd:
			bd = dd
			best = isl.food[i]
	if leader.kin.step(Kin.NOSE) >= 2:
		for f in finds:
			var dd: float = leader.pos.distance_to(f.p) * 0.6
			if not f.taken and dd < bd:
				bd = dd
				best = f.p
	return best


## With a nose the way back to the newest nest hangs in the air. INF without one, or close by.
func way_home() -> Vector2:
	if leader == null or leader.kin.step(Kin.NOSE) < 2: return Vector2.INF
	var p: Vector2 = nests[home_nest].p
	return p if leader.pos.distance_to(p) > 5.0 else Vector2.INF


## Whether the player may see this animal through hills and mist now, and why: "", "heat", "echo", "smell".
func shown(b: Beast) -> String:
	if b.role == Role.PACK: return ""
	if heat > 0.0: return "heat"
	if echo > 0.0 or b.tag > 0.0: return "echo"
	if leader and leader.kin.has(Kin.NOSE, true) and b.role == Role.GRAZER: return "smell"
	return ""


func near_nest() -> int:
	for i in nests.size():
		if leader.pos.distance_to(nests[i].p) < 1.5: return i
	return -1


## A place where a nest could be built, or -1.
func near_site() -> int:
	for i in isl.sites.size():
		if leader.pos.distance_to(isl.sites[i]) > 1.7: continue
		for n in nests:
			if int(n.site) == i: return -1
		return i
	return -1


func price_nest() -> float: return 3.0
func price_brood() -> float: return 3.0 if gentle else 4.0


## What E would do here, for the hint: "", "nest", "breed", "find", "grab", "drag", "drop", "eat".
func offers() -> String:
	if leader == null or not leader.alive() or leader.do == Do.HELD: return ""
	if leader.stone >= 0 or leader.hold >= 0 or _carried_meat() >= 0: return "drop"
	if leader.swims: return ""
	var meal := _meal(leader)
	# a nest only wins over food when the hearts for it are there
	if near_nest() >= 0: return "eat" if meal and hearts < price_brood() else "breed"
	for f in finds:
		if not f.taken and leader.pos.distance_to(f.p) < 0.9: return "find"
	if _larder_near() >= 0: return "dig"
	if near_site() >= 0: return "eat" if meal and hearts < price_nest() else "nest"
	if _wall_near(1.15) >= 0 and isl.barrier == Kin.ARMS and leader.kin.passes(Kin.ARMS) != 2: return "drag"
	if meal: return "eat"
	if _high_bush(leader) >= 0: return "kick"
	if _meat_to_carry() >= 0: return "carry"
	if _thing_near() >= 0: return "grab"
	return ""


## Whether it is hungry or hurt and food it can eat is in reach.
func _meal(b: Beast) -> bool:
	if b.up or (b.food >= 0.98 and b.hp >= b.full): return false
	for m in meats:
		if not m.has("by") and m.p.distance_to(b.pos) < 0.75: return true
	var s := _bush_near(b, 0.95)
	return s >= 0 and can_eat(b.kin, s)


## The piece of meat the leader has in its mouth, or -1.
func _carried_meat() -> int:
	for i in meats.size():
		if leader and int(meats[i].get("by", -1)) == leader.id: return i
	return -1


## A piece within reach that jaws can carry off, or -1.
func _meat_to_carry() -> int:
	if leader.kin.step(Kin.MOUTH) < 2 or leader.up or leader.swims: return -1
	for i in meats.size():
		if meats[i].left > 0 and not meats[i].has("by") and meats[i].p.distance_to(leader.pos) < 0.75: return i
	return -1


## A bush with fruit too high for it that long enough legs can kick, or -1.
func _high_bush(b: Beast) -> int:
	if b.kin.step(Kin.LEGS) < 2 or b.up or (b.food >= 0.98 and b.hp >= b.full): return -1
	var s := _bush_near(b, 0.95)
	return s if s >= 0 and isl.food_kind[s] == 1 and not can_eat(b.kin, s) else -1


## What the eyes and the feelers pick out from far off: with eyes the ripe bushes, the nests and the finds up to 14 m, with feelers
## the ripe food within 8 m at night.
func glints() -> PackedVector2Array:
	var out := PackedVector2Array()
	if leader == null or not leader.alive(): return out
	var far := 14.0 if leader.kin.step(Kin.EYES) >= 2 else 0.0
	var felt := 8.0 if leader.kin.step(Kin.FEELERS) >= 2 and dark > 0.5 else 0.0
	if far <= 0.0 and felt <= 0.0: return out
	for i in isl.food.size():
		if food_left[i] >= 2 and can_eat(leader.kin, i) and leader.pos.distance_to(isl.food[i]) < maxf(far, felt): out.append(isl.food[i])
	if far > 0.0:
		for n in nests: if leader.pos.distance_to(n.p) < far: out.append(n.p)
		for f in finds: if not f.taken and leader.pos.distance_to(f.p) < far: out.append(f.p)
	return out


## The mouth: into what lies or grows here. Says why not when it cannot.
func _mouth(b: Beast) -> void:
	if b.up or b.swims or b.do == Do.EAT: return
	_start_eat(b)


func _thing_near() -> int:
	for i in things.size():
		if int(things[i].by) < 0 and leader.pos.distance_to(things[i].p) < 0.7: return i
	return -1


func _wall_near(r: float) -> int:
	var best := -1
	var bd := r
	for i in wall_at.size():
		if wall_hp[i] <= 0.0: continue
		var dd := wall_at[i].distance_to(leader.pos)
		if dd < bd:
			bd = dd
			best = i
	return best


# --------------------------------------------------------------------- one tick

func tick(w: Wish) -> void:
	if over != "": return
	time += DT
	_tick += 1
	_index()
	_day()
	_rain()
	_weather()
	_larder()
	for b in beasts: b.was = b.pos
	_lead(w)
	for b in beasts:
		if b == leader or not b.alive(): continue
		match b.role:
			Role.PACK: _follow(b)
			Role.HUNTER: _hunt(b)
			Role.GRAZER: _graze(b)
	if _tick % 2 == 0: _crowd()
	for b in beasts:
		if b.alive(): _body(b)
	_way()
	_fish()
	_stare()
	_carried()
	_eggs()
	if _tick % 6 == 0: _love()
	_mark_trail()
	if _tick % 30 == 0:
		for i in range(beasts.size() - 1, -1, -1):
			if beasts[i].do == Do.DEAD and beasts[i].t > 4.0:
				_by_id.erase(beasts[i].id)
				_sweep.erase(beasts[i])
				beasts.remove_at(i)
			elif beasts[i].do == Do.DEAD: beasts[i].t += DT * 30.0
	_ends()


func _day() -> void:
	var cyc := fposmod((time if hour < 0.0 else hour) + 10.0, 190.0)
	var was := dark
	var dusk := DUSK[season()]
	dark = smoothstep(dusk, dusk + 16.0, cyc) * (1.0 - smoothstep(172.0, 188.0, cyc))
	if (was < 0.5) != (dark < 0.5): events.append([Ev.NIGHT, dark > 0.5])
	heat = maxf(heat - DT, 0.0)
	lure = maxf(lure - DT, 0.0)
	echo = maxf(echo - DT, 0.0)
	for i in range(clouds.size() - 1, -1, -1):
		clouds[i].t -= DT
		if clouds[i].t <= 0.0: clouds.remove_at(i)


## 0 spring, 1 high summer, 2 late summer, 3 autumn, 4 the first frost: one a island.
func season() -> int:
	return clampi(int(plan.get("index", 0)), 0, 4)


## Where the sun stands: 0 it rises, 1 it sets, from 1 to 2 it is night.
func sun() -> float:
	var day := DUSK[season()] + 18.0                              # from the middle of dawn to the middle of dusk
	var d := fposmod((time if hour < 0.0 else hour) + 10.0 - 180.0, 190.0)
	return d / day if d < day else 1.0 + (d - day) / (190.0 - day)


## Spells of rain. The clay gets wet fast and dries slowly.
func _rain() -> void:
	if hour >= 0.0: return
	_rain_t -= DT
	if _rain_t <= 0.0:
		_raining = not _raining
		_rain_t = _rain_r.randf_range(28.0, 45.0) if _raining else _rain_r.randf_range(45.0, 95.0) * DRY[season()]
		events.append([Ev.RAIN, _raining])
	rain = move_toward(rain, 1.0 if _raining else 0.0, DT / 3.0)
	wet = minf(wet + DT / 10.0, 1.0) if rain > 0.3 else maxf(wet - DT / 40.0, 0.0)


## In easy mode there is one hunter more to share the hunting round, but not on the first island.
func _more_hunters() -> int: return int(gentle and int(plan.get("index", 0)) > 0)


func _larder() -> void:
	var grow := GROWTH[season()] * (1.0 + 0.4 * rain) * DT
	for h in homes: h.calm = maxf(float(h.calm) - DT, 0.0)
	for i in food_left.size():
		if food_left[i] >= 4: continue
		var den := _home_food[i]
		food_grow[i] += grow * (2.0 if den >= 0 and int(homes[den].id) >= 0 else 1.0)
		if food_grow[i] > (36.0 if gentle else 46.0):
			food_grow[i] = 0.0
			food_left[i] += 1
	for i in range(meats.size() - 1, -1, -1):
		var m := meats[i]
		if m.has("by"):
			var b := get_beast(int(m.by))
			if b and b.alive() and b == leader: m.p = b.pos + Vector2(-sin(b.yaw), -cos(b.yaw)) * 0.24
			else: m.erase("by")
		elif not m.has("kept"): m.t += DT
		if m.left <= 0 or m.t > 70.0: meats.remove_at(i)
	_spawn_g += DT
	if _tick % 30 != 0: return
	# they breed by eating: whoever eats more breeds more
	var g := _grazers.size()
	var h := _hunters.size()
	# no hunters: the grazers have the island to themselves. No grazers: the hunters have only you.
	if g >= 2 and g < 9 and _grazer_food > (14.0 if h > 0 else 4.0):
		_grazer_food = 0.0
		var b := _new_grazer()
		if b: b.age = 0.0
	if h >= 1 and h < mini(int(plan.get("hunters", 1)) + _more_hunters(), 4) and _hunter_food > 3.0:
		_hunter_food = 0.0
		_new_hunter()
	# a kind that is gone walks in again from the other side of the island, much later
	_rare = _rare + 0.5 if h == 0 else 0.0
	if _rare > (110.0 if gentle else 120.0) and int(plan.get("hunters", 1)) > 0:
		_rare = 0.0
		_new_hunter()


# --------------------------------------------------------------------- the leader

func _lead(w: Wish) -> void:
	var b := leader
	if b == null or not b.alive(): return
	b.t += DT
	b.cool = maxf(b.cool - DT, 0.0)
	_act_t = 0.3 if w.act else maxf(_act_t - DT, 0.0)      # a click that comes a little early waits its turn
	if w.call: _call(b)
	if b.do == Do.HELD:
		if b.t > 0.0: b.do = Do.GO
		return
	if b.do == Do.TUMBLE:
		if b.t > 0.7 and not b.up: b.do = Do.GO
		return
	b.rest = maxf(b.rest - DT, 0.0)
	b.thorn = maxf(b.thorn - DT, 0.0)
	if b.do == Do.POUNCE:
		_pounce(b)
		return
	if b.do == Do.ROLL:
		_roll(b, w)
		return
	if b.do == Do.DIG:
		b.vel *= 0.8
		if w.move.length() > 0.3 or w.jump: b.do = Do.GO
		else:
			if b.t >= 1.2: _dug(b)
			return
	if w.grab: _hand(b)
	if w.special: _special(b)
	var act := _act_t > 0.0 and b.cool <= 0.0 and not b.swims
	if act: _act_t = 0.0
	if b.swims and b.stone >= 0:
		b.stone = -1
		_wall_rows = _rows(wall_at)
	if b.do == Do.EAT:
		b.crouch = lerpf(b.crouch, 1.0 if w.crouch else 0.0, 0.18)
		if w.move.length() > 0.3 or w.jump: b.do = Do.GO
		elif _eat(b): return
		else: b.do = Do.GO
	b.crouch = lerpf(b.crouch, 1.0 if w.crouch else 0.0, 0.18)
	if w.crouch and w.run and _can_roll(b) and w.move.length() > 0.3:
		_start_roll(b, w.move.normalized())
		return
	if act:
		if b.hold >= 0 and int(things[b.hold].kind) == 0: _throw(b)
		elif not b.up and _bite_wall(b): pass
		elif not _throw_thorn(b): _start_pounce(b, _aim_at(b))
	if w.jump and not b.up and b.stone < 0 and (not b.swims or b.kin.pair(Kin.Pair.SKIM)): _jump(b, w)
	_listening(b)
	b.glide = b.up and w.jump_held and b.kin.step(Kin.WINGS) >= 2 and b.vy < 0.6
	if b.dash > 0.0 and b.kin.has(Kin.SHELL, true): _ram(b)
	var want := w.move
	var fast := w.run and not b.winded and b.stone < 0 and not w.crouch
	var v := b.kin.run if fast else b.kin.speed
	if w.crouch: v *= 0.45
	if b.stone >= 0: v *= 0.45
	if b.winded: v *= 0.75
	if fast and want.length() > 0.3 and not b.up and not b.swims: b.breath -= DT * 0.13 / b.kin.lungs
	_steer(b, want * v)
	if isl.barrier >= 0 and isl.side_of(b.pos) == 0: by_sea = at_sea(b.pos)
	# it wants deeper and has no webs
	_deep_quiet -= DT
	if _fins(b) == 0 and not b.up and b.out > -0.3 and b.out > _limit(b) - 0.15 and want.dot(b.pos.normalized()) > 0.5: _deep_t += DT
	else: _deep_t = 0.0
	if _deep_t > 0.8 and _deep_quiet <= 0.0:
		_deep_t = 0.0
		_deep_quiet = 25.0
		events.append([Ev.DEEP, b.id])


## Ears to the ground: crouching quite still for a second, whoever is within 10 m is marked for 3 s.
func _listening(b: Beast) -> void:
	if b.kin.step(Kin.EARS) < 2 or b.crouch < 0.5 or b.up or b.vel.length() > 0.15:
		_listen = 0.0
		return
	var was := _listen
	_listen += DT
	if was >= 1.0 or _listen < 1.0: return
	var heard := false
	for q in beasts:
		if q.role == Role.PACK or not q.alive() or q.pos.distance_to(b.pos) > 10.0: continue
		q.tag = 3.0
		heard = true
	if heard: events.append([Ev.ECHO, b.id])


# ---- Ball: shell and tail

func _can_roll(b: Beast) -> bool:
	return b.kin.pair(Kin.Pair.BALL) and not b.up and not b.swims and b.wade <= 0.0 and b.rest <= 0.0 and b.breath >= 0.3 and not b.winded and b.stone < 0 and b.hold < 0


func _start_roll(b: Beast, way: Vector2) -> void:
	b.do = Do.ROLL
	b.t = 0.0
	b.breath -= 0.3
	b.aim = way
	b.yaw = atan2(-way.x, -way.y)
	b.crouch = 0.0
	events.append([Ev.ROLL, b.id])


## Rolled up for 1.4 s: fast, turning at a quarter, no tooth gets through, and whoever is in the way goes down.
func _roll(b: Beast, w: Wish) -> void:
	if w.move.length() > 0.3:
		var d := b.aim.angle_to(w.move)
		b.aim = b.aim.rotated(clampf(d, -b.kin.turn * 0.25 * DT, b.kin.turn * 0.25 * DT))
	b.yaw = atan2(-b.aim.x, -b.aim.y)
	if not b.up: b.vel = b.vel.lerp(b.aim * b.kin.run * 2.2, 1.0 - exp(-7.0 * DT))
	_ram(b, 0.0)
	if b.t > 1.4 or b.swims or b.wade > 0.2:
		b.do = Do.GO
		b.t = 0.0
		b.rest = 2.5
		b.vel = b.vel.limit_length(b.kin.run)


# ---- Dig: nose and arms

func _dug(b: Beast) -> void:
	b.do = Do.GO
	if b.spot < 0 or b.spot >= larders.size() or larders[b.spot].used: return
	larders[b.spot].used = true
	_fill(b, 0.42)
	for m in _pack:
		if m != b and m.alive() and m.pos.distance_to(b.pos) < 2.8: _fill(m, 0.23)
	events.append([Ev.DUG, b.id, larders[b.spot].p])
	events.append([Ev.ATE, b.id, larders[b.spot].p, 2])


# ---- Thorn: arms and spikes

## Empty hands and nobody in reach of a bite: one of its own spikes goes, at whoever is ahead within 6 m.
func _throw_thorn(b: Beast) -> bool:
	if not b.kin.pair(Kin.Pair.THORN) or b.hold >= 0 or b.up or b.thorn > 0.0 or b.breath < 0.08 or b.winded or _aim_at(b) != null: return false
	var q := _far_aim(b)
	if q == null or q.pos.distance_to(b.pos) > 6.0: return false
	var dir := (q.pos + q.vel * 0.4 - b.pos).normalized()
	var far := maxf(q.pos.distance_to(b.pos) - 0.3, 0.1)
	spikes.append({"p": b.pos + dir * 0.3, "z": 0.45, "v": dir * 9.0, "vz": clampf(6.0 * far / 9.0 - 0.15 * 9.0 / far, 0.7, 6.0), "by": b.id})
	b.yaw = atan2(-dir.x, -dir.y)
	b.thorn = 2.0
	b.cool = 0.5
	b.breath -= 0.08
	events.append([Ev.PLUCK, b.id])
	return true


# ---- False call: ears and jaws

## Thrown from 8 m in front: the hunters within 14 m go and look there for 6 s. Each falls for it twice on an island.
func _false_call(b: Beast) -> void:
	if b.call_rest > time or b.breath < 0.3 or b.winded: return
	var spot := b.pos + Vector2(-sin(b.yaw), -cos(b.yaw)) * 8.0
	var taken := false
	for q in _hunters:
		if not q.alive() or q.fooled >= 2 or q.pos.distance_to(b.pos) > 14.0: continue
		q.fooled += 1
		q.decoy = _safe(spot)
		q.decoy_t = 6.0
		q.mind = Mind.ROAM
		q.prey = -1
		q.leash = false
		taken = true
	if not taken: return
	b.call_rest = time + 12.0
	b.breath -= 0.3
	events.append([Ev.FOOL, b.id, spot])


## Whoever stands in the way of a charge is knocked down. The charge of a shell also hurts, a rolling ball does not.
func _ram(b: Beast, bite := 0.4) -> void:
	for q in beasts:
		if q.role == Role.PACK or not q.alive() or q.do == Do.TUMBLE or q.pos.distance_to(b.pos) > 0.55: continue
		if bite > 0.0: _harm(q, bite, b, "charge")
		_throw_back(q, (q.pos - b.pos).normalized() * 3.0, 1.8)


func _call(b: Beast) -> void:
	events.append([Ev.CALL, b.id])
	if b.crouch > 0.5 and b.kin.pair(Kin.Pair.CALL): _false_call(b)
	if b.kin.step(Kin.EARS) >= 2 and isl.barrier == Kin.EYES and echo < 5.0:      # it hears its own call come back from the holes
		echo = 5.0
		events.append([Ev.ECHO, b.id])
	var far := 9.0 + 6.0 * b.kin.step(Kin.MOUTH) + (99.0 if b.kin.has(Kin.EARS, false) else 0.0)
	if Odd.has(b.kin.odd, Odd.LOUD): far += 12.0
	for q in beasts:
		if q.role != Role.PACK or not q.alive() or q == b or q.do == Do.OLD: continue
		if q.pos.distance_to(b.pos) > far: continue
		if q.do == Do.STAY: q.do = Do.GO
		q.fear = 0.0
		q.trail = maxi(trail.size() - 1, 0) if q.pos.distance_to(b.pos) < 5.0 else _trail_near(q.pos)
		q.mind_t = 0.4 + 0.3 * _r.randf()


## The key for hands: build, take, grab, drag, drop.
func _hand(b: Beast) -> void:
	match offers():
		"eat", "": _mouth(b)
		"dig":
			b.do = Do.DIG
			b.t = 0.0
			b.spot = _larder_near()
			b.vel = Vector2.ZERO
			events.append([Ev.DIG, b.id, larders[b.spot].p])
		"kick":
			var s := _high_bush(b)
			food_left[s] -= 1
			food_grow[s] = 0.0
			b.cool = 0.5
			_fill(b, 0.30 * b.kin.worth(false))
			plants_eaten += 1.0
			events.append([Ev.ATE, b.id, isl.food[s], 1])
		"carry":
			var i := _meat_to_carry()
			_meat_ids += 1
			meats[i].id = "carried%d" % _meat_ids
			meats[i].by = b.id
			events.append([Ev.GRAB, b.id, 4])
		"drop":
			var i := _carried_meat()
			if i >= 0: _set_down(meats[i])
			elif b.stone >= 0:
				events.append([Ev.DROP, b.id])
				b.stone = -1
				_wall_rows = _rows(wall_at)
			else:
				things[b.hold].by = -1
				events.append([Ev.DROP, b.id])
				b.hold = -1
		"nest":
			if hearts < price_nest():
				events.append([Ev.BLOCKED, "hearts"])
				return
			hearts -= price_nest()
			var i := near_site()
			nests.append({"p": isl.sites[i], "site": i, "kind": site_kind[i]})
			home_nest = nests.size() - 1
			events.append([Ev.NEST, isl.sites[i]])
		"find":
			for f in finds:
				if not f.taken and b.pos.distance_to(f.p) < 0.9:
					f.taken = true
					events.append([Ev.FIND, f.p, f.kind])
					hearts += 1.0
		"drag":
			if b.kin.step(Kin.ARMS) >= 2:
				b.stone = _wall_near(1.15)
				events.append([Ev.GRAB, b.id, 2])
			else: _fail(b)
		"grab":
			if not b.kin.can_tool():
				events.append([Ev.BLOCKED, "tool"])
				return
			b.hold = _thing_near()
			things[b.hold].by = b.id
			events.append([Ev.GRAB, b.id, int(things[b.hold].kind)])


## Meat let go of. At a nest it is put by for the young, and does not spoil.
func _set_down(m: Dictionary) -> void:
	m.erase("by")
	var at := near_nest()
	if at >= 0:
		m.p = (nests[at].p as Vector2) + Vector2.from_angle(_meat_ids * 2.4) * 0.45
		m.kept = true
		m.t = 0.0
	events.append([Ev.DROP, leader.id])


## The specials this body has, in the order the key goes through them.
func powers(k: Kin) -> Array[String]:
	var out: Array[String] = []
	if k.can_heat(): out.append("heat")
	if k.can_roar(): out.append("roar")
	if k.has(Kin.TAIL, true): out.append("lash")
	if k.has(Kin.SHELL, true): out.append("charge")
	if k.has(Kin.SHELL, false): out.append("dome")
	if k.step(Kin.FINS) == 3: out.append("dash")
	if k.has(Kin.FEELERS, true): out.append("lure")
	if k.has(Kin.EARS, true): out.append("echo")
	if k.has(Kin.NOSE, false): out.append("blow")
	if k.step(Kin.GLANDS) >= 2: out.append("stink")
	if k.has(Kin.GLANDS, false): out.append("shock")
	return out


var power := 0
var picked := -1e9                   # when the key for the next one was last pressed: for a while the player's own choice stands


## The key for the next special: on from the one that was shown.
func next_power() -> void:
	if leader == null: return
	var list := powers(leader.kin)
	if not list.is_empty(): power = list.find(current_power(leader)) + 1
	picked = time


## Which special the key would use: the player's choice for 20 s after choosing, else whatever fits what is going on.
func current_power(b: Beast) -> String:
	var list := powers(b.kin)
	if list.is_empty(): return ""
	if time - picked > 20.0:
		var fits := _fitting(b, list)
		if fits != "": return fits
	return list[power % list.size()]


func _fitting(b: Beast, list: Array[String]) -> String:
	var near := 1e9
	for q in _hunters:
		if q.alive(): near = minf(near, q.pos.distance_to(b.pos))
	if near < 3.0:
		var s := _first_of(list, ["dome", "shock", "lash", "blow", "stink", "roar"])
		if s != "": return s
	if near < 8.0:
		var s := _first_of(list, ["roar", "stink"])
		if s != "": return s
	if b.swims:
		var s := _first_of(list, ["dash", "shock"])
		if s != "": return s
	if _chasing() == 0 and _grazers.any(func(q: Beast) -> bool: return q.alive() and q.pos.distance_to(b.pos) < 12.0):
		var s := _first_of(list, ["lure", "heat"])
		if s != "": return s
	if isl.barrier == Kin.EYES and list.has("echo"): return "echo"
	return ""


static func _first_of(list: Array[String], wanted: Array) -> String:
	for s: String in wanted:
		if list.has(s): return s
	return ""


func _special(b: Beast) -> void:
	var list := powers(b.kin)
	if list.is_empty() or b.up: return
	if b.breath < 0.25 or b.winded:
		events.append([Ev.TIRED, b.id])
		return
	var what := current_power(b)
	# in front of what only the cloud helps against, the key is for the cloud
	if isl.barrier == Kin.SHELL and list.has("stink") and isl.side_of(b.pos) >= 0: what = "stink"
	match what:
		"heat":
			heat = 7.0
			b.breath -= 0.2
			events.append([Ev.HEAT, b.id])
		"roar":
			b.breath -= 0.4
			events.append([Ev.ROAR, b.id])
			for q in beasts:
				if q.role == Role.PACK or not q.alive(): continue
				if q.pos.distance_to(b.pos) < 6.5:
					q.mind = Mind.FLEE
					q.mind_t = 4.0 + 2.0 * _r.randf()
					q.goal = q.pos + (q.pos - b.pos).normalized() * 9.0
			marks[Kin.MOUTH] += 1
		"lash":
			b.breath -= 0.3
			events.append([Ev.LASH, b.id])
			for q in beasts:
				if q.role == Role.PACK or not q.alive() or q.pos.distance_to(b.pos) > 1.8: continue
				_harm(q, 0.4, b, "lash")
				_throw_back(q, (q.pos - b.pos).normalized() * 3.4, 1.6)
		"charge":
			b.breath -= 0.4
			b.dash = 0.9
			events.append([Ev.CHARGE, b.id])
		"dome":
			b.breath -= 0.3
			for q in pack():
				if q.pos.distance_to(b.pos) < 3.0: q.hidden = 5.0
			events.append([Ev.DOME, b.id])
		"dash":
			b.breath -= 0.3
			b.dash = 0.7
			events.append([Ev.DASH, b.id])
		"lure":
			b.breath -= 0.3
			lure = 9.0
			events.append([Ev.LURE, b.id])
		"echo":
			b.breath -= 0.25
			echo = 6.0
			events.append([Ev.ECHO, b.id])
		"blow":
			b.breath -= 0.3
			events.append([Ev.BLOW, b.id])
			var f := Vector2(-sin(b.yaw), -cos(b.yaw))
			for q in beasts:
				if q.role == Role.PACK or not q.alive(): continue
				var to := q.pos - b.pos
				if to.length() < 2.8 and absf(f.angle_to(to)) < 0.7:
					_throw_back(q, f * 4.2, 1.8)
					q.do = Do.HELD                       # and it lies there a moment
					q.t = -0.8
		"stink":
			b.breath -= 0.3
			clouds.append({"p": b.pos, "t": 8.0})
			for q in _pack:
				if q.alive() and q.pos.distance_to(b.pos) < 3.0: q.hidden = maxf(q.hidden, 4.5)      # nobody sees them in it, and nothing wants to bite them
			events.append([Ev.STINK, b.id, b.pos])
		"shock":
			b.breath -= 0.4
			events.append([Ev.SHOCK, b.id])
			# fins and the jolt together: in water it goes much further, and the big fish makes off
			var eel := b.swims and b.kin.pair(Kin.Pair.EEL)
			if eel:
				events.append([Ev.EEL, b.id, b.pos])
				fish.full = 25.0
				if int(fish.state) in [1, 2, 3]: _fish_state(4, fish.p)
			for q in beasts:
				if q.role == Role.PACK or not q.alive() or q.pos.distance_to(b.pos) > (3.0 if eel else 1.35): continue
				_harm(q, 0.35, b, "shock")
				if q.alive():
					q.do = Do.HELD
					q.t = -1.6


func _jump(b: Beast, w: Wish) -> void:
	if b.breath < 0.12 or b.winded:
		events.append([Ev.TIRED, b.id])
		return
	var leap := b.kin.has(Kin.LEGS, false)
	b.breath -= 0.14
	b.up = true
	b.vy = 5.2 if leap else b.kin.hop + 0.25 * mini(b.kin.step(Kin.LEGS), 2)
	if leap and w.move.length() > 0.2: b.vel = w.move.normalized() * maxf(b.kin.run * 1.35, b.vel.length())
	if b.swims:
		# out of the water, and the fish starts counting again
		_skim(b, w.move.normalized() if w.move.length() > 0.2 else Vector2(-sin(b.yaw), -cos(b.yaw)))
		if b == leader and not trail.is_empty(): _mark_trail(true, true)
		return
	events.append([Ev.JUMP, b.id])
	if b == leader and not trail.is_empty(): _mark_trail(true, true)


## Wings and fins together: out of the water and into a glide.
func _skim(b: Beast, way: Vector2) -> void:
	b.up = true
	b.swims = false
	b.wade = 0.0
	b.sea_t = 0.0
	b.vy = 3.0
	b.vel = way * b.kin.run * 1.6
	events.append([Ev.SKIM, b.id, b.pos])


# ---- food

func _start_eat(b: Beast) -> bool:
	for i in meats.size():
		if not meats[i].has("by") and meats[i].p.distance_to(b.pos) < 0.75:
			b.do = Do.EAT
			b.spot = 1000 + i
			b.t = 0.0
			return true
	var s := _bush_near(b, 0.95)
	if s < 0: return false
	if not can_eat(b.kin, s):
		var why: String = ["high", "high", "nut", "shell"][isl.food_kind[s]]
		events.append([Ev.BLOCKED, why])
		return false
	b.do = Do.EAT
	b.spot = s
	b.t = 0.0
	return true


func can_eat(k: Kin, s: int) -> bool:
	match isl.food_kind[s]:
		1: return k.step(Kin.ARMS) >= 1 or k.tall > 0.56 or k.step(Kin.WINGS) >= 2 or k.has(Kin.NOSE, false)
		2: return k.step(Kin.MOUTH) >= 2
		3: return k.step(Kin.MOUTH) >= 1
	return true


func _bush_near(b: Beast, r: float) -> int:
	var best := -1
	var grazing := b.role == Role.GRAZER
	for i in isl.food.size():
		if food_left[i] <= 0: continue
		# grazers know no mussels, and keep out of a hunter's home
		if grazing and (i == tasted or isl.food_kind[i] == 3 or (_home_food[i] >= 0 and int(homes[_home_food[i]].id) >= 0)): continue
		var dd := isl.food[i].distance_to(b.pos)
		if dd < r:
			r = dd
			best = i
	return best


## One bite every so often. False when there is nothing left or it is full.
func _eat(b: Beast) -> bool:
	b.vel *= 0.8
	var pace: float = [0.85, 0.7, 0.55, 0.5][b.kin.step(Kin.MOUTH)]
	if b.t < pace: return true
	b.t = 0.0
	if b.spot >= 1000:
		var i := b.spot - 1000
		if i >= meats.size() or meats[i].has("by") or meats[i].p.distance_to(b.pos) > 1.1: return false
		meats[i].left -= 1
		_fill(b, 0.34 * b.kin.worth(true))
		if b.role == Role.PACK: meat_eaten += 1.0
		elif b.role == Role.HUNTER: _hunter_food += 1.0
		events.append([Ev.ATE, b.id, meats[i].p, 3])
		return b.food < 0.98 and meats[i].left > 0
	if b.spot < 0 or food_left[b.spot] <= 0: return false
	food_left[b.spot] -= 1
	food_grow[b.spot] = 0.0
	var worth: float = [0.24, 0.30, 0.42, 0.34][isl.food_kind[b.spot]]
	if b.kin.has(Kin.MOUTH, false): worth *= 1.9
	if isl.food_kind[b.spot] != 3: worth *= b.kin.worth(false)        # mussels are neither
	elif b.kin.step(Kin.FINS) >= 1: worth *= 1.5                      # who has webs gets them out of the shell whole
	if b == leader and b.kin.step(Kin.GLANDS) >= 1: tasted = b.spot
	_fill(b, worth)
	# the leader shares: crumbs for everybody close by
	if b == leader:
		for m in _pack:
			if m != b and m.alive() and m.pos.distance_to(b.pos) < 2.8: _fill(m, worth * 0.55)
	if b.role == Role.PACK: plants_eaten += 1.0
	elif b.role == Role.GRAZER: _grazer_food += 1.0
	# 3 means meat in this event, so a mussel is 4
	events.append([Ev.ATE, b.id, isl.food[b.spot], 4 if isl.food_kind[b.spot] == 3 else isl.food_kind[b.spot]])
	return b.food < 0.98 and food_left[b.spot] > 0


func _fill(b: Beast, x: float) -> void:
	b.food = minf(b.food + x / b.kin.store, 1.0)
	b.hp = minf(b.hp + 0.12, b.full)
	if b.young(): b.age = minf(b.age + 0.05, 1.0)


# ---- teeth

func _aim_at(b: Beast) -> Beast:
	var f := Vector2(-sin(b.yaw), -cos(b.yaw))
	var best: Beast = null
	var bs := 2.9 * (1.5 if b.kin.has(Kin.LEGS, true) else 1.0)
	for q in beasts:
		if not q.alive() or q.role == Role.PACK: continue
		var to := q.pos - b.pos
		var dd := to.length()
		if dd > bs or (dd > 0.6 and absf(f.angle_to(to)) > 1.2): continue
		bs = dd
		best = q
	return best


func _start_pounce(b: Beast, q: Beast) -> void:
	if b.swims or (b.up and b != leader): return
	if b == leader:
		if b.breath < 0.10 or b.winded:
			events.append([Ev.TIRED, b.id])
			return
		b.breath -= 0.10
	var dir := Vector2(-sin(b.yaw), -cos(b.yaw))
	if q: dir = (q.pos + q.vel * 0.18 - b.pos).normalized()
	b.do = Do.POUNCE
	b.t = 0.0
	b.hit = false
	b.aim = dir
	b.prey = q.id if q else -1
	b.yaw = atan2(-dir.x, -dir.y)
	b.cool = 0.55
	events.append([Ev.POUNCE, b.id])
	if b != leader or q == null: return
	if q.role == Role.GRAZER: marks[Kin.LEGS] += 1
	# the pack joins in
	for m in pack(true):
		if m != b and m.do in [Do.GO, Do.EAT, Do.STAY] and m.pos.distance_to(q.pos) < 5.0 and m.fear < 0.5:
			m.do = Do.GO
			m.prey = q.id
			m.mind_t = 3.2


func _pounce(b: Beast) -> void:
	var ln := 0.42 if b.kin.has(Kin.LEGS, true) else 0.34
	# a snap at nothing only goes a little way, so that a click never throws you across the grass
	var go := 0.4 if b == leader and b.prey < 0 else 1.0
	b.vel = b.aim * b.kin.run * (1.75 if b.kin.has(Kin.LEGS, true) else 1.45) * (1.0 - 0.4 * b.t / ln) * go
	if not b.hit:
		for q in beasts:
			if q.role == b.role or (q.role == Role.PACK) == (b.role == Role.PACK) or not q.alive(): continue
			var reach := 0.48 + 0.10 * (q.size + b.size) + (0.25 if b.hold >= 0 else 0.0)
			if q.pos.distance_to(b.pos + b.aim * 0.12) < reach and absf(q.air - b.air) < 0.7:
				b.hit = true
				_bite(b, q)
				break
	if b.t > ln:
		b.do = Do.GO
		b.t = 0.0


func _bite(b: Beast, q: Beast) -> void:
	var dmg := b.kin.bite * (0.5 + 0.5 * b.age) * (1.3 * float(plan.get("fierce", 1.0)) if b.role == Role.HUNTER else 1.0)
	if b.role == Role.PACK: dmg *= 1.35 if b.big > 1.0 else 1.0
	if q.role == Role.PACK and Odd.has(q.kin.odd, Odd.STICKY): dmg *= 1.15      # they cling to each other and dodge badly
	var behind := Vector2(-sin(q.yaw), -cos(q.yaw)).dot(b.aim) > 0.35
	if behind: dmg *= 1.35 if q.kin.has(Kin.EYES, false) else 1.7      # wide eyes see it coming, partly
	if b.up or b.air > 0.3:
		if b.kin.has(Kin.WINGS, true): dmg *= 2.2
	if b.hold >= 0:
		dmg *= 1.6
		events.append([Ev.HIT, q.pos])
	if b.kin.has(Kin.SPIKES, true): _throw_back(q, b.aim * 3.0, 1.2)
	if q.kin.has(Kin.SPIKES, false): _harm(b, 0.6, q, "burrs")
	elif q.kin.step(Kin.SPIKES) >= 1: _harm(b, 0.38 if q.kin.step(Kin.SPIKES) >= 2 else 0.14, q, "spikes")
	events.append([Ev.BITE, b.id, q.id, behind])
	if b.role == Role.PACK and q.role == Role.HUNTER: marks[Kin.SPIKES] += 1
	if b.kin.has(Kin.ARMS, true) and q.role != Role.PACK:
		q.do = Do.HELD
		q.t = -1.2
	if b.kin.has(Kin.GLANDS, true):
		q.poison = 5.0
		events.append([Ev.POISON, q.id])
	if q.kin.step(Kin.GLANDS) >= 1 and b.role == Role.HUNTER:
		dmg *= 0.9
		if _r.randf() < 0.25:
			b.mind = Mind.FLEE
			b.goal = b.pos - b.aim * 6.0
			b.mind_t = 2.5
	if q.kin.has(Kin.GLANDS, false):
		_harm(b, 0.18, q, "shock")
		if b.alive():
			b.do = Do.HELD
			b.t = -1.0
	_harm(q, dmg, b, "bite")


func _harm(q: Beast, x: float, by: Beast, how: String) -> void:
	if not q.alive() or x <= 0.0: return
	if q.do == Do.ROLL: return                  # rolled up, nothing gets through
	if q.hidden > 0.0 and how in ["bite", "bird"]: return
	x *= q.kin.tough * (0.75 if gentle and q.role == Role.PACK else 1.0)
	if q.young(): x *= 1.3
	q.hp -= x
	q.hurt = 1.0
	if by and by.role != Role.PACK and q.role == Role.PACK:
		for m in _pack: if m != leader and m.alive() and m.young() and m.pos.distance_to(q.pos) < 3.0: m.fear = 1.0
	if q.hp <= 0.0: _die(q, how, by)
	elif q.role == Role.GRAZER or (q.role == Role.HUNTER and (q.hp < HUNTER_NERVE * q.full or q.hp < 0.55 * q.full and _r.randf() < 0.22)):
		q.mind = Mind.FLEE
		q.mind_t = 5.0
		if by: q.goal = _safe(q.pos + (q.pos - by.pos).normalized() * 8.0)
		if q.role == Role.HUNTER and by:
			# it tears itself loose and is off
			q.hidden = 1.2
			_throw_back(q, (q.pos - by.pos).normalized() * 3.2, 1.4)
	elif q.role == Role.HUNTER and by and q.mind != Mind.FLEE:
		# a hunter that was resting does not turn its rest time into a chase
		q.mind_t = maxf(q.mind_t, 4.0) if q.mind == Mind.RUSH else 4.0
		q.mind = Mind.RUSH
		q.prey = by.id


## The cliff is under it, and it is too steep for this one.
func _wall(b: Beast, g: Vector2) -> bool:
	return isl.barrier == Kin.LEGS and b.out <= 0.3 and g.length() > b.kin.climb and isl.band(b.pos.x, b.pos.y) > 0.2


## what kills whoever is kept out by a barrier, "" for nothing in particular
const KEPT := {Kin.EYES: "fell", Kin.MOUTH: "", Kin.LEGS: "", Kin.ARMS: "", Kin.TAIL: "", Kin.SHELL: "stare", Kin.FINS: "sunk", Kin.WINGS: "fell", Kin.SPIKES: "", Kin.FEELERS: "snapper"}

## Whichever way somebody tries it, by running, by jumping or along the beach: without what the barrier asks for nobody gets much past its middle.
func _kept_out(b: Beast) -> void:
	if isl.barrier < 0 or b.role != Role.PACK or not b.alive() or b.do == Do.OLD: return
	var edge := Island.BAND_HALF[isl.barrier] * 0.35
	if b.pos.x - isl.band_x(b.pos.y) <= edge:
		b.came = -1
		return
	if b.came == 1: return
	if can_pass(b.kin) or (_finned(b.kin) and at_sea(b.pos)) or (isl.barrier == Kin.FINS and Odd.has(b.kin.odd, Odd.HOLLOW)):
		b.came = 1
		return
	if b.do == Do.HELD or (b.do == Do.TUMBLE and b.vel.x < -0.5): return
	if b != leader:
		b.pos.x = isl.band_x(b.pos.y) + edge
		b.vel.x = minf(b.vel.x, 0.0)
		return
	# thrown and caught again at once: something stands in the way of the throw (a thorn bush, a stone), so it is put down on the near side
	if time - b.kept < 1.5:
		b.pos = Vector2(isl.band_x(b.pos.y) - 4.8, b.pos.y)
		b.vel = Vector2.ZERO
		b.up = false
		b.air = 0.0
		b.vy = 0.0
		return
	b.kept = time
	var how: String = KEPT[isl.barrier]
	if isl.barrier == Kin.EYES:
		events.append([Ev.FELL, b.id, b.pos])
		b.pos = Vector2(isl.band_x(b.pos.y) - 4.8, b.pos.y)
		b.vel = Vector2.ZERO
		b.up = false
		b.air = 0.0
	else: _throw_back(b, Vector2(-4.4, 0.0), 2.4)
	b.hurt = 1.0
	b.hp -= 0.22 if gentle else 0.32
	_fail(b)
	if b.hp <= 0.0:
		if how == "": b.hp = 0.08
		else: _die(b, how)


func _throw_back(q: Beast, v: Vector2, high: float) -> void:
	if q.do == Do.DEAD: return
	q.vel = v
	q.vy = high
	q.up = true
	if q.do != Do.HELD: q.do = Do.TUMBLE
	q.t = 0.0


func _die(q: Beast, how: String, by: Beast = null) -> void:
	q.do = Do.DEAD
	q.t = 0.0
	q.why = how
	if q.hold >= 0: things[q.hold].by = -1
	events.append([Ev.DIED, q.id, how])
	if how in ["bite", "lash", "stone", "burrs", "spikes", "poison", "shock"]:
		meats.append({"p": q.pos, "left": 2 if q.young() else (5 if q.role == Role.HUNTER else 4), "t": 0.0})
		events.append([Ev.MEAT, q.pos])
	if q.role == Role.PACK:
		if Odd.has(q.kin.odd, Odd.BURST):
			for m in beasts:
				if m.alive() and m.role != Role.PACK and m.pos.distance_to(q.pos) < 1.6: _harm(m, 0.5, null, "burst")
			bird.stay_away = 30.0
		if q == leader: _next_leader()
	else:
		var left := false
		for m in beasts: if m.alive() and m.role == q.role: left = true
		if not left: events.append([Ev.GONE, q.role])
		if q.role == Role.HUNTER: _hunter_food = 0.0
	if q.den >= 0:
		# the home is a plain place now, and somebody else may take it
		homes[q.den].id = -1
		homes[q.den].warn = 0.0
		q.den = -1


func _next_leader() -> void:
	var best: Beast = null
	var bs := -1e9
	for m in pack():
		var s := m.gen * 4.0 - m.pos.distance_to(leader.pos) * 0.2 + (3.0 if not m.young() else 0.0)
		if s > bs:
			bs = s
			best = m
	if best == null:
		leader = null if eggs.is_empty() else leader
		return
	_make_leader(best, "died")


func _make_leader(b: Beast, why: String) -> void:
	# a stone stays where the one that stops leading was dragging it
	if leader and leader != b and leader.stone >= 0:
		leader.stone = -1
		_wall_rows = _rows(wall_at)
	leader = b
	b.fear = 0.0
	b.prey = -1
	b.breath = 1.0
	b.winded = false
	if isl.barrier >= 0 and isl.side_of(b.pos) < 0:
		crossed = false
		_wait_old = 0.0
	if b.do == Do.STAY or b.do == Do.EAT: b.do = Do.GO
	trail.clear()
	trail_jump.clear()
	for m in beasts: m.trail = 0
	_mark_trail(true)
	events.append([Ev.LEADER, b.id, why])


func _throw(b: Beast) -> void:
	var th := things[b.hold]
	var q := _far_aim(b)
	var dir := Vector2(-sin(b.yaw), -cos(b.yaw))
	var dd := 4.5
	if q:
		dir = (q.pos + q.vel * 0.4 - b.pos).normalized()
		dd = q.pos.distance_to(b.pos)
	th.by = -2 - b.id
	th.p = b.pos + dir * 0.3
	var arm := _arm(b)
	if arm > 1.0 and q == null: dd *= 2.0
	th.v = dir * 8.0 * arm
	var t := maxf(dd - 0.3, 0.1) / (8.0 * arm)             # the time to get there, and the push up that makes it come down there
	th.vz = clampf(6.0 * t - 0.15 / t, 0.7, 6.0)
	th.harm = 0.55 if arm <= 1.0 else 0.8
	th.z = 0.45
	b.hold = -1
	b.cool = 0.5
	b.breath -= 0.08
	events.append([Ev.THROW, b.id])


## A throwing arm throws twice as far as any other.
func _arm(b: Beast) -> float:
	return 2.0 if b.kin.has(Kin.ARMS, false) else 1.0


func _far_aim(b: Beast) -> Beast:
	var f := Vector2(-sin(b.yaw), -cos(b.yaw))
	var best: Beast = null
	var bs := 8.0 * _arm(b)
	for q in beasts:
		if not q.alive() or q.role == Role.PACK: continue
		var to := q.pos - b.pos
		var s := to.length() * (1.0 + absf(f.angle_to(to)) * 1.5)
		if absf(f.angle_to(to)) < 0.7 and s < bs:
			bs = s
			best = q
	return best


func _bite_wall(b: Beast) -> bool:
	if isl.barrier != Kin.MOUTH and not (isl.barrier == Kin.ARMS and b.kin.step(Kin.MOUTH) >= 2): return false
	var k := _wall_near(0.95)
	if k < 0 or crossed and wall_hp[k] <= 0.0: return false
	b.cool = 0.38
	if b.kin.step(Kin.MOUTH) >= 2:
		wall_hp[k] -= (0.34 if b.kin.step(Kin.MOUTH) == 2 else 0.5) * (1.0 if isl.barrier == Kin.MOUTH else 0.2)
		events.append([Ev.CHEW, wall_at[k], k])
		b.food = clampf(b.food + (0.02 if isl.barrier == Kin.MOUTH else -0.015), 0.05, 1.0)      # thorns are food, stones are work
		if wall_hp[k] <= 0.02:
			wall_hp[k] = 0.0
			events.append([Ev.GAP, wall_at[k], k])
	else:
		_harm(b, 0.06, null, "thorns")
		_throw_back(b, (b.pos - wall_at[k]).normalized() * 1.6, 0.9)
		_fail(b)
	return true


## You tried, and something is missing.
func _fail(b: Beast) -> void:
	if isl.barrier < 0 or crossed: return
	fails += 1
	events.append([Ev.FAILED, b.pos])
	if missing != isl.barrier and b.kin.passes(isl.barrier) == 0:
		missing = isl.barrier
		events.append([Ev.MISSING, isl.barrier])


# --------------------------------------------------------------------- the others in the pack

func _mark_trail(force := false, jump := false) -> void:
	if leader == null or not leader.alive(): return
	if not force and (trail.is_empty() or trail[trail.size() - 1].distance_to(leader.pos) < TRAIL): return
	trail.append(leader.pos)
	trail_jump.append(1 if jump or leader.up else 0)
	if trail.size() > 900:
		trail = trail.slice(300)
		trail_jump = trail_jump.slice(300)
		for b in beasts: b.trail = maxi(b.trail - 300, 0)


func _trail_near(p: Vector2) -> int:
	var best := trail.size() - 1
	var bd := 1e9
	for i in range(maxi(trail.size() - 420, 0), trail.size()):
		var dd := trail[i].distance_squared_to(p)
		if dd <= bd:
			bd = dd
			best = i
	return best


## What everybody has really moved this tick, and the way the leader goes, slow to turn: the bunch hangs on that and not on its nose.
func _way() -> void:
	for b in beasts:
		var d := b.pos - b.was
		b.moved = b.vel if d.length_squared() > 0.09 else b.moved.lerp(d / DT, 0.18)
	if leader == null: return
	if _flow_of != leader.id:
		_flow_of = leader.id
		_flow = leader.moved
		_heading = leader.yaw
	_flow = _flow.lerp(leader.moved, 0.10)
	if _flow.length() > 0.25: _heading = lerp_angle(_heading, atan2(-_flow.x, -_flow.y), 1.0 - exp(-2.6 * DT))


func _follow(b: Beast) -> void:
	b.t += DT
	b.cool = maxf(b.cool - DT, 0.0)
	b.mind_t = maxf(b.mind_t - DT, 0.0)
	b.fear = maxf(b.fear - DT * 0.25, 0.0)
	match b.do:
		Do.OLD: return
		Do.HELD:
			if b.t > 0.0: b.do = Do.GO
			return
		Do.TUMBLE:
			if b.t > 0.8 and not b.up: b.do = Do.GO
			return
		Do.POUNCE:
			_pounce(b)
			return
		Do.EAT:
			if leader.pos.distance_to(b.pos) > 5.5 or b.fear > 0.6 or not _eat(b): b.do = Do.GO
			return
	if isl.barrier == Kin.WINGS and b.up and _can_cross(b.kin):
		b.glide = b.vy < 0.6 and b.kin.step(Kin.WINGS) >= 2
		return
	if (_tick + b.id) % 3 == 0: _follow_think(b)
	b.brisk = false
	if b.do == Do.GO: _steer(b, b.want)


## What a follower does next. Sets `want`, or starts a pounce or a meal.
func _follow_think(b: Beast) -> void:
	var duck: bool = b.kin.knows(Kin.DUCK) and beat.kind == "gust" and float(beat.t) > -0.5
	b.crouch = lerpf(b.crouch, 1.0 if duck else (leader.crouch if leader.pos.distance_to(b.pos) < 4.0 else 0.0), 0.3)
	var young := b.young()
	# the young: a grown one is where it is safe
	var anchor := leader
	if young:
		var bd := 1e9
		for m in _pack:
			if m == b or m.young() or not m.alive(): continue
			var d := m.pos.distance_squared_to(b.pos)
			if d < bd:
				bd = d
				anchor = m
	if not young:
		# a hunter after a young one, or one close by
		if b.cool <= 0.0:
			for q in _hunters:
				if not q.alive(): continue
				var dd := q.pos.distance_to(b.pos)
				var prey := get_beast(q.prey) if q.mind == Mind.RUSH else null
				if (prey and prey.role == Role.PACK and prey.young() and dd < 2.5) or (b.fear < 0.3 and dd < 1.4 and b.kin.step(Kin.MOUTH) >= 1):
					b.prey = q.id
					b.mind_t = 2.0
					break
		# after the same prey as the leader
		if b.prey >= 0 and b.mind_t > 0.0:
			var q := get_beast(b.prey)
			if q and q.alive() and q.pos.distance_to(leader.pos) < 7.0:
				var to := q.pos - b.pos
				if to.length() < 1.3 and b.cool <= 0.0: _start_pounce(b, q)
				else:
					# clever ones come from two sides
					if b.kin.knows(Kin.FLANK) and to.length() > 1.8: to = to.rotated(0.7 if b.rank % 2 == 0 else -0.7)
					b.want = to.normalized() * b.kin.run
				return
			b.prey = -1
	# something to eat on the way
	var starving := b.food < 0.35
	# out of puff in the water: the nearest shore
	if b.swims and b.breath < 0.25:
		b.want = (isl.sea.place(b.pos, -0.8) - b.pos).normalized() * b.kin.speed
		return
	if b.food < 0.8 and b.cool <= 0.0 and b.fear < 0.5 and (starving or leader.vel.length() < 1.0 and b.pos.distance_to(leader.pos) < 4.5) and not in_band(b.pos):
		var s := _bush_near(b, 4.5 if starving else 2.6)
		if s >= 0 and isl.side_of(isl.food[s]) != isl.side_of(b.pos): s = -1
		# not into a hunter's larder on their own: only starving, or because you are in there
		if s >= 0 and _home_food[s] >= 0 and b.food > 0.2 and int(homes[_home_food[s]].id) >= 0 and home_at(leader.pos) != _home_food[s]: s = -1
		if s >= 0 and can_eat(b.kin, s):
			if b.pos.distance_to(isl.food[s]) < 0.85:
				b.do = Do.EAT
				b.spot = s
				b.t = _r.randf() * 0.3
				return
			b.want = (isl.food[s] - b.pos).normalized() * b.kin.speed
			return
		for i in meats.size():
			if meats[i].left > 0 and meats[i].p.distance_to(b.pos) < 3.0:
				if meats[i].p.distance_to(b.pos) < 0.7:
					b.do = Do.EAT
					b.spot = 1000 + i
					b.t = 0.0
				else: b.want = (meats[i].p - b.pos).normalized() * b.kin.speed
				return
	if depth(b.pos) > 0.3 and not _wades(b.kin) and depth(leader.pos) < 0.1:
		b.want = (leader.pos - b.pos).normalized() * b.kin.run
		b.sink = minf(b.sink, 0.6)
		return
	# who cannot get through waits in front of it
	var shy := not can_pass(b.kin) and not (by_sea and _finned(b.kin)) and isl.side_of(b.pos) < 1 and isl.side_of(leader.pos) >= 0
	var in_front := isl.band_x(b.pos.y) - Island.BAND_HALF[isl.barrier]
	if shy and b.pos.x > in_front - 0.8:
		b.want = Vector2(-b.kin.speed, 0.0) if b.pos.x > in_front - 0.3 else Vector2.ZERO
		return
	var canyon := isl.barrier == Kin.WINGS
	if canyon and isl.side_of(b.pos) < 1 and leader.pos.x > isl.band_x(leader.pos.y) + Island.BAND_HALF[Kin.WINGS] and _can_cross(b.kin):
		_cross_crack(b)
		return
	if trail.is_empty():
		b.want = Vector2.ZERO
		return
	b.trail = clampi(b.trail, 0, trail.size() - 1)
	var last := trail.size() - 1
	var slot := maxi(last - int((0.68 + 0.30 * b.rank) / TRAIL), 0)
	# the leader has arrived: no keeping of places
	if leader.pos.distance_to(isl.goal) < 1.5: slot = last
	var to := Vector2.ZERO
	var gap := b.pos.distance_to(leader.pos)
	var v := 0.0
	if young and anchor != leader and b.pos.distance_to(anchor.pos) < 6.0:
		var back := Vector2(sin(anchor.yaw), cos(anchor.yaw))
		var goal := _reachable(b, anchor.pos + back * (0.15 if b.fear > 0.5 else 0.5))
		to = _keep_up(b, goal, anchor.moved)
		v = to.length()
	# close and in the open: a loose bunch behind and beside the leader. Else: walk where the leader walked
	elif gap < 3.2 and not in_band(b.pos) and not in_band(leader.pos) and depth(leader.pos) < 0.05 and not b.swims and not leader.swims:
		b.trail = last
		var a := _heading + PI + ((b.rank % 2) * 2 - 1) * (0.55 + 0.30 * (b.rank % 5)) * (1.0 if b.rank > 0 else 0.0)
		var goal := leader.pos + Vector2(-sin(a), -cos(a)) * (0.76 + 0.26 * (b.rank / 2))
		goal += Vector2(sin(time * 0.31 + b.id * 1.7), cos(time * 0.23 + b.id * 2.3)) * 0.10        # nobody keeps a place to the centimetre
		if _flow.length() < 0.2: goal = leader.pos + (b.pos - leader.pos).normalized() * clampf(gap, 0.6 + 0.12 * b.rank, 1.0 + 0.16 * b.rank)
		if young and b.fear > 0.5: goal = leader.pos + Vector2(sin(leader.yaw), cos(leader.yaw)) * 0.15
		# at the far nest they all come in, however far back their place in the bunch is
		if leader.pos.distance_to(isl.goal) < 1.5: goal = isl.goal + (b.pos - isl.goal).limit_length(1.2)
		to = _keep_up(b, _reachable(b, goal), _flow)
		v = to.length()
	else:
		if gap > 4.5 and b.pos.distance_to(trail[b.trail]) > 2.4: b.trail = _trail_near(b.pos)
		while b.trail < slot and b.pos.distance_to(_reachable(b, trail[b.trail])) < 0.34: b.trail += 1
		if b.trail < slot and b.trail + 2 < trail.size() and b.pos.distance_to(_reachable(b, trail[b.trail + 2])) < 0.45: b.trail += 1
		to = _reachable(b, trail[b.trail]) - b.pos
		# as fast as the leader, and faster the further its place has gone ahead: no running up and standing still in turns
		var behind := (slot - b.trail) * TRAIL + to.length()
		v = clampf(_flow.length() + (behind - 0.25) * 1.8, 0.0, b.kin.run if behind > 0.7 else maxf(b.kin.speed, minf(_flow.length(), b.kin.run)))
		if b.trail >= slot and to.length() < 0.25: v = 0.0
		if trail_jump[b.trail] == 1 and not b.up and to.length() < 0.5 and b.breath > 0.1 and v > 0.0 and not canyon:
			_hop(b)
	if b.kin.step(Kin.WINGS) >= 2: b.glide = b.up and b.vy < 0.6
	if b.fear > 0.5 and gap < 2.0: v = maxf(v, b.kin.speed)
	if young: v = minf(v, b.kin.run * 0.85)
	if b.food < 0.12: v *= 0.72
	var dir := to.normalized() * v
	# something is in its way: round the side for a moment, this side and then the other
	if b.balk < 0.0:
		b.balk = minf(b.balk + DT * 3.0, 0.0)
		dir = dir.rotated(1.5 if int(time / 5.0) % 2 == 0 else -1.5)
	elif v > 0.6 and not b.up and b.moved.length_squared() < 0.03:
		b.balk += DT * 3.0
		if b.balk > 1.2: b.balk = -1.2
	else: b.balk = 0.0
	# what it cannot do it will not do
	if v > 0.0 and not b.up:
		var ahead := b.pos + dir.normalized() * 0.55
		if depth(ahead) > 0.35 and not _wades(b.kin) and depth(b.pos) <= 0.35: dir = Vector2.ZERO
	if (isl.barrier == Kin.FEELERS or isl.barrier == Kin.EYES) and in_band(b.pos) and (notices(b.kin) or echo > 0.0 or b.kin.knows(Kin.HOLES) or not known.is_empty()):
		for i in _pit_rows[clampi(int(b.pos.y + Island.HZ), 0, Island.NZ - 1)]:
			if not notices(b.kin) and echo <= 0.0 and not known.has(i) and not b.kin.knows(Kin.HOLES): continue
			var away := b.pos - isl.pits[i]
			if away.length() < 0.8: dir += away.normalized() * (0.8 - away.length()) * 4.0
	b.want = dir


## Whether this kind knows by itself where the holes or the snappers of this island are: with the part of that name, or a nose for snappers.
func notices(k: Kin) -> bool:
	return k.step(isl.barrier) >= 2 or (isl.barrier == Kin.FEELERS and k.step(Kin.NOSE) >= 2)


## The way to a place that moves itself: go along with it, and make up what is missing. Who has arrived beside a leader that
## stands still stays there until it is a good step off.
func _keep_up(b: Beast, goal: Vector2, flow: Vector2) -> Vector2:
	var off := goal - b.pos
	if flow.length() < 0.2:
		if b.rests and off.length() < 0.42: return Vector2.ZERO
		b.rests = off.length() < 0.12
		if b.rests: return Vector2.ZERO
		return off.normalized() * clampf(off.length() * 2.2, 0.35, b.kin.run)
	b.rests = false
	var go := flow + off * 1.7
	# a place that lies behind it: it only slows down, it does not turn round and walk back
	if go.dot(flow) < 0.25 * flow.length_squared(): go = flow * 0.25 + (go - flow * (go.dot(flow) / flow.length_squared())) * 0.6
	return go.limit_length(b.kin.run)


func _can_cross(k: Kin) -> bool:
	return k.step(Kin.WINGS) >= 2 or k.has(Kin.LEGS, false)


## Over the crack: walk to the edge, jump, keep going.
func _cross_crack(b: Beast) -> void:
	var fwd := Vector2(1.0, clampf(leader.pos.y - b.pos.y, -1.0, 1.0) * 0.2).normalized()
	b.want = fwd * b.kin.run


func _hop(b: Beast) -> void:
	if b.swims:
		if b.kin.pair(Kin.Pair.SKIM): _skim(b, Vector2(-sin(b.yaw), -cos(b.yaw)))
		return
	b.up = true
	b.vy = 5.2 if b.kin.has(Kin.LEGS, false) else b.kin.hop + 0.25 * mini(b.kin.step(Kin.LEGS), 2)
	events.append([Ev.JUMP, b.id])


# --------------------------------------------------------------------- hunters and grazers

## Crouching while it swims, with the third fins of the grazers: under the water, and the fish does not count the seconds.
static func diving(b: Beast) -> bool: return b.swims and b.crouch > 0.5 and b.kin.has(Kin.FINS, false)


func _see(b: Beast, q: Beast) -> bool:
	var r := (5.5 + 1.2 * b.kin.step(Kin.EYES)) * (1.0 + 0.35 * dark * (1.0 if b.role == Role.HUNTER else -0.6))
	if b.role == Role.HUNTER: r *= 1.0 - 0.3 * rain
	if q.role == Role.PACK and Odd.has(q.kin.odd, Odd.LOUD): r *= 1.25          # whatever is loud is found
	if q.crouch > 0.5: r *= 0.55
	if q.hidden > 0.0: r *= 0.3
	if b.role == Role.HUNTER and q.role == Role.PACK and q.kin.diet() < 0 and _grazers.any(func(g: Beast) -> bool: return g.alive() and g.pos.distance_to(q.pos) < 2.0):
		r *= 0.8                                                    # one more in the herd
	if q.kin.has(Kin.FINS, false) and depth(q.pos) > 0.2 or diving(q): r *= 0.2
	return b.pos.distance_to(q.pos) < r


func _hunt(b: Beast) -> void:
	b.t += DT
	b.cool = maxf(b.cool - DT, 0.0)
	b.mind_t -= DT
	b.food = maxf(b.food - DT * 0.006, 0.0)
	b.crouch = lerpf(b.crouch, 1.0 if b.mind == Mind.STALK else 0.0, 0.08)
	match b.do:
		Do.HELD:
			if b.t > 0.0: b.do = Do.GO
			return
		Do.TUMBLE:
			if b.t > 0.9 and not b.up: b.do = Do.GO
			return
		Do.POUNCE:
			_pounce(b)
			return
		Do.EAT:
			if not _eat(b):
				b.do = Do.GO
				b.mind = Mind.REST
				b.mind_t = 22.0
				b.want = Vector2.ZERO
			return
	if b.decoy_t > 0.0:
		b.decoy_t -= DT
		b.mind = Mind.ROAM
		b.mind_t = 2.0
		b.goal = b.decoy
		_steer(b, (b.decoy - b.pos).normalized() * b.kin.run * 0.9 if b.pos.distance_to(b.decoy) > 0.6 else Vector2.ZERO)
		return
	if (_tick + b.id) % 6 == 0: _hunt_think(b)
	if b.do != Do.GO: return
	if b.mind == Mind.RUSH and b.cool <= 0.0:
		var q := get_beast(b.prey)
		if q and q.alive() and b.pos.distance_to(q.pos) < 1.15:
			_start_pounce(b, q)
			b.cool = 1.5 if not gentle else 1.7
			return
	_steer(b, b.want)


## Hunters after the pack right now.
func _chasing() -> int:
	var n := 0
	for h in _hunters:
		if h.mind != Mind.STALK and h.mind != Mind.RUSH: continue
		var q := get_beast(h.prey)
		if q and q.role == Role.PACK: n += 1
	return n


## Whoever stands in its home is warned, then rushed until it is out. True while it is busy with that.
func _guard(b: Beast) -> bool:
	var h := homes[b.den]
	var mid: Vector2 = h.p
	var who: Beast = null
	if b.pos.distance_to(mid) < float(h.r) + 3.0:
		var best := 1e9
		for m in _pack:
			if not m.alive() or m.hidden > 0.0 or m.out >= 0.0: continue
			var r := float(h.r) * (1.25 if dark > 0.5 else 1.0) * (0.55 if m.crouch > 0.5 else 1.0)
			var d := m.pos.distance_to(mid)
			if d < r and d < best:
				best = d
				who = m
	if who == null:
		if b.mind == Mind.GUARD:
			b.mind = Mind.ROAM
			b.mind_t = 2.0
			b.prey = -1
		h.warn = 0.0
		return false
	if b.mind != Mind.GUARD:
		b.mind = Mind.GUARD
		h.warn = 2.4 if gentle else 1.6
		if float(h.calm) <= 0.0:
			h.calm = 5.0
			events.append([Ev.GROWL, b.id, who.id])
	else: h.warn = float(h.warn) - DT * 6.0
	b.prey = who.id
	var to := who.pos - b.pos
	b.want = to.normalized() * b.kin.speed * (0.35 if to.length() > 1.3 else 0.01)
	if float(h.warn) <= 0.0:
		h.warn = 0.0
		b.mind = Mind.RUSH
		b.mind_t = 5.0
		b.leash = true
		events.append([Ev.WARN, "hunter", who.kin.feel, b.id])
	return true


func _hunt_think(b: Beast) -> void:
	if b.mind != Mind.RUSH: b.leash = false
	if b.den >= 0 and b.do == Do.GO and (b.mind == Mind.ROAM or b.mind == Mind.REST or b.mind == Mind.GUARD) and _guard(b): return
	var rest_mind := b.mind == Mind.ROAM or b.mind == Mind.REST
	if rest_mind: b.hp = minf(b.hp + DT * 6.0 * 0.012, most_hp(b))
	match b.mind:
		Mind.ROAM:
			if b.mind_t <= 0.0 or b.pos.distance_to(b.goal) < 0.6:
				b.mind_t = 7.0
				b.goal = _wander(b, 6.0)
			b.want = (b.goal - b.pos).normalized() * b.kin.speed * 0.7
			if b.food < (0.5 if gentle else 0.4) + 0.35 * dark + 0.3 * float(b.id % 3 == 0) + (0.25 if _grazers.is_empty() else 0.0) and time > float(plan.get("hunt", 38.0)) + (8.0 if gentle else 0.0):
				var q := _pick_prey(b)
				if q and (q.role != Role.PACK or _chasing() < (2 if int(plan.get("index", 0)) < 3 else 3)):
					b.prey = q.id
					b.mind = Mind.STALK
					b.mind_t = 14.0
					events.append([Ev.WARN, "hunter", q.kin.feel if q.role == Role.PACK else 0.0, b.id])
		Mind.STALK:
			var q := get_beast(b.prey)
			if q == null or not q.alive() or q.do == Do.OLD or b.mind_t <= 0.0:
				b.mind = Mind.ROAM
				b.mind_t = 3.0
				return
			var dd := b.pos.distance_to(q.pos)
			# slowly, and from behind
			var back := q.pos + Vector2(sin(q.yaw), cos(q.yaw)) * 1.6
			b.want = ((back if dd > 2.4 else q.pos) - b.pos).normalized() * b.kin.speed * 0.85
			if dd < 3.0 or (q.vel.length() > 1.8 and dd < 4.5):
				b.mind = Mind.RUSH
				b.mind_t = 5.0 + dark * 2.0
		Mind.RUSH:
			var q := get_beast(b.prey)
			if q == null or not q.alive() or q.do == Do.OLD or b.mind_t <= 0.0 or (q.swims and q.out > 1.6) or (q.role == Role.PACK and (sheltered(q.pos) or quiet_meal(q))):
				b.mind = Mind.REST
				b.mind_t = 13.0
				b.want = Vector2.ZERO
				return
			# it only clears its home
			if b.leash and b.den >= 0 and (q.pos.distance_to(homes[b.den].p) > HOME_R + 3.5 or b.pos.distance_to(homes[b.den].p) > HOME_R + 4.0):
				b.mind = Mind.REST
				b.mind_t = 4.0
				b.want = Vector2.ZERO
				return
			# a whole crowd makes it think twice
			var brave := 0
			for m in _pack: if m.alive() and not m.young() and m.pos.distance_to(q.pos) < 1.8: brave += 1
			if q.role == Role.PACK and brave >= (8 if dark > 0.5 else 7) and _r.randf() < DT * 4.0:
				b.mind = Mind.FLEE
				b.goal = _safe(b.pos + (b.pos - q.pos).normalized() * 7.0)
				b.mind_t = 4.0
				return
			b.want = (q.pos - b.pos).normalized() * b.kin.run * 0.98
			for i in meats.size():
				if meats[i].left > 0 and meats[i].p.distance_to(b.pos) < 0.7 and b.food < 0.6:
					b.do = Do.EAT
					b.spot = 1000 + i
					b.t = 0.0
		Mind.FLEE:
			if b.mind_t <= 0.0:
				b.mind = Mind.REST
				b.mind_t = 8.0
			b.want = (b.goal - b.pos).normalized() * b.kin.run
		_:
			if b.mind_t <= 0.0: b.mind = Mind.ROAM
			b.want = Vector2.ZERO
	if (b.mind == Mind.ROAM or b.mind == Mind.REST) and b.food < 0.75:
		for i in meats.size():
			if meats[i].left > 0 and meats[i].p.distance_to(b.pos) < 6.0:
				if meats[i].p.distance_to(b.pos) < 0.7:
					b.do = Do.EAT
					b.spot = 1000 + i
					b.t = 0.0
				else: b.want = (meats[i].p - b.pos).normalized() * b.kin.speed
				break


## Crouched over its food under a shell: hunters leave it be.
static func quiet_meal(q: Beast) -> bool: return q.do == Do.EAT and q.crouch > 0.5 and q.kin.step(Kin.SHELL) >= 2


## Who is easiest: small, alone, wounded, near.
func _pick_prey(b: Beast) -> Beast:
	var best: Beast = null
	var bs := 1e9
	var warm := false
	for n in nests: warm = warm or int(n.kind) == Site.WARM
	for list: Array[Beast] in [_pack, _grazers]:
		for q in list:
			if not q.alive() or q.swims or (list == _pack and (sheltered(q.pos) or quiet_meal(q))) or not _see(b, q) or in_band(q.pos) or isl.side_of(q.pos) != isl.side_of(b.pos): continue
			var near := 0
			for m in list:
				if m != q and absf(m.pos.x - q.pos.x) < 1.5 and absf(m.pos.y - q.pos.y) < 1.5: near += 1
			var s := b.pos.distance_to(q.pos) + 0.5 * near - (3.0 if q.young() else 0.0) - (most_hp(q) - q.hp) * 2.0 + (0.8 if q.role == Role.PACK and gentle else 0.0)
			if warm and list == _pack: s -= 2.0
			if s < bs:
				bs = s
				best = q
	return best


func _graze(b: Beast) -> void:
	b.t += DT
	b.cool = maxf(b.cool - DT, 0.0)
	b.mind_t -= DT
	b.food = maxf(b.food - DT * 0.006, 0.0)
	if b.young(): b.age = minf(b.age + DT / 60.0, 1.0)
	var think := (_tick + b.id) % 6 == 0
	match b.do:
		Do.HELD:
			if b.t > 0.0: b.do = Do.GO
			return
		Do.TUMBLE:
			if b.t > 0.7 and not b.up: b.do = Do.GO
			return
		Do.EAT:
			if think and (_scare(b) or b.spot == tasted): b.do = Do.GO
			elif not _eat(b): b.do = Do.GO
			return
	if think: _graze_think(b)
	if b.do == Do.GO: _steer(b, b.want)


func _graze_think(b: Beast) -> void:
	if b.cool <= 0.0:
		for m in _pack:
			if m.alive() and m.kin.step(Kin.SPIKES) >= 2 and m.pos.distance_to(b.pos) < 0.6:
				meats.append({"p": b.pos, "left": 1, "t": 0.0})
				events.append([Ev.MEAT, b.pos])
				b.cool = 12.0
				b.mind = Mind.FLEE
				b.mind_t = 3.0
				b.goal = _safe(b.pos + (b.pos - m.pos).normalized() * 6.0)
				break
	if b.mind != Mind.FLEE and _scare(b):
		b.want = (b.goal - b.pos).normalized() * b.kin.run
		return
	if b.mind == Mind.FLEE:
		if b.mind_t <= 0.0: b.mind = Mind.ROAM
		b.want = (b.goal - b.pos).normalized() * b.kin.run
		return
	if lure > 0.0 and leader and b.pos.distance_to(leader.pos) < 11.0 and b.pos.distance_to(leader.pos) > 1.0:
		b.want = (leader.pos - b.pos).normalized() * b.kin.speed
		return
	# it rains and nobody is hungry: the lee of a boulder
	if rain > 0.3 and b.food >= 0.75:
		var near := 8.0
		var lee := Vector2.INF
		for q in isl.boulders:
			var p := Vector2(q.x, q.y) + isl.wind_dir * (q.z + 0.35)
			if p.distance_to(b.pos) < near and dry(p) and isl.side_of(p) == isl.side_of(b.pos) and home_at(p) < 0:
				near = p.distance_to(b.pos)
				lee = p
		if lee.is_finite():
			b.want = (lee - b.pos).normalized() * b.kin.speed * 0.7 if near > 0.3 else Vector2.ZERO
			return
	if b.food < 0.75:
		var s := b.spot
		if s < 0 or s >= food_left.size() or s == tasted or food_left[s] <= 0 or not can_eat(b.kin, s) or (_home_food[s] >= 0 and int(homes[_home_food[s]].id) >= 0): s = _bush_near(b, 16.0)
		if s >= 0 and (not can_eat(b.kin, s) or isl.side_of(isl.food[s]) != isl.side_of(b.pos)): s = -1
		b.spot = s
		if s >= 0:
			if b.pos.distance_to(isl.food[s]) < 0.85:
				b.do = Do.EAT
				b.t = 0.0
				return
			b.want = (isl.food[s] - b.pos).normalized() * b.kin.speed * 0.8
			return
	if b.mind_t <= 0.0 or b.pos.distance_to(b.goal) < 0.5:
		b.mind_t = 5.0 + 4.0 * _r.randf()
		b.goal = _wander(b, 4.0)
	b.want = (b.goal - b.pos).normalized() * b.kin.speed * (0.45 if b.mind_t > 2.5 else 0.0)


## Runs from hunters always, from you once you are known to bite.
func _scare(b: Beast) -> bool:
	if lure > 0.0: return false
	var mine := 3.4 if meat_eaten > 0.0 or marks[Kin.LEGS] > 0 else 1.1
	var keen := 1.5 if b.kin.has(Kin.EYES, false) else 1.0
	for list: Array[Beast] in [_hunters, _pack]:
		for q in list:
			if not q.alive(): continue
			var near := 3.6 if q.role == Role.HUNTER else mine
			if q.role == Role.PACK and q.vel.length_squared() < 1.0: near *= 0.5
			if q.crouch > 0.5: near *= 0.55
			if q.role == Role.PACK:
				# who lives on meat is run from earlier; who lives on plants is let walk among them
				var diet := q.kin.diet()
				if diet <= -1: continue
				if diet >= 1: near *= 1.2
			near *= keen
			if absf(b.pos.x - q.pos.x) > near or absf(b.pos.y - q.pos.y) > near: continue
			if b.pos.distance_to(q.pos) < near and (q.role == Role.PACK or q.mind != Mind.REST):
				b.mind = Mind.FLEE
				b.mind_t = 2.2 + _r.randf()
				b.goal = _safe(b.pos + (b.pos - q.pos).normalized().rotated(_r.randf_range(-0.7, 0.7)) * 6.0)
				return true
	return false


func _wander(b: Beast, r: float) -> Vector2:
	for k in 12:
		var p := b.pos + Vector2.from_angle(_r.randf() * TAU) * _r.randf_range(r * 0.4, r)
		if b.den >= 0: p = b.home + Vector2.from_angle(_r.randf() * TAU) * _r.randf_range(0.5, 3.0)
		if b.role == Role.GRAZER and p.distance_to(b.home) > 9.0: p = b.home
		if b.role == Role.GRAZER and home_at(p) >= 0: continue
		if dry(p) and isl.band(p.x, p.y) < 0.1 and isl.side_of(p) == isl.side_of(b.pos): return p
	return b.home


func _safe(p: Vector2) -> Vector2:
	return p if isl.coast[isl.node_at(p.x, p.y)] > 0.8 else p * 0.55


# --------------------------------------------------------------------- bodies: ground, slopes, water, wind

func _steer(b: Beast, want: Vector2) -> void:
	if b.up:
		b.vel = b.vel.lerp(want, 1.0 - exp(-1.6 * DT)) if want.length() > 0.1 else b.vel
	else:
		var hold := 11.0
		if isl.barrier == Kin.TAIL and in_band(b.pos) and not _steady(b.kin): hold = 0.9 if b.kin.step(Kin.TAIL) == 0 else 1.2
		var turn := b.kin.turn
		b.brisk = false
		if b.swims:
			b.brisk = want.length() > b.kin.speed * 1.2
			var f := mini(_fins(b), 3)
			var share: float = [0.0, 0.50, 0.62, 0.68][f]
			want = want.limit_length(minf(b.kin.run, 2.7) * share * (1.35 if b.brisk else 1.0))
			hold = 3.0
			turn *= 0.7
		elif b.wade > 0.0:
			want *= 1.0 - 0.45 * b.wade * (0.4 if _fins(b) >= 1 else 1.0)
			hold = minf(hold, 7.0)
		if b.dash > 0.0:
			b.dash -= DT
			want = Vector2(-sin(b.yaw), -cos(b.yaw)) * b.kin.run * 2.0
		if want.length() > 0.05:
			var a := atan2(-want.x, -want.y)
			var d := wrapf(a - b.yaw, -PI, PI)
			# you turn at once; the others ease into it
			var most := turn * DT if b == leader else minf(turn, absf(d) * 7.0) * DT
			b.yaw = wrapf(b.yaw + clampf(d, -most, most), -PI, PI)
			want *= clampf(1.15 - absf(d) * 0.32, 0.35, 1.0)
		b.vel = b.vel.lerp(want, 1.0 - exp(-hold * DT))


func _body(b: Beast) -> void:
	b.hurt = maxf(b.hurt - DT * 1.6, 0.0)
	b.rim = maxf(b.rim - DT, 0.0)
	b.hidden = maxf(b.hidden - DT, 0.0)
	b.tag = maxf(b.tag - DT, 0.0)
	if b.poison > 0.0:
		b.poison -= DT
		b.hp -= 0.11 * DT
		b.hurt = maxf(b.hurt, 0.4)
		if b.hp <= 0.0:
			_die(b, "poison")
			return
	if b.role != Role.PACK:
		if not clouds.is_empty():
			for q in clouds:
				if q.p.distance_to(b.pos) < 1.8 and b.mind != Mind.FLEE:
					b.mind = Mind.FLEE
					b.mind_t = 3.0
					b.goal = b.pos + (b.pos - (q.p as Vector2)).normalized() * 6.0
					b.want = (b.goal - b.pos).normalized() * b.kin.run
	b.size = b.big if b.age >= 1.0 else lerpf(0.45, 1.0, smoothstep(0.0, 1.0, b.age)) * b.big
	var moving := b.vel.length()
	var n := isl.node_at(b.pos.x, b.pos.y)
	# the sea: how far out, how deep, on its feet or not
	var was_wet := b.wade
	var was_swimming := b.swims
	b.out = isl.sea.beyond(b.pos) if isl.coast[n] < 2.0 and isl.sea else -9.0
	b.wade = 0.0
	b.swims = false
	if b.out > -0.3 and not b.up:
		var over := Sea.depth(b.out)
		if over > 0.0:
			var stand := _stand(b)
			b.wade = clampf(over / stand, 0.0, 1.0)
			b.swims = over > stand and b.role == Role.PACK and b.do != Do.OLD and _fins(b) > 0
			if b == leader:
				if b.wade > 0.05 and was_wet <= 0.05: events.append([Ev.WADE, b.id])
				if b.swims and not was_swimming: events.append([Ev.SWIM, b.id])
	if b.swims:
		b.sea_t += DT
		var f := mini(_fins(b), 3)
		var cost: float = [0.0, 0.055, 0.035, 0.030][f]
		b.breath -= DT * cost / b.kin.lungs * (1.7 if b.brisk else 1.0) * (1.0 if b == leader else 0.75) * (1.5 if diving(b) else 1.0)
	else:
		b.sea_t = maxf(b.sea_t - DT * 2.0, 0.0)
		if b.out < -0.2 and not b.up and isl.bog[n] < 0.12: b.landed = b.pos
		if b.rim <= 0.0: b.teeter = maxf(b.teeter - DT * 0.3, 0.0)
	# breath
	var rest := 0.30 if moving < 0.2 else (0.17 if moving < b.kin.speed * 1.1 else 0.0)
	if not b.swims: b.breath = minf(b.breath + rest * DT, 1.0)
	if b.breath <= 0.0 and not b.winded:
		b.winded = true
		b.breath = 0.0
		if b == leader: events.append([Ev.GASP, b.id])
	if b.winded and b.breath > 0.4: b.winded = false
	if b.swims and b.breath <= 0.0:
		_ashore(b)
		return
	if b.role == Role.PACK and b.do != Do.OLD:
		b.food -= DT * b.kin.hunger * (0.5 if b.young() else 1.0) * (0.7 if gentle else 1.0) * 0.45 * (1.15 if season() == 4 and not b.kin.furry() else 1.0)
		if b.young():
			b.age = minf(b.age + DT / 85.0 * b.quick, 1.0)
		if not b.grown and b.age >= 1.0:
			b.grown = true
			events.append([Ev.GREW, b.id])
		if b.food <= 0.0:
			b.food = 0.0
			b.hp -= DT * 0.010
			if b.hp <= 0.0:
				_die(b, "hunger")
				return
		elif b.food > 0.5 and b.hp < b.full: b.hp = minf(b.hp + DT * 0.02, b.full)
	if b.do == Do.OLD:
		b.vel = Vector2.ZERO
		return
	# shoved over the lip by the others: it scrabbles back
	if isl.barrier == Kin.WINGS and b != leader and not b.up and b.out < -0.2 and in_band(b.pos) and ground(b.pos) < 0.8:
		var at := isl.band_x(b.pos.y)
		b.pos.x = at + (-2.0 if b.pos.x < at else 2.0)
		b.vel = Vector2.ZERO
	# wind
	var w := 0.0
	if b.out <= 0.0 and (gust > 0.05 or isl.barrier == Kin.SPIKES): w = _wind(b, n)
	if w > 0.0 and not b.up:
		b.vel += isl.wind_dir * w * 7.5 * DT
		if w > 0.75 and b.do != Do.TUMBLE and b.do != Do.HELD:
			_throw_back(b, isl.wind_dir * (2.6 + w), 1.5)
			if b == leader and in_band(b.pos) and isl.barrier == Kin.SPIKES: _fail(b)
	# slopes
	var g := Vector2(isl.gx[n], isl.gz[n]) if b.out <= 0.3 else Vector2.ZERO
	if b.up and _wall(b, g): b.vel -= g.normalized() * maxf(b.vel.dot(g.normalized()), 0.0)      # nor does anybody get up it in small jumps
	if not b.up:
		var up := g.dot(b.vel.normalized()) if moving > 0.05 else 0.0
		var climb := b.kin.climb
		# wet clay is slippery
		if wet > 0.3 and not in_band(b.pos) and g.length_squared() > 0.0625 and not _steady(b.kin):
			b.vel -= g * 3.0 * wet * DT
			climb *= 0.9
		if _wall(b, g): up = g.length() if b.vel.dot(g) > -0.05 else up      # slantwise it is as steep as straight up, and nobody stands on it
		if up > climb and not (isl.barrier == Kin.WINGS and absf(b.pos.x - isl.band_x(b.pos.y)) < 3.0):   # the lip of the crack is no wall
			var gn := g.normalized()
			b.vel -= gn * maxf(b.vel.dot(gn), 0.0)
			b.vel -= gn * 0.9
			if b == leader and isl.barrier == Kin.LEGS and in_band(b.pos):
				b.burn += DT
				if b.burn > 0.7:
					b.burn = 0.0
					_throw_back(b, -gn * 1.8, 0.8)
					_fail(b)
		elif up > 0.9 and b.kin.step(Kin.LEGS) < 2 and b.role == Role.PACK: b.vel *= 1.0 - 9.0 * DT          # hand over hand
		elif up > 0.3: b.vel *= 1.0 - minf((up - 0.3) * 1.1, 1.8) * DT * 2.0
		if isl.barrier == Kin.TAIL and in_band(b.pos) and not _steady(b.kin):
			b.vel -= g * (7.0 if b.kin.step(Kin.TAIL) == 0 else 6.0) * DT
			if b == leader and g.length_squared() > 0.09 and b.vel.dot(g.normalized()) < 0.5:
				b.burn += DT
				if b.burn > 1.0:
					b.burn = -2.0
					_fail(b)
	# water
	var deep := isl.bog[n] if b.out <= -0.1 or isl.coast[n] >= 1.2 else 0.0
	if deep > 0.12 and not b.up:
		var f := b.kin.step(Kin.FINS)
		if Odd.has(b.kin.odd, Odd.HOLLOW): f = maxi(f, 1)
		var drag: float = [2.6, 1.6, 0.3, 0.0][f] if f >= 2 or b.kin.step(Kin.LEGS) < 2 else 3.6      # on long legs: it stands, and gets on slowly
		b.vel *= 1.0 - minf(drag * deep * 1.6 * DT, 0.9)
		if f < 2 and deep > 0.4 and b.kin.step(Kin.LEGS) < 2:
			var rate: float = (0.45 if f == 0 else 0.32) * (0.8 if gentle else 1.0)
			# the lake that crosses an island is never narrow enough to run through, unless the bones are hollow
			if isl.barrier == Kin.FINS and b.role == Role.PACK and in_band(b.pos) and not Odd.has(b.kin.odd, Odd.HOLLOW): rate = 0.85 if f == 0 else 0.65
			b.sink += DT * rate
			b.vel *= 1.0 - b.sink * DT * 3.0
			if b.sink >= 0.55 and b == leader and isl.barrier == Kin.FINS and missing != Kin.FINS: _fail(b)
			if b.sink >= 1.0:
				events.append([Ev.SPLASH, b.pos])
				if b.role == Role.PACK:
					# the water spits it out where it came from, the worse for it
					b.hp -= 0.34 * (0.65 if gentle else 1.0)
					b.sink = 0.0
					b.pos = _shore(b.pos) if isl.barrier == Kin.FINS and in_band(b.pos) else b.landed
					b.vel = Vector2.ZERO
					if b.hp <= 0.0: _die(b, "sunk")
				else: _die(b, "sunk")
				return
	else: b.sink = maxf(b.sink - DT * 0.9, 0.0)
	# standing still on the ground: nothing left to work out
	if not b.up and b.vel.length_squared() < 0.0009 and isl.barrier != Kin.WINGS and isl.barrier != Kin.TAIL and (isl.pits.is_empty() or b.role != Role.PACK): return
	# the air
	if b.up:
		b.vy -= (2.4 if b.glide else 9.5) * DT
		if b.glide:
			b.vy = maxf(b.vy, -0.75)
			var f := Vector2(-sin(b.yaw), -cos(b.yaw))
			b.vel = b.vel.lerp(f * maxf(b.kin.run * 1.25, 2.2), 1.5 * DT)
			if b.kin.has(Kin.WINGS, false): b.vy = minf(b.vy + _blow(b, n) * 9.0 * DT, 2.0)
	var was := ground(b.pos)
	var to := b.pos + b.vel * DT
	to = _walls(b, to)
	var now := ground(to)
	if b.up:
		b.air = b.air + b.vy * DT - (now - was)
		if now - was > b.air + 0.55:                       # flew into a wall
			to = b.pos
			now = was
			b.vel *= -0.2
		if b.air <= 0.0:
			b.air = 0.0
			b.up = false
			b.glide = false
			events.append([Ev.LAND, b.id, -b.vy])
			b.vy = 0.0
			# no webs, and it came down where nobody can stand
			if b.role == Role.PACK and isl.sea and _fins(b) == 0 and isl.coast[isl.node_at(to.x, to.y)] < 2.0 and isl.sea.beyond(to) > _limit(b) + 0.5:
				b.pos = to
				b.out = isl.sea.beyond(to)
				_ashore(b)
				return
	elif was - now > 0.16:                                    # off an edge
		b.up = true
		b.air = was - now
		b.vy = 0.0
	b.pos = to
	if b.glide and b.role == Role.PACK: _snatch(b)
	elif not b.up: b.snatched = -1
	_kept_out(b)
	if not b.alive(): return
	_hazards(b, n)
	if b.alive() and isl.barrier == Kin.WINGS and not b.up and now < -0.45 and b.out < -0.2:
		if b.role == Role.PACK and b.kin.step(Kin.ARMS) >= 2:      # hands on the edge: back up on the side it came from, no harm done
			events.append([Ev.GRAB, b.id, 3])
			b.pos = Vector2(isl.band_x(b.pos.y) - 2.6, b.pos.y)
			b.vel = Vector2.ZERO
			if b == leader:
				crossed = false
				_wait_old = 0.0
			return
		events.append([Ev.FELL, b.id, b.pos])
		if b == leader:
			b.hp -= 0.3
			_fail(b)
			b.pos = Vector2(isl.band_x(b.pos.y) - 2.6, b.pos.y)
			b.vel = Vector2.ZERO
			crossed = false
			_wait_old = 0.0
			if b.hp <= 0.0: _die(b, "fell")
		else: _die(b, "fell")


## How hard the air moves where this one is: the gust, or the storm band, out of the lee. Its own grip has nothing to do with it.
func _blow(b: Beast, n: int) -> float:
	var blow := isl.gale[n]
	var k := gust
	if isl.barrier == Kin.SPIKES and in_band(b.pos): k = maxf(k, 0.82 + 0.18 * sin(time * 2.1 + b.pos.y))
	if k < 0.05 or blow < 0.05: return 0.0
	if isl.lee[n] > b.kin.tall * (0.5 if b.crouch > 0.5 else 1.0): blow *= 0.25
	return k * blow


## Wings take high fruit on the way past.
func _snatch(b: Beast) -> void:
	if b.food >= 0.98 or b.kin.step(Kin.WINGS) < 2: return
	for i in isl.food.size():
		if isl.food_kind[i] != 1 or food_left[i] <= 0 or i == b.snatched or isl.food[i].distance_to(b.pos) > 0.9: continue
		food_left[i] -= 1
		food_grow[i] = 0.0
		b.snatched = i
		_fill(b, 0.30 * b.kin.worth(false))
		events.append([Ev.ATE, b.id, isl.food[i], 1])
		return


func _wind(b: Beast, n: int) -> float:
	var push := _blow(b, n)
	if push <= 0.0 or (b.crouch > 0.5 and b.kin.step(Kin.SHELL) >= 2): return 0.0            # under the shell it goes over them
	return maxf(push * 1.05 - b.kin.grip - 0.42 * b.crouch - (0.25 if Odd.has(b.kin.odd, Odd.STICKY) else 0.0), 0.0)


func _shore(p: Vector2) -> Vector2:
	for k in 60:
		p.x -= 0.25
		if depth(p) < 0.05: return p - Vector2(0.4, 0)
	return isl.nest


## Out of breath: the sea puts it back where it last stood, the worse for it.
func _ashore(b: Beast) -> void:
	b.hp -= 0.34 * (0.65 if gentle else 1.0)
	b.hurt = 1.0
	events.append([Ev.ASHORE, b.id, b.pos, b.landed])
	b.pos = b.landed
	b.vel = Vector2.ZERO
	b.do = Do.GO
	b.up = false
	b.air = 0.0
	b.vy = 0.0
	b.breath = 0.2
	b.winded = true
	b.swims = false
	b.wade = 0.0
	b.out = -9.0
	if b.hp <= 0.0: _die(b, "sunk")
	elif b == leader: _mark_trail(true)


## Stones, bushes and the coast push back.
func _walls(b: Beast, to: Vector2) -> Vector2:
	var r := 0.17 * b.size * pow(b.kin.bulk, 0.3)
	for i in _rock_cols[clampi(int(to.x + Island.HX), 0, Island.NX - 1)]:
		var q := isl.boulders[i]
		var d := to - Vector2(q.x, q.y)
		var m := q.z * 0.86 + r
		if absf(d.x) < m and absf(d.y) < m and d.length() < m and b.air < q.z * 1.1: to = Vector2(q.x, q.y) + d.normalized() * m
	if not wall_at.is_empty():
		for i in _wall_rows[clampi(int(to.y + Island.HZ), 0, Island.NZ - 1)]:
			if wall_hp[i] <= 0.0 or b.stone == i: continue
			var d := to - wall_at[i]
			if absf(d.x) > 0.8 or absf(d.y) > 0.8: continue
			var m := 0.47 + r
			if isl.barrier == Kin.MOUTH and b.kin.step(Kin.SHELL) >= 2:       # straight through, but the thorns hold on to it
				if d.length() < m:
					to = b.pos + (to - b.pos) * 0.28
					if b == leader and _tick % 26 == 0: events.append([Ev.CHEW, wall_at[i], i])
				continue
			if d.length() < m and b.air < 0.75:
				to = wall_at[i] + d.normalized() * m
				if b == leader and b.vel.length() > 0.6:
					b.burn += DT
					if b.dash > 0.0 and isl.barrier == Kin.ARMS and b.kin.has(Kin.SHELL, true):
						wall_hp[i] = 0.0
						events.append([Ev.GAP, wall_at[i], i])
					elif b.burn > 0.8:
						b.burn = 0.0
						if missing < 0: _fail(b)
	var n := isl.node_at(to.x, to.y)
	if isl.sea and isl.coast[n] < 2.0:
		# the rocks in the water are as solid as boulders
		if b.out > -1.2 and b.air < 0.75:
			for i in _sea_cols[clampi(int(to.x + Island.HX), 0, Island.NX - 1)]:
				var q := isl.sea.rocks[i]
				var d := to - Vector2(q.x, q.y)
				var m := q.z * 0.86 + r
				if absf(d.x) < m and absf(d.y) < m and d.length() < m: to = Vector2(q.x, q.y) + d.normalized() * m
		# and there is only so far out: one slides along
		var out := isl.sea.beyond(to)
		var lim := _limit(b)
		if out > lim:
			to = isl.sea.place(to, maxf(lim, minf(out, b.out - 0.02)))
			var way := to.normalized()
			b.vel -= way * maxf(b.vel.dot(way), 0.0)
	if b.role == Role.GRAZER:
		for h in homes:
			if int(h.id) < 0: continue
			var mid: Vector2 = h.p
			var near := to.distance_to(mid)
			if near < float(h.r):
				var had := minf(b.pos.distance_to(mid), float(h.r))
				if near < had: to = mid + (to - mid).normalized() * had
	if isl.barrier == Kin.WINGS and b != leader and not b.up and b.out < -0.2 and ground(to) < (1.1 if b.role == Role.PACK and _can_cross(b.kin) and absf(to.x - isl.band_x(to.y)) < 2.2 else -0.35):
		# nobody but you walks into the crack: it jumps across or it stays
		if b.role == Role.PACK and _can_cross(b.kin) and absf(b.vel.x) > 0.3 and ground(b.pos) >= 0.8:
			_hop(b)
			b.vel = Vector2(signf(b.vel.x), 0.0) * b.kin.run * 1.3
			b.yaw = -signf(b.vel.x) * PI * 0.5
		else:
			if ground(to) < -0.35:
				to = b.pos
				b.vel = Vector2.ZERO
	# whoever has the part for the holes or the snappers keeps off their rim; only the one you steer can be steered into them
	if b != leader and b.role == Role.PACK and not b.up and not isl.pits.is_empty() and in_band(to) and b.kin.passes(isl.barrier) > 0:
		for i in _pit_rows[clampi(int(to.y + Island.HZ), 0, Island.NZ - 1)]:
			var d := to - isl.pits[i]
			if d.length() < 0.5: to = isl.pits[i] + (d.normalized() if d.length() > 0.01 else Vector2(1, 0)) * 0.5
	# nor into water it would drown in
	if b != leader and not b.up and b.out < -0.2 and isl.bog[isl.node_at(to.x, to.y)] > 0.35 and isl.bog[isl.node_at(b.pos.x, b.pos.y)] <= 0.35 and not _wades(b.kin) and not Odd.has(b.kin.odd, Odd.HOLLOW):
		to = b.pos
		b.vel = Vector2.ZERO
	# nobody walks into the watcher: one slides round it
	if watch_off(to): to = isl.stalker + (to - isl.stalker).normalized() * 1.26
	return to


func watch_off(p: Vector2) -> bool:
	return isl.watcher and p.distance_to(isl.stalker) < 1.25


func _hazards(b: Beast, _n: int) -> void:
	if b.up or isl.pits.is_empty() or not in_band(b.pos) or b.role != Role.PACK: return
	for i in _pit_rows[clampi(int(b.pos.y + Island.HZ), 0, Island.NZ - 1)]:
		var dd := isl.pits[i].distance_to(b.pos)
		# with the part it sways on the rim first: a third of a second to steer away
		if b == leader and dd < 0.42 and b.kin.passes(isl.barrier) > 0:
			if b.rim <= 0.0: events.append([Ev.TEETER, b.id, isl.pits[i]])
			b.rim = 0.15
			if b.teeter < 0.35:
				b.teeter += DT
				b.pos = isl.pits[i] + ((b.pos - isl.pits[i]).normalized() if dd > 0.01 else Vector2(-1, 0)) * 0.42
				b.vel *= 0.5
				return
		if isl.barrier == Kin.EYES:
			if dd < 0.36:
				known[i] = true
				events.append([Ev.FELL, b.id, isl.pits[i]])
				# leader and follower alike: it loses a third and climbs out on the near side
				b.hp -= 0.34
				b.teeter = 0.0
				if b == leader: _fail(b)
				b.pos = Vector2(isl.band_x(b.pos.y) - 4.8, b.pos.y)
				b.vel = Vector2.ZERO
				if b.hp <= 0.0: _die(b, "fell")
				return
		elif dd < 0.42 and b.cool <= 0.0 and b.hidden <= 0.0:
			events.append([Ev.SNAP, i, isl.pits[i]])
			known[i] = true
			b.cool = 1.2
			_throw_back(b, (Vector2(-1, 0) + (b.pos - isl.pits[i]).normalized()).normalized() * 2.6, 2.2)
			_harm(b, 0.55, null, "snapper")
			if b == leader: _fail(b)
			return


func _crowd() -> void:
	var n := _sweep.size()
	for i in range(1, n):
		var a := _sweep[i]
		var x := a.pos.x
		var j := i - 1
		while j >= 0 and _sweep[j].pos.x > x:
			_sweep[j + 1] = _sweep[j]
			j -= 1
		_sweep[j + 1] = a
	for i in n - 1:
		var a := _sweep[i]
		var j := i + 1
		var limit := a.pos.x + 0.5
		while j < n:
			var b := _sweep[j]
			if b.pos.x > limit: break
			j += 1
			var d := b.pos - a.pos
			if absf(d.y) > 0.5 or a.do == Do.HELD or a.do == Do.DEAD or b.do == Do.HELD or b.do == Do.DEAD: continue
			var m := 0.19 * (a.size + b.size)
			var l := d.length()
			if l < m and l > 0.001 and absf(a.air - b.air) < 0.4:
				var push := d / l * (m - l) * 0.22
				if a != leader: a.pos -= push
				if b != leader: b.pos += push


# --------------------------------------------------------------------- weather, the bird, the stare

func _weather() -> void:
	bird.stay_away = maxf(float(bird.stay_away) - DT, 0.0)
	gust = maxf(gust - DT * 0.9, 0.0) if beat.kind != "gust" or float(beat.t) < 0.0 else gust
	if beat.kind == "":
		if time > _next_beat:
			var kinds: Array[String] = []
			if isl.windy: kinds.append("gust")
			if bool(plan.get("bird", false)) and bird.stay_away <= 0.0 and int(bird.state) == 0: kinds.append("bird")
			if kinds.is_empty():
				_next_beat = time + 30.0
				return
			beat.kind = kinds[_r.randi_range(0, kinds.size() - 1)]
			beat.warn = 1.2 + (leader.kin.feel if leader else 2.0)
			beat.t = -beat.warn
			events.append([Ev.WARN, beat.kind, beat.warn, -1])
			if beat.kind == "bird":
				var q := _pack_middle()
				bird.state = 1
				bird.p = q + Vector2.from_angle(_r.randf() * TAU) * 9.0
				bird.t = 0.0
		return
	beat.t = float(beat.t) + DT
	if beat.kind == "gust":
		if beat.t >= 0.0:
			if gust <= 0.0: events.append([Ev.GUST])
			gust = sin(PI * clampf(beat.t / 3.4, 0.0, 1.0)) * 1.0
			if beat.t > 3.4: _calm()
	elif beat.kind == "bird": _bird()


func _calm() -> void:
	beat.kind = ""
	gust = 0.0
	_next_beat = time + _r.randf_range(26.0, 48.0) * (1.4 if gentle else 1.0) * (0.75 if season() == 2 else 1.0)


## The big fish. It takes whoever swims too far out, or too long, and it shows itself first.
func _fish() -> void:
	var sea := isl.sea
	if sea == null: return
	fish.full = maxf(float(fish.full) - DT, 0.0)
	var state := int(fish.state)
	var wait := FISH_WAIT[season()] + (3.0 if gentle else 0.0)
	var most := 0.0
	var who: Beast = null
	for m in _pack:
		if not m.alive() or m.do == Do.OLD or not (m.swims or (m.up and m.air < 1.3 and m.out > 3.0)): continue
		var far := clampf((m.out - 4.5) / 7.0, 0.0, 1.0)
		var long := 0.0 if float(fish.full) > 0.0 or diving(m) else m.sea_t / wait
		var v := maxf(maxf(far, long), 0.001)
		if v > most:
			most = v
			who = m
	fish.near = move_toward(float(fish.near), minf(most, 1.0), 1.2 * DT)
	if state == 0 and most <= 0.45: return
	fish.t = float(fish.t) + DT
	_fish_since += DT
	var p: Vector2 = fish.p
	var was := p
	match state:
		0:
			p = sea.place(who.pos, maxf(who.out + 5.0, 3.4))
			was = p
			_fish_since = 0.0
			_fish_state(1, p)
		1:
			if who:
				var target := sea.place(who.pos + who.pos.normalized() * 2.4, maxf(who.out + 2.4, 3.2))
				p = p.move_toward(target, 2.4 * DT)
			if most > 0.72:
				_fish_round = (p - who.pos).angle()
				_fish_state(2, p)
			elif most < 0.25: _fish_state(4, p)
		2:
			if who:
				_fish_round += 1.4 * DT
				var target := who.pos + Vector2.from_angle(_fish_round) * 2.0
				if sea.beyond(target) < 3.2: target = sea.place(target, 3.2)
				p = p.move_toward(target, 2.8 * DT)
			if most >= 1.0 and float(fish.t) >= 1.5 and _fish_since >= 3.0:
				p = who.pos + who.vel * 0.35
				p = sea.place(p, clampf(sea.beyond(p), 3.4, Sea.OUT))
				fish.id = who.id
				_fish_state(3, p)
			elif most < 0.55: _fish_state(1, p)
		3:
			if float(fish.t) >= FISH_BITE:
				for m: Beast in _pack.duplicate():
					if not m.alive() or m.do == Do.OLD or m.pos.distance_to(p) > FISH_JAW or m.out <= 0.3 or m.air >= 1.3: continue
					events.append([Ev.EATEN, m.id, m.pos])
					_die(m, "fish")
				fish.full = 25.0
				_fish_state(4, p)
		4:
			if float(fish.t) >= 3.0:
				fish.state = 0
				fish.id = -1
	if int(fish.state) != 3 and state != 3 and sea.beyond(p) < 3.2: p = sea.place(p, 3.2)
	if p.distance_squared_to(was) > 0.000001: fish.dir = atan2(-(p.x - was.x), -(p.y - was.y))
	fish.p = p


func _fish_state(state: int, p: Vector2) -> void:
	fish.state = state
	fish.t = 0.0
	fish.p = p
	if state < 4: events.append([Ev.FISH, state, p])


func _pack_middle() -> Vector2:
	return leader.pos if leader else isl.nest


func _bird() -> void:
	bird.t = float(bird.t) + DT
	match int(bird.state):
		1:
			# the shadow slides over the land and picks somebody: the last, the smallest
			var q := get_beast(bird.id)
			if q == null or not q.alive():
				var bs := -1e9
				for m in pack():
					var s := m.pos.distance_to(leader.pos) + (2.5 if m.young() else 0.0) + _r.randf() - (1.5 if m == leader else 0.0)
					if m.do != Do.OLD and s > bs:
						bs = s
						bird.id = m.id
				return
			var to: Vector2 = q.pos - bird.p
			bird.p += to.normalized() * minf(to.length(), (2.0 + 1.5 * minf(bird.t, 3.0)) * DT)
			bird.dir = lerp_angle(bird.dir, atan2(-to.x, -to.y), 0.05)
			if beat.t >= 0.0 and to.length() < 0.5:
				bird.state = 2
				bird.t = 0.0
				events.append([Ev.BIRD, bird.p])
		2:
			if bird.t > 0.62:
				bird.state = 3
				bird.t = 0.0
				for m in pack():
					if m.pos.distance_to(bird.p) > 0.62 or m.hidden > 0.0 or m.air > 1.2 or sheltered(m.pos): continue
					if m.kin.step(Kin.SPIKES) >= 2:
						events.append([Ev.TOOK, m.id, false])
						_harm(m, 0.2, null, "bird")
						bird.stay_away = 60.0
						break
					if m == leader or m.kin.step(Kin.SHELL) >= 2:
						_harm(m, 0.5, null, "bird")
						_throw_back(m, Vector2.from_angle(_r.randf() * TAU) * 1.6, 3.0)
						events.append([Ev.TOOK, m.id, false])
						break
					events.append([Ev.TOOK, m.id, true])
					_die(m, "bird")
					break
		3:
			if bird.t > 1.6:
				bird.state = 0
				bird.id = -1
				_calm()


func _stare() -> void:
	if not isl.watcher: return
	_gaze_t += DT
	var sweep := isl.stalker_face + sin(_gaze_t * 0.42) * Island.GAZE_SECTOR * 0.8
	# whoever sets out across is noticed
	if leader and leader.alive() and isl.side_of(leader.pos) >= 0 and _seen(leader): gaze_on = leader.id
	var on := get_beast(gaze_on)
	if on and on.alive() and _seen(on):
		var to := on.pos - isl.stalker
		gaze = lerp_angle(gaze, atan2(to.y, to.x), 0.09)
	else:
		gaze_on = -1
		gaze = lerp_angle(gaze, sweep, 0.03)
	for b in beasts:
		# it watches the barrier and what is behind it, not your supper
		if b.role == Role.HUNTER or b.do == Do.OLD or not b.alive() or isl.side_of(b.pos) < 0: continue
		var to := b.pos - isl.stalker
		var off := absf(wrapf(atan2(to.y, to.x) - gaze, -PI, PI))
		if off < 0.16 and _seen(b):
			if gaze_on < 0 or b == leader: gaze_on = b.id
			var hot := 0.62 * b.kin.burn * (0.5 if Odd.has(b.kin.odd, Odd.DULL) else 1.0) * (0.7 if gentle else 1.0)
			b.hp -= hot * DT
			b.hurt = maxf(b.hurt, 0.5)
			b.fear = 1.0
			if b == leader and fmod(time, 0.5) < DT: events.append([Ev.BURN, b.id])
			if b.role == Role.PACK and missing != Kin.SHELL and b.kin.passes(Kin.SHELL) == 0 and b.hp < 0.55 * b.full: _fail(b)
			if b.hp <= 0.0:
				if leader and leader.kin.passes(Kin.SHELL) == 0: _fail(b)
				_die(b, "stare")


func _seen(b: Beast) -> bool:
	if b.hidden > 0.0: return false
	var n := isl.node_at(b.pos.x, b.pos.y)
	return isl.hide[n] < b.kin.tall * (0.45 if b.crouch > 0.5 else 1.0) * b.size and isl.hide[n] < 90.0


# --------------------------------------------------------------------- things, eggs, love

func _carried() -> void:
	for i in things.size():
		var q := things[i]
		var by: int = q.by
		if by >= 0:
			var b := get_beast(by)
			if b and b.alive(): q.p = b.pos + Vector2(-sin(b.yaw), -cos(b.yaw)) * 0.24
			else: q.by = -1
		elif by <= -2:
			q.z += q.vz * DT
			q.vz -= 12.0 * DT
			q.p += q.v * DT
			for b in beasts:
				if b.alive() and b.role != Role.PACK and b.pos.distance_to(q.p) < 0.42 and q.z < 0.8:
					events.append([Ev.HIT, b.pos])
					_harm(b, float(q.get("harm", 0.55)), get_beast(-2 - by), "stone")
					if b.alive(): _throw_back(b, (q.v as Vector2).normalized() * 1.6, 1.0)
					q.by = -1
					break
			if q.z <= 0.0 or int(q.by) == -1:
				q.z = 0.0
				q.by = -1
				events.append([Ev.HIT, q.p])
	for i in range(spikes.size() - 1, -1, -1):
		var q := spikes[i]
		q.z += q.vz * DT
		q.vz -= 12.0 * DT
		q.p += q.v * DT
		var done: bool = q.z <= 0.0
		for b in beasts:
			if b.alive() and b.role != Role.PACK and b.pos.distance_to(q.p) < 0.42 and q.z < 0.9:
				events.append([Ev.HIT, b.pos])
				_harm(b, 0.35, get_beast(int(q.by)), "stone")
				done = true
				break
		if done: spikes.remove_at(i)
	if leader and leader.alive() and leader.stone >= 0:
		var k := leader.stone
		var f := Vector2(-sin(leader.yaw), -cos(leader.yaw))
		wall_at[k] = wall_at[k].lerp(leader.pos + f * 0.72, 0.25) if leader.vel.length() > 0.2 else wall_at[k]
		if _tick % 6 == 0: _wall_rows = _rows(wall_at)


func _eggs() -> void:
	for i in range(eggs.size() - 1, -1, -1):
		eggs[i].t -= DT
		if eggs[i].t > 0.0: continue
		var b := _add(Role.PACK, eggs[i].kin, eggs[i].p)
		b.age = 0.0
		b.grown = false
		b.food = 0.6
		b.rank = pack().size() - 1
		b.big = eggs[i].big
		b.full *= float(eggs[i].tough)
		b.hp = b.full
		b.quick = eggs[i].quick
		b.trail = maxi(trail.size() - 1, 0)
		events.append([Ev.BORN, b.id])
		eggs.remove_at(i)
		if leader == null or not leader.alive(): _make_leader(b, "born")


func _love() -> void:
	var fed := 0
	for b in _pack:
		if b.alive() and b.food > 0.55 and b.fear < 0.3: fed += 1
	var rate := HEART_RATE * (clampi(fed, 2, 6) if fed > 0 else 0) * (1.35 if gentle else 1.0)
	if leader and leader.kin.has(Kin.FEELERS, false): rate *= 1.6
	for n in nests: if int(n.kind) == Site.BERRIES: rate *= 1.5
	if dark > 0.5: rate *= 0.6
	var was := int(hearts)
	hearts = minf(hearts + rate * DT * 6.0, 30.0)
	if int(hearts) > was and not _pack.is_empty():
		var m := _pack[_r.randi_range(0, _pack.size() - 1)]
		events.append([Ev.HEART, m.id])


## The next generation: eggs of a new kin at this nest. The old ones stay as they are.
## `how`: STRONG or MANY, or [] for young like everybody.
func breed(k: Kin, count: int, how: Array = []) -> void:
	hearts -= price_brood() - (1.0 if how == STRONG else 0.0)
	kins.append(k)
	var i := maxi(near_nest(), 0)
	home_nest = i
	var c: Vector2 = nests[i].p
	var quick: float = (how[3] if not how.is_empty() else 1.0) * (1.9 if int(nests[i].kind) == Site.WARM else 1.0)
	for n in count:
		eggs.append({"p": c + Vector2.from_angle(n * (2.1 if count < 4 else TAU / count) + 0.4) * (0.30 if count < 4 else 0.36), "t": 3.0 + 0.7 * n, "kin": k,
			"big": how[1] if not how.is_empty() else 1.0, "tough": how[2] if not how.is_empty() else 1.0, "quick": quick})
	events.append([Ev.EGGS, c, count])
	events.append([Ev.BRED])


## Everybody is dead: hatch again at the last nest. False when there is nothing left to hatch from.
func again() -> bool:
	# gentle: two free tries and cheap ones after. Else one, and then it costs as much as a nest
	var price := 2.0 if gentle else price_nest()
	paid = 0.0
	if free_hatch > (0 if gentle else 1): free_hatch -= 1
	elif hearts >= price:
		hearts -= price
		paid = price
	else: return false
	over = ""
	fish.state = 0
	fish.near = 0.0
	var c: Vector2 = nests[home_nest].p
	# whoever ate the last pack has had its fill
	for h in _hunters:
		h.mind = Mind.REST
		h.mind_t = 30.0
		h.leash = false
		h.want = Vector2.ZERO
		# and none of them is left standing at the nest
		if h.alive() and h.pos.distance_to(c) < 8.0:
			h.pos = _safe(c + ((h.pos - c).normalized() if h.pos.distance_to(c) > 0.1 else Vector2(0, 1)) * 9.0)
			h.goal = h.pos
			h.do = Do.GO
	var k := kins[kins.size() - 1]
	for n in 3:
		var b := _add(Role.PACK, k, c + Vector2.from_angle(n * 2.1) * 0.35)
		b.rank = n
		b.food = 0.65
		if n == 0: _make_leader(b, "again")
	_index()
	return true


## You became the young: the ones of older generations that cannot pass sit down for good.
func lead_young(b: Beast) -> void:
	_make_leader(b, "grew")


## The answer of a rival to what you did most. Returns the family it has grown, or -1.
func answer(k: Kin, hunts: bool, r: RandomNumberGenerator) -> int:
	var you := kins[kins.size() - 1]
	var want: Array[int] = []
	# what they have no reason for, in any order
	want.assign([Kin.EYES, Kin.LEGS, Kin.MOUTH, Kin.TAIL, Kin.EARS, Kin.NOSE] if hunts else [Kin.LEGS, Kin.EYES, Kin.EARS, Kin.SHELL, Kin.TAIL, Kin.FINS])
	for i in range(want.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var q := want[i]
		want[i] = want[j]
		want[j] = q
	# what you did and what you grew, the loudest reason last so it goes first
	var why: Array[int] = []
	if hunts:
		if you.step(Kin.WINGS) >= 2: why.append(Kin.EYES)
		if you.step(Kin.FEELERS) >= 2 or you.step(Kin.GLANDS) >= 1: why.append(Kin.FEELERS)
		if you.step(Kin.LEGS) >= 2: why.append(Kin.LEGS)
		if you.step(Kin.SPIKES) >= 2: why.append(Kin.ARMS)
		if marks[Kin.SPIKES] > 3: why.append(Kin.SHELL)
		if you.step(Kin.SHELL) >= 2: why.append(Kin.MOUTH)
		if marks[Kin.MOUTH] > 1: why.append(Kin.EARS)
	else:
		if you.step(Kin.ARMS) >= 1: why.append(Kin.WINGS)
		if you.step(Kin.EYES) >= 2: why.append(Kin.FEELERS)
		if marks[Kin.LEGS] > 2: why.append(Kin.LEGS if k.step(Kin.LEGS) < 2 else Kin.SHELL)
		if meat_eaten > 6.0: why.append(Kin.SPIKES)
	for g in why:
		want.erase(g)
		want.push_front(g)
	for g in want:
		if k.step(g) < 3 and g != k.null_gene and r.randf() < 0.75:
			k.set_step(g, k.step(g) + 1)
			if hunts: k.branch |= 1 << g
			k.design.grow_up(0.35)
			k.generation += 1
			k.grow()
			return g
	return -1


# --------------------------------------------------------------------- how it ends

func _ends() -> void:
	if leader == null or not leader.alive():
		if pack().is_empty() and eggs.is_empty():
			over = "gone"
			events.append([Ev.OVER])
		return
	if not crossed and isl.side_of(leader.pos) == 1 and not leader.up and leader.out < -0.3 and leader.pos.x > isl.band_x(leader.pos.y) + Island.BAND_HALF[isl.barrier] + 0.6:
		crossed = true
		_wait_old = 7.0
	if _wait_old > 0.0:
		_wait_old -= DT
		if _wait_old <= 0.0:
			# whoever cannot follow sits down for good
			for b in pack():
				if b != leader and isl.side_of(b.pos) < 1 and not can_pass(b.kin) and not (by_sea and _finned(b.kin)):
					b.do = Do.OLD
					events.append([Ev.OLD, b.id])
	var all := pack()
	var here := 0
	for b in all: if b.pos.distance_to(isl.goal) < 1.9: here += 1
	# a straggler that cannot find its own way in does not hold the island up for ever
	goal_wait = goal_wait + DT if leader.pos.distance_to(isl.goal) < 1.5 else 0.0
	if leader.pos.distance_to(isl.goal) < 1.5 and (here >= mini(3, all.size()) or goal_wait > 25.0):
		win_t += DT
		if win_t > 0.6:
			over = "won"
			events.append([Ev.WIN, isl.goal])
	else: win_t = 0.0
