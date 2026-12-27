extends SceneTree
## Headless: every mask and six forms set up, posed in every gait and state, parts pulled and pressed. Prints CREATURE ok.
var errors := 0

func fail(msg: String) -> void:
	errors += 1
	print("FAIL ", msg)

func _init() -> void:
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
	print("%d creatures, %d ms" % [n, Time.get_ticks_msec() - t0])
	print("CREATURE ", "ok" if errors == 0 else "FAILED %d" % errors)
	quit(errors)
