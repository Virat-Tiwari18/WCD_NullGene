class_name WildSave
extends RefCounted
## user://wild_run.json: the run that is being played (from the last nest) and the species of earlier runs. Whatever is in the file, only usable things come out.

const PAST_MAX := 24
const LINE_MAX := 40
const FRESH := "user://wild_run_first.json"      # the run of somebody who plays with every step explained: nobody loses theirs by lending the game

var path := "user://wild_run.json"
var run := {}                          # {seed, at, kins, hunter, grazer, hearts}; empty when no run is open
var knows := {}                        # what this run has explained already: it goes into the run
var practised := false                 # has been on the practice island, or has said no to it
var past: Array = []                   # species that got through or died out, newest last: Kin.to_dict() with "won"


func _init(p_path := "user://wild_run.json") -> void:
	path = p_path
	_read()


func has_run() -> bool: return not run.is_empty()


## Remember where the run stands. It goes on from the start of this island with the newest generation.
func keep(seed_text: String, at: int, kins: Array[Kin], hunter: Kin, grazer: Kin, hearts: float, lost := 0, order: Array[int] = [], islands := 0) -> void:
	var list: Array = []
	for k in kins.slice(maxi(kins.size() - LINE_MAX, 0)): list.append(k.to_dict())
	run = {"seed": seed_text, "at": at, "kins": list, "hunter": hunter.to_dict(), "grazer": grazer.to_dict(), "hearts": hearts, "lost": lost}
	if order.size() == 5: run["order"] = order.duplicate()
	if islands > 0: run["islands"] = islands
	if not knows.is_empty(): run["knows"] = knows
	write()


## The run is over: its last generation joins the figures of earlier runs and may come back as somebody's rival.
func finish(k: Kin, won: bool) -> void:
	var d := k.to_dict()
	d["won"] = won
	past.append(d)
	if past.size() > PAST_MAX: past = past.slice(past.size() - PAST_MAX)
	run = {}
	write()


## To a temporary file first, then over the real one, so that a crash in between cannot cost a run.
func write() -> bool:
	if path == "": return false
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return false
	f.store_string(JSON.stringify({"v": 1, "run": run, "past": past, "practised": practised}))
	f.close()
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path) == OK


func _read() -> void:
	if path == "": return
	# the power went between taking the old file away and giving the new one its name
	if not FileAccess.file_exists(path) and FileAccess.file_exists(path + ".tmp"): DirAccess.rename_absolute(path + ".tmp", path)
	if not FileAccess.file_exists(path): return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not (json.data is Dictionary):
		DirAccess.rename_absolute(path, path + ".broken")
		return
	var d: Dictionary = json.data
	var p: Variant = d.get("past", [])
	if p is Array:
		for q: Variant in p:
			if q is Dictionary and (q as Dictionary).get("seed", null) is String: past.append(q)
	practised = d.get("practised", false) == true or not past.is_empty()
	var r: Variant = d.get("run", {})
	if r is Dictionary and _usable(r): run = r


## The order of the barriers in a saved run, or nothing: five different whole numbers that are barriers.
static func order_of(r: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var v: Variant = r.get("order", null)
	if not (v is Array) or (v as Array).size() != 5: return []
	for x: Variant in v:
		if not (x is float or x is int) or float(x) != floorf(float(x)) or int(x) < 0 or int(x) >= Kin.GATES or out.has(int(x)): return []
		out.append(int(x))
	return out


## For the title, without starting anything: {at, of, base}, the island one is on, how many there are and the leader's colour.
## Empty for a save from before runs had a length, and for anything that does not look right.
func summary() -> Dictionary:
	if run.is_empty() or not (run.get("islands", null) is float or run.get("islands", null) is int): return {}
	var of := int(run.islands)
	var at := int(run.at) + 1
	var k: Dictionary = run.kins[run.kins.size() - 1]
	if of < 1 or of > 5 or at > of or not k.get("seed", null) is String or not k.get("steps", null) is Array: return {}
	return {"at": at, "of": of, "base": Kin.from_dict(k).looks.base}


## Lessons given and first times seen, out of a run. Whatever else stands there is left.
static func knows_of(r: Dictionary) -> Dictionary:
	var k: Variant = r.get("knows", null)
	if not k is Dictionary: return {}
	var out := {"taught": {}, "once": {}}
	for part: String in ["taught", "once"]:
		if k.get(part, null) is Dictionary: out[part] = (k[part] as Dictionary).duplicate()
	if k.get("skipped", false) is bool and k.get("skipped", false): out["skipped"] = true
	return out


static func _usable(r: Dictionary) -> bool:
	if not (r.get("seed", null) is String and r.get("kins", null) is Array and r.get("hunter", null) is Dictionary and r.get("grazer", null) is Dictionary): return false
	if not (r.get("at", null) is float or r.get("at", null) is int) or int(r.at) < 0 or int(r.at) > 4: return false
	if (r.kins as Array).is_empty(): return false
	for k: Variant in r.kins:
		if not (k is Dictionary): return false
	return true
