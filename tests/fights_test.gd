extends SceneTree
## One hunter against a pack of one or two, forty fights for each part and each pair: the share in which nobody was lost, and its bounds.
##   godot --headless --path . --script res://tests/fights_test.gd
var T := Tuning.new()
func kin(steps: Dictionary, hunter := false, text := "test") -> Kin:
	var k := Kin.roll(text)
	k.null_gene = -1
	for g: int in steps: k.set_step(g, steps[g])
	k.branch = 8191 if hunter else 0
	k.generation = 1
	k.grow()
	return k
func sim_of(text: String, bar: int, k: Kin, pack: int, h: Kin, gr := 0) -> WildSim:
	var isl := Island.make_wild(text, 0.0, 0.0, 0.3, bar, T)
	return WildSim.make(isl, {"seed": text, "index": 1, "barrier": bar, "hunters": 0, "grazers": gr, "bird": false}, [k] as Array[Kin], h, kin({0: 1, 2: 1}, false, "gg"), pack, 0.0)
var _fails := 0


func check(ok: bool, what: String) -> void:
	if not ok: _fails += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _init() -> void:
	fight()
	print("%d fails" % _fails)
	quit(_fails)

func fight() -> void:
	var h := kin({Kin.EYES: 1, Kin.LEGS: 2, Kin.MOUTH: 2, Kin.TAIL: 1}, true, "hh")
	var rows: Array = [["plain", {}, false, ""], ["jaws2", {1: 2}, false, ""], ["fangs", {1: 3}, true, ""], ["legs2", {2: 2}, false, ""], ["claws", {2: 3}, true, ""], ["grip arms", {3: 3}, true, ""], ["tail2", {4: 2}, false, ""], ["whip", {4: 3}, true, "lash"],
		["skin1", {5: 1}, false, ""], ["shell2", {5: 2}, false, ""], ["ram", {5: 3}, true, "charge"], ["dome", {5: 3}, false, "dome"], ["spikes1", {8: 1}, false, ""], ["spikes2", {8: 2}, false, ""], ["horns", {8: 3}, true, ""], ["burrs", {8: 3}, false, ""],
		["ball", {5: 2, 4: 2}, false, ""], ["thorn", {3: 2, 8: 2}, false, ""], ["eel", {6: 2, 12: 3}, false, "shock"], ["wide eyes", {0: 3}, false, ""], ["trunk", {11: 3}, false, "blow"], ["warts", {12: 1}, false, ""], ["stink", {12: 2}, false, "stink"], ["poison", {12: 3}, true, "stink"], ["shock", {12: 3}, false, "shock"], ["roar gen4", {}, false, "roar"], ["feelers2", {9: 2}, false, ""], ["fins2", {6: 2}, false, ""], ["wings2", {7: 2}, false, ""]]
	for pack: int in [1, 2]:
		for row: Array in rows:
			if not row[0] in ["plain", "shell2", "ram", "whip", "trunk", "roar gen4", "shock", "skin1", "spikes1", "spikes2", "burrs", "warts", "wide eyes", "jaws2", "ball", "thorn", "eel"]: continue
			var steps := {Kin.LEGS: 1, Kin.MOUTH: 1}
			steps.merge(row[1], true)
			var won := 0
			var lost := 0
			var safe := 0
			var tm := 0.0
			const N := 40
			for n in N:
				var k := kin(steps, row[2])
				if row[3] == "roar": k.generation = 4
				var s := sim_of("f%d" % (n % 5), Kin.TAIL, k, pack, h)
				s._r.seed = n * 77 + 5
				s.hour = 20.0
				s.leader.pos = Vector2(-10, 0)
				for b in s.beasts:
					b.pos = Vector2(-10, 0) + Vector2.from_angle(b.id * 2.4) * 0.5
					b.food = 0.9
				var q := s._add(WildSim.Role.HUNTER, h, Vector2(-10, 0) + Vector2.from_angle(n * 0.7) * 3.2)
				q.mind = WildSim.Mind.RUSH
				q.prey = s.leader.id
				q.mind_t = 8.0
				q.food = 0.2
				var w := WildSim.Wish.new()
				var i := 0
				while i < 1500 and q.alive() and s.leader and s.leader.alive():
					w.act = false
					w.special = false
					var to := q.pos - s.leader.pos
					w.move = to.normalized() if to.length() > 0.9 and to.length() < 5.0 else Vector2.ZERO
					if to.length() < 1.15 and i % 6 == 0: w.act = true
					w.run = false
					w.crouch = false
					if row[0] == "ball" and to.length() < 3.0 and s._can_roll(s.leader):      # rolled at the hunter
						w.move = to.normalized()
						w.run = true
						w.crouch = true
					if row[0] == "thorn" and to.length() > 1.3 and to.length() < 6.0 and i % 6 == 0: w.act = true      # a spike thrown from further off
					if row[3] != "" and to.length() < (2.6 if row[3] in ["blow", "roar"] else 1.7) and i % 12 == 0:
						var list := s.powers(s.leader.kin)
						s.power = list.find(row[3])
						w.special = s.power >= 0
					s.tick(w)
					s.events.clear()
					i += 1
				tm += i / 60.0
				var left := 0
				for b in s.beasts: if b.role == 0 and b.alive(): left += 1
				if not q.alive(): won += 1
				if left == pack: safe += 1
				lost += pack - left
			var share := safe * 100 / N
			var name: String = row[0]
			if pack == 1 and name in ["skin1", "spikes2", "burrs", "warts"]: check(share >= 25 and share <= 60, "%s, a pack of one: nobody lost in %d%% (25 to 60)" % [name, share])
			if pack == 1 and name == "whip": check(share >= 50 and share <= 80, "whip, a pack of one: %d%% (50 to 80)" % share)
			if pack == 1 and name == "shell2": check(share <= 95, "shell, a pack of one: %d%% (at most 95)" % share)
			if pack == 1 and name in ["ball", "thorn", "eel"]: check(share <= 90, "%s, a pack of one: %d%% (a pair at most 90)" % [name, share])
			if pack == 2 and name == "plain": check(share <= 30, "no part, a pack of two: %d%% (at most 30)" % share)
			print("fight pack %d %-10s hunter dead %3d%%  nobody lost %3d%%  lost %.2f  %.0f s" % [pack, row[0], won * 100 / N, safe * 100 / N, float(lost) / N, tm / N])

