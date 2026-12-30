extends Node
## The ending with a made-up line of eleven generations.
##   python tools/gpu_run.py --timeout 120 -- res://tests/look_ending.tscn
const OUT := "res://.local/shots/ending/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	var st := Studio.new()
	add_child(st)
	st.rig.locked = true
	st.rig.set_process(false)
	var plan := RunPlan.make("ending3")
	var kins: Array[Kin] = [plan.you]
	var r := Island.stream("ending", "x")
	for i in 10:
		var k := kins[i].copy()
		k.generation += 1
		var g := plan.order[mini(i / 2, 4)] if r.randf() < 0.7 else r.randi_range(0, Kin.COUNT - 1)
		if g != k.null_gene: k.set_step(g, k.step(g) + 1)
		k.design.grow_up(0.25)
		k.grow()
		kins.append(k)
	var e := WildEnding.new()
	add_child(e)
	e.begin(kins, plan, st)
	var t := 0.0
	var shots: Array[float] = [4.0, 9.0, 16.0, 23.0, 30.0, 36.0, 40.0, 43.0, 47.0]
	var over := [false]
	e.over.connect(func() -> void: over[0] = true)
	var n := 0
	while not over[0] and t < 80.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if n < shots.size() and t > shots[n]:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "end_%d.png" % n))
			n += 1
	print("over after %.1f s" % t)
	get_tree().quit()
