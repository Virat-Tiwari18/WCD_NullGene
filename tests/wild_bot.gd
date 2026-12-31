extends SceneTree
## Plays whole runs of the leader version without a window: does every island work, how long does it take, who dies of what.
##   godot --headless --path . --script res://tests/wild_bot.gd -- [runs] [first] [gentle]

const LIMIT := 900.0             # seconds on one island before the bot gives up
var _t := Tuning.new()
var _stats := {"islands": 0, "won_islands": 0, "time": 0.0, "won_time": 0.0, "egg": 0.0, "eggs_seen": 0, "broods": 0, "pack": 0.0, "pack_n": 0, "deaths": 0, "hunger": 0, "most_hunger": 0,
	"usec": 0, "ticks": 0, "gr": 0, "hu": 0, "no_hu": 0}


func _init() -> void:
	if not (load("res://src/wild/wild_sim.gd") as GDScript).can_instantiate():
		print("FAIL: the rules do not compile")
		quit(1)
		return
	var a := OS.get_cmdline_user_args()
	var runs := int(a[0]) if a.size() > 0 else 3
	var first := int(a[1]) if a.size() > 1 else 0
	var gentle := a.size() > 2 and a[2] == "1"
	var won := 0
	var total := 0.0
	for k in runs:
		var r := play("bot%d" % (first + k), gentle)
		won += 1 if r.won else 0
		total += r.time
		print("run %d: %s, %.1f min" % [first + k, "WON" if r.won else "lost on island %d" % (r.at + 1), r.time / 60.0])
	print("won %d of %d, %.1f min each" % [won, runs, total / runs / 60.0])
	var n := maf(_stats.islands)
	print("SUM %s: islands %d/%d won, %.1f min per won island, first egg %.0f s, broods %.1f, pack %.1f, deaths %.1f per island, hunger %.2f (worst %d), grazers %.1f, hunters %.1f (none left on %d), tick %.0f us" % [
		"gentle" if gentle else "normal", _stats.won_islands, _stats.islands, _stats.won_time / maf(_stats.won_islands) / 60.0, _stats.egg / maf(_stats.eggs_seen), _stats.broods / n,
		_stats.pack / maf(_stats.pack_n), _stats.deaths / n, _stats.hunger / n, _stats.most_hunger, _stats.gr / n, _stats.hu / n, _stats.no_hu, float(_stats.usec) / maf(_stats.ticks)])
	quit()


static func maf(x: float) -> float: return maxf(x, 1.0)


func play(text: String, gentle: bool) -> Dictionary:
	var plan := RunPlan.make(text)
	print("--- %s: null %s, order %s" % [text, Kin.FAMILIES[plan.you.null_gene], str(plan.order.map(func(g: int) -> String: return Kin.FAMILIES[g]))])
	var kins: Array[Kin] = [plan.you]
	var all := 0.0
	var count := 4
	for i in 5:
		var sim := WildSim.make(plan.island(i, _t), plan.islands[i], kins, plan.hunter, plan.grazer, count, 2.0)
		sim.gentle = gentle
		var b := Bot.new(sim, plan.islands[i].clay)
		var again := 0
		var egg := -1.0
		var ticks := 0
		var usec := 0
		while sim.time < LIMIT:
			var w := b.wish()
			var t0 := Time.get_ticks_usec()
			sim.tick(w)
			usec += Time.get_ticks_usec() - t0
			ticks += 1
			b.read()
			if egg < 0.0 and b.broods > 0: egg = sim.time
			if ticks % 600 == 0:
				_stats.pack += sim.pack().size()
				_stats.pack_n += 1
			if sim.over == "won": break
			if sim.over == "gone":
				if not sim.again(): break
				again += 1
				b.reset()
		all += sim.time
		var deaths := 0
		for k: String in b.deaths: deaths += int(b.deaths[k])
		var hunger := int(b.deaths.get("hunger", 0))
		_stats.islands += 1
		_stats.deaths += deaths
		_stats.hunger += hunger
		_stats.most_hunger = maxi(_stats.most_hunger, hunger)
		_stats.broods += b.broods
		if egg >= 0.0:
			_stats.egg += egg
			_stats.eggs_seen += 1
		if sim.over == "won":
			_stats.won_islands += 1
			_stats.won_time += sim.time
		_stats.usec += usec
		_stats.ticks += ticks
		_stats.gr += b.count(2)
		_stats.hu += b.count(1)
		_stats.no_hu += 1 if b.count(1) == 0 else 0
		print("  %d %-12s %-5s %4.0f s  egg %4.0f  broods %d  pack %d  hearts %.1f  again %d  fails %d  deaths %s  gr %d hu %d  [%s]  %d us" % [i + 1, Kin.BARRIERS[sim.isl.barrier], sim.over, sim.time, egg, b.broods,
			sim.pack().size(), sim.hearts, again, sim.fails, str(b.deaths), b.count(2), b.count(1), b.why, usec / maxi(ticks, 1)])
		if sim.over != "won": return {"won": false, "at": i, "time": all}
		count = clampi(sim.pack().size(), 3, 8)
	return {"won": true, "at": 5, "time": all}


class Bot:
	var s: WildSim
	var clay := 6
	var path := PackedVector2Array()
	var goal := Vector2.INF
	var next := 0.0
	var deaths := {}
	var why := ""
	var stuck := 0.0
	var was := Vector2.ZERO
	var broods := 0
	var other := false                 # grows the second answer to the barrier, not the first
	var how: Array = []                # WildSim.STRONG or MANY; empty is three ordinary eggs
	var site := -2                     # builds a nest on this kind of place first (WildSim.Site), -2 never
	var cross_only := false            # for tests: nothing but the barrier
	var sense := 0.0                   # seconds until it notices a hunter
	var sea := false                   # no other way through: round the reef
	var greedy := false                # goes into homes
	var end := 0.0                     # which end of the barrier, -1 or 1; 0 picks the goal's side
	var leg := 0                       # where on the way round it is
	var way := PackedVector2Array()
	var homes_known := {}              # index of a home it has heard or seen
	var _astar := AStarGrid2D.new()

	func _init(sim: WildSim, c: int) -> void:
		s = sim
		clay = c
		_grid()

	func reset() -> void:
		path.clear()
		leg = 0

	func count(role: int) -> int:
		var n := 0
		for b in s.beasts: if b.role == role and b.alive(): n += 1
		return n

	func _grid() -> void:
		_astar.region = Rect2i(0, 0, Island.NX, Island.NZ)
		_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_astar.update()
		for j in Island.NZ:
			for i in Island.NX:
				var n := j * Island.NX + i
				var band := s.isl.band(i - 22, j - 16)
				var bad := s.isl.coast[n] < 1.0 or s.isl.rock[n] == 1 or (s.isl.watcher and Vector2(i - 22, j - 16).distance_to(s.isl.stalker) < 2.5)
				if band > 0.3 or (band < 0.3 and (s.isl.bog[n] > 0.4 or s.isl.steep[n] > 0.95)): bad = true
				_astar.set_point_solid(Vector2i(i, j), bad)
				if s.isl.bog[n] > 0.1: _astar.set_point_weight_scale(Vector2i(i, j), 4.0)
		# without webs and long legs a pond is a wall
		if s.leader.kin.step(Kin.FINS) >= 2 or s.leader.kin.step(Kin.LEGS) >= 2: return
		for j in Island.NZ:
			for i in Island.NX:
				if s.isl.bog[j * Island.NX + i] > 0.25: _astar.set_point_solid(Vector2i(i, j), true)

	## Nobody with eyes walks on into deep water that is not the barrier: along its edge instead.
	func dry_way(v: Vector2) -> Vector2:
		var l := s.leader
		if v.length() < 0.1 or s.isl.barrier == Kin.FINS or WildSim._wades(l.kin) or l.up or s.at_sea(l.pos): return v
		if s.depth(l.pos + v.normalized() * 0.9) <= 0.3 and s.depth(l.pos + v.normalized() * 0.45) <= 0.3: return v
		for a: float in [0.6, -0.6, 1.2, -1.2, 1.8, -1.8, 2.5, -2.5, PI]:
			var q := v.rotated(a * (1.0 if int(s.time / 6.0) % 2 == 0 else -1.0))
			if s.depth(l.pos + q.normalized() * 0.9) <= 0.25 and s.depth(l.pos + q.normalized() * 0.45) <= 0.25: return q
		return v

	func read() -> void:
		for e in s.events:
			if e[0] == WildSim.Ev.DIED:
				var b := s.get_beast(e[1])
				if b and b.role == 0: deaths[e[2]] = int(deaths.get(e[2], 0)) + 1
			if e[0] == WildSim.Ev.BRED: broods += 1
			if e[0] == WildSim.Ev.GROWL:
				var h := s.get_beast(e[1])
				if h and h.den >= 0: _know(h.den)
			if e[0] == WildSim.Ev.GREW and s.leader:
				var b := s.get_beast(e[1])
				if b and b.gen > s.leader.gen: s.lead_young(b)
		s.events.clear()

	## A home it knows costs a long way round.
	func _know(i: int) -> void:
		if greedy or homes_known.has(i): return
		homes_known[i] = true
		var h := s.homes[i]
		for j in Island.NZ:
			for x in Island.NX:
				if Vector2(x - 22, j - 16).distance_to(h.p) < float(h.r) + 0.5: _astar.set_point_weight_scale(Vector2i(x, j), 8.0)
		path.clear()

	## The known home with a living owner this place is in, or -1.
	func _in_home(p: Vector2, more := 0.0) -> int:
		for i: int in homes_known:
			if int(s.homes[i].id) >= 0 and p.distance_to(s.homes[i].p) < float(s.homes[i].r) + more: return i
		return -1

	## Along the shore to the reef, round it just outside its rocks, and back to land.
	func _lay_way() -> void:
		var isl := s.isl
		var z_end := end if end != 0.0 else (1.0 if isl.goal.y >= 0.0 else -1.0)
		var x0 := 1e9
		var x1 := -1e9
		var z := 0.0
		var count_n := 0
		var deep := 0.0
		for i in isl.sea.reef:
			var q := isl.sea.rocks[i]
			if signf(q.y) != z_end: continue
			x0 = minf(x0, q.x - q.z)
			x1 = maxf(x1, q.x + q.z)
			z += q.y
			count_n += 1
			deep = maxf(deep, isl.sea.beyond(Vector2(q.x, q.y)) + q.z)
		z /= maxf(count_n, 1)
		var out := deep + 0.35 if s._fins(s.leader) > 0 else 6.0
		way = PackedVector2Array([isl.sea.place(Vector2(x0 - 0.4, z), -0.9), isl.sea.place(Vector2(x0 - 0.4, z), out),
			isl.sea.place(Vector2((x0 + x1) * 0.5, z), out), isl.sea.place(Vector2(x1 + 0.3, z), out), isl.sea.place(Vector2(x1 + 1.0, z), -1.3)])

	func _round(w: WildSim.Wish, l: WildSim.Beast) -> void:
		if way.is_empty(): _lay_way()
		if leg == 0:
			w.move = go(way[0])
			if l.pos.distance_to(way[0]) < 0.8: leg = 1
			return
		# washed back: from the start of the way again
		if l.winded and not l.swims and l.pos.x < way[2].x: leg = 0
		if leg >= way.size():
			w.move = go(s.isl.goal)
			return
		var to := way[leg]
		if l.pos.distance_to(to) < 0.6 or (leg >= 2 and leg < 4 and l.pos.x > to.x - 0.2): leg += 1
		# a breath before the deep part
		if leg == 1 and not l.swims and l.breath < 0.97 and l.out > -0.5: return
		w.move = (to - l.pos).normalized()
		var left := l.pos.distance_to(to)
		for i in range(mini(leg, way.size() - 1), way.size() - 1): left += way[i].distance_to(way[i + 1])
		w.run = not l.swims or l.breath * l.kin.lungs > 0.047 * maxf(left - 2.5, 1.0) + 0.05
		if stuck > 1.5: w.move = w.move.rotated(sin(s.time * 2.0) * 1.4)

	func go(to: Vector2) -> Vector2:
		var l := s.leader
		# the grid calls the back of the cliff a wall: whoever is over it just walks down
		if s.crossed and s.isl.side_of(l.pos) == 1 and s.isl.steep[s.isl.node_at(l.pos.x, l.pos.y)] > 0.55 and stuck < 2.5: return Vector2(1.0, clampf((to.y - l.pos.y) * 0.1, -0.5, 0.5)).normalized()
		if goal.distance_to(to) > 0.7 or path.is_empty() or s.time > next:
			goal = to
			next = s.time + 3.0
			var a := Vector2i(clampi(roundi(l.pos.x + 22), 0, 44), clampi(roundi(l.pos.y + 16), 0, 32))
			var b := Vector2i(clampi(roundi(to.x + 22), 0, 44), clampi(roundi(to.y + 16), 0, 32))
			_astar.set_point_solid(a, false)
			_astar.set_point_solid(b, false)
			path.clear()
			for q in _astar.get_id_path(a, b, true): path.append(Vector2(q.x - 22, q.y - 16))
			if path.size() > 1: path.remove_at(0)
			path.append(to)
		while path.size() > 1 and l.pos.distance_to(path[0]) < 0.6: path.remove_at(0)
		var out := (path[0] - l.pos).limit_length(1.0) if not path.is_empty() else Vector2.ZERO
		if stuck > 2.5: out = Vector2.from_angle(s.time * 1.7)
		return out

	## Whether this body gets over the barrier.
	func able(k: Kin) -> bool:
		var bar := s.isl.barrier
		return k.passes(bar) > 0

	## The family it grows to get past this barrier.
	func pick(bar: int, k: Kin) -> int:
		var all := k.answers(bar)
		return all[1] if other and all.size() > 1 else bar

	func wish() -> WildSim.Wish:
		var w := _think()
		if s.leader and s.leader.alive(): w.move = dry_way(w.move)
		return w

	func _think() -> WildSim.Wish:
		var w := WildSim.Wish.new()
		var l := s.leader
		if l == null or not l.alive(): return w
		if l.pos.distance_to(was) < 0.3: stuck += WildSim.DT
		else:
			stuck = 0.0
			was = l.pos
		if stuck > 4.0:
			stuck = 0.0
			path.clear()
		if s.beat.kind == "gust" and s.beat.t > -0.6 and s.isl.side_of(l.pos) < 0: w.crouch = true      # also whoever went back over the storm
		if cross_only:
			why = "cross"
			if sea and not s.crossed: _round(w, l)
			else: _cross(w, l, s.isl.barrier)
			return w
		# homes: it learns them, runs out at a growl and keeps away unless it starves
		for i in s.homes.size():
			var owner: WildSim.Beast = s.get_beast(int(s.homes[i].id)) if int(s.homes[i].id) >= 0 else null
			if owner and owner.pos.distance_to(s.homes[i].p) < 3.0 and l.pos.distance_to(owner.pos) < 6.0: _know(i)
		var inside := -1 if greedy or l.food < 0.2 else _in_home(l.pos, 0.3)
		if inside >= 0:
			why = "out of a home"
			w.move = (l.pos - (s.homes[inside].p as Vector2)).normalized()
			w.run = l.breath > 0.2
			return w
		var grown := 0
		var young := 0
		var food := 0.0
		var mid := Vector2.ZERO
		var all := s.pack()
		for b in all:
			food += b.food
			mid += b.pos
			if b.young(): young += 1
			else: grown += 1
		food /= maxf(all.size(), 1)
		mid /= maxf(all.size(), 1)
		if s.beat.kind == "bird" and s.bird.p.distance_to(l.pos) < 2.0: w.run = true
		var danger: WildSim.Beast = null
		for q in s.beasts:
			if q.role == 1 and q.alive() and q.mind != WildSim.Mind.FLEE and q.pos.distance_to(l.pos) < 2.2:
				danger = q
				break
		if danger and s.isl.band(l.pos.x, l.pos.y) < 0.2:
			sense += WildSim.DT
			if sense > 0.35:
				why = "fight"
				var d := l.pos.distance_to(danger.pos)
				var to := (danger.pos - l.pos).normalized()
				if l.hp < 0.45 * WildSim.most_hp(l): w.move = (mid - l.pos).normalized() if mid.distance_to(l.pos) > 0.6 else -to
				elif s.pack(true).size() < 3 and d < 3.0:
					# too few to fight: get away
					w.move = go((l.pos - to * 3.0).clamp(Vector2(-19, -13), Vector2(19, 13)))
					w.run = true
					return w
				elif d < 1.3:
					w.move = to * 0.3
					w.act = l.cool <= 0.0
				else: w.call = fmod(s.time, 2.0) < WildSim.DT
				if d < 1.3 or l.hp < 0.45 * WildSim.most_hp(l): return w
		else: sense = 0.0
		var bar := s.isl.barrier
		var ready := able(l.kin)
		if sea and not ready and not s.crossed and s._fins(l) > 0:
			why = "round"
			_round(w, l)
			return w
		var side := s.isl.side_of(l.pos)
		if (s.crossed and side >= 0) or (ready and side >= 0):
			why = "goal"
			_cross(w, l, bar)
			return w
		var want_egg := s.eggs.is_empty() and young == 0 and (not ready or broods == 0 or (broods < 2 and all.size() < 5))
		if want_egg and site > -1 and side < 0:
			var to := Vector2.INF
			for i in s.isl.sites.size():
				if s.site_kind[i] == site and s.isl.side_of(s.isl.sites[i]) < 0: to = s.isl.sites[i]
			for n in s.nests: if int(n.kind) == site: to = Vector2.INF
			if to.is_finite():
				if s.hearts >= s.price_nest():
					w.move = go(to)
					if l.pos.distance_to(to) < 1.2: w.grab = s._tick % 30 == 0
				else: _forage(w, l, false, mid)
				return w
		if want_egg and s.hearts >= s.price_brood() and (food > 0.45 or s.hearts > s.price_brood() + 2.0):
			why = "to nest"
			var at: Vector2 = s.nests[0].p
			for n in s.nests: if (l.pos.distance_to(n.p) < l.pos.distance_to(at) and site < -1 or int(n.kind) == site) and s.isl.side_of(n.p) < 0: at = n.p
			w.move = go(at)
			if l.pos.distance_to(at) < 1.3: _breed(pick(bar, l.kin) if not ready else _extra(l.kin, bar))
			return w
		# hungry, or waiting for the young to grow, or not able yet
		var short := all.size() < 4 and s.hearts < s.price_brood()
		if food < 0.6 or not ready or young > 0 and s.time < 700.0 or short:
			why = "food"
			_forage(w, l, young > 0, mid)
			return w
		if l.breath < 0.25 and side < 0: w.run = false
		why = "cross"
		_cross(w, l, bar)
		return w

	## Something useful for a second brood.
	func _extra(k: Kin, bar: int) -> int:
		for g: int in [Kin.MOUTH, Kin.SHELL, Kin.LEGS, Kin.TAIL, Kin.EYES]:
			if g != k.null_gene and g != bar and k.step(g) < 1: return g
		for g: int in [Kin.MOUTH, Kin.SHELL, Kin.LEGS]:
			if g != k.null_gene and g != bar and k.step(g) < 2: return g
		return bar

	func _forage(w: WildSim.Wish, l: WildSim.Beast, guard: bool, mid: Vector2) -> void:
		if l.do == WildSim.Do.EAT: return
		if l.food > 0.92 and mid.distance_to(l.pos) > 1.5:
			w.move = go(mid)
			return
		var best := -1
		var bd := 1e9
		for i in s.isl.food.size():
			var at := s.isl.food[i]
			if s.food_left[i] <= 0 or not s.can_eat(l.kin, i) or s.isl.side_of(at) != s.isl.side_of(l.pos): continue
			var d := at.distance_to(l.pos) - s.food_left[i] * 0.8
			if guard: d += at.distance_to(s.nests[s.home_nest].p) * 0.7
			for q in s.beasts:
				if q.role == 1 and q.alive() and q.pos.distance_to(at) < 3.0: d += 5.0
			if l.food >= 0.3 and _in_home(at, 0.5) >= 0: d += 60.0
			if d < bd:
				bd = d
				best = i
		for m in s.meats:
			if m.left > 0 and l.pos.distance_to(m.p) < 4.0:
				if l.pos.distance_to(m.p) < 0.7: w.grab = l.cool <= 0.0
				else: w.move = go(m.p)
				return
		if best < 0:
			w.move = go(mid)
			return
		var to := s.isl.food[best]
		if l.pos.distance_to(to) < 0.85:
			# eating shares crumbs: wait until the others are round the bush
			if l.food < 0.98: w.grab = l.cool <= 0.0
			return
		w.move = go(to)

	func _breed(g: int) -> void:
		var k: Kin = s.kins[s.kins.size() - 1].copy()
		if g < 0 or g == k.null_gene: return
		k.generation += 1
		var bar := s.isl.barrier
		# what answers the island comes as strong as it has to be, everything else one step at a time
		k.set_step(g, maxi(k.step(g) + 1, Kin.need(bar, g) if g in k.answers(bar) and k.passes(bar) == 0 else 0))
		k.design.grow_up()
		if g == int(Kin.OTHER[bar][0]) and k.step(g) == 3:
			k.branch = k.branch | (1 << g) if int(Kin.OTHER[bar][2]) == 1 else k.branch & ~(1 << g)
		while k.clay() > clay:
			var worst := -1
			for f in Kin.COUNT:
				if f != g and f != bar and k.step(f) > 0 and (worst < 0 or k.step(f) < k.step(worst) or f == Kin.TAIL): worst = f
			if worst < 0: break
			k.set_step(worst, k.step(worst) - 1)
		k.grow()
		if how.is_empty(): s.breed(k, 3)
		else: s.breed(k, int(how[0]), how)
		var r := RandomNumberGenerator.new()
		r.seed = int(s.time)
		s.answer(s.hunter, true, r)
		s.answer(s.grazer, false, r)

	## To a place in front of the barrier that is dry, not into the pond that lies there.
	func _cross(w: WildSim.Wish, l: WildSim.Beast, bar: int) -> void:
		var was_goal := s.isl.goal
		if not s.crossed and s.wall_hp.is_empty() and s.isl.side_of(l.pos) <= 0 and not WildSim._wades(l.kin) and bar != Kin.FINS:
			var z0 := clampf(was_goal.y, -8.0, 8.0)
			for k in 17:
				var z := clampf(z0 + (k + 1) / 2 * (1.0 if k % 2 == 0 else -1.0), -9.0, 9.0)
				var x := s.isl.band_x(z) - Island.BAND_HALF[bar]
				var wet := 0.0
				for q: float in [-2.6, -1.6, -0.9, -0.4]: wet = maxf(wet, s.depth(Vector2(x + q, z)))
				if wet < 0.2:
					s.isl.goal = Vector2(was_goal.x, z)
					break
		_over_it(w, l, bar)
		s.isl.goal = was_goal

	func _over_it(w: WildSim.Wish, l: WildSim.Beast, bar: int) -> void:
		var side := s.isl.side_of(l.pos)
		var hw := Island.BAND_HALF[bar]
		if l.stone >= 0:
			if l.pos.x < s.isl.band_x(l.pos.y) - 2.4: w.grab = true
			else: w.move = Vector2(-1, 0)
			return
		if s.crossed and side >= 0:
			# straight out of the barrier first: there is no path from inside it
			w.move = Vector2(1, 0) if l.pos.x < s.isl.band_x(l.pos.y) + hw + 1.0 else go(s.isl.goal)
			if l.pos.distance_to(s.isl.goal) < 0.8:
				w.move = Vector2.ZERO
				w.call = fmod(s.time, 6.0) < WildSim.DT
			return
		# to a good place in front of it
		var z := clampf(s.isl.goal.y, -8.0, 8.0)
		if s.wall_hp.size() > 0:
			var gap := 1e9
			for i in s.wall_hp.size():
				if (s.wall_hp[i] <= 0.0 or s.wall_at[i].distance_to(s.isl.wall[i]) > 1.0) and absf(s.isl.wall[i].y - l.pos.y) < gap:
					gap = absf(s.isl.wall[i].y - l.pos.y)
					z = s.isl.wall[i].y
		var front := Vector2(s.isl.band_x(z) - hw - 1.6, z)
		if side < 0 and l.pos.distance_to(front) > 1.2 and l.pos.x < s.isl.band_x(l.pos.y) - hw - 0.9:
			w.move = go(front)
			return
		var fwd := Vector2(1.0, clampf((z - l.pos.y) * 0.5, -1.0, 1.0)).normalized()
		w.move = fwd
		w.run = l.breath > 0.3
		var how := l.kin.passes(bar)
		if how == 2:
			var u := l.pos.x - (s.isl.band_x(l.pos.y) - hw)
			match bar:
				Kin.MOUTH, Kin.FINS, Kin.LEGS, Kin.TAIL: pass
				Kin.ARMS:
					var k := s._wall_near(0.9)
					if k >= 0 and absf(s.wall_at[k].y - l.pos.y) < 0.55: w.act = l.cool <= 0.0
				Kin.SPIKES:
					w.crouch = true
				Kin.EYES:
					if u > -1.6 and s.echo < 0.6: w.call = true
				Kin.SHELL:
					if u > -0.9 and l.hidden < 0.4:
						w.special = s._tick % 6 == 0
						if l.breath < 0.3: w.move = Vector2.ZERO
					w.run = false
		match bar if how != 2 or bar in [Kin.EYES, Kin.WINGS, Kin.FEELERS] else -1:
			Kin.MOUTH:
				var k := s._wall_near(0.9)
				if k >= 0 and absf(s.wall_at[k].y - l.pos.y) < 0.55: w.act = l.cool <= 0.0
			Kin.ARMS:
				var k := s._wall_near(1.15)
				if s.offers() == "drag" and absf(s.wall_at[k].y - l.pos.y) < 0.6 and s.wall_at[k].distance_to(s.isl.wall[k]) < 1.0: w.grab = true
			Kin.WINGS:
				w.jump_held = true
				var u := l.pos.x - s.isl.band_x(l.pos.y)
				if not l.up and u < 0.0 and s.ground(l.pos + fwd * 0.3) < 1.1 and u > -2.4:
					# at the lip: jump with a run-up, else step back and take one
					if l.vel.x > 1.2 and s.ground(l.pos) > 1.0 and l.breath > 0.2: w.jump = true
					else: w.move = Vector2(-1.0, 0.0)
			Kin.EYES, Kin.FEELERS:
				w.run = false
				# it only steps round what it can know about
				for i in s.isl.pits.size():
					if not s.notices(l.kin) and s.echo <= 0.0 and not s.known.has(i): continue
					var d := l.pos - s.isl.pits[i]
					if d.length() < 0.95: w.move += d.normalized() * (0.95 - d.length()) * 3.5 + Vector2(0.15, 0.0)
				w.move = w.move.limit_length(1.0)
		if stuck > 2.0 and bar != Kin.MOUTH: w.move = w.move.rotated(sin(s.time * 2.0) * 1.4)
