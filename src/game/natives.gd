class_name Natives
extends Node3D
## Four animals live on each island: two species, two of each, made by the same creature system from the island's seed.
## Their genome really carries the piece on this ground (Campaign.ISLANDS[i].natives), so they are the honest hint. View only:
## the sim does not know them, they never block, fight or get eaten. No text, no marker, no outline.
##
## Use:  var n := Natives.new(); parent.add_child(n)
##       n.setup(island_view, isl, player_looks, tuning)       # masks come from Campaign by the island's seed, or pass your own
##       n.start()                                               # places are found by the sim on a worker; animals show up when ready
##       every frame:  n.update(delta, living_positions: PackedVector2Array, wind: 0..1)
## Signals: placed (the places were found and the animals made), noticed (an animal of the herd came near and one turned; the owner may play a sound).
## Each animal rises out of the clay (scale 0 to 1, 0.5 s) once view.revealed(place) > 0.6.
## Leave: free the node; a running worker is waited for.

signal placed
signal noticed

const SCALE := 0.62
const SEE := 4.0
const WANDER := 1.2
const WALK_SPEED := 0.5

var view: IslandView
var isl: Island
var tuning: Tuning
var player: Looks
var masks: Array[int] = []
var animals: Array[Dictionary] = []     # {view, mask, pos, home, state, t, goal, yaw, rise, looks_at}
var places: Array[Dictionary] = []      # {mask, species (0 or 1), pos}
var is_ready := false

var _task := -1
var _result: Array[Dictionary] = []
var _time := 0.0
var _chirp_at := -99.0
var _rng := RandomNumberGenerator.new()


func setup(p_view: IslandView, p_isl: Island, p_player: Looks, p_tuning: Tuning, p_masks: Array = []) -> void:
	view = p_view
	isl = p_isl
	player = p_player
	tuning = p_tuning
	masks.clear()
	if p_masks.size() >= 2:
		for m in p_masks:
			masks.append(int(m))
	else:
		for c in Campaign.ISLANDS:
			if str(c.seed) == isl.seed_text:
				for m in c.natives:
					masks.append(int(m))
	if masks.is_empty():
		masks = [0, 0]
	_rng.seed = hash(isl.seed_text + ":natives")
	transform = view.transform


## Find the places on a worker thread and make the animals when it is done.
func start() -> void:
	if _task >= 0 or is_ready:
		return
	_task = WorkerThreadPool.add_task(func() -> void: _result = find_places(isl, tuning, masks))


## The same, on this thread (tests, or when the owner has time to spare).
func start_now() -> void:
	if is_ready:
		return
	_finish(find_places(isl, tuning, masks))


func _finish(found: Array[Dictionary]) -> void:
	places = found
	is_ready = true
	_make_animals()
	placed.emit()


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


# ----------------------------------------------------------------------------------------------- places

## Two places per species. Runs the sim once per species and walks along the first animal that got home: at 40 % and at 75 % of
## its way the ground is survivable for it by proof. Skips bog for those without fins, ground closer than 3 m to nest or goal,
## and anything closer than 2.5 m to another native. Static, with read-only arguments: safe on a worker thread.
static func find_places(p_isl: Island, t: Tuning, p_masks: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var taken: Array[Vector2] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(p_isl.seed_text + ":native places")
	for k in p_masks.size():
		var mask: int = p_masks[k]
		var sp := Build.of(mask).species(t)
		var rec := Sim.run(p_isl, sp, t, true)
		var walkers: Array[int] = []
		for i in rec.fate.size():
			if rec.fate[i] == 0:
				walkers.append(i)
		var got := 0
		for who in walkers:
			if got >= 2:
				break
			var last := rec.end_tick[who]
			for f in [0.40, 0.75, 0.33, 0.47, 0.68, 0.82, 0.55, 0.25, 0.9]:
				if got >= 2:
					break
				# 40 % and 75 % first; the other fractions are fallbacks
				var tick := clampi(int(last * f), 0, maxi(rec.frames.size() / (Tuning.HERD * RunRecord.STRIDE) - 1, 0))
				var base := (tick * Tuning.HERD + who) * RunRecord.STRIDE
				if base + 1 >= rec.frames.size():
					continue
				var p := Vector2(rec.frames[base], rec.frames[base + 1])
				if not _place_ok(p_isl, p, mask, taken):
					continue
				taken.append(p)
				out.append({"mask": mask, "species": k, "pos": p})
				got += 1
		# not enough places along the way: any dry flat spot on the land that satisfies the rules, nearest the goal side
		var tries := 0
		while got < 2 and tries < 400:
			tries += 1
			var q := Vector2(rng.randf_range(-Island.HX + 2.0, Island.HX - 2.0), rng.randf_range(-Island.HZ + 2.0, Island.HZ - 2.0))
			if _place_ok(p_isl, q, mask, taken) and (mask & Species.FINS != 0 or p_isl.bog[p_isl.node_at(q.x, q.y)] <= 0.0):
				taken.append(q)
				out.append({"mask": mask, "species": k, "pos": q})
				got += 1
	return out


static func _place_ok(p_isl: Island, p: Vector2, mask: int, taken: Array[Vector2]) -> bool:
	var n := p_isl.node_at(p.x, p.y)
	if p_isl.land[n] != 1 or p_isl.rock[n] != 0:
		return false
	if p_isl.bog[n] > 0.02 and mask & Species.FINS == 0:
		return false
	if p.distance_to(p_isl.nest) < 3.0 or p.distance_to(p_isl.goal) < 3.0:
		return false
	if not p_isl.fossils.is_empty() and p.distance_to(p_isl.fossils[0]) < 3.0:
		return false                # the fossil lies there, and they wander about 1.2 m from where they stand
	for q in taken:
		if p.distance_to(q) < 2.5:
			return false
	return true


## Dry, level ground an animal may walk on while it wanders.
func _walkable(p: Vector2) -> bool:
	var n := isl.node_at(p.x, p.y)
	return isl.land[n] == 1 and isl.rock[n] == 0 and isl.bog[n] <= 0.02 and isl.steep[n] < 0.5 and isl.coast[n] > 1.0


# ----------------------------------------------------------------------------------------------- the animals

func _looks_for(k: int) -> Looks:
	var l := Looks.roll("%s:native:%d" % [isl.seed_text, k])
	if _same_colour(l.base, player.base):
		# the next colour in the palette
		var idx := 0
		for c in Looks.COLOURS.size():
			if _same_colour(Looks.COLOURS[c], l.base):
				idx = c
		var c: Color = Looks.COLOURS[(idx + 1) % Looks.COLOURS.size()]
		l.base = c
		l.second = c.lightened(0.28)
	return l


static func _same_colour(a: Color, b: Color) -> bool:
	return absf(a.h - b.h) < 0.05 and absf(a.s - b.s) < 0.25 and absf(a.v - b.v) < 0.25 or \
		Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.2


func _make_animals() -> void:
	var kits := {}
	for pl in places:
		var k: int = pl.species
		var looks := _looks_for(k)
		var build := Build.of(int(pl.mask))
		var v := CreatureView.new()
		if not kits.has(k):
			kits[k] = SpeciesKit.new(build, looks, 4, true)
		v.setup(build, looks, CreatureView.Detail.HERD, kits[k])
		add_child(v)
		v.visible = false
		v.scale = Vector3.ZERO
		var p: Vector2 = pl.pos
		v.position = Vector3(p.x, view.ground(p), p.y)
		var yaw := _rng.randf() * TAU
		v.rotation.y = yaw
		animals.append({"view": v, "mask": pl.mask, "pos": p, "home": p, "state": "stand", "t": _rng.randf_range(1.0, 4.0), "goal": p,
			"yaw": yaw, "rise": -1.0, "attn": 0.0, "kind": _rng.randf()})


## Call every frame. `herd`: where the player's living animals are (island coordinates). wind 0..1.
func update(delta: float, herd: PackedVector2Array, wind := 0.0) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_finish(_result)
	_time += delta
	var ground := func(q: Vector2) -> float: return view.ground(q)
	var chirp_ready := _time - _chirp_at > 5.0
	for a: Dictionary in animals:
		var v: CreatureView = a.view
		if a.rise < 0.0:
			if view.revealed(a.pos) > 0.6:
				a.rise = 0.0
				v.visible = true
			else:
				continue
		a.rise = minf(a.rise + delta / 0.5, 1.0)
		var s := _rise_curve(a.rise) * SCALE
		var moved := 0.0
		# somebody of the herd close by: turn and look
		var near := Vector2.INF
		var best := SEE
		for h in herd:
			var d := h.distance_to(a.pos)
			if d < best:
				best = d
				near = h
		var windy := wind > 0.35
		if near.is_finite():
			a.attn = minf(a.attn + delta * 4.0, 1.0)
			var gy := view.ground(near)
			v.look_at_point(to_global(Vector3(near.x, gy + 0.4, near.y)))
			var to: Vector2 = near - a.pos
			a.yaw = lerp_angle(a.yaw, atan2(-to.x, -to.y), 1.0 - exp(-4.0 * delta))
			if chirp_ready and a.rise >= 1.0:
				chirp_ready = false
				_chirp_at = _time
				Sfx.play("sfx_chirp", 1.0 + (a.kind - 0.5) * 0.3, -12.0)
				noticed.emit()
		else:
			a.attn = maxf(a.attn - delta * 2.0, 0.0)
			a.t -= delta
			if windy:
				a.state = "stand"       # in a gust they lean and stay
				a.t = maxf(a.t, 0.8)
			match a.state:
				"stand":
					_face_camera(a, delta)
					if a.t <= 0.0 and not windy:
						var g := _pick_spot(a.home)
						a.goal = g
						a.state = "out"
				"out", "back":
					var target: Vector2 = a.goal if a.state == "out" else a.home
					var d: Vector2 = target - a.pos
					if d.length() < 0.08:
						if a.state == "out":
							a.state = "back"
							a.t = 0.0
						else:
							a.state = "stand"
							a.t = _rng.randf_range(3.0, 7.0)
					else:
						var step := minf(d.length(), WALK_SPEED * delta)
						a.pos += d.normalized() * step
						moved = step
						a.yaw = lerp_angle(a.yaw, atan2(-d.x, -d.y), 1.0 - exp(-8.0 * delta))
		v.position = Vector3(a.pos.x, view.ground(a.pos), a.pos.y)
		v.rotation.y = a.yaw
		v.scale = Vector3.ONE * maxf(s, 0.0001)
		v.pose({"dt": delta, "time": _time, "moved": moved, "speed": moved / maxf(delta, 0.001), "wind": wind,
			"axis": (v.global_transform.basis.orthonormalized().inverse() * Vector3(-isl.wind_dir.y, 0.0, isl.wind_dir.x)).normalized(),
			"state": RunRecord.State.WALK if moved > 0.0 else RunRecord.State.WAIT, "ground": ground})


## At rest they turn their face more or less towards the player.
func _face_camera(a: Dictionary, delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var c := to_local(cam.global_position)
	var want: float = atan2(-(c.x - a.pos.x), -(c.z - a.pos.y)) + (a.kind - 0.5) * 1.2
	a.yaw = lerp_angle(a.yaw, want, 1.0 - exp(-2.5 * delta))


func _rise_curve(t: float) -> float:
	# 0 to 1 with a little overshoot
	return 1.0 + 2.70158 * pow(t - 1.0, 3.0) + 1.70158 * pow(t - 1.0, 2.0)


func _pick_spot(home: Vector2) -> Vector2:
	for _i in 12:
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(0.5, WANDER)
		var p := home + Vector2(cos(ang), sin(ang)) * r
		if _walkable(p):
			return p
	return home


## How many animals are standing in the open now (for tests and screenshots).
func shown_count() -> int:
	var n := 0
	for a: Dictionary in animals:
		if a.rise >= 0.0:
			n += 1
	return n
