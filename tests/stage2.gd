extends SceneTree
# table pieces fit and are closed; a whistle changes nothing before it is blown; how much pointing and whistling helps a doomed starter
func _init() -> void:
	var bad := 0
	for i in 5:
		var a := TableShape.piece(i).surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var e := {}; var vol := 0.0; var up := 0; var tops := 0
		for k in range(0, idx.size(), 3):
			for q in 3:
				var p := idx[k + q]; var r := idx[k + (q + 1) % 3]
				e[Vector2i(p, r)] = e.get(Vector2i(p, r), 0) + 1
			vol -= v[idx[k]].dot(v[idx[k + 1]].cross(v[idx[k + 2]])) / 6.0
		var open := 0
		for k in e: if e[k] != 1 or not e.has(Vector2i(k.y, k.x)): open += 1
		var gap := 0.0
		for q in 21: gap = maxf(gap, TableShape.plan(i, 1.0, q / 20.0).distance_to(TableShape.plan((i + 1) % 5, 0.0, q / 20.0)))
		print("piece %d: %d tris, open or doubled edges %d, volume %.2f, misfit with next %.5f" % [i, idx.size() / 3, open, vol, gap])
		if open or vol <= 0.0 or gap > 0.001: bad += 1
	var t := Tuning.new()
	for i in 5:
		var isl := Campaign.island(i, t)
		var c := Campaign.ISLANDS[i]
		var sp := Species.make(c.starter, Vector3.ZERO, t)
		# same start
		var side := isl.standable(Vector2(-4, 6))
		var plain := Sim.run(isl, sp, t, true, side)
		var cut := mini(plain.ticks, 120)
		var blown := Sim.run(isl, sp, t, true, side, cut)
		var n := cut * 14 * RunRecord.STRIDE
		var same := plain.frames.slice(0, n) == blown.frames.slice(0, n)
		if not same: bad += 1
		# point somewhere, whistle for the piece
		var jobs := []
		for x in [-10, -4, 2, 8, 13]:
			for z in [-12, -6, 0, 6, 12]:
				for w in [80, 160, 260]: jobs.append([Vector2(x, z), w])
		var home := PackedInt32Array(); home.resize(jobs.size())
		var id := WorkerThreadPool.add_group_task(func(k: int) -> void: home[k] = Sim.run(isl, sp, t, false, jobs[k][0], jobs[k][1]).home, jobs.size(), 3)
		WorkerThreadPool.wait_for_group_task_completion(id)
		var top := 0; var over := 0
		for k in home.size():
			if home[k] > home[top]: top = k
			if home[k] >= 7: over += 1
		print("island %d: same until the whistle %s; pointed aside %d wait, %d dead; starter with 75 point-and-whistle plans: best %d home %s, %d of 75 win" % [i + 1, same, plain.rest, 14 - plain.rest - plain.home, home[top], jobs[top], over])
	print("STAGE2 ", "ok" if bad == 0 else "BAD %d" % bad)
	quit(bad)
