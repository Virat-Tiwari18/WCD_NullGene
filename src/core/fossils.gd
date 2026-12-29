class_name Fossils
extends RefCounted
## Two things lie buried on each campaign island. Both are looks only, nothing the sim reads.
## The first is another shape of the part that island punishes. The second is an old skin: a marking for the whole body, for a herd that is
## called off its way; it surfaces once the island is won. `Game.fossils` holds a bit for each: 0..4 the parts, 5..9 the skins. All five parts also give the fins their third shape.

const GENE: Array[int] = [1, 2, 0, 5, 4]       # the gene (Looks.SHAPES order) of the fossil of island 0..4
const SHAPE := 2                               # the index in Looks.SHAPES of the shape a fossil gives
const FINS := 3
const NAMES: Array[String] = ["frog legs", "a plated shell", "sleepy eyes", "leaf antennae", "flat spikes",
	"a ringed skin", "a cracked skin", "a dipped skin", "a zigzag skin", "a swirled skin"]
const ISLANDS := 5
const ALL := 1023
const SKIN_PATTERN := 4                        # Looks.pattern of the skin of island 0; the next four follow


static func found_all(mask: int) -> bool:
	return mask & 31 == 31


## Is the extra shape of this gene (0..5) there to choose?
static func unlocked(mask: int, gene: int) -> bool:
	if gene == FINS:
		return found_all(mask)
	var i := GENE.find(gene)
	return i >= 0 and mask & (1 << i) != 0


## The bit of what lies at spot 0 (the part) or 1 (the skin) of island i.
static func bit(i: int, spot: int) -> int:
	return i + ISLANDS * spot


## The one line for find i (0..9), bottom centre while the run goes on.
static func line(i: int) -> String:
	return "They dug up %s." % NAMES[clampi(i, 0, NAMES.size() - 1)]


## The line for everything dug up in one run, as bits.
static func lines_of(mask: int) -> String:
	var got: Array[String] = []
	for i in NAMES.size():
		if mask & (1 << i) != 0:
			got.append(NAMES[i])
	return "They dug up %s." % " and ".join(got) if not got.is_empty() else ""


## How many things are still buried on island i.
static func buried(mask: int, i: int) -> int:
	return int(mask & (1 << i) == 0) + int(mask & (1 << (i + ISLANDS)) == 0)


## The markings there are to choose from: the species' own first, then every skin found.
static func skins(mask: int, own: int) -> Array[int]:
	var out: Array[int] = [own]
	for i in ISLANDS:
		if mask & (1 << (i + ISLANDS)) != 0:
			out.append(SKIN_PATTERN + i)
	return out


## What a marking is called when it is put on.
static func skin_name(pattern: int, own: int) -> String:
	if pattern == own or pattern < SKIN_PATTERN:
		return "Its own skin"
	var s := NAMES[ISLANDS + clampi(pattern - SKIN_PATTERN, 0, ISLANDS - 1)]
	return s.substr(2, 1).to_upper() + s.substr(3)


## A `places` dictionary from outside (a file) with its "shape" and "skin" made safe: what is not unlocked stays as its seed rolls it.
static func clean_places(places: Dictionary, seed_text: String, mask: int) -> Dictionary:
	var out := places.duplicate(true)
	# the bumps and the hand-shaped parts: only what Looks would read, in range, or nothing at all
	var tidy := Looks.new()
	for k in ["bumps", "long", "wide", "tone"]:
		if out.has(k):
			tidy.apply_places({k: out[k]})
			out[k] = tidy.places()[k]
	if out.has("skin"):
		var k: Variant = out.skin
		if not (k is int or k is float) or not is_finite(float(k)) or not skins(mask, Looks.roll(seed_text).pattern).has(int(k)):
			out.erase("skin")
		else:
			out.skin = int(k)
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
