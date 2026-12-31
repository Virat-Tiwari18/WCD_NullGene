extends SceneTree
## The deeper parts, checked without a window. One function per step of the plan. Exits with the number of fails.
##   godot --headless --path . --script res://tests/parts_test.gd

const DT := 1.0 / 60.0
var T := Tuning.new()
var _fails := 0


func _init() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok: _fails += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _run() -> void:
	d1()
	d3()
	d4()
	d5()
	print("%d fails" % _fails)
	quit(_fails)


## steps: family -> step. A hunter third step with `hunter`, else the grazer's.
func kin(steps: Dictionary, hunter := false, text := "parts", generation := 1) -> Kin:
	var k := Kin.roll(text)
	k.null_gene = -1
	for f in Kin.COUNT: k.set_step(f, 0)
	for g: int in steps: k.set_step(g, steps[g])
	for f in Kin.COUNT: if k.step(f) > 0 and k.design.of_family(f).is_empty(): k.design.sprout(f, text)
	k.branch = 8191 if hunter else 0
	k.generation = generation
	k.grow()
	return k


## A quiet island with a pack of `pack` and nobody else unless asked for.
func sim_of(k: Kin, bar := Kin.MOUTH, pack := 1, text := "parts", grazers := 0, water := 0.0, wind := 0.0) -> WildSim:
	var isl := Island.make_wild(text, wind, water, 0.3, bar, T)
	var s := WildSim.make(isl, {"seed": text, "index": 1, "barrier": bar, "hunters": 0, "grazers": grazers, "bird": false}, [k] as Array[Kin],
		kin({Kin.EYES: 1, Kin.LEGS: 2, Kin.MOUTH: 2}, true, "hh"), kin({Kin.EYES: 1, Kin.LEGS: 1}, false, "gg"), pack, 0.0)
	s.hour = 20.0
	return s


func hunter_at(s: WildSim, p: Vector2) -> WildSim.Beast:
	var q := s._add(WildSim.Role.HUNTER, s.hunter, p)
	q.mind = WildSim.Mind.ROAM
	s._index()
	return q


func grazer_at(s: WildSim, p: Vector2) -> WildSim.Beast:
	var q := s._add(WildSim.Role.GRAZER, s.grazer, p)
	s._index()
	return q


func run_for(s: WildSim, sec: float, w: WildSim.Wish = null) -> void:
	if w == null: w = WildSim.Wish.new()
	for i in roundi(sec * 60.0):
		s.tick(w)
		s.events.clear()


# ------------------------------------------------------------------ D1: steps that did not work

func d1() -> void:
	# the larder in the tail
	var secs: Array[float] = []
	var portions: Array[int] = []
	for tail: int in [0, 3]:
		var k := kin({Kin.LEGS: 1, Kin.MOUTH: 1, Kin.TAIL: tail})
		var s := sim_of(k, Kin.TAIL)
		s.leader.food = 0.2
		var n := 0
		while s.leader.food < 0.98:
			s._fill(s.leader, 0.24)
			n += 1
		portions.append(n)
		s.leader.food = 1.0
		var t := 0.0
		var w := WildSim.Wish.new()
		while s.leader.food > 0.35 and t < 600.0:
			s.tick(w)
			s.events.clear()
			t += DT
		secs.append(t)
	check(secs[1] >= 180.0 and secs[1] > secs[0] * 1.4, "larder tail: full to 0.35 takes %.0f s, without the part %.0f s" % [secs[1], secs[0]])
	check(portions[1] == portions[0], "larder tail: filling up takes the same portions (%d and %d)" % [portions[1], portions[0]])
	# the dive: the fish does not count the seconds of somebody under water, but the open sea is still the edge
	for out: float in [4.0, 11.0]:
		var k := kin({Kin.LEGS: 1, Kin.FINS: 3})
		var s := sim_of(k, Kin.TAIL, 1, "dive")
		var p := s.isl.sea.place(Vector2(0, 30), out)
		var w := WildSim.Wish.new()
		w.crouch = true
		var seen := false
		for i in int(3.0 * (WildSim.FISH_WAIT[1] + 3.0) * 60):
			s.leader.pos = p
			s.leader.vel = Vector2.ZERO
			s.leader.breath = 1.0
			s.leader.food = 0.9
			s.tick(w)
			s.events.clear()
			if s.leader == null: break
			if int(s.fish.state) > 0: seen = true
		check(seen == (out > 5.0), "dive: %s fish at %.0f m out after a long time crouching in the water" % ["a" if seen else "no", out])
	# what a hunter sees of somebody diving
	var dk := kin({Kin.LEGS: 1, Kin.FINS: 3})
	var ds := sim_of(dk, Kin.TAIL)
	var h := hunter_at(ds, ds.leader.pos + Vector2(3, 0))
	ds.leader.swims = true
	check(ds._see(h, ds.leader), "dive: seen 3 m away while it swims at the surface")
	ds.leader.crouch = 1.0
	check(not ds._see(h, ds.leader), "dive: not seen there while it crouches under")
	# Sails in the storm, without a gust
	for sails: bool in [true, false]:
		var k := kin({Kin.LEGS: 1, Kin.WINGS: 3 if sails else 2}, not sails)
		var best := -9.0
		for z: float in [-6.0, 0.0, 6.0]:
			var s := sim_of(k, Kin.SPIKES, 1, "storm", 0, 0.0, 0.85)
			s.leader.pos = Vector2(s.isl.band_x(z) - 0.3, z)
			s.leader.yaw = PI                      # along the band, so that nothing throws it back
			s.leader.up = true
			s.leader.air = 1.0
			s.leader.vy = 0.0
			s._next_beat = 1e9
			var w := WildSim.Wish.new()
			w.jump_held = true
			var from := s.ground(s.leader.pos) + 1.0          # the land falls and rises under it: the height over the sea counts
			var top := from
			for i in 90:
				if not s.leader.up: break
				s.tick(w)
				s.events.clear()
				top = maxf(top, s.ground(s.leader.pos) + s.leader.air)
			best = maxf(best, top - from)
		if sails: check(best > 0.15, "sails: a glide in the storm band climbs %.2f m without a gust" % best)
		else: check(best < 0.05, "swoop wings: the same glide climbs %.2f m" % best)
	# the special that fits
	var all := {Kin.LEGS: 1, Kin.MOUTH: 1, Kin.TAIL: 3, Kin.FINS: 3, Kin.SHELL: 3, Kin.FEELERS: 3, Kin.EARS: 3, Kin.GLANDS: 2, Kin.EYES: 3}
	var sk := kin(all, false, "specials", 6)          # a grazer's thirds: dome, fan ears are no shriek
	var hk := kin(all, true, "specials", 6)           # a hunter's: lash, charge, lure, echo
	var cases: Array = [
		["a hunter at 2 m", sk, Kin.MOUTH, 2.0, false, 0, "dome"],
		["a hunter at 6 m", sk, Kin.MOUTH, 6.0, false, 0, "roar"],
		["swimming", sk, Kin.MOUTH, -1.0, true, 0, "dash"],
		["a grazer at 6 m in peace", hk, Kin.MOUTH, -1.0, false, 1, "lure"],
		["at the mist", hk, Kin.EYES, -1.0, false, 0, "echo"],
		["nothing going on", sk, Kin.MOUTH, -1.0, false, 0, ""],
	]
	for c: Array in cases:
		var s := sim_of(c[1], c[2])
		if float(c[3]) > 0.0: hunter_at(s, s.leader.pos + Vector2(c[3], 0))
		if int(c[5]) > 0: grazer_at(s, s.leader.pos + Vector2(6, 0))
		s.leader.swims = c[4]
		s.power = 0
		var want: String = c[6] if c[6] != "" else s.powers(c[1])[0]
		var got := s.current_power(s.leader)
		check(got == want, "special, %s: %s (wanted %s)" % [c[0], got, want])
	var rs := sim_of(sk)
	hunter_at(rs, rs.leader.pos + Vector2(2, 0))
	rs.next_power()
	var chosen := rs.current_power(rs.leader)
	check(chosen != "dome" and chosen == rs.powers(sk)[rs.power % rs.powers(sk).size()], "special: after R the player's choice stands (%s)" % chosen)
	rs.time += 21.0
	check(rs.current_power(rs.leader) == "dome", "special: 20 s later the fitting one again")


# ------------------------------------------------------------------ D3: every island asks for something

## How a species answers barrier `bar`: the cheapest part, or the part of the barrier's own name.
func answer(k: Kin, bar: int, cheapest: bool) -> void:
	var fs := k.answers(bar)
	if cheapest:
		fs.sort_custom(func(x: int, y: int) -> bool: return Kin.clay_of(x, maxi(Kin.need(bar, x), k.step(x))) - Kin.clay_of(x, k.step(x)) < Kin.clay_of(y, maxi(Kin.need(bar, y), k.step(y))) - Kin.clay_of(y, k.step(y)))
	var f: int = fs[0]
	k.set_step(f, maxi(k.step(f), Kin.need(bar, f)))
	if f != bar and int(Kin.OTHER[bar][1]) == 3:
		k.branch = k.branch | (1 << f) if int(Kin.OTHER[bar][2]) == 1 else k.branch & ~(1 << f)


func d3() -> void:
	for cheapest: bool in [true, false]:
		var open := 0
		var seen := 0
		var short := 0
		var clash := 0
		for n in 300:
			var p := RunPlan.make("cover%d" % n)
			var k := p.you.copy()
			for i in 5:
				if i > 0:
					if p.keep_asking(i, k): p.fit(p.you)
					seen += 1
					if k.passes(p.order[i]) > 0: open += 1
				var dear := p.you.copy()                 # there is clay for the other answer every time
				for j in i + 1:
					for f in p.you.answers(p.order[j]): if f != p.order[j]: dear.set_step(f, maxi(dear.step(f), Kin.need(p.order[j], f)))
				if dear.clay() > int(p.islands[i].clay): short += 1
				if k.passes(p.order[i]) == 0: answer(k, p.order[i], cheapest)
			var sorted := p.order.duplicate()
			sorted.sort()
			var e := p.order.find(Kin.EYES)
			var fe := p.order.find(Kin.FEELERS)
			if sorted.any(func(g: int) -> bool: return sorted.count(g) > 1) or p.order.has(p.you.null_gene) or (e >= 0 and fe >= 0 and absi(e - fe) == 1): clash += 1
			for i in 5: if int(p.islands[i].barrier) != p.order[i]: clash += 1
		check(open < seen * 0.03, "%s answers: %d of %d islands from the second on were open on arrival, no candidate left" % ["cheapest" if cheapest else "named", open, seen])
		check(short == 0, "there is clay for the other answer on every island (%d short)" % short)
		check(clash == 0, "five different barriers, none the null gene, mist and snappers apart, islands match (%d wrong)" % clash)
	for p: RunPlan in [RunPlan.make(RunPlan.FIRST), RunPlan.make(RunPlan.LESSON), RunPlan.make("short1", [], true)]:
		var k := p.you.copy()
		for f in Kin.COUNT: k.set_step(f, 3)
		var was := p.order.duplicate()
		check(not p.keep_asking(1, k) and p.order == was, "%s keeps its order" % p.seed_text)
	# leave on island 3 and come back
	var p := RunPlan.make("keep1")
	var k := p.you.copy()
	for i in 3:
		if i > 0: p.keep_asking(i, k)
		if k.passes(p.order[i]) == 0: answer(k, p.order[i], false)
	k.set_step(p.order[2], 2)
	var changed := p.order != RunPlan.make("keep1").order
	var path := "res://.local/parts_save.json"
	DirAccess.make_dir_recursive_absolute("res://.local")
	DirAccess.remove_absolute(path)
	var save := WildSave.new(path)
	save.keep("keep1", 2, [k] as Array[Kin], p.hunter, p.grazer, 2.0, 0, p.order)
	var back := WildSave.new(path)
	var q := RunPlan.make("keep1")
	q.set_order(WildSave.order_of(back.run))
	var same := q.order == p.order
	for i in 5: if int(q.islands[i].barrier) != p.order[i] or q.islands[i].wind != p.islands[i].wind or q.islands[i].water != p.islands[i].water: same = false
	check(same and back.has_run(), "leave and resume on island 3: the same order %s (it %s changed)" % [str(q.order), "had" if changed else "had not"])
	save.keep("keep1", 2, [k] as Array[Kin], p.hunter, p.grazer, 2.0, 0)          # as version 1.0 wrote it
	var old := WildSave.new(path)
	check(old.has_run() and WildSave.order_of(old.run).is_empty(), "a save of version 1.0 loads, with no order of its own")
	for bad: Variant in [[0, 1, 2, 3], [0, 0, 1, 2, 3], [0, 1, 2, 3, 12], [0, 1, 2, 3, 2.5], "x"]:
		if not WildSave.order_of({"order": bad}).is_empty(): check(false, "a bad order in the file is left out: %s" % str(bad))
	DirAccess.remove_absolute(path)


# ------------------------------------------------------------------ D4: a price for the third steps

func _bite_of(k: Kin, meat: bool) -> float:
	var s := sim_of(k)
	var b := s.leader
	b.food = 0.1
	if meat:
		s.meats.append({"p": b.pos, "left": 4, "t": 0.0})
		b.spot = 1000
	else:
		for i in s.isl.food.size():
			if s.isl.food_kind[i] == 0:
				b.spot = i
				break
		s.food_left[b.spot] = 4
	b.t = 9.0
	s._eat(b)
	return (b.food - 0.1) * k.store


func d4() -> void:
	var mixed := kin({Kin.LEGS: 1, Kin.MOUTH: 2})
	var grazers := kin({Kin.LEGS: 1, Kin.MOUTH: 2, Kin.TAIL: 3, Kin.SHELL: 3})
	var hunts := kin({Kin.LEGS: 1, Kin.MOUTH: 2, Kin.TAIL: 3, Kin.SHELL: 3}, true)
	var one := kin({Kin.LEGS: 1, Kin.MOUTH: 2, Kin.TAIL: 3})
	check(mixed.diet() == 0 and grazers.diet() == -2 and hunts.diet() == 2 and one.diet() == -1, "diet: %d, %d, %d, %d" % [mixed.diet(), grazers.diet(), hunts.diet(), one.diet()])
	var pl := _bite_of(mixed, false)
	var mt := _bite_of(mixed, true)
	check(absf(pl - 0.24) < 0.001 and absf(mt - 0.34) < 0.001, "no third step: the same as before (%.3f from a bush, %.3f from meat)" % [pl, mt])
	var gp := _bite_of(grazers, false) / pl
	var gm := _bite_of(grazers, true) / mt
	check(absf(gp - 1.4) < 0.01 and absf(gm - 0.6) < 0.01, "two grazer thirds: %.2f x from bushes, %.2f x from meat" % [gp, gm])
	check(absf(_bite_of(hunts, true) / mt - 1.4) < 0.01 and absf(_bite_of(hunts, false) / pl - 0.6) < 0.01, "two hunter thirds: the other way round")
	# the grazers: from a hunter sooner, from a grazer not at all
	for c: Array in [[mixed, 3.0, true], [mixed, 3.8, false], [hunts, 3.8, true], [grazers, 1.0, false]]:
		var s := sim_of(c[0])
		s.marks[Kin.LEGS] = 1
		var g := grazer_at(s, s.leader.pos + Vector2(c[1], 0))
		s.leader.vel = Vector2(2, 0)
		check(s._scare(g) == c[2], "diet %d at %.1f m: the grazer %s" % [(c[0] as Kin).diet(), c[1], "runs" if c[2] else "stays"])
	var s := sim_of(grazers)
	var h := hunter_at(s, s.leader.pos + Vector2(5.5, 0))
	var alone := s._see(h, s.leader)
	grazer_at(s, s.leader.pos + Vector2(0, 1.0))
	check(alone and not s._see(h, s.leader), "a grazer in a herd is seen less far")


# ------------------------------------------------------------------ D5: a use in every situation

func d5() -> void:
	d5_nose()
	d5_uses()
	d5_more()


func d5_nose() -> void:
	var nose := kin({Kin.LEGS: 1, Kin.NOSE: 2})
	var stink := kin({Kin.LEGS: 1, Kin.GLANDS: 2})
	var feel := kin({Kin.LEGS: 1, Kin.FEELERS: 2})
	check(nose.passes(Kin.FEELERS) == 2 and stink.passes(Kin.FEELERS) == 0 and feel.passes(Kin.FEELERS) == 1, "snappers: a nose is the second way, stink glands are not")
	check(stink.passes(Kin.SHELL) == 2 and nose.passes(Kin.SHELL) == 0, "the stink cloud is still the second way past the stare")
	var s := sim_of(nose, Kin.FEELERS)
	check(s.notices(nose) and not s.notices(stink), "snappers: a nose knows where they lie")


func _food_of(s: WildSim, kind: int) -> int:
	for i in s.isl.food.size():
		if s.isl.food_kind[i] == kind: return i
	return -1


func d5_uses() -> void:
	# eyes: ripe bushes, nests and finds glint
	for eyes: int in [1, 2]:
		var s := sim_of(kin({Kin.LEGS: 1, Kin.EYES: eyes, Kin.MOUTH: 1}))
		var i := _food_of(s, 0)
		s.food_left[i] = 3
		s.leader.pos = s.isl.food[i] + Vector2(9, 0)
		check(s.glints().has(s.isl.food[i]) == (eyes == 2), "eyes %d: a ripe bush 9 m off %s" % [eyes, "glints" if eyes == 2 else "does not glint"])
	# fins: mussels fill half as much again
	var got: Array[float] = []
	for fins: int in [0, 1]:
		var k := kin({Kin.LEGS: 1, Kin.MOUTH: 1, Kin.FINS: fins})
		var s := sim_of(k, Kin.MOUTH, 1, "mussels", 0, 0.5)
		var i := _food_of(s, 3)
		s.leader.food = 0.1
		s.leader.spot = i
		s.leader.t = 9.0
		s.food_left[i] = 3
		s._eat(s.leader)
		got.append((s.leader.food - 0.1) * k.store)
	check(absf(got[1] / got[0] - 1.5) < 0.01, "fins: a mussel fills %.2f x" % (got[1] / got[0]))
	# glands: nobody else eats from the bush the leader ate from last
	for glands: int in [0, 1]:
		var s := sim_of(kin({Kin.LEGS: 1, Kin.MOUTH: 1, Kin.GLANDS: glands}))
		var i := _food_of(s, 0)
		s.food_left[i] = 4
		s.leader.spot = i
		s.leader.t = 9.0
		s.leader.food = 0.1
		s._eat(s.leader)
		var g := grazer_at(s, s.isl.food[i] + Vector2(0.3, 0))
		check((s._bush_near(g, 0.9) == i) == (glands == 0), "glands %d: a grazer %s the bush the leader ate from" % [glands, "eats from" if glands == 0 else "leaves"])
	# wings: high fruit on the way past
	for wings: int in [0, 2]:
		var s := sim_of(kin({Kin.LEGS: 1, Kin.WINGS: wings}))
		var i := _food_of(s, 1)
		s.food_left[i] = 4
		s.leader.pos = s.isl.food[i]
		s.leader.food = 0.3
		s.leader.up = true
		s.leader.glide = true
		s._snatch(s.leader)
		check((s.food_left[i] == 3) == (wings == 2), "wings %d: gliding past %s a high berry" % [wings, "takes" if wings == 2 else "leaves"])
	# legs: a kick brings down fruit that hangs too high
	for legs: int in [1, 2]:
		var k := kin({Kin.LEGS: legs, Kin.MOUTH: 1})
		var s := sim_of(k)
		var i := _food_of(s, 1)
		s.food_left[i] = 4
		s.leader.pos = s.isl.food[i]
		s.leader.food = 0.3
		if s.can_eat(k, i): continue
		var offer := s.offers()
		if offer == "kick": s._hand(s.leader)
		check((offer == "kick" and s.food_left[i] == 3 and s.leader.food > 0.3) == (legs == 2), "legs %d: at a high bush E does %s" % [legs, offer if offer != "" else "nothing"])


func d5_more() -> void:
	# ears: crouching still marks everybody near, hunters and grazers
	for ears: int in [1, 2]:
		var s := sim_of(kin({Kin.LEGS: 1, Kin.EARS: ears}))
		var h := hunter_at(s, s.leader.pos + Vector2(6, 0))
		var g := grazer_at(s, s.leader.pos + Vector2(0, 7))
		h.mind_t = 100.0
		h.food = 1.0
		var w := WildSim.Wish.new()
		w.crouch = true
		run_for(s, 1.5, w)
		check((h.tag > 0.0 and g.tag > 0.0 and s.shown(h) == "echo") == (ears == 2), "ears %d: crouching still %s a hunter and a grazer" % [ears, "marks" if ears == 2 else "does not mark"])
	# nose: the way home
	for nose: int in [1, 2]:
		var s := sim_of(kin({Kin.LEGS: 1, Kin.NOSE: nose}))
		s.leader.pos = s.isl.nest + Vector2(9, 0)
		check(s.way_home().is_finite() == (nose == 2), "nose %d: the way back to the nest is %s" % [nose, "drawn" if nose == 2 else "not drawn"])
	# feelers: ripe food at night
	for feel: int in [1, 2]:
		var s := sim_of(kin({Kin.LEGS: 1, Kin.MOUTH: 1, Kin.FEELERS: feel}))
		var i := _food_of(s, 0)
		s.food_left[i] = 3
		s.leader.pos = s.isl.food[i] + Vector2(6, 0)
		s.dark = 1.0
		check(s.glints().has(s.isl.food[i]) == (feel == 2), "feelers %d: food 6 m off is %s at night" % [feel, "felt" if feel == 2 else "not felt"])
	# arms: the edge of the canyon
	for arms: int in [1, 2]:
		var s := sim_of(kin({Kin.LEGS: 1, Kin.ARMS: arms}), Kin.WINGS)
		var at := s.isl.band_x(0.0)
		s.leader.pos = Vector2(at, 0.0)
		var hp := s.leader.hp
		s._body(s.leader)
		var kept := s.leader.alive() and absf(s.leader.hp - hp) < 0.001 and s.leader.pos.x < at - 1.0
		check(kept == (arms == 2), "arms %d: at the bottom of the canyon it %s" % [arms, "has caught the edge" if kept else "fell"])
	# shell: hunters leave a meal alone
	for shell: int in [1, 2]:
		var s := sim_of(kin({Kin.LEGS: 1, Kin.MOUTH: 1, Kin.SHELL: shell}))
		var h := hunter_at(s, s.leader.pos + Vector2(3, 0))
		s.leader.do = WildSim.Do.EAT
		s.leader.crouch = 1.0
		check((s._pick_prey(h) != s.leader) == (shell == 2), "shell %d: a crouched meal is %s" % [shell, "left alone" if shell == 2 else "fair game"])
	# spikes: a grazer that bumps in leaves a portion
	for spikes: int in [1, 2]:
		var s := sim_of(kin({Kin.LEGS: 1, Kin.SPIKES: spikes}))
		var g := grazer_at(s, s.leader.pos + Vector2(0.45, 0))
		s._graze_think(g)
		check(s.meats.size() == (1 if spikes == 2 else 0), "spikes %d: a grazer bumping in leaves %d portions" % [spikes, s.meats.size()])
	# mouth: meat carried to the nest
	for mouth: int in [1, 2]:
		var s := sim_of(kin({Kin.LEGS: 1, Kin.MOUTH: mouth}))
		s.leader.pos = s.isl.nest + Vector2(6, 0)
		s.leader.food = 1.0
		s.meats.append({"p": s.leader.pos, "left": 3, "t": 0.0})
		var offer := s.offers()
		if offer != "carry":
			check(mouth == 1, "mouth %d: nothing to carry it with (E does %s)" % [mouth, offer])
			continue
		s._hand(s.leader)
		s.leader.pos = s.isl.nest + Vector2(0.4, 0)
		s._larder()
		check(s.offers() == "drop", "mouth 2: E lets go of what it carries")
		s._hand(s.leader)
		var m: Dictionary = s.meats[0]
		check(mouth == 2 and (m.p as Vector2).distance_to(s.isl.nest) < 0.6 and m.has("kept") and not m.has("by"), "mouth 2: the piece is put by at the nest")
		for i in 90 * 60: s._larder()
		check(s.meats.size() == 1, "mouth 2: it does not spoil there")
