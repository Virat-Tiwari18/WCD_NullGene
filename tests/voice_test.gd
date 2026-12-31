extends SceneTree
## Voices and sounds, checked in numbers because nobody can hear them here: every word for twelve species (length, peak, silence, attack,
## brightness, how different two species are), every sound file, and WildSound fed with every event.
##   godot --headless --path . --script res://tests/voice_test.gd
## Writes the voices as wav to .local/shots/sound/. Exits with the number of fails.

const OUT := "res://.local/shots/sound/"
const N := 2048


## Stands in for WildView.
class Stand extends Node3D:
	var sim: WildSim
	func ground_at(p: Vector2) -> float: return sim.ground(p)
	func body_of(_id: int) -> Object: return null


var _fails := 0
var _sound: WildSound
var _sim: WildSim
var _frame := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_voices()
	_files()
	_start_world()


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok: _fails += 1


# --------------------------------------------------------------------- the twelve

func _species() -> Array[Kin]:
	var out: Array[Kin] = []
	for i in 12:
		var k := Kin.roll("voice%d" % i)
		if i == 4 or i == 10:                                # grown-up shapes with a long neck
			var parts := k.design.parts
			k.design = Design.roll("voice%d" % i, 2)
			k.design.spine = k.design.target.duplicate()
			k.design.parts = parts
		var fat: float = [0.6, 0.75, 0.85, 1.0, 1.0, 1.1, 1.2, 1.3, 1.45, 0.7, 0.95, 1.6][i]
		for j in k.design.spine.size():
			var q := k.design.spine[j]
			q.z = clampf(q.z * fat, Design.R_MIN, Design.R_MAX)
			k.design.spine[j] = q
		k.set_step(Kin.MOUTH, i % 4)
		if i % 4 == 3 and i > 6: k.branch |= 1 << Kin.MOUTH
		if i == 5 or i == 8: k.set_step(Kin.NOSE, 3)          # a trunk
		k.grow()
		out.append(k)
	return out


func _samples(s: AudioStreamWAV) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(s.data.size() / 2)
	for i in out.size(): out[i] = s.data.decode_s16(i * 2) / 32768.0
	return out


func _peak(x: PackedFloat32Array) -> float:
	var p := 0.0
	for v in x: p = maxf(p, absf(v))
	return p


func _rms(x: PackedFloat32Array) -> float:
	var s := 0.0
	for v in x: s += v * v
	return sqrt(s / maxi(x.size(), 1))


## Seconds until the loudness (over 5 ms) first reaches half of its most.
func _attack(x: PackedFloat32Array, rate: int) -> float:
	var w := rate / 200
	var env := PackedFloat32Array()
	var most := 0.0
	for at in range(0, x.size() - w, w):
		var e := _rms(x.slice(at, at + w))
		env.append(e)
		most = maxf(most, e)
	for i in env.size():
		if env[i] >= most * 0.5: return float(i + 1) * w / rate
	return 0.0


## Power of every frequency, averaged over windows.
func _spectrum(x: PackedFloat32Array) -> PackedFloat32Array:
	var sum := PackedFloat32Array()
	sum.resize(N / 2)
	for at in range(0, maxi(x.size() - N / 2, 1), N / 2):
		var re := PackedFloat32Array()
		var im := PackedFloat32Array()
		re.resize(N)
		im.resize(N)
		for i in mini(N, x.size() - at): re[i] = x[at + i] * (0.5 - 0.5 * cos(TAU * i / (N - 1)))
		_fft(re, im)
		for i in N / 2: sum[i] += re[i] * re[i] + im[i] * im[i]
	return sum


func _fft(re: PackedFloat32Array, im: PackedFloat32Array) -> void:
	var j := 0
	for i in range(1, N):
		var bit := N >> 1
		while j & bit:
			j ^= bit
			bit >>= 1
		j |= bit
		if i < j:
			var a := re[i]
			re[i] = re[j]
			re[j] = a
	var ln := 2
	while ln <= N:
		var ang := -TAU / ln
		for k in ln / 2:
			var wr := cos(ang * k)
			var wi := sin(ang * k)
			for i in range(k, N, ln):
				var h := i + ln / 2
				var vr := re[h] * wr - im[h] * wi
				var vi := re[h] * wi + im[h] * wr
				re[h] = re[i] - vr
				im[h] = im[i] - vi
				re[i] += vr
				im[i] += vi
		ln *= 2


func _above(spec: PackedFloat32Array, hz: float) -> float:
	var all := 0.0
	var high := 0.0
	for i in spec.size():
		all += spec[i]
		if i * float(Voice.RATE) / N > hz: high += spec[i]
	return high / maxf(all, 1e-12)


## 20 bands, a third of an octave each from 90 Hz, in dB under the loudest (no lower than -40).
func _bands(spec: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(20)
	for i in spec.size():
		var hz := i * float(Voice.RATE) / N
		if hz < 90.0: continue
		var b := int(log(hz / 90.0) / log(2.0) * 3.0)
		if b < 20: out[b] += spec[i]
	var most := 1e-12
	for v in out: most = maxf(most, v)
	for i in 20: out[i] = maxf(10.0 * log(maxf(out[i], 1e-12) / most) / log(10.0), -40.0)
	return out


func _voices() -> void:
	var all := _species()
	var worst := {"short": 9.0, "long": 0.0, "peak": 0.0, "quiet": 9.0, "attack": 9.0, "high": 0.0}
	var bands: Array[PackedFloat32Array] = []
	var lengths: Array[String] = []
	var took := 0
	for i in all.size():
		var k := all[i]
		var row: Array[float] = []
		for w in Voice.WORDS:
			var t0 := Time.get_ticks_msec()
			var s := Voice.make(k, w)
			took = maxi(took, Time.get_ticks_msec() - t0)
			s.save_to_wav(OUT + "%02d_%s.wav" % [i, w])
			var x := _samples(s)
			var seconds := float(x.size()) / s.mix_rate
			row.append(seconds)
			worst.short = minf(worst.short, seconds)
			worst.long = maxf(worst.long, seconds)
			worst.peak = maxf(worst.peak, _peak(x))
			worst.quiet = minf(worst.quiet, _rms(x))
			worst.attack = minf(worst.attack, _attack(x, s.mix_rate))
			var spec := _spectrum(x)
			worst.high = maxf(worst.high, _above(spec, 5000.0))
			if w == "call": bands.append(_bands(spec))
		var tr := Voice.traits(k)
		lengths.append("%2d  %-10s %4.0f Hz  bulk %.2f  neck %.1f  open %.1f  %s%s| %s" % [i, k.name, Voice.pitch(k), k.bulk, tr.neck, tr.open,
			"trunk " if tr.nasal else "", ["", "teeth ", "fangs "][int(tr.teeth)],
			" ".join(row.map(func(v: float) -> String: return "%.2f" % v))])
	Voice.hoot().save_to_wav(OUT + "hoot.wav")
	print("\n id  name      base pitch  body                  | seconds: %s" % " ".join(Voice.WORDS))
	for line in lengths: print(line)
	print("")
	_check(worst.short >= 0.15 and worst.long <= 0.9, "length %.2f to %.2f s" % [worst.short, worst.long])
	_check(worst.peak < 0.9, "highest peak %.2f" % worst.peak)
	_check(worst.quiet > 0.02, "quietest word rms %.3f" % worst.quiet)
	_check(worst.attack >= 0.008, "hardest attack %.0f ms to half loudness" % (worst.attack * 1000.0))
	_check(worst.high < 0.01, "most power above 5 kHz %.2f %%" % (worst.high * 100.0))
	print("      slowest word %d ms to make (it happens on a worker)" % took)
	var near := 999.0
	var pair := ""
	var mean := 0.0
	var count := 0
	for i in 12:
		for j in range(i + 1, 12):
			var d := 0.0
			for b in 20: d += pow(bands[i][b] - bands[j][b], 2.0)
			d = sqrt(d / 20.0)
			mean += d
			count += 1
			if d < near:
				near = d
				pair = "%d and %d" % [i, j]
	_check(near > 3.0, "two calls differ by %.1f dB a band on average, the most alike (%s) by %.1f" % [mean / count, pair, near])
	var light := Voice.pitch(all[0])
	var heavy := Voice.pitch(all[11])
	_check(light > heavy * 1.8, "small body %.0f Hz, heavy body %.0f Hz" % [light, heavy])
	_check(float(Voice.traits(all[4]).neck) > 0.4, "a long neck is heard: wobble %.1f" % Voice.traits(all[4]).neck)
	_check(Voice.make(all[0], "call") == Voice.make(all[0], "call"), "cached")
	var other := all[4].copy()
	other.set_step(Kin.MOUTH, 3)
	other.grow()
	_check(Voice.make(other, "call").data != Voice.make(all[4], "call").data, "a new mouth changes the voice")


# --------------------------------------------------------------------- the files

func _files() -> void:
	var dir := "res://assets/audio/wild/"
	var bad: Array[String] = []
	var n := 0
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".wav"): continue
		n += 1
		var x := _samples(AudioStreamWAV.load_from_file(dir + f))
		if _peak(x) >= 0.9 or _rms(x) < 0.015 or load(dir + f) == null: bad.append(f)
	_check(n >= 26 and bad.is_empty(), "%d sound files, none silent or clipped %s" % [n, str(bad) if not bad.is_empty() else ""])


# --------------------------------------------------------------------- the island

func _start_world() -> void:
	var t := Tuning.new()
	var plan := RunPlan.make("voice")
	var kins: Array[Kin] = [plan.you]
	_sim = WildSim.make(plan.island(0, t), plan.islands[0], kins, plan.hunter, plan.grazer, 5, 6.0)
	var stand := Stand.new()
	stand.sim = _sim
	root.add_child(stand)
	_sound = WildSound.new()
	root.add_child(_sound)
	_sound.setup(_sim, stand)
	Voice.flush()


## Every event once, with the things the rules put in it.
func _events() -> Array:
	var a := _sim.leader.id
	var b := _sim.beasts[1].id
	var p := _sim.leader.pos
	var E := WildSim.Ev
	return [[E.BITE, a, b, false], [E.DIED, b, "bite"], [E.ATE, a, p, 0], [E.HEART, b], [E.JUMP, a], [E.LAND, a, 4.0], [E.POUNCE, a], [E.CALL, a],
		[E.ROAR, a], [E.HEAT, a], [E.LASH, a], [E.CHARGE, a], [E.DOME, a], [E.DASH, a], [E.LURE, a], [E.WARN, "bird", 2.0, -1], [E.GUST], [E.BIRD, p],
		[E.TOOK, b, true], [E.MISSING, Kin.LEGS], [E.FAILED, p, "x"], [E.NEST, p], [E.EGGS, p, 3], [E.BORN, b], [E.GREW, b], [E.LEADER, a, "grew"],
		[E.CHEW, p, 0], [E.GAP, p, 0], [E.FIND, p, 0], [E.WIN, p], [E.OVER], [E.SPLASH, p], [E.SNAP, 0, p], [E.FELL, a, p], [E.TIRED, a], [E.BRED],
		[E.NIGHT, true], [E.GONE, 1], [E.GRAB, a, 0], [E.DROP, a], [E.THROW, a], [E.HIT, p], [E.BLOCKED, "tool"], [E.OLD, b], [E.MEAT, p], [E.BURN, a],
		[E.GASP, a], [E.ECHO, a], [E.BLOW, a], [E.STINK, a, p], [E.SHOCK, a], [E.POISON, b], [E.WADE, a], [E.SWIM, a], [E.ASHORE, a, p, p],
		[E.FISH, 2, p], [E.EATEN, b, p], [E.GROWL, b, a], [E.RAIN, true], [E.DEEP, a],
		[E.SKIM, a, p], [E.ROLL, a], [E.DIG, a, p], [E.DUG, a, p], [E.PLUCK, a], [E.EEL, a, p], [E.FOOL, a, p], [E.TEETER, a, p]]


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		var events := _events()
		_check(events.size() == WildSim.Ev.size(), "%d of %d events covered" % [events.size(), WildSim.Ev.size()])
		for e: Array in events:
			_sound.take([e])
			_sound.step(0.5)
			# all at once would fill the pool, and the lesser sounds would rightly be dropped
			for p in _sound.get_children():
				if p is AudioStreamPlayer3D: (p as AudioStreamPlayer3D).stop()
	# then an island lived on for a while: walking, a gust, the night
	if _frame > 2 and _frame < 1800:
		var w := WildSim.Wish.new()
		w.move = Vector2.from_angle(_frame * 0.004)
		w.call = _frame % 300 == 0
		_sim.tick(w)
		_sim.gust = 0.8 if _frame % 600 < 200 else 0.0
		if _frame == 900: _sim.time = 135.0                  # into the night
		var events := _sim.events.duplicate()
		_sim.events.clear()
		_sound.take(events)
		_sound.step(WildSim.DT)
	if _frame == 1800:
		var names := _sound.played.keys()
		names.sort()
		print("played: %s" % ", ".join(names.map(func(n: String) -> String: return "%s %d" % [n, _sound.played[n]])))
		var missing: Array[String] = []
		for n: String in ["call", "answer", "die", "hurt", "born", "roar", "sfx_step", "note", "hoot", "bird", "nest", "egg", "win"]:
			if not _sound.played.has(n): missing.append(n)
		_check(missing.is_empty(), "the island makes its sounds %s" % ("" if missing.is_empty() else "but not " + str(missing)))
		_sound.set_table(true)
		_sound.step(5.0)
		_sound.queue_free()
	if _frame < 1810: return false
	print("\n%d fails" % _fails)
	quit(_fails)
	return true
