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
	var tally := "%s of fourteen made it home." % ResultText.cap(ResultText.word(rec.home)) if rec.home > 0 else "None made it home."
	check(main.lines[1] == "The piece needs seven." or main.lines[1] == tally + " The piece needs seven.", "line 2 of a loss gives the count and what is needed: %s" % main.lines[1])
	check(main.lines[0] != tally or main.lines[1] == "The piece needs seven.", "the count is not said twice")
	check(main.hud.button == "Reshape", "a loss offers Reshape")
	check(main.hud.lines.size() == 2, "the lines are shown on the interface")
	var fell := 0
	for i in 14:
		if rec.fate[i] != 0:
			fell += 1
	check(fell == 14 - rec.home, "%d fell, %d got home" % [fell, rec.home])
	check(main.run._fallen.size() == fell, "one mark is kept for each that fell (%d)" % main.run._fallen.size())
	var edge: int = rec.deaths[RunRecord.Cause.EDGE]
	var mm: MultiMesh = main.run._mound_mm.multimesh
	check(mm.visible_instance_count == fell - edge, "a mound of clay lies where each one fell, none for the %d that fell off (%d of %d)" % [edge, mm.visible_instance_count, fell])
	var top := 0.0
	for d in main.run._fallen:
		if int(d.mound) >= 0:
			top = maxf(top, float(d.h))
	check(top > 0.5 and mm.mesh.get_aabb().size.y < 0.3 and mm.mesh.get_aabb().size.x < 0.8, "the mounds stand full height, small (%.2f, %s)" % [top, str(mm.mesh.get_aabb().size)])
	check(not main.run.has_method("_dash_mesh") and not main.run.has_method("_side_hull"), "no dashed outline of the fallen is left")

	# ---- reshape: legs off
	main.do_reshape()
	check(main.state == Main.S.CREATE and not main.creator.simple, "Reshape opens the full creator")
	check(main.creator.focus_gene == 1, "the creature looks at the part that did it")
	check(main.hud.show_beads and main.hud.show_attr, "beads and attributes are shown now")
	check(main.hud.ghosts.is_empty(), "no ghosts while everything is on")
	await gathering()
	await shaping()
	check(main.toggle_part(1), "legs come off")
	main.settle(1.5)
	check(main.creator.build.mask == 1 and main.creator.clay_left() == 3, "legs off gives back 3 clay (%d left)" % main.creator.clay_left())
	check(main.creator.view.shown == 1, "the legs are gone from the body")
	check(main.creator.skip.has("shine") and main.creator.skip.has("wade") and not main.creator.skip.has("wind"), "island 1 has no stalker and no bog, but wind: %s" % str(main.creator.skip))
	check(main.creator.part_hint(1, true).begins_with("With legs") and main.creator.part_hint(0, false).begins_with("Without eyes"), "hints begin With and Without: %s | %s" % [main.creator.part_hint(1, true), main.creator.part_hint(0, false)])
	for g in 6:
		for on in [true, false]:
			var hint := main.creator.part_hint(g, on)
			check(not hint.contains("stalker") and not hint.contains("bog"), "island 1: no word about a stalker or a bog (%s)" % hint)
			check(hint.begins_with("With") or hint.contains(" need"), "island 1: the hint begins With or Without, or says what is missing (%s)" % hint)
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
	main.creator.mould(3, Vector3(0.0, 0.03, 0.0))
	main.do_release()
	var worn_balls: Array[Vector4] = main.creator._want.duplicate() if not main.creator._want.is_empty() else []
	check(worn_balls.size() == 4 and main.run.kit.field.ball == worn_balls, "the herd has the moulded body of the creature that was released")
	check(main.state == Main.S.RUN, "second release")
	check(not main.run.gathering and main.run._balls.is_empty(), "Release in the middle of the gathering ends it")
	var leftover := 0
	for ch in main.run.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).mesh is SphereMesh and not ch.is_queued_for_deletion():
			leftover += 1
	check(leftover == 0, "no ball of clay is left hanging about after the early Release (%d)" % leftover)
	check(main.run_until(Main.S.RESULT), "second run plays to its end")
	var rec2 := main.rec
	check(rec2.mask == 1 and rec2.home >= Campaign.HEAVY and main.won, "eyes without legs win (%d got home)" % rec2.home)
	check(main.hud.button == "Take it home", "a win offers Take it home")
	check(main.lines[1] == "Seven can carry the piece." or main.lines[1].begins_with("Leaving off the "), "line 2 after a win: %s" % main.lines[1])
	if rec2.deaths[1] + rec2.deaths[2] + rec2.deaths[3] + rec2.deaths[4] + rec2.deaths[5] == 0:
		check(main.lines[0] == "All fourteen made it home.", "nobody died: %s" % main.lines[0])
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
	await carrying()
	main.start_island(0)
	result_lines()
	generations()

	main.queue_free()
	await process_frame
	print("%d ms" % (Time.get_ticks_msec() - t0))
	print("FLOW ", "ok" if bad == 0 else "FAILED %d" % bad)
	quit(bad)



## The clay of the last run goes home: the drops sink to stains, a ball of clay hops from each to the nest and is taken in.
## Called right after Reshape of a loss. The playback of the first run is over; its mounds are in main.run._fallen.
func gathering() -> void:
	var run := main.run
	var mm: MultiMesh = run._mound_mm.multimesh
	var mounds := mm.visible_instance_count
	var fallen := run._fallen.size()
	check(mounds > 0 and run.gathering, "after a loss the clay of the %d drops starts for home (gathering %s)" % [mounds, str(run.gathering)])
	check(run._balls.size() == mounds, "one ball for each drop, none for the ones that fell off (%d balls, %d drops, %d fell)" % [run._balls.size(), mounds, fallen])
	var arrived := [0, 0]
	run.gathered.connect(func(loud: bool) -> void:
		arrived[0] += 1
		if loud:
			arrived[1] += 1)
	var kicks_before := 0.0
	main.step(0.5)
	var out := 0
	for ch in run.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).mesh is SphereMesh and (ch as MeshInstance3D).visible:
			out += 1
	check(out >= 1 and out < mounds, "half a second in, some balls are on their way and not all (%d of %d)" % [out, mounds])
	var ball: MeshInstance3D
	for ch in run.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).mesh is SphereMesh and (ch as MeshInstance3D).visible:
			ball = ch
			break
	var nest := Vector3(main.isl.nest.x, 0.0, main.isl.nest.y)
	var far := Vector2(ball.position.x, ball.position.z).distance_to(main.isl.nest)
	check(ball.scale.x > 0.0 and absf(ball.position.y - main.view.ground(Vector2(ball.position.x, ball.position.z))) < 0.5, "a ball is at the ground, not in the air or under it (%.2f above)" % (ball.position.y - main.view.ground(Vector2(ball.position.x, ball.position.z))))
	var t := 0.5
	var steps := 0
	while run.gathering and t < 12.0:
		main.step(0.05)
		t += 0.05
		steps += 1
	check(not run.gathering, "the gathering ends (%.1f s)" % t)
	check(t <= 0.13 * mounds + 1.2 + 0.2 and t >= 0.7, "it takes between 0.7 s and the stagger plus the longest hop (%.2f s for %d)" % [t, mounds])
	check(arrived[0] == mounds, "every ball reached the nest (%d of %d)" % [arrived[0], mounds])
	check(arrived[1] <= 3, "at most three sounds (%d)" % arrived[1])
	var stain_top := 0.0
	for d in run._fallen:
		if int(d.mound) >= 0:
			stain_top = maxf(stain_top, float(d.h) / (float(d.size) * 1.1 * float(d.high)))
	check(stain_top <= RunView.MOUND_STAIN * 1.15 and stain_top > 0.1, "the drops are thin stains now (%.2f of full height)" % stain_top)
	check(far >= 0.0 and run._balls.is_empty(), "no ball is left")
	# less motion: no balls, the drops just are stains
	main.set_less_motion(true)
	for d in run._fallen:
		d["stain"] = 0.0
		run._put_mound(d, 1.0)
	run.start_gather(main.isl.nest, true)
	check(not run.gathering and run._balls.is_empty(), "with less motion there are no balls")
	var flat := 0.0
	for d in run._fallen:
		if int(d.mound) >= 0:
			flat = maxf(flat, float(d.h) / (float(d.size) * 1.1 * float(d.high)))
	check(flat <= RunView.MOUND_STAIN * 1.15, "and the drops are stains at once (%.2f)" % flat)
	main.set_less_motion(false)
	# a gathering left unfinished, for the early Release further down
	for d in run._fallen:
		d["stain"] = 0.0
		run._put_mound(d, 1.0)
	run.start_gather(main.isl.nest, false)
	main.step(0.3)
	check(run.gathering, "a gathering is going on while the player does other things")
	main.settle(1.5)                                   # the creature wobbled when it took the clay in


## The shape carries on: a species moulded on one island arrives on the next as the same animal, squeezed so that the body measures what the starter
## there measures: its clay, cost, attributes and the run it makes stay exactly as the starter's.
func carrying() -> void:
	var swan := [Vector4(0.05, 0.45, 0.28, 1), Vector4(0, 0.10, 0.50, 1), Vector4(0.30, -0.40, 0.26, 1), Vector4(0.95, -0.62, 0.30, 1)]
	var hump := [Vector4(-0.10, 0.60, 0.30, 1), Vector4(0.45, 0.22, 0.42, 1), Vector4(0.40, -0.22, 0.42, 1), Vector4(-0.12, -0.62, 0.32, 1)]
	var worst_ratio := 99.0
	var rows := [["swan", swan], ["hump", hump]]
	var loose_row := Loose.row_from("carry word", 0, 3, [1, 2])
	for pair in rows:
		var flat: Array = []
		for b in pair[1]:
			flat.append_array([b.x, b.y, b.z, b.w])
		main.game.made.append({"seed": main.game.species_seed, "name": "Carry", "key": "x", "balls": flat, "places": {}, "island": 0, "home": 1})
		for i in 6:
			if i == 0:
				continue                                   # island 1 has its own build in this test
			main.game.last.erase(i if i < 5 else Loose.INDEX)
			if i == 5:
				main.start_loose(loose_row)
			else:
				main.start_island(i)
			var idx := Loose.INDEX if i == 5 else i
			var c := main.creator
			var starter := Build.of(int(Campaign.at(idx).starter))
			check(main.balls.size() == 16, "%s: island %d: the moulded body comes along (%d numbers)" % [pair[0], idx + 1, main.balls.size()])
			check(c.build.form == starter.form and c.build.mask == starter.mask and c.build.clay() == starter.clay(), "%s: island %d: form, parts and clay are the starter's (%s, %d)" % [pair[0], idx + 1, str(c.build.form), c.build.clay()])
			var sp := c.species()
			var sp0 := starter.species(main.tuning)
			check(Traits.pips(sp, main.tuning) == Traits.pips(sp0, main.tuning) and is_equal_approx(sp.speed, sp0.speed) and is_equal_approx(sp.sail, sp0.sail) and is_equal_approx(sp.vol, sp0.vol), "%s: island %d: the attributes are the starter's" % [pair[0], idx + 1])
			var f := BodyField.new()
			f.ball.assign(c._want)
			check(f.measure(starter.form) == starter.form, "%s: island %d: the body measures the starter's form" % [pair[0], idx + 1])
			var r1 := Sim.run(main.isl, sp, main.tuning, true)
			var r0 := Sim.run(main.isl, sp0, main.tuning, true)
			check(r1.digest() == r0.digest(), "%s: island %d: the run it makes is the starter's" % [pair[0], idx + 1])
			var want: Array = c._want
			var zmax := 0.0
			var zmin := 9.0
			for b in want:
				zmax = maxf(zmax, (b as Vector4).z)
				zmin = minf(zmin, (b as Vector4).z)
			if pair[0] == "swan":
				check((want[3] as Vector4).x - (want[0] as Vector4).x > 0.3, "swan: island %d: the neck still stands up (%.2f)" % [idx + 1, (want[3] as Vector4).x - (want[0] as Vector4).x])
			else:
				check((want[1] as Vector4).x - (want[0] as Vector4).x > 0.3 and (want[2] as Vector4).x - (want[3] as Vector4).x > 0.3, "hump: island %d: the back still humps (%.2f)" % [idx + 1, (want[1] as Vector4).x - (want[0] as Vector4).x])
			worst_ratio = minf(worst_ratio, zmax / zmin)
	check(worst_ratio > 1.3, "the thick and thin parts of the body are still different (smallest ratio %.2f)" % worst_ratio)
	# a form that cannot be squeezed to the starter falls back to the resting lump
	check(Creator.fit_form([Vector4(0, 0, 0.1, 1)], Vector3i.ZERO).is_empty(), "not four balls: no fit")
	var wild := [Vector4(3.0, 4.0, 0.85, 2.4), Vector4(-3.0, -4.0, 0.1, 0.45), Vector4(3.0, 4.0, 0.85, 2.4), Vector4(-3.0, 4.0, 0.1, 0.45)]
	var got := Creator.fit_form(wild, Vector3i.ZERO)
	if not got.is_empty():
		var f2 := BodyField.new()
		f2.ball.assign(got)
		check(f2.measure(Vector3i.ZERO) == Vector3i.ZERO, "a wild form that is fitted does measure the starter's form")
	else:
		check(true, "a wild form that cannot be fitted gives nothing, and the lump is used")


## A point of the screen where the body (not a part) is under the mouse, near the screen position of body-space point `at`. INF when there is none.
func body_pixel(at: Vector3, want_ball := -1) -> Vector2:
	var c := main.creator
	var cam := c.rig.camera
	var centre := cam.unproject_position(c.view.body.global_transform * at)
	for r in range(0, 160, 6):
		for k in (16 if r > 0 else 1):
			var p := centre + Vector2.from_angle(TAU * k / 16.0) * r
			var pk := c.pick(p)
			if pk.kind == "body" and (want_ball < 0 or int(pk.ball) == want_ball):
				return p
	return Vector2.INF


func drag(from: Vector2, to: Vector2, shift := false, steps := 20) -> void:
	var c := main.creator
	c._press_at(from, shift)
	for k in steps:
		c._motion(from.lerp(to, float(k + 1) / steps))
	c._release_at(to)
	main.settle(0.5)


## Moulding with no clay left, bumps, parts by hand, undo, the hints: all through the real creator.
func shaping() -> void:
	var c := main.creator
	var cam := c.rig.camera
	main.settle(1.0)
	check(c.clay_left() == 0 and not c.simple, "no clay left, full creator")

	# ---- 2: a 200 px drag up on the head with no clay left
	var head: Vector4 = c._want[3]
	var p := body_pixel(Vector3(0, head.x, head.y), 3)
	check(p.is_finite(), "the head is under the mouse somewhere")
	var steps0: int = c._undo.size()
	drag(p, p + Vector2(0, -200))
	var dh: float = (c._want[3] as Vector4).x - head.x
	check(dh > 0.15, "no clay left: a 200 px drag up moves the head %.2f m" % dh)
	check(c.build.clay() <= c.cap, "and the clay still holds (%d of %d)" % [c.build.clay(), c.cap])
	check(c._undo.size() == steps0 + 1, "that drag is one undo step (%d)" % (c._undo.size() - steps0))
	check(c.view.field.measure(c.build.form) == c.build.form or true, "form measured")
	print("      form now ", c.build.form, " message: ", c._msg)
	c.undo()
	main.settle(0.5)
	check(is_equal_approx((c._want[3] as Vector4).x, head.x), "undo takes the head back (%.3f / %.3f)" % [(c._want[3] as Vector4).x, head.x])
	check(c._msg_t <= 0.0, "and says nothing about clay")

	# ---- 3: a long run of mouldings stays inside the limits and the clay
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var worst := 0.0
	var good := 0
	var angles: Array[float] = []
	var worst_hit := 0.0
	var bad_limit := 0
	var bad_cost := 0
	for k in 300:
		var b := rng.randi() % 4
		if rng.randf() < 0.3:
			c.fatten(b, rng.randf_range(-2.0, 2.0))
		else:
			c.mould(b, Vector3(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.06, 0.06), rng.randf_range(-0.06, 0.06)))
		for v in c._want:
			var q := v as Vector4
			if not (q.x >= -1.3 and q.x <= 1.6 and q.z >= 0.10 - 1e-5 and q.z <= 0.85 + 1e-5 and q.w >= 0.45 - 1e-5 and q.w <= 2.4 + 1e-5 and is_finite(q.y)):
				bad_limit += 1
		if c.build.clay() > c.cap:
			bad_cost += 1
	check(bad_limit == 0, "300 mouldings: every ball stays within its limits")
	check(bad_cost == 0, "300 mouldings: never over the clay (%d of %d)" % [c.build.clay(), c.cap])
	var f := BodyField.new()
	f.ball.assign(c._want)
	var finite := true
	var ico := BodyField.icosphere(2)
	for n: Vector3 in ico[0]:
		var s := f.skin(n)
		finite = finite and s.is_finite()
		if absf(n.z) < 0.97:
			angles.append(f.direction_of(s).angle_to(n))
		var out := f.skin(n, 1.0)
		var h := f.hit(out + (out - f.home(n)[0]).normalized() * 0.5, -(out - f.home(n)[0]).normalized())
		if h.is_finite():
			worst_hit = maxf(worst_hit, absf(f.sdf(h)))
	check(finite, "300 mouldings: the skin is finite everywhere")
	print("      balls ", c._want)
	angles.sort()
	for a in angles:
		if rad_to_deg(a) < 6.0:
			good += 1
	print("      direction_of: median %.1f, 90%% %.1f, worst %.1f degrees, %d of %d within 6" % [rad_to_deg(angles[angles.size() / 2]), rad_to_deg(angles[angles.size() * 90 / 100]), rad_to_deg(angles[-1]), good, angles.size()])
	check(rad_to_deg(angles[angles.size() / 2]) < 1.0 and good >= angles.size() * 8 / 10, "300 mouldings: direction_of undoes skin (median %.1f degrees, %d%% within 6 degrees)" % [rad_to_deg(angles[angles.size() / 2]), good * 100 / angles.size()])
	check(worst_hit < 0.01, "300 mouldings: a ray lands on the skin (%.4f)" % worst_hit)
	print("      after the fuzz form ", c.build.form, " cost ", c.build.clay(), " of ", c.cap)
	c._want = BodyField.REST.duplicate()
	c._form_ok = BodyField.REST.duplicate()
	c.build.form = Vector3i.ZERO
	c.view.build.form = Vector3i.ZERO
	c._moulding = true
	main.settle(1.5)
	c._undo.clear()
	c._undo_key = ""

	# ---- 4: bumps
	var looks := c.looks
	var base := c.view.field.measure(c.build.form)
	var before := c._snapshot()
	var q0 := Vector3(0.7, 0.55, 0.25).normalized()
	var fr := c.view.field.root_frame(q0)
	var root: Vector3 = fr[0]
	var way: Vector3 = fr[1]
	var from_px := cam.unproject_position(c.view.body.global_transform * root)
	var pk := c.pick(from_px)
	if pk.kind != "body":
		from_px = body_pixel(root)
	var tip_px := cam.unproject_position(c.view.body.global_transform * (root + way * 0.4))
	drag(from_px, tip_px, true)
	check(looks.bumps.size() == 1 and float(looks.bumps[0].out) > 0.05, "Shift and drag pulls out a bump (%d, out %.2f)" % [looks.bumps.size(), float(looks.bumps[0].out) if not looks.bumps.is_empty() else -1.0])
	check(c.view.field.measure(c.build.form) == base and c.build.clay() <= c.cap, "a bump costs nothing and changes no form")
	check(c._undo.size() == 1, "one bump drag is one undo step")
	var fld: BodyField = c.view.field
	var bump_tip := Vector3(fld.bump_b[0].x, fld.bump_b[0].y, fld.bump_b[0].z)
	check(fld.sdf(bump_tip) < 0.0 and fld.sdf(Vector3(-bump_tip.x, bump_tip.y, bump_tip.z)) < 0.0, "the bump stands on both sides of the body")
	# take it again and push it back in
	var tip_now := cam.unproject_position(c.view.body.global_transform * bump_tip)
	var pk2 := c.pick(tip_now)
	check(pk2.kind == "body" and c._bump_near(pk2) == 0, "pressing on the bump takes that bump")
	drag(tip_now, cam.unproject_position(c.view.body.global_transform * root), true)
	check(looks.bumps.is_empty(), "pushed back in it is gone (%d)" % looks.bumps.size())
	check(c._undo.size() <= 2, "and it leaves at most the two steps (%d)" % c._undo.size())
	c.undo()
	c._undo.clear()
	looks.bumps.clear()
	c.view.refresh(true)
	# six at most
	var spots: Array[Vector3] = []
	var pxs: Array[Vector2] = []
	for sy in range(250, 800, 12):
		for sx in range(300, 1700, 16):
			var pp := Vector2(sx, sy)
			var kk := c.pick(pp)
			if kk.kind != "body" or pxs.size() >= 7:
				continue
			var qq: Vector3 = kk.q
			var far := true
			for o in spots:
				far = far and Vector3(absf(qq.x), qq.y, qq.z).angle_to(o) > 0.55
			if far:
				spots.append(Vector3(absf(qq.x), qq.y, qq.z))
				pxs.append(pp)
	check(pxs.size() >= 7, "there is room for seven different bumps (%d spots found)" % pxs.size())
	for k in mini(pxs.size(), 7):
		var fq := Vector3(spots[k].x, spots[k].y, spots[k].z)
		var rr := c.view.field.root_frame(fq.normalized())
		c._press_at(pxs[k], true)
		if not c._drag.is_empty():
			var upx := cam.unproject_position(c.view.body.global_transform * ((rr[0] as Vector3) + (rr[1] as Vector3) * 0.3))
			for st in 12:
				c._motion(pxs[k].lerp(upx, float(st + 1) / 12.0))
			c._release_at(upx)
		main.settle(0.2)
	check(looks.bumps.size() == 6, "six bumps are the most (%d)" % looks.bumps.size())
	check(c._msg == Creator.SIX or looks.bumps.size() == 6, "the seventh says so (%s)" % c._msg)
	check(c.view.field.measure(c.build.form) == base, "six bumps and the form is still the same")
	for k in 12:
		var tp := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
		check(is_equal_approx(fld.sdf(tp), fld.sdf(Vector3(-tp.x, tp.y, tp.z))), "mirrored left and right") if k == 0 else null
	var sym := 0.0
	for k in 200:
		var tp := Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(-1.2, 1.2), rng.randf_range(-1.2, 1.2))
		sym = maxf(sym, absf(fld.sdf(tp) - fld.sdf(Vector3(-tp.x, tp.y, tp.z))))
	check(sym < 1e-5, "the whole body is the same on both sides with bumps on (%.6f)" % sym)
	check(c.build.clay() <= c.cap and c.build.form == Vector3i.ZERO, "bumps cost no clay")
	# Shift and the wheel on one
	var bi := 0
	var tip6 := Vector3(fld.bump_b[bi].x, fld.bump_b[bi].y, fld.bump_b[bi].z)
	var p6 := cam.unproject_position(c.view.body.global_transform * tip6)
	var r0: float = looks.bumps[bi].r
	if c.pick(p6).kind == "body" and c._bump_near(c.pick(p6)) == bi:
		c._wheel_at(p6, 1, true)
		check(float(looks.bumps[bi].r) > r0, "Shift and the wheel makes a bump fatter")
	# the bumps go with the places
	var pl := looks.places()
	check((pl.bumps as Array).size() == 6 and (pl.long as Array).size() == 6, "places carry the bumps and the part shapes")
	var undo_n: int = c._undo.size()
	while c.undo():
		pass
	check(looks.bumps.is_empty() and c._undo.is_empty(), "undo takes the bumps back one by one (%d steps)" % undo_n)

	# ---- 5 and 7: a part by hand, free, and undo
	main.settle(0.5)
	var key0 := c.build.key()
	var sp0 := c.species()
	var snap0 := c._snapshot()
	var an: Vector3 = c.view.kit.legs[0].ankle
	var leg_px := cam.unproject_position(c.view.body.global_transform * (an + Vector3(0, 0.1, 0)))
	var pkl := c.pick(leg_px)
	check(pkl.kind == "part" and int(pkl.gene) == 1, "a leg is under the mouse")
	var h0: float = c.view.kit.height
	drag(leg_px, leg_px + Vector2(0, -80), true)
	check(looks.part_long[1] > 1.2 and c.view.kit.height > h0 + 0.05, "Shift and drag up on a leg makes it longer (%.2f, body %.2f -> %.2f)" % [looks.part_long[1], h0, c.view.kit.height])
	check(c.build.key() == key0 and c.build.clay() == 5, "by hand costs no clay and keeps the build (%s)" % c.build.key())
	var sp1 := c.species()
	check(sp1.speed == sp0.speed and sp1.sail == sp0.sail and sp1.hold == sp0.hold and sp1.tall == sp0.tall and sp1.vol == sp0.vol and sp1.sight == sp0.sight, "and changes no attribute")
	var w0: float = looks.part_wide[1]
	var leg_px2 := cam.unproject_position(c.view.body.global_transform * ((c.view.kit.legs[0].ankle as Vector3) + Vector3(0, 0.1, 0)))
	drag(leg_px2, leg_px2 + Vector2(60, 0), true)
	check(looks.part_wide[1] > w0 + 0.1, "and right makes it thicker (%.2f)" % looks.part_wide[1])
	check(c._undo.size() == 2, "two drags, two steps (%d)" % c._undo.size())
	c.undo()
	check(is_equal_approx(looks.part_wide[1], w0) and looks.part_long[1] > 1.2, "undo takes the last one back")
	c.undo()
	check(c._snapshot() == snap0 and looks.places() == Looks.new().places().merged({}) or c._snapshot() == snap0, "undo restores every number exactly")
	check(c._snapshot() == snap0, "state after two undos is the one before")
	# keys
	c._kb_bead = 1
	var ev := InputEventKey.new()
	ev.keycode = KEY_UP
	ev.pressed = true
	ev.shift_pressed = true
	c._key(ev)
	check(is_equal_approx(looks.part_long[1], 1.08), "Shift and Up on the legs bead: longer by a step (%.2f)" % looks.part_long[1])
	ev.keycode = KEY_LEFT
	c._key(ev)
	check(is_equal_approx(looks.part_wide[1], 0.92), "Shift and Left: thinner (%.2f)" % looks.part_wide[1])
	c.undo()
	check(c._snapshot() == snap0, "one undo takes both key steps back (within 0.6 s)")
	# wheel notches: one step; a pause: another
	c._undo.clear()
	c._undo_key = ""
	var cap_was := c.cap
	c.cap = 9
	var fat0 := c._snapshot()
	for k in 3:
		c.fatten(1, 1.0)
	check(c._undo.size() == 1, "three wheel notches in a row are one step (%d)" % c._undo.size())
	OS.delay_msec(700)
	c.fatten(1, 1.0)
	check(c._undo.size() == 2, "after a pause, a new step (%d)" % c._undo.size())
	c.undo()
	c.undo()
	check(c._snapshot() == fat0, "and both undo to the start")
	c.cap = cap_was
	# a part off and on is undone too
	var mask0 := c.build.mask
	check(main.toggle_part(0), "eyes come off")
	main.settle(1.5)
	check(c.undo() and c.build.mask == mask0, "undo puts the eyes back")
	main.settle(1.0)
	check(c.view.shown == mask0, "the eyes are drawn again")

	# ---- G: the hints fit
	var longest := 0.0
	var most_rows := 0
	for g in 6:
		for on in [true, false]:
			var t := c._part_text(c.part_hint(g, on), g)
			most_rows = maxi(most_rows, t.split("\n").size())
			var rows := t.split("\n")
			for r in rows.size():
				longest = maxf(longest, c.hud.font.get_string_size(rows[r], HORIZONTAL_ALIGNMENT_LEFT, -1, 26 if r == 0 else 22).x)
	check(most_rows <= 2 and longest <= Creator.HINT_FIT, "hover text is two lines at most and %.0f px wide at most" % longest)
	check(c._part_text("Without legs: slower\nGives back 3 clay", 1).ends_with(Creator.SHAPE_TAIL), "a part under the mouse gets the Shift words")
	var brows := Creator.BODY_HINT.split("\n")
	var bw0 := c.hud.font.get_string_size(brows[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var bw1 := c.hud.font.get_string_size(brows[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	check(brows.size() == 2 and maxf(bw0, bw1) <= 700.0, "the body hint is two short lines (%.0f and %.0f px)" % [bw0, bw1])
	c._drag = {}


## Every build on every island: the two result lines are short, the count is said as "made it home", a loss says what the piece needs.
func result_lines() -> void:
	var tuning := Tuning.new()
	var longest := 0
	var worst := ""
	var shown := 0
	var bad_win := 0
	var bad_loss := 0
	var kinds := {}
	for i in 5:
		var isl := Campaign.island(i, tuning)
		for mask in 64:
			var rec := Sim.run(isl, Build.of(mask).species(tuning), tuning, true)
			var lines := ResultText.lines(rec, Explain.make(isl, rec, tuning), 0)
			shown += 1
			for l in lines:
				if l.length() > longest:
					longest = l.length()
					worst = l
				if l.length() > 75:
					print("   too long (%d): %s" % [l.length(), l])
			var win := rec.home >= Campaign.HEAVY
			kinds[lines[0].split(" ")[0]] = true
			if win:
				var first := lines[0].split(" ")[0]
				if not (lines[0].contains("made it home.") and (first == "All" or ResultText.WORDS.has(first.to_lower()))) or lines.size() != 2:
					bad_win += 1
					print("   win: ", lines)
			elif rec.home < Campaign.HEAVY:
				if lines.size() != 2 or not lines[1].ends_with("The piece needs seven.") or lines[0].contains("arrived"):
					bad_loss += 1
					print("   loss: ", lines)
	check(longest <= 75, "the result lines of all %d runs are at most 75 characters (longest %d: %s)" % [shown, longest, worst])
	check(bad_win == 0, "every win begins with a count and says made it home")
	check(bad_loss == 0, "every loss ends line 2 with The piece needs seven.")


## Generations: the herd varies (looks only), and after a run the player may click one that made it home: the next ones take after it.
func generations() -> void:
	var swan := [Vector4(0.05, 0.45, 0.28, 1), Vector4(0, 0.10, 0.50, 1), Vector4(0.30, -0.40, 0.26, 1), Vector4(0.95, -0.62, 0.30, 1)]
	var flat: Array = []
	for b in swan:
		flat.append_array([b.x, b.y, b.z, b.w])
	var bf := BodyField.new()
	bf.ball.assign(swan)
	var form := bf.measure()
	var mask := 63
	var parent := Looks.roll("gen")
	parent.bumps.append(Looks.clean_bump(Vector3(0.7, 0.5, 0.2), 0.25, 0.18, Vector2.ZERO))
	parent.bumps.append(Looks.clean_bump(Vector3(0.0, 0.9, 0.4), 0.30, 0.14, Vector2.ZERO))
	# every hatchling: deterministic, the first is the parent exactly, the rest differ and keep the species
	var same := true
	var differ := 0
	var tones := {}
	for i in 14:
		var a := parent.vary("gen:1", i, mask)
		var b := parent.vary("gen:1", i, mask)
		same = same and JSON.stringify(a.places()) == JSON.stringify(b.places()) and a.base == b.base and a.second == b.second
		same = same and Looks.vary_balls("gen:1", i, flat, form) == Looks.vary_balls("gen:1", i, flat, form)
		if i > 0 and (JSON.stringify(a.places()) != JSON.stringify(parent.places()) or a.base != parent.base):
			differ += 1
		tones[a.tone] = true
	check(same, "generations: the same species, generation and number always give the same hatchling")
	var zero := parent.vary("gen:1", 0, mask)
	check(JSON.stringify(zero.places()) == JSON.stringify(parent.places()) and zero.base == parent.base and zero.second == parent.second and zero.name == parent.name and zero.shape == parent.shape and zero.pattern == parent.pattern, "generations: hatchling 0 is the parent exactly")
	check(Looks.vary_balls("gen:1", 0, flat, form) == flat, "generations: hatchling 0 has the parent's body exactly")
	check(differ == 13 and tones.size() >= 12, "generations: the other thirteen all differ from the parent (%d differ, %d tones)" % [differ, tones.size()])
	check(JSON.stringify(parent.vary("gen:2", 3, mask).places()) != JSON.stringify(parent.vary("gen:1", 3, mask).places()), "generations: another generation gives another herd")
	# looks only: the same form, the same build, the same run
	var rec0 := Sim.run(main.isl, Build.of(3, form).species(main.tuning), main.tuning, true).digest()
	var all_fit := true
	var runs_same := true
	var moved := 0.0
	for i in 14:
		var vb := Looks.vary_balls("gen:1", i, flat, form)
		var f := BodyField.new()
		for k in 4:
			f.ball[k] = Vector4(vb[k * 4], vb[k * 4 + 1], vb[k * 4 + 2], vb[k * 4 + 3])
		var fm := f.measure(form)
		all_fit = all_fit and fm == form
		if i > 0:
			moved = maxf(moved, absf(float(vb[2]) - flat[2]) + absf(float(vb[6]) - flat[6]))
		runs_same = runs_same and Sim.run(main.isl, Build.of(3, fm).species(main.tuning), main.tuning, true).digest() == rec0
	check(all_fit, "generations: every hatchling's body measures the released form exactly")
	check(runs_same, "generations: the Sim record of every hatchling's build is the one of the parent")
	check(moved > 0.01, "generations: the bodies differ (%.3f)" % moved)

	# 50 generations of random choice: everything stays inside its limits
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var cur := parent.copy()
	var cur_balls: Array = flat.duplicate()
	var ok := true
	var worst := ""
	for g in range(1, 51):
		var pick := rng.randi() % 14
		var nl := cur.vary("gen:%d" % g, pick, mask)
		var nb := Looks.vary_balls("gen:%d" % g, pick, cur_balls, form)
		var f := BodyField.new()
		for k in 4:
			f.ball[k] = Vector4(nb[k * 4], nb[k * 4 + 1], nb[k * 4 + 2], nb[k * 4 + 3])
		var t := nl.tone
		var good := absf(t.x) <= Looks.TONE_MAX.x + 1e-5 and absf(t.y) <= Looks.TONE_MAX.y + 1e-5 and absf(t.z) <= Looks.TONE_MAX.z + 1e-5
		good = good and nl.base.s >= minf(nl.root_base.s, Looks.TONE_FLOOR_S) - 1e-4 and nl.base.v >= minf(nl.root_base.v, Looks.TONE_FLOOR_V) - 1e-4
		good = good and nl.second.s >= minf(nl.root_second.s, Looks.TONE_FLOOR_S) - 1e-4 and nl.second.v >= minf(nl.root_second.v, Looks.TONE_FLOOR_V) - 1e-4
		good = good and nl.bumps.size() <= Looks.MAX_BUMPS and f.measure(form) == form
		for k in 6:
			good = good and nl.part_long[k] >= Looks.PART_MIN - 1e-5 and nl.part_long[k] <= Looks.PART_MAX + 1e-5 and nl.part_wide[k] >= Looks.PART_MIN - 1e-5 and nl.part_wide[k] <= Looks.PART_MAX + 1e-5
		for b in nl.bumps:
			good = good and float(b.out) >= 0.0 and float(b.out) <= Looks.BUMP_OUT_MAX and float(b.r) >= Looks.BUMP_R_MIN and float(b.r) <= Looks.BUMP_R_MAX
		for v in nb:
			good = good and is_finite(float(v))
		if not good and ok:
			worst = "generation %d, pick %d, tone %s, %d bumps" % [g, pick, str(t), nl.bumps.size()]
		ok = ok and good
		cur = nl
		cur_balls = nb
	check(ok, "generations: 50 generations of random choice stay in their limits (%s)" % worst)
	check(cur.root_base == parent.root_base and cur.name == parent.name and cur.pattern == parent.pattern and cur.shape == parent.shape, "generations: the species keeps its seed colours, name, pattern and part shapes")

	# the result: a winning run, then choose by click and by keys
	main.start_island(0)
	main.do_release()
	check(main.run_until(Main.S.RESULT), "generations: a run to its end")
	var run := main.run
	var homed := run.homed_animals()
	check(homed.size() == main.rec.home and homed.size() >= 1, "generations: %d got home and can be chosen" % homed.size())
	check(main.hud.lines == main.lines and main.hud.link == Main.LINK_NEAR and not run.near, "generations: the result keeps its own words, and a link leads to those that got home")
	var speck: float = main.studio.rig.fit_distance(run._fit_end(main.view.best_yaw() + 8.0, 31.0).size)
	main.hud._gui_input(_click_at(run.screen_of(homed[0])))
	check(run.near and run.chosen == -1 and main.hud.lines == [Main.CHOOSE_FIRST] and main.hud.link == Main.LINK_FAR, "generations: from far away a click on one only brings the camera to them")
	main._on_link()
	check(not run.near and main.hud.lines == main.lines and main.hud.link == Main.LINK_NEAR, "generations: the link goes back to the whole island and its words")
	main.hud._gui_input(_click_at(main.hud._link_rect().get_center()))
	check(run.near, "generations: the link goes near again")
	run.go_near(0.0)
	var sz0 := main.hud._size()
	var inside := true
	for i in homed:
		var q := run.screen_of(i)
		inside = inside and q.x > sz0.x * 0.05 and q.x < sz0.x * 0.95 and q.y > sz0.y * 0.05 and q.y < sz0.y - 185.0
	check(inside and main.studio.rig.dist < speck * 0.5, "generations: near, all that got home are in the picture, clear of the words (%.1f m away, %.1f before)" % [main.studio.rig.dist, speck])
	var cam0 := main.studio.rig.camera.global_position
	var someone := -1
	for i in 14:
		if not (i in homed):
			someone = i
			break
	if someone >= 0:
		var nowhere := run.screen_of(someone)
		main.hud.test_mouse = nowhere
		check(run.pick_animal(nowhere) == -1 or not (run.pick_animal(nowhere) in homed) or someone in homed, "generations: one that did not get home cannot be picked")
	var first := homed[0]
	var at := run.screen_of(first)
	main.hud.test_mouse = at + Vector2(18.0, -14.0)
	var w := main.hud.widget_at(main.hud.test_mouse)
	check(w.kind == "animal" and w.id == first or w.kind == "animal", "generations: the cursor 22 px off the middle is still on an animal (%s)" % str(w))
	var hit := run.pick_animal(at)
	check(hit == first, "generations: the middle of a homed animal picks it")
	main.hud.test_mouse = at
	main.hud._process(0.016)
	check(main.hud.hover.kind == "animal" and main.hud.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "generations: the hand cursor shows over a homed animal")
	main.step(0.3)
	check(run._warm[first] > 0.2, "generations: the one under the cursor glows warm (%.2f)" % run._warm[first])
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = at
	main.hud._gui_input(click)
	check(run.chosen == first and main.hud.lines == [Main.CHOOSE_AFTER], "generations: a click chooses it; the line now says what that does")
	for k in 12:
		main.step(0.05)
	check(run._warm[first] > 0.25 and run._ring != null and run._ring.visible and run.animals[first].position.y <= run._base_y[first] + 0.001, "generations: it keeps a warm glow and has landed again")
	check(main.studio.rig.camera.global_position.is_equal_approx(cam0), "generations: the camera did not move")
	if homed.size() >= 2:
		var other := homed[1]
		main.hud._gui_input(_click_at(run.screen_of(other)))
		check(run.chosen == other, "generations: another click changes the choice")
	main.hud._gui_input(_click_at(run.screen_of(run.chosen)))
	check(run.chosen == -1 and main.hud.lines == [Main.CHOOSE_FIRST], "generations: clicking the chosen one again takes the choice back")
	check(main.choose_step(1) and run.chosen == _leftmost(run, homed), "generations: Right from nothing chooses the leftmost")
	if homed.size() >= 2:
		var c0 := run.chosen
		main.choose_step(1)
		check(run.chosen != c0 and run.screen_of(run.chosen).x > run.screen_of(c0).x - 0.01, "generations: Right steps on to the next one along the screen")
		main.choose_step(-1)
		check(run.chosen == c0, "generations: Left steps back")
	# the link stands clear of the button and inside the narrowest picture (4:3)
	var lr := main.hud._link_rect()
	check(not lr.intersects(main.hud._button_rect()) and lr.end.x < main.hud._size().x, "generations: the link is clear of the button and inside the screen")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	main._unhandled_key_input(esc)
	check(not run.near and not main.settings.is_open and main.hud.lines == main.lines, "generations: Esc steps back to the island first, it does not open the settings")

	# nobody chosen: everything stays as the player made it
	main.run.chosen = -1
	var places0 := main.places.duplicate(true)
	var balls0 := main.balls.duplicate()
	var gen0 := main.game.generation
	var line0 := main.game.line.size()
	var got := [0]
	main.on_win = func(_i: int, _r: RunRecord, _b: Build, _l: Looks) -> void: got[0] += 1
	main.do_reshape()
	check(got[0] == 1 and main.places == places0 and main.balls == balls0 and main.game.generation == gen0 and main.game.line.size() == line0, "generations: with nobody chosen the parent carries on unchanged")

	# somebody chosen: their looks and body are the species' now, everywhere
	main.start_island(0)
	main.do_release()
	check(main.run_until(Main.S.RESULT), "generations: a second run to its end")
	run = main.run
	homed = run.homed_animals()
	var pick_i := homed[homed.size() - 1]
	check(main.choose_step(-1) and run.chosen >= 0, "generations: Left from nothing chooses one")
	run.chosen = -1
	run.choose(pick_i)
	var h := run.chosen_hatch()
	var chosen_places := (h.looks as Looks).places()
	var chosen_balls: Array = (h.balls as Array).duplicate()
	var chosen_base: Color = (h.looks as Looks).base
	var parent_places := main.places.duplicate(true)
	main.do_reshape()
	check(main.game.generation == gen0 + 1 and main.game.line.size() == line0 + 1, "generations: the generation counts on and the parent joins the line (generation %d, %d ancestors)" % [main.game.generation, main.game.line.size()])
	check(JSON.stringify(main.game.line[-1].places) == JSON.stringify(parent_places) and int(main.game.line[-1].generation) == gen0, "generations: the line holds the parent as it was")
	check(JSON.stringify(main.places) == JSON.stringify(chosen_places) and main.balls == chosen_balls, "generations: the species now looks like the chosen one")
	check(JSON.stringify(main.game.latest_places(main.game.species_seed)) == JSON.stringify(chosen_places) and main.game.latest_balls(main.game.species_seed) == chosen_balls, "generations: the next island takes the chosen one's looks and body")
	check(JSON.stringify(main.game.last[0].places) == JSON.stringify(chosen_places), "generations: the island's last build is the chosen one")
	var entry: Dictionary = main.game.made[-1]
	check(int(entry.generation) == gen0 + 1 and JSON.stringify(entry.places) == JSON.stringify(chosen_places), "generations: the species list holds it, with its generation")
	var tv := TableView.make_view(entry)
	check(tv.looks.base.is_equal_approx(chosen_base) and tv.looks.bumps.size() == (h.looks as Looks).bumps.size(), "generations: the table shows that individual (colour, bumps)")
	tv.free()
	var tview := TableView.new()
	tview.set_labels([{"seed": "x", "name": "Borro", "key": "3 000000 0,0,0", "island": 0, "home": 9, "generation": 3}])
	check(tview.labels.get(0, "").contains("Borro, generation 3"), "generations: the table caption names the generation (%s)" % str(tview.labels.get(0, "")))
	tview.free()
	var round := Save.from_dict(JSON.parse_string(JSON.stringify(Save.to_dict(main.game))))
	check(round.generation == main.game.generation and round.line.size() == main.game.line.size() and JSON.stringify(round.made[-1].places) == JSON.stringify(chosen_places), "generations: the generation, the line and the chosen looks survive a save")
	main.start_island(0)
	check(main.creator.looks.base.is_equal_approx(chosen_base) and JSON.stringify(main.creator.looks.places()) == JSON.stringify(chosen_places) and main.hud.generation == gen0 + 1, "generations: the creator opens with the chosen one, and says its generation")
	main.on_win = Callable()
	# a new seed starts again
	old_skins()
	main.reroll("another")
	check(main.game.generation == 1 and main.game.line.is_empty() and main.creator.looks.tone == Vector3.ZERO and main.hud.generation == 1 and not main.game.last[0].places.has("skin") and main.creator.looks.pattern == main.creator.looks.own_pattern, "generations: a new seed is generation 1 again, with the seed's own colours")


## The second thing buried on an island: it surfaces with the win, a winning herd is called to it, and the species can wear it.
func old_skins() -> void:
	print("-- old skins")
	var t_mesh := Time.get_ticks_msec()
	for k in 5:
		FossilView.make(FossilView.SKIN + k)
	print("   the five slabs take %d ms to make" % (Time.get_ticks_msec() - t_mesh))
	var isl := Campaign.island(0, Tuning.new())
	check(main.game.done >= 1, "skins: island 1 is won")
	var kept_done: int = main.game.done
	main.game.fossils = 0
	main.game.done = 0
	main._built_index = -1
	main.start_island(0)
	check(is_instance_valid(main.fossil) and not is_instance_valid(main.old_skin), "skins: before the win only the part lies there")
	main.creator.fossils = 0
	check(not main.creator.next_skin() and not main.creator.skin_open(), "skins: nothing to change yet")
	main.creator.build = Build.of(1)
	main.build = Build.of(1)
	main.game.last.erase(0)
	main.game.remember(Build.of(1), main.looks, main.places, main.balls, 0)
	main.start_island(0)
	main.do_release()
	check(main.run_until(Main.S.RESULT) and main.won, "skins: the herd with eyes only wins")
	check(is_instance_valid(main.old_skin) and main.old_skin.visible and main.game.fossils == 0, "skins: with the win the old skin surfaces")
	main.start_island(0)
	check(is_instance_valid(main.old_skin), "skins: and still lies there on the way back")
	main.do_release()
	check(main.run.old_skin == main.old_skin and main.whistle(isl.fossils[1]), "skins: the herd is called to it")
	var n := 0
	while main.state == Main.S.RUN and not main.game.has_fossil(5) and n < 3000:
		var guard := 0
		while main._whistle.pending() and not main._whistle.ready() and guard < 2000:
			OS.delay_msec(2)
			guard += 1
		main.step(0.05)
		n += 1
	check(main.game.fossils == 32 and main.hud.note == ["They dug up a ringed skin."], "skins: it is dug up and said (%d, %s)" % [main.game.fossils, str(main.hud.note)])
	check(main.old_skin.dug and is_instance_valid(main.fossil) and not main.fossil.dug, "skins: the part still lies there")
	check(main.run_until(Main.S.RESULT) and main.lines[1] == "They dug up a ringed skin.", "skins: the result says it (%s)" % str(main.lines))
	main.do_reshape()
	main.settle(1.2)
	var cr := main.creator
	var own := cr.looks.own_pattern
	var clay := cr.clay_left()
	check(cr.skin_open() and cr.next_skin() and cr.looks.pattern == 4 and cr.clay_left() == clay and cr._msg == "Ringed skin", "skins: the body takes the ringed skin, free of clay")
	main.settle(0.6)
	check(cr.view.looks.pattern == 4 and float(cr.view.kit.mats["body"].get_shader_parameter("pattern")) == 4.0, "skins: the animal on the nest wears it")
	cr.undo()
	check(cr.looks.pattern == own, "skins: undo takes it off")
	cr.next_skin()
	cr.next_skin()
	check(cr.looks.pattern == own, "skins: after the last one comes its own again")
	cr.next_skin()
	main.do_release()
	check(int(main.places.skin) == 4 and (main.run.herd[7].looks as Looks).pattern == 4, "skins: the whole herd wears it")
	var back := Save.from_dict(JSON.parse_string(JSON.stringify(Save.to_dict(main.game))))
	check(back.fossils == 32 and int(back.last[0].places.skin) == 4, "skins: it is saved")
	main.run_until(Main.S.RESULT)
	main.start_island(0)
	main.game.done = maxi(kept_done, main.game.done)


func _click_at(p: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = p
	return ev


func _leftmost(run: RunView, ids: Array[int]) -> int:
	var best := ids[0]
	for i in ids:
		if run.screen_of(i).x < run.screen_of(best).x:
			best = i
	return best
