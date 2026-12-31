class_name WildSound
extends Node3D
## Everything one island sounds like. setup(sim, view), then every frame take(events) and step(dt); set_table(true) while the studio table is up.
## Voices come from Voice (made from the bodies), the rest from assets/audio and assets/audio/wild (made by tools/audio/make_wild.py).
## Volumes follow Sfx.sound and Sfx.music. `view` is the WildView: only ground_at(p) and body_of(id) are asked of it.

const POOL := 16
const DIR := "res://assets/audio/"
## loudness of each bed at full, dB
const BED_DB: Dictionary = {"wind": -9.0, "storm": -7.0, "night": -12.0, "hum": -5.0, "sea": -13.0, "rain": -9.0}
const PULSE_FROM := 0.08           # less danger than this and the heart is not heard
const DAY: Array[int] = [-12, -10, -8, -5, -3, 0, 2, 4, 7, 9]
const NIGHT: Array[int] = [-12, -9, -7, -5, -2, 0, 3, 5, 7, 10]
const SPECIAL: Dictionary = {WildSim.Ev.LASH: "whoosh", WildSim.Ev.CHARGE: "whoosh", WildSim.Ev.DASH: "whoosh", WildSim.Ev.DOME: "thud",
	WildSim.Ev.BLOW: "puff", WildSim.Ev.STINK: "puff", WildSim.Ev.SHOCK: "zap", WildSim.Ev.ECHO: "echo", WildSim.Ev.HEAT: "sizzle",
	WildSim.Ev.ROLL: "whoosh", WildSim.Ev.SKIM: "splash", WildSim.Ev.DUG: "pop", WildSim.Ev.PLUCK: "whoosh", WildSim.Ev.FOOL: "echo", WildSim.Ev.DIG: "stone"}

var sim: WildSim
var view: Node3D
var played := {}                     # name of a sound or word -> how often it has started

var _r := RandomNumberGenerator.new()
var _pool: Array[AudioStreamPlayer3D] = []
var _rank := PackedInt32Array()
var _since := PackedFloat32Array()
var _files := {}
var _beds := {}                      # name -> player
var _amp := {}                       # name -> loudness now, 0..1
var _notes: Array[AudioStreamPlayer] = []
var _note := 0
var _degree := 5
var _next_note := 4.0
var _time := 0.0
var _later: Array[Dictionary] = []   # {t, id, word, db, rank}
var _spoke := {}                     # beast id -> time it may speak again
var _gate := {}                      # sound name -> time it may play again
var _foot := {}                      # beast id -> half steps counted
var _walked := {}                    # beast id -> metres, for a body with no walk phase
var _rushing := {}                   # hunter id -> true while it rushes
var _next_warm := 0.0
var _next_chatter := 5.0
var _next_hoot := 0.0
var _table := false
var _heart: AudioStreamPlayer        # one only: never two beats at once
var _threat := 0.0                   # 0..1, smoothed: how near the thing that wants the pack is
var _beat_in := 0.0                  # seconds to the next beat


func setup(p_sim: WildSim, p_view: Node3D) -> void:
	sim = p_sim
	view = p_view
	_later.clear()
	_spoke.clear()
	_foot.clear()
	_walked.clear()
	_rushing.clear()
	_table = false
	_threat = 0.0
	_beat_in = 0.0
	if _pool.is_empty(): _make_players()
	_warm()


func _make_players() -> void:
	_rank.resize(POOL)
	_since.resize(POOL)
	for i in POOL:
		var p := _player_3d()
		_pool.append(p)
	for n: String in BED_DB:
		var s := _stream(n) as AudioStreamWAV
		if s == null: continue
		var looped := s.duplicate() as AudioStreamWAV
		looped.loop_mode = AudioStreamWAV.LOOP_FORWARD
		looped.loop_begin = 0
		looped.loop_end = int(looped.get_length() * looped.mix_rate)
		var p: Node
		if n == "hum": p = _player_3d()
		else:
			p = AudioStreamPlayer.new()
			add_child(p)
		p.set("stream", looped)
		_beds[n] = p
		_amp[n] = 0.0
	for i in 2:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_notes.append(p)
	_heart = AudioStreamPlayer.new()
	_heart.stream = _stream("pulse")
	add_child(_heart)


func _player_3d() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.unit_size = 3.0
	p.max_distance = 30.0
	p.max_db = 3.0
	p.attenuation_filter_cutoff_hz = 9000.0
	add_child(p)
	return p


func _exit_tree() -> void:
	Voice.flush()


## The music of the studio table instead of the island: the beds and the single notes fall silent.
func set_table(on: bool) -> void:
	_table = on
	Sfx.level("music_table", -16.0 if on else -60.0)
	if not on: return
	# at once: nobody may be calling step() while the table is up
	_later.clear()
	_threat = 0.0
	if _heart: _heart.stop()
	for n: String in _beds:
		_amp[n] = 0.0
		(_beds[n] as Node).call("stop")


# --------------------------------------------------------------------- playing

func _stream(n: String) -> AudioStream:
	if not _files.has(n):
		var s: AudioStream = null
		for path: String in [DIR + "wild/" + n + ".wav", DIR + n + ".wav"]:
			if ResourceLoader.exists(path):
				s = load(path)
				break
		_files[n] = s
	return _files[n]


## A one-shot at a place. When all 16 are busy the least important and oldest gives way.
func _shot(s: AudioStream, n: String, at: Vector3, db: float, pitch := 1.0, rank := 1, reach := 3.0) -> void:
	if s == null or Sfx.mute or Sfx.sound <= 0 or not is_inside_tree(): return
	var best := -1
	for i in POOL:
		if not _pool[i].playing:
			best = i
			break
		if _rank[i] <= rank and (best < 0 or _rank[i] < _rank[best] or (_rank[i] == _rank[best] and _since[i] < _since[best])): best = i
	if best < 0: return
	var p := _pool[best]
	_rank[best] = rank
	_since[best] = _time
	p.stream = s
	p.pitch_scale = clampf(pitch, 0.3, 3.0)
	p.unit_size = reach
	p.volume_db = db + Sfx.to_db(Sfx.sound)
	p.global_position = at
	p.play()
	played[n] = int(played.get(n, 0)) + 1


## A file, at most once every `gap` seconds.
func _fx(n: String, at: Vector3, db: float, pitch := 1.0, rank := 1, gap := 0.05, reach := 3.0) -> void:
	if _time < float(_gate.get(n, 0.0)): return
	_gate[n] = _time + gap
	_shot(_stream(n), n, at, db, pitch * _r.randf_range(0.95, 1.05), rank, reach)


## One sound of the land from outside the rules: the barrier that rises while the camera flies over it.
func hear(n: String, p: Vector2, db := -4.0, pitch := 1.0) -> void:
	_fx(n, _on(p), db, pitch, 3)


func _voice(b: WildSim.Beast, word: String, db := -4.0, rank := 2, tone := 1.0) -> void:
	if b == null or (rank < 3 and _time < float(_spoke.get(b.id, 0.0))): return
	var s := Voice.ready(b.kin, word)
	if s == null:
		Voice.warm(b.kin)
		return
	_spoke[b.id] = _time + 0.25
	var pitch := 0.95 + 0.1 * fposmod(b.seed * 0.137, 1.0)
	if b.young(): pitch *= 1.8
	elif b.do == WildSim.Do.OLD: pitch *= 0.84
	_shot(s, word, _at(b), db, pitch * tone, rank)


func _later_voice(id: int, word: String, delay: float, db: float, rank := 2) -> void:
	_later.append({"t": _time + delay, "id": id, "word": word, "db": db, "rank": rank})


func _ground(p: Vector2) -> float:
	var y: float = view.call("ground_at", p)
	return y


func _at(b: WildSim.Beast) -> Vector3:
	return Vector3(b.pos.x, _ground(b.pos) + b.air + 0.15, b.pos.y)


func _on(p: Vector2) -> Vector3:
	return Vector3(p.x, _ground(p) + 0.1, p.y)


## A place on the water.
func _sea_at(p: Vector2) -> Vector3:
	return Vector3(p.x, Sea.LEVEL + 0.1, p.y)


## A heavy body steps and lands low, a small one high.
func _weight(b: WildSim.Beast) -> float:
	return clampf(1.1 / (pow(b.kin.bulk, 0.6) * maxf(b.size, 0.3)), 0.6, 1.9)


# --------------------------------------------------------------------- what happened

func take(events: Array) -> void:
	for e: Array in events:
		var ev: int = e[0]
		var here := _at(sim.leader) if sim.leader else Vector3.ZERO
		# the beast named first, where there is one
		var b: WildSim.Beast = null
		if e.size() > 1 and e[1] is int and ev not in [WildSim.Ev.MISSING, WildSim.Ev.GONE, WildSim.Ev.SNAP, WildSim.Ev.FISH]: b = sim.get_beast(e[1])
		var at := _at(b) if b else here
		if SPECIAL.has(ev):
			_fx(SPECIAL[ev], at, -5.0, 0.6 if ev == WildSim.Ev.STINK else 1.0, 3)
			continue
		match ev:
			WildSim.Ev.BITE:
				var mine: bool = sim.leader != null and (e[1] == sim.leader.id or e[2] == sim.leader.id)
				_fx("bite", at, 0.0 if mine else -7.0, 1.0, 3)
				if mine: _fx("thud", at, -6.0, 1.5, 3)          # the smack of clay on clay
				_voice(sim.get_beast(e[2]), "hurt", -3.0, 3)
			WildSim.Ev.DIED:
				if str(e[2]) == "fish": continue          # swallowed: nothing is left to splat or to complain
				_fx("splash", at, -10.0, 1.3, 2)
				_voice(b, "die", -2.0, 4)
			WildSim.Ev.ATE:
				var food := _on(e[2])
				var kind := int(e[3])
				if kind < 2: _fx("pop", food, -9.0, _r.randf_range(0.85, 1.3), 1, 0.08)
				elif kind == 4: _fx("shell", at, -7.0, _r.randf_range(0.85, 1.2), 2, 0.08)     # a mussel; 3 is meat
				_fx("chew", at, -6.0 if b == sim.leader else -17.0, _weight(b) if b else 1.0, 1, 0.16)
				if _time >= float(_gate.get("eat", 0.0)):
					_gate["eat"] = _time + 1.1
					_voice(b, "eat", -10.0, 1)
			WildSim.Ev.HEART:
				_fx("plink", at, -8.0, 1.0, 3, 0.4)
				if b: _later_voice(b.id, "happy", 0.25, -9.0)
			WildSim.Ev.JUMP:
				_fx("sfx_step", at, -10.0, _weight(b) * 1.3 if b else 1.3, 1)
			WildSim.Ev.LAND:
				var speed: float = e[2]
				if speed > 1.0: _fx("thud", at, clampf(-22.0 + speed * 3.0, -20.0, -3.0), _weight(b) if b else 1.0, 2)
			WildSim.Ev.POUNCE:
				_fx("whoosh", at, -14.0, 1.4, 1)
				_voice(b, "pounce", -6.0)
			WildSim.Ev.CALL:
				_voice(b, "call", -1.0, 4)
				var n := 0
				for m in sim.pack():
					if m.id == int(e[1]) or n >= 6: continue
					_later_voice(m.id, "answer", _r.randf_range(0.15, 0.6) + 0.5 * n * 0.25, -5.0)
					n += 1
			WildSim.Ev.ROAR:
				_voice(b, "roar", 2.0, 4)
			WildSim.Ev.LURE:
				_voice(b, "sing", 0.0, 4)
			WildSim.Ev.TIRED, WildSim.Ev.GASP:
				if _time >= float(_gate.get("gasp", 0.0)):
					_gate["gasp"] = _time + 0.8
					_voice(b, "gasp", -6.0, 3)
			WildSim.Ev.GUST:
				_fx("sfx_gust", here, -10.0, 1.0, 3, 1.0)
			WildSim.Ev.WARN:
				if str(e[1]) == "bird": _fx("bird", here + Vector3(0, 5, 0), -9.0, 0.85, 4)
			WildSim.Ev.BIRD:
				_fx("bird", _on(e[1]) + Vector3(0, 1.5, 0), 0.0, 1.0, 4)
				_fx("whoosh", _on(e[1]), -2.0, 0.6, 3)
			WildSim.Ev.TOOK:
				_voice(b, "hurt", 0.0, 4)
				_fx("thud", at, -8.0, 1.2, 3)
			WildSim.Ev.MISSING:
				_fx("marimba", here, -5.0, 0.84, 4)
				_fx("kalimba", here, -9.0, 0.595, 4)
			WildSim.Ev.FAILED:
				_voice(sim.leader, "gasp", -6.0, 3)
			WildSim.Ev.NEST:
				_fx("nest", _on(e[1]), -2.0, 1.0, 4)
			WildSim.Ev.EGGS:
				_fx("nest", _on(e[1]), -12.0, 1.7, 3)
				_fx("plink", _on(e[1]), -8.0, 0.75, 3)
			WildSim.Ev.BORN:
				_fx("egg", at, -4.0, 1.0, 4)
				if b: _later_voice(b.id, "born", 0.3, -3.0, 4)
			WildSim.Ev.GREW:
				_voice(b, "happy", -5.0, 3)
			WildSim.Ev.LEADER:
				_fx("sfx_home", at, -12.0, 1.2, 3)
				_voice(b, "happy", -4.0, 3)
			WildSim.Ev.CHEW:
				_fx("thorn", _on(e[1]), -5.0, 1.0, 2)
				_fx("chew", here, -12.0, 0.8, 1)
			WildSim.Ev.GAP:
				_fx("gap", _on(e[1]), -2.0, 1.0, 4)
			WildSim.Ev.FIND:
				_fx("sfx_home", _on(e[1]), -6.0, 1.0, 4)
			WildSim.Ev.WIN:
				_fx("win", here, -3.0, 1.0, 5)
				var n := 0
				for m in sim.pack():
					_later_voice(m.id, "sing", 0.5 + 0.35 * n, -5.0, 4)
					n += 1
			WildSim.Ev.OVER:
				_fx("marimba", here, -6.0, 0.5, 5)
			WildSim.Ev.SPLASH:
				_fx("splash", _on(e[1]), -2.0, 1.0, 3)
				_fx("sfx_glug", _on(e[1]), -8.0, 1.0, 3, 0.5)
			WildSim.Ev.SNAP:
				_fx("snap", _on(e[2]), 0.0, 1.0, 4)
			WildSim.Ev.TEETER:
				# pebbles going over the edge
				_fx("stone", _on(e[2]), -13.0, 1.9, 2)
				_fx("sfx_step", at, -9.0, 0.7, 2)
				_voice(b, "gasp", -12.0, 1)
			WildSim.Ev.FELL:
				_fx("whoosh", at, -6.0, 0.7, 3)
				_fx("thud", _on(e[2]), -6.0, 0.7, 3)
				_voice(b, "hurt", -3.0, 3)
			WildSim.Ev.NIGHT:
				if bool(e[1]): _next_hoot = _time + 1.0
				else: _later_voice(sim.leader.id if sim.leader else -1, "happy", 0.5, -8.0)
			WildSim.Ev.GONE:
				_fx("marimba", here, -8.0, 0.667, 4)
			WildSim.Ev.GRAB:
				_fx("sfx_pull", at, -10.0, 0.8, 2)
			WildSim.Ev.DROP:
				_fx("stone", at, -12.0, 0.8, 1)
			WildSim.Ev.THROW:
				_fx("whoosh", at, -6.0, 1.3, 2)
			WildSim.Ev.HIT:
				_fx("stone", _on(e[1]), -5.0, 1.0, 2)
			WildSim.Ev.BLOCKED:
				_fx("sfx_press", here, -10.0, 0.7, 2, 0.25)
			WildSim.Ev.OLD:
				if b: _later_voice(b.id, "answer", _r.randf_range(0.2, 1.2), -6.0)
			WildSim.Ev.MEAT:
				_fx("sfx_splat", _on(e[1]), -10.0, 0.6, 2)
			WildSim.Ev.BURN:
				_fx("sizzle", at, -6.0, 1.0, 3, 0.4)
				_voice(b, "hurt", -9.0, 1)
			WildSim.Ev.POISON:
				_fx("bubble", at, -9.0, 1.0, 2)
			WildSim.Ev.WADE:
				_fx("splash", at, -14.0, 1.35, 1, 0.3)
			WildSim.Ev.SWIM:
				_fx("splash", at, -8.0, 1.0, 2, 0.3)
			WildSim.Ev.ASHORE:
				_fx("splash", at, -6.0, 0.9, 3)
				_fx("sfx_glug", at, -8.0, 1.0, 3)
				_voice(b, "gasp", -5.0, 3)
			WildSim.Ev.FISH:
				# state 1 far and soft, 2 nearer, 3 it comes up
				var up := _sea_at(e[2])
				match int(e[1]):
					1: _fx("fish", up, -14.0, 1.0, 4, 1.0, 8.0)
					2: _fx("fish", up, -6.0, 1.0, 4, 1.0, 8.0)
					3:
						_fx("whoosh", up, -2.0, 0.5, 5, 0.3, 6.0)
						_fx("splash", up, 0.0, 0.8, 5, 0.0, 6.0)
			WildSim.Ev.EATEN:
				_fx("gulp", _sea_at(e[2]), 0.0, 1.0, 5, 0.6, 8.0)
			WildSim.Ev.GROWL:
				_voice(b, "roar", -8.0, 4, 0.7)


# --------------------------------------------------------------------- every frame

func step(dt: float) -> void:
	if sim == null or not is_inside_tree(): return
	_time += dt
	for i in range(_later.size() - 1, -1, -1):
		if _time < float(_later[i].t): continue
		var q := _later[i]
		_later.remove_at(i)
		var b := sim.get_beast(q.id)
		if b and b.alive(): _voice(b, q.word, q.db, q.rank)
	if _time >= _next_warm: _warm()
	if not _table:
		_animals(dt)
		_chatter()
		_music()
	_pulse(dt)
	_ambience(dt)


## Bake the voices of every species on the island before anybody needs them.
func _warm() -> void:
	_next_warm = _time + 0.5
	for b in sim.beasts: Voice.warm(b.kin)


## Feet, and the growl of a hunter that starts to run at you.
func _animals(dt: float) -> void:
	var lead := sim.leader
	if lead == null: return
	for b in sim.beasts:
		if not b.alive(): continue
		if b.role == WildSim.Role.HUNTER:
			var rush := b.mind == WildSim.Mind.RUSH
			if rush and not _rushing.has(b.id): _voice(b, "roar", -5.0, 3)
			if rush: _rushing[b.id] = true
			else: _rushing.erase(b.id)
		if b != lead and b.pos.distance_squared_to(lead.pos) > 25.0: continue
		var speed := b.vel.length()
		var half := _half_steps(b, speed * dt)
		if half == int(_foot.get(b.id, half)):
			_foot[b.id] = half
			continue
		_foot[b.id] = half
		if b.up or speed < 0.25: continue
		var db := -9.0 if b == lead else -18.0
		# swimming: one soft splash a stroke; wading: quieter the deeper the legs are
		if b.swims: _fx("splash", _at(b), -26.0, 1.2, 0, 0.14)
		elif b.wade > 0.05: _fx("splash", _at(b), db - 8.0 - 6.0 * b.wade, 1.7 - 0.5 * b.wade, 0, 0.14)
		elif sim.depth(b.pos) > 0.08: _fx("splash", _at(b), db - 8.0, 1.7, 0, 0.14)
		else: _fx("sfx_step", _at(b), db + minf(speed, 3.0), _weight(b), 0, 0.055)


## The walk in half cycles, from the body's own feet where it has them.
func _half_steps(b: WildSim.Beast, moved: float) -> int:
	var body: Object = view.call("body_of", b.id)
	if body:
		var phase: Variant = body.get("phase")
		if phase != null: return int(float(phase) * 2.0)
	_walked[b.id] = float(_walked.get(b.id, 0.0)) + moved
	return int(float(_walked[b.id]) / (0.2 * b.size))


## Now and then somebody says something for no reason.
func _chatter() -> void:
	if _time < _next_chatter or sim.leader == null: return
	_next_chatter = _time + _r.randf_range(3.5, 9.0)
	var near: Array[WildSim.Beast] = []
	for b in sim.beasts:
		if b.alive() and b.role != WildSim.Role.HUNTER and b.pos.distance_to(sim.leader.pos) < 7.0: near.append(b)
	if not near.is_empty(): _voice(near[_r.randi_range(0, near.size() - 1)], "answer", -14.0, 0)


func _danger() -> bool:
	var lead := sim.leader
	if lead == null: return false
	if int(sim.bird.state) != 0 or sim.gaze_on == lead.id: return true
	for b in sim.beasts:
		if b.role == WildSim.Role.HUNTER and b.alive() and b.mind in [WildSim.Mind.STALK, WildSim.Mind.RUSH] and b.pos.distance_to(lead.pos) < 8.0: return true
	return false


## 0..1: the worst of what is after the pack right now, as the leader would feel it.
func _danger_near() -> float:
	var lead := sim.leader
	if lead == null or sim.over != "": return 0.0
	var ears := lead.kin.step(Kin.EARS)
	var far := 7.0 if ears == 0 else (9.0 if ears == 1 else 12.0)
	var most := 0.0
	for b in sim.beasts:
		if b.role != WildSim.Role.HUNTER or not b.alive(): continue
		var w := 0.0
		match b.mind:
			WildSim.Mind.STALK: w = 0.75
			WildSim.Mind.RUSH: w = 1.0
			WildSim.Mind.GUARD: w = 0.55
		if w > 0.0: most = maxf(most, w * clampf(1.0 - (b.pos.distance_to(lead.pos) - 1.5) / (far - 1.5), 0.0, 1.0))
	if int(sim.bird.id) == lead.id:
		if int(sim.bird.state) == 1: most = maxf(most, 0.55)
		elif int(sim.bird.state) == 2: most = 1.0
	return maxf(most, clampf((float(sim.fish.near) - 0.35) / 0.65, 0.0, 1.0))


## A heart that is heard before the hunter is seen: faster and a little louder the nearer it is.
func _pulse(dt: float) -> void:
	var want := 0.0 if _table else _danger_near()
	_threat = move_toward(_threat, want, dt / (0.5 if want > _threat else 2.5))
	_beat_in = maxf(_beat_in - dt, 0.0)
	if _threat <= PULSE_FROM or _beat_in > 0.0 or _table: return
	_beat_in = 60.0 / (62.0 + 50.0 * _threat)
	if Sfx.mute or Sfx.sound <= 0 or _heart.stream == null: return
	_heart.volume_db = -20.0 + 13.0 * _threat + Sfx.to_db(Sfx.sound)
	_heart.play()
	played["pulse"] = int(played.get("pulse", 0)) + 1


## Very sparse single notes, pentatonic: kalimba by day, a darker marimba at night, fewer when something is wrong.
func _music() -> void:
	if _time < _next_note: return
	var danger := _danger()
	_next_note = _time + _r.randf_range(2.0, 6.0) * (2.5 if danger else 1.0) * (1.5 if sim.rain > 0.2 else 1.0)
	if Sfx.mute or Sfx.music <= 0 or (danger and _r.randf() < 0.4): return
	var night := sim.dark > 0.5
	_degree += _r.randi_range(-2, 2)
	if _degree < 0 or _degree >= DAY.size(): _degree = clampi(_degree, 0, DAY.size() - 1) + (2 if _degree < 0 else -2)
	var semi: int = NIGHT[_degree] if night else DAY[_degree]
	var n := "marimba" if night else "kalimba"
	var p := _notes[_note]
	_note = (_note + 1) % _notes.size()
	p.stream = _stream(n)
	p.pitch_scale = pow(2.0, semi / 12.0)
	p.volume_db = -15.0 + Sfx.to_db(Sfx.music)
	p.play()
	played["note"] = int(played.get("note", 0)) + 1


## The beds: wind that rises with the gust, the storm, the night, the sea as near as it is, the rain, and the hum of the thing that stares.
func _ambience(dt: float) -> void:
	var isl := sim.isl
	var lead := sim.leader
	var want := {"wind": 0.0, "storm": 0.0, "night": 0.0, "hum": 0.0, "sea": 0.0, "rain": 0.0}
	if not _table:
		want.wind = (0.22 if isl.windy else 0.10) + 0.78 * sim.gust
		want.night = sim.dark
		want.rain = sim.rain
		var sea: Sea = isl.get("sea")
		if sea and lead: want.sea = 0.85 * clampf(1.0 + sea.beyond(lead.pos) / 11.0, 0.10, 1.0)
		if isl.barrier == Kin.SPIKES and lead:
			want.storm = clampf(1.0 - (absf(lead.pos.x - isl.band_x(lead.pos.y)) - Island.BAND_HALF[isl.barrier]) / 9.0, 0.25, 1.0)
		if isl.watcher:
			want.hum = 1.0 if lead and sim.gaze_on == lead.id else 0.55
		# the owl: one far hoot now and then
		if sim.dark > 0.5 and lead and _time >= _next_hoot:
			_next_hoot = _time + _r.randf_range(18.0, 34.0)
			_shot(Voice.hoot(), "hoot", _on(lead.pos) + Vector3(4, 2, -5), -2.0, 1.0, 3)
	for n: String in _beds:
		var p: Node = _beds[n]
		var amp := move_toward(float(_amp[n]), float(want[n]), dt * (1.6 if n == "wind" else 0.7))
		_amp[n] = amp
		var on := amp > 0.005 and not Sfx.mute and Sfx.sound > 0
		if not on:
			if p.get("playing"): p.call("stop")
			continue
		p.set("volume_db", float(BED_DB[n]) + linear_to_db(amp) + Sfx.to_db(Sfx.sound))
		if n == "hum":
			var h := p as AudioStreamPlayer3D
			h.global_position = _on(isl.stalker) + Vector3(0, 1.0, 0)
			h.unit_size = 6.0
			h.pitch_scale = 1.0 + 0.12 * clampf((amp - 0.55) / 0.45, 0.0, 1.0)
		if not p.get("playing"): p.call("play")
