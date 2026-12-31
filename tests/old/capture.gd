extends Node
## The captures of the whole game, 1920 x 1080, to docs/captures/. Fixed seeds, so they can be repeated.
##   python tools/gpu_run.py --timeout 240 -- res://tests/old/capture.tscn
## It drives the real main.tscn with its own save and settings files and never touches the player's.
const OUT := "res://docs/captures/"
const SAVE := "user://capture_save.json"
const CFG := "user://capture_settings.cfg"
var main: Main
var studio: Studio
var saved := 0
var _first_death := false


func _ready() -> void:
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for p in [SAVE, CFG]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	await _moulded_five()
	await _game()
	print("CAPTURE done, %d images" % saved)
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


# ----------------------------------------------------------------------------------------------- real input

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


# ----------------------------------------------------------------------------------------------- 05: five moulded bodies

const FORMS := {
	"long": [Vector4(0, 0.75, 0.36, 1), Vector4(0, 0.25, 0.42, 1), Vector4(0, -0.25, 0.42, 1), Vector4(0.03, -0.75, 0.36, 1)],
	"swan": [Vector4(0.05, 0.45, 0.28, 1), Vector4(0, 0.10, 0.50, 1), Vector4(0.30, -0.40, 0.26, 1), Vector4(0.95, -0.62, 0.30, 1)],
	"tail": [Vector4(0.45, 1.10, 0.13, 1), Vector4(0.0, 0.45, 0.34, 1), Vector4(0, -0.05, 0.50, 1), Vector4(0.05, -0.30, 0.42, 1)],
	"pancake": [Vector4(0, 0.35, 0.26, 1.8), Vector4(0, 0.12, 0.30, 1.9), Vector4(0, -0.12, 0.30, 1.9), Vector4(0, -0.35, 0.26, 1.8)],
	"hump": [Vector4(-0.10, 0.60, 0.30, 1), Vector4(0.35, 0.22, 0.42, 1), Vector4(0.30, -0.22, 0.42, 1), Vector4(-0.12, -0.62, 0.32, 1)],
}


func _moulded_five() -> void:
	studio = Studio.new()
	add_child(studio)
	await frames(3)
	var vs: Array[CreatureView] = []
	var names := FORMS.keys()
	for i in names.size():
		var v := CreatureView.new()
		add_child(v)
		v.setup(Build.of([3, 1, 5, 3, 1][i]), Looks.roll("capture%d" % i), CreatureView.Detail.STAR)
		var balls: Array[Vector4] = []
		balls.assign(FORMS[names[i]])
		v.set_form(balls)
		v.position = Vector3((i - 2.0) * 2.3, Studio.TABLE_Y, 0.0)
		v.rotation.y = PI - 0.6
		v.look_at_point(Vector3(-3, 1, 6))
		vs.append(v)
	studio.rig.frame(Vector3(0, Studio.TABLE_Y + 0.8, 0), 14.0, 0.0, 14.0, 0.0)
	for f in 40:
		for v in vs:
			v.pose({"dt": 0.016, "time": f * 0.016, "state": RunRecord.State.WAIT})
		await frames(1)
	await snap("05_moulded_five")
	for v in vs:
		v.queue_free()
	studio.queue_free()
	await frames(3)


# ----------------------------------------------------------------------------------------------- the game

func new_main() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.save_path = SAVE
	main.settings_path = CFG
	main.species_seed_override = "capture"
	main.fullscreen_apply = false
	add_child(main)
	await frames(3)


## Play on at `speed` until a tick, then freeze the playback so the picture is exact.
func play_to(tick: float, speed := 1.6) -> void:
	main.time_scale = speed
	var guard := 0
	while main.state == Main.S.RUN and main.run.tick_f < tick and guard < 3000:
		guard += 1
		await frames(1)
	main.time_scale = 0.0


func first_event(ev: int, from := 0) -> int:
	for e in main.rec.events:
		if int(e.ev) == ev and int(e.t) >= from:
			return int(e.t)
	return -1


func start_run(i: int, mask := -1) -> void:
	main.start_island(i)
	await wait(1.8)
	if mask >= 0 and main.creator.build.mask != mask:
		for g in 6:
			if (main.creator.build.mask & (1 << g) != 0) != (mask & (1 << g) != 0):
				main.toggle_part(g)
				await wait(1.5)
	main.do_release()
	await frames(3)


func _game() -> void:
	await new_main()
	await wait(2.5)
	await snap("01_title")
	main.title.start()
	await wait(7.5)          # the intro pulls in from far away over about 3.5 s after the fade
	await snap("02_first_island_blank")
	# the first release by the real button
	await click(main.hud._release_rect().get_center())
	main.run.first_death.connect(func(_c: int, _w: int) -> void: _first_death = true)
	var rec := main.rec
	var gust := first_event(RunRecord.Ev.GUST, int(rec.ticks * 0.2))   # a later one: more land is out by then
	await play_to(float(gust) + 14.0 if gust >= 0 else rec.ticks * 0.3)
	await snap("07_gust")
	main.time_scale = 1.6
	await play_to(rec.ticks * 0.5)
	await snap("06_reveal_half")
	main.time_scale = 1.6
	var guard := 0
	while not _first_death and main.state == Main.S.RUN and guard < 3000:
		guard += 1
		await frames(1)
	await wait(0.35)
	main.time_scale = 0.0
	await snap("08_first_death")
	main.time_scale = 4.0
	while main.state == Main.S.RUN:
		await frames(1)
	main.time_scale = 1.0
	await wait(2.6)
	await snap("09_result_island1")

	# the creator after a loss, then the pull
	await click(main.hud._button_rect().get_center())
	await wait(2.2)
	await snap("03_creator_starter")
	var k := main.creator.view.kit
	var L: Dictionary = k.legs[0]
	var lp := screen_of(main.creator.view.body.global_transform * ((L.hip as Vector3).lerp(L.ankle, 0.6) + Vector3(0, -0.02, 0)))
	await drag_hold(lp, lp + Vector2(110, 20), 10)
	await wait(0.25)
	await snap("04_pull_neck")
	await button(lp + Vector2(110, 20), false)
	await wait(1.0)

	# without its legs the same species wins: the lift
	if main.creator.build.mask & Species.LEGS != 0:
		main.toggle_part(CreatureView.LEGS)
		await wait(1.6)
	main.do_release()
	await frames(3)
	var lift := main.rec.lifted_at()
	await play_to(float(lift) + 26.0 if lift >= 0 else main.rec.ticks * 0.8)
	await snap("18_win_lift")
	main.time_scale = 4.0
	while main.state == Main.S.RUN:
		await frames(1)
	main.time_scale = 1.0
	await wait(2.6)
	await click(main.hud._link_rect().get_center())
	await wait(2.2)
	await motion(Vector2(200, 200))
	await click(main.run.screen_of(main.run.homed_animals()[2]))
	await wait(1.2)
	await motion(Vector2(200, 200))
	await wait(0.6)
	await snap("28_who_carries_on")

	# the table with three pieces
	main.game.done = 3
	main._table_fresh = -1               # the win above already happened: no piece is still on its way down
	for i in 3:
		main.game.made.append({"seed": "capture%d" % i, "name": "Bobble", "key": ["3 000000 0,0,0", "1 000000 0,0,0", "10 000000 0,0,0"][i], "balls": [], "places": {}, "island": i, "home": 9 + i})
	main.go(Main.S.TABLE)
	await wait(2.5)
	await snap("13_table_three")

	# the bog and the stalker, with the starters that lose there
	main.game.done = 1
	await start_run(1)
	var bog := first_event(RunRecord.Ev.BOG_IN)
	await play_to(float(bog) + 6.0 if bog >= 0 else main.rec.ticks * 0.4, 1.6)
	await snap("10_bog")
	main.time_scale = 4.0
	main.game.done = 2
	main.go(Main.S.TABLE)
	main.time_scale = 1.0
	await wait(0.5)
	await start_run(2)
	var lock := first_event(RunRecord.Ev.LOCK)
	await play_to(float(lock) + 8.0 if lock >= 0 else main.rec.ticks * 0.4, 1.6)
	await snap("11_stalker_lock")
	main.time_scale = 1.0
	main.go(Main.S.TABLE)
	await wait(0.5)

	# natives
	main.start_island(0)
	await wait(1.0)
	main.view.reveal_all(0.5)
	await wait(3.5)
	var centre := Vector3.ZERO
	var n := 0
	for a in main.natives.animals:
		centre += (a.view as Node3D).global_position
		n += 1
	if n > 0:
		centre /= float(n)
		main.studio.rig.frame(centre + Vector3(0, 0.4, 0), 11.0, main.view.best_yaw(), 36.0, 0.0)
	main.hud.visible = false
	await wait(0.8)
	await snap("12_natives")
	main.hud.visible = true

	# the taken part
	main.game.done = 4
	main.start_island(4)
	await wait(2.5)
	await snap("14_taken_part")

	# the ending
	main.game.done = 5
	for i in 12:
		main.game.made.append({"seed": "ring%d" % i, "name": "Ring %d" % i, "key": ["3 000000 0,0,0", "1 000000 0,0,0", "10 000000 0,0,0", "11 000000 0,0,0", "35 000000 0,0,0", "0 000000 0,0,0"][i % 6], "balls": [], "places": {}, "island": i % 5, "home": 8 if i < 5 else 3})
	main.go(Main.S.TABLE)
	await wait(1.5)
	var cur := main.looks
	var cur_balls: Array = main.balls
	for g in 6:
		main.game.line.append({"balls": cur_balls, "places": cur.places(), "key": main.build.key(), "generation": g + 1})
		cur = cur.vary("line:%d" % g, 3 + g, main.build.mask)
		cur_balls = Looks.vary_balls("line:%d" % g, 3 + g, cur_balls, main.build.form)
	main.game.generation = 7
	main._start_ending()
	await until(func() -> bool: return main.ending != null and main.ending.state == Ending.S.CHOOSE, 1500)
	await wait(2.0)
	await snap("15_ending_choose")
	await key(KEY_RIGHT)
	await key(KEY_ENTER)
	await until(func() -> bool: return main.ending.state == Ending.S.STRIP, 600)
	await wait(2.2)
	var e := main.ending
	var hit := find_part(e)
	if hit != Vector2.INF:
		await click(hit)
		await wait(1.6)
	await snap("16_ending_strip")
	var guard2 := 0
	while e._view != null and e._view.shown != 0 and guard2 < 40:
		guard2 += 1
		var h := find_part(e)
		if h == Vector2.INF:
			await frames(10)
			continue
		await click(h)
		await wait(1.2)
	await until(func() -> bool: return e.state == Ending.S.WAIT_ROLL, 1500)
	await wait(0.6)
	await click(screen_of(e.to_global(e._view.position + Vector3(0, 0.55, 0))))
	await until(func() -> bool: return not e._line_views.is_empty(), 2000)
	await wait(2.0)
	await snap("29_ancestors")
	await until(func() -> bool: return e.state == Ending.S.CREDITS, 2000)
	await wait(1.0)
	await snap("17_ending_fits")
	main.queue_free()
	await frames(3)


func until(cond: Callable, max_frames: int) -> void:
	for _i in max_frames:
		if cond.call():
			return
		await get_tree().process_frame


func find_part(e: Ending) -> Vector2:
	if e._view == null:
		return Vector2.INF
	var cam := get_viewport().get_camera_3d()
	var c := screen_of(e._view.global_position + Vector3(0, 0.5, 0))
	for r in range(0, 520, 20):
		for k in 24 if r > 0 else 1:
			var ang := TAU * k / 24.0
			var p: Vector2 = c + Vector2(cos(ang), sin(ang)) * r
			var h := e._view.part_at(cam.project_ray_origin(p), cam.project_ray_normal(p))
			if h.kind == "part":
				return p
	return Vector2.INF
