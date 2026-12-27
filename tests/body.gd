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
	bad += _bumps()
	print("BODY ", "ok" if bad == 0 else "BAD %d" % bad)
	quit(bad)


## The body as it was before bumps existed, written out again: with none the field must be this, to the last digit.
func _plain(b: BodyField, p: Vector3) -> float:
	return BodyField.smin(BodyField.smin(BodyField._link(p, b.ball[0], b.ball[1]), BodyField._link(p, b.ball[1], b.ball[2]), BodyField.K), BodyField._link(p, b.ball[2], b.ball[3]), BodyField.K)


func _bumps() -> int:
	var bad := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ico := BodyField.icosphere(4)
	for k in FORMS:
		var b := BodyField.new()
		if FORMS[k].size(): b.ball.assign(FORMS[k])
		b.set_bumps([])
		var off := 0.0
		for i in 400:
			var p := Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
			off = maxf(off, absf(b.sdf(p) - _plain(b, p)))
		var same := 0.0
		for i in 120:
			var n: Vector3 = ico[0][i * 17 % ico[0].size()]
			same = maxf(same, b.skin(n).distance_to(b.skin_plain(n)))
		print("no bumps %-8s sdf differs by %.9f, skin by %.9f" % [k, off, same])
		if off != 0.0 or same != 0.0: bad += 1
		# six bumps: mirrored, the form is not touched, the skin is still the zero of the field
		var before := b.measure()
		var list: Array = []
		for q in [Vector3(0.6, 0.5, -0.5), Vector3(0.0, 1.0, 0.1), Vector3(0.9, -0.1, 0.4), Vector3(0.0, 0.2, -1.0), Vector3(0.7, -0.6, 0.0), Vector3(0.4, 0.8, 0.5)]:
			list.append(Looks.clean_bump(q, 0.3, 0.14, Vector2(0.2, -0.3)))
		b.set_bumps(list)
		var sym := 0.0
		for i in 300:
			var p := Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
			sym = maxf(sym, absf(b.sdf(p) - b.sdf(Vector3(-p.x, p.y, p.z))))
		var err := 0.0
		var loose := 0
		var flipped := 0
		var v := PackedVector3Array()
		for n in ico[0]:
			var s := b.skin(n)
			v.append(s)
			var e := absf(b.sdf(s - b.home(n)[1] * b.bumps(n)))
			err = maxf(err, e)
			if e > 0.01: loose += 1
		var idx: PackedInt32Array = ico[1]
		for i in range(0, idx.size(), 3):
			var a := v[idx[i]]; var c := v[idx[i + 1]]; var d := v[idx[i + 2]]
			if (d - a).cross(c - a).normalized().dot(b.grad((a + c + d) / 3.0)) < 0.0: flipped += 1
		var back := 0.0
		for q in 60:
			var n: Vector3 = ico[0][q * 7 % ico[0].size()]
			if absf(n.z) > 0.97: continue
			back = maxf(back, b.direction_of(b.skin(n)).angle_to(n))
		var tips_in := 0
		for i in 6:
			var t := Vector3(b.bump_b[i].x, b.bump_b[i].y, b.bump_b[i].z)
			if b.sdf(t) < 0.0 and b.sdf(Vector3(-t.x, t.y, t.z)) < 0.0: tips_in += 1
		var hits := 0
		for i in 6:
			var t := Vector3(b.bump_b[i].x, b.bump_b[i].y, b.bump_b[i].z) + Vector3(b.bump_b[i].x, b.bump_b[i].y, b.bump_b[i].z).normalized() * 0.0
			var from := t + Vector3(0.4, 0.6, -0.5)
			var h := b.hit(from, (t - from).normalized())
			if h.is_finite() and absf(b.sdf(h)) < 0.01: hits += 1
		print("six bumps %-8s mirrored to %.7f, field error %.4f (%d of %d points over 1 cm), turned over %d of %d, round trip %.1f deg, tips inside %d, rays landed %d, form %s" % [k, sym, err, loose, ico[0].size(), flipped, idx.size() / 3, rad_to_deg(back), tips_in, hits, str(b.measure() == before)])
		if sym > 1e-5 or err > 0.05 or loose > ico[0].size() / 50 or flipped > idx.size() / 60 or tips_in < 6 or hits < 6 or b.measure() != before: bad += 1
		# one bump comes, moves and goes
		var one := Looks.clean_bump(Vector3(0.6, 0.5, -0.5), 0.1, 0.14, Vector2.ZERO)
		b.set_bumps([one])
		var t1 := Vector3(b.bump_b[0].x, b.bump_b[0].y, b.bump_b[0].z)
		one.out = 0.4
		b.set_bumps([one])
		var t2 := Vector3(b.bump_b[0].x, b.bump_b[0].y, b.bump_b[0].z)
		b.set_bumps([])
		var gone := b.bump_a[0].w == 0.0 and b.sdf(t2) > 0.0
		print("one bump %-8s tip %s -> %s, off again: %s" % [k, t1, t2, str(gone)])
		if t1.distance_to(t2) < 0.2 or not gone: bad += 1
	return bad
