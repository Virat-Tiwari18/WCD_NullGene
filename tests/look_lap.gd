extends Node
## Pictures of the lap on the table: six of each of four families, through a click on its picture.
##   python tools/gpu_run.py --timeout 70 -- res://tests/look_lap.tscn [-- family ... plan=6]
const OUT := "res://.local/shots/T/"

var st: Studio
var sh: Shaper


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	st = Studio.new()
	add_child(st)
	st.apply_quality()
	sh = Shaper.new()
	add_child(sh)
	var only := OS.get_cmdline_user_args()
	for f: int in [Kin.LEGS, Kin.WINGS, Kin.TAIL, Kin.GLANDS, Kin.SHELL, Kin.FINS]:
		if (only.is_empty() and f in [Kin.LEGS, Kin.WINGS, Kin.TAIL, Kin.GLANDS]) or str(f) in only:
			await _family(f)
	get_tree().quit()


func _family(f: int) -> void:
	var kin := Kin.roll("lap:%d" % f, [Kin.EYES, Kin.LEGS] as Array[int])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("plan="):
			kin.design = Design.roll("lap:%d" % f, int(a.trim_prefix("plan=")))
			for g: int in [Kin.EYES, Kin.LEGS]: kin.design.sprout(g, "lap")
	kin.steps[kin.null_gene] = 0
	if kin.null_gene == f: kin.null_gene = Kin.EARS
	kin.set_step(f, 1 if f == Kin.LEGS else 0)
	for k in 2: kin.design.grow_up(0.45)
	kin.grow()
	sh.open(kin, 14, -1, 0.2, st)
	await _settle()
	var at: Vector2 = sh._marks.slot_rect(f).get_center()
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		get_viewport().push_input(e, true)
		await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	while not sh.lapping() and Time.get_ticks_msec() - t0 < 8000: await get_tree().process_frame
	print("family %d: lap after %d ms, radius %.2f side %.0f" % [f, Time.get_ticks_msec() - t0, sh._lap.r, sh._lap.side])
	var shot := 0
	# two on the way, three in the act, one at home
	var wants: Array = [["s", 0.16], ["s", 0.40], ["a", 0.3], ["a", 0.52], ["a", 0.76]]
	while sh.lapping() and shot < wants.size():
		var l: Dictionary = sh._lap
		var now: float = float(l.s) / float(l.len) if wants[shot][0] == "s" else float(l.act)
		if now >= float(wants[shot][1]):
			await _shot("%02d_%d" % [f, shot])
			shot += 1
		else: await get_tree().process_frame
	t0 = Time.get_ticks_msec()
	while sh.lapping() and Time.get_ticks_msec() - t0 < 8000: await get_tree().process_frame
	for i in 45: await get_tree().process_frame
	await _shot("%02d_5" % f)
	sh.close()
	await get_tree().process_frame


func _settle() -> void:
	for i in 4: await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	while sh.baking() and Time.get_ticks_msec() - t0 < 8000: await get_tree().process_frame
	for i in 10: await get_tree().process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + n + ".png"))
