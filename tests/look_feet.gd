extends Node
## Feet pulled far away from their legs, two legs on one hip, legs under the chin: does the skin hold?
##   python tools/gpu_run.py --timeout 90 -- res://tests/look_feet.tscn
const OUT := "res://.local/shots/hands4/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1280, 720)
	var st := Studio.new()
	add_child(st)
	st.apply_quality()
	var sh := Shaper.new()
	add_child(sh)
	for n in 6:
		var plan := RunPlan.make(["handson1", "herd1", "many4"][n % 3], [], false)
		plan.you.null_gene = Kin.ARMS
		sh.open(plan.bare(), 14, -1, 0.0, st, true)
		sh.set_process_unhandled_input(false)
		sh.add_part(Kin.EYES)
		sh.add_part(Kin.MOUTH)
		var dir := func(u: float) -> Vector3: return sh.kin.design.local_dir(u, Vector3(0.8, -0.5, 0.0))
		for u: float in [0.85, 0.8, 0.35]: sh.add_part(Kin.LEGS, u, dir.call(u))
		var legs: Array[int] = []
		for i in sh.kin.design.parts.size(): if int(sh.kin.design.parts[i].f) == Kin.LEGS: legs.append(i)
		if n >= 3:
			sh.set_foot(legs[1], 0.6, 0.5, -0.6)
			sh.set_foot(legs[2], -0.6, -0.5, 0.4)
		for k in 20: await get_tree().process_frame
		sh._end_lap()
		var t0 := Time.get_ticks_msec()
		while (sh.baking() or not sh._lap.is_empty() or sh._lap_due >= 0) and Time.get_ticks_msec() - t0 < 7000: await get_tree().process_frame
		for k in 40: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "feet_%d.png" % n))
		for l in sh.body.flesh.legs: print("feet%d: side %.0f root %s foot %s len %.2f" % [n, l.side, l.root, l.foot, l.len])
		sh.close()
	get_tree().quit()
