extends SceneTree
## Loose islands: the word is cleaned, the same word always gives the same fair island, the row survives a save, and a broken
## save cannot hurt. Headless. Own save file (user://test_loose.json).
##   godot --headless --path . -s tests/loose.gd      prints LOOSE ok
const PATH := "user://test_loose.json"
const WORDS := ["fern 412", "moss", "borro", "53", "hello", "café", "1", "zebra", "clay 7", "tuba", "reed-9", "north"]
var bad := 0


func check(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok:
		bad += 1


func put(text: String) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _init() -> void:
	t_clean()
	t_dials()
	t_words()
	t_cancel()
	t_game()
	t_save()
	t_broken()
	for p in [PATH, "user://test_loose.tmp", "user://test_loose.broken"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("LOOSE ", "ok" if bad == 0 else "FAILED %d" % bad)
	quit(bad)


func t_clean() -> void:
	print("-- clean")
	check(Loose.clean("") == "" and Loose.clean("   ") == "", "empty and spaces give nothing")
	check(Loose.clean("😀😀") == "" and Loose.clean("!!??") == "", "emoji and punctuation give nothing")
	check(Loose.clean("  Fern   412 ") == "fern 412", "lower case, one space, no edges")
	check(Loose.clean("Fern 😀 412") == "fern 412", "an emoji in the middle goes and the spaces close up")
	check(Loose.clean("Café Ñandú") == "café ñandú", "accents stay")
	check(Loose.clean("Пример слово") == "пример слово" and Loose.clean("日本語") == "日本語", "other scripts stay")
	check(Loose.clean("a-b_c.d") == "a-bcd", "hyphens stay, the rest of the punctuation goes")
	var long := Loose.clean("abcdefghijklmnopqrstuvwxyz0123456789")
	check(long.length() == 16 and long == "abcdefghijklmnop", "very long words are cut to 16")
	check(Loose.clean("abcdefghijklmno qrstu") == "abcdefghijklmno", "a cut never leaves a space at the end")
	check(Loose.clean("\tfern\n412") == "fern412" or Loose.clean("\tfern\n412") == "fern 412", "tabs and line breaks do not stay")
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var w := Loose.word(r)
	check(Loose.clean(w) == w and w.contains(" "), "a suggested word is already clean (%s)" % w)


func t_dials() -> void:
	print("-- dials")
	var same := true
	var inside := true
	var kinds := {}
	for k in 60:
		var d := Loose.dials("w%d" % k, k % 4)
		if str(d) != str(Loose.dials("w%d" % k, k % 4)):
			same = false
		var on := int(d.wind > 0.0) + int(d.water > 0.0) + int(d.watcher)
		if on < 1 or d.slope < 0.25 - 1e-6 or d.slope > 0.75 + 1e-6 or (d.wind > 0.0 and (d.wind < 0.70 - 1e-6 or d.wind > 1.0 + 1e-6)) or (d.water > 0.0 and (d.water < 0.50 - 1e-6 or d.water > 0.85 + 1e-6)):
			inside = false
		if absf(d.slope / 0.05 - roundf(d.slope / 0.05)) > 0.0001:
			inside = false
		kinds["%s%s%s" % [d.wind > 0.0, d.water > 0.0, d.watcher]] = true
	check(same, "the same word and attempt give the same dials")
	check(inside, "every pressure set has at least one pressure, the dials are in range and in steps of 0.05")
	check(kinds.size() >= 5, "many different pressure sets turn up (%d of 7)" % kinds.size())


func homes_of(row: Dictionary) -> PackedInt32Array:
	var t := Tuning.new()
	var isl := Island.make(row.seed, row.wind, row.water, row.slope, row.watcher, t)
	var h := PackedInt32Array()
	h.resize(64)
	for m in 64:
		h[m] = Sim.run(isl, Build.of(m).species(t), t, false).home
	return h


func t_words() -> void:
	print("-- twelve words, solved twice")
	for w: String in WORDS:
		var word := Loose.clean(w)
		var t0 := Time.get_ticks_msec()
		var a := Loose.solve_now(word)
		var ms := Time.get_ticks_msec() - t0
		var b := Loose.solve_now(word)
		check(JSON.stringify(a) == JSON.stringify(b), "%s: the same word gives the same row twice (%d ms)" % [word, ms])
		var h := homes_of(a)
		var j := Loose.judge(h)
		var starter: int = a.starter
		print("   %-9s attempt %d  wins %2d fit %2d bare %2d  starter %d (%d parts) home %d  natives %s" % [word, a.attempt, j.wins, j.fit, h[0], starter, Loose._parts(starter), h[starter], str(a.natives)])
		check(j.fair, "%s: fair (%d builds carry it, %d fit in %d clay, the bare ball got %d home)" % [word, j.wins, j.fit, Loose.CLAY, h[0]])
		check(h[starter] < RunRecord.HEAVY, "%s: the starter loses (%d got home)" % [word, h[starter]])
		check(Loose._parts(starter) >= 3 and Build.of(starter).clay() <= Loose.CLAY, "%s: the starter has at least three parts and fits" % word)
		check(h[a.natives[0]] >= RunRecord.HEAVY and h[a.natives[1]] >= RunRecord.HEAVY and a.natives[0] != a.natives[1], "%s: both natives win (%d, %d)" % [word, h[a.natives[0]], h[a.natives[1]]])
		var near := false
		for m in 64:
			if h[m] >= RunRecord.HEAVY and Build.of(m).clay() <= Loose.CLAY and Loose._parts(m ^ starter) <= 2:
				near = true
		check(near, "%s: one or two changes of the starter reach a winner that fits" % word)
		check(a.clay == 13 and a.owned == 63 and a.taken == 0 and a.brings == 0 and a.doom == 0 and a.seed == word, "%s: the row says 13 clay, 63 owned, nothing taken, no gift" % word)
		check(str(Loose.row_from(word, a.attempt, starter, a.natives)) == str(a), "%s: the row can be built again from the word, attempt, starter and natives" % word)
	# the judge on made-up numbers
	var h := PackedInt32Array()
	h.resize(64)
	check(not Loose.judge(h).fair, "judge: nobody wins is not fair")
	h[3] = 8
	h[5] = 9
	check(Loose.judge(h).fair, "judge: two winners and the bare ball losing is fair")
	h[0] = 10
	check(not Loose.judge(h).fair, "judge: the bare ball winning is not fair")
	h[0] = 0
	for m in range(1, 30):
		h[m] = 8
	check(not Loose.judge(h).fair, "judge: more than twenty winners is not fair")
	h.fill(0)
	h[63] = 8
	h[62] = 8
	check(not Loose.judge(h).fair, "judge: winners that need more than 13 clay do not count")


func t_cancel() -> void:
	print("-- cancel")
	var s := Loose.Search.new()
	s.start("cancel me")
	OS.delay_msec(30)
	s.cancel()
	check(not s.done and s.result.is_empty(), "a search that is cancelled gives nothing and leaves no task behind")
	s.start("fern 412")
	var polls := 0
	while not s.poll():
		polls += 1
		OS.delay_msec(2)
	check(s.done and s.result.seed == "fern 412", "poll() ends with a result after %d polls" % polls)
	check(JSON.stringify(s.result) == JSON.stringify(Loose.solve_now("fern 412")), "stepwise and blocking give the same row")


func t_game() -> void:
	print("-- game")
	var g := Game.new()
	var row := Loose.solve_now("fern 412")
	g.done = 5
	g.ended = true
	g.set_loose(row)
	check(Campaign.at(5) == row and Campaign.wearable(5) == 63 and g.clay(5) == 13, "Campaign.at(5) is the loose row, 63 parts wearable, 13 clay")
	check(Campaign.at(0).seed == "53" and Campaign.at(4).seed == "72", "Campaign.at(i) is ISLANDS[i] for the campaign")
	check(g.build_for(5).mask == int(row.starter), "build_for(5) is the starter at first")
	g.island = 5
	g.remember(Build.of(3), Looks.roll("moss"), {}, [], 9)
	check(g.last.has(5) and g.build_for(5).mask == 3, "remember and build_for work for island 5")
	check(g.win() == 0 and g.done == 5 and g.island == 5, "a win on a loose island does not count")
	g.set_loose(row)
	check(g.last.has(5), "the same word keeps its last build")
	g.set_loose(Loose.solve_now("moss"))
	check(not g.last.has(5), "another word clears it")
	var e := {"seed": "moss", "row": Campaign.loose, "name": "A", "species_seed": "x", "key": Build.of(3, Vector3i(1, 0, 0)).key(), "balls": [], "clay": 6}
	check(g.add_pebble(e) == 0 and g.pebbles.size() == 1, "a first pebble")
	var e2 := e.duplicate()
	e2.clay = 7
	check(g.add_pebble(e2) == -1 and g.pebbles[0].clay == 6, "the same word with more clay does not replace it")
	e2.clay = 5
	check(g.add_pebble(e2) == 0 and g.pebbles[0].clay == 5 and g.pebbles.size() == 1, "the same word with less clay replaces it in its place")
	for k in 14:
		var ek := e.duplicate()
		ek.seed = "w%d" % k
		g.add_pebble(ek)
	check(g.pebbles.size() == Game.PEBBLES and g.pebbles[0].seed == "w2" and g.pebbles[-1].seed == "w13", "at most 12 pebbles, the oldest dropped (%s ... %s)" % [g.pebbles[0].seed, g.pebbles[-1].seed])
	Campaign.loose = {}
	check(Campaign.at(5).seed == "72", "with no loose row, island 5 reads as the last campaign island and nothing breaks")


func good_game() -> Game:
	var g := Game.new()
	g.done = 5
	g.ended = true
	g.island = 5
	g.species_seed = "moss"
	var row := Loose.solve_now("fern 412")
	g.set_loose(row)
	var b := Build.of(row.natives[0], Vector3i(1, 0, -1))
	var balls: Array = []
	for i in 16:
		balls.append(i * 0.1)
	g.remember(b, Looks.roll("moss"), {}, balls, 9)
	g.add_pebble({"seed": "fern 412", "row": row, "name": "Borro", "species_seed": "moss", "key": b.key(), "balls": balls, "places": {"eyes": [0.5, 0.25]}, "clay": b.clay()})
	return g


func balls_of() -> Array:
	var out: Array = []
	out.resize(16)
	out.fill(0.5)
	return out


func t_save() -> void:
	print("-- save")
	var g := good_game()
	var s := Save.new(PATH)
	check(s.write(g), "write")
	var h := s.load_game()
	check(h != null and h.ended and h.done == 5, "load")
	check(JSON.stringify(h.loose_row) == JSON.stringify(g.loose_row), "the loose row comes back the same, dials and all")
	check(h.pebbles.size() == 1 and h.pebbles[0].seed == "fern 412" and h.pebbles[0].name == "Borro" and h.pebbles[0].key == g.pebbles[0].key, "the pebble comes back")
	check(JSON.stringify(h.pebbles[0].row) == JSON.stringify(g.loose_row) and h.pebbles[0].clay == g.pebbles[0].clay and h.pebbles[0].balls.size() == 16, "its row, clay and balls too")
	check(h.last.has(5) and h.last[5].key == g.last[5].key and h.made.size() == 1 and h.made[0].island == 5 and h.island == 5, "last and made keep island 5")
	check(h.pebbles[0].places == {"eyes": [0.5, 0.25]}, "and where its parts sit")
	# a long evening of loose islands must not empty the table
	var many := Game.new()
	for k in 5 + 2 * Game.MADE_CAP:
		many.island = mini(k, 5)
		many.remember(Build.of(1), Looks.roll("m%d" % k), {}, balls_of(), 9)
	var kept := {}
	for e in many.made:
		kept[e.island] = true
	check(many.made.size() == Game.MADE_CAP and kept.size() == 6 and many.made[-1].seed == "m%d" % (4 + 2 * Game.MADE_CAP), "the winners of the five islands outlast many loose ones")
	var old := Game.new()
	old.done = 2
	check(s.write(old), "write a game from before loose islands")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	d.erase("loose")
	d.erase("pebbles")
	put(JSON.stringify(d))
	var o := s.load_game()
	check(o != null and o.done == 2 and o.pebbles.is_empty() and o.loose_row.is_empty(), "a save without the new fields loads as before")


func t_broken() -> void:
	print("-- broken saves")
	var s := Save.new(PATH)
	var cases := {
		"row not a dictionary": '{"v":1,"done":5,"ended":true,"loose":"hello","pebbles":[1,"x",null,[],{"seed":7}]}',
		"attempt 1e9": '{"v":1,"done":5,"ended":true,"island":5,"loose":{"seed":"fern","attempt":1e9,"starter":99999,"natives":[-5,"x"]},"last":{"5":{"key":"63 ---+++ 9,9,9","balls":[1]}}}',
		"pebbles of rubbish": '{"v":1,"done":5,"ended":true,"loose":{"seed":"fern"},"pebbles":[{"seed":"a","key":"63 +++++- 2,2,2"},{"seed":"b","key":"nonsense"},{"seed":"","key":"3 000000 0,0,0"},{"seed":"c","key":"3 000000 0,0,0","row":5,"name":[1],"balls":{"a":1},"clay":"many"},{"seed":["x"]}]}',
		"seed is a number": '{"v":1,"loose":{"seed":42,"attempt":2},"island":5,"last":{"5":{"key":"3 000000 0,0,0"}}}',
		"emoji seed": '{"v":1,"loose":{"seed":"😀😀","attempt":0},"island":5}',
	}
	for name: String in cases:
		put(cases[name])
		var g := s.load_game()
		check(g != null and g.pebbles.size() <= Game.PEBBLES and g.island <= 5, "%s: loads without errors" % name)
		if g != null:
			for p in g.pebbles:
				check(Build.from_key(p.key).clay() <= Loose.CLAY and Loose.clean(p.seed) == p.seed and p.seed != "", "%s: a pebble that is kept is a legal one (%s)" % [name, p.seed])
			if g.loose_row.is_empty():
				check(not g.last.has(5) and g.island <= 4, "%s: with no usable row there is no island 5" % name)
			else:
				check(g.loose_row.attempt <= Loose.MAX_TRIES and Build.of(g.loose_row.starter).clay() <= Loose.CLAY, "%s: the attempt and the starter are clamped (%d, %d)" % [name, g.loose_row.attempt, g.loose_row.starter])
	# 500 pebbles
	var many: Array = []
	for k in 500:
		many.append({"seed": "w%d" % k, "key": "3 000000 0,0,0", "attempt": k % 5, "starter": 3, "natives": [1, 2], "clay": 5, "name": "N", "species_seed": "s"})
	var t0 := Time.get_ticks_msec()
	put(JSON.stringify({"v": 1, "done": 5, "ended": true, "pebbles": many}))
	var g := s.load_game()
	check(g != null and g.pebbles.size() == Game.PEBBLES, "500 pebbles load as the last 12 (%d ms)" % (Time.get_ticks_msec() - t0))
	# a clean_build with island 5
	var b := Save._clean_build("63 +++--- 2,2,2", 5, 3)
	check(b.mask == 3, "a build over the clay on island 5 falls back to the starter")
