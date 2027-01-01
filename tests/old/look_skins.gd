extends Node
## The old skins to .local/shots/skins/ (not tracked): each one in the ground, the dig on island 1, the creator and a herd in each skin, the table.
##   python tools/gpu_run.py --timeout 180 -- res://tests/old/look_skins.tscn
## It drives the real main.tscn with its own save and settings files and never touches the player's.
const OUT := "res://.local/shots/skins/"
const SAVE := "user://look_skins_save.json"
const CFG := "user://look_skins_settings.cfg"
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
	main.game.done = 5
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
		var f: Vector2 = main.isl.fossils[1]
		main.creator.visible = false
		main.view.reveal(f, 8.0)
		await wait(1.6)
		var at := Vector3(f.x, main.view.ground(f), f.y)
		main.studio.rig.frame(at + Vector3(0, 0.1, 0), 5.0, main.view.best_yaw(), 38.0, 0.0)
		await wait(0.3)
		await snap("0%d_ground" % (i + 1))
	main.layer.visible = true


# ------------------------------------------------------------------------------------------------ the dig

func _dig() -> void:
	main.start_island(0)
	main.creator.build = Build.of(1)
	main.build = Build.of(1)
	main.game.remember(Build.of(1), main.looks, main.places, main.balls, 0)
	main.start_island(0)
	await wait(3.0)
	var f: Vector2 = main.isl.fossils[1]
	main.manual_time = true
	main.do_release()
	print("released: ", main.state == Main.S.RUN, " wears ", main.build.mask)
	main.view.reveal(f, 8.0)
	main.whistle(f)
	var n := 0
	while main.state == Main.S.RUN and not main.old_skin.dug and n < 3000:
		var guard := 0
		while main._whistle.pending() and not main._whistle.ready() and guard < 2000:
			OS.delay_msec(2)
			guard += 1
		main.step(0.05)
		n += 1
		if n % 4 == 0:
			await frames(1)
	main.manual_time = false
	print("dug: ", is_instance_valid(main.old_skin) and main.old_skin.dug, " after ", n)
	if not is_instance_valid(main.old_skin) or not main.old_skin.dug:
		return
	var k := 0
	for at_t in [0.9, 1.5, 1.9]:
		while is_instance_valid(main.old_skin) and main.old_skin._t < at_t:
			await frames(1)
		k += 1
		await snap("1%d_dig" % k)


# ------------------------------------------------------------------------------------------------ the creator

func _creator() -> void:
	main.game.fossils = Fossils.ALL
	main.go(Main.S.TABLE)
	await frames(3)
	for sd in ["capture", "moss"]:
		main.species_seed_override = sd
		main.start_island(4)
		await wait(2.5)
		var cr := main.creator
		for k in 6:
			await wait(0.5)
			await snap("2_%s_%d" % [sd, cr.looks.pattern])
			cr.next_skin()
	var cr := main.creator
	cr.next_skin()
	var c := screen_of(cr.view.global_position + Vector3(0, 0.3, 0))
	var p := Vector2.INF
	for r in range(0, 400, 8):
		for a in 24 if r > 0 else 1:
			var q: Vector2 = c + Vector2.from_angle(TAU * a / 24.0) * r
			if p == Vector2.INF and cr.pick(q).kind == "body":
				p = q
	await wait(2.0)
	await motion(p)
	await wait(1.2)
	await snap("30_hint")
	await motion(Vector2(40, 40))
	main.do_release()
	await wait(5.0)
	await snap("31_herd")


# ------------------------------------------------------------------------------------------------ the table

func _table() -> void:
	var g := main.game
	g.ended = true
	g.fossils = 1 + 4 + 32 + 64 + 512
	g.made.clear()
	for k in 5:
		g.made.append({"seed": "m%d" % k, "name": Looks.roll("m%d" % k).name, "key": Build.of([1, 3, 10, 11, 35][k]).key(), "balls": [], "places": {"skin": 4 + k}, "island": k, "home": 9})
	main.go(Main.S.TABLE)
	await wait(2.0)
	await motion(Vector2(40, 40))
	await snap("40_table")
	var t := main.table
	for i in [0, 1, 3]:
		t.frame_piece(main.studio.rig, i, 0.0)
		await wait(0.6)
		await snap("41_piece_%d" % (i + 1))
	t.frame_table(main.studio.rig, 0.0)
	await wait(0.6)
	await motion(screen_of(t.stand_world(3)))
	await wait(0.8)
	await snap("42_hover")
