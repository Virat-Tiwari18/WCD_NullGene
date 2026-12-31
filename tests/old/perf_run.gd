extends Node3D
## Island 1 fully revealed, fourteen animals with all six parts walking in a ring, camera as in a run.
## 5 s at the 60 fps cap, then 5 s with no cap. Prints average, worst frame time, GPU time and video memory.
## Passes at 60 fps and under 600 MB.
##   python tools/gpu_run.py --timeout 90 -- res://tests/old/perf_run.tscn
const SECONDS := 5.0

var studio: Studio
var view: IslandView
var herd: Array[CreatureView] = []
var times := PackedFloat64Array()
var gpu := PackedFloat64Array()
var t := 0.0
var warm := 0
var phase_i := 0
var results := []
var prev: Array[Vector3] = []


func _ready() -> void:
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 60
	studio = Studio.new()
	add_child(studio)
	view = IslandView.new()
	add_child(view)
	var isl := Campaign.island(0, Tuning.new())
	view.build(isl)
	view.reveal_all(0.0)
	view.set_wind(0.8)
	var b := Build.of(63)
	var looks := Looks.roll("perf")
	var kit := SpeciesKit.new(b, looks, 4, true)
	for i in 14:
		var v := CreatureView.new()
		add_child(v)
		v.setup(b, looks, CreatureView.Detail.HERD, kit)
		v.scale = Vector3.ONE * RunView.HERD_SCALE
		herd.append(v)
		prev.append(Vector3.ZERO)
	studio.rig.frame(Vector3(isl.nest.x + 6.0, 1.0, isl.nest.y), 30.0, view.best_yaw(), 34.0, 0.0)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _process(delta: float) -> void:
	t += delta
	var c := view.isl.nest + Vector2(6, 0)
	for i in 14:
		var a := t * 0.35 + i * TAU / 14.0
		var p := c + Vector2.from_angle(a) * (3.0 + 0.5 * (i % 3))
		var pos := Vector3(p.x, view.ground(p), p.y)
		var moved := pos.distance_to(prev[i]) / RunView.HERD_SCALE if warm > 0 else 0.0
		prev[i] = pos
		herd[i].position = pos
		herd[i].rotation.y = -(a + PI * 0.5) - PI * 0.5
		herd[i].pose({"dt": delta, "time": t, "moved": moved, "speed": moved / maxf(delta, 0.001), "state": RunRecord.State.WALK, "wind": 0.5, "ground": Callable(view, "ground")})
	warm += 1
	if warm < 90:
		return
	times.append(delta)
	gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	if times.size() * delta >= SECONDS and (times.size() > 60):
		var sum := 0.0
		var worst := 0.0
		for d in times:
			sum += d
			worst = maxf(worst, d)
		var gsum := 0.0
		for g in gpu:
			gsum += g
		var avg := sum / times.size()
		var label := "capped at 60" if phase_i == 0 else "uncapped"
		print("%s: frames %d  average %.2f ms (%.0f fps)  worst %.2f ms  GPU %.2f ms" % [label, times.size(), avg * 1000.0, 1.0 / avg, worst * 1000.0, gsum / gpu.size()])
		results.append(avg)
		times.clear()
		gpu.clear()
		phase_i += 1
		if phase_i == 1:
			Engine.max_fps = 0
			warm = 60
			return
		var vram := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
		var tex := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0
		var buf := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0
		print("video memory %.0f MB (textures %.0f MB, buffers %.0f MB), draw calls %d" % [vram, tex, buf, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		var ok: bool = results[0] <= 1.0 / 59.0 and vram < 600.0
		print("PASS  60 fps and under 600 MB" if ok else "FAIL  needs 60 fps and under 600 MB")
		get_tree().quit(0 if ok else 1)
