extends SceneTree
## Fossils: each island's fossil can be reached by a build that wears its own part, the data and the save, and Looks.
##   godot --headless --path . -s tests/fossils.gd      prints FOSSILS ok
## Looks.roll must give what it gave before fossils: DIGESTS was recorded from the code before shapes were added to places.

const DIGESTS: Array[int] = [4152785459, 1403858666, 384159911, 420234076, 2717346279, 1204394478, 2682030864, 2793109664, 3525644870, 2612287798,
	3704920240, 918117076, 2903956586, 268352913, 2693487070, 1212032887, 1570147784, 1662520035, 2033255571, 1539598439, 4134722030, 3874735963,
	3181261073, 4082630652, 1955620772, 1312167322, 4050000476, 2186210852, 43195087, 280607465, 3910203859, 3836274776, 3770274313, 4174777986,
	281886585, 214330526, 1336943694, 383413405, 2083680241, 2421516318, 3282382188, 559845841, 2720692450, 1781380874, 3368532257, 890751522,
	402454641, 1756553558, 520199130, 3064455410]
const PATH := "user://test_fossils.json"
var bad := 0


func check(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok:
		bad += 1


func digest(l: Looks) -> int:
	return str([l.name, l.base, l.second, l.pattern, l.phase, l.shape, l.eye, l.eye_size, l.lid, l.frown, l.hip_front, l.hip_back, l.leg_long,
		l.leg_thick, l.knee_out, l.fin, l.fin_droop, l.antenna, l.shell_axis, l.shell_reach]).hash()


func _init() -> void:
	looks_checks()
	data_checks()
	save_checks()
	reach_checks()
	natives_checks()
	discovery()
	for p in [PATH, "user://test_fossils.tmp", "user://test_fossils.broken"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("FOSSILS ", "ok" if bad == 0 else "FAILED %d" % bad)
	quit(bad)


# ------------------------------------------------------------------------------------------------ Looks

func looks_checks() -> void:
	print("-- looks")
	var same := 0
	for i in 50:
		if digest(Looks.roll("seed%d" % i)) == DIGESTS[i]:
			same += 1
	check(same == 50, "Looks.roll gives what it gave before: %d of 50 seeds" % same)
	var l := Looks.roll("moss")
	var p := l.places()
	check(p.has("shape") and (p.shape as Array).size() == 6 and (p.shape[0] is int), "places carry the six shapes")
	# round trip, with a shape the roll never gives
	var l2 := Looks.roll("moss")
	var q := p.duplicate(true)
	q.shape = [2, 2, 2, 2, 2, 2]
	l2.apply_places(JSON.parse_string(JSON.stringify(q)))
	check(l2.shape == PackedInt32Array([2, 2, 2, 2, 2, 2]), "apply_places reads the shapes (also after JSON turned them into floats)")
	# rubbish
	for junk in [[1, 2, 3], "x", {"a": 1}, [0, 1, "a", 0, 0, 0], [0, 1, 2, 0, 0, null], [0, 1, 2, 0, 0, NAN], [0, 1, 2, 0, 0, 0, 1], 5, null]:
		var l3 := Looks.roll("moss")
		l3.apply_places({"shape": junk})
		check(l3.shape == Looks.roll("moss").shape, "rubbish %s changes nothing" % str(junk))
	var l4 := Looks.roll("moss")
	l4.apply_places({"shape": [99, -4, 7, 2.9, 1, 0]})
	check(l4.shape == PackedInt32Array([2, 0, 2, 2, 1, 0]), "numbers are clamped into 0..2 (%s)" % str(l4.shape))
	l4.apply_places({})
	check(l4.shape == PackedInt32Array([2, 0, 2, 2, 1, 0]), "no shape key leaves the shapes as they are")


# ------------------------------------------------------------------------------------------------ data

func data_checks() -> void:
	print("-- data")
	check(Array(Fossils.GENE) == [1, 2, 0, 5, 4], "the genes of the five fossils")
	for i in 5:
		check(Fossils.unlocked(1 << i, Fossils.GENE[i]), "island %d: its own bit unlocks gene %d" % [i + 1, Fossils.GENE[i]])
		check(not Fossils.unlocked(31 & ~(1 << i), Fossils.GENE[i]), "island %d: without it that gene stays locked" % (i + 1))
		check(not Fossils.unlocked(1 << i, Fossils.FINS), "island %d: one fossil does not give the fins" % (i + 1))
	check(Fossils.unlocked(31, Fossils.FINS) and Fossils.found_all(31) and not Fossils.found_all(15), "all five give the fins their shape")
	check(Fossils.line(0) == "They dug up frog legs." and Fossils.line(4) == "They dug up flat spikes.", "the lines")
	var g := Game.new()
	check(g.dig(2) and not g.dig(2) and g.has_fossil(2) and not g.has_fossil(1) and g.fossils == 4, "Game.dig sets a bit once")
	check(g.dig(9) and not g.dig(10) and not g.dig(-1) and g.fossils == 4 + 512, "there are ten")
	check(Fossils.bit(3, 0) == 3 and Fossils.bit(3, 1) == 8 and Fossils.buried(0, 3) == 2 and Fossils.buried(8, 3) == 1 and Fossils.buried(8 + 256, 3) == 0, "two bits for each island")
	check(Fossils.line(5) == "They dug up a ringed skin." and Fossils.lines_of(33) == "They dug up frog legs and a ringed skin." and Fossils.lines_of(0) == "", "the lines of the skins")
	check(Fossils.skins(31, 2) == [2] and Fossils.skins(32 + 512, 1) == [1, 4, 8], "its own skin first, then those that were found")
	check(Fossils.skin_name(4, 1) == "Ringed skin" and Fossils.skin_name(8, 1) == "Swirled skin" and Fossils.skin_name(1, 1) == "Its own skin", "what they are called")
	var own := Looks.roll("moss").pattern
	for v in [4, 4.0, own]:
		check(int(Fossils.clean_places({"skin": v}, "moss", 32).skin) == int(v), "skin %s is kept when it was found" % str(v))
	for v in [5, -1, 9, 99, NAN, "x", null, [4], (own + 1) % 4]:
		check(not Fossils.clean_places({"skin": v}, "moss", 32).has("skin"), "skin %s is dropped" % str(v))
	var l := Looks.roll("moss")
	l.apply_places({"skin": 7})
	check(l.pattern == 7 and l.copy().pattern == 7 and l.vary("moss:1", 5).pattern == 7 and l.own_pattern == own, "a skin stays on in a copy and in the herd")
	l.apply_places({"skin": 9})
	check(l.pattern == 7, "a skin that does not exist changes nothing")
	var before := Looks.roll("moss").keep()
	l.put_back(before)
	check(l.pattern == own, "undo brings back its own skin")


# ------------------------------------------------------------------------------------------------ save

func put(text: String) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func save_checks() -> void:
	print("-- save")
	var g := Game.new()
	g.fossils = 21
	g.species_seed = "moss"
	var l := Looks.roll("moss")
	l.shape = PackedInt32Array([2, 2, 1, 0, 2, 2])
	g.remember(Build.of(3), l, l.places(), [], 9)
	var s := Save.new(PATH)
	check(s.write(g), "written")
	var h := s.load_game()
	check(h != null and h.fossils == 21, "fossils survive a round trip (%s)" % str(h.fossils if h else -1))
	# 21 = islands 1, 3, 5: legs, eyes and spikes are unlocked, the rest falls back to the roll
	var rolled := Looks.roll("moss").shape
	var want := PackedInt32Array([2, 2, rolled[2], rolled[3], 2, rolled[5]])
	check(Array(h.last[0].places.shape) == Array(want), "shapes that are not dug up fall back to the roll, the others stay (%s)" % str(h.last[0].places.shape))
	check(Array(h.made[0].places.shape) == Array(want), "the same in the species list")
	for v in ["x", [1], -1, -7, 99, 3.9, null, {"a": 1}, true]:
		put(JSON.stringify({"done": 1, "fossils": v}))
		var w := s.load_game()
		var expect := 0
		if v is float or (v is int and not (v is bool)):
			expect = (int(v) & 1023) if int(v) > 0 else 0
		check(w != null and w.fossils == expect, "fossils %s becomes %d (%d)" % [str(v), expect, w.fossils if w else -1])
	put(JSON.stringify({"done": 1}))
	check(s.load_game().fossils == 0, "no fossils key means none")
	# an edited file cannot hold a locked shape; rubbish in shape is dropped
	put(JSON.stringify({"done": 1, "species_seed": "moss", "last": {"0": {"key": "3 000000 0,0,0", "places": {"shape": [2, 2, 2, 2, 2, 2]}}},
		"made": [{"seed": "moss", "key": "3 000000 0,0,0", "island": 0, "home": 8, "places": {"shape": "no"}}]}))
	var e := s.load_game()
	check(Array(e.last[0].places.shape) == Array(rolled), "an edited file cannot hold locked shapes")
	check(not e.made[0].places.has("shape"), "a shape that is not a list is dropped")


# ------------------------------------------------------------------------------------------------ the sim

func reach_checks() -> void:
	print("-- reach")
	var t := Tuning.new()
	for i in 5:
		var isl := Campaign.island(i, t)
		var c := Campaign.at(i)
		var bit := 1 << Fossils.GENE[i]
		var plain: Array[String] = []
		var winners_plain: Array[String] = []
		var reached: Array[String] = []
		for m in 64:
			if m & ~Campaign.wearable(i) != 0:
				continue
			var b := Build.of(m)
			if b.clay() > int(c.clay):
				continue
			var sp := b.species(t)
			var r0 := Sim.run(isl, sp, t, false)
			if r0.fossils & 1 != 0:
				plain.append(Species.label(m))
				if r0.home >= Campaign.HEAVY:
					winners_plain.append(Species.label(m))
			if m & bit == 0:
				continue
			for w in [20, 60, 100]:
				var r := Sim.run(isl, sp, t, false, Vector2.INF, w, isl.fossils[0])
				if r.fossils & 1 != 0:
					reached.append("%s@%d" % [Species.label(m), w])
					break
		check(not reached.is_empty(), "island %d: a build that wears gene %d reaches the fossil with a whistle (%s)" % [i + 1, Fossils.GENE[i], ", ".join(reached)])
		var good: Array[String] = []
		for m in 64:
			if m & ~Campaign.wearable(i) != 0 or Build.of(m).clay() > int(c.clay) or good.size() > 0:
				continue
			var sp := Build.of(m).species(t)
			if Sim.run(isl, sp, t, false).home < Campaign.HEAVY:
				continue
			for w in [20, 60, 100]:
				if Sim.run(isl, sp, t, false, Vector2.INF, w, isl.fossils[1]).fossils & 2 != 0:
					good.append("%s@%d" % [Species.label(m), w])
					break
		check(not good.is_empty(), "island %d: a species that wins there reaches the old skin with a whistle (%s)" % [i + 1, ", ".join(good)])
		print("   island %d: without a whistle these touch it: %s; plain winners among them: %s" % [i + 1, plain, winners_plain])


## Does an ordinary losing starter run (no whistle) show the player where the fossil lies? Printed only.
## The view reveals a circle of 7 m with eyes (1.8 m without) round every walking animal, and the fossil rises once the land there is above 0.6,
## which a circle gives for a distance of about 0.6 of its radius (the edge is lumpy).
func discovery() -> void:
	print("-- discovery (nothing is checked)")
	var t := Tuning.new()
	for i in 5:
		var isl := Campaign.island(i, t)
		var c := Campaign.at(i)
		var b := Build.of(int(c.starter))
		var rec := Sim.run(isl, b.species(t), t, true)
		var f := isl.fossils[0]
		var near := INF
		var steps := rec.frames.size() / RunRecord.STRIDE
		for k in steps:
			var p := Vector2(rec.frames[k * RunRecord.STRIDE], rec.frames[k * RunRecord.STRIDE + 1])
			near = minf(near, p.distance_to(f))
		var radius := 7.0 if b.mask & Species.EYES != 0 else 1.8
		print("   island %d: starter %s, %d home, nearest animal %.1f m to the fossil, sight %.1f m, shown from %.1f m: %s" % [
			i + 1, Species.label(b.mask), rec.home, near, radius, radius * 0.6, "seen" if near < radius * 0.6 else "NOT seen"])


func natives_checks() -> void:
	for k in 5:
		var quick := FossilView.silhouette(FossilView.SKIN + k)
		var t0 := Time.get_ticks_msec()
		var full: Array[Vector2] = FossilView.make(FossilView.SKIN + k).loop
		var ms := Time.get_ticks_msec() - t0
		check(quick.size() == full.size() and quick[7].distance_to(full[7]) < 0.01, "old skin %d: the line on the table is the line in the ground (made in %d ms)" % [k + 1, ms])
	print("-- natives")
	var t := Tuning.new()
	for i in 5:
		var isl := Campaign.island(i, t)
		var near := INF
		for pl in Natives.find_places(isl, t, Campaign.ISLANDS[i].natives):
			for f in isl.fossils:
				near = minf(near, (pl.pos as Vector2).distance_to(f))
		check(near >= 3.0, "island %d: the natives keep %.1f m from what is buried" % [i + 1, near])
