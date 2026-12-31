extends SceneTree
## The first journey, without a window: the plan is the one that was chosen, the save keeps it, a new word comes after it, and a bot gets through
## all five islands. One life of the islands per try; a player who loses gets the same islands again.
##   godot --headless --path . --script res://tests/first_journey.gd -- [tries] [gentle 0/1]

const LIMIT := 900.0
var _bad := 0
var _good := 0


func ok(what: bool, name: String) -> void:
	if what: _good += 1
	else:
		_bad += 1
		print("FAIL ", name)


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var tries := int(a[0]) if a.size() > 0 else 4
	var kind := a.size() > 1 and a[1] == "1"
	_plan()
	_save()
	var bots: Variant = load("res://tests/wild_bot.gd").get_script_constant_map()["Bot"]
	var won := 0
	var minutes := 0.0
	for n in tries:
		var at := _journey(bots, n, kind)
		won += 1 if at.x == 5 else 0
		minutes += at.y / 60.0
	print("first journey: bot won %d of %d, %.1f min each" % [won, tries, minutes / maxi(tries, 1)])
	if tries > 0: ok(won > 0, "a bot gets through the first journey")
	print("first_journey: %d passes, %d fails" % [_good, _bad])
	quit(1 if _bad else 0)


func _plan() -> void:
	var p := RunPlan.make(RunPlan.FIRST)
	ok(p.order == RunPlan.FIRST_ORDER, "the order is the chosen one")
	ok(not p.order.has(p.you.null_gene), "no island asks for the part that can never grow")
	for i in 5: ok(int(p.islands[i].barrier) == RunPlan.FIRST_ORDER[i] and int(p.islands[i].index) == i, "island %d has its barrier" % (i + 1))
	var old := Kin.roll("somebody").to_dict()
	var q := RunPlan.make(RunPlan.FIRST, [old, old, old])
	ok(q.hunter.name == p.hunter.name and q.grazer.name == p.grazer.name, "earlier species do not change it")
	ok(RunPlan.next_word([]) == RunPlan.FIRST, "it is the first word")
	ok(RunPlan.next_word([{"won": false}, {"won": false}]) == RunPlan.FIRST, "it comes back after a loss")
	ok(RunPlan.next_word([{"won": true}]) != RunPlan.FIRST, "a new word after a win")
	ok(RunPlan.next_word([{}, {}, {}]) != RunPlan.FIRST, "a new word after three runs")


func _save() -> void:
	var path := "user://first_journey_test.json"
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	var p := RunPlan.make(RunPlan.FIRST)
	var line: Array[Kin] = [p.you]
	var s := WildSave.new(path)
	s.keep(p.seed_text, 3, line, p.hunter, p.grazer, 2.5, 7)
	var t := WildSave.new(path)
	ok(t.has_run() and int(t.run.at) == 3 and int(t.run.lost) == 7, "the save knows the island and the lost ones")
	ok(RunPlan.make(str(t.run.seed)).order == p.order, "the order is the same after a resume")
	t.finish(p.you, true)
	var u := WildSave.new(path)
	ok(not u.has_run() and RunPlan.next_word(u.past) != RunPlan.FIRST, "after the end somebody new comes")
	DirAccess.remove_absolute(path)


## How many islands were won, and the seconds it took.
func _journey(bots: Variant, n: int, kind: bool) -> Vector2:
	var plan := RunPlan.make(RunPlan.FIRST)
	var kins: Array[Kin] = [plan.you]
	var all := 0.0
	var count := 4
	var tuning := Tuning.new()
	for i in 5:
		var sim := WildSim.make(plan.island(i, tuning), plan.islands[i], kins, plan.hunter, plan.grazer, count, 2.0)
		sim.gentle = kind or i == 0
		sim._r.seed = hash("%d:%d" % [n, i])               # the same island, other days
		var b: Variant = bots.new(sim, plan.islands[i].clay)
		b.how = WildSim.STRONG if n % 2 == 0 else WildSim.MANY        # the two nests of eggs the table offers
		while sim.time < LIMIT:
			sim.tick(b.wish())
			b.read()
			if sim.over == "won": break
			if sim.over == "gone":
				if not sim.again(): break
				b.reset()
		all += sim.time
		print("  try %d, island %d %s: %s after %.0f s, pack %d, broods %d, deaths %s" % [n, i + 1, Kin.BARRIERS[sim.isl.barrier], sim.over, sim.time, sim.pack().size(), b.broods, str(b.deaths)])
		if sim.over != "won": return Vector2(i, all)
		count = clampi(sim.pack().size(), 3, 8)
	return Vector2(5, all)
