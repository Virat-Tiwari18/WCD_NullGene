extends Node3D
## 10 s orbit of island 5, fully revealed, no frame cap. Prints average and worst frame time and video memory.
## Passes at 60 fps (average 16.7 ms or better) and under 500 MB.
##   python tools/gpu_run.py --timeout 60 -- res://tests/perf_island.tscn --max-fps 0
const SECONDS := 10.0

var studio: Studio
var view: IslandView
var t := 0.0
var times := PackedFloat64Array()
var started := false
var warm := 0


func _ready() -> void:
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	studio = Studio.new()
	add_child(studio)
	view = IslandView.new()
	add_child(view)
	var t0 := Time.get_ticks_msec()
	view.build(Campaign.island(4, Tuning.new()))
	print("island 5 built in %d ms" % (Time.get_ticks_msec() - t0))
	view.reveal_all(0.0)
	view.set_wind(1.0)
	view.set_gaze(view.isl.stalker_face, false)
	studio.rig.frame(Vector3(0, -0.3, 0), IslandView.FRAME_SIZE, view.best_yaw(), 34.0, 0.0)


func _process(delta: float) -> void:
	warm += 1
	if warm < 60:
		return
	t += delta
	times.append(delta)
	studio.rig.yaw -= delta * TAU / SECONDS
	studio.rig._yaw_g = studio.rig.yaw
	view.set_gaze(view.isl.stalker_face + 0.9 * sin(t * 0.8), false)
	if t >= SECONDS:
		var sum := 0.0
		var worst := 0.0
		for d in times:
			sum += d
			worst = maxf(worst, d)
		var avg := sum / times.size()
		var vram := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
		var tex := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0
		var buf := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0
		print("frames %d  average %.2f ms (%.0f fps)  worst %.2f ms" % [times.size(), avg * 1000.0, 1.0 / avg, worst * 1000.0])
		print("video memory %.0f MB (textures %.0f MB, buffers %.0f MB)" % [vram, tex, buf])
		var ok := avg <= 1.0 / 60.0 and vram < 500.0
		print("PASS  60 fps and under 500 MB" if ok else "FAIL  needs 60 fps and under 500 MB")
		get_tree().quit(0 if ok else 1)
