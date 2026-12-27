class_name Sfx
extends Node
## Sounds, loaded if the file exists and never failing without. Not an autoload: the first call makes one node under the scene root.
## Sfx.play("sfx_pull", 0.95, -4.0)        a one-shot, volume in dB before the player's Sound level
## Sfx.level("music_table", -16.0)          fade a looping bed (music_table, amb_table) to a level in dB over 1.5 s; starts it if needed
## Sfx.duck(-6.0, 1.2)                      the music steps back for a moment
## Sfx.set_levels(sound, music)             the player's 0..10 settings; 0 is silent, otherwise linear_to_db(v / 10)
## Silent in headless runs; every call is safe with no sound files.

const FADE_DB_PER_S := 40.0 / 1.5
const LIMITS := {"sfx_step": 1.0 / 6.0, "sfx_glug": 1.0 / 3.0, "sfx_splat": 1.0 / 3.0, "sfx_lock": 2.0}
const MUSIC := ["music_table"]
## the files were made at different loudness: this brings the beds up to sit just under the effects (measured, not guessed)
const TRIM := {"music_table": 7.0, "amb_table": 10.0}
## the beds do not end on a beat, so each one fades into its own beginning over this many seconds
const OVERLAP := {"music_table": 4.0, "amb_table": 2.5}

static var _node: Sfx
static var _streams := {}
static var _pool: Array[AudioStreamPlayer] = []
static var _next := 0
static var _loops := {}
static var _old := {}                  # bed name -> the player that is fading out under the new one
static var _target := {}               # bed name -> wanted dB (before the player's level)
static var _current := {}              # bed name -> dB now
static var _last := {}                 # one-shot name -> time of the last play
static var mute := false
static var sound := 8
static var music := 6
static var duck_db := 0.0
static var _duck_left := 0.0
static var _duck_now := 0.0


static func _inst() -> Sfx:
	if _node == null or not is_instance_valid(_node):
		_node = Sfx.new()
		_node.name = "Sfx"
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null or tree.root == null:
			_node = null
			return null
		tree.root.add_child.call_deferred(_node)
		_pool.clear()
		_loops.clear()
		_old.clear()
		for i in 12:
			var p := AudioStreamPlayer.new()
			_node.add_child(p)
			_pool.append(p)
	return _node


static func _stream(name: String) -> AudioStream:
	if _streams.has(name):
		return _streams[name]
	var s: AudioStream = null
	for ext in ["wav", "ogg"]:
		var path := "res://assets/audio/%s.%s" % [name, ext]
		if ResourceLoader.exists(path):
			s = load(path)
			break
	_streams[name] = s
	return s


static func to_db(v: int) -> float:
	return -80.0 if v <= 0 else linear_to_db(float(v) / 10.0)


static func set_levels(p_sound: int, p_music: int) -> void:
	sound = clampi(p_sound, 0, 10)
	music = clampi(p_music, 0, 10)


static func _off() -> bool:
	return mute or DisplayServer.get_name() == "headless"


static func play(name: String, pitch := 1.0, volume_db := 0.0) -> void:
	if _off() or sound <= 0:
		return
	var s := _stream(name)
	if s == null or _inst() == null or _pool.is_empty():
		return
	if LIMITS.has(name):
		var now := Time.get_ticks_msec() / 1000.0
		if now - float(_last.get(name, -99.0)) < float(LIMITS[name]):
			return
		_last[name] = now
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	if not p.is_inside_tree():
		return
	p.stream = s
	p.pitch_scale = pitch
	p.volume_db = volume_db + to_db(sound)
	p.play()


## A random pitch, for chirps and steps.
static func play_varied(name: String, volume_db := 0.0, lo := 0.85, hi := 1.25) -> void:
	play(name, randf_range(lo, hi), volume_db)


## Start (or stop) a looping bed at a fixed level.
static func loop(name: String, on: bool, volume_db := -12.0) -> void:
	if on:
		level(name, volume_db, 0.0)
	elif _loops.has(name):
		var q: AudioStreamPlayer = _loops[name]
		if is_instance_valid(q):
			q.queue_free()
		_drop_old(name)
		_loops.erase(name)
		_target.erase(name)
		_current.erase(name)


## Fade a bed to `db` (before the player's level). The first call starts it, so the music never restarts between screens.
static func level(name: String, db: float, seconds := 1.5) -> void:
	_target[name] = db
	if _off() or _inst() == null:
		_current[name] = db
		return
	if not _loops.has(name):
		var s := _stream(name)
		if s == null:
			_current[name] = db
			return
		var p := _bed_player(s)
		_loops[name] = p
		_current[name] = -60.0 if seconds > 0.0 else db
		if p.is_inside_tree():
			p.play()
		else:
			p.ready.connect(p.play)
	if seconds <= 0.0:
		_current[name] = db
	_apply_bed(name)


static func _bed_player(s: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = -80.0
	p.finished.connect(p.play)          # only if the overlap was missed, after a long stall
	_node.add_child(p)
	return p


static func _drop_old(name: String) -> void:
	if _old.has(name):
		if is_instance_valid(_old[name]):
			_old[name].queue_free()
		_old.erase(name)


## How far the new player of a bed has come in, 0..1. Equal power: `sin` of it for the new one, `cos` for the old one.
static func overlap_at(position: float, seconds: float) -> float:
	return clampf(position / maxf(seconds, 0.01), 0.0, 1.0)


## Near its end a bed starts again on a second player, and the two cross over.
static func _overlap(name: String) -> void:
	var p: AudioStreamPlayer = _loops.get(name, null)
	if p == null or not is_instance_valid(p) or not p.playing:
		return
	var long := float(OVERLAP.get(name, 0.0))
	if _old.has(name):
		if p.get_playback_position() >= long:
			_drop_old(name)
	elif p.get_playback_position() >= p.stream.get_length() - long:
		var next := _bed_player(p.stream)
		_old[name] = p
		_loops[name] = next
		next.play()


static func duck(db := -6.0, seconds := 1.2) -> void:
	duck_db = db
	_duck_left = seconds


static func _bed_user_db(name: String) -> float:
	return to_db(music if name in MUSIC else sound)


static func _apply_bed(name: String) -> void:
	var p: AudioStreamPlayer = _loops.get(name, null)
	if p == null or not is_instance_valid(p):
		return
	var duck_part := _duck_now if name in MUSIC else 0.0
	var db := float(_current.get(name, -60.0)) + float(TRIM.get(name, 0.0)) + duck_part + _bed_user_db(name)
	var old: AudioStreamPlayer = _old.get(name, null)
	if old and is_instance_valid(old):
		var k := overlap_at(p.get_playback_position(), float(OVERLAP.get(name, 0.0))) * PI * 0.5
		old.volume_db = maxf(db + linear_to_db(maxf(cos(k), 0.0001)), -80.0)
		db += linear_to_db(maxf(sin(k), 0.0001))
	p.volume_db = maxf(db, -80.0)


func _process(delta: float) -> void:
	if _duck_left > 0.0:
		_duck_left -= delta
	_duck_now = move_toward(_duck_now, duck_db if _duck_left > 0.0 else 0.0, 30.0 * delta)
	for bed in _target:
		var cur: float = _current.get(bed, -60.0)
		cur = move_toward(cur, float(_target[bed]), FADE_DB_PER_S * delta)
		_current[bed] = cur
		_overlap(bed)
		_apply_bed(bed)
