extends SceneTree
var _t := Tuning.new()
func _init() -> void:
	var usec := 0
	var ticks := 0
	for n in 3:
		var plan := RunPlan.make("perf%d" % n)
		var sim := WildSim.make(plan.island(n, _t), plan.islands[n], [plan.you] as Array[Kin], plan.hunter, plan.grazer, 8, 2.0)
		var w := WildSim.Wish.new()
		for k in 1200:
			while sim.beasts.size() < 20: sim._new_grazer()
			w.move = Vector2.from_angle(k * 0.004)
			var t0 := Time.get_ticks_usec()
			sim.tick(w)
			usec += Time.get_ticks_usec() - t0
			ticks += 1
			sim.events.clear()
			if sim.over != "": break
	var list: Array[Vector2] = []
	for i in 64: list.append(Vector2(i, i * 0.5))
	var best := 1 << 60
	for q in 3:
		var t0 := Time.get_ticks_usec()
		var sum := 0.0
		for i in 100000: sum += _work(list, i)
		best = mini(best, Time.get_ticks_usec() - t0)
	print("tick %.0f us over %d ticks, calibration %d us, ratio %.2f per 1000" % [float(usec) / ticks, ticks, best, float(usec) / ticks / best * 1000.0])
	quit()
func _work(a: Array[Vector2], i: int) -> float:
	var v := a[i & 63] - a[(i * 7) & 63]
	return v.length() + (1.0 if v.x > 0.0 else 0.0)
