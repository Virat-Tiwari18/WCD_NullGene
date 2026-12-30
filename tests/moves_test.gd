extends SceneTree
## The livelier body, checked without a window. Prints PASS or FAIL per check and exits with the number of fails.
##   godot --headless --path . --script res://tests/moves_test.gd

const DT := 1.0 / 60.0
const FEET: Array[String] = ["no legs", "two legs", "four legs", "six legs", "wings", "long tail"]
var _fails := 0
var _steps: Array[int] = []      # limb index of every on_step


func _init() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok: _fails += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


## The six test animals. Used by the picture test too.
static func kin(i: int) -> Flesh:
	var legs: int = [0, 1, 2, 3, 2, 2][i]
	var text := "moves%d" % i
	var d := Design.roll(text, 0)
	for f in Kin.COUNT: d.sprout(f, text)
	d.drop_family(Kin.LEGS)
	for k in legs:
		var u: float = [[0.4], [0.68, 0.14], [0.74, 0.44, 0.12]][legs - 1][k]
		d.parts.append(Design.part(Kin.LEGS, 0, u, Vector3(0.75, -0.62, 0.05), Design.Side.PAIR, 1.0, 1.0, -0.4 if k == 0 else 0.6))
	d.grow_up(1.0)
	var s := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	s[Kin.EYES] = 2
	s[Kin.MOUTH] = 2
	s[Kin.EARS] = 2
	s[Kin.TAIL] = 3 if i == 5 else 1
	if legs > 0: s[Kin.LEGS] = 2
	if i == 4: s[Kin.WINGS] = 3
	return FleshBaker.bake(d, s, 17 + i, FleshBaker.HERD)


func _body(f: Flesh, script: GDScript = null) -> Node3D:
	var b: Node3D = script.new() if script else FleshBody.new()
	root.add_child(b)
	b.setup(f, FleshBody.materials(Looks.roll("moves")))
	b.size = 0.4
	b._seed = 3.0
	b._next_blink = 1e9
	if not script:
		b._idle = 1e9
	return b


func _go(b: Node3D, sec: float, speed := 0.0) -> void:
	for k in roundi(sec / DT):
		b.vel = Vector2(0, -speed)
		b.at += Vector3(0, 0, -speed) * DT
		b.step(DT)


func _poses(b: FleshBody) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in b.skel.get_bone_count(): out.append(b.global_transform * b.skel.get_bone_pose(i))
	return out


func _finite(b: FleshBody) -> bool:
	for t in _poses(b):
		if not (t.origin.is_finite() and t.basis.x.is_finite() and t.basis.y.is_finite() and t.basis.z.is_finite()): return false
	return true


func _feet_at(b: FleshBody) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for q in b._feet: out.append(b.global_transform * b.skel.get_bone_pose(q.l.b[2]).origin)
	return out


## The greatest difference between two bodies: metres for the places, and for the turn of the bones.
func _apart(a: FleshBody, b: FleshBody) -> Vector2:
	var m := Vector2.ZERO
	var x := _poses(a)
	var y := _poses(b)
	for i in x.size():
		m.x = maxf(m.x, x[i].origin.distance_to(y[i].origin))
		m.y = maxf(m.y, maxf(x[i].basis.x.distance_to(y[i].basis.x), x[i].basis.y.distance_to(y[i].basis.y)) / a.size)
	return m


func _run() -> void:
	await process_frame
	var base: GDScript = load("res://.local/tools/A/base.gd") if FileAccess.file_exists("res://.local/tools/A/base.gd") else null
	for i in FEET.size():
		var f := kin(i)
		var name := FEET[i]
		_modes(f, name)
		_events(f, name)
		_steps_check(f, name)
		if i == 4: _wings(f)
		if base: _cost(f, name, base)
	print("%d fails" % _fails)
	quit(_fails)


func _modes(f: Flesh, name: String) -> void:
	var b: FleshBody = _body(f)
	b._idle = 0.5
	var ok := true
	var modes: Array = [["still", 0.0, {}], ["walk", 0.6, {}], ["gallop", 2.6, {}], ["wade", 0.5, {"wade": 1.0}], ["swim", 0.8, {"swim": 1.0}],
		["treading", 0.0, {"swim": 1.0}], ["half", 0.5, {"swim": 0.5, "wade": 0.8}], ["fly", 1.5, {"air": 0.8}], ["glide", 2.0, {"air": 0.8, "glide": 1.0}], ["asleep", 0.0, {"asleep": 1.0}], ["limp", 0.0, {"limp": 1.0}]]
	for m: Array in modes:
		for key: String in ["wade", "swim", "air", "glide", "asleep", "limp"]: b.set(key, m[2].get(key, 0.0))
		for k in roundi(20.0 / DT / 4):
			if k % 97 == 0: b.flinch(Vector2.from_angle(k), 1.0)
			if k % 131 == 0: b.land(4.0)
			if k % 173 == 0: b.shake_off()
			b.yaw += 0.6 * DT * (1.0 if k % 200 < 100 else -1.0)
			_go(b, DT * 4, m[1])
			if k % 10 == 0 and not _finite(b):
				ok = false
				print("  not finite in ", m[0])
				break
	check(ok, "%s: 11 modes of 20 s, every bone pose a number" % name)
	b.free()


func _events(f: Flesh, name: String) -> void:
	var events: Array = [["flinch front", func(x: FleshBody) -> void: x.flinch(Vector2(0, -1))],
		["flinch side", func(x: FleshBody) -> void: x.flinch(Vector2(1, 0))], ["shake", func(x: FleshBody) -> void: x.shake_off()], ["land", func(x: FleshBody) -> void: x.land(6.0)]]
	for what: String in FleshBody.FIDGETS: events.append([what, func(x: FleshBody) -> void: x.fidget(what)])
	var worst := 0.0
	var worst_of := ""
	var rest := Vector2.ZERO
	var rest_of := ""
	var run: Array[String] = []
	for e: Array in events:
		var a: FleshBody = _body(f)
		var c: FleshBody = _body(f)
		_go(a, 3.0)
		_go(c, 3.0)
		var before := _feet_at(a)
		var began := _poses(a)
		(e[1] as Callable).call(a)
		var skip := a._fid_i if a._fid == "scratch" else -1
		var moved := false
		for k in roundi(1.2 / DT):
			_go(a, DT)
			_go(c, DT)
			var now := _feet_at(a)
			for n in now.size():
				if n != skip and now[n].distance_to(before[n]) > worst:
					worst = now[n].distance_to(before[n])
					worst_of = e[0]
			if not moved and _apart(a, c).length() > 0.004: moved = true
		if moved: run.append(e[0])
		var d := _apart(a, c)
		if d.length() > rest.length():
			rest = d
			rest_of = e[0]
		a.free()
		c.free()
	check(worst < 0.01, "%s: planted feet move at most %.4f (%s) in flinch, fidget, shake, landing" % [name, worst, worst_of])
	check(rest.x < 0.01 and rest.y < 0.05, "%s: back at rest after 1.2 s, worst %.4f m and %.3f turn (%s); seen moving: %s" % [name, rest.x, rest.y, rest_of, ", ".join(run)])


func _steps_check(f: Flesh, name: String) -> void:
	for speed: float in [0.6, 2.2]:
		var b: FleshBody = _body(f)
		_go(b, 1.0, speed)
		_steps.clear()
		b.on_step = func(_p: Vector3, i: int, _s: float) -> void: _steps.append(i)
		var cycles := 0.0
		for k in 1200:
			var was: float = b.phase
			_go(b, DT, speed)
			cycles += b.phase - was
		var feet := maxi(b._feet.size(), 1)
		var per := _steps.size() / cycles
		check(absf(per - feet) < 0.15 * feet, "%s at %.1f m/s: %.2f steps a cycle, %d feet" % [name, speed, per, feet])
		_steps.clear()
		b.swim = 1.0
		_go(b, 3.0, speed)
		b.swim = 0.0
		b.air = 1.0
		_go(b, 3.0, speed)
		check(_steps.is_empty(), "%s: no steps in water or in the air (%d)" % [name, _steps.size()])
		b.free()


func _wings(f: Flesh) -> void:
	var b: FleshBody = _body(f)
	b.air = 1.0
	_go(b, 2.0)
	var w: Dictionary = b.flesh.wings[0]
	var inner := Vector2.ZERO
	var outer := Vector2.ZERO
	var n := 1500                     # 25 s at 2.4 beats a second: 60 whole beats
	for k in n:
		_go(b, DT)
		var a0: Basis = b._att_basis(w.u).inverse() * b.skel.get_bone_pose(w.b[0]).basis
		var a1: Basis = b.skel.get_bone_pose(w.b[0]).basis.inverse() * b.skel.get_bone_pose(w.b[1]).basis
		var turn := Vector2.from_angle(-TAU * 2.4 * k * DT)
		inner += turn * atan2(a0.x.y, a0.x.x) * float(w.side)
		outer += turn * atan2(a1.x.y, a1.x.x) * float(w.side)
	var lag := fposmod((inner.angle() - outer.angle()) / TAU, 1.0)
	check(lag > 0.17 and lag < 0.23, "wings: the outer half lags %.3f of a beat, amplitudes %.2f and %.2f rad" % [lag, inner.length() * 2.0 / n, outer.length() * 2.0 / n])
	b.free()


# before and after take turns, step by step, so that a busy machine slows both alike
func _cost(f: Flesh, name: String, base: GDScript) -> void:
	var out: Array[float] = []
	for speed: float in [0.0, 1.0]:
		var both: Array[Node3D] = [_body(f, base), _body(f)]
		var t: Array = [[], []]
		for b in both: _go(b, 1.0, speed)
		for k in 2000:
			for n: int in ([0, 1] if k % 2 == 0 else [1, 0]):
				var b := both[n]
				b.vel = Vector2(0, -speed)
				b.at += Vector3(0, 0, -speed) * DT
				var t0 := Time.get_ticks_usec()
				b.step(DT)
				t[n].append(Time.get_ticks_usec() - t0)
		for n in 2:
			t[n].sort()
			out.append(float(t[n][1000]))
			both[n].free()
	print("COST  %s: standing %.0f -> %.0f us, walking %.0f -> %.0f us" % [name, out[0], out[1], out[2], out[3]])
	check(out[3] <= out[2] * 1.1 + 1.0, "%s: walking costs at most a tenth more" % name)
