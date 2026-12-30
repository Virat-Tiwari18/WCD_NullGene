class_name Voice
extends RefCounted
## Silly voices made from the body, by synthesis. A heavy body speaks low, a long neck wobbles, a big mouth opens the vowels, a trunk is nasal
## and teeth click. The seed rolls the accent: the syllables and their melody, the same for every generation of a species.
## Voice.make(kin, "call") gives the sound (cached by what the body is and the word). Voice.warm(kin) bakes all words on a worker thread.
## Voice.ready(kin, word) never waits: null until it is baked. Call Voice.flush() before quitting.

const RATE := 22050
const WORDS: Array[String] = ["call", "answer", "eat", "hurt", "die", "born", "roar", "happy", "pounce", "gasp", "sing"]
const TABLE := 512
const CUT := 4500.0                  # nothing above this, so it is never shrill
## first and second formant of a, e, i, o, u and a closed m
const VOWELS: Array[Vector2] = [Vector2(800, 1200), Vector2(500, 1800), Vector2(350, 2200), Vector2(480, 900), Vector2(340, 800), Vector2(270, 950)]
const HUM := 5
## seconds, pitch factor, root mean square of the loud part
const SHAPE: Dictionary = {
	"call": [0.62, 1.0, 0.20], "answer": [0.40, 1.06, 0.17], "eat": [0.38, 0.92, 0.10], "hurt": [0.24, 1.35, 0.21], "die": [0.85, 0.95, 0.16],
	"born": [0.36, 1.25, 0.15], "roar": [0.82, 0.60, 0.25], "happy": [0.60, 1.12, 0.18], "pounce": [0.19, 1.05, 0.18], "gasp": [0.32, 1.1, 0.10], "sing": [0.88, 1.0, 0.18],
}

static var _cache := {}              # key -> AudioStreamWAV
static var _queued := {}             # body key -> true while or after a worker bakes it
static var _tasks: Array[int] = []
static var _lock := Mutex.new()
static var _sine := PackedFloat32Array()


## What the body does to the voice. Plain numbers, so a worker never touches the Kin.
static func traits(kin: Kin) -> Dictionary:
	var d := kin.design
	var thick := 0.0
	for q in d.spine: thick = maxf(thick, q.z)
	# the neck: thin balls between the head and the belly
	var neck := 0.0
	for i in range(d.spine.size() - 2, 0, -1):
		if d.spine[i].z > thick * 0.8: break
		var here := Vector2(d.spine[i].x, d.spine[i].y)
		neck += (here.distance_to(Vector2(d.spine[i - 1].x, d.spine[i - 1].y)) + here.distance_to(Vector2(d.spine[i + 1].x, d.spine[i + 1].y))) * 0.5
	var mouth := 0.0
	for p in d.parts:
		if int(p.f) == Kin.MOUTH:
			mouth = float(p.l) * float(p.t) - 1.0
			break
	var steps := kin.step(Kin.MOUTH)
	return {
		"seed": kin.seed_text,
		"f0": snappedf(pitch(kin), 2.0),
		"neck": snappedf(clampf(neck / 0.7, 0.0, 1.0), 0.1),
		"open": snappedf(clampf(0.25 + 0.2 * steps + 0.35 * mouth, 0.0, 1.0), 0.1),
		"nasal": kin.has(Kin.NOSE, false),
		"teeth": 0 if steps == 0 else (2 if kin.has(Kin.MOUTH, true) else 1),
	}


## The base pitch in Hz: it falls as the body gets heavier. The seed moves it a little.
static func pitch(kin: Kin) -> float:
	var r := Island.stream(kin.seed_text, "pitch")
	return clampf(285.0 * pow(kin.bulk, -1.2) * pow(2.0, r.randf_range(-0.3, 0.3)), 90.0, 700.0)


static func _key(tr: Dictionary) -> String:
	return "%s|%d|%d|%d|%d|%d" % [tr.seed, int(tr.f0), int(float(tr.neck) * 10.0 + 0.5), int(float(tr.open) * 10.0 + 0.5), int(tr.nasal), int(tr.teeth)]


static func make(kin: Kin, word: String) -> AudioStreamWAV:
	var tr := traits(kin)
	return _fetch(tr, _key(tr), word)


static func ready(kin: Kin, word: String) -> AudioStreamWAV:
	var key := _key(traits(kin)) + ":" + word
	_lock.lock()
	var s: AudioStreamWAV = _cache.get(key, null)
	_lock.unlock()
	return s


static func warm(kin: Kin) -> void:
	var tr := traits(kin)
	var key := _key(tr)
	if _queued.has(key): return
	_queued[key] = true
	_table_up()
	_tasks.append(WorkerThreadPool.add_task(_bake.bind(tr, key), false, "voices"))


## Waits for every worker. Call it before the game quits.
static func flush() -> void:
	for id in _tasks: WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()


static func _bake(tr: Dictionary, key: String) -> void:
	for w in WORDS: _fetch(tr, key, w)


static func _fetch(tr: Dictionary, key: String, word: String) -> AudioStreamWAV:
	var full := key + ":" + word
	_lock.lock()
	var s: AudioStreamWAV = _cache.get(full, null)
	_lock.unlock()
	if s: return s
	_table_up()
	s = _wav(_say(tr, word))
	_lock.lock()
	_cache[full] = s
	_lock.unlock()
	return s


## The one owl of the night: two soft low hoots.
static func hoot() -> AudioStreamWAV:
	_lock.lock()
	var s: AudioStreamWAV = _cache.get("hoot", null)
	_lock.unlock()
	if s: return s
	_table_up()
	var out := PackedFloat32Array()
	out.resize(int(RATE * 0.9))
	var r := Island.stream("owl", "hoot")
	_syllable(out, r, 0.02, 0.22, 392.0, 370.0, 4, 3, {"tilt": 2.6, "breath": 0.05, "vib": 0.008, "rate": 5.0})
	_syllable(out, r, 0.34, 0.50, 349.0, 311.0, 4, 3, {"tilt": 2.6, "breath": 0.05, "vib": 0.015, "rate": 5.0})
	_finish(out, 0.14)
	s = _wav(out)
	_lock.lock()
	_cache["hoot"] = s
	_lock.unlock()
	return s


static func _table_up() -> void:
	_lock.lock()
	if _sine.is_empty():
		var t := PackedFloat32Array()
		t.resize(TABLE)
		for i in TABLE: t[i] = sin(TAU * i / TABLE)
		_sine = t
	_lock.unlock()


static func _wav(x: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(x.size() * 2)
	for i in x.size(): bytes.encode_s16(i * 2, roundi(clampf(x[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = bytes
	return s


## The accent of a species: 2 to 4 syllables, each {semi, long, a, b, glide}.
static func _motif(text: String) -> Array[Dictionary]:
	var r := Island.stream(text, "voice")
	var out: Array[Dictionary] = []
	var semi := 0
	for i in r.randi_range(2, 4):
		if i > 0: semi = clampi(semi + [-5, -4, -2, 2, 3, 4, 5, 7][r.randi_range(0, 7)], -6, 9)
		out.append({"semi": semi, "long": r.randf_range(0.6, 1.7), "a": r.randi_range(0, 4), "b": r.randi_range(0, 4), "glide": r.randf_range(-3.0, 3.0)})
	return out


static func _say(tr: Dictionary, word: String) -> PackedFloat32Array:
	var shape: Array = SHAPE[word]
	var motif := _motif(tr.seed)
	var r := Island.stream(tr.seed, "say:" + word)
	var accent := Island.stream(tr.seed, "accent")
	var tilt := accent.randf_range(1.1, 2.0)
	var breathy := accent.randf_range(0.02, 0.12)
	var gap := accent.randf_range(0.02, 0.07)
	var f0: float = float(tr.f0) * float(shape[1])
	var seconds: float = float(shape[0]) * clampf(pow(285.0 / float(tr.f0), 0.12), 0.88, 1.12) * accent.randf_range(0.93, 1.07)
	seconds = clampf(seconds, 0.16, 0.89)
	var out := PackedFloat32Array()
	out.resize(int(RATE * seconds))
	var o := {"tilt": tilt, "breath": breathy, "vib": 0.012 + 0.085 * float(tr.neck), "rate": 8.0 - 2.5 * float(tr.neck), "open": float(tr.open), "nasal": bool(tr.nasal), "teeth": int(tr.teeth), "growl": 0.0}
	# the syllables: [semitones at the start, semitones at the end, how long, vowel, vowel]
	var list: Array = []
	match word:
		"call":
			for q in motif: list.append([q.semi, q.semi + q.glide, q.long, q.a, q.b])
		"answer":
			for i in range(motif.size() - 1, motif.size() - 3, -1): list.append([motif[i].semi - 2, motif[i].semi - 2 - motif[i].glide, motif[i].long * 0.8, motif[i].b, motif[i].a])
		"eat":
			for i in r.randi_range(2, 3): list.append([-2 + 2 * (i % 2), -4 + 2 * (i % 2), 1.0, HUM, motif[0].a])
			o.breath = 0.02
		"hurt":
			list.append([4, -4, 1.0, 0 if motif[0].a == 4 else motif[0].a, 2])
		"die":
			list.append([3, -1, 0.4, motif[0].a, motif[0].a])
			list.append([0, -13, 1.0, motif[0].a, 4])
			o.vib = 0.03 + 0.09 * float(tr.neck)
			o.rate = 4.5
			o.breath = 0.2
		"born":
			list.append([0, 4, 0.8, 2, motif[0].a])
			list.append([3, 9, 1.0, 2, motif[0].b])
		"roar":
			list.append([-1, 2, 0.35, 3, 0])
			list.append([2, -6, 1.0, 0, 3])
			o.tilt = 0.8
			o.breath = 0.35
			o.growl = accent.randf_range(26.0, 40.0)
		"happy":
			var n := maxi(motif.size(), 3)
			for i in n: list.append([motif[i % motif.size()].semi + 2 * i, motif[i % motif.size()].semi + 2 * i + 3, 1.0 if i < n - 1 else 1.6, motif[i % motif.size()].a, 1])
		"pounce":
			list.append([-4, 5, 1.0, 4, 0])
		"gasp":
			list.append([-2, 7, 1.0, motif[0].a, 2])
			o.breath = 1.7
		"sing":
			for q in motif: list.append([q.semi, q.semi, q.long + 0.3, q.a, q.a])
			list.append([motif[0].semi, motif[0].semi - 1, 2.0, motif[0].a, motif[0].b])
			o.vib = 0.03 + 0.06 * float(tr.neck)
			o.rate = 5.5
			o.breath = breathy * 0.5
	var total := 0.0
	for q in list: total += float(q[2])
	var holes := gap if word != "die" and word != "roar" else 0.0
	var room := seconds - holes * (list.size() - 1) - 0.01
	var at := 0.004
	for q in list:
		var long := room * float(q[2]) / total
		var jig := pow(2.0, r.randf_range(-0.25, 0.25) / 12.0)
		_syllable(out, r, at, long, f0 * jig * pow(2.0, float(q[0]) / 12.0), f0 * jig * pow(2.0, float(q[1]) / 12.0), int(q[3]), int(q[4]), o)
		at += long + holes
	_finish(out, float(shape[2]))
	return out


## One period of a voice at this pitch saying this vowel.
static func _period(f: float, vowel: int, o: Dictionary) -> PackedFloat32Array:
	var v := VOWELS[vowel]
	var size := clampf(pow(f / 300.0, 0.2), 0.82, 1.18)
	var open: float = o.get("open", 0.4)
	var f1 := v.x * size * (0.82 + 0.45 * open)
	var f2 := v.y * size
	var t := PackedFloat32Array()
	t.resize(TABLE)
	var power := 0.0
	for h in range(1, clampi(int(CUT / f), 1, 32) + 1):
		var hz := h * f
		var a := 0.10 + 1.0 / (1.0 + pow((hz - f1) / 110.0, 2.0)) + (0.35 + 0.45 * open) / (1.0 + pow((hz - f2) / 160.0, 2.0))
		if vowel == HUM: a *= 1.0 / (1.0 + pow(hz / 700.0, 2.0))
		if o.get("nasal", false):
			a += 1.4 / (1.0 + pow((hz - 1050.0) / 130.0, 2.0))
			a *= 1.0 - 0.8 / (1.0 + pow((hz - 620.0) / 170.0, 2.0))
		a *= pow(h, -float(o.tilt) * 0.6)
		power += a * a * 0.5
		for i in TABLE: t[i] += a * _sine[(h * i) & (TABLE - 1)]
	var k := 1.0 / sqrt(maxf(power, 1e-6))
	for i in TABLE: t[i] *= k
	return t


static func _syllable(out: PackedFloat32Array, r: RandomNumberGenerator, at: float, long: float, from: float, to: float, va: int, vb: int, o: Dictionary) -> void:
	var start := int(at * RATE)
	var n := mini(int(long * RATE), out.size() - start)
	if n < 32: return
	var mid := sqrt(from * to)
	var one := _period(mid, va, o)
	var two := one if va == vb else _period(mid, vb, o)
	var attack := mini(int(0.022 * RATE), n / 3)
	var release := int(n * 0.4)
	var breath: float = o.breath
	var growl: float = o.get("growl", 0.0)
	var vib: float = o.vib
	var rate: float = o.rate
	var phase := 0.0
	var low := 0.0
	var lower := 0.0
	var air := clampf(TAU * (500.0 + mid * 2.0) / RATE, 0.05, 0.8)
	for i in n:
		var u := float(i) / n
		var f := lerpf(from, to, u * u * (3.0 - 2.0 * u)) * (1.0 + vib * sin(TAU * rate * i / RATE))
		phase = fposmod(phase + f * TABLE / RATE, float(TABLE))
		var j := int(phase)
		var frac := phase - j
		var j2 := (j + 1) & (TABLE - 1)
		var a := lerpf(one[j], one[j2], frac)
		var b := lerpf(two[j], two[j2], frac)
		var s := lerpf(a, b, clampf(u * 1.6 - 0.2, 0.0, 1.0))
		low += air * (r.randf_range(-1.0, 1.0) - low)
		lower += air * 0.3 * (low - lower)
		s = s * maxf(1.0 - breath * 0.5, 0.1) + (low - lower) * breath * 3.0
		if growl > 0.0: s *= 0.55 + 0.45 * sin(TAU * growl * i / RATE + sin(TAU * 7.0 * i / RATE))
		var e := 1.0 - 0.25 * u
		if i < attack: e *= 0.5 - 0.5 * cos(PI * i / attack)
		if i > n - release: e *= 0.5 - 0.5 * cos(PI * float(n - i) / release)
		out[start + i] += s * e
	# teeth: a small click before the vowel
	var teeth: int = o.get("teeth", 0)
	if teeth > 0:
		var c := mini(int(0.006 * RATE), n)
		for i in c: out[start + i] += r.randf_range(-1.0, 1.0) * sin(PI * i / c) * (0.22 if teeth == 1 else 0.4)


## Low-pass at CUT (three times, so it falls steeply), then to the wanted loudness without ever nearing full scale.
static func _finish(x: PackedFloat32Array, loud: float) -> void:
	var w := TAU * CUT / RATE
	var alpha := sin(w) / (2.0 * 0.7071)
	var a0 := 1.0 + alpha
	var b0 := (1.0 - cos(w)) * 0.5 / a0
	var a1 := -2.0 * cos(w) / a0
	var a2 := (1.0 - alpha) / a0
	for pass_no in 3:
		var x1 := 0.0
		var x2 := 0.0
		var y1 := 0.0
		var y2 := 0.0
		for i in x.size():
			var v := x[i]
			var y := b0 * (v + 2.0 * x1 + x2) - a1 * y1 - a2 * y2
			x2 = x1
			x1 = v
			y2 = y1
			y1 = y
			x[i] = y
	var peak := 0.0
	var sum := 0.0
	var count := 0
	for v in x:
		peak = maxf(peak, absf(v))
	for v in x:
		if absf(v) > peak * 0.05:
			sum += v * v
			count += 1
	if peak <= 0.0: return
	var k := minf(loud / sqrt(sum / maxi(count, 1)), 0.85 / peak)
	var fade := mini(int(0.008 * RATE), x.size())
	for i in x.size(): x[i] *= k
	for i in fade: x[x.size() - 1 - i] *= float(i) / fade
