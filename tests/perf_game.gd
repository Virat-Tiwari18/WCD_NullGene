extends "res://tests/look_journey.gd"
## How fast the real game runs: an island with the bot at the keys, no frame cap. Prints the middle, the slowest 1 % and the worst frame.
##   python tools/gpu_run.py --timeout 90 -- res://tests/perf_game.tscn --max-fps 0 [-- at=2 seconds=25]


func _ready() -> void:
	var at := 2
	var seconds := 25.0
	for q in OS.get_cmdline_user_args():
		if q.begins_with("at="): at = int(q.get_slice("=", 1))
		if q.begins_with("seconds="): seconds = float(q.get_slice("=", 1))
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_position(Vector2i.ZERO)
	g = load("res://scenes/wild.tscn").instantiate()
	g.autostart = false
	add_child(g)
	await _wait(0.5)
	g.begin(RunPlan.FIRST, at)
	await _until(func() -> bool:
		if g.get("_odd") != null: g.get("_odd").picked.emit(Odd.QUICK)
		return g.state == WildGame.S.PLAY, 40.0)
	await _until(func() -> bool: return g.camera != null and not g.camera.arriving(), 20.0)
	await _wait(1.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	g.brain = _think
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var times: Array[float] = []
	var gpu: Array[float] = []
	var was := Time.get_ticks_usec()
	var end := was + int(seconds * 1e6)
	while Time.get_ticks_usec() < end and g.state == WildGame.S.PLAY:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - was) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
		was = now
	times.sort()
	gpu.sort()
	var n := times.size()
	print("island %d: %d frames, middle %.1f ms (%.0f a second), slowest 1 %% %.1f ms, worst %.1f ms; picture card middle %.1f ms; video memory %d MB" % [at + 1, n, times[n / 2], 1000.0 / times[n / 2],
		times[n * 99 / 100], times[n - 1], gpu[n / 2], int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)])
	get_tree().quit()
