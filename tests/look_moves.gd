extends Node
## The livelier body in pictures: six animals, eight frames of every movement, one sheet each in .local/shots/A/.
##   python tools/gpu_run.py --timeout 60 -- res://tests/look_moves.tscn [-- movement ...]
##   python .local/tools/sheet.py .local/shots/A/sheet_flinch.jpg 2 900 .local/shots/A/flinch_*.png

const OUT := "res://.local/shots/A/"
const DT := 1.0 / 60.0
const Test := preload("res://tests/moves_test.gd")

var _all: Array[FleshBody] = []
var _home: Array[Vector3] = []
var _cam: Camera3D
var _sea: MeshInstance3D
var _close := -1                 # "close=3" after -- films one animal from near


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	var st := Studio.new()
	add_child(st)
	st.rig.locked = true
	st.rig.set_process(false)
	st.apply_quality()
	st.close_up()
	st.key.rotation_degrees = Vector3(-50.0, -128.0, 0.0)
	st.table.position.y = 0.0
	_cam = st.rig.camera
	_cam.near = 0.05
	_cam.fov = 28.0
	st.key.directional_shadow_max_distance = 24.0
	_sea = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(16, 12)
	_sea.mesh = plane
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color(0.25, 0.55, 0.68, 0.6)
	blue.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sea.material_override = blue
	_sea.position.y = 0.12
	_sea.visible = false
	add_child(_sea)
	for i in 6:
		var b := FleshBody.new()
		add_child(b)
		b.setup(Test.kin(i), FleshBody.materials(Looks.roll("moves%d" % i)))
		b.size = 1.0
		_home.append(Vector3((i % 3 - 1) * 2.7, 0, 1.3 if i < 3 else -1.6))
		_all.append(b)

	var want := OS.get_cmdline_user_args()
	for a in want:
		if a.begins_with("close="): _close = a.substr(6).to_int()
	# name, seconds, speed, moods, what starts it
	var moves: Array = [
		["walk", 1.2, 0.9, {}, ""], ["gallop", 0.8, 3.0, {}, ""], ["flinch", 0.56, 0.0, {}, "flinch"], ["ear", 0.42, 0.0, {}, "ear"],
		["tail", 0.8, 0.0, {}, "tail"], ["tilt", 0.9, 0.0, {}, "tilt"], ["wingstretch", 1.1, 0.0, {}, "wings"], ["shiver", 0.5, 0.0, {}, "shiver"],
		["scratch", 0.7, 0.0, {}, "scratch"], ["yawn", 1.2, 0.0, {}, "yawn"], ["shake", 0.9, 0.0, {}, "shake"], ["swim", 1.4, 0.9, {"swim": 1.0}, ""],
		["wade", 1.2, 0.8, {"wade": 1.0}, ""], ["fly", 0.42, 1.2, {"air": 0.7}, ""], ["glide", 2.0, 3.0, {"air": 0.7, "glide": 1.0}, ""], ["land", 0.36, 0.0, {}, "land"]]
	for m: Array in moves:
		if want.size() == (0 if _close < 0 else 1) or String(m[0]) in want: await _film(m)
	get_tree().quit()


func _film(m: Array) -> void:
	var name: String = m[0]
	var speed: float = m[2]
	var moods: Dictionary = m[3]
	var yaw := -0.95 if speed == 0.0 else -1.35
	var way := Vector3(-sin(yaw), 0, -cos(yaw))
	_sea.visible = moods.has("swim")
	for i in 6:
		var b := _all[i]
		b.yaw = yaw
		b.at = _home[i]
		b.vel = Vector2(way.x, way.z) * speed
		for key: String in ["wade", "swim", "air", "glide"]: b.set(key, moods.get(key, 0.0))
		b.snap_feet()
		b._idle = 1e9
		b._next_blink = 1e9
	var far := 0.0
	for k in 150:
		far += speed * DT
		_tick(speed, way)
	for b in _all:
		match String(m[4]):
			"": pass
			"flinch": b.flinch(Vector2(-1.0, 0.3))
			"shake": b.shake_off()
			"land": b.land(5.0)
			var what: b.fidget(what)
	var span: float = m[1]
	var shown := 0
	var t := 0.0
	while shown < 8:
		var due := span * (shown + 0.5) / 8.0
		while t < due:
			_tick(speed, way)
			t += DT
			far += speed * DT
		var mid := way * far + Vector3(0, 0.35 + float(moods.get("air", 0.0)), 0)
		var from := Vector3(0.0, 4.7, 12.5)
		if _close >= 0:
			mid += _home[_close]
			from = Vector3(0.0, 1.1, 5.2)
		_cam.global_position = mid + from
		_cam.look_at(mid)
		_sea.position = way * far + Vector3(0, 0.12, 0)
		for i in 2: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img = img.get_region(Rect2i(img.get_width() / 10, img.get_height() / 8, img.get_width() * 4 / 5, img.get_height() * 3 / 4))
		img.save_png(ProjectSettings.globalize_path("%s%s%s_%d.png" % [OUT, name, "" if _close < 0 else "-c%d" % _close, shown]))
		shown += 1
	print("shot ", name)


func _tick(speed: float, way: Vector3) -> void:
	for b in _all:
		b.at += way * speed * DT
		b.step(DT)
