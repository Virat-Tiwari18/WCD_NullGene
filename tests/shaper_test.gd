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


## A bare body, and everything put on it by hand.
func _by_hand() -> void:
	var plan := RunPlan.make("bare", [], false)
	plan.you.null_gene = Kin.WINGS
	var bare := plan.bare()
	check(bare.design.parts.is_empty() and bare.clay() == 0, "a new species has nothing on it")
	var s := Shaper.new()
	root.add_child(s)
	s.open(bare, RunPlan.START_CLAY, -1, 0.0, null, true)
	check(s.kin.generation == bare.generation and s.kin.design.parts.is_empty(), "the first of its line stays the generation it is")
	var got: Array = []
	s.done.connect(func(k: Kin) -> void: got.append(k))
	s.finish(0)
	check(got.is_empty(), "with nothing on it, it is asked once")
	var grip := s.kin.grip
	for u: float in [0.9, 0.65, 0.4, 0.15]: s.add_part(Kin.LEGS, u, Vector3(0.8, -0.6, 0.0))
	check(s.kin.design.of_family(Kin.LEGS).size() == 4 and s.used_clay() == Kin.clay_of(Kin.LEGS, 1) and s.kin.step(Kin.LEGS) == 1, "four pairs of legs for the clay of one")
	check(s.kin.grip > grip, "on many legs it stands firmer")
	var body := FleshBaker.bake(s.kin.design, s.kin.steps, s.kin.branch, FleshBaker.DRAFT)
	var down := body.legs.size() == 8
	for l: Dictionary in body.legs: down = down and absf((l.foot as Vector3).y + body.ride - float(l.hf)) < 0.03
	check(down, "all eight feet are on the ground")
	var i := _first(s, Kin.LEGS)
	s.set_foot(i, 9.0, -9.0, 0.2)
	var p := s.kin.design.parts[i]
	check(is_equal_approx(float(p.fx), Design.FOOT_FAR) and is_equal_approx(float(p.fz), -Design.FOOT_FAR), "a foot goes where it is put, up to a limit")
	check(_round_trip(s.kin), "and is saved")
	s.slide_part(i, 0.1, Vector3(0.7, 0.7, 0.0))
	check(is_equal_approx(float(s.kin.design.parts[i].u), 0.1), "a part goes where it is put")
	while _first(s, Kin.LEGS) >= 0: s.remove_part(_first(s, Kin.LEGS))
	check(s.kin.step(Kin.LEGS) == 0 and s.used_clay() == 0, "all of them off: the clay is back")
	s.add_part(Kin.EYES)
	var old := s.kin.looks
	s.paint(0, 6)
	s.paint(1, 2)
	s.paint(2, 2)
	check(s.kin.looks.base.is_equal_approx(Shaper.PAINTS[6]) and s.kin.looks.second.is_equal_approx(Shaper.PAINTS[2]) and s.kin.looks.pattern == 2, "painted: body, pattern, its colour")
	var fur := s.kin.furry()
	s.paint(2, Looks.PATTERNS)
	check(s.kin.furry() != fur and s.kin.looks.pattern == 2, "the fur on or off, the pattern stays")
	check(_round_trip(s.kin) and Kin.from_dict(s.kin.to_dict()).looks.base.is_equal_approx(Shaper.PAINTS[6]), "the paint is saved")
	check(bare.looks == old and not bare.looks.base.is_equal_approx(Shaper.PAINTS[6]), "the one before keeps its own colours")
	for k in 4: s.undo()
	check(s.kin.looks == old, "undo takes the paint off")
	s.finish(0)
	check(got.size() == 1 and got[0].step(Kin.EYES) == 1, "and it is done")
	# it came with a grown part, takes it off and puts it back
	var k := plan.you.copy()
	k.set_step(Kin.LEGS, 2)
	if k.design.of_family(Kin.LEGS).is_empty(): k.design.sprout(Kin.LEGS, k.seed_text)
	k.grow()
	var t := Shaper.new()
	root.add_child(t)
	t.open(k, 14, Kin.LEGS, 0.0, null)
	while _first(t, Kin.LEGS) >= 0: t.remove_part(_first(t, Kin.LEGS))
	t.add_part(Kin.LEGS, 0.5, Vector3(0.8, -0.6, 0.0))
	check(t.kin.step(Kin.LEGS) == 2, "taken off and put back it is as grown as before")
	# what the island asks for comes strong enough at once, new or not
	for had: int in [0, 1]:
		var m := plan.you.copy()
		m.null_gene = Kin.WINGS
		for f in Kin.COUNT: m.set_step(f, 1 if f == Kin.EYES or f == Kin.MOUTH and had == 1 or f == Kin.LEGS else 0)
		for f in Kin.COUNT: if m.step(f) > 0 and m.design.of_family(f).is_empty(): m.design.sprout(f, m.seed_text)
		m.grow()
		var w := Shaper.new()
		root.add_child(w)
		w.open(m, 14, Kin.MOUTH, 0.0, null)
		check(w.open_question(), "something is asked for")
		w.add_part(Kin.EYES)
		check(w.kin.step(Kin.EYES) == 1 and w.kin.design.of_family(Kin.EYES).size() >= 2 and w.open_question(), "one more eye is one more eye")
		w.add_part(Kin.MOUTH, 0.95, Vector3(0.0, -0.3, -1.0))
		check(w.kin.passes(Kin.MOUTH) == 1 and not w.open_question() and w.kin.design.of_family(Kin.MOUTH).size() == 1, "the jaws are put on, %s: strong enough at once" % ["new" if had == 0 else "it had a small mouth"])
	var room := 0
	while t.add_part(Kin.LEGS, 0.5, Vector3(0.8, -0.6, 0.0)) >= 0 and room < 40: room += 1
	check(t.kin.design.parts.size() <= Design.MAX_PARTS and room < 40, "there is an end to the parts")


## The first animal of somebody new: the card stands there from the start, goes with the first part, and comes back only after six bare seconds.
func _first_card() -> void:
	var plan := RunPlan.make("card", [], false)
	var s := Shaper.new()
	s.fresh = true
	root.add_child(s)
	s.open(plan.bare(), RunPlan.START_CLAY, -1, 0.0, null, true)
	var from_start := s.first_card() and s.first_words() == "Drag a picture onto the body."
	for f in Kin.COUNT:
		if s.add_part(f) >= 0: break
	s._count_bare(0.1)
	var gone := not s.first_card()
	s.undo()
	s._count_bare(5.0)
	var not_yet := not s.first_card()
	s._count_bare(1.5)
	check(from_start and gone and not_yet and s.first_card(), "the first card: there, gone with the first part, back after six bare seconds (%s %s %s)" % [from_start, gone, not_yet])
	s.device = "pad"
	check(s.first_words() == "Move to a picture and press [A].", "and in the words of the pad")
	s.fresh = false
	check(not s.first_card(), "somebody who has played gets no card")
	s.queue_free()


## With the pad in the hand only one thing looks chosen, whatever the mouse left behind.
func _one_mark() -> void:
	var s: Shaper = _make("shaper-pad", 12)[0]
	s.over_eggs = 1
	s.over_back = true
	s.over_slot = 3
	s.over_paint = {"row": 0, "i": 1}
	var ways := [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_LEFT]
	var one := true
	for k in 16:
		s._pad(ways[k % 3] if k < 3 else JOY_BUTTON_DPAD_RIGHT)
		var marks := int(s.over_eggs >= 0) + int(s.over_back) + int(s.over_slot >= 0) + int(not s.over_paint.is_empty()) + int(s.focus >= 0)
		one = one and marks == 1 and s.device == "pad"
	check(one, "pad: never two things marked")
	s.queue_free()


## On every shape of screen the row of parts ends before the eggs and no picture lies on the Back button.
func _fits() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1920, 1200), Vector2i(1920, 1440), Vector2i(2580, 1080)]:
		var screen := SubViewport.new()
		screen.size = size
		root.add_child(screen)
		var m := ShaperMarks.new()
		screen.add_child(m)
		await process_frame
		var back := m.back_rect()
		var clear := true
		for f in Kin.COUNT: clear = clear and not m.slot_rect(f).intersects(back)
		check(clear and m.slot_rect(12).end.x < m.eggs_rect(0).position.x - 34.0 * m.unit(), "%s: the parts end at %.0f, the eggs begin at %.0f" % [str(size), m.slot_rect(12).end.x, m.eggs_rect(0).position.x])
		var strong := m.eggs_rect(0)
		var weak := m.eggs_rect(1)
		var room := 16.0 * m.unit()
		var fits := not strong.intersects(m.slot_rect(12)) and not weak.intersects(m.slot_rect(12)) and not strong.intersects(weak)
		for i in 2:
			fits = fits and ShaperMarks.WORDS_AT[i] * m.unit() + m.lines.get_string_size(ShaperMarks.EGG_WORDS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(26 * m.unit())).x <= strong.size.x - room * 0.4
		check(fits and strong.end.x <= screen.size.x and weak.end.y <= screen.size.y, "%s: the egg buttons with their words cover nothing" % str(size))
		screen.queue_free()


## The words on the eggs are true: two strong ones cost one heart less, in easy mode too, and can be read on the dark plate.
func _saving() -> void:
	for gentle: bool in [false, true]:
		var spent: Array[float] = []
		for how: Array in [WildSim.STRONG, WildSim.MANY]:
			var plan := RunPlan.make("eggs")
			var kins: Array[Kin] = [plan.you]
			var sim := WildSim.make(plan.island(0, Tuning.new()), plan.islands[0], kins, plan.hunter, plan.grazer, 4, 10.0)
			sim.gentle = gentle
			sim.nests = [{"p": sim.leader.pos, "site": 0, "kind": 0}]
			sim.breed(plan.you.copy(), 2, how)
			spent.append(10.0 - sim.hearts)
		check(is_equal_approx(spent[1] - spent[0], 1.0), "easy mode %s: two strong ones save one heart (%.0f against %.0f)" % ["on" if gentle else "off", spent[0], spent[1]])
	check(Ink.contrast(ShaperMarks.SAVES, Ink.INK) >= Ink.RATIO, "and the line about it can be read: %.1f" % Ink.contrast(ShaperMarks.SAVES, Ink.INK))


func _initialize() -> void:
	await process_frame
	await _fits()
	_one_mark()
	_first_card()
	_saving()
	var made := _make("shaper-a", 12)
	var s: Shaper = made[0]
	var parent: Kin = made[1]
	check(s.kin != parent and s.kin.generation == parent.generation + 1, "a copy, one generation older")
	var legal := true
	for p in s.kin.design.parts: legal = legal and s.kin.step(int(p.f)) > 0
	check(legal, "only families it has carry parts")
	check(_round_trip(s.kin), "the opened kin saves and loads unchanged")

	# as many new families as the clay pays for, and one genetic step for what it came with
	var free := _free_family(s.kin)
	var before := s.kin.steps.duplicate()
	s.choose(free[0])
	s.choose(free[1])
	check(s.kin.step(free[0]) == 1 and s.kin.step(free[1]) == 1 and s.chosen == -1, "two new families in one generation")
	check(s.kin.design.of_family(free[0]).size() == 1 and s.kin.design.of_family(free[1]).size() == 1, "each with its part")
	s.shed(free[0])
	s.shed(free[1])
	check(s.kin.steps == before, "and off again")
	s.choose(Kin.EYES)
	s.choose(Kin.LEGS)
	check(s.kin.step(Kin.LEGS) == before[Kin.LEGS] + 1 and s.kin.step(Kin.EYES) == before[Kin.EYES] and s.chosen == Kin.LEGS, "what it came with: a second choice swaps, one step only")
	s.choose(Kin.LEGS)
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
	check(t.copy_part(_first(t, Kin.EYES)) >= 0 and t.used_clay() <= t.clay, "no clay left: more of the same is still free")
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

	# more of the same is free
	var v: Shaper = _make("shaper-c", 12)[0]
	var was := v.used_clay()
	var leg := _first(v, Kin.LEGS)
	var copy := v.copy_part(leg)
	check(copy >= 0 and v.used_clay() == was and int(v.kin.design.parts[copy].x) == 1, "a copied leg costs nothing")
	v.remove_part(leg)
	check(v.used_clay() == was and v.kin.step(Kin.LEGS) > 0 and not v.kin.design.parts[_first(v, Kin.LEGS)].has("x"), "take the first off: the copy takes its place")
	check(v.copy_part(_first(v, Kin.MOUTH)) == -1, "a mouth is not copied")

	_by_hand()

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
