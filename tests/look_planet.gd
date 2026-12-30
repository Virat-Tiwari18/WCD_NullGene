extends Node
## Pictures and frame times of the planet: the island curling up into a ball, and the model of the whole planet.
##   python tools/gpu_run.py --timeout 120 -- res://tests/look_planet.tscn
##   "-- flat" renders only the flat island, without the planet (to compare before and after a shader change).
##   "-- model" renders only the model.
## Time is stopped, so two runs of the same flat island give the same picture.
const OUT := "res://.local/shots/planet/"

var st: Studio
var cam: Camera3D
var view: IslandView
var bird: BirdView
var bodies: Array[FleshBody] = []
var leader_at := Vector2.ZERO


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	Engine.time_scale = 0.0
	st = Studio.new()
	add_child(st)
	st.rig.locked = true
	st.rig.set_process(false)
	st.apply_quality()
	cam = st.rig.camera
	cam.near = 0.05
	var args := OS.get_cmdline_user_args()
	if args.has("model"):
		await _model()
	elif args.has("flat"):
		await _island(["stare", "wet"], [0.0], "flat")
	else:
		await _island(["stare", "wet"], [0.0, 0.25, 0.6, 1.0], "curl")
		await _times()
		await _model()
	get_tree().quit()


func _build(kind: String) -> void:
	_clear()
	var t := Tuning.new()
	# one island with the stalker and its gaze, one with wind and water
	var isl := Island.make_wild("planet_a", 0.0, 0.0, 0.5, 5, t) if kind == "stare" else Island.make_wild("planet_b", 0.85, 0.6, 0.6, Kin.FINS, t)
	view = IslandView.new()
	view.goal_gene = 2
	add_child(view)
	view.build(isl)
	view.reveal_all(0.0)
	view.set_wind(0.7)
	view.set_gaze(isl.stalker_face, false)
	bird = BirdView.new()
	add_child(bird)
	bird.setup(view)
	leader_at = isl.sites[1] if isl.sites.size() > 1 else isl.nest
	var at_bird := leader_at + Vector2(3.2, -1.2)
	for i in 8:
		bird.show_at(0.1, at_bird, 0.6, BirdView.State.AIM, 0.8)
	_animals(isl)


func _clear() -> void:
	bodies.clear()
	for n: Node in [view, bird]:
		if n:
			n.queue_free()
	for c in get_children():
		if c is FleshBody:
			c.queue_free()
	view = null
	bird = null


func _animals(isl: Island) -> void:
	var spread: Array[Vector2] = [Vector2.ZERO, Vector2(0.8, 0.6), Vector2(-0.7, 0.9), Vector2(1.4, -0.5), Vector2(-1.5, -0.3),
		Vector2(0.3, 1.7), Vector2(5.0, 2.5), Vector2(-6.0, -2.0), Vector2(9.0, -4.0), Vector2(-11.0, 4.0), Vector2(13.0, 3.0)]
	var made := {}
	for i in spread.size():
		var who := i % 3
		if not made.has(who):
			var k := Kin.roll("planet_kin%d" % who)
			for f: int in [Kin.EYES, Kin.LEGS, Kin.MOUTH, Kin.TAIL]:
				k.set_step(f, 2 if f == Kin.LEGS else 1)
				k.design.sprout(f, "planet_kin%d" % who)
			k.design.grow_up(0.7)
			made[who] = [k, FleshBaker.bake(k.design, k.steps, k.branch, FleshBaker.HERD), FleshBody.materials(k.looks)]
		var b := FleshBody.new()
		add_child(b)
		b.setup(made[who][1], made[who][2])
		b.size = 0.32
		var p := isl.standable(leader_at + spread[i])
		b.at = Vector3(p.x, view.ground(p), p.y)
		b.ground = func(x: float, z: float) -> float: return view.ground(Vector2(x, z))
		b.yaw = -PI * 0.5 + 0.4 * sin(i * 2.1)
		bodies.append(b)
	for f in 30:
		for b in bodies:
			b.step(0.05)


## The camera as it sits behind the leader, or high above it.
func _aim(which: String) -> void:
	var p := Vector3(leader_at.x, view.ground(leader_at), leader_at.y)
	match which:
		"near":
			cam.fov = 50.0
			cam.position = p + Vector3(-2.4, 1.5, 0.4)
			cam.look_at(p + Vector3(0.8, 0.25, 0.0))
		"mid":
			cam.fov = 45.0
			cam.position = p + Vector3(-9.0, 9.0, 9.0)
			cam.look_at(p)
		"far":
			cam.fov = 40.0
			cam.position = p + Vector3(-12.0, 46.0, 34.0)
			cam.look_at(p + Vector3(0.0, -7.0, 0.0))


func _island(kinds: Array[String], ks: Array[float], tag: String) -> void:
	var planet: Node3D = null
	for kind in kinds:
		_build(kind)
		for k in ks:
			if tag != "flat":
				if planet == null:
					planet = (load("res://src/planet/planet.gd") as GDScript).new()
					add_child(planet)
				planet.call("set_curl", k, Vector3(leader_at.x, view.ground(leader_at), leader_at.y))
			for which: String in ["near", "mid", "far"]:
				_aim(which)
				for f in 4:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				_shot("%s_%s_%s_%d" % [tag, kind, which, int(k * 100.0)])


## Render times measured by the engine, with the island flat and curled, from behind the leader and from far above.
func _times() -> void:
	var planet: Node3D = (load("res://src/planet/planet.gd") as GDScript).new()
	add_child(planet)
	_build("wet")
	Engine.time_scale = 1.0
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for which: String in ["near", "far"]:
		for k: float in [0.0, 1.0]:
			planet.call("set_curl", k, Vector3(leader_at.x, view.ground(leader_at), leader_at.y))
			_aim(which)
			for f in 40:
				await get_tree().process_frame
			var gpu := 0.0
			var cpu := 0.0
			var worst := 0.0
			var t0 := Time.get_ticks_usec()
			for f in 120:
				for b in bodies:
					b.step(1.0 / 60.0)
				await get_tree().process_frame
				var g := RenderingServer.viewport_get_measured_render_time_gpu(vp)
				gpu += g
				worst = maxf(worst, g)
				cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
			var wall := (Time.get_ticks_usec() - t0) / 120000.0
			print("TIME %s k=%.0f: gpu %.2f ms (worst %.2f), render cpu %.2f ms, frame %.2f ms" % [which, k, gpu / 120.0, worst, cpu / 120.0, wall])
	planet.queue_free()
	Engine.time_scale = 0.0


func _model() -> void:
	_clear()
	st.table.visible = false
	var plan := RunPlan.make("planet")
	var model: Node3D = (load("res://src/planet/planet_model.gd") as GDScript).new()
	add_child(model)
	var t0 := Time.get_ticks_usec()
	model.call("setup", plan)
	print("TIME model setup: %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var colours: Array[Color] = [Color("#d9634c"), Color("#e0a62e"), Color("#4f9d8f"), Color("#8a5a9e"), Color("#6f9a3c")]
	cam.fov = 30.0
	cam.position = Vector3(0.0, 1.6, 5.6)
	cam.look_at(Vector3.ZERO)
	for done: int in [0, 2, 5]:
		model.call("set_done", done, colours)
		model.call("turn_to", mini(done, 4), 0.0)
		var figure := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.025
		ball.height = 0.05
		figure.mesh = ball
		add_child(figure)
		for f in 4:
			await get_tree().process_frame
		figure.position = model.call("spot", mini(done, 4))
		figure.position += figure.position.normalized() * 0.025
		for f in 2:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_shot("model_%d" % done)
		figure.queue_free()
	# half way through an island rising, and the whole ball from the other side
	model.call("set_done", 2, colours)
	model.call("turn_to", 2, 0.0)
	model.call("grow", 2, 2.0)
	Engine.time_scale = 1.0
	await get_tree().create_timer(1.0).timeout
	Engine.time_scale = 0.0
	await RenderingServer.frame_post_draw
	_shot("model_growing")
	model.call("set_done", 3, colours)
	model.rotate(Vector3.UP, PI)
	for f in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_shot("model_back")
	model.queue_free()
	st.table.visible = true


func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + n + ".png"))
