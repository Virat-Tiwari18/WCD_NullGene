extends SceneTree
## The rules of the leader version, checked without a window. Prints PASS or FAIL per check and exits with the number of fails.
##   godot --headless --path . --script res://tests/wild_core.gd -- [barriers|fight|young|powers|larder|answers|speed|sea|fish|home|rain]

var _t := Tuning.new()
var _fails := 0
var _bot: GDScript


func _init() -> void:
	if not (load("res://src/wild/wild_sim.gd") as GDScript).can_instantiate():
		print("FAIL: the rules do not compile")
		quit(1)
		return
	_bot = load("res://tests/wild_bot.gd")
	var only := OS.get_cmdline_user_args()
	for part: String in ["barriers", "island", "young", "fight", "powers", "larder", "answers", "speed", "sea", "fish", "home", "rain"]:
		if only.is_empty() or part in only: call("_" + part)
	print("%d fails" % _fails)
	quit(_fails)


func check(ok: bool, what: String) -> void:
	if not ok: _fails += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _kin(steps: Dictionary, text := "test", branch := 0) -> Kin:
	var k := Kin.roll(text)
	k.null_gene = -1
	for g: int in steps: k.set_step(g, steps[g])
	k.branch = branch
	k.grow()
	return k


## An island with nothing on it but the barrier, unless said otherwise.
func _sim(seed_text: String, barrier: int, you: Kin, extra := {}) -> WildSim:
	var wind := 0.85 if barrier == Kin.SPIKES else 0.0
	var water := 0.6 if barrier == Kin.FINS else 0.0
	var isl := Island.make_wild(seed_text, wind, water, 0.5, barrier, _t)
	var plan := {"seed": seed_text, "index": 0, "barrier": barrier, "hunters": 0, "grazers": 0, "bird": false}
	plan.merge(extra, true)
	var hunter := _kin({Kin.MOUTH: 1, Kin.LEGS: 1}, seed_text + ":h")
	var grazer := _kin({Kin.EYES: 1}, seed_text + ":g")
	return WildSim.make(isl, plan, [you] as Array[Kin], hunter, grazer, int(plan.get("pack", 4)), float(plan.get("hearts", 0.0)))


## Sets the leader down somewhere, also beyond the barrier, as if it had got there by itself.
## Without `came` the barrier would throw it back (WildSim._kept_out).
func _put(sim: WildSim, p: Vector2) -> void:
	sim.leader.pos = p
	sim.leader.came = 1


func _barriers() -> void:
	for bar in Kin.GATES:
		var name: String = Kin.BARRIERS[bar]
		for seed_n in 2:
			var text := "gate%d:%d" % [bar, seed_n]
			# with the second step
			var sim := _sim(text, bar, _kin({bar: 2}))
			var bot = _bot.Bot.new(sim, 12)
			bot.cross_only = true
			while sim.time < 60.0 and not sim.crossed and sim.over == "":
				sim.tick(bot.wish())
				bot.read()
			check(sim.crossed, "%s (%d): step 2 of %s crosses in %.0f s" % [name, seed_n, Kin.FAMILIES[bar], sim.time])
			# with the first step only
			sim = _sim(text, bar, _kin({bar: 1}))
			bot = _bot.Bot.new(sim, 12)
			bot.cross_only = true
			var told := -1.0
			var wrong := false
			var lost := 0
			var through := -1.0
			while sim.time < 60.0 and sim.over == "":
				sim.tick(bot.wish())
				for e: Array in sim.events:
					if e[0] == WildSim.Ev.MISSING:
						if e[1] == bar:
							if told < 0.0: told = sim.time
						else: wrong = true
				bot.read()
				if sim.crossed and through < 0.0: through = sim.time
			for n: int in bot.deaths.values(): lost += n
			var after := "stays out" if through < 0.0 else "gets through at %.0f s losing %d, %d falls" % [through, lost, sim.fails]
			check(told >= 0.0 and told <= 40.0 and not wrong, "%s (%d): step 1 learns what is missing at %.0f s, then %s" % [name, seed_n, told, after])
			check(through < 0.0 or lost > 0 or sim.fails > 0, "%s (%d): step 1 does not get through for free" % [name, seed_n])


## Every island of twenty runs can be walked: the nest reaches the goal.
func _island() -> void:
	var bad := PackedStringArray()
	for k in 20:
		var plan := RunPlan.make("bot%d" % k)
		for i in 5:
			var s := plan.island(i, _t)
			var a := AStarGrid2D.new()
			a.region = Rect2i(0, 0, Island.NX, Island.NZ)
			a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
			a.update()
			for j in Island.NZ:
				for x in Island.NX:
					var n := j * Island.NX + x
					var far := absf(x - Island.HX - s.band_x(j - Island.HZ)) > Island.BAND_HALF[s.barrier] + 1.2
					a.set_point_solid(Vector2i(x, j), s.coast[n] < 1.0 or s.rock[n] == 1 or (far and (s.bog[n] > 0.4 or s.steep[n] > 1.6)))
			if a.get_id_path(Vector2i(roundi(s.nest.x + Island.HX), roundi(s.nest.y + Island.HZ)), Vector2i(roundi(s.goal.x + Island.HX), roundi(s.goal.y + Island.HZ))).is_empty():
				bad.append("bot%d:%d" % [k, i])
	check(bad.is_empty(), "the goal can be walked to on 100 islands %s" % ", ".join(bad))
	var plan := RunPlan.make("cap")
	var most := 0
	for i in 3:
		var sim := WildSim.make(plan.island(i, _t), plan.islands[i], [plan.you] as Array[Kin], plan.hunter, plan.grazer, 6, 2.0)
		for k in 4: sim._new_hunter()
		for h in sim.beasts:
			if h.role == WildSim.Role.HUNTER: h.food = 0.0
		while sim.time < 150.0 and sim.over == "":
			sim.tick(WildSim.Wish.new())
			most = maxi(most, sim._chasing())
			sim.events.clear()
	check(most >= 1 and most <= 2, "on islands 1 to 3 at most two hunters are after you (seen %d)" % most)


func _young() -> void:
	var sim := _sim("young", Kin.MOUTH, _kin({Kin.MOUTH: 1}))
	var child := sim._add(WildSim.Role.PACK, sim.kins[0], sim.leader.pos + Vector2(2.0, 0.5))
	child.age = 0.0
	child.grown = false
	child.rank = 4
	var w := WildSim.Wish.new()
	for i in 240: sim.tick(w)
	var near := 1e9
	for m in sim.pack(true): near = minf(near, m.pos.distance_to(child.pos))
	check(near < 1.0, "a youngling stays by a grown one (%.2f m)" % near)
	var top := 0.0
	for i in 180:
		w.move = Vector2(0, 1) if i < 90 else Vector2(0, -1)
		w.run = true
		sim.tick(w)
		top = maxf(top, child.vel.length())
	check(top <= child.kin.run * 0.86 and top > 0.3, "it runs slower than the grown (%.2f of %.2f)" % [top, child.kin.run])
	w = WildSim.Wish.new()
	for i in 240:
		child.fear = 1.0
		sim.tick(w)
	near = 1e9
	for m in sim.pack(true): near = minf(near, m.pos.distance_to(child.pos))
	check(near < 0.45, "frightened it hides under one (%.2f m)" % near)
	# a hunter rushes it: a grown one goes for the hunter
	var h := sim._add(WildSim.Role.HUNTER, sim.hunter, child.pos + Vector2(1.9, 0))
	h.mind = WildSim.Mind.RUSH
	h.mind_t = 8.0
	h.prey = child.id
	var full := h.hp
	var picked := sim._pick_prey(h)
	for i in 180: sim.tick(w)
	check(h.hp < full, "the grown ones bite a hunter that rushes a youngling")
	check(picked == child, "a hunter picks the youngling first")
	child.food = 1.0
	while sim.time < 200.0 and child.age < 1.0 and sim.over == "":
		child.food = 1.0
		child.hp = 1.0
		sim.tick(w)
	check(child.grown, "it grows up (%.0f s)" % sim.time)


## A fed pack of five with the first step of a mouth against one hunter, no running away from it.
func _fight() -> void:
	var killed := 0
	var lost := 0
	var trials := 60
	for n in trials:
		var sim := _sim("fight%d" % (n % 6), Kin.TAIL, _kin({Kin.MOUTH: 1}), {"pack": 5})
		sim._r.seed = n * 7919 + 5
		for m in sim.pack(): m.food = 0.9
		var h := sim._add(WildSim.Role.HUNTER, sim.hunter, sim.leader.pos + Vector2.from_angle(n * 0.7) * 2.5)
		h.mind = WildSim.Mind.RUSH
		h.mind_t = 30.0
		h.prey = sim.leader.id
		var start := sim.pack().size()
		while sim.time < 30.0 and h.alive() and sim.over == "":
			var w := WildSim.Wish.new()
			var to := h.pos - sim.leader.pos
			if to.length() < 1.3:
				w.move = to.normalized() * 0.3
				w.act = sim.leader.cool <= 0.0
			elif to.length() < 4.0: w.move = to.normalized()
			sim.tick(w)
			sim.events.clear()
		killed += 0 if h.alive() else 1
		lost += start - sim.pack().size()
	var share := float(killed) / trials
	# hunters give up later since the owner wanted them more dangerous, so more of them stay until the end of the fight
	check(share >= 0.35 and share <= 0.9, "five with jaws of the first kind kill a hunter %.0f%% of the time, losing %.1f" % [share * 100.0, float(lost) / trials])


## One sim per power: the body has it, the key does something.
func _powers() -> void:
	var cases := {
		"heat": {Kin.EYES: 3}, "roar": {Kin.MOUTH: 1}, "lash": {Kin.TAIL: 3}, "charge": {Kin.SHELL: 3}, "dome": {Kin.SHELL: 3}, "dash": {Kin.FINS: 3}, "lure": {Kin.FEELERS: 3},
		"echo": {Kin.EARS: 3}, "blow": {Kin.NOSE: 3}, "stink": {Kin.GLANDS: 2}, "shock": {Kin.GLANDS: 3},
	}
	var hunters := ["heat", "lash", "charge", "lure", "echo"]          # the third step of the hunter's branch
	for power: String in cases:
		var steps: Dictionary = cases[power]
		var gene: int = steps.keys()[0]
		var k := _kin(steps, "power", (1 << gene) if power in hunters else 0)
		if power == "roar": k.generation = 4
		k.grow()
		var sim := _sim("power", Kin.TAIL, k)
		var list := sim.powers(k)
		if not check_has(list, power): continue
		sim.power = list.find(power)
		var me := sim.leader
		me.yaw = 0.0
		var at := me.pos + Vector2(0, -1.0)
		var h := sim._add(WildSim.Role.HUNTER, sim.hunter, at)
		var g := sim._add(WildSim.Role.GRAZER, sim.grazer, me.pos + Vector2(6.0, 0))
		sim._index()
		var was := {"hp": h.hp, "pos": me.pos, "grazer": g.pos.distance_to(me.pos)}
		var w := WildSim.Wish.new()
		w.special = true
		sim.tick(w)
		var runs := 0.0
		w = WildSim.Wish.new()
		for i in 60:
			sim.tick(w)
			runs = maxf(runs, me.vel.length())
		var ok := false
		match power:
			"heat": ok = sim.heat > 0.0 and sim.shown(h) == "heat"
			"roar": ok = h.mind == WildSim.Mind.FLEE and h.pos.distance_to(me.pos) > 1.3
			"lash", "shock": ok = h.hp < was.hp
			"charge": ok = h.hp < was.hp and runs > k.run * 1.3
			"dome": ok = me.hidden > 0.0
			"dash": ok = runs > k.run * 1.3
			"lure": ok = sim.lure > 0.0 and g.pos.distance_to(me.pos) < was.grazer
			"echo": ok = sim.echo > 0.0 and sim.shown(h) == "echo"
			"blow": ok = h.pos.distance_to(me.pos) > 1.6
			"stink": ok = not sim.clouds.is_empty() and h.mind == WildSim.Mind.FLEE
		check(ok, "%s does its work" % power)
	# the third step of the arms: hunters hold what they bite, grazers throw twice as far
	for hunts: bool in [true, false]:
		var hit := {}
		for far: float in [5.0, 13.0]:
			var k := _kin({Kin.ARMS: 3}, "power", (1 << Kin.ARMS) if hunts else 0)
			var sim := _sim("power", Kin.TAIL, k)
			var me := sim.leader
			me.yaw = PI * 0.5
			sim.things.append({"kind": 0, "p": me.pos, "by": me.id, "z": 0.0, "v": Vector2.ZERO, "vz": 0.0})
			me.hold = sim.things.size() - 1
			var h := sim._add(WildSim.Role.HUNTER, sim.hunter, me.pos + Vector2(-far, 0))
			var full := h.hp
			sim._throw(me)
			for i in 90: sim._carried()
			hit[far] = full - h.hp
		check(hit[5.0] > 0.0 and (hit[13.0] > 0.0) == not hunts, "arms of the %s kind throw %s (harm %.2f near, %.2f far)" % ["hunter's" if hunts else "grazer's", "8 m" if hunts else "twice as far", hit[5.0], hit[13.0]])


func check_has(list: Array[String], power: String) -> bool:
	if list.has(power): return true
	check(false, "the body with %s is offered it (%s)" % [power, ", ".join(list)])
	return false


## The bushes: five grazers leave some, nine strip them; with no hunters the grazers multiply.
func _larder() -> void:
	var left := {}
	for count: int in [5, 9]:
		var low := 0.0
		var samples := 0
		for n in 3:
			var sim := _sim("larder%d" % n, Kin.TAIL, _kin({}), {"grazers": count, "pack": 1})
			var w := WildSim.Wish.new()
			_put(sim, Vector2(19.0, 3.5))
			while sim.time < 240.0 and sim.over == "":
				sim.leader.food = 1.0
				sim._grazer_food = 0.0
				sim.tick(w)
				sim.events.clear()
				if sim._tick % 600 == 0 and sim.time > 60.0:
					var all := 0
					var bushes := 0
					for i in sim.food_left.size():
						if sim.isl.food_kind[i] == 3: continue
						all += sim.food_left[i]
						bushes += 4
					low += float(all) / bushes
					samples += 1
		left[count] = low / samples
	check(left[5] > 0.25, "five grazers leave %.0f%% on the bushes" % (left[5] * 100.0))
	check(left[9] < left[5] - 0.1, "nine leave less: %.0f%%" % (left[9] * 100.0))
	var sim := _sim("larder", Kin.TAIL, _kin({}), {"grazers": 5, "pack": 1})
	_put(sim, Vector2(19.0, 3.5))
	var most := 0
	while sim.time < 420.0 and sim.over == "":
		sim.leader.food = 1.0
		sim.tick(WildSim.Wish.new())
		sim.events.clear()
		most = maxi(most, sim._grazers.size())
	check(most > 5 and most <= 9, "with no hunters the grazers multiply, never past nine (%d)" % most)


## What the rivals grow against what you did, over fifty seeds.
func _answers() -> void:
	var lines := [
		["grew a shell", {Kin.SHELL: 2}, {}, Kin.MOUTH, -1],
		["grew legs", {Kin.LEGS: 2}, {}, Kin.LEGS, -1],
		["grew wings", {Kin.WINGS: 2}, {}, Kin.EYES, -1],
		["roared at them", {}, {Kin.MOUTH: 3}, Kin.EARS, -1],
		["bit the hunters", {}, {Kin.SPIKES: 6}, Kin.SHELL, -1],
		["chased the grazers", {}, {Kin.LEGS: 4}, -1, Kin.LEGS],
		["ate meat", {}, {"meat": 10}, -1, Kin.SPIKES],
		["grew arms", {Kin.ARMS: 2}, {}, -1, Kin.WINGS],
	]
	for row: Array in lines:
		var seen := [{}, {}]
		for n in 50:
			var sim := _sim("answer", Kin.TAIL, _kin(row[1]))
			for g: Variant in row[2]:
				if g is String: sim.meat_eaten = row[2][g]
				else: sim.marks[g] = row[2][g]
			var r := RandomNumberGenerator.new()
			r.seed = n + 1
			for side in 2:
				var rival := _kin({}, "rival%d" % n)
				var grown := sim.answer(rival, side == 0, r)
				var name: String = "nothing" if grown < 0 else Kin.FAMILIES[grown]
				seen[side][name] = int(seen[side].get(name, 0)) + 1
		var ok := true
		for side in 2:
			var want: int = row[3 + side]
			if want >= 0: ok = ok and int(seen[side].get(Kin.FAMILIES[want], 0)) >= 25
		check(ok, "you %s. hunters: %s  grazers: %s" % [row[0], _top(seen[0]), _top(seen[1])])


func _top(d: Dictionary) -> String:
	var keys := d.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return d[a] > d[b])
	var out := PackedStringArray()
	for k: String in keys.slice(0, 3): out.append("%s %d" % [k, d[k]])
	return ", ".join(out)


## Twenty animals, the cost of a tick. The time depends on the machine and on what else runs on it, so it is read against a small fixed loop
## timed in between: an idle laptop gives about 21 ticks' worth per 1000 of that loop, and twice that fails.
func _speed() -> void:
	var usec := 0
	var ticks := 0
	var ruler := _ruler()
	for n in 3:
		var plan := RunPlan.make("perf%d" % n)
		var sim := WildSim.make(plan.island(n, _t), plan.islands[n], [plan.you] as Array[Kin], plan.hunter, plan.grazer, 8, 2.0)
		var w := WildSim.Wish.new()
		for k in 1200:
			while sim.beasts.size() < 20: sim._new_grazer()
			w.move = Vector2.from_angle(k * 0.004)
			var t0 := Time.get_ticks_usec()
			sim.tick(w)
			usec += Time.get_ticks_usec() - t0
			ticks += 1
			sim.events.clear()
			if sim.over != "": break
		ruler += _ruler()
	var mean := float(usec) / ticks
	var ratio := mean / (ruler / 4.0) * 1000.0
	print("      a tick with 20 animals: %.0f us, %.1f per 1000 of the fixed loop (%.0f us)" % [mean, ratio, ruler / 4.0])
	check(ratio < 45.0, "a tick is not out of hand (%.1f, about 21 expected)" % ratio)


## How long the fixed loop takes right now, in us.
func _ruler() -> float:
	var list: Array[Vector2] = []
	for i in 64: list.append(Vector2(i, i * 0.5))
	var t0 := Time.get_ticks_usec()
	var sum := 0.0
	for i in 100000: sum += _work(list, i)
	return float(Time.get_ticks_usec() - t0)


func _work(a: Array[Vector2], i: int) -> float:
	var v := a[i & 63] - a[(i * 7) & 63]
	return v.length() + (1.0 if v.x > 0.0 else 0.0)


## A bot with nothing but the body it is given tries the way round. Returns [crossed, eaten, seconds, washed back].
func _try_round(sim: WildSim, end: float, limit: float) -> Array:
	var bot = _bot.Bot.new(sim, 12)
	bot.cross_only = true
	bot.sea = true
	bot.end = end
	var eaten := false
	var washed := 0
	while sim.time < limit and not sim.crossed and sim.over == "" and not eaten and sim.leader:
		sim.tick(bot.wish())
		for e: Array in sim.events:
			if e[0] == WildSim.Ev.EATEN: eaten = true
			if e[0] == WildSim.Ev.ASHORE and sim.leader and e[1] == sim.leader.id: washed += 1
		bot.read()
	return [sim.crossed, eaten, sim.time, washed]


func _sea() -> void:
	for step: int in [1, 2]:
		var kinds := 0
		var all := 0
		var eaten := 0
		var lines := PackedStringArray()
		for bar in Kin.GATES:
			var good := 0
			for seed_n in 2:
				var sim := _sim("gate%d:%d" % [bar, seed_n], bar, _kin({Kin.FINS: step}), {"pack": 1})
				var r := _try_round(sim, 0.0, 150.0)
				if r[0] and not r[1]: good += 1
				if r[1]: eaten += 1
				if not r[0] or r[1] or r[3] > 0: lines.append("%s:%d %s%s washed %d" % [Kin.BARRIERS[bar], seed_n, "crossed" if r[0] else "stays", ", eaten" if r[1] else "", r[3]])
			all += good
			if good == 2: kinds += 1
		var need := 8 if step == 1 else 10
		check(kinds >= need, "with FINS %d a bot gets round %d of 10 kinds (%d of 20, eaten %d) %s" % [step, kinds, all, eaten, "; ".join(lines)])
	var past := PackedStringArray()
	for bar in Kin.GATES:
		for seed_n in 2:
			for end: float in [-1.0, 1.0]:
				# the longest legs, so the deepest wading
				var sim := _sim("gate%d:%d" % [bar, seed_n], bar, _kin({Kin.LEGS: 1} if seed_n == 0 else {}), {"pack": 1})
				if _try_round(sim, end, 60.0)[0]: past.append("%s:%d end %d" % [Kin.BARRIERS[bar], seed_n, int(end)])
	check(past.is_empty(), "without fins nobody gets past any %s" % ", ".join(past))
	# the young stay out of deep water, and a breath runs out
	var sim := _sim("gate4:0", Kin.TAIL, _kin({Kin.FINS: 1}), {"pack": 2})
	var me := sim.leader
	var child := sim.pack()[1]
	child.age = 0.0
	child.grown = false
	var out := me.pos.normalized()
	var w := WildSim.Wish.new()
	me.pos = sim.isl.sea.place(Vector2(-1, 0.5), -0.8)
	child.pos = me.pos + Vector2(0.4, 0)
	out = me.pos.normalized()
	sim._mark_trail(true)
	var dip := false
	for i in 600:
		child.food = 1.0
		child.age = 0.0
		me.breath = 1.0
		w.move = out if me.out < 5.0 else Vector2.ZERO
		sim.tick(w)
		dip = dip or child.swims
		sim.events.clear()
	check(not dip and me.swims, "the young stay out of deep water (it stands %.1f m out, the leader %.1f)" % [child.out, me.out])
	var dry_at := me.landed
	var hp := me.hp
	me.breath = 0.05
	var washed := false
	w.move = Vector2.ZERO
	for i in 120:
		sim.tick(w)
		for e: Array in sim.events:
			if e[0] == WildSim.Ev.ASHORE and e[1] == me.id: washed = true
		sim.events.clear()
		if washed: break
	check(washed and absf(hp - me.hp - 0.34) < 0.05 and me.pos.distance_to(dry_at) < 0.3 and sim.isl.sea.beyond(me.pos) < 0.0, "out of breath costs %.2f and ends on the side it came from" % (hp - me.hp))


## Straight out from the shore on one bearing until something happens.
func _swim_out(a: int, fins: int, run: bool) -> Dictionary:
	var sim := _sim("fish", Kin.TAIL, _kin({Kin.FINS: fins}, "swim", 1 << Kin.FINS), {"pack": 1})
	var dir := Vector2.from_angle(TAU * a / 36.0 + 0.04)
	var me := sim.leader
	_put(sim, sim.isl.sea.place(dir, -0.8))
	me.landed = me.pos
	# where a reef lies before the shore one starts beyond it
	for i in sim.isl.sea.reef:
		var q := sim.isl.sea.rocks[i]
		if Geometry2D.get_closest_point_to_segment(Vector2(q.x, q.y), me.pos, sim.isl.sea.place(dir, 3.0)).distance_to(Vector2(q.x, q.y)) < q.z + 0.3:
			me.pos = sim.isl.sea.place(dir, 4.0)
			break
	var seen := PackedInt32Array()
	var first := -1.0
	var third := -1.0
	var died := -1.0
	var at := 0.0
	var w := WildSim.Wish.new()
	while sim.time < 60.0 and died < 0.0 and sim.over == "":
		var side := dir.orthogonal() * (sin(sim.time * 2.0) if me.vel.length() < 0.3 else 0.0)
		w.move = (dir + side).limit_length(1.0)
		w.run = run
		me.breath = 1.0
		at = sim.isl.sea.beyond(me.pos)
		sim.tick(w)
		for e: Array in sim.events:
			if e[0] == WildSim.Ev.FISH:
				seen.append(e[1])
				if e[1] == 1: first = sim.time
				if e[1] == 3: third = sim.time
			if e[0] == WildSim.Ev.EATEN: died = sim.time
		sim.events.clear()
	if died < 0.0: print("      bearing %d: alive at %.1f m, states %s, pos %s" % [a, at, seen, me.pos])
	var order := seen.find(1) >= 0 and seen.find(2) > seen.find(1) and seen.find(3) > seen.find(2)
	return {"died": died >= 0.0, "at": at, "order": order, "gap": third - first}


func _fish() -> void:
	for row: Array in [[1, false], [1, true], [3, true]]:
		var lo := 99.0
		var hi := 0.0
		var gap := 99.0
		var bad := 0
		for a in 36:
			var r := _swim_out(a, row[0], row[1])
			if not r.died or not r.order: bad += 1
			else:
				lo = minf(lo, r.at)
				hi = maxf(hi, r.at)
				gap = minf(gap, r.gap)
		check(bad == 0 and lo >= 10.5 and hi <= 13.05 and gap >= 3.0, "FINS %d%s swimming straight out dies at %.1f to %.1f m, %.1f s from shadow to strike at least, %d bearings wrong" % [row[0], " fast" if row[1] else "", lo, hi, gap, bad])
	var sim := _sim("fish", Kin.TAIL, _kin({Kin.FINS: 1}), {"pack": 1})
	var me := sim.leader
	_put(sim, sim.isl.sea.place(Vector2(-1, 0.3), 1.0))
	var touched := false
	for i in 3600:
		me.food = 1.0
		sim.tick(WildSim.Wish.new())
		for e: Array in sim.events:
			if e[0] == WildSim.Ev.FISH or e[0] == WildSim.Ev.EATEN: touched = true
		sim.events.clear()
	check(not touched and me.alive(), "standing at 1 m for a minute is never touched")


## A sim with one hunter that has a home, and the leader alone.
func _home_sim(extra := {}) -> WildSim:
	var plan := {"pack": 1, "hunters": 1}
	plan.merge(extra, true)
	for n in 40:
		var sim := _sim("home%d" % n, Kin.SHELL if n % 2 == 0 else Kin.TAIL, _kin({Kin.LEGS: 1}), plan)
		if sim.homes.size() > 0 and int(sim.homes[0].id) >= 0: return sim
	return null


func _home() -> void:
	var with := 0
	for n in 40:
		var sim := _sim("home%d" % n, Kin.SHELL if n % 2 == 0 else Kin.TAIL, _kin({}), {"hunters": 2})
		with += sim.homes.size()
	check(with >= 30, "hunters find a home (%d of 80)" % with)
	for leaves: bool in [false, true]:
		var sim := _home_sim()
		if sim == null:
			check(false, "an island with a home")
			return
		var h := sim.get_beast(int(sim.homes[0].id))
		var mid: Vector2 = sim.homes[0].p
		var me := sim.leader
		var out := (Vector2.ZERO - mid).normalized()
		me.pos = mid + out * 2.6
		var growl := -1.0
		var rush := -1.0
		var ended := -1.0
		var far := 0.0
		var w := WildSim.Wish.new()
		while sim.time < 20.0 and sim.over == "":
			h.food = 1.0
			me.food = 1.0
			me.hp = me.full
			if leaves and growl >= 0.0:
				w.move = out if me.pos.distance_to(mid) < 6.0 else Vector2.ZERO
				if me.vel.length() < 0.5: w.move = out.rotated(1.3)
				w.run = true
			elif rush >= 0.0:
				w.move = out if me.pos.distance_to(mid) < 12.0 else Vector2.ZERO
				w.run = true
			sim.tick(w)
			if leaves and h.mind == WildSim.Mind.RUSH and rush < 0.0: print("      rush at %.1f: leader %.1f from the middle, vel %.1f, dark %.1f" % [sim.time, me.pos.distance_to(mid), me.vel.length(), sim.dark])
			for e: Array in sim.events:
				if e[0] == WildSim.Ev.GROWL and growl < 0.0: growl = sim.time
			sim.events.clear()
			if h.mind == WildSim.Mind.RUSH:
				if rush < 0.0: rush = sim.time
				far = maxf(far, h.pos.distance_to(mid))
			elif rush >= 0.0 and ended < 0.0: ended = sim.time
		if leaves: print("      growl %.1f rush %.1f hunter %.1f leader %.1f from the middle" % [growl, rush, h.pos.distance_to(mid), me.pos.distance_to(mid)])
		if leaves: check(growl >= 0.0 and rush < 0.0, "whoever leaves at the growl is not rushed")
		else:
			check(growl >= 0.0 and rush - growl >= 1.5 and rush - growl <= 2.6, "one that stands still is rushed after %.1f s" % (rush - growl))
			check(ended > 0.0 and far <= WildSim.HOME_R + 5.0, "the chase ends %.1f m from the middle" % far)
	var sim := _home_sim({"grazers": 9})
	var inside := 0
	var h := sim.get_beast(int(sim.homes[0].id))
	sim.leader.pos = sim.isl.nest
	while sim.time < 240.0 and sim.over == "":
		h.food = 1.0
		sim.leader.food = 1.0
		sim.tick(WildSim.Wish.new())
		sim.events.clear()
		if sim.time < 15.0 or sim._tick % 30 != 0: continue
		for g in sim._grazers:
			if g.alive() and g.pos.distance_to(sim.homes[0].p) < WildSim.HOME_R - 0.2: inside += 1
	check(inside == 0, "grazers never enter a home (%d)" % inside)
	sim._die(h, "bite")
	check(int(sim.homes[0].id) < 0, "a dead owner leaves a plain place")
	sim._new_hunter()
	check(int(sim.homes[0].id) >= 0, "a new hunter moves in")


func _rain() -> void:
	var total := 0.0
	for season_n in 5:
		var sim := _sim("rain%d" % season_n, Kin.TAIL, _kin({}), {"index": season_n, "pack": 1})
		var began := -1.0
		var top := 0.0
		var top_wet := 0.0
		var dried := false
		var spells := 0
		while sim.time < 600.0 and sim.over == "":
			sim.leader.food = 1.0
			sim.tick(WildSim.Wish.new())
			for e: Array in sim.events:
				if e[0] == WildSim.Ev.RAIN and e[1]:
					spells += 1
					if began < 0.0: began = sim.time
			sim.events.clear()
			top = maxf(top, sim.rain)
			top_wet = maxf(top_wet, sim.wet)
			dried = dried or (top_wet > 0.9 and sim.wet == 0.0)
		total += spells
		check(began >= 39.9 and top >= 1.0 and top_wet >= 1.0 and dried, "season %d: %d spells, the first at %.0f s, wets and dries" % [season_n, spells, began])
	# five islands with everything on them, a hand that wanders: nothing goes to nowhere
	var bad := 0
	var plan := RunPlan.make("nan")
	for i in 5:
		var k := plan.you.copy()
		k.set_step(Kin.FINS, 1)
		k.grow()
		var sim := WildSim.make(plan.island(i, _t), plan.islands[i], [k] as Array[Kin], plan.hunter, plan.grazer, 6, 2.0)
		var w := WildSim.Wish.new()
		for n in 9000:
			w.move = Vector2.from_angle(n * 0.0021 + sin(n * 0.01))
			w.run = n % 500 < 250
			w.jump = n % 397 == 0
			sim.tick(w)
			sim.events.clear()
			if sim.over != "": break
			if n % 60 == 0:
				for b in sim.beasts:
					if not (b.pos.is_finite() and b.vel.is_finite() and is_finite(b.air) and is_finite(b.breath)): bad += 1
				if not (sim.fish.p as Vector2).is_finite(): bad += 1
	check(bad == 0, "no number goes wrong (%d)" % bad)
