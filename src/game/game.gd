class_name Game
extends RefCounted
## What the player has done: how many islands are set into the table, where we are, every species ever released.
## Plain data. Save reads and writes it; the scenes read it. It knows nothing of nodes.

const KEEP := 24                   # species kept in `made`
const MADE_CAP := 24
const PEBBLES := 12                # loose islands kept on the table
const LINE_MAX := 12               # past chosen parents kept for the ending

var done := 0                      # islands set into the table, 0..5
var ended := false
var island := 0                    # where we are, 0..4, or 5 on a loose island
var species_seed := ""
var last: Dictionary = {}          # island (int) -> {key: String, balls: Array (16 floats), places: Dictionary}
var made: Array[Dictionary] = []   # {seed, name, key, balls (16 floats), places, island, home}
var loose_row: Dictionary = {}     # the loose island being played (a Campaign row), empty before the first
var pebbles: Array[Dictionary] = [] # {seed, row, name, species_seed, key, balls, places, clay}: loose islands won, oldest first, at most PEBBLES
var fossils := 0                   # a bit for each thing dug up: 0..4 the part of island 0..4, 5..9 its old skin (see Fossils.bit)
var final: Dictionary = {}         # the species that went into the round gap: {seed, name}. Empty until the ending is over
var generation := 1                # how many times the herd has carried on from a chosen one (1 = the species as it was made)
var line: Array[Dictionary] = []   # the chosen parents of this species, oldest first, at most LINE_MAX: {balls, places, key, generation}


## Find i (0..9) was dug up. False if it already was.
func dig(i: int) -> bool:
	if i < 0 or i > 9 or fossils & (1 << i) != 0:
		return false
	fossils |= 1 << i
	return true


func has_fossil(i: int) -> bool:
	return i >= 0 and i <= 9 and fossils & (1 << i) != 0


## Where the parts sit and which shapes they have on the newest species made from this seed, or {}: the same species walks on to the next island.
func latest_places(seed_text: String) -> Dictionary:
	for k in range(made.size() - 1, -1, -1):
		if made[k].seed == seed_text and made[k].get("places", null) is Dictionary:
			return (made[k].places as Dictionary).duplicate(true)
	return {}


## The moulded body (16 floats) of the newest species made from this seed, or []: the same species walks on to the next island with the same shape.
func latest_balls(seed_text: String) -> Array:
	for k in range(made.size() - 1, -1, -1):
		if made[k].seed == seed_text and made[k].get("balls", null) is Array and (made[k].balls as Array).size() == 16:
			return (made[k].balls as Array).duplicate()
	return []


## Parts the player owns now: those of the island they stand on, or of the last one once the game is won.
func owned() -> int:
	return int(Campaign.ISLANDS[mini(done, 4)].owned)


## Clay for island i.
func clay(i: int) -> int:
	return int(Campaign.at(clampi(i, 0, 5)).clay)


## Go to a loose island. A different word or attempt starts from its starter again.
func set_loose(row: Dictionary) -> void:
	if loose_row.get("seed", null) != row.get("seed", null) or loose_row.get("attempt", -1) != row.get("attempt", -2):
		last.erase(Loose.INDEX)
	loose_row = row
	Campaign.loose = row


## A loose island was won with `entry`. The same word keeps its place and is replaced only by a build of equal or less clay;
## a new word goes last, and the oldest is dropped over PEBBLES. Returns the index of the pebble that changed, or -1.
func add_pebble(entry: Dictionary) -> int:
	for k in pebbles.size():
		if pebbles[k].seed == entry.seed:
			if int(entry.clay) > int(pebbles[k].clay):
				return -1
			pebbles[k] = entry
			return k
	pebbles.append(entry)
	while pebbles.size() > PEBBLES:
		pebbles.remove_at(0)
	return pebbles.size() - 1


## What the player has shaped on this island but not released yet. It waits there for them, and is not a species of the table until it is released.
func keep_draft(build: Build, places: Dictionary, balls: Array) -> void:
	last[island] = {"key": build.key(), "balls": balls.duplicate(), "places": places.duplicate(true)}


## Keep what the player released: the last build of this island, and the species in the list.
func remember(build: Build, looks: Looks, places: Dictionary, balls: Array, home: int, force := false) -> void:
	var b: Array = []
	for v in balls:
		b.append(float(v))
	last[island] = {"key": build.key(), "balls": b.duplicate(), "places": places.duplicate(true)}
	var entry := {"seed": looks.seed_text, "name": looks.name, "key": build.key(), "balls": b.duplicate(), "places": places.duplicate(true), "island": island, "home": home,
		"generation": generation}
	for k in made.size():
		if made[k].seed == entry.seed and made[k].key == entry.key:
			if force or home >= int(made[k].home):
				entry["home"] = maxi(home, int(made[k].home)) if force else home
				made[k] = entry
				if force:                          # the one the player carries on with is the newest of the species
					made.remove_at(k)
					made.append(entry)
			trim()
			return
	made.append(entry)
	trim()


## The parent of this generation steps back into the line of ancestors, and the next generation begins.
func hand_on(parent: Dictionary) -> void:
	line.append({"balls": (parent.balls as Array).duplicate(), "places": (parent.places as Dictionary).duplicate(true), "key": str(parent.key), "generation": generation})
	while line.size() > LINE_MAX:
		line.remove_at(0)
	generation += 1


## A new species seed: the line starts again.
func restart_line() -> void:
	generation = 1
	line.clear()


## At most KEEP species. First to go are those that never carried a piece, then those of loose islands (their pebble keeps them),
## so the winners of the five islands stay on the table.
func trim() -> void:
	while made.size() > MADE_CAP:
		var drop := -1
		for k in made.size():
			if int(made[k].home) < Campaign.HEAVY:
				drop = k
				break
		if drop < 0:
			for k in made.size():
				if int(made[k].island) == Loose.INDEX:
					drop = k
					break
		if drop < 0:
			drop = 0
		made.remove_at(drop)


## The island was won: one more piece on the table. Returns the mask of the part it brings home.
func win() -> int:
	if island >= Loose.INDEX:
		return 0
	var gift := int(Campaign.ISLANDS[clampi(island, 0, 4)].brings)
	done = mini(done + 1, 5)
	island = mini(done, 4)
	return gift


## The last build of island i, or the starter if there is none or it does not fit.
func build_for(i: int) -> Build:
	var c := Campaign.at(clampi(i, 0, 5))
	if last.has(i):
		var b := Build.from_key(str(last[i].get("key", "")))
		b = Build.of(b.mask & Campaign.wearable(i), b.form, b.size)
		if b.clay() <= int(c.clay):
			return b
	return Build.of(int(c.starter))
