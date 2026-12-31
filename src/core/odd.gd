class_name Odd
extends RefCounted
## Oddities: what a line picks up on its way, one after each island. Each does something the player can see, and has a price.
## A line's oddities are a bit mask. Some change the numbers of the species (dress), the others are rules inside Sim.run.

enum { BURST, STICKY, RUBBER, QUICK, HOLLOW, LOUD, DULL, SECOND, NOSE, FAT, BROOD, SLEEP }
const COUNT := 12

const ALL: Array[Dictionary] = [
	{"id": BURST, "name": "Bursts", "line": "Pops when it dies, and the bird stays away for a while. The pop hurts its neighbours."},
	{"id": STICKY, "name": "Sticky", "line": "They cling to each other: hard to blow over, easy to hit."},
	{"id": RUBBER, "name": "Rubber", "line": "Knocks hardly hurt. They bounce a good deal further."},
	{"id": QUICK, "name": "Quick", "line": "Much faster, and always hungry."},
	{"id": HOLLOW, "name": "Hollow bones", "line": "They hardly sink. The wind likes them better."},
	{"id": LOUD, "name": "Loud", "line": "They run when you call. The stalker hears it too."},
	{"id": DULL, "name": "Dull skin", "line": "The stalker's look only half burns. They see less far."},
	{"id": SECOND, "name": "Second wind", "line": "The first two to fall get up again. All set out hungrier."},
	{"id": NOSE, "name": "Long nose", "line": "They pick up finds from three steps away. Hungrier."},
	{"id": FAT, "name": "Fat", "line": "They last much longer without food. Slower."},
	{"id": BROOD, "name": "Big brood", "line": "Six more eggs after every island. Thinner skins."},
	{"id": SLEEP, "name": "Sleepwalkers", "line": "Lying still, they creep on towards the nest. They never rest."},
]


static func has(mask: int, id: int) -> bool:
	return mask & (1 << id) != 0


static func names(mask: int) -> PackedStringArray:
	var out := PackedStringArray()
	for o in ALL:
		if has(mask, o.id): out.append(o.name)
	return out


## A copy of the species with the numbers its oddities change. The mask 0 gives the same object back.
static func dress(sp: Species, mask: int) -> Species:
	if mask == 0: return sp
	var s := Species.new()
	for k in ["mask", "shape", "vol", "mass", "density", "tall", "speed", "climb", "sail", "hold", "bog_speed", "sink_rate", "vuln", "upkeep", "energy", "sight", "duck", "hum"]:
		s.set(k, sp.get(k))
	s.size = sp.size.duplicate()
	s.part = sp.part.duplicate()
	if has(mask, RUBBER): s.sail *= 1.10
	if has(mask, QUICK):
		s.speed *= 1.20
		s.upkeep *= 1.22
	if has(mask, HOLLOW):
		s.sink_rate *= 0.45
		s.hold *= 0.90
	if has(mask, DULL): s.sight = maxf(1.4, s.sight * 0.7)
	if has(mask, SECOND): s.energy *= 0.88
	if has(mask, NOSE): s.upkeep *= 1.08
	if has(mask, FAT):
		s.energy *= 1.35
		s.speed *= 0.93
	if has(mask, BROOD): s.vuln *= 1.12
	return s


## Three to choose from, always the same for this line and island. One of them helps with what comes next, none is one it has already.
## `only`: the ones there are to choose from, empty for all of them.
static func offer(text: String, have: int, next: Dictionary, only: Array[int] = []) -> Array[int]:
	var r := Island.stream(text, "odd")
	var fits: Array[int] = []
	if float(next.get("wind", 0.0)) > 0.15: fits.append_array([STICKY, RUBBER, SLEEP])
	if float(next.get("water", 0.0)) > 0.15: fits.append_array([HOLLOW, QUICK])
	if bool(next.get("watcher", false)): fits.append_array([DULL, SLEEP])
	if bool(next.get("bird", false)): fits.append_array([BURST, LOUD, QUICK])
	var left: Array[int] = []
	for i in COUNT:
		if not has(have, i) and (only.is_empty() or i in only): left.append(i)
	fits = fits.filter(func(i: int) -> bool: return left.has(i))
	var out: Array[int] = []
	if not fits.is_empty():
		out.append(fits[r.randi_range(0, fits.size() - 1)])
	while out.size() < 3 and out.size() < left.size():
		var k: int = left[r.randi_range(0, left.size() - 1)]
		if not out.has(k): out.append(k)
	for i in range(out.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var q := out[i]
		out[i] = out[j]
		out[j] = q
	return out
