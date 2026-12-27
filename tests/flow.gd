extends SceneTree
## Headless: drives the real scenes/main.tscn. The starter on island 1 loses, legs off wins with seven or more,
## the result lines match the record, clay refusal works.
##   godot --headless --path . -s tests/flow.gd      prints FLOW ok
var bad := 0
var main: Main


func check(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok:
		bad += 1


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.autostart = false
	main.species_seed_override = "flowtest"
	root.add_child(main)
	await process_frame
	main.manual_time = true
	main.start_island(0)
	check(main.state == Main.S.CREATE, "island 1 opens in the creator")
	check(main.creator.simple, "first start: only Release is offered")
	check(main.hud.show_release and not main.hud.show_beads and not main.hud.show_attr, "first start shows Release and nothing else")
	check(main.build.mask == Campaign.ISLANDS[0].starter, "the starter wears eyes and legs")
	check(main.creator.clay_left() == 0, "the starter uses all the clay (%d of %d)" % [main.creator.clay_used(), main.creator.cap])

	# ---- the starter loses
	main.do_release()
	check(main.state == Main.S.RUN, "Release starts the run")
	check(main.run_until(Main.S.RESULT), "the run plays to its end")
	var rec := main.rec
	check(rec.home < Campaign.HEAVY and not main.won, "the starter loses (%d got home)" % rec.home)
	check(rec.mask == 3, "the starter was released as built")
	var c := rec.main_cause()
	check(c == RunRecord.Cause.EDGE or c == RunRecord.Cause.KNOCKS, "the wind killed most (cause %d)" % c)
	var why := main.ensure_why()
	check(why != null and ResultText.gene_index(int(why.culprit.get(c, 0))) == 1, "the legs are blamed")
	var l1 := main.lines[0].to_lower()
	check(l1.contains(ResultText.word(rec.deaths[c])), "line 1 names how many (%s)" % main.lines[0])
	check(l1.contains("legs"), "line 1 names the legs")
	check(main.lines.size() == 2 and main.lines[1] != "", "there is a second line: %s" % main.lines[1])
	if why.saved_by != 0:
		check(main.lines[1].begins_with("Without ") and main.lines[1].to_lower().contains(ResultText.word(rec.home - why.saved_home)), "line 2 says what its absence would have saved")
	check(main.hud.button == "Reshape", "a loss offers Reshape")
	check(main.hud.lines.size() == 2, "the lines are shown on the interface")
	var fell := 0
	for i in 14:
		if rec.fate[i] != 0:
			fell += 1
	check(fell == 14 - rec.home, "%d fell, %d got home" % [fell, rec.home])
	check(main.run._fallen.size() == fell, "one outline stays for each that fell (%d)" % main.run._fallen.size())

	# ---- reshape: legs off
	main.do_reshape()
	check(main.state == Main.S.CREATE and not main.creator.simple, "Reshape opens the full creator")
	check(main.creator.focus_gene == 1, "the creature looks at the part that did it")
	check(main.hud.show_beads and main.hud.show_attr, "beads and attributes are shown now")
	check(main.hud.ghosts.is_empty(), "no ghosts while everything is on")
	check(main.toggle_part(1), "legs come off")
	main.settle(1.5)
	check(main.creator.build.mask == 1 and main.creator.clay_left() == 3, "legs off gives back 3 clay (%d left)" % main.creator.clay_left())
	check(main.creator.view.shown == 1, "the legs are gone from the body")
	main.creator.step(0.1)
	check(main.hud.ghosts.size() == 1 and int(main.hud.ghosts[0].gene) == 1, "a ghost stays where the legs were")
	check(not (main.hud.ghosts[0].hulls as Array).is_empty() and (main.hud.ghosts[0].hulls[0] as PackedVector2Array).size() > 3, "the ghost has an outline")

	# ---- clay refusal: mould one step, then the legs no longer fit
	var f0 := main.creator.build.form
	for k in 60:
		for b in 4:
			main.creator.fatten(b, 3.0)
		if main.creator.build.form != Vector3i.ZERO:
			break
	main.settle(0.5)
	check(main.creator.build.form != Vector3i.ZERO and f0 == Vector3i.ZERO, "moulding changes the form (%s)" % str(main.creator.build.form))
	check(main.creator.build.clay() <= main.creator.cap, "moulding never goes over the clay (%d of %d)" % [main.creator.build.clay(), main.creator.cap])
	var left := main.creator.clay_left()
	var form_was := main.creator.build.form
	if left < 3:
		check(not main.toggle_part(1), "legs are refused: not enough clay (%d left)" % left)
		main.creator.step(0.05)
		check(main.hud.hint == Creator.NO_CLAY, "the hint says: %s" % main.hud.hint)
	# push way past the clay: it must hold
	for k in 80:
		main.creator.mould(1, Vector3(0.4, 0.3, 0.0))
		main.creator.mould(2, Vector3(0.4, 0.0, 0.2))
		main.creator.fatten(3, 4.0)
	main.settle(0.5)
	check(main.creator.build.clay() <= main.creator.cap, "pushing on never goes over the clay (%d of %d)" % [main.creator.build.clay(), main.creator.cap])
	# back to the lump
	main.creator._want = BodyField.REST.duplicate()
	main.creator._form_ok = BodyField.REST.duplicate()
	main.creator.build.form = Vector3i.ZERO
	main.creator.view.build.form = Vector3i.ZERO
	main.creator._moulding = true
	main.settle(1.5)

	# ---- the winner
	main.do_release()
	check(main.state == Main.S.RUN, "second release")
	check(main.run_until(Main.S.RESULT), "second run plays to its end")
	var rec2 := main.rec
	check(rec2.mask == 1 and rec2.home >= Campaign.HEAVY and main.won, "eyes without legs win (%d got home)" % rec2.home)
	check(main.hud.button == "Take it home", "a win offers Take it home")
	check(main.lines[1] != "" and (main.lines[1].contains("arrived") or main.lines[1].begins_with("Without")), "line 2 after a win: %s" % main.lines[1])
	if rec2.deaths[1] + rec2.deaths[2] + rec2.deaths[3] + rec2.deaths[4] + rec2.deaths[5] == 0:
		check(main.lines[0] == "All fourteen made it.", "nobody died: %s" % main.lines[0])
	else:
		print("      ", main.lines)
	check(main.game.made.size() == 2 and int(main.game.made[-1].home) == rec2.home, "both releases are remembered")
	var again := main.rec.digest()
	check(main.game.done == 1 and main.gift == Species.SHELL, "the win counted one piece and brought a shell")
	main.start_island(0)
	check(main.state == Main.S.CREATE and main.creator.build.mask == 1, "island 1 again opens the creator with the winning build")
	check(main.creator.view.build.size == main.creator.build.size, "the view and the build agree")

	# ---- the whole thing again from the file: same result
	var again_rec := Sim.run(main.isl, main.creator.build.species(main.tuning), main.tuning, true)
	check(again_rec.digest() == again, "the same build gives the same run")

	# ---- put the legs back, then every gene off and on
	main.settle(0.5)
	check(main.toggle_part(1), "legs go back on")
	main.settle(1.0)
	check(main.creator.build.mask == 3 and main.creator.view.shown == 3, "the legs are on again")
	check(main.hud.ghosts.is_empty(), "the ghost is gone when the part is back")
	for g in [0, 1]:
		main.toggle_part(g)
		main.settle(1.2)
		main.toggle_part(g)
		main.settle(1.2)
	check(main.creator.build.mask == 3 and main.creator.view.shown == 3, "pulled off and pressed on twice, still whole")

	# ---- other islands open with their own clay and parts
	for i in 5:
		main.start_island(i)
		var cc := Campaign.ISLANDS[i]
		check(main.island_index == i and main.creator.cap == int(cc.clay) and main.creator.owned == int(cc.owned) and main.creator.taken == int(cc.taken), "island %d opens with clay %d, owned %d, taken %d" % [i + 1, cc.clay, cc.owned, cc.taken])
	main.start_island(0)

	main.queue_free()
	await process_frame
	print("%d ms" % (Time.get_ticks_msec() - t0))
	print("FLOW ", "ok" if bad == 0 else "FAILED %d" % bad)
	quit(bad)
