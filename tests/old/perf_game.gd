extends Node
## Frame time and video memory in the two heaviest scenes of the real game: island 5 with fourteen animals running and four natives
## standing about, the ending with twelve different species in the ring,
## and the finished table with five species on the pieces and twelve on pebbles.
## 5 s at the 60 fps cap, then 5 s with no cap, each. Passes at 60 fps and under 700 MB.
##   python tools/gpu_run.py --timeout 150 -- res://tests/old/perf_game.tscn
var main: Main
var bad := 0


func _ready() -> void:
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 60
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.autostart = false
	main.fullscreen_apply = false
	main.species_seed_override = "perf"
	add_child(main)
	await frames(3)
	await island5()
	await ending12()
	await full_table()
	print("PERF ", "ok" if bad == 0 else "FAILED %d" % bad)
	get_tree().quit(bad)


func frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func measure(label: String, seconds: float, cond := Callable()) -> void:
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for phase in 2:
		Engine.max_fps = 60 if phase == 0 else 0
		await frames(40)
		var times := PackedFloat64Array()
		var gpu := PackedFloat64Array()
		var t := 0.0
		while t < seconds:
			await get_tree().process_frame
			var d := get_process_delta_time()
			times.append(d)
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			t += d
		var sum := 0.0
		var worst := 0.0
		for d in times:
			sum += d
			worst = maxf(worst, d)
		var gsum := 0.0
		for g in gpu:
			gsum += g
		var avg := sum / times.size()
		print("%s, %s: %d frames, average %.2f ms (%.0f fps), worst %.2f ms, GPU %.2f ms" % [label, "capped at 60" if phase == 0 else "uncapped", times.size(), avg * 1000.0, 1.0 / avg, worst * 1000.0, gsum / gpu.size()])
		if phase == 0 and avg > 1.0 / 58.0:
			bad += 1
			print("FAIL  %s is under 58 fps when capped" % label)
	Engine.max_fps = 60
	var vram := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	var tex := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0
	var buf := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0
	print("%s: video memory %.0f MB (textures %.0f MB, buffers %.0f MB), draw calls %d" % [label, vram, tex, buf, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	if vram >= 700.0:
		bad += 1
		print("FAIL  %s uses %.0f MB, limit 700" % [label, vram])


func island5() -> void:
	main.game.done = 4
	main.start_island(4)
	await frames(10)
	main.view.reveal_all(0.0)
	var waited := 0.0
	while main.natives.shown_count() < 4 and waited < 10.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	print("natives standing: %d of %d, found places %d" % [main.natives.shown_count(), main.natives.animals.size(), main.natives.places.size()])
	await get_tree().create_timer(1.0).timeout
	main.do_release()
	await frames(5)
	# let all fourteen come out of the nest, then measure while they walk
	var guard := 0
	main.time_scale = 0.4
	while main.state == Main.S.RUN and main.run.living_positions().size() < 14 and main.run.tick_f < 90.0 and guard < 4000:
		guard += 1
		await frames(1)
	main.run.speed_mult = 1
	var living := main.run.living_positions().size()
	print("island 5: %d animals alive on the island, natives %d, state %d, tick %.0f of %d" % [living, main.natives.shown_count(), main.state, main.run.tick_f, main.rec.ticks])
	main.time_scale = 0.12      # a slow, long playback so that the herd is on screen for the whole measurement
	await measure("island 5", 5.0)
	main.time_scale = 1.0


func ending12() -> void:
	main.game.done = 5
	main.game.made.clear()
	var masks := [3, 1, 10, 11, 35, 0, 7, 63, 5, 9, 17, 33]
	for i in 12:
		main.game.made.append({"seed": "perf%d" % i, "name": "Perf %d" % i, "key": "%d 000000 0,0,0" % masks[i], "balls": [], "places": {}, "island": i % 5, "home": 8})
	main.go(Main.S.TABLE)
	await get_tree().create_timer(1.0).timeout
	main._start_ending()
	var waited := 0.0
	while main.ending.state != Ending.S.CHOOSE and waited < 20.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	await get_tree().create_timer(2.5).timeout
	print("ending: %d species in the ring" % main.ending._actors.size())
	await measure("ending, 12 species", 5.0)


func full_table() -> void:
	main.game.ended = true
	main.game.final = {"seed": "perf0", "name": "Perf 0"}
	main.game.pebbles.clear()
	for i in 12:
		var row := Loose.row_from("perf %d" % i, 0, 3, [1, 3])
		main.game.pebbles.append({"seed": row.seed, "row": row, "name": "P", "species_seed": "peb%d" % i, "key": "%d 000000 0,0,0" % [3, 1, 10, 11, 35, 5, 7, 63, 9, 12, 17, 33][i], "balls": [], "places": {}, "clay": 5})
	main.go(Main.S.TABLE)
	await get_tree().create_timer(1.5).timeout
	print("table: %d pebbles" % main.table.pebble_count())
	await measure("table, 17 species", 5.0)
