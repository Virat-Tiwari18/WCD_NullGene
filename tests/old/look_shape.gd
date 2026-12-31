extends Node
## Windowed pictures of Build 7: clay mounds where the fallen lie, freely shaped bodies, parts shaped by hand, the herd, the body hint.
##   python tools/gpu_run.py --timeout 300 -- res://tests/old/look_shape.tscn
## 1920 x 1080 PNGs to .local/shots/shape/. Own save and settings files; the player's are never touched.
const OUT := "res://.local/shots/shape/"
const SAVE := "user://shape_save.json"
const CFG := "user://shape_settings.cfg"
var main: Main
var studio: Studio
var saved := 0
var only := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.get_slice("=", 1)
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for p in [SAVE, CFG]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	for step in ["mounds", "six", "legs", "herd", "hint", "skin", "gather", "ghosts", "carry"]:
		if only == "" or only == step:
			await call("_" + step)
	print("SHAPE done, %d images" % saved)
	for p in [SAVE, CFG]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	get_tree().quit()


func frames(n := 3) -> void:
	for _i in n:
		await get_tree().process_frame


func snap(name: String) -> void:
	await frames(4)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	saved += 1
	print("saved ", name, " ", img.get_size())


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func motion(p: Vector2) -> void:
	main.hud.test_mouse = p
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	get_viewport().push_input(ev, true)
	await frames(2)


func new_main() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.save_path = SAVE
	main.settings_path = CFG
	main.species_seed_override = "capture"
	main.fullscreen_apply = false
	add_child(main)
	await frames(3)


func free_main() -> void:
	main.queue_free()
	await frames(5)


# ----------------------------------------------------------------------------------------------- 1: mounds

func _mounds() -> void:
	await new_main()
	await wait(2.0)
	main.game.made.append({"seed": "capture0", "name": "Bobble", "key": "3 000000 0,0,0", "balls": [], "places": {}, "island": 0, "home": 1})
	main.first_run = false
	main.start_island(0)
	await wait(2.0)
	main.do_release()
	await frames(3)
	main.time_scale = 6.0
	while main.state == Main.S.RUN:
		await frames(1)
	main.time_scale = 1.0
	await wait(3.0)
	main.time_scale = 0.0
	var run := main.run
	var made: Array[Dictionary] = []
	for d in run._fallen:
		if int(d.mound) >= 0:
			made.append(d)
	print("fallen %d, mounds %d" % [run._fallen.size(), made.size()])
	var cam := main.studio.rig.camera
	for d in made:
		print("mound at ", d.pos, " screen ", cam.unproject_position(d.pos), " rise ", d.t)
	await snap("1a_mounds_island")
	# a close look at the thickest group of mounds
	var best := 0
	var best_n := -1
	for i in made.size():
		var n := 0
		for j in made.size():
			if (made[i].pos as Vector3).distance_to(made[j].pos) < 4.0:
				n += 1
		if n > best_n:
			best_n = n
			best = i
	var at: Vector3 = made[best].pos if not made.is_empty() else Vector3.ZERO
	main.hud.lines_alpha = 0.0
	main.hud.visible = false
	main.studio.rig.frame(at + Vector3(0, 0.1, 0), 4.6, main.view.best_yaw(), 34.0, 0.0)
	await wait(0.8)
	await snap("1b_mounds_near")
	main.studio.rig.frame(at + Vector3(0, 0.1, 0), 2.2, main.view.best_yaw() + 40.0, 24.0, 0.0)
	await wait(0.8)
	await snap("1c_mounds_closest")
	main.hud.visible = true
	await free_main()


# ----------------------------------------------------------------------------------------------- 2, 3: moulded bodies, parts by hand

func _studio() -> void:
	studio = Studio.new()
	add_child(studio)
	await frames(3)


func make(mask: int, seed_text: String, balls: Array, p_looks: Looks = null, sizes := PackedInt32Array()) -> CreatureView:
	var v := CreatureView.new()
	add_child(v)
	var l := p_looks if p_looks != null else Looks.roll(seed_text)
	v.setup(Build.of(mask, Vector3i.ZERO, sizes), l, CreatureView.Detail.STAR)
	if not balls.is_empty():
		var b: Array[Vector4] = []
		b.assign(balls)
		v.set_form(b)
	return v


func bump(l: Looks, n: Vector3, out: float, r: float, lean := Vector2.ZERO) -> void:
	l.bumps.append(Looks.clean_bump(n, out, r, lean))


func settle(vs: Array, n := 40) -> void:
	for f in n:
		for v: CreatureView in vs:
			v.pose({"dt": 0.016, "time": f * 0.016, "state": RunRecord.State.WAIT})
		await frames(1)


func _six() -> void:
	await _studio()
	var vs: Array[CreatureView] = []
	var swan := [Vector4(0.05, 0.45, 0.28, 1), Vector4(0, 0.10, 0.50, 1), Vector4(0.30, -0.40, 0.26, 1), Vector4(0.95, -0.62, 0.30, 1)]
	var hump := [Vector4(-0.10, 0.60, 0.30, 1), Vector4(0.45, 0.22, 0.42, 1), Vector4(0.40, -0.22, 0.42, 1), Vector4(-0.12, -0.62, 0.32, 1)]
	var belly := [Vector4(0.0, 0.42, 0.26, 1), Vector4(0.0, 0.14, 0.62, 1.15), Vector4(0.0, -0.16, 0.62, 1.15), Vector4(0.12, -0.50, 0.28, 1)]
	var waist := [Vector4(0.0, 0.60, 0.40, 1), Vector4(0.0, 0.22, 0.20, 1), Vector4(0.0, -0.14, 0.20, 1), Vector4(0.0, -0.55, 0.42, 1)]
	var horns := Looks.roll("shape4")
	bump(horns, Vector3(0.40, 0.85, -0.45), 0.42, 0.10, Vector2(0.25, 0.0))
	bump(horns, Vector3(0.0, 0.02, -1.0), 0.34, 0.17)
	var tailed := Looks.roll("shape5")
	bump(tailed, Vector3(0.0, 0.05, 1.0), 0.50, 0.13, Vector2(0.0, 0.0))
	var tail_form := [Vector4(0.0, 0.55, 0.30, 1), Vector4(0, 0.10, 0.46, 1), Vector4(0, -0.20, 0.44, 1), Vector4(0.02, -0.52, 0.34, 1)]
	var specs := [
		[3, swan, null], [3, hump, null], [3, belly, null], [3, waist, null], [3, [], horns], [3, tail_form, tailed],
	]
	for i in specs.size():
		var v := make(specs[i][0], "shape%d" % i, specs[i][1], specs[i][2])
		v.position = Vector3((i - 2.5) * 2.5, Studio.TABLE_Y, 0.0)
		v.rotation.y = PI - 0.7
		v.look_at_point(Vector3(-3, 1, 6))
		vs.append(v)
	studio.rig.frame(Vector3(0, Studio.TABLE_Y + 0.9, 0), 17.0, 0.0, 14.0, 0.0)
	await settle(vs)
	await snap("2a_six_moulded")
	# the same six seen from the side
	for v in vs:
		v.rotation.y = PI * 0.5
	await settle(vs, 10)
	await snap("2b_six_side")
	for v in vs:
		v.queue_free()
	studio.queue_free()
	await frames(3)


func _legs() -> void:
	await _studio()
	var a := Looks.roll("shape7")
	a.part_long[1] = 1.6
	a.part_wide[1] = 0.6
	a.part_wide[0] = 1.6
	a.part_long[0] = 1.6
	var b := Looks.roll("shape7")
	b.part_long[1] = 0.6
	b.part_wide[1] = 1.6
	b.part_wide[0] = 0.7
	var c := Looks.roll("shape7")
	var extra := Looks.roll("shape8")
	extra.part_long[3] = 1.5
	extra.part_wide[3] = 0.7
	extra.part_long[5] = 1.5
	extra.part_wide[5] = 1.5
	extra.part_long[2] = 1.5
	var vs: Array[CreatureView] = []
	for i in 4:
		var l: Looks = [a, b, c, extra][i]
		var v := make(3 if i < 3 else 63 & ~16, "shape7", [], l)
		v.position = Vector3((i - 1.5) * 3.0, Studio.TABLE_Y, 0.0)
		v.rotation.y = PI - 0.7
		v.look_at_point(Vector3(-3, 1, 6))
		vs.append(v)
	studio.rig.frame(Vector3(0, Studio.TABLE_Y + 1.0, 0), 16.0, 0.0, 14.0, 0.0)
	await settle(vs)
	await snap("3_legs_eyes_by_hand")
	for v in vs:
		v.queue_free()
	studio.queue_free()
	await frames(3)


# ----------------------------------------------------------------------------------------------- 4: the herd

func _herd() -> void:
	await new_main()
	await wait(2.0)
	var l := Looks.roll("capture")
	bump(l, Vector3(0.4, 0.85, -0.45), 0.34, 0.11, Vector2(0.2, 0.0))
	bump(l, Vector3(0.0, 0.05, -1.0), 0.28, 0.16)
	l.part_long[1] = 1.4
	l.part_wide[0] = 1.5
	var balls := [Vector4(0.1, 0.55, 0.28, 1), Vector4(0.1, 0.15, 0.46, 1), Vector4(0.12, -0.2, 0.42, 1), Vector4(0.35, -0.55, 0.32, 1)]
	var flat: Array = []
	for b in balls:
		flat.append_array([b.x, b.y, b.z, b.w])
	main.game.made.append({"seed": "capture0", "name": "Bobble", "key": "3 000000 0,0,0", "balls": [], "places": {}, "island": 0, "home": 1})
	main.first_run = false
	main.game.species_seed = "capture"
	main.game.last[0] = {"key": "3 000000 0,0,0", "balls": flat, "places": l.places()}
	main.start_island(0)
	await wait(2.0)
	await snap("4a_creator_shaped")
	main.do_release()
	await frames(3)
	main.time_scale = 1.6
	var guard := 0
	while main.state == Main.S.RUN and main.run.tick_f < 55.0 and guard < 3000:
		guard += 1
		await frames(1)
	main.time_scale = 0.0
	await wait(0.5)
	await snap("4b_herd_shaped")
	await free_main()


# ----------------------------------------------------------------------------------------------- 5: the body hint

func _hint() -> void:
	await new_main()
	await wait(2.0)
	main.game.made.append({"seed": "capture0", "name": "Bobble", "key": "3 000000 0,0,0", "balls": [], "places": {}, "island": 0, "home": 1})
	main.first_run = false
	main.game.done = 1
	main.start_island(1)
	await wait(2.5)
	var c := main.creator
	var cam := c.rig.camera
	var spot := Vector2.INF
	for r in range(0, 200, 8):
		for k in (16 if r > 0 else 1):
			var p := cam.unproject_position(c.view.body.global_transform * Vector3(0, 0.0, 0.1)) + Vector2.from_angle(TAU * k / 16.0) * r
			if spot == Vector2.INF and c.pick(p).kind == "body":
				spot = p
	print("body hint at ", spot, " pick ", c.pick(spot).kind)
	await motion(spot)
	await wait(1.4)
	await motion(spot + Vector2(1, 0))
	await wait(0.8)
	print("hint: ", main.hud.hint)
	await snap("5a_body_hint")
	# a part under the mouse: the Shift words
	var an: Vector3 = c.view.kit.legs[0].ankle
	var lp := cam.unproject_position(c.view.body.global_transform * (an + Vector3(0, 0.1, 0)))
	await motion(lp)
	await wait(0.8)
	print("hint: ", main.hud.hint)
	await snap("5b_part_hint")
	await free_main()


# ----------------------------------------------------------------------------------------------- 6: the skin of a moulded body, close

func _skin() -> void:
	await _studio()
	var swan := [Vector4(0.05, 0.45, 0.28, 1), Vector4(0, 0.10, 0.50, 1), Vector4(0.30, -0.40, 0.26, 1), Vector4(0.95, -0.62, 0.30, 1)]
	var v := make(3, "shape0", swan)
	v.position = Vector3(0, Studio.TABLE_Y, 0.0)
	v.rotation.y = PI - 0.7
	v.look_at_point(Vector3(-3, 1, 6))
	var vs: Array[CreatureView] = [v]
	await settle(vs)
	studio.rig.frame(Vector3(0, Studio.TABLE_Y + 0.9, 0), 6.0, 0.0, 14.0, 0.0)
	await settle(vs, 6)
	await snap("6a_swan_close")
	studio.rig.frame(Vector3(0, Studio.TABLE_Y + 0.9, 0), 6.0, 70.0, 30.0, 0.0)
	await settle(vs, 6)
	await snap("6b_swan_other_side")
	v.queue_free()
	studio.queue_free()
	await frames(3)


# ----------------------------------------------------------------------------------------------- 7: the clay goes home

func _lose_first_run() -> void:
	await new_main()
	await wait(2.0)
	main.game.made.append({"seed": "capture0", "name": "Bobble", "key": "3 000000 0,0,0", "balls": [], "places": {}, "island": 0, "home": 1})
	main.first_run = false
	main.start_island(0)
	await wait(2.0)
	main.do_release()
	await frames(3)
	main.time_scale = 6.0
	while main.state == Main.S.RUN:
		await frames(1)
	main.time_scale = 1.0
	await wait(2.5)


func _gather() -> void:
	await _lose_first_run()
	var run := main.run
	var nest := Vector3(main.isl.nest.x, main.view.ground(main.isl.nest), main.isl.nest.y)
	main.do_reshape()
	print("gather balls ", run._balls.size(), " gathering ", run.gathering)
	for k in 3:
		await wait(0.55)
		main.hud.visible = false
		var cam_dist := 15.0
		main.studio.rig.frame(nest + Vector3(0, 0.3, 0), cam_dist, main.view.best_yaw(), 38.0, 0.0)
		await frames(2)
		await snap("7%s_gather_%d" % ["a" if k == 0 else ("b" if k == 1 else "c"), k])
		main.hud.visible = true
	await wait(4.0)
	print("after: gathering ", run.gathering)
	# the stains that stay
	var made: Array[Dictionary] = []
	for d in run._fallen:
		if int(d.mound) >= 0:
			made.append(d)
	var best := 0
	var best_n := -1
	for i in made.size():
		var n := 0
		for j in made.size():
			if (made[i].pos as Vector3).distance_to(made[j].pos) < 4.0:
				n += 1
		if n > best_n:
			best_n = n
			best = i
	var at: Vector3 = made[best].pos if not made.is_empty() else Vector3.ZERO
	main.hud.visible = false
	main.studio.rig.frame(at + Vector3(0, 0.1, 0), 4.6, main.view.best_yaw(), 34.0, 0.0)
	await wait(0.8)
	await snap("7d_stains_near")
	main.studio.rig.frame(Vector3(0, 0.2, 0), 40.0, main.view.best_yaw(), 36.0, 0.0)
	await wait(0.8)
	await snap("7e_stains_island")
	main.hud.visible = true
	await free_main()


# ----------------------------------------------------------------------------------------------- 8: the shape carries on

func _carry() -> void:
	await new_main()
	await wait(2.0)
	var swan := [Vector4(0.05, 0.45, 0.28, 1), Vector4(0, 0.10, 0.50, 1), Vector4(0.30, -0.40, 0.26, 1), Vector4(0.95, -0.62, 0.30, 1)]
	var flat: Array = []
	for b in swan:
		flat.append_array([b.x, b.y, b.z, b.w])
	var l := Looks.roll("capture")
	bump(l, Vector3(0.4, 0.85, -0.45), 0.34, 0.11, Vector2(0.2, 0.0))
	main.first_run = false
	main.game.species_seed = "capture"
	main.game.done = 1
	main.game.made.append({"seed": "capture", "name": l.name, "key": "3 000000 0,0,0", "balls": flat, "places": l.places(), "island": 0, "home": 8})
	main.game.last[0] = {"key": "3 000000 0,0,0", "balls": flat, "places": l.places()}
	main.start_island(0)
	await wait(2.0)
	await snap("8a_island1_shaped")
	main.start_island(1)
	await wait(2.5)
	print("island 2 balls ", main.balls.size(), " form ", main.build.form)
	await snap("8b_island2_carried")
	await free_main()


# ----------------------------------------------------------------------------------------------- 9: the ghosts

func _ghosts() -> void:
	await new_main()
	await wait(2.0)
	var l := Looks.roll("capture")
	l.shape = PackedInt32Array([1, 2, 3, 2, 2, 2])
	main.first_run = false
	main.game.species_seed = "capture"
	main.game.done = 4
	main.game.made.append({"seed": "capture", "name": l.name, "key": "55 000000 0,0,0", "balls": [], "places": l.places(), "island": 3, "home": 8})
	main.start_island(4)
	await wait(2.5)
	main.hud.test_mouse = Vector2(60, 60)
	for g in 6:
		if main.creator.worn(g):
			main.toggle_part(g)
			main.settle(1.4)
	await wait(1.0)
	main.creator.step(0.2)
	print("ghosts ", main.hud.ghosts.size())
	await snap("9a_ghosts_all_six_island5")
	# the same parts, other shapes, one by one: fins removed on island 3, spikes shown on 5
	main.game.done = 2
	var l2 := Looks.roll("capture")
	l2.shape = PackedInt32Array([0, 1, 0, 0, 1, 1])
	main.game.made.append({"seed": "capture", "name": l2.name, "key": "15 000000 0,0,0", "balls": [], "places": l2.places(), "island": 2, "home": 8})
	main.start_island(2)
	await wait(2.5)
	for g in 6:
		if main.creator.worn(g) and g != 0:
			main.toggle_part(g)
			main.settle(1.4)
	await wait(1.0)
	main.creator.step(0.2)
	await snap("9b_ghosts_island3_shapes")
	await free_main()
