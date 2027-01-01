extends SceneTree
## Plays journeys and writes one JSON line per island: the numbers behind tests/run_all.py balance.
##   godot --headless --path . --script res://tests/runs.gd -- mode=normal|easy|new runs=N from=N out=PATH
## The player is the one of tests/person.gd (late and clumsy, `kind=eye` for the bot that sees everything).
const P := preload("person.gd")
const LIMIT := 900.0
var a := {}
var _t := Tuning.new()
var f: FileAccess


func _init() -> void:
	for q in OS.get_cmdline_user_args():
		var kv := q.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	f = FileAccess.open(a.get("out", "user://runs.jsonl"), FileAccess.WRITE)
	if f == null:
		print("FAIL no out")
		quit(1)
		return
	var won := 0
	for k in int(a.get("runs", 4)): won += int(_journey(int(a.get("from", 0)) + k))
	print("won %d of %s  %s" % [won, a.get("runs", 4), a])
	f.close()
	quit()


func _journey(n: int) -> bool:
	var mode: String = a.get("mode", "normal")
	var short := mode == "new"
	var word: String = "a%d" % n
	var plan := RunPlan.make(word, [], short)
	var gentle := mode in ["easy", "new"]
	var kins: Array[Kin] = [plan.you]
	var count := 4
	var hearts := 2.0 if gentle or word in [RunPlan.FIRST, RunPlan.LESSON] else 3.0
	var r := RandomNumberGenerator.new()
	r.seed = n * 977 + 3
	for i in plan.length:
		# as in the game: an island that is open on arrival asks for something else
		if i > 0 and plan.keep_asking(i, kins[kins.size() - 1]): plan.fit(plan.you)
		if i == 2 or i == 4:
			var k: Kin = kins[kins.size() - 1].copy()
			var o := Odd.offer(plan.seed_text + str(i), k.odd, plan.islands[i], Changed.WILD)
			k.odd |= 1 << o[r.randi_range(0, o.size() - 1)]
			k.grow()
			kins[kins.size() - 1] = k
		var s := WildSim.make(plan.island(i, _t), plan.islands[i], kins, plan.hunter, plan.grazer, count, hearts)
		s.gentle = gentle
		s._r.seed = hash("%d:%d" % [n, i])
		var clay := int(plan.islands[i].clay)
		var b: P.Eye = P.Eye.new(s, clay, n * 31 + i) if a.get("kind", "person") == "eye" else P.Person.new(s, clay, n * 31 + i)
		b.other = r.randf() < 0.5
		b.how = WildSim.STRONG if r.randf() < 0.5 else WildSim.MANY
		if r.randf() < 0.3: b.site = r.randi_range(0, 2)
		_play(s, b, {"run": n, "i": i, "mode": mode, "word": word, "barrier": Kin.BARRIERS[s.isl.barrier]})
		if s.over != "won": return false
		count = clampi(s.pack().size(), 3, 8)
		hearts = maxf(s.hearts, 2.0)
	return true


func _play(s: WildSim, b: P.Eye, d: Dictionary) -> void:
	var again := 0
	while s.time < LIMIT:
		s.tick(b.wish())
		b.read()
		if s.over == "won": break
		if s.over == "gone":
			if not s.again(): break
			again += 1
			b.reset()
	d.merge({"over": s.over, "time": s.time, "again": again, "deaths": b.deaths, "m": b.m}, true)
	f.store_line(JSON.stringify(d))
	f.flush()
