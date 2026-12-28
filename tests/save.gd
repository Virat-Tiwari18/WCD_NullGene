extends SceneTree
## Save: round trip, missing file, broken JSON, wrong types, done 99, parts not owned, a build over the clay limit.
## Uses its own file, never the player's save.

const PATH := "user://test_save.json"
var bad := 0


func check(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok:
		bad += 1


func put(text: String) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func clear() -> void:
	for p in [PATH, "user://test_save.tmp", "user://test_save.broken"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _init() -> void:
	clear()
	var s := Save.new(PATH)
	check(s.load_game() == null, "missing file: nothing loaded, no error")

	# round trip
	var g := Game.new()
	g.island = 0
	var looks := Looks.roll("moss")
	var balls: Array = []
	for i in 16:
		balls.append(i * 0.25)
	g.remember(Build.of(3), looks, {"eyes": [0.1, 0.2, 0.3]}, balls, 9)
	check(g.win() == Species.SHELL, "win on island 1 brings the shell")
	g.species_seed = "moss"
	g.remember(Build.of(7, Vector3i(0, 0, 0)), looks, {}, balls, 3)
	g.final = {"seed": "moss", "name": looks.name}
	check(s.write(g), "write works")
	check(FileAccess.file_exists(PATH) and not FileAccess.file_exists("user://test_save.tmp"), "the temporary file is gone after the rename")
	var h := s.load_game()
	check(h != null and h.done == 1 and h.island == 1 and h.species_seed == "moss" and not h.ended, "round trip: done %d, island %d, seed %s" % [h.done, h.island, h.species_seed])
	check(h.made.size() == 2 and h.made[0].home == 9 and h.made[1].key == Build.of(7, Vector3i(0, 0, 0)).key(), "round trip: species list")
	check(h.last.has(0) and h.last.has(1) and h.last[0].balls.size() == 16 and is_equal_approx(h.last[0].balls[3], 0.75), "round trip: last builds and balls")
	check(h.last[0].places.has("eyes"), "round trip: places")
	check(h.final.get("seed", "") == "moss" and h.final.get("name", "") == looks.name, "round trip: the species that went into the round gap")
	check(h.owned() == g.owned() and h.clay(1) == 8, "round trip: owned mask and clay")
	var s2 := Save.new(PATH)
	s2.write(h)
	var h2 := s2.load_game()
	check(JSON.stringify(Save.to_dict(h2)) == JSON.stringify(Save.to_dict(h)), "a second round trip changes nothing")

	# bumps and parts shaped by hand go through the file and come back the same
	var shaped := Looks.roll("moss")
	shaped.bumps.append(Looks.clean_bump(Vector3(0.6, 0.5, -0.4), 0.30, 0.20, Vector2(0.1, -0.2)))
	shaped.bumps.append(Looks.clean_bump(Vector3(0.0, 1.0, 0.3), 0.45, 0.12, Vector2.ZERO))
	shaped.part_long[1] = 1.4
	shaped.part_wide[3] = 0.7
	var gs := Game.new()
	gs.island = 0
	gs.remember(Build.of(3), shaped, shaped.places(), [], 5)
	check(s.write(gs), "a species with bumps and hand-shaped parts is written")
	var hs := s.load_game()
	var back := Looks.roll("moss")
	back.apply_places(hs.last[0].places)
	check(back.bumps.size() == 2 and (back.bumps[0].n as Vector3).is_equal_approx(shaped.bumps[0].n) and is_equal_approx(float(back.bumps[0].out), 0.30) and is_equal_approx(float(back.bumps[1].r), 0.12) and (back.bumps[0].lean as Vector2).is_equal_approx(Vector2(0.1, -0.2)), "round trip: the bumps")
	check(is_equal_approx(back.part_long[1], 1.4) and is_equal_approx(back.part_wide[3], 0.7) and is_equal_approx(back.part_long[0], 1.0), "round trip: the parts shaped by hand")
	check(hs.made[0].places.bumps.size() == 2 and hs.made[0].places.long.size() == 6, "and in the species list")
	var s3 := Save.new(PATH)
	s3.write(hs)
	check(JSON.stringify(Save.to_dict(s3.load_game())) == JSON.stringify(Save.to_dict(hs)), "a second round trip changes nothing, bumps and all")
	# an old file has none of the keys: it loads as before
	put(JSON.stringify({"done": 0, "last": {"0": {"key": "3 000000 0,0,0", "places": {"eyes": [0.5, 0.5, -0.7]}}}}))
	var old := s.load_game()
	var bare := Looks.roll("moss")
	bare.apply_places(old.last[0].places)
	check(bare.bumps.is_empty() and bare.part_long == PackedFloat32Array([1, 1, 1, 1, 1, 1]) and bare.part_wide == PackedFloat32Array([1, 1, 1, 1, 1, 1]), "an old file without them: no bumps, parts as rolled")
	# rubbish
	var seven: Array = []
	for k in 7:
		seven.append([0.5, 0.5, 0.1, 0.2, 0.15, 0.0, 0.0])
	put(JSON.stringify({"done": 0, "last": {
		"0": {"key": "3 000000 0,0,0", "places": {"bumps": [[0, 1, 0, 9, 9, 9, 9], ["a"], [1, 2, 3], "x", [0, 0, 0, 1, 1, 0, 0], [1, 0, 0, 0.2, 0.15, 0, 0]], "long": [0, 1, 2, 3, 4, 99], "wide": "no"}},
		"1": {"key": "3 000000 0,0,0", "places": {"bumps": seven, "long": [1, 1, 1], "wide": [1, 1, 1, 1, 1, "a"]}},
		"2": {"key": "3 000000 0,0,0", "places": {"bumps": "many", "long": {"a": 1}, "wide": 7}}}}))
	var rub := s.load_game()
	var p0: Dictionary = rub.last[0].places
	var l0 := Looks.new()
	l0.apply_places(p0)
	check(l0.bumps.size() == 2 and float(l0.bumps[0].out) == Looks.BUMP_OUT_MAX and float(l0.bumps[0].r) == Looks.BUMP_R_MAX and (l0.bumps[0].lean as Vector2).length() <= Looks.LEAN_MAX + 1e-6, "rubbish: the good bumps stay, numbers are put in range (%d bumps)" % l0.bumps.size())
	check(l0.part_long == PackedFloat32Array([0.6, 1.0, 1.6, 1.6, 1.6, 1.6]) and l0.part_wide == PackedFloat32Array([1, 1, 1, 1, 1, 1]), "rubbish: part lengths are clamped, a wide that is no list is dropped")
	check((rub.last[1].places.bumps as Array).is_empty() and rub.last[1].places.long == [1.0, 1.0, 1.0, 1.0, 1.0, 1.0] and rub.last[1].places.wide == [1.0, 1.0, 1.0, 1.0, 1.0, 1.0], "rubbish: seven bumps, three lengths, a letter: all dropped")
	check((rub.last[2].places.bumps as Array).is_empty() and rub.last[2].places.long.size() == 6 and rub.last[2].places.wide.size() == 6, "rubbish: wrong types are dropped")

	# generations: the count, the choice, the line of parents and the tone go through the file; an old file is generation 1
	var tl := Looks.roll("moss")
	tl.set_tone(Vector3(0.1, -0.1, 0.05))
	var gg := Game.new()
	gg.island = 0
	gg.generation = 4
	gg.hand_on({"balls": balls, "places": tl.places(), "key": Build.of(3).key()})
	gg.hand_on({"balls": [], "places": {}, "key": Build.of(3).key()})
	gg.remember(Build.of(3), tl, tl.places(), balls, 8)
	check(s.write(gg), "a species with a tone, a generation and a line is written")
	var hg := s.load_game()
	var tback := Looks.roll("moss")
	tback.apply_places(hg.last[0].places)
	check(hg.generation == 6 and hg.line.size() == 2 and int(hg.line[0].generation) == 4 and int(hg.line[1].generation) == 5, "round trip: generation and the line (%d, %d ancestors)" % [hg.generation, hg.line.size()])
	check(tback.tone.is_equal_approx(Vector3(0.1, -0.1, 0.05)) and tback.base.is_equal_approx(tl.base) and tback.base != tback.root_base, "round trip: the tone and the colours it gives")
	check(int(hg.made[0].generation) == 6 and (hg.line[0].balls as Array).size() == 16 and hg.line[0].places.has("tone"), "round trip: the generation in the species list, the body and tone of an ancestor")
	var sg := Save.new(PATH)
	sg.write(hg)
	check(JSON.stringify(Save.to_dict(sg.load_game())) == JSON.stringify(Save.to_dict(hg)), "a second round trip changes nothing, generations and all")
	put(JSON.stringify({"done": 0, "last": {"0": {"key": "3 000000 0,0,0"}}}))
	var og := s.load_game()
	check(og.generation == 1 and og.line.is_empty(), "an old file: generation 1, no line")
	var long_line: Array = []
	for k in 30:
		long_line.append({"balls": [], "places": {"tone": [0.0, 0.0, 0.0]}, "key": "3 000000 0,0,0", "generation": k + 1})
	put(JSON.stringify({"generation": 7, "line": long_line}))
	var lg := s.load_game()
	check(lg.line.size() == Game.LINE_MAX and int(lg.line[0].generation) == 19 and int(lg.line[-1].generation) == 30, "a line longer than %d keeps the newest %d" % [Game.LINE_MAX, Game.LINE_MAX])
	put(JSON.stringify({"generation": "many", "line": "no", "last": {"0": {"key": "3 000000 0,0,0", "places": {"tone": [9, -9, 9]}}}, "made": [{"seed": "a", "key": "3 000000 0,0,0", "generation": -4}]}))
	var rg := s.load_game()
	var rl := Looks.roll("moss")
	rl.apply_places(rg.last[0].places)
	check(rg.generation == 1 and rg.line.is_empty() and int(rg.made[0].generation) == 1, "rubbish: a word for the generation, a line that is no list: all ignored")
	check(absf(rl.tone.x) <= Looks.TONE_MAX.x and absf(rl.tone.y) <= Looks.TONE_MAX.y and absf(rl.tone.z) <= Looks.TONE_MAX.z and rl.tone != Vector3.ZERO, "rubbish: a tone far out of range is put back inside it (%s)" % str(rl.tone))
	put(JSON.stringify({"generation": 3, "line": [1, "x", {"key": 7}, {"key": "3 000000 0,0,0", "balls": ["a"], "places": {"tone": "no", "bumps": 5}, "generation": 2.9}, null], "last": {"0": {"key": "3 000000 0,0,0", "places": {"tone": ["a", 1, 2]}}}}))
	var jg := s.load_game()
	var jl := Looks.roll("moss")
	jl.apply_places(jg.last[0].places)
	check(jg.generation == 3 and jg.line.size() == 1 and int(jg.line[0].generation) == 2 and (jg.line[0].balls as Array).is_empty() and (jg.line[0].places.tone as Array) == [0.0, 0.0, 0.0] and jl.tone == Vector3.ZERO, "rubbish: junk ancestors are dropped, a broken one is repaired, a tone that is no numbers is ignored")

	# broken JSON
	put("{this is not json")
	check(s.load_game() == null and not FileAccess.file_exists(PATH) and FileAccess.file_exists("user://test_save.broken"), "broken JSON: moved to .broken, nothing loaded")
	clear()
	put("[1, 2, 3]")
	check(s.load_game() == null and FileAccess.file_exists("user://test_save.broken"), "JSON that is not an object: moved aside")
	clear()

	# wrong types
	put(JSON.stringify({"v": 1, "done": "two", "ended": "yes", "island": [1], "species_seed": 5, "last": [1], "made": {"a": 1}}))
	var w := s.load_game()
	check(w != null and w.done == 0 and not w.ended and w.island == 0 and w.species_seed == "" and w.last.is_empty() and w.made.is_empty(), "wrong types: a sane new state")
	put(JSON.stringify({"done": 2, "last": {"0": "x", "9": {"key": "3 000000 0,0,0"}, "1": {"key": 7, "balls": ["a"], "places": 3}}, "made": [1, {"seed": 4}, {"seed": "a", "key": "junk"}]}))
	w = s.load_game()
	check(w != null and w.done == 2 and w.last.has(1) and not w.last.has(0) and not w.last.has(9), "wrong types inside last and made")
	check(w.last[1].balls.is_empty() and w.last[1].places.is_empty(), "wrong balls and places are dropped")
	check(w.made.size() == 1 and Build.from_key(w.made[0].key).mask == 0, "a junk key becomes the bare ball")

	# done out of range
	put(JSON.stringify({"done": 99, "ended": true, "island": 40}))
	w = s.load_game()
	check(w.done == 5 and w.island == 4 and w.ended, "done 99 is clamped to 5, island to 4")
	put(JSON.stringify({"done": -3, "ended": true, "island": -2}))
	w = s.load_game()
	check(w.done == 0 and w.island == 0 and not w.ended, "done -3 is clamped to 0, and cannot have ended")
	put(JSON.stringify({"done": 99.7}))
	check(s.load_game().done == 5, "a float done is cast")

	# parts not owned
	var all := Build.of(Species.ALL).key()
	put(JSON.stringify({"done": 0, "last": {"0": {"key": all}}}))
	w = s.load_game()
	var b0 := Build.from_key(w.last[0].key)
	check(b0.mask == (Species.EYES | Species.LEGS), "parts not owned are taken off island 1's build (mask %d)" % b0.mask)

	# a build over the clay limit
	var big := Build.of(3, Vector3i(2, 2, 2), PackedInt32Array([1, 1, 0, 0, 0, 0]))
	check(big.clay() > 5, "the test build really is over island 1's 5 clay (%d)" % big.clay())
	put(JSON.stringify({"done": 0, "last": {"0": {"key": big.key()}}}))
	w = s.load_game()
	check(Build.from_key(w.last[0].key).key() == Build.of(3).key(), "a build over the clay limit falls back to the starter")
	check(w.build_for(0).clay() <= 5 and w.build_for(3).mask == 47, "build_for gives a legal build, the starter when there is none")

	# the list stays short, and carriers stay
	var many := Game.new()
	for k in 40:
		many.island = 0
		var lk := Looks.roll("s" + str(k))
		many.remember(Build.of(3), lk, {}, [], 7 if k == 0 else 0)
	check(many.made.size() == Game.MADE_CAP, "the species list is cut to %d" % Game.MADE_CAP)
	var kept := false
	for e in many.made:
		kept = kept or int(e.home) >= 7
	check(kept, "the one that carried a piece is never thrown out")
	var same := Game.new()
	same.remember(Build.of(3), looks, {}, [], 2)
	same.remember(Build.of(3), looks, {}, [], 5)
	same.remember(Build.of(3), looks, {}, [], 1)
	check(same.made.size() == 1 and same.made[0].home == 5, "the same species twice keeps the better home")

	clear()
	print("SAVE ", "ok" if bad == 0 else "BAD %d" % bad)
	quit(bad)
