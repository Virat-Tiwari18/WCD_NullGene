extends SceneTree
## Plays whole runs of the leader version without a window: does every island work, how long does it take, who dies of what.
##   godot --headless --path . --script res://tests/wild_bot.gd -- [runs] [first] [gentle]

var _t := Tuning.new()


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
	quit()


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
		var t0 := Time.get_ticks_msec()
		var again := 0
		while sim.time < 1500.0:
			sim.tick(b.wish())
			b.read()
			if sim.over == "won": break
			if sim.over == "gone":
				if not sim.again(): break
				again += 1
				b.reset()
		all += sim.time
		print("  %d %-12s %-5s %5.0f s  pack %d  hearts %.1f  gen %d  again %d  fails %d  deaths %s  meat %d plants %d  gr %d hu %d  [%s]  %d us/tick" % [i + 1, Kin.BARRIERS[sim.isl.barrier], sim.over, sim.time, sim.pack().size(), sim.hearts,
			kins[kins.size() - 1].generation, again, sim.fails, str(b.deaths), sim.meat_eaten, sim.plants_eaten, b.count(2), b.count(1), b.why, (Time.get_ticks_msec() - t0) * 1000.0 / (sim.time * 60.0)])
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
	var waiting := false
	var jump_until := 0.0
	var _astar := AStarGrid2D.new()

	func _init(sim: WildSim, c: int) -> void:
		s = sim
		clay = c
		_grid()

	func reset() -> void:
		path.clear()
		waiting = false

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
				var bad := s.isl.coast[n] < 1.0 or s.isl.rock[n] == 1 or (s.isl.watcher and Vector2(i - 22, j - 16).distance_to(s.isl.stalker) < 2.5)
				var band := s.isl.band(i - 22, j - 16)
				if s.isl.bog[n] > 0.25 and band < 0.3: bad = true
				if s.isl.steep[n] > 0.95 and band < 0.3: bad = true
				_astar.set_point_solid(Vector2i(i, j), bad)

	func read() -> void:
		for e in s.events:
			if e[0] == WildSim.Ev.DIED:
				var b := s.get_beast(e[1])
				if b and b.role == 0: deaths[e[2]] = int(deaths.get(e[2], 0)) + 1
			if e[0] == WildSim.Ev.GREW and s.leader:
				var b := s.get_beast(e[1])
				if b and b.gen > s.leader.gen: s.lead_young(b)
				waiting = false
		s.events.clear()

	func go(to: Vector2) -> Vector2:
		var l := s.leader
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
		return (path[0] - l.pos).limit_length(1.0) if not path.is_empty() else Vector2.ZERO

	func wish() -> WildSim.Wish:
		var w := WildSim.Wish.new()
		var l := s.leader
		if l == null or not l.alive(): return w
		var bar := s.isl.barrier
		var food := 0.0
		var all := s.pack()
		for b in all: food += b.food
		food /= maxf(all.size(), 1)
		if l.pos.distance_to(was) < 0.3: stuck += WildSim.DT
		else:
			stuck = 0.0
			was = l.pos
		# a hunter near: bite back when it is close
		for q in s.beasts:
			if q.role == 1 and q.alive() and q.pos.distance_to(l.pos) < 1.7 and l.cool <= 0.0:
				w.act = true
				why = "fight"
				return w
		if s.beat.kind == "gust" and s.beat.t > -0.6 and not s.crossed: w.crouch = true
		if s.beat.kind == "bird" and s.bird.p.distance_to(l.pos) < 2.0:
			w.run = true
		var able := s.can_pass(l.kin) and l.kin.step(bar) >= 2 or (bar == Kin.WINGS and l.kin.has(Kin.LEGS, false))
		if s.crossed or able and s.isl.side_of(l.pos) >= 0:
			why = "goal"
			_cross(w, l, bar)
			return w
		if not able and s.eggs.is_empty() and not waiting and s.hearts >= s.price_brood():
			why = "to nest"
			w.move = go(s.isl.nest)
			if l.pos.distance_to(s.isl.nest) < 1.3:
				_breed(bar)
				waiting = true
			return w
		if food < 0.62 or not able or all.size() < 4:
			why = "food"
			_forage(w, l)
			return w
		why = "cross"
		_cross(w, l, bar)
		return w

	func _forage(w: WildSim.Wish, l: WildSim.Beast) -> void:
		if l.do == WildSim.Do.EAT: return
		var best := -1
		var bd := 1e9
		for i in s.isl.food.size():
			if s.food_left[i] <= 0 or not s.can_eat(l.kin, i) or s.isl.side_of(s.isl.food[i]) != s.isl.side_of(l.pos): continue
			var d := s.isl.food[i].distance_to(l.pos) - s.food_left[i] * 0.8
			if d < bd:
				bd = d
				best = i
		if best < 0:
			return
		var to := s.isl.food[best]
		if l.pos.distance_to(to) < 0.85:
			if l.food < 0.95: w.act = l.cool <= 0.0
			elif s.food_left[best] <= 0: pass
			return
		w.move = go(to)
		if stuck > 2.5: w.move = Vector2.from_angle(s.time)

	func _breed(g: int) -> void:
		var k: Kin = s.kins[s.kins.size() - 1].copy()
		k.generation += 1
		k.set_step(g, k.step(g) + 1)
		k.design.grow_up()
		while k.clay() > clay:
			var worst := -1
			for f in Kin.COUNT:
				if f != g and k.step(f) > 0 and (worst < 0 or k.step(f) < k.step(worst) or f == Kin.TAIL): worst = f
			if worst < 0: break
			k.set_step(worst, k.step(worst) - 1)
		k.grow()
		s.breed(k, 3)
		var r := RandomNumberGenerator.new()
		r.seed = s.time
		s.answer(s.hunter, true, r)
		s.answer(s.grazer, false, r)

	func _cross(w: WildSim.Wish, l: WildSim.Beast, bar: int) -> void:
		var side := s.isl.side_of(l.pos)
		var x0 := s.isl.band_x(l.pos.y)
		var hw := Island.BAND_HALF[bar]
		if l.stone >= 0:
			if l.pos.x < x0 - 2.2: w.grab = true
			else: w.move = Vector2(-1, 0)
			return
		if s.crossed:
			w.move = go(s.isl.goal)
			if l.pos.distance_to(s.isl.goal) < 0.8: w.move = Vector2.ZERO
			if stuck > 3.0 and l.pos.distance_to(s.isl.goal) > 2.0: w.move = Vector2.from_angle(s.time)
			return
		# to a good place in front of it
		var z := clampf(s.isl.goal.y, -8.0, 8.0)
		if s.wall_hp.size() > 0:
			for i in s.wall_hp.size():
				if s.wall_hp[i] <= 0.0 or s.wall_at[i].distance_to(s.isl.wall[i]) > 1.0:
					z = s.isl.wall[i].y
		var front := Vector2(s.isl.band_x(z) - hw - 1.6, z)
		if side < 0 and l.pos.distance_to(front) > 1.2 and l.pos.x < s.isl.band_x(l.pos.y) - hw - 0.9:
			w.move = go(front)
			if stuck > 3.0: w.move = Vector2.from_angle(s.time)
			return
		var fwd := Vector2(1.0, (z - l.pos.y) * 0.5).normalized()
		w.move = fwd
		w.run = l.breath > 0.3
		match bar:
			Kin.MOUTH:
				var k := s._wall_near(0.9)
				if k >= 0 and absf(s.wall_at[k].y - l.pos.y) < 0.55:
					w.act = l.cool <= 0.0
			Kin.ARMS:
				if s.offers() == "drag" and absf(s.wall_at[s._wall_near(1.15)].y - l.pos.y) < 0.6: w.grab = true
			Kin.WINGS:
				if s.ground(l.pos + fwd * 0.45) < -0.4 and not l.up: w.jump = true
				w.jump_held = true
			Kin.EYES, Kin.FEELERS:
				w.run = false
				for q in s.isl.pits:
					var d := l.pos - q
					if d.length() < 0.95: w.move += d.normalized() * (0.95 - d.length()) * 3.5 + Vector2(0.15, 0.0)
				w.move = w.move.limit_length(1.0)
		if stuck > 2.0 and bar != Kin.MOUTH: w.move = w.move.rotated(sin(s.time * 2.0) * 1.4)
