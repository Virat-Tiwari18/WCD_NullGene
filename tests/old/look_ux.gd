extends Node
## The 18 captures of the whole game, 1920 x 1080, to docs/captures/. Fixed seeds, so they can be repeated.
##   python tools/gpu_run.py --timeout 240 -- res://tests/old/capture.tscn
## It drives the real main.tscn with its own save and settings files and never touches the player's.
const OUT := "res://.local/shots/ux/"
const SAVE := "user://ux_save.json"
const CFG := "user://ux_settings.cfg"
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
	main.game.made.append({"seed": "capture0", "name": "Bobble", "key": "3 000000 0,0,0", "balls": [], "places": {}, "island": 0, "home": 1})
	main.first_run = false
	main.game.done = 0
	main.start_island(0)
	await wait(2.5)
	await motion(main.hud._bead_pos(1))
	await wait(0.5)
	await snap("a_hint_legs")
	await click(main.hud._bead_pos(1))
	await wait(1.5)
	await snap("b_legs_off")
	await click(main.hud._bead_pos(1))
	await wait(1.5)
	main.do_release()
	await frames(3)
	await play_to(60.0)
	await wait(1.5)
	await click(main.hud._whistle_rect().get_center())
	var f := Vector2(-6, 2)
	await play_to(60.0)
	await wait(1.5)
	await motion(screen_of(Vector3(f.x, main.view.ground(f), f.y)))
	await wait(0.6)
	await snap("c_aiming")
	await click(screen_of(Vector3(f.x, main.view.ground(f), f.y)))
	main.time_scale = 1.0
	await wait(1.0)
	main.time_scale = 0.0
	await wait(1.0)
	print("ring ", main._called.visible, main._called.at, " aim ", main.aiming)
	await snap("d_called")
	await motion(main.hud._speed_rect().get_center())
	await wait(0.3)
	await snap("e_speed_hover")
	main.time_scale = 6.0
	while main.state == Main.S.RUN:
		await frames(1)
	main.time_scale = 1.0
	await wait(2.6)
	await snap("f_called_result")
	main.game.done = 1
	await start_run(1, 3)
	main.time_scale = 6.0
	while main.state == Main.S.RUN:
		await frames(1)
		if main.run._homed == 5 and not _first_death:
			_first_death = true
			main.time_scale = 0.0
			await snap("g_five_home")
			main.time_scale = 6.0
	main.time_scale = 1.0
	await wait(2.6)
	await snap("h_win_result")
	main.game.done = 4
	main.game.fossils = 31
	main.start_island(4)
	await wait(2.5)
	await motion(main.hud._bead_pos(5))
	await wait(0.5)
	await snap("i_beads_five")
	main.settings.open()
	await wait(0.5)
	await snap("j_settings")
	main.settings.close()
	main.queue_free()
	await frames(5)
	await new_main()
	await wait(2.0)
	main.title._ask()
	await wait(0.5)
	await snap("k_erase")
	main.queue_free()
	await frames(5)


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
