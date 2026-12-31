extends SceneTree
## The journey of somebody who has never played, without a window: a player who does nothing but what the card says, at the place the arrow
## points to, gets through all three islands; and through any other short journey.
##   godot --headless --path . --script res://tests/guide_test.gd -- [random journeys]

const LIMIT := 900.0
var _bad := 0
var _bots: Variant
var _t := Tuning.new()


func ok(what: bool, name: String) -> void:
	print("PASS  " if what else "FAIL  ", name)
	if not what: _bad += 1


func _init() -> void:
	_bots = load("res://tests/wild_bot.gd").get_script_constant_map()["Bot"]
	var p := RunPlan.make(RunPlan.FIRST, [], true)
	ok(p.length == 3 and p.order.slice(0, 3) == RunPlan.SHORT_ORDER.slice(0, 3), "three islands: %s" % str(p.order))
	ok(not p.order.has(p.you.null_gene) and p.order.size() == 5, "none asks for the part that can never grow")
	ok(RunPlan.make(RunPlan.FIRST).order == RunPlan.FIRST_ORDER and RunPlan.make(RunPlan.FIRST).length == 5, "the long journey is as it was")
	for i in p.length:
		var k := p.you.copy()
		for j in i + 1: k.set_step(p.order[j], 2)
		var dear := p.you.copy()                                   # and for the other answer every time
		for j in i + 1:
			for f in p.you.answers(p.order[j]): if f != p.order[j]: dear.set_step(f, maxi(dear.step(f), Kin.need(p.order[j], f)))
		ok(dear.clay() <= int(p.islands[i].clay), "island %d: and for the other answer (%d)" % [i + 1, dear.clay()])
		ok(p.you.step(p.order[i]) == 1 and k.clay() <= int(p.islands[i].clay), "island %d: one step is missing, and there is clay for it (%d of %d)" % [i + 1, k.clay(), int(p.islands[i].clay)])
	var won := 0
	for n in 3: won += 1 if _journey(RunPlan.FIRST, n) else 0
	ok(won >= 2, "the first journey: %d of 3" % won)
	won = 0
	for n in 3: won += 1 if _journey(RunPlan.FIRST, n, true) else 0
	ok(won >= 2, "the first journey with the other answer and many weak young: %d of 3" % won)
	var a := OS.get_cmdline_user_args()
	var more := int(a[0]) if a.size() > 0 else 4
	won = 0
	for n in more: won += 1 if _journey("new%d" % n, n, n % 2 == 1) else 0
	ok(won * 3 >= more * 2, "other journeys: %d of %d" % [won, more])
	var g := Guide.new()
	var kins: Array[Kin] = [p.you]
	for bar in Kin.GATES:                                      # every text can be made, on every barrier
		var d: Dictionary = p.islands[0].duplicate()
		d.barrier = bar
		var s := WildSim.make(Island.make_wild("words%d" % bar, 0.5, 0.5, 0.4, bar, _t), d, kins, p.hunter, p.grazer, 4, 2.0)
		g.setup(s, null, null, null, null)
		for key: String in ["hungry", "hunter", "home", "find", "hearts", "lay", "grow", "young", "cross", "egg", "gather", "part", "eggs"]:
			var w := g._words(key)
			if w.size() < 3 or str(w[0]) == "" or str(w[1]) == "" or str(w).contains("%"): ok(false, "words for %s, %s: %s" % [key, Kin.FAMILIES[bar], str(w)])
	g.free()
	_quiet_card(p)
	print("%d fails" % _bad)
	quit(_bad)


## The card only comes when somebody is stuck.
func _quiet_card(p: RunPlan) -> void:
	var kins: Array[Kin] = [p.you]
	var s := WildSim.make(p.island(0, _t), p.islands[0], kins, p.hunter, p.grazer, 4, 2.0)
	s.gentle = true
	var g := Guide.new()
	g.setup(s, null, null, null, null)
	g.step(WildSim.DT)
	ok(g.now != "" and g.gate(g._wanted()) == "", "no card at the start")
	var first := g.now
	var limit := float(Guide.PATIENCE_OF[first]) * 0.6
	_wait(g, limit)
	ok(g.gate(g._wanted()) == first, "the card after the patience (%s)" % first)
	g._says = first
	g._shown = g._words(first)
	ok(not g.speaks(), "no words with it yet")
	_wait(g, TaskCard.MORE)
	ok(g.speaks(), "the words later")
	g.progress()
	ok(g.gate(g._wanted()) == "", "gone after progress")
	g.free()


func _wait(g: Guide, seconds: float) -> void:
	for i in ceili(seconds / WildSim.DT) + 1: g.step(WildSim.DT)


func _journey(word: String, n: int, other := false) -> bool:
	var plan := RunPlan.make(word, [], true)
	var kins: Array[Kin] = [plan.you]
	var count := 4
	var all := 0.0
	for i in plan.length:
		var s := WildSim.make(plan.island(i, _t), plan.islands[i], kins, plan.hunter, plan.grazer, count, 2.0)
		s.gentle = true
		s._r.seed = hash("%d:%d" % [n, i])
		var g := Guide.new()
		g.setup(s, null, null, null, null)
		var walker: Variant = _bots.new(s, int(plan.islands[i].clay))
		var times := {}
		var lives := 0
		var broods := 0
		while s.time < LIMIT:
			var w := WildSim.Wish.new()
			var l := s.leader
			g.step(WildSim.DT)
			if l and l.alive():
				var to := g.where()
				var far := l.pos.distance_to(to) if to.is_finite() else 0.0
				var click := s._tick % 24 == 0
				match g.now:
					"hungry", "hearts", "grow":
						if far > 0.75: w.move = walker.go(to)
						w.grab = click and far < 0.95
					"hunter":
						if far > 1.0: w.move = (to - l.pos).normalized()
						w.act = click and far < 1.6
					"home":
						w.move = (s.isl.nest - l.pos).normalized()
						w.run = true
					"find", "cross", "egg":
						walker.cross_only = true
						w = walker.wish()
						walker.cross_only = false
					"lay":
						if far > 1.1: w.move = walker.go(to)
						elif s.hearts >= s.price_brood():
							var k: Kin = kins[kins.size() - 1].copy()
							k.generation += 1
							var bar := s.isl.barrier
							var ways := k.answers(bar)
							var f: int = ways[ways.size() - 1] if other else ways[0]
							if k.passes(bar) == 0:
								k.set_step(f, Kin.need(bar, f))                 # the table of a new player takes the whole way at once
								if f != bar and int(Kin.OTHER[bar][2]) == 1: k.branch |= 1 << f
							if k.design.of_family(f).is_empty(): k.design.sprout(f, k.seed_text)
							k.grow()
							var how: Array = WildSim.MANY if other else WildSim.STRONG
							s.breed(k, int(how[0]), how)
							broods += 1
					"young":
						var b := g._heir()
						if b: s.lead_young(b)
					"gather": w.call = s._tick % 60 == 0
			s.tick(w)
			times[g.now] = float(times.get(g.now, 0.0)) + WildSim.DT
			s.events.clear()
			if s.over == "won": break
			if s.over == "gone":
				if not s.again(): break
				lives += 1
				walker.reset()
		all += s.time
		var list := ""
		for k: String in times: list += "%s %.0f  " % [k, times[k]]
		print("  %s %d, island %d %s: %s after %.0f s, pack %d, broods %d, again %d: %s" % [word, n, i + 1, Kin.FAMILIES[s.isl.barrier], s.over, s.time, s.pack().size(), broods, lives, list])
		g.free()
		if s.over != "won": return false
		count = clampi(s.pack().size(), 3, 8)
	print("  %s %d: %.1f min" % [word, n, all / 60.0])
	return true
