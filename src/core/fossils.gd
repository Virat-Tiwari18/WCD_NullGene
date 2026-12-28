class_name Fossils
extends RefCounted
## One fossil lies on each campaign island. It is another shape of the part that island punishes: looks only, nothing the sim reads.
## `Game.fossils` holds a bit per island that has been dug up. All five found also give the fins their third shape.

const GENE: Array[int] = [1, 2, 0, 5, 4]       # the gene (Looks.SHAPES order) of the fossil of island 0..4
const SHAPE := 2                               # the index in Looks.SHAPES of the shape a fossil gives
const FINS := 3
const NAMES: Array[String] = ["frog legs", "a plated shell", "sleepy eyes", "leaf antennae", "flat spikes"]


static func found_all(mask: int) -> bool:
	return mask & 31 == 31


## Is the extra shape of this gene (0..5) there to choose?
static func unlocked(mask: int, gene: int) -> bool:
	if gene == FINS:
		return found_all(mask)
	var i := GENE.find(gene)
	return i >= 0 and mask & (1 << i) != 0


## The one line for the fossil of island i, bottom centre while the run goes on.
static func line(i: int) -> String:
	return "They dug up %s." % NAMES[clampi(i, 0, 4)]


## A `places` dictionary from outside (a file) with its "shape" made safe: a part that is not unlocked keeps the shape its seed rolls.
static func clean_places(places: Dictionary, seed_text: String, mask: int) -> Dictionary:
	var out := places.duplicate(true)
	# the bumps and the hand-shaped parts: only what Looks would read, in range, or nothing at all
	var tidy := Looks.new()
	for k in ["bumps", "long", "wide", "tone"]:
		if out.has(k):
			tidy.apply_places({k: out[k]})
			out[k] = tidy.places()[k]
	if not out.has("shape"):
		return out
	var s: Variant = out.shape
	if not (s is Array) or (s as Array).size() != 6:
		out.erase("shape")
		return out
	var rolled := Looks.roll(seed_text).shape
	var fixed: Array = []
	for g in 6:
		var v: Variant = s[g]
		var n := rolled[g]
		if (v is int or v is float) and is_finite(float(v)) and unlocked(mask, g):
			n = clampi(int(v), 0, mini(SHAPE, Looks.SHAPES.values()[g].size() - 1))
		fixed.append(n)
	out.shape = fixed
	return out
