extends SceneTree
## What kills without a hunter: holes, snappers, ponds, a stone left behind, and the hunter at the nest after everybody died.
##   godot --headless --path . --script res://tests/hazards_test.gd

const P := preload("person.gd")
var T := Tuning.new()
var _fails := 0


func _init() -> void:
	_holes()
	_teeter()
	_ponds()
	_stone()
	_kept()
	_again()
	print("%d fails" % _fails)
	quit(_fails)


func check(ok: bool, what: String) -> void:
	if not ok: _fails += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


## A kin with exactly these steps.
func _kin(plan: RunPlan, steps: Dictionary) -> Kin:
	var k := plan.you.copy()
	k.null_gene = -1
	for f in Kin.COUNT: k.set_step(f, 0)
	for f: int in steps: k.set_step(f, steps[f])
	k.grow()
	return k


## Whole crossings of the mist and the snappers with the part: nobody who has it dies of them.
func _holes() -> void:
	for bar: int in [Kin.EYES, Kin.FEELERS]:
		var dead := {}
		var person_won := 0
		var person_runs := 0
		for kind: String in ["person", "eye"]:
			for way in 2:
				for n in 3:
					var plan := RunPlan.make("bar%d" % n)
					var k := _kin(plan, {Kin.LEGS: 1, (bar if way == 0 else int(Kin.OTHER[bar][0])): 2})
					var d: Dictionary = plan.islands[2].duplicate()
					d.merge({"barrier": bar, "seed": "bar%d:%d" % [n, bar], "hunters": 0, "bird": false}, true)
					var s := WildSim.make(Island.make_wild(d.seed, d.wind, d.water, d.slope, bar, T), d, [k] as Array[Kin], plan.hunter, plan.grazer, 8, 0.0)
					var b: P.Eye = P.Person.new(s, 12, n) if kind == "person" else P.Eye.new(s, 12, n)
					while s.time < 200.0 and s.over == "":
						for q in s.pack(): q.food = 0.8
						b.cross_only = true
						s.tick(b.wish())
						for e in s.events:
							if e[0] == WildSim.Ev.DIED and e[2] in ["fell", "snapper"] and s.get_beast(e[1]).role == 0: dead[e[2]] = int(dead.get(e[2], 0)) + 1
						b.read()
					if kind == "person":
						person_runs += 1
						person_won += int(s.over == "won")
		check(dead.is_empty(), "%s: nobody with the part dies of the holes (%s)" % [Kin.BARRIERS[bar], str(dead)])
		check(person_won >= person_runs - 1, "%s: the late player gets over, %d of %d" % [Kin.BARRIERS[bar], person_won, person_runs])


## The one you steer teeters on the rim of a hole before it falls, if it has the part; without it there is no warning.
func _teeter() -> void:
	for has: bool in [true, false]:
		var plan := RunPlan.make("bar1")
		var k := _kin(plan, {Kin.LEGS: 1, Kin.EYES: 2 if has else 0})
		var d: Dictionary = plan.islands[2].duplicate()
		d.merge({"barrier": Kin.EYES, "hunters": 0, "grazers": 0, "bird": false, "seed": "bar1:%d" % Kin.EYES}, true)
		var s := WildSim.make(Island.make_wild(d.seed, 0.0, 0.0, 0.3, Kin.EYES, T), d, [k] as Array[Kin], plan.hunter, plan.grazer, 1, 0.0)
		var pit := s.isl.pits[0]
		for q in s.isl.pits:
			if q.distance_to(Vector2(s.isl.band_x(q.y), q.y)) < 1.5: pit = q
		var l := s.leader
		l.came = 1
		l.pos = pit + Vector2(-0.6, 0)
		var w := WildSim.Wish.new()
		w.move = Vector2(1, 0)
		var fell_at := -1.0
		var rim := false
		for i in 90:
			w.move = (pit - l.pos).normalized()
			s.tick(w)
			rim = rim or l.teeter > 0.0
			for e in s.events:
				if e[0] == WildSim.Ev.FELL and fell_at < 0.0: fell_at = i / 60.0
			s.events.clear()
			if fell_at >= 0.0: break
		if has: check(rim and fell_at > 0.3, "with eyes it teeters first and falls only if it goes on (%.2f s)" % fell_at)
		else: check(not rim and fell_at >= 0.0 and fell_at < 0.3, "without eyes it falls at once (%.2f s)" % fell_at)
		if fell_at >= 0.0: check(l.alive() and l.hp < l.full, "a fall costs health, not the life")


func _ponds() -> void:
	# a pond takes a third of the health and washes the animal out, it does not drown the pack
	var found := false
	for n in 20:
		var plan := RunPlan.make("pond%d" % n)
		var k := _kin(plan, {Kin.LEGS: 1})
		var d: Dictionary = plan.islands[1].duplicate()
		d.merge({"barrier": Kin.MOUTH, "hunters": 0, "grazers": 1, "bird": false, "seed": "pond%d" % n}, true)
		var isl := Island.make_wild(d.seed, 0.0, 0.7, 0.4, Kin.MOUTH, T)
		var s := WildSim.make(isl, d, [k] as Array[Kin], plan.hunter, plan.grazer, 4, 0.0)
		var deep := Vector2.INF
		for j in Island.NZ:
			for i in Island.NX:
				var at := Vector2(i - Island.HX, j - Island.HZ)
				if isl.bog[j * Island.NX + i] > 0.7 and isl.coast[j * Island.NX + i] >= 2.0 and isl.band(at.x, at.y) <= 0.0: deep = at
		if not deep.is_finite(): continue
		found = true
		for q in s.pack():
			q.pos = deep
			q.food = 0.9
		var washed := 0
		for i in 300:
			s.tick(WildSim.Wish.new())
			for e in s.events:
				if e[0] == WildSim.Ev.SPLASH: washed += 1
			s.events.clear()
			for q in s.pack():
				if q != s.leader and q.sink > 0.0: q.pos = deep
		check(s.pack().size() == 4 and washed >= 1, "a pond: all four live, washed out %d times" % washed)
		var g := s._grazers[0]
		g.pos = deep
		for i in 420:
			g.pos = deep
			s.tick(WildSim.Wish.new())
			s.events.clear()
		check(not g.alive(), "a grazer still drowns in it")
		break
	check(found, "there is a pond to test in")
	# the journeys that used to end in one
	for kind: String in ["person", "eye"]:
		for n: int in [4, 2]:
			for i: int in [1, 2]:
				var plan := RunPlan.make("a%d" % n)
				var s := WildSim.make(plan.island(i, T), plan.islands[i], [plan.you] as Array[Kin], plan.hunter, plan.grazer, 5, 2.0)
				s.gentle = true
				s._r.seed = 5
				var b: P.Eye = P.Person.new(s, 12, 1) if kind == "person" else P.Eye.new(s, 12, 1)
				var sunk := 0
				while s.time < 300.0 and s.over == "":
					s.tick(b.wish())
					for e in s.events:
						if e[0] == WildSim.Ev.DIED and e[2] == "sunk" and s.get_beast(e[1]).role == 0: sunk += 1
					b.read()
				check(not (s.over == "gone" and sunk >= 2), "%s a%d island %d: no pond wipes the pack (%d drowned, over '%s')" % [kind, n, i + 1, sunk, s.over])


func _stone() -> void:
	var plan := RunPlan.make("bar1")
	var k := _kin(plan, {Kin.LEGS: 1, Kin.ARMS: 2})
	var d: Dictionary = plan.islands[2].duplicate()
	d.merge({"barrier": Kin.ARMS, "hunters": 0, "bird": false}, true)
	var s := WildSim.make(Island.make_wild("bar1:arms", 0.0, 0.0, 0.4, Kin.ARMS, T), d, [k] as Array[Kin], plan.hunter, plan.grazer, 4, 9.0)
	for n in 30: s.tick(WildSim.Wish.new())
	var old := s.leader
	old.pos = s.wall_at[0] - Vector2(0.8, 0)
	old.yaw = -PI * 0.5
	var w := WildSim.Wish.new()
	w.grab = true
	s.tick(w)
	var i := old.stone
	check(i >= 0, "the leader takes a stone")
	if i < 0: return
	var other: WildSim.Beast = null
	for b in s.pack(): if b != old: other = b
	s._make_leader(other, "tab")
	for n in 60: s.tick(WildSim.Wish.new())
	check(old.stone < 0, "whoever stops leading lets go of the stone")
	old.pos = s.isl.nest
	var was := s.wall_at[i]
	s._make_leader(old, "tab")
	var go := WildSim.Wish.new()
	go.move = Vector2(0, 1)
	for n in 40: s.tick(go)
	check(was.distance_to(s.wall_at[i]) < 0.5, "the stone stays where it was (moved %.1f m)" % was.distance_to(s.wall_at[i]))


## Past the middle of a hedge without jaws, with a thorn bush in the way back: it must not be thrown on the spot for ever.
func _kept() -> void:
	var plan := RunPlan.make("bar1")
	var k := _kin(plan, {Kin.LEGS: 1})
	var d: Dictionary = plan.islands[2].duplicate()
	d.merge({"barrier": Kin.MOUTH, "hunters": 0, "grazers": 0, "bird": false, "seed": "bar1:%d" % Kin.MOUTH}, true)
	var s := WildSim.make(Island.make_wild(d.seed, 0.0, 0.0, 0.3, Kin.MOUTH, T), d, [k] as Array[Kin], plan.hunter, plan.grazer, 1, 0.0)
	var tried := 0
	var stuck := 0
	for i in range(0, s.wall_at.size(), 3):
		var l := s.leader
		l.pos = s.wall_at[i] + Vector2(0.55, 0)
		if l.pos.x - s.isl.band_x(l.pos.y) < Island.BAND_HALF[Kin.MOUTH] * 0.35: continue
		l.came = -1
		l.do = WildSim.Do.GO
		l.up = false
		l.air = 0.0
		l.hp = l.full
		tried += 1
		for t in 180:
			var w := WildSim.Wish.new()
			w.move = Vector2(1, 0) if t < 5 else Vector2.ZERO
			s.tick(w)
			s.events.clear()
		if l.pos.x - s.isl.band_x(l.pos.y) >= Island.BAND_HALF[Kin.MOUTH] * 0.35: stuck += 1
	check(tried > 0 and stuck == 0, "thrown back against a thorn bush it ends up on the near side (%d of %d stuck)" % [stuck, tried])


## After everybody died the hunter that was at the nest is put away, and a hunter that is hit keeps no long chase.
## After everybody died the hunter that was at the nest is put away, and a hunter that is hit keeps no long chase.
func _again() -> void:
	var plan := RunPlan.make("a0")
	var s := WildSim.make(plan.island(0, T), plan.islands[0], [plan.you] as Array[Kin], plan.hunter, plan.grazer, 4, 9.0)
	s.time = 100.0
	var h := s._hunters[0]
	h.mind = WildSim.Mind.REST
	h.mind_t = 30.0
	h.pos = s.isl.nest + Vector2(1.2, 0)
	s._harm(h, 0.05, s.leader, "bite")
	check(h.mind != WildSim.Mind.RUSH or h.mind_t <= 6.0, "a resting hunter that is hit does not chase for half a minute (%.1f s)" % h.mind_t)
	for q in s.pack(): s._die(q, "bite")
	s.over = "gone"
	for q in s._hunters: q.pos = s.nests[s.home_nest].p + Vector2(1.2, 0)
	check(s.again(), "three hatch again")
	for q in s._hunters: check(q.pos.distance_to(s.nests[s.home_nest].p) >= 8.0, "the hunter at the nest is put away (%.1f m)" % q.pos.distance_to(s.nests[s.home_nest].p))
	var bitten := 0
	for i in 600:
		s.tick(WildSim.Wish.new())
		for e in s.events:
			if e[0] == WildSim.Ev.BITE and s.get_beast(e[2]).role == 0: bitten += 1
		s.events.clear()
	check(bitten == 0, "nobody is bitten in the ten seconds after hatching")
