extends Node
## The fossils to .local/shots/fossils/ (not tracked): each island's fossil in the ground (close and from the run camera), the dig on
## island 1 at three moments, the creator with each new shape, the bead dots and the hint, the table with two fossils found.
##   python tools/gpu_run.py --timeout 180 -- res://tests/old/look_fossils.tscn
## It drives the real main.tscn with its own save and settings files and never touches the player's.
const OUT := "res://.local/shots/fossils/"
const SAVE := "user://look_fossils_save.json"
const CFG := "user://look_fossils_settings.cfg"
var main: Main
var saved := 0


func _ready() -> void:
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for p in [SAVE, CFG]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	await _game()
	print("CAPTURE done, %d images" % saved)
	for p in [SAVE, CFG]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	get_tree().quit()


func frames(n := 3) -> void:
	for _i in n:
		await get_tree().process_frame


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func snap(name: String) -> void:
	await frames(4)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	saved += 1
	print("saved ", name, " ", img.get_size())


func motion(p: Vector2) -> void:
	main.hud.test_mouse = p
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	get_viewport().push_input(ev, true)
	await frames(3)


func screen_of(world: Vector3) -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(world)


func _game() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.save_path = SAVE
	main.settings_path = CFG
	main.species_seed_override = "capture"
	main.fullscreen_apply = false
	add_child(main)
	await frames(3)
	main.first_run = false
	await _in_the_ground()
	await _dig()
	await _creator()
	await _table()
	main.queue_free()
	await frames(5)


# ------------------------------------------------------------------------------------------------ the ground

func _in_the_ground() -> void:
	main.layer.visible = false
	for i in 5:
		main.start_island(i)
		await wait(1.0)
		var f: Vector2 = main.isl.fossils[0]
		main.creator.visible = false
		main.view.reveal(f, 8.0)
		await wait(1.6)
		var at := Vector3(f.x, main.view.ground(f), f.y)
		main.studio.rig.frame(at + Vector3(0, 0.1, 0), 5.0, main.view.best_yaw(), 32.0, 0.0)
		await wait(0.3)
		await snap("0%d_island%d_close" % [i * 2 + 1, i + 1])
		main.studio.rig.frame(at, 26.0, main.view.best_yaw(), 34.0, 0.0)
		await wait(0.3)
		await snap("0%d_island%d_run_camera" % [i * 2 + 2, i + 1])
	main.layer.visible = true


# ------------------------------------------------------------------------------------------------ the dig

func _dig() -> void:
	main.game.fossils = 0
	main.start_island(0)
	await wait(1.0)
	var f: Vector2 = main.isl.fossils[0]
	main.manual_time = true
	main.do_release()
	var t := 0
	while main.run.tick_f < 20.0 and t < 500:
		main.step(0.05)
		t += 1
	main.view.reveal(f, 8.0)
	main.whistle(f)
	var n := 0
	while main.state == Main.S.RUN and main.fossil != null and not main.fossil.dug and n < 3000:
		if main._whistle.pending():
			var guard := 0
			while not main._whistle.ready() and guard < 2000:
				OS.delay_msec(2)
				guard += 1
		main.step(0.05)
		n += 1
		if n % 4 == 0:
			await frames(1)
	main.manual_time = false
	print("dig started: ", main.fossil != null and main.fossil.dug, " after ", n, " steps")
	var k := 0
	for at_t in [0.9, 1.6, 2.1]:
		var guard := 0
		while is_instance_valid(main.fossil) and main.fossil._t < at_t and guard < 400:
			await frames(1)
			guard += 1
		k += 1
		if is_instance_valid(main.fossil):
			await snap("%02d_dig_%d" % [10 + k, k])
	await wait(1.0)
	await snap("14_dug_up_line")
	await wait(3.0)


# ------------------------------------------------------------------------------------------------ the creator

func _creator() -> void:
	main.game.fossils = 31
	main.go(Main.S.TABLE)
	await frames(3)
	main.start_island(4)
	await wait(2.5)
	var cr := main.creator
	for g in [1, 0, 2, 4, 5]:
		while cr.looks.shape[g] != Fossils.SHAPE and cr.next_shape(g):
			pass
		await wait(1.0)
		await snap("2%d_creator_%s" % [[1, 0, 2, 4, 5].find(g), PartToken.name_of(g)])
	# the fins have their own island: the third shape needs all five
	main.game.fossils = 31
	main.start_island(2)
	await wait(2.5)
	cr = main.creator
	while cr.looks.shape[3] != Fossils.SHAPE and cr.next_shape(3):
		pass
	await wait(1.0)
	await snap("25_creator_fins")
	# the dots and the hint: hover the legs, then the bead of the legs
	main.start_island(4)
	await wait(2.5)
	cr = main.creator
	while cr.looks.shape[1] != Fossils.SHAPE and cr.next_shape(1):
		pass
	await wait(1.2)
	var p := Vector2.INF
	var c := screen_of(cr.view.global_position + Vector3(0, 0.3, 0))
	for r in range(0, 400, 8):
		for a in 24 if r > 0 else 1:
			var q: Vector2 = c + Vector2.from_angle(TAU * a / 24.0) * r
			var h := cr.pick(q)
			if p == Vector2.INF and h.kind == "part" and int(h.gene) == 1:
				p = q
	await motion(p)
	await wait(0.5)
	await snap("26_hint_on_the_legs")
	await motion(main.hud._bead_pos(1))
	await wait(0.5)
	await snap("27_hint_on_the_bead")
	await motion(Vector2(40, 40))


# ------------------------------------------------------------------------------------------------ the table

func _table() -> void:
	var g := main.game
	g.done = 5
	g.ended = false
	g.fossils = 5
	g.made.clear()
	for k in 5:
		g.made.append({"seed": "m%d" % k, "name": Looks.roll("m%d" % k).name, "key": Build.of([1, 3, 10, 11, 35][k]).key(), "balls": [], "places": {}, "island": k, "home": 9})
	main.go(Main.S.TABLE)
	await wait(2.0)
	await motion(Vector2(40, 40))
	await snap("30_table_two_found")
	var t := main.table
	for i in [0, 1]:
		t.frame_piece(main.studio.rig, i, 0.0)
		await wait(0.6)
		await snap("3%d_piece_%d_close" % [i + 1, i + 1])
	t.frame_table(main.studio.rig, 0.0)
	await wait(0.6)
	await motion(screen_of(t.stand_world(1)))
	await wait(0.8)
	await snap("33_hover_buried")
