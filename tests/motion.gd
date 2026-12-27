extends SceneTree
# feet do not slide, and a pull goes stretch, snap, heal, press, fuse without jumps
func _init() -> void:
	var bad := 0
	# feet: walk 6 m at 1.7 m/s; world speed of every planted foot must be nil
	var feet := PackedVector2Array([Vector2(-0.5, -0.4), Vector2(0.5, -0.4), Vector2(-0.5, 0.45), Vector2(0.5, 0.45)])
	var off := Gait.offsets(feet)
	var reach := Gait.reach_of(0.5, 0.85)
	var phase := 0.0; var z := 0.0; var slide := 0.0; var planted := 0; var frames := 0
	var last := PackedFloat32Array([9, 9, 9, 9])
	while z > -6.0:
		var least := 0
		for i in 4:
			var f := Gait.foot(phase, off[i], reach, 0.16)
			var w := z + feet[i].y + f.z
			if f.y == 0.0:
				least += 1
				if last[i] < 9.0: slide = maxf(slide, absf(w - last[i]))
				last[i] = w
			else: last[i] = 9.0
		planted += least; frames += 1
		z -= 1.7 / 60.0
		phase += 1.7 / 60.0 / Gait.cycle("stride", reach)
	print("stride: offsets %s, worst slide %.5f m a frame, %.1f feet down on average" % [off, slide, float(planted) / frames])
	if slide > 0.001: bad += 1
	# hop: planted while w < .28
	phase = 0.0; z = 0.0; slide = 0.0; var lz := 9.0
	while z > -6.0:
		var b := Gait.body("hop", phase, 1.0, 1.0)
		if fposmod(phase, 1.0) < 0.27:
			if lz < 9.0: slide = maxf(slide, absf(z + b[0].z - lz))
			lz = z + b[0].z
		else: lz = 9.0
		z -= 1.2 / 60.0; phase += 1.2 / 60.0 / Gait.cycle("hop", 0.0)
	print("hop: worst slide on landing %.5f m a frame" % slide)
	if slide > 0.001: bad += 1
	# join
	var j := ClayJoin.new()
	j.anchor = Vector3(0.55, 0, 0); j.out = Vector3.RIGHT; j.rest()
	var prev := Vector4.ZERO; var jump := 0.0; var log_ := []
	var t := 0.0; var snapped := -1.0; var fused := -1.0
	while t < 3.0:
		var d := 0.0
		if t < 0.6: d = t / 0.6 * 0.7
		elif t < 1.2: d = 0.7
		else: d = maxf(0.0, 0.7 - (t - 1.2) / 0.4 * 0.7)
		if t == 0.0: j.take(true)
		if t > 1.7 and j.phase == ClayJoin.Phase.HELD and j.joined: j.let_go(true)
		j.tick(1.0 / 60.0, Vector3(d, 0.1 * d, 0))
		if j.snapped_now: snapped = t
		if j.joined_now: fused = t
		if t > 0.0: jump = maxf(jump, (j.ball - prev).length())
		prev = j.ball
		if int(t * 60) % 12 == 0: log_.append("%.2f:%.3f%s" % [t, j.ball.w, "n" if j.neck_on else ""])
		t += 1.0 / 60.0
	print("join: snapped at %.2f s, fused at %.2f s, biggest step of the collar in one frame %.3f m, ends at %.3f" % [snapped, fused, jump, j.ball.w])
	print("      ", " ".join(log_))
	if snapped < 0.0 or fused < snapped or jump > 0.05 or absf(j.ball.w - j.thick) > 0.003: bad += 1
	j.take(true)
	for k in 200: j.tick(1.0 / 60.0, Vector3(minf(k * 0.02, 0.8), 0, 0)); if k == 60: j.let_go(false)
	print("      dropped: phase %s, collar %.3f" % [ClayJoin.Phase.keys()[j.phase], j.ball.w])
	if j.phase != ClayJoin.Phase.OFF: bad += 1
	print("MOTION ", "ok" if bad == 0 else "BAD %d" % bad)
	quit(bad)
