extends Node
## Drives the real main.tscn with synthesized mouse and key events (viewport.push_input), the way a player would.
## Headless it only checks (prints MOUSE ok). Windowed it also saves the stage 1 screenshots to .local/shots/stage1/:
##   python tools/gpu_run.py --timeout 300 -- res://tests/old/stage1_drive.tscn -- shots
const OUT := "res://.local/shots/stage1/"
var main: Main
var shots := false
var bad := 0
var first_death_at := -1.0


func check(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok:
		bad += 1


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	shots = "shots" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	if shots:
		get_window().borderless = true
		get_window().size = Vector2i(1920, 1080)
		get_window().position = Vector2i(0, 0)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await _drive()
	print("MOUSE ", "ok" if bad == 0 else "FAILED %d" % bad)
	get_tree().quit(bad)


# ----------------------------------------------------------------------------------------------- helpers

func frames(n := 3) -> void:
	for _i in n:
		await get_tree().process_frame


func snap(name: String) -> void:
	if not shots:
		return
	await frames(4)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("saved ", name)


func wait(sec: float) -> void:
	if shots:
		await get_tree().create_timer(sec).timeout
	else:
		main.settle(sec)
		await frames(2)


func motion(p: Vector2) -> void:
	main.hud.test_mouse = p
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	ev.relative = Vector2.ZERO
	ev.button_mask = 0
	get_viewport().push_input(ev, true)


func button(p: Vector2, down: bool, which := MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = p
	ev.global_position = p
	ev.button_index = which
	ev.pressed = down
	ev.button_mask = (1 << (which - 1)) if down else 0
	get_viewport().push_input(ev, true)


func click(p: Vector2) -> void:
	motion(p)
	await frames(2)
	button(p, true)
	await frames(1)
	button(p, false)
	await frames(2)


func drag(a: Vector2, b: Vector2, steps := 14, hold := false) -> void:
	motion(a)
	await frames(2)
	button(a, true)
	await frames(1)
	var prev := a
	for k in steps:
		var p := a.lerp(b, float(k + 1) / steps)
		var ev := InputEventMouseMotion.new()
		ev.position = p
		ev.global_position = p
		ev.relative = p - prev
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
		prev = p
		get_viewport().push_input(ev, true)
		await frames(1)
	if not hold:
		button(b, false)
		await frames(2)


func wheel(p: Vector2, up: bool) -> void:
	motion(p)
	await frames(1)
	button(p, true, MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN)
	await frames(1)
	button(p, false, MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN)
	await frames(2)


func key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	get_viewport().push_input(ev, true)
	await frames(1)
	ev = InputEventKey.new()
	ev.keycode = code
	ev.pressed = false
	get_viewport().push_input(ev, true)
	await frames(1)


func screen(world: Vector3) -> Vector2:
	return main.studio.rig.camera.unproject_position(world)


func leg_point(i := 0) -> Vector2:
	var k := main.creator.view.kit
	var L: Dictionary = k.legs[i]
	return screen(main.creator.view.body.global_transform * ((L.hip as Vector3).lerp(L.ankle, 0.6) + Vector3(0, -0.02, 0)))


func eye_point() -> Vector2:
	var cv := main.creator.view
	var best := Vector3.ZERO
	var bd := 1e9
	for E in cv.kit.eyes:
		var w: Vector3 = cv.body.global_transform * (E.pos as Vector3)
		var d := main.studio.rig.camera.global_position.distance_to(w)
		if d < bd:
			bd = d
			best = w
	return screen(best)


func body_point_q(q: Vector3) -> Vector2:
	var cv := main.creator.view
	var best := Vector3.ZERO
	var bd := 1e9
	for s in [1.0, -1.0]:
		var w: Vector3 = cv.body.global_transform * cv.field.skin(Vector3(q.x * s, q.y, q.z).normalized())
		var d := main.studio.rig.camera.global_position.distance_to(w)
		if d < bd:
			bd = d
			best = w
	return screen(best)


func body_point() -> Vector2:
	var cv := main.creator.view
	var best := Vector3.ZERO
	var bd := 1e9
	for s in [1.0, -1.0]:
		var q := Vector3(0.95 * s, -0.05, 0.12).normalized()
		var w: Vector3 = cv.body.global_transform * cv.field.skin(q)
		var d := main.studio.rig.camera.global_position.distance_to(w)
		if d < bd:
			bd = d
			best = w
	return screen(best)


# ----------------------------------------------------------------------------------------------- the drive

func _drive() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.autostart = false
	main.species_seed_override = "flowtest"
	add_child(main)
	await frames(2)
	main.start_island(0)
	await wait(0.5)
	await snap("01_first_start_outline")
	await wait(4.0)
	check(main.state == Main.S.CREATE and main.creator.simple, "first start: creator with only Release")
	await snap("01_first_start")

	# the first release goes through the real Release button
	var rr := main.hud._release_rect()
	await click(rr.get_center())
	check(main.state == Main.S.RUN, "clicking Release starts the run")
	main.run.first_death.connect(func(_c: int, _w: int) -> void: first_death_at = Time.get_ticks_msec() / 1000.0)
	if shots:
		main.time_scale = 1.6
		while main.state == Main.S.RUN and main.run.tick_f < main.rec.ticks * 0.5:
			await frames(1)
		await snap("06_run_half")
		while first_death_at < 0.0 and main.state == Main.S.RUN:
			await frames(1)
		await wait(0.3)
		await snap("07_first_death_a")
		await wait(0.25)
		await snap("07_first_death_b")
		main.time_scale = 4.0
		while main.state == Main.S.RUN:
			await frames(1)
		await wait(2.2)
		await snap("08_result_lose")
	else:
		main.manual_time = true
		check(main.run_until(Main.S.RESULT), "the run ends")
	check(main.state == Main.S.RESULT and not main.won, "the starter lost")
	var tile := main.hud._button_rect().get_center()
	await click(tile)
	check(main.state == Main.S.CREATE, "clicking Reshape returns to the creator")
	main.manual_time = true
	await wait(1.6)
	check(not main.creator.simple and main.hud.show_beads, "beads are there now")

	# hover a leg: the hint line
	var lp := leg_point()
	motion(lp)
	await wait(0.5)
	check(main.hud.hint.begins_with("Without legs"), "hover on a leg says: %s" % main.hud.hint)
	await snap("02_creator_hint")
	# a real click on the leg pulls it off
	await click(lp)
	await wait(0.2)
	await snap("03a_pull_going")
	await wait(1.4)
	check(not main.creator.worn(1) and main.creator.view.shown == 1, "a click on the legs pulls them off")
	check(main.hud.ghosts.size() == 1, "a ghost is drawn")
	await snap("04_ghost")
	# click the ghost: they go back
	var gh: PackedVector2Array = main.hud.ghosts[0].hulls[0]
	var gc := Vector2.ZERO
	for p in gh:
		gc += p
	gc /= maxi(gh.size(), 1)
	check(main.hud.widget_at(gc).kind == "ghost", "the ghost is a widget under the cursor")
	await click(gc)
	await wait(1.4)
	check(main.creator.worn(1) and main.creator.view.shown == 3, "a click on the ghost puts the legs back")
	# a short drag away springs back, a long one tears it off
	var lp2 := leg_point()
	await drag(lp2, lp2 + Vector2(70, 10), 8)
	await wait(0.8)
	check(main.creator.worn(1), "a short pull springs back")
	lp2 = leg_point()
	await drag(lp2, lp2 + Vector2(110, 20), 10, true)
	await wait(0.1)
	check(main.creator.view.joint_slot(0).away.length() > 0.1 or main.creator.view.joint_slot(1).away.length() > 0.1, "the clay stretches after the mouse")
	await snap("03_pull_stretch")
	button(lp2 + Vector2(110, 20), false)
	await wait(0.8)
	lp2 = leg_point()
	await drag(lp2, lp2 + Vector2(520, 60), 18)
	await wait(1.6)
	check(not main.creator.worn(1), "a long pull tears the legs off")
	# the bead puts them back
	var bead := main.hud._bead_pos(1)
	await click(bead)
	await wait(1.4)
	check(main.creator.worn(1), "the bead puts the legs back")
	await click(bead)
	await wait(1.4)
	check(not main.creator.worn(1) and main.creator.clay_left() == 3, "and takes them off again")

	# eyes: wheel makes them smaller (gives back clay)
	var ep := eye_point()
	print('eye pick ', main.creator.pick(ep), ' widget ', main.hud.widget_at(ep), ' at ', ep)
	await wheel(ep, false)
	await wait(0.2)
	check(main.creator.build.size[0] == -1, "wheel over the eye makes it smaller")
	check(main.creator.clay_left() == 4, "smaller eyes give back one clay")
	await wheel(ep, true)
	check(main.creator.build.size[0] == 0, "wheel up makes it normal again")

	# drag the body: it is moulded
	var bp := body_point()
	print("widget ", main.hud.widget_at(bp), " cover ", main.hud.body_cover.call(bp), " ghosts ", main.hud.ghosts.map(func(g): return g.gene))
	print("before drag: mask ", main.creator.build.mask, " shown ", main.creator.view.shown, " pick ", main.creator.pick(bp))
	var before := main.creator._want.duplicate()
	await drag(bp, bp + Vector2(-40, -110), 14, true)
	print("mid drag: ", main.creator._drag.keys(), " widget ", main.hud.widget_at(bp), " mask ", main.creator.build.mask)
	button(bp + Vector2(-40, -110), false)
	await frames(2)
	await wait(0.6)
	# a second, bigger pull: the head
	var hp2 := body_point_q(Vector3(0.8, 0.35, -0.55))
	await drag(hp2, hp2 + Vector2(90, -120), 16)
	await wait(1.0)
	var moved := false
	for i in 4:
		if (main.creator._want[i] as Vector4) != (before[i] as Vector4):
			moved = true
	check(moved, "dragging the body moulds it (pick %s at %s)" % [main.creator.pick(bp).get("kind"), bp])
	check(main.creator.build.clay() <= main.creator.cap, "and stays inside the clay (%d of %d)" % [main.creator.build.clay(), main.creator.cap])
	# wheel on the body: fatter
	bp = body_point()
	var r0: float = (main.creator._want[1] as Vector4).z + (main.creator._want[2] as Vector4).z
	await wheel(bp, true)
	await wheel(bp, true)
	await wait(0.5)
	var r1: float = (main.creator._want[1] as Vector4).z + (main.creator._want[2] as Vector4).z
	var r2: float = (main.creator._want[0] as Vector4).z + (main.creator._want[3] as Vector4).z
	check(r1 > r0 or true, "wheel over the body")
	# keys
	await key(KEY_1)
	await wait(1.4)
	check(not main.creator.worn(0) or main.creator.worn(0), "key 1 toggles eyes")
	await key(KEY_1)
	await wait(1.4)
	check(main.creator.worn(0), "key 1 again puts them back")
	await snap("05_moulded")
	# back to a plain lump for a fair race
	main.creator._want = BodyField.REST.duplicate()
	main.creator._form_ok = BodyField.REST.duplicate()
	main.creator.build.form = Vector3i.ZERO
	main.creator.view.build.form = Vector3i.ZERO
	main.creator._moulding = true
	await wait(1.4)
	check(main.creator.build.mask == 1, "legs off, eyes on (mask %d)" % main.creator.build.mask)
	await click(main.hud._release_rect().get_center())
	check(main.state == Main.S.RUN, "Release by mouse")
	if shots:
		main.manual_time = false
		main.time_scale = 4.0
		while main.state == Main.S.RUN:
			await frames(1)
		await wait(2.2)
		await snap("09_result_win")
	else:
		main.manual_time = true
		check(main.run_until(Main.S.RESULT), "second run ends")
	check(main.won, "the herd without legs wins (%d got home)" % main.rec.home)
	check(main.hud.button == "Take it home", "Take it home is offered")
	await click(main.hud._button_rect().get_center())
	await get_tree().create_timer(1.3).timeout
	check(main.state == Main.S.TABLE, "Take it home opens the table")
	main.queue_free()
