class_name Sfx
extends Node
## Sounds, loaded if the file exists and never failing without. Not an autoload: the first call makes one node under the scene root.
## Sfx.play("sfx_pull"), Sfx.play("sfx_chirp", 0.9, -6.0), Sfx.music(true)

static var _node: Sfx
static var _streams := {}
static var _pool: Array[AudioStreamPlayer] = []
static var _next := 0
static var _loops := {}
static var mute := false


static func _inst() -> Sfx:
	if _node == null or not is_instance_valid(_node):
		_node = Sfx.new()
		_node.name = "Sfx"
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null or tree.root == null:
			return null
		tree.root.add_child.call_deferred(_node)
		_pool.clear()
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


static func play(name: String, pitch := 1.0, volume_db := 0.0) -> void:
	if mute or DisplayServer.get_name() == "headless":
		return
	var s := _stream(name)
	if s == null or _inst() == null or _pool.is_empty():
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	if not p.is_inside_tree():
		return
	p.stream = s
	p.pitch_scale = pitch
	p.volume_db = volume_db
	p.play()


## A random pitch, for chirps and steps.
static func play_varied(name: String, volume_db := 0.0, lo := 0.85, hi := 1.25) -> void:
	play(name, randf_range(lo, hi), volume_db)


static func loop(name: String, on: bool, volume_db := -12.0) -> void:
	if mute or DisplayServer.get_name() == "headless":
		return
	if _inst() == null:
		return
	if on:
		if _loops.has(name):
			return
		var s := _stream(name)
		if s == null:
			return
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_db = volume_db
		p.finished.connect(p.play)
		_node.add_child(p)
		if p.is_inside_tree():
			p.play()
		else:
			p.ready.connect(p.play)
		_loops[name] = p
	elif _loops.has(name):
		var q: AudioStreamPlayer = _loops[name]
		if is_instance_valid(q):
			q.queue_free()
		_loops.erase(name)
