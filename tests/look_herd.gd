extends Node
## Twelve animals on five pairs of legs each: does the picture keep up? And the page with the keys.
##   python tools/gpu_run.py --timeout 100 -- res://tests/look_herd.tscn
const OUT := "res://.local/shots/hands3/"

var game: WildGame


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	game = WildGame.new()
	game.autostart = false
	add_child(game)
	await _wait(0.3)
	game.save = WildSave.new("")
	game.flights = false
	for pairs: int in [2, 5]:
		game.plan = RunPlan.make("herd1", [], false)
		var k := game.plan.bare()
		k.null_gene = Kin.ARMS
		var sh := Shaper.new()
		add_child(sh)
		sh.open(k, 12, -1, 0.0, null, true)
		sh.add_part(Kin.EYES)
		sh.add_part(Kin.MOUTH)
		for i in pairs: sh.add_part(Kin.LEGS, 0.9 - 0.8 * i / maxi(pairs - 1, 1), sh.kin.design.local_dir(0.9 - 0.8 * i / maxi(pairs - 1, 1), Vector3(0.8, -0.5, 0.0)))
		game.line.assign([sh.kin])
		sh.queue_free()
		game.travel(0, 2.0, 12)
		var t := 0.0
		while game.state != WildGame.S.PLAY and t < 60.0:
			await _wait(0.2)
			t += 0.2
		var go := WildSim.Wish.new()
		var n := [0]
		game.brain = func(_s: WildSim) -> WildSim.Wish:
			n[0] += 1
			go.move = Vector2.from_angle(n[0] * 0.01)
			return go
		await _wait(3.0)
		var worst := 0.0
		var sum := 0.0
		var count := 0
		var last := Time.get_ticks_usec()
		while count < 300:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var ms := (now - last) / 1000.0
			last = now
			worst = maxf(worst, ms)
			sum += ms
			count += 1
		print("%d pairs of legs, pack %d: %.1f ms a frame (%.0f fps), worst %.1f ms" % [pairs, game.sim.pack().size(), sum / count, 1000.0 * count / sum, worst])
		await _shot("herd_%d" % pairs)
	game.settings.open()
	await _wait(0.4)
	var e := InputEventKey.new()
	for row in 8:
		if game.settings.get("_at") != null: break
	await _shot("settings")
	game.settings._help.visible = true
	await _wait(0.3)
	await _shot("keys")
	get_tree().quit()


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path(OUT + n + ".jpg"), 0.9)
