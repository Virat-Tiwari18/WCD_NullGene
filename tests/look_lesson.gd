extends Node
## The start of the game as a player gets it: whose game it is, the title, the practice island played by a bot that does what it is told, its end.
## Pictures of every task in .local/shots/lesson/, never the player's files.
##   python tools/gpu_run.py --timeout 300 -- res://tests/look_lesson.tscn [-- title]

const OUT := "res://.local/shots/lesson/"
var g: WildGame
var bot: Variant
var _at := -1


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_position(Vector2i.ZERO)
	var o := Opening.new()
	add_child(o)
	await _wait(1.4)
	await _big("00_opening")
	g = load("res://scenes/wild.tscn").instantiate()
	g.autostart = false
	add_child(g)
	g.to_title()
	await o.over
	await _wait(1.0)
	await _big("01_title")
	for b in g.title._round: b.visible = false                # for the cover of the document
	await _big("title_plain")
	for b in g.title._round: b.visible = true
	g.title._step(1)
	await _wait(0.3)
	await _big("02_title_focus")
	var had := g.title
	had._to(had._main)
	# the same with a run in the save
	g.save.run = {"seed": RunPlan.FIRST}
	g.save.practised = true
	g.to_title()
	await _wait(1.0)
	await _big("03_title_later")
	g.title._ask()
	await _wait(0.3)
	await _big("04_title_ask")
	if OS.get_cmdline_user_args().has("title"):
		get_tree().quit()
		return
	g.save.run = {}
	g.save.practised = false
	g.to_title()
	await _wait(0.8)
	g.title.start()
	await _until(func() -> bool: return g._card != null, 20.0)
	await _wait(1.0)
	await _big("05_card")
	await _until(func() -> bool: return g.state == WildGame.S.PLAY, 60.0)
	await _wait(1.0)
	await _big("06_flight")
	await _until(func() -> bool: return not g.camera.arriving(), 20.0)
	bot = load("res://tests/lesson_bot.gd").new(g.sim, g.lesson)
	g.brain = func(_s: WildSim) -> WildSim.Wish: return bot.wish() if g.lesson.step_t > 2.2 else WildSim.Wish.new()
	var t := Time.get_ticks_msec()
	while g.lesson and g.state != WildGame.S.WON and Time.get_ticks_msec() - t < 200000:
		await get_tree().process_frame
		if g.lesson and g.lesson.at != _at and g.lesson.step_t > 1.7:
			_at = g.lesson.at
			await _big("1%02d_%s" % [_at, g.lesson.now()])
		if g.state == WildGame.S.TABLE:
			await _table()
	print("lesson ends: ", g.sim.over if g.sim else "-", " state ", WildGame.S.keys()[g.state])
	await _wait(5.5)
	await _big("130_done")
	await _until(func() -> bool: return g.plan.seed_text == RunPlan.FIRST, 20.0)
	await _wait(3.6)
	await _big("131_journey")
	print("the journey starts: ", g.plan.seed_text, " practised ", g.save.practised)
	get_tree().quit()


## With a bot the game opens no table: do what it does for a player.
func _table() -> void:
	var brain := g.brain
	g.brain = Callable()
	g.state = WildGame.S.PLAY
	g.open_table()
	await _wait(2.0)
	await _big("120_table")
	g.shaper.choose(Kin.LEGS)
	await _wait(1.5)
	await _big("121_table_legs")
	g.shaper.done.emit(g.shaper.kin)
	await _until(func() -> bool: return g.state == WildGame.S.PLAY, 10.0)
	g.brain = brain
	g.input.enabled = false


func _wait(t: float) -> void: await get_tree().create_timer(t).timeout


func _until(what: Callable, limit := 40.0) -> void:
	var t := Time.get_ticks_msec()
	while not what.call() and Time.get_ticks_msec() - t < limit * 1000.0: await get_tree().process_frame
	if not what.call(): print("TIMEOUT")


func _big(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OUT + what + ".jpg", 0.92)
