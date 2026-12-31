extends SceneTree
## Every barrier has two answers, and both really get a pack across: with the part, without it, on every barrier.
##   godot --headless --path . --script res://tests/ways_test.gd

var _bad := 0
var _t := Tuning.new()
var _bot: Variant


func ok(what: bool, name: String) -> void:
	print("PASS  " if what else "FAIL  ", name)
	if not what: _bad += 1


func _init() -> void:
	_bot = load("res://tests/wild_bot.gd").get_script_constant_map()["Bot"]
	for bar in Kin.GATES:
		var o: Array = Kin.OTHER[bar]
		ok(int(o[0]) != bar, "%s: two different parts" % Kin.BARRIERS[bar])
		for way in 3: _try(bar, way)
	print("%d fails" % _bad)
	quit(_bad)


## way 0: the part of that name. 1: the other one. 2: neither.
func _try(bar: int, way: int) -> void:
	var won := 0
	var took := 0.0
	var pack := 0
	var rounds := 4
	for n in rounds:
		var plan := RunPlan.make("way%d" % n)
		var k := plan.you.copy()
		k.null_gene = -1
		for f in Kin.COUNT: k.set_step(f, 0)
		k.set_step(Kin.LEGS, 1)
		if way == 0: k.set_step(bar, 2)
		if way == 1:
			k.set_step(int(Kin.OTHER[bar][0]), int(Kin.OTHER[bar][1]))
			if int(Kin.OTHER[bar][2]) == 1: k.branch = 1 << int(Kin.OTHER[bar][0])
		for f in Kin.COUNT: if k.step(f) > 0 and k.design.of_family(f).is_empty(): k.design.sprout(f, k.seed_text)
		k.grow()
		var d: Dictionary = plan.islands[1].duplicate()
		d.merge({"barrier": bar, "hunters": 0, "bird": false, "seed": "way%d:%d" % [n, bar]}, true)
		var kins: Array[Kin] = [k]
		var s := WildSim.make(Island.make_wild(d.seed, 0.6, 0.5, 0.45, bar, _t), d, kins, plan.hunter, plan.grazer, 4, 0.0)
		var b: Variant = _bot.new(s, 12)
		b.cross_only = true
		while s.time < 150.0 and s.over == "":
			for q in s.pack(): q.food = 0.8
			s.tick(b.wish())
			b.read()
		if s.over == "won":
			won += 1
			took += s.time
			pack += s.pack().size()
	var who: String = ["with " + Kin.FAMILIES[bar], "with " + Kin.FAMILIES[int(Kin.OTHER[bar][0])], "with neither"][way]
	# nobody who sees or feels no holes is stopped by them, but it costs nearly everybody
	if way == 2 and bar in [Kin.EYES, Kin.FEELERS]: ok(pack <= won * 2, "%s, %s: it costs nearly everybody, %.1f are left" % [Kin.BARRIERS[bar], who, float(pack) / maxf(won, 1)])
	else: ok(won == 0 if way == 2 else won >= rounds - 1, "%s, %s: %d of %d across, %.0f s, %.1f of them" % [Kin.BARRIERS[bar], who, won, rounds, took / maxf(won, 1), float(pack) / maxf(won, 1)])
