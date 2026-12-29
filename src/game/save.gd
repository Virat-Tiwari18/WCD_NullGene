class_name Save
extends RefCounted
## user://save.json: written after every release, win and the ending; read back so that nothing it contains can hurt.
## A file that cannot be read is renamed to save.broken and the game starts new. Settings live apart (user://settings.cfg).

const VERSION := 1

var path := "user://save.json"


func _init(p_path := "user://save.json") -> void:
	path = p_path


func exists() -> bool:
	return FileAccess.file_exists(path)


## Write to a temporary file, then rename over the real one. False if it did not work.
func write(g: Game) -> bool:
	var tmp := path.get_basename() + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(g)))
	f.close()
	var dir := DirAccess.open(path.get_base_dir())
	if dir == null:
		return false
	if dir.file_exists(path.get_file()):
		dir.remove(path.get_file())
	return dir.rename(tmp.get_file(), path.get_file()) == OK


## The game saved at `path`, cleaned up, or null when there is no file or it cannot be read (then it is moved aside).
func load_game() -> Game:
	if not exists():
		return null
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	var data: Variant = json.data if json.parse(text) == OK else null
	if data == null or not (data is Dictionary):
		_move_aside()
		return null
	return from_dict(data)


func _move_aside() -> void:
	var dir := DirAccess.open(path.get_base_dir())
	if dir == null:
		return
	var broken := path.get_basename() + ".broken"
	if dir.file_exists(broken.get_file()):
		dir.remove(broken.get_file())
	dir.rename(path.get_file(), broken.get_file())


static func to_dict(g: Game) -> Dictionary:
	var last := {}
	for k in g.last:
		last[str(k)] = g.last[k]
	var pebbles: Array = []
	for e in g.pebbles:
		var d := _row_to_dict(e.get("row", {}))
		d.merge({"name": e.get("name", ""), "species_seed": e.get("species_seed", ""), "key": e.get("key", ""), "balls": e.get("balls", []), "places": e.get("places", {}), "clay": e.get("clay", 0)})
		pebbles.append(d)
	return {"v": VERSION, "done": g.done, "ended": g.ended, "island": g.island, "species_seed": g.species_seed, "last": last, "made": g.made, "final": g.final, "fossils": g.fossils,
		"loose": _row_to_dict(g.loose_row), "pebbles": pebbles, "generation": g.generation, "line": g.line}


## What a loose row needs to be built again: the word, the attempt, the starter and the natives. The dials are worked out from the word.
static func _row_to_dict(row: Dictionary) -> Dictionary:
	if row.is_empty():
		return {}
	return {"seed": row.get("seed", ""), "attempt": row.get("attempt", 0), "starter": row.get("starter", 0), "natives": row.get("natives", [0, 0])}


## A loose row from whatever the file holds: the dials are not read, they come from Loose.dials. {} if there is no usable word.
static func _row_from(v: Variant) -> Dictionary:
	if not (v is Dictionary) or not ((v as Dictionary).get("seed", null) is String):
		return {}
	var word := Loose.clean(v.seed)
	if word == "":
		return {}
	var starter := _int(v.get("starter", 0)) & 63
	if Build.of(starter).clay() > Loose.CLAY:
		starter = 0
	var natives: Array = [0, 0]
	var n: Variant = v.get("natives", [])
	if n is Array and (n as Array).size() == 2:
		natives = [_int(n[0]) & 63, _int(n[1]) & 63]
	return Loose.row_from(word, clampi(_int(v.get("attempt", 0)), 0, Loose.MAX_TRIES), starter, natives)


## Anything goes in; a legal Game comes out. JSON gives floats for every number, so each is cast.
static func from_dict(d: Dictionary) -> Game:
	var g := Game.new()
	g.done = clampi(_int(d.get("done", 0)), 0, 5)
	g.ended = bool(d.get("ended", false)) if d.get("ended", false) is bool else false
	if g.ended and g.done < 5:
		g.ended = false
	g.loose_row = _row_from(d.get("loose", {}))
	g.island = clampi(_int(d.get("island", 0)), 0, 5 if not g.loose_row.is_empty() else 4)
	g.species_seed = d.get("species_seed", "") if d.get("species_seed", "") is String else ""
	var found := _int(d.get("fossils", 0))
	g.fossils = found & Fossils.ALL if found > 0 else 0
	var last: Variant = d.get("last", {})
	if last is Dictionary:
		for k in last:
			var i := _int(k)
			if i < 0 or i > 5 or not (last[k] is Dictionary) or (i == 5 and g.loose_row.is_empty()):
				continue
			var e: Dictionary = last[k]
			var b := _clean_build(str(e.get("key", "")), i, int(g.loose_row.get("starter", 0)))
			g.last[i] = {"key": b.key(), "balls": _balls(e.get("balls", [])), "places": _places(e.get("places", {}), g.species_seed, g.fossils)}
	var made: Variant = d.get("made", [])
	if made is Array:
		for e in made:
			if not (e is Dictionary) or not (e.get("seed", null) is String) or not (e.get("key", null) is String):
				continue
			var i := clampi(_int(e.get("island", 0)), 0, 5)
			var b := _clean_build(e.key, i, int(g.loose_row.get("starter", 0)))
			g.made.append({
				"seed": e.seed, "name": e.get("name", "") if e.get("name", "") is String else "", "key": b.key(),
				"balls": _balls(e.get("balls", [])), "places": _places(e.get("places", {}), e.seed, g.fossils), "island": i,
				"home": clampi(_int(e.get("home", 0)), 0, 14), "generation": _generation(e.get("generation", 1))})
	g.generation = _generation(d.get("generation", 1))
	var line: Variant = d.get("line", [])
	if line is Array:
		for e in (line as Array).slice(maxi(0, (line as Array).size() - Game.LINE_MAX)):
			var a := _ancestor(e, g.species_seed, g.fossils)
			if not a.is_empty():
				g.line.append(a)
	var fin: Variant = d.get("final", {})
	if fin is Dictionary and fin.get("seed", null) is String:
		g.final = {"seed": fin.seed, "name": fin.get("name", "") if fin.get("name", "") is String else ""}
	var pebbles: Variant = d.get("pebbles", [])
	if pebbles is Array:
		for e in (pebbles as Array).slice(maxi(0, (pebbles as Array).size() - 4 * Game.PEBBLES)):
			var p := _pebble(e, g.fossils)
			if not p.is_empty():
				g.add_pebble(p)
	g.trim()
	return g


## One pebble from a file, or {} if it is not usable. A build that does not fit the loose clay is dropped, not repaired:
## a pebble is a win and the changed build might not be one.
static func _pebble(e: Variant, fossils: int) -> Dictionary:
	if not (e is Dictionary):
		return {}
	var row := _row_from(e)
	if row.is_empty() or not (e.get("key", null) is String) or (e.key as String).split(" ").size() != 3:
		return {}
	var b := Build.from_key(e.key)
	b = Build.of(b.mask, b.form, b.size)
	if b.clay() > Loose.CLAY:
		return {}
	return {"seed": row.seed, "row": row, "name": _text(e.get("name", "")), "species_seed": _text(e.get("species_seed", "")),
		"key": b.key(), "balls": _balls(e.get("balls", [])), "places": _places(e.get("places", {}), _text(e.get("species_seed", "")), fossils), "clay": b.clay()}


## How many generations: a whole number from 1 up, or 1.
static func _generation(v: Variant) -> int:
	return clampi(_int(v), 1, 9999)


## One past parent from a file: its body, places (cleaned like any), build key and generation, or {} when it is not a dictionary of that shape.
static func _ancestor(e: Variant, seed_text: String, fossils: int) -> Dictionary:
	if not (e is Dictionary) or not (e.get("key", null) is String):
		return {}
	var b := Build.from_key(e.key)
	return {"balls": _balls(e.get("balls", [])), "places": _places(e.get("places", {}), seed_text, fossils), "key": Build.of(b.mask, b.form, b.size).key(), "generation": _generation(e.get("generation", 1))}


static func _text(v: Variant) -> String:
	return (v as String).left(40) if v is String else ""


## Parts not owned are taken off, a build over the clay limit falls back to the starter.
## `loose_starter` is the fallback on island 5, which is always owned 63, taken 0 and Loose.CLAY of clay.
static func _clean_build(key: String, i: int, loose_starter := 0) -> Build:
	var b := Build.from_key(key)
	if i >= Loose.INDEX:
		b = Build.of(b.mask, b.form, b.size)
		return b if b.clay() <= Loose.CLAY else Build.of(loose_starter)
	var c := Campaign.ISLANDS[i]
	b = Build.of(b.mask & Campaign.wearable(i), b.form, b.size)
	if b.clay() > int(c.clay):
		return Build.of(int(c.starter))
	return b


static func _int(v: Variant) -> int:
	if v is int or v is float:
		return int(v)
	if v is String and (v as String).is_valid_int():
		return int(v)
	return 0


## Sixteen numbers (four balls of four), or nothing.
static func _balls(v: Variant) -> Array:
	var out: Array = []
	if not (v is Array) or (v as Array).size() != 16:
		return out
	for x in v:
		if not (x is float or x is int):
			return []
		out.append(float(x))
	return out


## Where the parts sit, which shapes they have and which skin is on. A shape or skin the player has not dug up is put back to what the seed rolls.
static func _places(v: Variant, seed_text: String, fossils: int) -> Dictionary:
	return Fossils.clean_places(v, seed_text, fossils) if v is Dictionary else {}
