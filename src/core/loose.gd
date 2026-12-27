class_name Loose
extends RefCounted
## Any word makes an island. The word picks the dials and the island's own seed; the search tries a few sets of dials and keeps the
## first that is fair: at least two builds a player can make carry the piece, no more than twenty builds do, and the bare ball does not.
## No nodes. The same word gives the same island on any computer. The campaign's islands are never touched by this.

const INDEX := 5
const CLAY := 13
const TRIES := 20                  # sets of dials tried before settling for the nearest to fair
const MAX_TRIES := 30              # and the most, when nothing makeable has turned up at all
const MAX_CHARS := 16
const WORDS: Array[String] = ["fern", "moss", "pebble", "reed", "clay", "dune", "birch", "marsh", "ridge", "thistle", "ember", "cove",
	"lichen", "sedge", "willow", "flint", "tarn", "heath", "alder", "bramble", "gully", "cairn", "nettle", "sorrel", "maple", "ochre",
	"loam", "fjord", "wren", "kelp"]
## wind, bog, stalker: the seven ways to switch on at least one pressure
const SETS: Array = [[true, false, false], [false, true, false], [false, false, true], [true, true, false], [true, false, true],
	[false, true, true], [true, true, true]]
## a word that has had no luck so many times gets only these (indices of SETS): bog, wind and bog, bog and stalker are fair most often
const LATE := 3
const LATE_SETS: Array[int] = [1, 3, 5]

static var _strip: RegEx


## The word as the game will use it: lower case, letters of any script, digits, spaces and hyphens, single spaces, 16 characters at most.
## "" if nothing is left.
static func clean(text: String) -> String:
	var s := keep_chars(text.strip_edges().to_lower())
	while s.contains("  "):
		s = s.replace("  ", " ")
	s = s.strip_edges()
	if s.length() > MAX_CHARS:
		s = s.substr(0, MAX_CHARS).strip_edges()
	return s


## Only the characters a word may hold, nothing else changed. For a line of text that is being typed.
static func keep_chars(text: String) -> String:
	if _strip == null:
		_strip = RegEx.new()
		_strip.compile("[^\\p{L}\\p{N} \\-]")
	return _strip.sub(text, "", true)


## A word to suggest, like "fern 412".
static func word(rng: RandomNumberGenerator) -> String:
	return "%s %d" % [WORDS[rng.randi() % WORDS.size()], rng.randi_range(100, 999)]


## The pressures and the dials for one try at a word. Wind and water are 0 when that pressure is off.
static func dials(seed_text: String, attempt: int) -> Dictionary:
	var r := Island.stream(seed_text, "dials%d" % attempt)
	var pick := r.randi_range(0, SETS.size() - 1)
	if attempt >= LATE:
		pick = LATE_SETS[pick % LATE_SETS.size()]
	var on: Array = SETS[pick]
	var wind := snappedf(r.randf_range(0.70, 1.0), 0.05)
	var water := snappedf(r.randf_range(0.50, 0.85), 0.05)
	var slope := snappedf(r.randf_range(0.25, 0.75), 0.05)
	return {"wind": wind if on[0] else 0.0, "water": water if on[1] else 0.0, "slope": slope, "watcher": bool(on[2])}


## Is this island fair? `homes` is how many of the herd got home, per mask 0..63.
## Returns {fair, wins (all masks that carry it), fit (those a player can make in CLAY), bare, miss (0 when fair, bigger is further)}.
static func judge(homes: PackedInt32Array) -> Dictionary:
	var wins := 0
	var fit := 0
	for m in 64:
		if homes[m] >= RunRecord.HEAVY:
			wins += 1
			if Build.of(m).clay() <= CLAY:
				fit += 1
	var bare := homes[0] >= RunRecord.HEAVY
	var fair := fit >= 2 and wins <= 20 and not bare
	var miss := (100 if bare else 0) + maxi(0, 2 - fit) * 10 + maxi(0, wins - 20)
	return {"fair": fair, "wins": wins, "fit": fit, "bare": bare, "miss": miss}


## A row like Campaign.ISLANDS[i] for this word, plus "attempt".
static func entry(seed_text: String, attempt: int, d: Dictionary, homes: PackedInt32Array) -> Dictionary:
	var order: Array = range(64)
	order.sort_custom(func(a: int, b: int) -> bool: return homes[a] > homes[b] or (homes[a] == homes[b] and a < b))
	var natives: Array = [order[0], order[1]]
	var fit_winners: Array[int] = []
	for m in 64:
		if homes[m] >= RunRecord.HEAVY and Build.of(m).clay() <= CLAY:
			fit_winners.append(m)
	return _row(seed_text, attempt, d, _pick_starter(seed_text, attempt, homes, fit_winners), natives)


## The row rebuilt from what a save keeps: the word, the attempt, the starter and the natives. The dials are worked out again.
static func row_from(seed_text: String, attempt: int, starter: int, natives: Array) -> Dictionary:
	return _row(seed_text, attempt, dials(seed_text, attempt), starter, natives)


static func _row(seed_text: String, attempt: int, d: Dictionary, starter: int, natives: Array) -> Dictionary:
	return {"seed": seed_text, "wind": d.wind, "water": d.water, "slope": d.slope, "watcher": d.watcher, "clay": CLAY, "owned": 63,
		"starter": starter, "doom": 0, "taken": 0, "natives": natives, "brings": 0, "attempt": attempt}


## A starter of at least three parts that loses and is one or two parts from a build that wins. Relaxed step by step if there is none.
static func _pick_starter(seed_text: String, attempt: int, homes: PackedInt32Array, fit_winners: Array[int]) -> int:
	# {most home, parts away from a winner at most, at least three parts}
	var levels: Array = [[2, 2, true], [6, 2, true], [6, 3, true], [6, 63, true], [6, 63, false]]
	for lv: Array in levels:
		var found: Array[int] = []
		for m in 64:
			if homes[m] > int(lv[0]) or Build.of(m).clay() > CLAY:
				continue
			if lv[2] and _parts(m) < 3:
				continue
			var near := fit_winners.is_empty()
			for w in fit_winners:
				if _parts(m ^ w) <= int(lv[1]):
					near = true
					break
			if near:
				found.append(m)
		if not found.is_empty():
			return found[Island.stream(seed_text, "starter%d" % attempt).randi() % found.size()]
	return 0


static func _parts(mask: int) -> int:
	var n := 0
	for g in 6:
		n += (mask >> g) & 1
	return n


## The whole search at once. For tests.
static func solve_now(seed_text: String) -> Dictionary:
	var s := Search.new()
	s.start(seed_text)
	while not s.poll():
		OS.delay_msec(1)
	return s.result


## The search a step at a time. Call poll() every frame; it is true when `result` (a row) is ready.
## One small task makes the island and runs the bare ball; if that wins, the try is over at once. Otherwise one group task runs
## the other 63 builds. Nothing here waits for a task that has not finished, and nothing waits inside a task.
class Search extends RefCounted:
	var result: Dictionary = {}
	var info: Dictionary = {}                # judge() of the try that was taken
	var text := ""
	var attempt := 0
	var tries := 0                           # how many sets of dials were run in full or half
	var done := false

	var _t := Tuning.new()
	var _task := -1
	var _group := -1
	var _stage := 0                          # 0 idle, 1 bare ball running, 2 the rest running
	var _homes: Array = []
	var _isl: Array = [null]
	var _dials: Dictionary = {}
	var _best: Dictionary = {}
	var _force := false


	func start(seed_text: String) -> void:
		cancel()
		text = seed_text
		attempt = 0
		tries = 0
		result = {}
		info = {}
		done = false
		_best = {}
		_force = false
		_begin()


	## Waits for its own tasks, so that no worker is left running; the owner calls this when it leaves.
	func cancel() -> void:
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
		if _group >= 0:
			WorkerThreadPool.wait_for_group_task_completion(_group)
			_group = -1
		_stage = 0


	func _begin() -> void:
		tries += 1
		_dials = Loose.dials(text, attempt)
		_homes = []
		_homes.resize(64)
		_homes.fill(0)
		var homes := _homes
		var box := _isl
		box[0] = null
		var d := _dials
		var t := _t
		var s := text
		_task = WorkerThreadPool.add_task(func() -> void:
			var isl := Island.make(s, d.wind, d.water, d.slope, d.watcher, t)
			box[0] = isl
			homes[0] = Sim.run(isl, Build.of(0).species(t), t, false).home)
		_stage = 1


	func poll() -> bool:
		if done:
			return true
		if _stage == 1:
			if not WorkerThreadPool.is_task_completed(_task):
				return false
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			if int(_homes[0]) >= RunRecord.HEAVY and not _force:
				_next()
				return done
			var homes := _homes
			var isl: Island = _isl[0]
			var t := _t
			_group = WorkerThreadPool.add_group_task(func(k: int) -> void:
				homes[k + 1] = Sim.run(isl, Build.of(k + 1).species(t), t, false).home, 63, -1, false, "loose")
			_stage = 2
		elif _stage == 2:
			if not WorkerThreadPool.is_group_task_completed(_group):
				return false
			WorkerThreadPool.wait_for_group_task_completion(_group)
			_group = -1
			_stage = 0
			_judged()
		return done


	func _judged() -> void:
		var h := PackedInt32Array(_homes)
		var j := Loose.judge(h)
		if j.fair or _force:
			_finish(attempt, _dials, h, j)
			return
		if int(j.fit) >= 1 and (_best.is_empty() or int(j.miss) < int(_best.info.miss)):
			_best = {"attempt": attempt, "dials": _dials, "homes": h, "info": j}
		_next()


	func _next() -> void:
		attempt += 1
		if not _best.is_empty() and attempt >= Loose.TRIES:
			_finish(int(_best.attempt), _best.dials, _best.homes, _best.info)
			return
		if attempt >= Loose.MAX_TRIES:
			_force = true
		_begin()


	func _finish(a: int, d: Dictionary, h: PackedInt32Array, j: Dictionary) -> void:
		result = Loose.entry(text, a, d, h)
		info = j
		done = true
