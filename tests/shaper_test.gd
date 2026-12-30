extends SceneTree
## Headless checks for the shaping table (rules of the table, no picture).
##   godot --headless --path . -s tests/shaper_test.gd
var bad := 0


func check(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok: bad += 1


func _make(seed_text: String, clay: int, missing := -1, meat := 0.0) -> Array:
	var kin := Kin.roll(seed_text, [Kin.EYES, Kin.LEGS] as Array[int])
	var s := Shaper.new()
	root.add_child(s)
	s.open(kin, clay, missing, meat, null)
	return [s, kin]


func _state(s: Shaper) -> String:
	return str(s.kin.to_dict()) + str(s.chosen) + str(s.kin.branch) + str(s.used_clay())


func _round_trip(k: Kin) -> bool:
	var a := k.to_dict()
	return str(a) == str(Kin.from_dict(a).to_dict())


func _free_family(k: Kin) -> Array[int]:
	var out: Array[int] = []
	for g in Kin.COUNT:
		if g != k.null_gene and k.step(g) == 0: out.append(g)
	return out


func _first(s: Shaper, f: int) -> int:
	for i in s.kin.design.parts.size():
		if int(s.kin.design.parts[i].f) == f: return i
	return -1


func _initialize() -> void:
	var made := _make("shaper-a", 12)
	var s: Shaper = made[0]
	var parent: Kin = made[1]
	check(s.kin != parent and s.kin.generation == parent.generation + 1, "a copy, one generation older")
	var legal := true
	for p in s.kin.design.parts: legal = legal and s.kin.step(int(p.f)) > 0
	check(legal, "only families it has carry parts")
	check(_round_trip(s.kin), "the opened kin saves and loads unchanged")

	# one genetic step only
	var free := _free_family(s.kin)
	var before := s.kin.steps.duplicate()
	s.choose(free[0])
	s.choose(free[1])
	var sum := 0
	for g in Kin.COUNT: sum += s.kin.steps[g] - before[g]
	check(sum == 1 and s.kin.step(free[1]) == 1 and s.kin.step(free[0]) == 0 and s.chosen == free[1], "a second choice swaps: one step only")
	check(s.kin.design.of_family(free[0]).is_empty() and not s.kin.design.of_family(free[1]).is_empty(), "the parts follow the choice")
	s.choose(free[1])
	check(s.kin.steps == before and s.chosen == -1, "choosing it again takes it back")
	check(not s.choose(s.kin.null_gene) and s.kin.step(s.kin.null_gene) == 0, "the null gene never")
	parent.set_step(Kin.EYES, 1)
	check(parent.generation == 1, "the parent is left alone")

	# shed
	s.choose(free[0])
	s.shed(free[0])
	check(s.chosen == -1 and s.kin.step(free[0]) == 0, "shedding the chosen one takes the choice back")
	var clay_was := s.used_clay()
	s.shed(Kin.LEGS)
	check(s.kin.step(Kin.LEGS) == 0 and s.kin.design.of_family(Kin.LEGS).is_empty() and s.used_clay() < clay_was, "shed to nothing: parts go, clay comes back")

	# clay is a limit
	var tight: Array = _make("shaper-a", 0)
	var t: Shaper = tight[0]
	t.clay = t.used_clay()
	var refused := true
	for g in _free_family(t.kin): refused = refused and not t.choose(g)
	check(refused and t.used_clay() <= t.clay, "no clay left: no new family")
	check(t.copy_part(_first(t, Kin.EYES)) == -1 and t.used_clay() <= t.clay, "no clay left: no copy")
	var never_over := true
	var u: Shaper = _make("shaper-b", 8)[0]
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var limit := maxi(u.clay, u.used_clay())
	for n in 600:
		match r.randi_range(0, 4):
			0: u.choose(r.randi_range(0, Kin.COUNT - 1))
			1: u.shed(r.randi_range(0, Kin.COUNT - 1))
			2: u.copy_part(r.randi_range(0, maxi(u.kin.design.parts.size() - 1, 0)))
			3: u.remove_part(r.randi_range(0, maxi(u.kin.design.parts.size() - 1, 0)))
			4: u.undo()
		never_over = never_over and u.used_clay() <= limit
	check(never_over, "600 random moves never go over the clay")
	check(_round_trip(u.kin), "after them it still saves and loads unchanged")

	# copies cost
	var v: Shaper = _make("shaper-c", 12)[0]
	var was := v.used_clay()
	var leg := _first(v, Kin.LEGS)
	var copy := v.copy_part(leg)
	check(copy >= 0 and v.used_clay() == was + 1 and int(v.kin.design.parts[copy].x) == 1, "a copied leg costs one clay")
	v.remove_part(leg)
	check(v.used_clay() == was and v.kin.step(Kin.LEGS) > 0, "take the first off: the copy is free now")
	check(v.copy_part(_first(v, Kin.MOUTH)) == -1, "a mouth is not copied")

	# undo restores exactly
	var w: Shaper = _make("shaper-d", 12, Kin.WINGS, 0.9)[0]
	var states: Array[String] = [_state(w)]
	var acts: Array[Callable] = [
		func() -> void: w.move_ball(2, Vector2(0.5, 0.1)),
		func() -> void: w.swell_ball(1, 0.1),
		func() -> void: w.widen_ball(1, 0.2),
		func() -> void: w.slide_part(_first(w, Kin.LEGS), 0.4, Vector3(0.6, -0.5, 0.2)),
		func() -> void: w.stretch_part(_first(w, Kin.LEGS), 0.3),
		func() -> void: w.thicken_part(_first(w, Kin.EYES), -0.2),
		func() -> void: w.bend_part(_first(w, Kin.LEGS), 0.4),
		func() -> void: w.form_part(_first(w, Kin.EYES)),
		func() -> void: w.pair_part(_first(w, Kin.LEGS)),
		func() -> void: w.copy_part(_first(w, Kin.LEGS)),
		func() -> void: w.choose(_free_family(w.kin)[0]),
		func() -> void: w.remove_part(_first(w, Kin.EYES)),
		func() -> void: w.shed(Kin.LEGS),
	]
	for act in acts:
		act.call()
		states.append(_state(w))
	var all_changed := true
	for i in range(1, states.size()): all_changed = all_changed and states[i] != states[i - 1]
	check(all_changed, "every move changes something")
	check(_round_trip(w.kin), "a moulded kin saves and loads unchanged")
	var exact := true
	for i in range(states.size() - 2, -1, -1):
		w.undo()
		if _state(w) != states[i]:
			exact = false
			print("      undo differs at step ", i)
	check(exact, "undo restores every step exactly")
	for i in 40: w.swell_ball(1, 0.001 if i % 2 == 0 else -0.001)
	var n := 0
	while not w._undo.is_empty():
		w.undo()
		n += 1
	check(n == Shaper.UNDO_STEPS, "thirty steps back")

	# snapping to the middle
	var leg_i := _first(w, Kin.LEGS)
	w.slide_part(leg_i, 0.3, Vector3(0.05, -1, 0))
	check(int(w.kin.design.parts[leg_i].s) == Design.Side.MIDDLE and absf(w.kin.design.parts[leg_i].d.x) < 0.001, "near the middle line it snaps")
	w.slide_part(leg_i, 0.3, Vector3(0.6, -0.8, 0))
	check(int(w.kin.design.parts[leg_i].s) == Design.Side.PAIR, "off it, a pair again")

	# the third step's branch
	var x: Shaper = _make("shaper-e", 20, -1, 0.8)[0]
	x.choose(Kin.LEGS)
	x.finish()
	x.open(x.kin, 20, -1, 0.8, null)
	x.choose(Kin.LEGS)
	check(x.kin.step(Kin.LEGS) == 3 and x.kin.hunter_branch(Kin.LEGS), "meat eater: the hunter's third step")
	x.set_branch(false)
	check(not x.kin.hunter_branch(Kin.LEGS), "the other one can be picked")

	# the spine: pull an end, push two together
	var y: Shaper = _make("shaper-f", 12)[0]
	var n0 := y.kin.design.spine.size()
	var head := n0 - 1
	var tip := y.kin.design.spine[head]
	var k := y.move_ball(head, Vector2(tip.x, tip.y - 0.9))
	check(y.kin.design.spine.size() == n0 + 1 and k == n0, "an end pulled out grows a ball")
	var a := y.kin.design.spine[2]
	y.move_ball(3, Vector2(a.x, a.y))
	check(y.kin.design.spine.size() == n0, "two pushed together are one")
	for i in 30: y.move_ball(y.kin.design.spine.size() - 1, Vector2(1.6, -1.8), true)
	check(y.kin.design.spine.size() <= Design.MAX_NODES, "never more than nine balls")
	for i in 30: y.move_ball(1, Vector2(y.kin.design.spine[0].x, y.kin.design.spine[0].y))
	check(y.kin.design.spine.size() >= Design.MIN_NODES, "never fewer than three")
	var spaced := true
	for i in y.kin.design.spine.size() - 1:
		var p := y.kin.design.spine[i]
		var q := y.kin.design.spine[i + 1]
		var far := Vector2(p.x, p.y).distance_to(Vector2(q.x, q.y))
		spaced = spaced and far <= Shaper.GAP_MAX + 0.01
	check(spaced, "no two balls too far apart")
	check(_round_trip(y.kin), "the pulled about spine saves and loads unchanged")

	# extremes still bake
	var z: Shaper = _make("shaper-g", 60)[0]
	for g in [Kin.ARMS, Kin.TAIL, Kin.WINGS, Kin.SPIKES]:
		z.choose(g)
		z.finish()
		z.open(z.kin, 60, -1, 0.5, null)
	for i in z.kin.design.spine.size():
		z.swell_ball(i, 1.0)
		z.widen_ball(i, 2.0)
	for i in z.kin.design.parts.size():
		z.stretch_part(i, 5.0)
		z.thicken_part(i, 5.0)
		z.bend_part(i, 5.0 if i % 2 == 0 else -5.0)
	for i in 8: z.copy_part(i)
	for big in [true, false]:
		var t0 := Time.get_ticks_msec()
		var f := FleshBaker.bake(z.kin.design, z.kin.steps, z.kin.branch, FleshBaker.FINE)
		check(f.soft_count > 0 and f.box.size.is_finite(), "%s body bakes (%d ms, %d vertices)" % ["the biggest" if big else "the smallest", Time.get_ticks_msec() - t0, f.soft_count])
		if not big: break
		check(_round_trip(z.kin), "it saves and loads unchanged")
		for i in z.kin.design.spine.size():
			z.swell_ball(i, -1.0)
			z.widen_ball(i, -2.0)
		for i in z.kin.design.parts.size():
			z.stretch_part(i, -5.0)
			z.thicken_part(i, -5.0)

	print("%d fails" % bad)
	quit(bad)
