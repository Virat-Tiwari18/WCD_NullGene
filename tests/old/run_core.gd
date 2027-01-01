extends SceneTree
## Headless checks for the core and the island view.
##   godot --headless --path . -s tests/run_core.gd
## Prints one PASS or FAIL line per check, exits 1 on failure.
var bad := 0


func check(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok:
		bad += 1


func _initialize() -> void:
	var t := Tuning.new()
	var isls: Array[Island] = []
	for i in 5:
		isls.append(Campaign.island(i, t))
	check(isls.size() == 5, "all five campaign islands build")
	for i in 5:
		var isl := isls[i]
		var again := Campaign.island(i, t)
		check(isl.h == again.h and isl.land == again.land and isl.nest == again.nest and isl.goal == again.goal,
			"island %d: same seed gives the same ground" % (i + 1))
		check(_on_land(isl, isl.nest), "island %d: nest is on land" % (i + 1))
		check(_on_land(isl, isl.goal), "island %d: goal is on land" % (i + 1))
		var food_ok := not isl.food.is_empty()
		for f in isl.food:
			food_ok = food_ok and _on_land(isl, f)
		check(food_ok, "island %d: all %d food spots are on land" % [i + 1, isl.food.size()])
		var fos_ok := isl.fossils.size() > 0
		for f in isl.fossils:
			fos_ok = fos_ok and _on_land(isl, f)
		check(fos_ok, "island %d: all %d fossils are on land" % [i + 1, isl.fossils.size()])

	# the same input gives the same run twice
	for i in [0, 2, 4]:
		var isl := isls[i]
		var mask: int = Campaign.ISLANDS[i].starter
		var sp := Species.make(mask, Vector3.ZERO, t)
		var a := Sim.run(isl, sp, t)
		var b := Sim.run(Campaign.island(i, t), Species.make(mask, Vector3.ZERO, t), t)
		check(a.digest() == b.digest(), "island %d: same input gives the same digest twice (%d)" % [i + 1, a.digest()])

	# the view
	for i in 5:
		var view := IslandView.new()
		root.add_child(view)
		var t0 := Time.get_ticks_msec()
		view.build(isls[i])
		var ms := Time.get_ticks_msec() - t0
		var isl := isls[i]
		check(view.get_child_count() > 5, "island %d: view builds (%d ms, %d nodes)" % [i + 1, ms, view.get_child_count()])
		check(is_equal_approx(view.ground(isl.nest), IslandView.BLANK_Y), "island %d: unseen land is flat at the blank height" % (i + 1))
		check(view.revealed(isl.goal) == 0.0, "island %d: nothing is revealed at first" % (i + 1))
		view.reveal(isl.nest, 4.0)
		view._process(0.5)
		view._process(0.6)
		check(view.revealed(isl.nest) > 0.99, "island %d: a reveal at the nest is complete after 1.1 s" % (i + 1))
		check(view.revealed(isl.goal) == 0.0, "island %d: the goal is still unseen" % (i + 1))
		view.reveal_all(0.0)
		# every half metre, not a random few. The drawn dunes round off the steepest faces a little; animals stand on the drawn ground
		var worst := 0.0
		var worst_steep := 0.0
		for gx in range(-36, 37):
			for gz in range(-24, 25):
				var p := Vector2(gx, gz) * 0.5
				var n := isl.node_at(p.x, p.y)
				if isl.land[n] == 1 and isl.bog[n] < 0.02:
					var gap := absf(view.ground(p) - isl.height_at(p.x, p.y))
					if isl.steep[n] > 0.8:
						worst_steep = maxf(worst_steep, gap)
					else:
						worst = maxf(worst, gap)
		check(worst < 0.7 and worst_steep < 1.1, "island %d: drawn ground follows the island data (worst gap %.2f m, on steep faces %.2f m)" % [i + 1, worst, worst_steep])
		var hit := view.pick(Vector3(0, 40, 30), (Vector3(isl.nest.x, 1.0, isl.nest.y) - Vector3(0, 40, 30)).normalized())
		check(hit != Vector2.INF and hit.distance_to(isl.nest) < 1.0, "island %d: pick finds the nest under a ray" % (i + 1))
		check(view.pick(Vector3(0, 40, 30), Vector3(0, 1, 0)) == Vector2.INF, "island %d: pick returns INF for a ray that misses" % (i + 1))
		var yw := deg_to_rad(view.best_yaw())
		if isl.watcher:
			var front := Vector2(sin(yw), cos(yw)).dot(Vector2.from_angle(isl.stalker_face))
			check(front > 0.5, "island %d: best_yaw puts the camera in front of the eye (%.0f deg, front %.2f)" % [i + 1, view.best_yaw(), front])
		else:
			check(absf(view.best_yaw()) < 360.0, "island %d: best_yaw is %.0f deg" % [i + 1, view.best_yaw()])
		var dust := view.get_node_or_null("Dust")
		check((dust != null) == (isl.wind > 0.0), "island %d: wind streaks only where there is a wind dial (dial %.2f, streaks %s)" % [i + 1, isl.wind, str(dust != null)])
		if dust != null:
			var nn: int = dust.multimesh.instance_count
			check(nn >= 20 and nn <= 36, "island %d: %d wind streaks" % [i + 1, nn])
		# the winners gather close round the piece they carry
		var run := RunView.new()
		root.add_child(run)
		run.isl = isl
		run.island_view = view
		run.rec = Sim.run(isl, Species.make([1, 3, 2, 11, 33][i], Vector3.ZERO, t), t, true)
		run._make_slots()
		var far := 0.0
		var tight := INF
		for q in run._slots.size():
			far = maxf(far, run._slots[q].distance_to(isl.goal))
			for o in q:
				tight = minf(tight, run._slots[q].distance_to(run._slots[o]))
		check(run.rec.home >= Campaign.HEAVY and run._slots.size() == run.rec.home and far < 8.0 and tight >= 1.4,
			"island %d: %d winners, %d places round the piece, farthest %.1f m, closest pair %.2f m" % [i + 1, run.rec.home, run._slots.size(), far, tight])
		root.remove_child(run)
		run.free()
		root.remove_child(view)
		view.free()
	print("%s" % ("ALL PASS" if bad == 0 else "%d FAILED" % bad))
	quit(1 if bad > 0 else 0)


func _on_land(isl: Island, p: Vector2) -> bool:
	return isl.land[isl.node_at(p.x, p.y)] == 1
