extends Node
## The table in the practice island and on an island for somebody new, as it comes up in the game: nothing done, the hand that shows how, the words.
##   python tools/gpu_run.py --timeout 200 -- res://tests/look_table.tscn
const OUT := "res://.local/shots/hands3/"

var game: WildGame


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	game = WildGame.new()
	game.autostart = false
	add_child(game)
	await _wait(0.3)
	game.save = WildSave.new("")
	game.flights = false
	for new: bool in [false, true]:
		var n := "new_" if new else ""
		game.settings.fresh = new
		for word: String in [RunPlan.LESSON, "thorns7"]:
			game.begin(word)
			await _play()
			var where := "lesson" if word == RunPlan.LESSON else "island"
			if word == RunPlan.LESSON:
				while game.lesson.now() != "lay": game.lesson._next()
			else:
				game.sim.missing = game.sim.isl.barrier
			game.sim.hearts = 6.0
			game.open_table()
			await _wait(1.6)
			await _shot(n + where + "_1")
			await _wait(2.3)
			await _shot(n + where + "_2_how")
			if word == RunPlan.LESSON:
				await _wait(9.6)
				await _shot(n + where + "_3_words")
			var sh := game.shaper
			var want := sh.wanted()[0]
			var from := sh._marks.slot_rect(want).get_center()
			var to: Vector2 = sh._screen(sh._spine_field().skin_at(0.5, Vector3(0.8, -0.5, 0.0).normalized()))
			await _move(from)
			await _button(true, from)
			for k in 20: await _move(from.lerp(to, (k + 1) / 20.0))
			await _button(false, to)
			await _wait(1.0)
			print(n, where, ": want ", Kin.FAMILIES[want], ", step now ", sh.kin.step(want), ", open ", sh.open_question(), ", clay ", sh.used_clay(), "/", sh.clay, ", passes ", sh.kin.passes(game.sim.isl.barrier))
			await _shot(n + where + "_4_put_on")
			sh.finish(0)
			await _wait(2.5)
			await _shot(n + where + "_5_eggs")
	get_tree().quit()


func _play() -> void:
	var t := 0.0
	while game.state != WildGame.S.PLAY and t < 60.0:
		await _wait(0.2)
		t += 0.2
	await _wait(0.6)


func _move(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	get_viewport().push_input(e, true)
	await get_tree().process_frame


func _button(down: bool, at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	e.global_position = at
	get_viewport().push_input(e, true)
	await get_tree().process_frame


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path(OUT + n + ".jpg"), 0.9)
