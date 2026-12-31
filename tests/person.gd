extends RefCounted
## Two players for the balance and fuzz tests: Eye (the bot of tests/wild_bot.gd, sees everything at once) and Person (late, clumsy, looks round, tries the barrier first).
const Base := preload("res://tests/wild_bot.gd").Bot

class Eye extends Base:
	var m: Dictionary = {}
	var person := false
	var r := RandomNumberGenerator.new()
	var heir_t := 0.0
	var last := 0.0
	var gaps := 0.0
	var gap_max := 0.0
	func _init(sim: WildSim, c: int, sd: int) -> void:
		super(sim, c)
		r.seed = sd
		m = {"fail": -1.0, "eggs": -1.0, "able": -1.0, "cross": -1.0, "bites": 0, "lead_bites": 0, "warns": 0, "chase": 0.0, "low": 1.0, "nest": -1.0, "eaten": 0, "kills": 0, "took": 0, "lost_kept": 0, "wait": 0.0}
		if able(s.leader.kin): m.able = 0.0
	func _grid() -> void:
		super()
		if s.leader.kin.step(Kin.FINS) >= 2 or s.leader.kin.step(Kin.LEGS) >= 2: return
		for j in Island.NZ: for i in Island.NX:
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
		super(w, l, bar)
		s.isl.goal = was_goal
	func wish() -> WildSim.Wish:
		var w := super()
		if s.leader and s.leader.alive(): w.move = dry_way(w.move)
		return w
	## The grid of the bot calls the back of the cliff a wall. Whoever is over it just walks down.
	func go(to: Vector2) -> Vector2:
		var l := s.leader
		if s.crossed and s.isl.side_of(l.pos) == 1 and s.isl.steep[s.isl.node_at(l.pos.x, l.pos.y)] > 0.55 and stuck < 2.5: return Vector2(1.0, clampf((to.y - l.pos.y) * 0.1, -0.5, 0.5)).normalized()
		return super(to)
	func read() -> void:
		var hot := false
		for e: Array in s.events:
			match int(e[0]):
				WildSim.Ev.DIED:
					var b := s.get_beast(e[1])
					if b and b.role == 0:
						deaths[e[2]] = int(deaths.get(e[2], 0)) + 1
						hot = true
					elif b and b.role == 1: m.kills += 1
				WildSim.Ev.BRED:
					broods += 1
					hot = true
					if m.eggs < 0.0: m.eggs = s.time
				WildSim.Ev.GROWL:
					var h := s.get_beast(e[1])
					if h and h.den >= 0: _know(h.den)
					hot = true
				WildSim.Ev.FAILED:
					hot = true
					if m.fail < 0.0: m.fail = s.time
				WildSim.Ev.NEST:
					hot = true
					if m.nest < 0.0: m.nest = s.time
				WildSim.Ev.BITE:
					var b := s.get_beast(e[2])
					var a := s.get_beast(e[1])
					if b and b.role == 0:
						m.bites += 1
						if b == s.leader: m.lead_bites += 1
						hot = true
					if a and a.role == 0: hot = true
				WildSim.Ev.WARN:
					if str(e[1]) != "hunter" or true:
						m.warns += 1
						hot = true
				WildSim.Ev.ATE: hot = hot or (s.leader != null and int(e[1]) == s.leader.id)
				WildSim.Ev.TOOK: m.took += 1
				WildSim.Ev.BORN, WildSim.Ev.GREW, WildSim.Ev.LEADER, WildSim.Ev.FIND, WildSim.Ev.GUST, WildSim.Ev.BIRD, WildSim.Ev.CHEW, WildSim.Ev.GAP, WildSim.Ev.HEART, WildSim.Ev.ROAR, WildSim.Ev.ECHO, WildSim.Ev.STINK, WildSim.Ev.FELL: hot = true
		s.events.clear()
		if hot or s.over != "":
			var g := s.time - last
			if g > 8.0: gaps += g - 8.0
			gap_max = maxf(gap_max, g)
			last = s.time
		if s.crossed and m.cross < 0.0: m.cross = s.time
		if s.leader and s.leader.alive():
			m.low = minf(m.low, s.leader.hp / s.leader.full)
			if s._chasing() > 0: m.chase += WildSim.DT
			if s.crossed and s.leader.pos.distance_to(s.isl.goal) < 1.5: m.wait += WildSim.DT
			var best: WildSim.Beast = null
			for b in s.pack(true): if b.gen > s.leader.gen and (best == null or b.gen > best.gen): best = b
			if best:
				heir_t += WildSim.DT
				if heir_t > (4.0 if person else 0.0):
					heir_t = 0.0
					s.lead_young(best)
			else: heir_t = 0.0
			if m.able < 0.0 and able(s.leader.kin): m.able = s.time


class Person extends Eye:
	var line: Array[Vector2] = []
	var alarm := 0.0
	var rest := 0.0
	var next_rest := 15.0
	var act_t := 0.0
	var grab_t := 0.0
	func _init(sim: WildSim, c: int, sd: int) -> void:
		super(sim, c, sd)
		person = true
	func wish() -> WildSim.Wish:
		var l := s.leader
		if l == null or not l.alive(): return WildSim.Wish.new()
		var near := 99.0
		for q in s.beasts: if q.role == 1 and q.alive(): near = minf(near, q.pos.distance_to(l.pos))
		if near < 2.4: alarm += WildSim.DT
		else: alarm = 0.0
		if alarm < 0.9: sense = 0.0
		# nobody knows what is missing before having tried
		var first := s.missing < 0 and not able(l.kin) and not s.crossed and s.fails < 1
		cross_only = first and near > 3.0
		var w := super()
		cross_only = false
		act_t -= WildSim.DT
		grab_t -= WildSim.DT
		if w.act:
			if act_t > 0.0: w.act = false
			else:
				act_t = 0.7
				if near < 3.0 and r.randf() < 0.3: w.act = false
		if w.grab:
			if grab_t > 0.0: w.grab = false
			else: grab_t = 0.5
		var crossing := s.isl.band(l.pos.x, l.pos.y) > 0.0
		if near > 5.0 and not crossing and not l.up:
			next_rest -= WildSim.DT
			if next_rest <= 0.0:
				rest = r.randf_range(1.5, 4.0)
				next_rest = r.randf_range(9.0, 20.0)
		if rest > 0.0:
			rest -= WildSim.DT
			w.move = Vector2.ZERO
		var mv := w.move
		var wet := false      # it sees water and walks with care beside it
		for q: Vector2 in [Vector2(1.2, 0), Vector2(-1.2, 0), Vector2(0, 1.2), Vector2(0, -1.2)]: wet = wet or s.depth(l.pos + q) > 0.1
		if not crossing and not wet: mv = mv.rotated(0.40 * sin(s.time * 0.7 + l.id) + 0.2 * sin(s.time * 1.9))
		line.append(mv)
		if line.size() > 16: w.move = dry_way(line.pop_front())
		return w
