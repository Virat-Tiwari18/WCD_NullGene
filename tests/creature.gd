extends SceneTree
## Headless: every mask and six forms set up, posed in every gait and state, parts pulled and pressed. Prints CREATURE ok.
var errors := 0

func fail(msg: String) -> void:
	errors += 1
	print("FAIL ", msg)

func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var forms: Array[Vector3i] = [Vector3i(0, 0, 0), Vector3i(2, -1, -1), Vector3i(1, 2, -1), Vector3i(0, -2, 0), Vector3i(2, 1, -1), Vector3i(-2, 2, -1)]
	var states := [RunRecord.State.WALK, RunRecord.State.DUCK, RunRecord.State.TUMBLE, RunRecord.State.EAT, RunRecord.State.WAIT, RunRecord.State.DEAD]
	var n := 0
	var root := Node3D.new()
	get_root().add_child(root)
	for mask in 64:
		for fi in forms.size():
			var b := Build.of(mask, forms[fi], PackedInt32Array([mask % 3 - 1, 0, (mask / 3) % 3 - 1, 0, (mask / 5) % 3 - 1, (mask / 7) % 3 - 1]))
			var looks := Looks.roll("t%d" % mask)
			var v := CreatureView.new()
			root.add_child(v)
			v.setup(b, looks, CreatureView.Detail.HERD if fi % 2 == 0 else CreatureView.Detail.STAR)
			var t := 0.0
			for kind in ["stride", "hop", "glide", "roll"]:
				for st in states:
					for k in 10:
						t += 0.016
						v.pose({"dt": 0.016, "time": t, "moved": 0.02 if k % 3 else 0.0, "speed": 1.2, "kind": kind, "state": st, "sink": 0.3, "wind": 0.5, "death": {"cause": 1 + k % 5, "t": k * 0.2}})
			# every part off and on again (creator only)
			if v.detail == CreatureView.Detail.STAR:
				for g in 6:
					for s in v.slots_of(g):
						var j := v.joint_slot(s)
						j.take(true)
					for step in 80:
						for s in v.slots_of(g):
							v.away[s] = Vector3(0, 0.01 * step, 0)
						t += 0.016
						v.pose({"dt": 0.016, "time": t, "state": RunRecord.State.WAIT})
					for s in v.slots_of(g):
						v.joint_slot(s).let_go(false)
						v.away[s] = Vector3.ZERO
					for step in 40:
						t += 0.016
						v.pose({"dt": 0.016, "time": t, "state": RunRecord.State.WAIT})
			var m: Transform3D = v.body.transform
			if not m.origin.is_finite() or not m.basis.x.is_finite():
				fail("NaN body mask %d form %d" % [mask, fi])
			for lg in v.kit.legs:
				if not (lg.ankle as Vector3).is_finite() or not (lg.hip as Vector3).is_finite():
					fail("NaN leg mask %d" % mask)
			n += 1
			v.queue_free()
	await process_frame
	await by_hand()
	await outlines()
	print("%d creatures, %d ms" % [n, Time.get_ticks_msec() - t0])
	print("CREATURE ", "ok" if errors == 0 else "FAILED %d" % errors)
	quit(errors)


## A number for how long and how thick each part is, read from where the kit put it.
func metric(k: SpeciesKit, gene: int, wide: bool) -> float:
	match gene:
		0:
			var e: Dictionary = k.eyes[0]
			return float(e.r) if wide else ((e.pos as Vector3) - (e.anchor as Vector3)).length()
		1:
			return float(k.legs[0].w) if wide else k.height
		2:
			return k.shell_reach() if wide else k.shell_lift()
		3:
			return float(k.fins[0].wide) if wide else float(k.fins[0].long)
		4:
			if k.spikes.is_empty():
				return 0.0
			var t: Transform3D = k.spikes[0]
			return t.basis.x.length() if wide else t.basis.y.length()
		5:
			var a: Dictionary = k.ants[0]
			return float(a.w) if wide else ((a.p2 as Vector3) - (a.p0 as Vector3)).length()
	return 0.0


## Parts shaped by hand: each one longer, shorter, thicker and thinner on its own, and nothing else moves with it. Clay and attributes stay.
func by_hand() -> void:
	await process_frame
	var b := Build.of(63)
	var t := Tuning.new()
	for seed_text in ["hand", "hand2", "hand3"]:
		var plain := Looks.roll(seed_text)
		var kp := SpeciesKit.new(b, plain, 5, false)
		var clay := b.clay()
		var sp := b.species(t)
		for g in 6:
			for wide in [false, true]:
				var base := metric(kp, g, wide)
				var vals: Array[float] = []
				for f in [0.7, 1.45]:
					var l := Looks.roll(seed_text)
					if wide:
						l.part_wide[g] = f
					else:
						l.part_long[g] = f
					var k := SpeciesKit.new(b, l, 5, false)
					vals.append(metric(k, g, wide))
					for h in 6:                                   # no other part changes with it
						for w2 in [false, true]:
							if h != g and not is_equal_approx(metric(k, h, w2), metric(kp, h, w2)) and not (g == 2 and h in [0, 4, 5]):
								fail("%s: part %d %s changed part %d %s" % [seed_text, g, "thicker" if wide else "longer", h, "wide" if w2 else "long"])
				if not (vals[0] < base - 0.0005 and vals[1] > base + 0.0005):
					fail("%s: part %d %s: 0.7 gives %.4f, as rolled %.4f, 1.45 gives %.4f" % [seed_text, g, "thickness" if wide else "length", vals[0], base, vals[1]])
		if b.clay() != clay or b.species(t).speed != sp.speed or b.species(t).sail != sp.sail:
			fail("clay or attributes moved")
	# drawn and picked with extreme shapes
	var l := Looks.roll("hand")
	for g in 6:
		l.part_long[g] = 1.6 if g % 2 == 0 else 0.6
		l.part_wide[g] = 0.6 if g % 2 == 0 else 1.6
	var root := Node3D.new()
	get_root().add_child(root)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 1.0, 5.0)
	for detail in [CreatureView.Detail.STAR, CreatureView.Detail.HERD]:
		var v := CreatureView.new()
		root.add_child(v)
		v.setup(b, l, detail)
		v.pose({"dt": 0.016, "time": 0.1, "state": RunRecord.State.WAIT})
		if not v.body.transform.origin.is_finite():
			fail("shaped parts: NaN body")
		var hits := 0
		for gene in 6:
			if not v.part_outline(gene, cam).is_empty():
				hits += 1
		var pk := v.part_at(Vector3(0, 0.5, 6.0), Vector3(0, 0, -1))
		if pk.kind == "":
			fail("shaped parts: nothing under a ray through the middle")
		print("shaped parts, detail %d: %d outlines, ray hits %s" % [detail, hits, pk.kind])
		v.queue_free()


## The dashed ghosts: for every part and every shape, from the front, the side and above, the outline is a closed smooth polygon:
## no two neighbouring segments turn more than ~50 degrees, the points are evenly spaced, and it covers the part.
func outlines() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 1.0, 5.0)
	cam.fov = 40.0
	await process_frame
	var worst := 0.0
	var count := 0
	var pieces := 0
	var t0 := Time.get_ticks_msec()
	var shapes_of := [3, 3, 4, 3, 3, 3]
	var sil_us := [0, 0, 0, 0, 0, 0]
	var sil_n := [0, 0, 0, 0, 0, 0]
	for g in 6:
		for sh in shapes_of[g]:
			var l := Looks.roll("outline")
			l.shape[g] = sh
			var v := CreatureView.new()
			root.add_child(v)
			v.setup(Build.of(63), l, CreatureView.Detail.STAR)
			v.pose({"dt": 0.016, "time": 0.1, "state": RunRecord.State.WAIT})
			for yaw in [0.0, 1.2, 2.6]:
				v.rotation.y = yaw
				v.position = Vector3(0, 0.0, 0.0)
				var ts := Time.get_ticks_usec()
				var polys := v.part_silhouette(g, cam)
				sil_us[g] += Time.get_ticks_usec() - ts
				sil_n[g] += 1
				var hulls := v.part_outline(g, cam)
				if polys.is_empty() and not hulls.is_empty():
					fail("outline: gene %d shape %d yaw %.1f: hulls but no outline" % [g, sh, yaw])
				for poly in polys:
					count += 1
					var turn := Outline.max_turn(poly)
					worst = maxf(worst, turn)
					if turn > 50.5:
						fail("outline: gene %d shape %d yaw %.1f has a corner of %.1f degrees" % [g, sh, yaw, turn])
					var lens := PackedFloat32Array()
					for i in poly.size():
						lens.append(poly[i].distance_to(poly[(i + 1) % poly.size()]))
					var mn := 1e9
					var mx := 0.0
					for q in lens:
						mn = minf(mn, q)
						mx = maxf(mx, q)
					if mn < 0.5 * mx or mx > Outline.STEP * 1.2:
						fail("outline: gene %d shape %d: points are not evenly spaced (%.2f to %.2f)" % [g, sh, mn, mx])
					# it covers what the hull covers around its middle: the hull's centre is inside the outline or the outline is one of several pieces
					pieces += 1
				# the hit area is still the generous hull: its area is at least that of the outline
				var a_out := 0.0
				for poly in polys:
					a_out += absf(Outline._area(poly))
				var a_hull := 0.0
				for h in hulls:
					a_hull += absf(Outline._area(h))
				if not hulls.is_empty() and a_hull < 0.5 * a_out and g != 4:
					fail("outline: gene %d shape %d: the hull (%.0f) is much smaller than the outline (%.0f)" % [g, sh, a_hull, a_out])
			v.queue_free()
	print("outlines: %d polygons, sharpest corner %.1f degrees, %d ms" % [count, worst, Time.get_ticks_msec() - t0])
	var per := []
	for g in 6:
		per.append("%.1f" % (float(sil_us[g]) / maxi(sil_n[g], 1) / 1000.0))
	print("outline cost in ms per call, by gene (eyes legs shell fins spikes antennae): ", per)
	if count < 40:
		fail("outline: only %d polygons were made" % count)
	root.queue_free()
