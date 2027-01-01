extends Node3D
## Windowed capture of the table, ending, title, settings and natives. PNGs go to .local/shots/table/ and .local/shots/title/.
##   python tools/gpu_run.py --timeout 300 -- res://tests/old/look_stage2.tscn [-- only=table|ending|title|settings|natives]
var TABLE_OUT := "res://.local/shots/table/"
var TITLE_OUT := "res://.local/shots/title/"

var studio: Studio
var only := ""
var out := TABLE_OUT


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.get_slice("=", 1)
		elif a == "out=fix":
			TABLE_OUT = "res://.local/shots/fix/"
			TITLE_OUT = "res://.local/shots/fix/"
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	for d in [TABLE_OUT, TITLE_OUT]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
	Input.use_accumulated_input = false
	studio = Studio.new()
	add_child(studio)
	await frames(3)
	if only in ["", "title"]:
		await s_title()
	if only in ["", "table"]:
		await s_table()
	if only in ["", "ending"]:
		await s_ending()
	if only in ["", "settings"]:
		await s_settings()
	if only in ["", "natives"]:
		await s_natives()
	print("LOOK done")
	get_tree().quit()


func frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func snap(dir: String, name: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(dir + name + ".png"))
	print("saved ", dir, name)


func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	get_viewport().push_input(e, true)
	await frames(2)


func click(p: Vector2) -> void:
	await motion(p)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = p
		e.global_position = p
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		get_viewport().push_input(e, true)
		await frames(2)


func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		get_viewport().push_input(e, true)
		await frames(2)


func screen_of(world: Vector3) -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(world)


# ------------------------------------------------------------------------------------------------ title

func s_title() -> void:
	var t := Title.new()
	add_child(t)
	t.setup(studio.rig, Looks.roll("start"), true)
	await frames(2)
	t.begin()
	await wait(1.0)
	await snap(TITLE_OUT, "title")
	await motion(t.gap_rect().get_center())
	await wait(0.4)
	await snap(TITLE_OUT, "title_hover")
	t.start()
	await wait(0.3)
	await snap(TITLE_OUT, "title_letter_in")
	await wait(0.4)
	await snap(TITLE_OUT, "title_sat")
	await wait(1.1)
	await snap(TITLE_OUT, "title_falling")
	await wait(1.5)
	t.queue_free()
	await frames(2)


# ------------------------------------------------------------------------------------------------ table

const MADE: Array = [
	{"seed": "a1", "name": "Bobble", "key": "3 000000 0,0,0", "balls": [], "island": 0, "home": 8},
	{"seed": "b2", "name": "Mudlo", "key": "7 000000 0,0,0", "balls": [], "island": 1, "home": 9},
	{"seed": "c3", "name": "Gawump", "key": "15 000000 0,0,0", "balls": [], "island": 2, "home": 7},
	{"seed": "d4", "name": "Zelly", "key": "47 000000 0,0,0", "balls": [], "island": 3, "home": 7},
	{"seed": "e5", "name": "Pimmle", "key": "55 000000 0,0,0", "balls": [], "island": 4, "home": 8}]


func s_table() -> void:
	var tv := TableView.new()
	add_child(tv)
	await frames(2)
	tv.frame_table(studio.rig, 0.0)
	await wait(0.6)
	await snap(TABLE_OUT, "table_0")
	await motion(screen_of(tv.stand_world(0)))
	await wait(0.5)
	await snap(TABLE_OUT, "table_0_hover")
	tv.build(3)
	tv.set_residents(MADE)
	tv.set_labels(MADE)
	await wait(1.0)
	await motion(Vector2(40, 40))
	await snap(TABLE_OUT, "table_3")
	await motion(screen_of(tv.stand_world(1) + Vector3(0.5, 0, 0.3)))
	await wait(0.4)
	await snap(TABLE_OUT, "table_3_hover_set")
	await motion(screen_of(tv.stand_world(3)))
	await wait(0.5)
	await snap(TABLE_OUT, "table_3_hover_next")
	# a piece comes down
	await motion(Vector2(40, 40))
	tv.set_in(3)
	await wait(0.45)
	await snap(TABLE_OUT, "piece_coming")
	await wait(1.3)
	tv.set_residents(MADE)
	tv.announce(3, int(Campaign.ISLANDS[3].brings), Looks.roll("d4"))
	await wait(1.0)
	await snap(TABLE_OUT, "gift")
	await wait(1.0)
	await snap(TABLE_OUT, "gift_later")
	tv.hide_gift()
	tv.say("")
	tv.build(5)
	tv.set_residents(MADE)
	tv.set_labels(MADE)
	await wait(1.0)
	await snap(TABLE_OUT, "table_5")
	tv.queue_free()
	await frames(2)


# ------------------------------------------------------------------------------------------------ ending

func find_part(e: Ending) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	var c := screen_of(e._view.global_position + Vector3(0, 0.5, 0))
	for r in range(0, 520, 20):
		for k in 24 if r > 0 else 1:
			var ang := TAU * k / 24.0
			var p := c + Vector2(cos(ang), sin(ang)) * r
			var h := e._view.part_at(cam.project_ray_origin(p), cam.project_ray_normal(p))
			if h.kind == "part":
				return p
	return Vector2.INF


func until(cond: Callable, seconds: float) -> void:
	var t := 0.0
	while t < seconds and not cond.call():
		await get_tree().process_frame
		t += get_process_delta_time()


func s_ending() -> void:
	var tv := TableView.new()
	add_child(tv)
	var e := Ending.new()
	add_child(e)
	await frames(2)
	tv.build(5)
	tv.frame_table(studio.rig, 0.0)
	e.setup(studio.rig, tv, MADE, {})
	e.begin()
	await wait(1.0)
	await snap(TABLE_OUT, "ending_1_gap")
	await wait(3.0)
	await until(func() -> bool: return e.state == Ending.S.CHOOSE, 10.0)
	await wait(2.2)
	await snap(TABLE_OUT, "ending_2_choose")
	var a: Dictionary = e._actors[1]
	var p := screen_of(e.to_global(a.pos + Vector3(0, a.y + 0.3, 0)))
	await motion(p)
	await wait(0.4)
	await snap(TABLE_OUT, "ending_2_choose_hover")
	await click(p)
	await until(func() -> bool: return e.state == Ending.S.STRIP, 10.0)
	await wait(1.8)
	await snap(TABLE_OUT, "ending_3_strip_start")
	var n := 0
	while e._view.shown != 0 and n < 12:
		n += 1
		var hit := find_part(e)
		if hit == Vector2.INF:
			await wait(0.3)
			continue
		var before := e._parts_off
		if n == 3:
			# a pull in the middle: press, drag a little
			await motion(hit)
			var down := InputEventMouseButton.new()
			down.position = hit
			down.button_index = MOUSE_BUTTON_LEFT
			down.pressed = true
			down.button_mask = MOUSE_BUTTON_MASK_LEFT
			get_viewport().push_input(down, true)
			await frames(2)
			var c := screen_of(e._view.global_position + Vector3(0, 0.5, 0))
			var away := (hit - c).normalized()
			for k in 14:
				var m := InputEventMouseMotion.new()
				m.position = hit + away * (9.0 * (k + 1))
				m.relative = away * 9.0
				m.button_mask = MOUSE_BUTTON_MASK_LEFT
				get_viewport().push_input(m, true)
				await frames(2)
			await snap(TABLE_OUT, "ending_3_strip_pull")
			var up := InputEventMouseButton.new()
			up.position = hit
			up.button_index = MOUSE_BUTTON_LEFT
			up.pressed = false
			get_viewport().push_input(up, true)
			await frames(2)
			await wait(1.0)
			if e._parts_off == before:
				await click(hit)
		else:
			await click(hit)
		await until(func() -> bool: return e._parts_off > before, 3.0)
		await wait(0.9)
		if e._parts_off == 3:
			await snap(TABLE_OUT, "ending_3_strip_midway")
	await wait(0.8)
	await snap(TABLE_OUT, "ending_3_strip_done")
	await wait(1.4)
	await snap(TABLE_OUT, "ending_4_ball_morph")
	await until(func() -> bool: return e.state == Ending.S.WAIT_ROLL, 10.0)
	await wait(0.6)
	await snap(TABLE_OUT, "ending_5_ball_waits")
	var ball := e._view
	await click(screen_of(e.to_global(ball.position + Vector3(0, 0.55, 0))))
	await wait(1.9)
	await snap(TABLE_OUT, "ending_6_roll_early")
	await wait(1.3)
	await snap(TABLE_OUT, "ending_6_ball_on_rim")
	await wait(0.65)
	await snap(TABLE_OUT, "ending_6_ball_dropping")
	await wait(1.1)
	await snap(TABLE_OUT, "ending_7_ball_in_gap")
	await wait(1.8)
	await snap(TABLE_OUT, "ending_7_line")
	await until(func() -> bool: return e.state == Ending.S.CREDITS, 12.0)
	await wait(3.5)
	await snap(TABLE_OUT, "ending_8_credits")
	await key(KEY_ENTER)
	await wait(1.5)
	await motion(screen_of(tv.round_gap_world() + Vector3(0, 0.55, 0)))
	await wait(0.4)
	await snap(TABLE_OUT, "ending_9_back_on_table")
	e.queue_free()
	tv.queue_free()
	await frames(2)


# ------------------------------------------------------------------------------------------------ settings

func s_settings() -> void:
	var s := Settings.new("user://look_settings.cfg")
	s.apply_display = false
	add_child(s)
	await frames(2)
	s.open()
	await wait(0.5)
	await snap(TABLE_OUT, "settings")
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	await wait(0.2)
	await snap(TABLE_OUT, "settings_sound_row")
	s.queue_free()
	if FileAccess.file_exists("user://look_settings.cfg"):
		DirAccess.remove_absolute("user://look_settings.cfg")
	await frames(2)


# ------------------------------------------------------------------------------------------------ natives

func s_natives() -> void:
	var t := Tuning.new()
	for i in [0, 4]:
		var isl := Campaign.island(i, t)
		var view := IslandView.new()
		add_child(view)
		view.build(isl)
		var n := Natives.new()
		add_child(n)
		n.setup(view, isl, Looks.roll("start"), t)
		n.start_now()
		studio.rig.frame(Vector3(0, -0.3, 0), IslandView.FRAME_SIZE, view.best_yaw(), 34.0, 0.0)
		await wait(0.5)
		view.reveal_all(0.3)
		var herd := PackedVector2Array()
		for k in 70:
			n.update(0.033, herd, 0.0)
			await get_tree().process_frame
		await snap(TABLE_OUT, "natives_island_%d" % (i + 1))
		# a close view of the first native
		if n.animals.size() > 0:
			var p: Vector2 = n.animals[0].pos
			studio.rig.frame(Vector3(p.x, view.ground(p) + 0.3, p.y), 9.0, view.best_yaw(), 28.0, 0.0)
			for k in 20:
				n.update(0.033, herd, 0.0)
				await get_tree().process_frame
			await snap(TABLE_OUT, "natives_island_%d_close" % (i + 1))
		n.queue_free()
		view.queue_free()
		await frames(2)
