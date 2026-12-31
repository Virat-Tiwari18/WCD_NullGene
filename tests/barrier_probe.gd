extends SceneTree
## Nobody without the right part gets through a barrier: walking, running, jumping, crouching, slantwise, along the beach. One barrier per call.
##   godot --headless --path . --script res://tests/barrier_probe.gd -- <barrier 0..9>

func _init() -> void:
	var bar := int(OS.get_cmdline_user_args()[0])
	var bad := 0
	for n in 2:
		var plan := RunPlan.make("probe%d" % (n + bar * 2))
		var d: Dictionary = plan.islands[1].duplicate()
		var word := "probe%d_%d" % [bar, n]
		d.merge({"barrier": bar, "hunters": 0, "bird": false, "seed": word}, true)
		var isl := Island.make_wild(word, 0.6, 0.5, 0.45, bar, Tuning.new())
		# 2: a ball (shell and tail), 3: a skimmer (wings and fins), 4: sails that rise in the wind, 5: fins alone, to compare with 3.
		# Whoever has fins may go round by the sea, so for 3 and 5 only a way over that never touched the sea counts against them.
		var kits: Array = [{}, {}, {Kin.SHELL: 2, Kin.TAIL: 2, Kin.LEGS: 1}, {Kin.WINGS: 2, Kin.FINS: 2, Kin.LEGS: 1}, {Kin.WINGS: 3, Kin.LEGS: 1}, {Kin.FINS: 2, Kin.LEGS: 1}]
		for grown: int in kits.size():
			var k: Kin = plan.you.copy()
			k.null_gene = -1
			for f in Kin.COUNT: k.set_step(f, 0)
			for f: int in kits[grown]: k.set_step(f, kits[grown][f])
			k.branch = 0
			var ways: Array = ["walk", "run", "jump", "zigzag", "crouch", "beach"]
			if grown == 2: ways = ["roll", "rollzig", "run", "beach"]
			elif grown == 3 or grown == 5: ways = ["jump", "zigzag", "run", "walk", "beach"]
			elif grown == 4: ways = ["jump", "zigzag"]
			if grown == 1:
				for f in Kin.COUNT: if f != Kin.FINS: k.set_step(f, 1)
			for f in Kin.COUNT: if k.step(f) > 0 and k.design.of_family(f).is_empty(): k.design.sprout(f, k.seed_text)
			k.grow()
			if k.passes(bar) > 0:
				print("SKIP  %s: this one may pass" % Kin.BARRIERS[bar])
				continue
			var kins: Array[Kin] = [k]
			var over := 0
			var tries := 0
			var by_sea := 0
			var how := {}
			for z: float in [-17.0, -9.0, -1.0, 7.0, 15.0]:
				for way: String in ways:
					for angle: float in ([-50.0, 0.0, 50.0] if way != "beach" else [-1.0, 1.0]):
						if way == "beach" and z != -1.0: continue
						var s := WildSim.make(isl, d, kins, plan.hunter, plan.grazer, 1, 0.0)
						s.leader.pos = Vector2(isl.band_x(z) - Island.BAND_HALF[bar] - 4.0, z)
						if s.at_sea(s.leader.pos): continue
						tries += 1
						var w := WildSim.Wish.new()
						var wet := false
						for t in 60 * 16:
							if s.leader == null: break
							var go := Vector2(1, 0).rotated(deg_to_rad(angle if way not in ["zigzag", "rollzig"] or (t / 50) % 2 == 0 else -angle))
							if way == "beach": go = Vector2(0.15, angle) if not s.at_sea(s.leader.pos) and t < 500 else Vector2(1, 0.1 * angle)
							w.move = go.normalized()
							w.run = way not in ["walk", "crouch"]
							w.crouch = way == "crouch" or way.begins_with("roll")
							w.jump = way in ["jump", "zigzag"] and t % 9 == 0
							w.jump_held = w.jump or (grown >= 3 and way in ["jump", "zigzag"])
							s.leader.food = 0.9
							s.leader.hp = maxf(s.leader.hp, 0.3)
							s.leader.breath = 1.0
							s.tick(w)
							s.events.clear()
							if s.leader == null: break
							if s.leader.swims or s.at_sea(s.leader.pos): wet = true
							if s.leader.pos.x > isl.band_x(s.leader.pos.y) + Island.BAND_HALF[bar] + 0.3 and not s.leader.up:
								if wet and (grown == 3 or grown == 5):
									by_sea += 1
									break
								over += 1
								how["%s %d z%d" % [way, angle, z]] = 1
								break
			if over > 0: bad += 1
			print("%s  %s (island %d, steps %d): %d of %d over (%d round by sea) %s" % ["PASS" if over == 0 else "FAIL", Kin.BARRIERS[bar], n, grown, over, tries, by_sea, how.keys()])
	quit(bad)
