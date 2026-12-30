extends SceneTree
## The rules of the leader version, checked without a window. Prints PASS or FAIL per check and exits with the number of fails.
##   godot --headless --path . --script res://tests/wild_core.gd -- [barriers|fight|young|powers|larder|answers|speed]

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
	for part: String in ["barriers", "island", "young", "fight", "powers", "larder", "answers", "speed"]:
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
	while sim.time < 200.0 and child.age < 1.0:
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
	check(share >= 0.35 and share <= 0.7, "five with jaws of the first kind kill a hunter %.0f%% of the time, losing %.1f" % [share * 100.0, float(lost) / trials])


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
			sim.leader.pos = Vector2(19.0, 0)
			while sim.time < 240.0:
				sim.leader.food = 1.0
				sim._grazer_food = 0.0
				sim.tick(w)
				sim.events.clear()
				if sim._tick % 600 == 0 and sim.time > 60.0:
					var all := 0
					for f in sim.food_left: all += f
					low += float(all) / (sim.food_left.size() * 4)
					samples += 1
		left[count] = low / samples
	check(left[5] > 0.25, "five grazers leave %.0f%% on the bushes" % (left[5] * 100.0))
	check(left[9] < left[5] - 0.1, "nine leave less: %.0f%%" % (left[9] * 100.0))
	var sim := _sim("larder", Kin.TAIL, _kin({}), {"grazers": 5, "pack": 1})
	sim.leader.pos = Vector2(19.0, 0)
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


## Twenty animals, the cost of a tick. Depends on the machine: the target is 350 us.
func _speed() -> void:
	var usec := 0
	var ticks := 0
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
			sim.over = ""
	var mean := float(usec) / ticks
	# how fast this machine calls a function right now, to read the number by
	var t0 := Time.get_ticks_usec()
	for i in 200000: _nothing()
	print("      a tick with 20 animals: %.0f us; 200k empty calls: %d us" % [mean, Time.get_ticks_usec() - t0])
	check(mean < 1200.0, "a tick is not out of hand (%.0f us, target 350 on an idle machine)" % mean)


func _nothing() -> void: pass
