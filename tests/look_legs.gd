extends Node
## Legs put on by hand, on eight bodies: one pair, four pairs, high and low.
##   python tools/gpu_run.py --timeout 120 -- res://tests/look_legs.tscn
const OUT := "res://.local/shots/hands1/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1280, 720)
	var st := Studio.new()
	add_child(st)
	st.apply_quality()
	var sh := Shaper.new()
	add_child(sh)
	for n in 8:
		var plan := RunPlan.make("legs%d" % n, [], false)
		plan.you.null_gene = Kin.ARMS
		sh.open(plan.bare(), 14, -1, 0.0, st, true)
		sh.add_part(Kin.EYES)
		sh.add_part(Kin.MOUTH)
		var rows: Array = [[0.5], [0.85, 0.6, 0.35, 0.1], [0.9, 0.1], [0.7, 0.5, 0.3]][n % 4]
		for u: float in rows: sh.add_part(Kin.LEGS, u, sh.kin.design.local_dir(u, Vector3(0.8, -0.5 if n < 6 else 0.4, 0.0)))
		if n >= 4: sh._base[Kin.LEGS] = 2 if n < 6 else 1
		sh._apply_steps()
		sh._changed()
		for k in 20: await get_tree().process_frame
		sh._end_lap()
		var t0 := Time.get_ticks_msec()
		while (sh.baking() or not sh._lap.is_empty() or sh._lap_due >= 0) and Time.get_ticks_msec() - t0 < 7000: await get_tree().process_frame
		for k in 40: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "legs_%d.png" % n))
		print("legs%d: plan %d, %d legs, ride %.2f" % [n, sh.kin.design.plan, sh.kin.design.of_family(Kin.LEGS).size(), sh.body.flesh.ride])
		sh.close()
	get_tree().quit()
