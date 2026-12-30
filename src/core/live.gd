class_name Live
extends RefCounted
## What makes a run something to play: the beats of the island, and the orders the player gives while it goes on.
## Sim.run with a Live is the game. Without one it is the calm island: no beats, no orders, as the natives and the search for fair words use it.
##
## A beat is announced, comes, and passes: a great gust, the glare of the stalker, a swell of the bog. The answer is always the same: hold still.
## Two orders: CALL sends the herd to a place (then it goes on to the piece by itself), DOWN and UP hold it still and let it go.

enum Kind { GUST, GLARE, SWELL }
enum Do { CALL, DOWN, UP }

const FIRST := 7.0                          # seconds of the sum before the first beat comes
const WARN := 2.2                           # it is announced this long before
const LUMPS := 3                            # lumps of clay on an island: each brings one of the fallen back

var beats: Array[Dictionary] = []           # {at, len, kind}: seconds, in order, never two at once
var lumps := PackedVector2Array()
var orders: Array[Dictionary] = []          # {t: tick, do: Do, to: Vector2 (INF = the piece)}, ticks never go back
var flows := {}                             # node -> Flow, kept between runs of the same species; null = keep none


static func make(isl: Island) -> Live:
	var l := Live.new()
	l.beats = plan(isl)
	l.lumps = place_lumps(isl)
	return l


## The same beats and orders for another species: its ways are its own.
func same_for_other() -> Live:
	var l := Live.new()
	l.beats = beats
	l.lumps = lumps
	l.orders = orders.duplicate()
	return l


## A copy a worker can read while the player goes on giving orders.
func snapshot() -> Live:
	var l := same_for_other()
	l.flows = flows
	return l


static func kinds(isl: Island) -> Array[int]:
	var out: Array[int] = []
	if isl.wind > 0.15: out.append(Kind.GUST)
	if isl.watcher: out.append(Kind.GLARE)
	if isl.water > 0.15: out.append(Kind.SWELL)
	return out


## More kinds, less time between them, and less with every beat: whoever dawdles is in for it. Every kind comes round before one is repeated.
static func plan(isl: Island) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var all := kinds(isl)
	if all.is_empty(): return out
	var r := Island.stream(isl.seed_text, "beats")
	var gap: float = [9.5, 8.5, 7.8][all.size() - 1]
	var at := FIRST + r.randf_range(0.0, 1.5)
	var bag: Array[int] = []
	while at < Tuning.MAX_TICKS * Tuning.DT:
		if bag.is_empty(): bag = all.duplicate()
		var k: int = bag.pop_at(r.randi_range(0, bag.size() - 1))
		var length := r.randf_range(1.8, 3.0)
		out.append({"at": at, "len": length, "kind": k})
		at += gap + r.randf_range(-1.2, 1.2)
		gap = maxf(gap * 0.95, 6.2)
	return out


## Off the straight way, on dry open ground, far from each other.
static func place_lumps(isl: Island) -> PackedVector2Array:
	var out := PackedVector2Array()
	var r := Island.stream(isl.seed_text, "lumps")
	var line := (isl.goal - isl.nest).normalized()
	for k in 1500:
		if out.size() >= LUMPS: break
		var easy := k > 500                                    # a crowded island: anywhere that is dry and not on the way
		var want_x := -9.0 + 9.0 * out.size()                 # one early, one in the middle, one late
		var p := Vector2(want_x + r.randf_range(-3.5, 3.5) * (2.5 if easy else 1.0), r.randf_range(-11.0, 11.0))
		var n := isl.node_at(p.x, p.y)
		var off := absf((p - isl.nest).cross(line))
		if isl.land[n] == 0 or isl.coast[n] < (1.5 if easy else 2.2) or isl.bog[n] > 0.0 or isl.rock[n] == 1 or isl.steep[n] > 0.5: continue
		if off < (2.0 if easy else 3.0) or off > 10.0: continue
		if p.distance_to(isl.nest) < 5.0 or p.distance_to(isl.goal) < 4.5: continue
		if isl.watcher and p.distance_to(isl.stalker) < 4.0: continue
		var ok := true
		for q in isl.fossils:
			if q.distance_to(p) < 3.5: ok = false
		for q in out:
			if q.distance_to(p) < (4.5 if easy else 6.0): ok = false
		if ok: out.append(p)
	return out


## The beat that is announced or on at `now` (seconds), or {}: {kind, k: 0..1 how near it is, on: bool, i}.
func beat_at(now: float) -> Dictionary:
	for i in beats.size():
		var b := beats[i]
		if now < float(b.at) - WARN: return {}
		if now < float(b.at) + float(b.len):
			return {"kind": int(b.kind), "on": now >= float(b.at), "k": clampf((now - float(b.at) + WARN) / WARN, 0.0, 1.0), "i": i,
				"done": clampf((now - float(b.at)) / float(b.len), 0.0, 1.0)}
	return {}


func add(t: int, what: int, to := Vector2.INF) -> void:
	if not orders.is_empty(): t = maxi(t, int(orders[-1].t))
	orders.append({"t": t, "do": what, "to": to})
