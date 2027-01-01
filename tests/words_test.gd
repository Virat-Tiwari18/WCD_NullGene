extends SceneTree
## Many random words, long and short: every island has an answer, clay for it, a nest place before the barrier that can be walked to,
## food in reach and no hunter at the nest.
##   godot --headless --path . --script res://tests/words_test.gd -- [first] [many]

func _init() -> void:
	var t := Tuning.new()
	var a := OS.get_cmdline_user_args()
	var from := int(a[0]) if a.size() > 0 else 0
	var many := int(a[1]) if a.size() > 1 else 60
	var bad := {}
	var seen := 0
	var no_home := 0
	for n in many:
		var short := n % 4 == 3
		var plan := RunPlan.make("w%d" % (from + n), [], short)
		for i in plan.length:
			seen += 1
			var s := plan.island(i, t)
			var tag := "w%d%s:%d %s" % [from + n, "s" if short else "", i, Kin.BARRIERS[s.barrier]]
			if plan.you.answers(s.barrier).is_empty(): _add(bad, "no answer", tag)
			for f in plan.you.answers(s.barrier):
				var k := plan.you.copy()
				for fam in Kin.COUNT: k.set_step(fam, 0)
				k.set_step(f, Kin.need(s.barrier, f))
				if k.clay() > int(plan.islands[i].clay): _add(bad, "no clay for the answer", tag)
			var g := AStarGrid2D.new()
			g.region = Rect2i(0, 0, Island.NX, Island.NZ)
			g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
			g.update()
			for j in Island.NZ:
				for x in Island.NX:
					var q := j * Island.NX + x
					var inb := absf(x - Island.HX - s.band_x(j - Island.HZ)) <= Island.BAND_HALF[s.barrier] + 1.2
					g.set_point_solid(Vector2i(x, j), s.coast[q] < 0.8 or s.rock[q] == 1 or (not inb and (s.bog[q] > 0.35 or s.steep[q] > 0.95)))
			var sim := WildSim.make(s, plan.islands[i], [plan.you] as Array[Kin], plan.hunter, plan.grazer, 4, 2.0)
			var home := _c(s.nest)
			g.set_point_solid(home, false)
			var places := 0
			for k in s.sites.size():
				if s.side_of(s.sites[k]) < 0:
					g.set_point_solid(_c(s.sites[k]), false)
					if not g.get_id_path(home, _c(s.sites[k])).is_empty(): places += 1
			if places < 1: _add(bad, "no nest place before the barrier", tag)
			var low := 0
			for k in s.food.size():
				if s.side_of(s.food[k]) < 0 and s.food_kind[k] == 0 and s.food[k].distance_to(s.nest) < 25.0:
					var c := _c(s.food[k])
					g.set_point_solid(c, false)
					if not g.get_id_path(home, c).is_empty(): low += 1
			if low < 4: _add(bad, "fewer than 4 low bushes in reach (%d)" % low, tag)
			sim._index()
			if sim.homes.is_empty(): no_home += 1
			if sim._hunters.size() < int(plan.islands[i].hunters): _add(bad, "hunters short", tag)
			for q in sim._hunters:
				if q.pos.distance_to(s.nest) < 6.0: _add(bad, "a hunter at the nest", tag)
	for k: String in bad: print("FAIL  %s: %d  %s" % [k, bad[k].size(), ", ".join((bad[k] as Array).slice(0, 8))])
	print("%d islands, %d without a hunters' home" % [seen, no_home])
	print("%d fails" % bad.size())
	quit(bad.size())


func _c(p: Vector2) -> Vector2i: return Vector2i(clampi(roundi(p.x + Island.HX), 0, 44), clampi(roundi(p.y + Island.HZ), 0, 32))


func _add(d: Dictionary, k: String, tag: String) -> void: (d.get_or_add(k, []) as Array).append(tag)
