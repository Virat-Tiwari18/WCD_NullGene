extends SceneTree
# Is the moulded body a sane mesh, and do skin() and direction_of() undo each other?
const FORMS := {
	"ball": [],
	"long": [Vector4(0, 0.75, 0.36, 1), Vector4(0, 0.25, 0.42, 1), Vector4(0, -0.25, 0.42, 1), Vector4(0.03, -0.75, 0.36, 1)],
	"swan": [Vector4(0.05, 0.45, 0.28, 1), Vector4(0, 0.10, 0.50, 1), Vector4(0.30, -0.40, 0.26, 1), Vector4(0.95, -0.62, 0.30, 1)],
	"tail": [Vector4(0.45, 1.10, 0.13, 1), Vector4(0.0, 0.45, 0.34, 1), Vector4(0, -0.05, 0.50, 1), Vector4(0.05, -0.30, 0.42, 1)],
	"pancake": [Vector4(0, 0.35, 0.26, 1.8), Vector4(0, 0.12, 0.30, 1.9), Vector4(0, -0.12, 0.30, 1.9), Vector4(0, -0.35, 0.26, 1.8)],
	"hump": [Vector4(-0.10, 0.60, 0.30, 1), Vector4(0.35, 0.22, 0.42, 1), Vector4(0.30, -0.22, 0.42, 1), Vector4(-0.12, -0.62, 0.32, 1)],
	"totem": [Vector4(-0.40, 0.04, 0.42, 1), Vector4(0.0, 0.03, 0.40, 1), Vector4(0.42, -0.03, 0.38, 1), Vector4(0.85, -0.08, 0.36, 1)],
}
func _init() -> void:
	var bad := 0
	for lv in [3, 4]:
		var ico := BodyField.icosphere(lv)
		for k in FORMS:
			var b := BodyField.new()
			if FORMS[k].size(): b.ball.assign(FORMS[k])
			var v := PackedVector3Array()
			var err := 0.0
			var t0 := Time.get_ticks_usec()
			for n in ico[0]:
				var q := b.skin(n)
				v.append(q)
				err = maxf(err, absf(b.sdf(q - b.home(n)[1] * b.bumps(n))))
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			# turned-over or needle triangles
			var flipped := 0; var worst := 1.0; var longest := 0.0
			var idx: PackedInt32Array = ico[1]
			for i in range(0, idx.size(), 3):
				var a := v[idx[i]]; var c := v[idx[i + 1]]; var d := v[idx[i + 2]]
				var fn := (d - a).cross(c - a).normalized()
				var g := b.grad((a + c + d) / 3.0)
				worst = minf(worst, fn.dot(g))
				if fn.dot(g) < 0.0: flipped += 1
				longest = maxf(longest, (a - c).length())
			var back := 0.0
			for q in 60:
				var n: Vector3 = ico[0][q * 7 % ico[0].size()]
				if absf(n.z) > 0.97: continue
				back = maxf(back, b.direction_of(b.skin(n)).angle_to(n))
			print("L%d %-8s %5d tris  field error %.4f  turned over %d  worst normal %.2f  longest edge %.2f  round trip %.1f deg  %.0f ms" % [lv, k, idx.size() / 3, err, flipped, worst, longest, rad_to_deg(back), ms])
			if flipped > idx.size() / 300 or err > 0.02: bad += 1
	for k in FORMS:
		var b := BodyField.new()
		if FORMS[k].size(): b.ball.assign(FORMS[k])
		print("form %-8s long, tall, wide = %s" % [k, b.measure()])
	print("BODY ", "ok" if bad == 0 else "BAD %d" % bad)
	quit(bad)
