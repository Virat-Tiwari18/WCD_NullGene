extends SceneTree
## Nobody without the part gets up the cliff: straight, slantwise, running, in jumps, along the whole of it. With the part everybody does.
##   godot --headless --path . --script res://tests/cliff_probe.gd

func _init() -> void:
	var bad := 0
	var lesson := RunPlan.make(RunPlan.LESSON, [], true)
	var isles: Array = [["lesson", lesson.island(0, Tuning.new()), lesson.islands[0], lesson]]
	for n in 3:
		var plan := RunPlan.make("cliff%d" % n)
		var d: Dictionary = plan.islands[1].duplicate()
		d.merge({"barrier": Kin.LEGS, "hunters": 0, "bird": false, "seed": "cliff%d" % n}, true)
		isles.append(["cliff%d" % n, Island.make_wild(d.seed, 0.6, 0.5, 0.45, Kin.LEGS, Tuning.new()), d, plan])
	for one: Array in isles:
		var isl: Island = one[1]
		print("%s: barrier %d" % [one[0], isl.barrier])
		if isl.barrier != Kin.LEGS: continue
		for grown: int in [0, 1, 2]:
			var k: Kin = (one[3] as RunPlan).you.copy()
			k.null_gene = -1
			for f in Kin.COUNT: k.set_step(f, 0)
			k.set_step(Kin.LEGS, grown)
			for f in Kin.COUNT: if k.step(f) > 0 and k.design.of_family(f).is_empty(): k.design.sprout(f, k.seed_text)
			k.grow()
			var kins: Array[Kin] = [k]
			var over := 0
			var tries := 0
			var how := {}
			for at in 7:
				for angle: float in [-75.0, -60.0, -45.0, -30.0, 0.0, 30.0, 45.0, 60.0, 75.0]:
					for way: String in ["walk", "run", "jump", "zigzag"]:
						if grown == 2 and way != "walk": continue
						var s := WildSim.make(isl, one[2], kins, one[3].hunter, one[3].grazer, 1, 0.0)
						var z := lerpf(s.leader.pos.y, isl.goal.y, 0.16) + (at - 3) * 5.0
						var to := isl.goal - s.leader.pos
						var dir := Vector2(signf(to.x) if absf(to.x) > 1.0 else 1.0, 0.0)
						s.leader.pos = Vector2(isl.band_x(z) - dir.x * 9.0, z)
						var side := dir.x
						if s.at_sea(s.leader.pos): continue
						tries += 1
						var w := WildSim.Wish.new()
						for t in 60 * 14:
							var go := dir.rotated(deg_to_rad(angle if way != "zigzag" or (t / 50) % 2 == 0 else -angle))
							w.move = go
							w.run = way != "walk"
							w.jump = way in ["jump", "zigzag"] and t % 9 == 0
							w.jump_held = w.jump
							s.leader.food = 0.9
							s.leader.hp = s.leader.full
							s.leader.breath = 1.0
							s.tick(w)
							if s.leader == null: break
							var past := (s.leader.pos.x - isl.band_x(s.leader.pos.y)) * side
							if past > 7.0 and not s.at_sea(s.leader.pos) and isl.band(s.leader.pos.x, s.leader.pos.y) < 0.2:
								over += 1
								how["%s %d" % [way, angle]] = int(how.get("%s %d" % [way, angle], 0)) + 1
								break
							if s.at_sea(s.leader.pos): break
			var good := over == 0 if grown < 2 else over > 0
			if not good: bad += 1
			print("%s  %s, legs %d: %d of %d over %s" % ["PASS" if good else "FAIL", one[0], grown, over, tries, how if grown < 2 else ""])
	quit(bad)
