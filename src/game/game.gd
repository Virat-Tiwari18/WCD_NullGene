class_name Game
extends RefCounted
## What the player has done: how many islands are set into the table, where we are, every species ever released.
## Plain data. Save reads and writes it; the scenes read it. It knows nothing of nodes.

const KEEP := 24                   # species kept in `made`
const MADE_CAP := 24

var done := 0                      # islands set into the table, 0..5
var ended := false
var island := 0                    # where we are, 0..4
var species_seed := ""
var last: Dictionary = {}          # island (int) -> {key: String, balls: Array (16 floats), places: Dictionary}
var made: Array[Dictionary] = []   # {seed, name, key, balls (16 floats), places, island, home}
var final: Dictionary = {}         # the species that went into the round gap: {seed, name}. Empty until the ending is over


## Parts the player owns now: those of the island they stand on, or of the last one once the game is won.
func owned() -> int:
	return int(Campaign.ISLANDS[mini(done, 4)].owned)


## Clay for island i.
func clay(i: int) -> int:
	return int(Campaign.ISLANDS[clampi(i, 0, 4)].clay)


## Keep what the player released: the last build of this island, and the species in the list.
func remember(build: Build, looks: Looks, places: Dictionary, balls: Array, home: int) -> void:
	var b: Array = []
	for v in balls:
		b.append(float(v))
	last[island] = {"key": build.key(), "balls": b.duplicate(), "places": places.duplicate(true)}
	var entry := {"seed": looks.seed_text, "name": looks.name, "key": build.key(), "balls": b.duplicate(), "places": places.duplicate(true), "island": island, "home": home}
	for k in made.size():
		if made[k].seed == entry.seed and made[k].key == entry.key:
			if home >= int(made[k].home):
				made[k] = entry
			trim()
			return
	made.append(entry)
	trim()


## At most KEEP species: the newest, but never one that carried a piece.
func trim() -> void:
	while made.size() > MADE_CAP:
		var drop := -1
		for k in made.size():
			if int(made[k].home) < Campaign.HEAVY:
				drop = k
				break
		if drop < 0:
			drop = 0
		made.remove_at(drop)


## The island was won: one more piece on the table. Returns the mask of the part it brings home.
func win() -> int:
	var gift := int(Campaign.ISLANDS[clampi(island, 0, 4)].brings)
	done = mini(done + 1, 5)
	island = mini(done, 4)
	return gift


## The last build of island i, or the starter if there is none or it does not fit.
func build_for(i: int) -> Build:
	var c := Campaign.ISLANDS[clampi(i, 0, 4)]
	if last.has(i):
		var b := Build.from_key(str(last[i].get("key", "")))
		b = Build.of(b.mask & Campaign.wearable(i), b.form, b.size)
		if b.clay() <= int(c.clay):
			return b
	return Build.of(int(c.starter))
