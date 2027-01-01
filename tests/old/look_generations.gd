extends Node
## Windowed pictures of Build 9: the herd that varies, choosing who carries on, the generation in the creator and on the table, the line of ancestors.
##   python tools/gpu_run.py --timeout 400 -- res://tests/old/look_generations.tscn
## PNGs to .local/shots/generations/. Own save and settings files; the player's are never touched. `only=<step>` runs one step.
const OUT := "res://.local/shots/generations/"
const SAVE := "user://gen_save.json"
const CFG := "user://gen_settings.cfg"
var main: Main
var studio: Studio
var saved := 0
var only := ""
var size := Vector2i(1920, 1080)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.get_slice("=", 1)
	get_window().borderless = true
	get_window().size = size
	get_window().position = Vector2i(0, 0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for p in [SAVE, CFG]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	for step in ["herd", "result", "sizes", "creator", "sheet", "table", "ending", "timing"]:
		if only == "" or only == step:
			await call("_" + step)
	print("GENERATIONS done, %d images" % saved)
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
	print("saved ", name, " ", img.get_size(), " window ", get_window().size)


## A closer look at part of the screen: `half` pixels either side of `centre`, saved three times as big.
func snap_zoom(name: String, centre: Vector2, half := Vector2(200, 125)) -> void:
	await frames(4)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var k := float(img.get_width()) / float(size.x)
	var r := Rect2i(Vector2i((centre - half) * k), Vector2i(half * 2.0 * k)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var part := img.get_region(r)
	part.resize(part.get_width() * 3, part.get_height() * 3, Image.INTERPOLATE_LANCZOS)
	part.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	saved += 1
	print("saved ", name, " ", part.get_size())


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func resize(s: Vector2i) -> void:
	size = s
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = s
	await frames(10)
	await wait(0.8)
	print("resize to ", s, ": window ", get_window().size, " mode ", get_window().mode, " min ", get_window().min_size, " ds ", DisplayServer.window_get_size(), " flags borderless ", get_window().borderless)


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


## Island 1 with a winning build (eyes only), the first-start mode off, ready to release.
func to_island(gen := 1) -> void:
	await new_main()
	await wait(1.5)
	main.game.made.append({"seed": "capture0", "name": "Bobble", "key": "1 000000 0,0,0", "balls": [], "places": {}, "island": 0, "home": 1})
	main.first_run = false
	main.game.generation = gen
	main.game.last[0] = {"key": "1 000000 0,0,0", "balls": [], "places": {}}
	main.start_island(0)
	await wait(1.5)


func play_to_result() -> void:
	main.do_release()
	await frames(3)
	main.manual_time = true
	var guard := 0
	while main.state == Main.S.RUN and guard < 4000:
		main.step(0.05)
		guard += 1
	await frames(3)


func motion(p: Vector2) -> void:
	main.hud.test_mouse = p
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	get_viewport().push_input(ev, true)
	await frames(2)


func click(p: Vector2) -> void:
	main.hud._gui_input(_press(p))
	await frames(2)


func _press(p: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = p
	return ev


# ----------------------------------------------------------------------------------------------- 1: the herd, near

func _herd() -> void:
	await to_island(3)
	main.do_release()
	await frames(3)
	main.manual_time = true
	var run := main.run
	run.build_all()
	# fourteen in two rows in front of the nest, all out
	var base := Vector3(main.isl.nest.x, 0.0, main.isl.nest.y)
	var yaw := main.view.best_yaw()
	var right := Vector3(cos(deg_to_rad(yaw)), 0.0, -sin(deg_to_rad(yaw)))
	var toward := Vector3(sin(deg_to_rad(yaw)), 0.0, cos(deg_to_rad(yaw)))
	for i in 14:
		var a := run.animals[i]
		var row := i / 7
		var col := i % 7
		var p := base + right * ((col - 3.0) * 1.35) + toward * (1.2 + row * 1.5)
		p.y = main.view.ground(Vector2(p.x, p.z))
		a.position = p
		a.rotation.y = deg_to_rad(yaw) + PI + 0.5
		a.visible = true
		a.scale = Vector3.ONE * RunView.HERD_SCALE
	for f in 30:
		for a in run.animals:
			a.pose({"dt": 0.016, "time": f * 0.016, "state": RunRecord.State.WAIT})
		await frames(1)
	main.hud.visible = false
	main.studio.rig.frame(base + toward * 2.0 + Vector3(0, 0.5, 0), 11.0, yaw, 24.0, 0.0)
	await wait(0.6)
	await snap("1a_herd_of_14_near")
	main.studio.rig.frame(base + toward * 2.0 + Vector3(0, 0.5, 0), 21.0, yaw, 32.0, 0.0)
	await wait(0.6)
	await snap("1b_herd_of_14_run_camera")
	main.hud.visible = true
	await free_main()


# ----------------------------------------------------------------------------------------------- 2: the result

func _result() -> void:
	await to_island(1)
	await play_to_result()
	var run := main.run
	var homed := run.homed_animals()
	print("homed ", homed.size(), " of 14, state ", main.state)
	main.step(1.0)
	await wait(2.2)
	await snap("2a_result_first_time")
	main._on_link()
	await wait(2.0)
	await snap("2a_result_near")
	var order := homed.duplicate()
	order.sort_custom(func(a: int, b: int) -> bool: return run.screen_of(a).x < run.screen_of(b).x)
	var mid: int = order[0]
	for i in order:
		if run.screen_of(i).y > run.screen_of(mid).y:
			mid = i                                      # the nearest to the camera, nothing in front of it
	var herd_mid := run.screen_of(mid)
	await motion(run.screen_of(mid))
	main.step(0.5)
	await frames(2)
	await snap("2b_result_hover")
	await snap_zoom("2b_result_hover_zoom", herd_mid)
	await click(run.screen_of(mid))
	main.step(0.18)
	await snap_zoom("2c_result_hop_zoom", herd_mid)
	main.step(0.8)
	await motion(Vector2(300, 300))
	main.step(0.5)
	await snap("2d_result_chosen")
	await snap_zoom("2d_result_chosen_zoom", herd_mid)
	var other: int = order[maxi(order.find(mid) - 2, 0)] if order.find(mid) >= 2 else order[order.find(mid) + 2]
	await motion(run.screen_of(other))
	main.step(0.5)
	await snap_zoom("2e_result_chosen_and_hover_another_zoom", herd_mid, Vector2(260, 160))
	await free_main()


func _sizes() -> void:
	for s in [[Vector2i(1920, 1080), "1920x1080"], [Vector2i(1280, 720), "1280x720"], [Vector2i(1024, 768), "1024x768"]]:
		await resize(s[0])
		await to_island(1)
		await play_to_result()
		await wait(2.4)
		var run := main.run
		var order := run.homed_animals()
		order.sort_custom(func(a: int, b: int) -> bool: return run.screen_of(a).x < run.screen_of(b).x)
		main.hud.test_mouse = Vector2.INF
		main.step(0.6)
		await snap("3_%s_first_time" % s[1])
		main._on_link()
		await wait(2.0)
		await snap("3_%s_near" % s[1])
		var mid: int = order[order.size() / 2]
		main.hud.test_mouse = run.screen_of(mid)
		main.hud._gui_input(_press(run.screen_of(mid)))
		main.step(1.2)
		await motion(run.screen_of(mid))
		main.step(0.5)
		await snap("3_%s_chosen_hover" % s[1])
		await free_main()
	await resize(Vector2i(1920, 1080))


# ----------------------------------------------------------------------------------------------- 3: the creator, generation 3

func _creator() -> void:
	await to_island(3)
	await wait(1.0)
	await snap("4_creator_generation_3")
	await free_main()


# ----------------------------------------------------------------------------------------------- 4: a sheet over 8 generations

func _sheet() -> void:
	studio = Studio.new()
	add_child(studio)
	await frames(3)
	var parent := Looks.roll("capture")
	var swan := [Vector4(0.05, 0.45, 0.28, 1), Vector4(0, 0.10, 0.50, 1), Vector4(0.30, -0.40, 0.26, 1), Vector4(0.95, -0.62, 0.30, 1)]
	var flat: Array = []
	for b in swan:
		flat.append_array([b.x, b.y, b.z, b.w])
	var bf := BodyField.new()
	bf.ball.assign(swan)
	var form := bf.measure()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var cur := parent
	var cur_balls: Array = flat
	var vs: Array[CreatureView] = []
	var mask := 63 & ~16
	for g in 8:
		var v := CreatureView.new()
		add_child(v)
		v.setup(Build.of(mask, form), cur, CreatureView.Detail.STAR)
		var bb: Array[Vector4] = []
		for k in 4:
			bb.append(Vector4(cur_balls[k * 4], cur_balls[k * 4 + 1], cur_balls[k * 4 + 2], cur_balls[k * 4 + 3]))
		v.set_form(bb)
		v.position = Vector3((g - 3.5) * 2.2, Studio.TABLE_Y, 0.0)
		v.rotation.y = PI - 0.5
		v.look_at_point(Vector3(-3, 1, 6))
		vs.append(v)
		var pick := rng.randi() % 14
		cur = cur.vary("capture:%d" % (g + 1), pick, mask)
		cur_balls = Looks.vary_balls("capture:%d" % (g + 1), pick, cur_balls, form)
	studio.rig.frame(Vector3(0, Studio.TABLE_Y + 0.8, 0), 15.5, 0.0, 12.0, 0.0)
	for f in 40:
		for v in vs:
			v.pose({"dt": 0.016, "time": f * 0.016, "state": RunRecord.State.WAIT})
		await frames(1)
	await snap("5_eight_generations")
	for v in vs:
		v.queue_free()
	studio.queue_free()
	await frames(3)


# ----------------------------------------------------------------------------------------------- 5: the table caption

func _table() -> void:
	await new_main()
	await wait(1.5)
	var l := Looks.roll("capture")
	l.set_tone(Vector3(0.08, -0.05, 0.06))
	main.game.done = 1
	main.game.island = 1
	main.game.generation = 3
	main.game.made.append({"seed": "capture", "name": l.name, "key": "1 000000 0,0,0", "balls": [], "places": l.places(), "island": 0, "home": 9, "generation": 3})
	main.first_run = false
	main.go(Main.S.TABLE)
	await wait(2.0)
	var piece := main.table.piece_node(0)
	var p := main.studio.rig.camera.unproject_position(piece.global_position + Vector3(0, 0.3, 0))
	main.table.input_enabled = true
	main.table.say(main.table.caption_for(0))
	await wait(1.2)
	await snap("6_table_caption_generation_3")
	await free_main()


# ----------------------------------------------------------------------------------------------- 6: the line of ancestors in the ending

func _ending() -> void:
	await new_main()
	await wait(1.5)
	var l := Looks.roll("capture")
	var swan := [Vector4(0.05, 0.45, 0.28, 1), Vector4(0, 0.10, 0.50, 1), Vector4(0.30, -0.40, 0.26, 1), Vector4(0.95, -0.62, 0.30, 1)]
	var flat: Array = []
	for b in swan:
		flat.append_array([b.x, b.y, b.z, b.w])
	var bf := BodyField.new()
	bf.ball.assign(swan)
	var form := bf.measure()
	var key := Build.of(51, form).key()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var cur := l
	var cur_balls: Array = flat
	var line: Array[Dictionary] = []
	for g in 6:
		line.append({"balls": cur_balls, "places": cur.places(), "key": key, "generation": g + 1})
		var pick := rng.randi() % 14
		cur = cur.vary("capture:%d" % (g + 1), pick, 51)
		cur_balls = Looks.vary_balls("capture:%d" % (g + 1), pick, cur_balls, form)
	var entry := {"seed": "capture", "name": l.name, "key": key, "balls": cur_balls, "places": cur.places(), "island": 4, "home": 9, "generation": 7}
	main.game.done = 5
	main.game.island = 4
	main.game.made.append(entry)
	main.game.line = line
	main.game.generation = 7
	main.first_run = false
	main.go(Main.S.TABLE)
	await wait(1.5)
	main.table.build(5)
	main.table.clear_residents()
	main._show_world(false, true)
	main._clear_hud()
	var e := Ending.new()
	e.name = "Ending"
	main.add_child(e)
	e.line = line
	e.setup(main.studio.rig, main.table, [entry], entry)
	await frames(2)
	e._cam_fit(-20.0, 38.0, 190.0, 860.0, 0.8, 0.0)
	e.state = Ending.S.SETTLED
	e._say_big("It was the missing piece.")
	await wait(1.5)
	e._walk_line()
	await wait(1.0)
	await snap("7a_ancestors_start")
	await wait(1.4)
	await snap("7b_ancestors_middle")
	await wait(1.4)
	await snap("7c_ancestors_later")
	await wait(3.0)
	e.less_motion = true
	e._line_skip = false
	e._walk_line()
	await wait(1.0)
	await snap("7d_ancestors_less_motion")
	await wait(2.0)
	await free_main()


# ----------------------------------------------------------------------------------------------- numbers: setup time and frame times

func _timing() -> void:
	await to_island(1)
	var t0 := Time.get_ticks_usec()
	main.do_release()
	var t1 := Time.get_ticks_usec()
	print("TIMING Main.do_release (includes RunView.play and the sim): %.1f ms" % ((t1 - t0) / 1000.0))
	var run := main.run
	var tp := Time.get_ticks_usec()
	run.play(main.isl, main.rec, main.view, main.looks, main.build, main.balls, 1)
	print("TIMING RunView.play on its own: %.1f ms" % ((Time.get_ticks_usec() - tp) / 1000.0))
	var tk := Time.get_ticks_usec()
	var kk := SpeciesKit.new(main.build, main.looks, 4, true)
	run._dress(kk, main.balls)
	print("TIMING   parent kit: %.1f ms" % ((Time.get_ticks_usec() - tk) / 1000.0))
	tk = Time.get_ticks_usec()
	run._hatch(main.balls)
	print("TIMING   the 14 hatchlings' looks and bodies: %.1f ms" % ((Time.get_ticks_usec() - tk) / 1000.0))
	tk = Time.get_ticks_usec()
	run._make_slots()
	print("TIMING   slots: %.1f ms" % ((Time.get_ticks_usec() - tk) / 1000.0))
	tk = Time.get_ticks_usec()
	run._make_mounds()
	print("TIMING   mounds: %.1f ms" % ((Time.get_ticks_usec() - tk) / 1000.0))
	tk = Time.get_ticks_usec()
	var olds: Array[CreatureView] = []
	for i in 14:
		var ov := CreatureView.new()
		add_child(ov)
		ov.setup(main.build, main.looks, CreatureView.Detail.HERD, kk)
		olds.append(ov)
	print("TIMING   the way it was (one shared kit, 14 bodies made at once, without the kit above): %.1f ms" % ((Time.get_ticks_usec() - tk) / 1000.0))
	for ov in olds:
		ov.queue_free()
	tk = Time.get_ticks_usec()
	run.stop()
	print("TIMING   stop: %.1f ms" % ((Time.get_ticks_usec() - tk) / 1000.0))
	var worst := 0.0
	var sum := 0.0
	var n := 0
	for f in 90:
		await get_tree().process_frame
		var d := get_process_delta_time() * 1000.0
		if f > 2:
			worst = maxf(worst, d)
			sum += d
			n += 1
	print("TIMING first 90 frames of the run: average %.1f ms, worst %.1f ms" % [sum / n, worst])
	await free_main()
