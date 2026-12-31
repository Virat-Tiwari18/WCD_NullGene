extends Node
## The splash screen in pictures (.local/shots/opening/), the question after it, and with `-- boot` the picture the engine shows while it loads.
##   python tools/gpu_run.py --timeout 60 -- res://tests/look_opening.tscn [-- boot]
const OUT := "res://.local/shots/opening/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_position(Vector2i.ZERO)
	var o := Opening.new()
	add_child(o)
	if OS.get_cmdline_user_args().has("boot"):
		o.set_process(false)
		for i in 4: await get_tree().process_frame
		await _snap("res://assets/boot.png")
		get_tree().quit()
		return
	for t: float in [0.5, 0.65, 0.9, 1.6, 2.6]:
		while o._t < t: await get_tree().process_frame
		await _snap(OUT + "o_%d.png" % roundi(t * 100.0))
	await o.over
	var q := FirstTime.new()
	add_child(q)
	await get_tree().create_timer(0.4).timeout
	await _snap(OUT + "ask.png")
	get_tree().quit()


func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
