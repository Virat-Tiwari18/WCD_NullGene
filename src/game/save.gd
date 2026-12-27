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
	return {"v": VERSION, "done": g.done, "ended": g.ended, "island": g.island, "species_seed": g.species_seed, "last": last, "made": g.made, "final": g.final}


## Anything goes in; a legal Game comes out. JSON gives floats for every number, so each is cast.
static func from_dict(d: Dictionary) -> Game:
	var g := Game.new()
	g.done = clampi(_int(d.get("done", 0)), 0, 5)
	g.ended = bool(d.get("ended", false)) if d.get("ended", false) is bool else false
	if g.ended and g.done < 5:
		g.ended = false
	g.island = clampi(_int(d.get("island", 0)), 0, 4)
	g.species_seed = d.get("species_seed", "") if d.get("species_seed", "") is String else ""
	var last: Variant = d.get("last", {})
	if last is Dictionary:
		for k in last:
			var i := _int(k)
			if i < 0 or i > 4 or not (last[k] is Dictionary):
				continue
			var e: Dictionary = last[k]
			var b := _clean_build(str(e.get("key", "")), i)
			g.last[i] = {"key": b.key(), "balls": _balls(e.get("balls", [])), "places": _places(e.get("places", {}))}
	var made: Variant = d.get("made", [])
	if made is Array:
		for e in made:
			if not (e is Dictionary) or not (e.get("seed", null) is String) or not (e.get("key", null) is String):
				continue
			var i := clampi(_int(e.get("island", 0)), 0, 4)
			var b := _clean_build(e.key, i)
			g.made.append({
				"seed": e.seed, "name": e.get("name", "") if e.get("name", "") is String else "", "key": b.key(),
				"balls": _balls(e.get("balls", [])), "places": _places(e.get("places", {})), "island": i,
				"home": clampi(_int(e.get("home", 0)), 0, 14)})
	var fin: Variant = d.get("final", {})
	if fin is Dictionary and fin.get("seed", null) is String:
		g.final = {"seed": fin.seed, "name": fin.get("name", "") if fin.get("name", "") is String else ""}
	g.trim()
	return g


## Parts not owned are taken off, a build over the clay limit falls back to the starter.
static func _clean_build(key: String, i: int) -> Build:
	var c := Campaign.ISLANDS[i]
	var b := Build.from_key(key)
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


static func _places(v: Variant) -> Dictionary:
	return (v as Dictionary).duplicate(true) if v is Dictionary else {}
