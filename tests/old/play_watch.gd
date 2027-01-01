extends Node
## A new player goes through the whole game at real speed with real clicks, and a frame is kept every two seconds, to .local/shots/watch/ (not
## tracked), with a log of how long everything takes. The player takes off whatever part the result blames, and nothing else.
##   python tools/gpu_run.py --timeout 1500 -- res://tests/old/play_watch.tscn
const OUT := "res://.local/shots/watch/"
const SAVE := "user://watch_save.json"
const CFG := "user://watch_settings.cfg"
var main: Main
var _n := 0
var _t0 := 0
var _next := 0.0
var _busy := false


func now() -> float:
	return (Time.get_ticks_msec() - _t0) / 1000.0


func say(text: String) -> void:
	print("%6.1f  %s" % [now(), text])


func frames(n := 3) -> void:
	for _i in n:
		await get_tree().process_frame


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _process(_d: float) -> void:
	if _busy or now() < _next or main == null:
		return
	_next = now() + 2.0
	_busy = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(960, 540, Image.INTERPOLATE_BILINEAR)
	img.save_jpg(ProjectSettings.globalize_path(OUT + "%04d_%s.jpg" % [int(now() * 10.0), Main.S.keys()[main.state] if main.state >= 0 else "x"]), 0.85)
	_busy = false


func until(cond: Callable, sec: float) -> bool:
	var end := now() + sec
	while now() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func at_state(s: int) -> Callable:
	return func() -> bool: return main.state == s


func _ready() -> void:
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for f in DirAccess.get_files_at(OUT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OUT + f))
	for p in [SAVE, CFG]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	_t0 = Time.get_ticks_msec()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.save_path = SAVE
	main.settings_path = CFG
	main.species_seed_override = "4021"
	main.fullscreen_apply = false
	add_child(main)
	await wait(4.0)
	await play()
	say("DONE")
	for p in [SAVE, CFG]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	get_tree().quit()


func play() -> void:
	say("title")
	await click(main.title.gap_rect().get_center())
	if not await until(at_state(Main.S.CREATE), 20.0):
		say("STUCK on the title")
		return
	for i in 5:
		if not await island(i):
			return
	await the_ending()
	await loose()


func island(i: int) -> bool:
	say("island %d: creator" % (i + 1))
	await wait(5.0)
	for go in 6:
		await until(func() -> bool: return not main.creator.any_busy(), 6.0)
		say("  release: %s, %d clay left" % [Species.label(main.creator.build.mask), main.creator.clay_left()])
		await click(main.hud._release_rect().get_center())
		if not await until(at_state(Main.S.RUN), 6.0):
			say("STUCK: Release did nothing")
			return false
		var t := now()
		var slow := i == 0 and go == 0
		if not slow:
			await wait(6.0)
			if main.run.speed_mult == 1:
				await key(KEY_SPACE)
			if await until(func() -> bool: return main.hud.show_skip or main.state == Main.S.RESULT, 240.0) and main.state == Main.S.RUN:
				await wait(1.0)
				if main.hud.show_skip:
					say("  skip at %d home, %d alive" % [main.hud.home, main.hud.left])
					await click(main.hud._skip_rect().get_center())
		if not await until(at_state(Main.S.RESULT), 240.0):
			say("STUCK: the run does not end")
			return false
		say("  run took %.1f s (%s): %s" % [now() - t, "1x" if slow else "4x after 6 s", " / ".join(main.lines)])
		await wait(4.0)
		if i == 1 and main.won:
			await click(main.hud._link_rect().get_center())
			await wait(3.0)
			var ids := main.run.homed_animals()
			await click(main.run.screen_of(ids[ids.size() / 2]))
			await wait(3.0)
		if main.won:
			await click(main.hud._button_rect().get_center())
			if i == 4:
				return await until(at_state(Main.S.ENDING), 40.0)
			await until(at_state(Main.S.TABLE), 10.0)
			say("  table")
			if not await until(func() -> bool: return main.table.input_enabled, 30.0):
				say("STUCK: the table takes no input")
				return false
			say("  table takes clicks")
			await wait(4.0)
			var p := screen_of(main.table.stand_world(i + 1))
			await motion(p)
			await wait(2.5)
			await click(p)
			if not await until(at_state(Main.S.CREATE), 15.0):
				say("STUCK: the next gap did not open")
				return false
			return true
		var bit := int(main.why.culprit.get(main.rec.main_cause(), 0))
		await click(main.hud._button_rect().get_center())
		await until(at_state(Main.S.CREATE), 10.0)
		await wait(3.0)
		var g := ResultText.gene_index(bit)
		if g < 0 or not main.creator.worn(g):
			say("STUCK: nothing is blamed")
			return false
		await motion(main.hud._bead_pos(g))
		await wait(2.5)
		say("  hint: %s" % main.hud.hint.replace("\n", " / "))
		await click(main.hud._bead_pos(g))
		await wait(2.0)
	say("STUCK: island %d was not won in six runs" % (i + 1))
	return false


func the_ending() -> void:
	say("ending")
	var e: Ending = main.ending
	await until(func() -> bool: return e.state == Ending.S.CHOOSE, 40.0)
	say("  it waits for a choice")
	await wait(4.0)
	await key(KEY_RIGHT)
	await wait(1.0)
	await key(KEY_ENTER)
	await until(func() -> bool: return e.state == Ending.S.STRIP or e.state == Ending.S.MORPH, 40.0)
	say("  stripping")
	await wait(3.0)
	for k in 12:
		if e._view == null or e._view.shown == 0 or e.state != Ending.S.STRIP:
			break
		var hit := find_part(e)
		if hit != Vector2.INF:
			await click(hit)
		await wait(2.0)
	await until(func() -> bool: return e.state == Ending.S.WAIT_ROLL, 40.0)
	say("  the ball waits")
	await wait(5.0)
	await click(screen_of(e.to_global(e._view.position + Vector3(0, 0.55, 0))))
	await until(func() -> bool: return e.state == Ending.S.CREDITS, 60.0)
	say("  credits")
	await wait(9.0)
	await key(KEY_ENTER)
	await until(at_state(Main.S.TABLE), 20.0)
	say("table after the ending")
	await wait(4.0)


func loose() -> void:
	await key(KEY_ENTER)
	await wait(3.0)
	say("  seed line open: %s" % main.table.seed_line_open())
	await key(KEY_ENTER)
	if await until(at_state(Main.S.CREATE), 40.0):
		say("loose island: creator")
		await wait(5.0)
		await click(main.hud._release_rect().get_center())
		await wait(8.0)
	else:
		say("STUCK: no loose island")


# --- real input

func motion(p: Vector2) -> void:
	main.hud.test_mouse = p
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	get_viewport().push_input(ev, true)
	await frames(2)


func button(p: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = p
	ev.global_position = p
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	get_viewport().push_input(ev, true)
	await frames(2)


func click(p: Vector2) -> void:
	await motion(p)
	await button(p, true)
	await button(p, false)


func drag_hold(a: Vector2, b: Vector2, steps := 12) -> void:
	await motion(a)
	await button(a, true)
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


func key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		get_viewport().push_input(ev, true)
		await frames(2)


func screen_of(world: Vector3) -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(world)


func find_part(e: Ending) -> Vector2:
	var cam := get_viewport().get_viewport().get_camera_3d()
	var c := screen_of(e._view.global_position + Vector3(0, 0.5, 0))
	for r in range(0, 520, 20):
		for k in 24 if r > 0 else 1:
			var ang := TAU * k / 24.0
			var p: Vector2 = c + Vector2(cos(ang), sin(ang)) * r
			var h := e._view.part_at(cam.project_ray_origin(p), cam.project_ray_normal(p))
			if h.kind == "part":
				return p
	return Vector2.INF
