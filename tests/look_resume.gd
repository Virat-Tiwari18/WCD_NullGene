extends Node
## A run saved by an older version goes on in this one. Works on copies in .local/saves_copy/, never on the player's own files.
##   python tools/gpu_run.py --timeout 150 -- res://tests/look_resume.tscn
const OUT := "res://.local/shots/hands4/"
const FROM := "res://.local/saves_copy/"

var game: WildGame


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	game = WildGame.new()
	game.autostart = false
	add_child(game)
	await _wait(0.3)
	game.flights = false
	for n: String in ["wild", "wild_first"]:
		game.settings.fresh = n == "wild_first"
		game.save = WildSave.new(FROM + n + ".json")
		print(n, ": has a run ", game.save.has_run())
		game.resume()
		var t := 0.0
		while game.state != WildGame.S.PLAY and t < 60.0:
			await _wait(0.2)
			t += 0.2
		await _wait(2.0)
		print(n, ": playing, island ", game.at, ", generation ", game.line.back().generation, ", parts ", game.line.back().design.parts.size(), ", steps ", game.line.back().steps)
		await _shot("resume_" + n)
		game.sim.missing = game.sim.isl.barrier
		game.sim.hearts = 6.0
		game.open_table()
		await _wait(2.0)
		await _shot("resume_%s_table" % n)
		var sh := game.shaper
		print(n, ": at the table, clay ", sh.used_clay(), " of ", sh.clay, ", wants ", sh.wanted(), ", question open ", sh.open_question())
		sh.add_part(sh.wanted()[0])
		await _wait(1.0)
		print(n, ": put on, question open ", sh.open_question(), ", clay ", sh.used_clay(), " of ", sh.clay)
		sh.finish(0)
		await _wait(3.0)
		await _shot("resume_%s_eggs" % n)
	get_tree().quit()


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path(OUT + n + ".jpg"), 0.9)
