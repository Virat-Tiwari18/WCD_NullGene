extends Node
## The big bird close up and through its whole visit.
##   python tools/gpu_run.py --timeout 60 -- res://tests/look_big_bird.tscn
const OUT := "res://.local/shots/bird/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1280, 720)
	var st := Studio.new()
	add_child(st)
	st.rig.locked = true
	st.rig.set_process(false)
	st.close_up()
	var plan := RunPlan.make("bird")
	var land := IslandView.new()
	add_child(land)
	land.build(plan.island(1, Tuning.new()))
	land.reveal_all(0.01)
	var b := BigBird.new()
	add_child(b)
	b.setup(land)
	var c := st.rig.camera
	c.fov = 40.0
	c.near = 0.05
	var at := Vector2(-14, 1)
	var h := land.ground(at)
	c.global_position = Vector3(at.x - 3.2, h + 2.2, at.y + 5.6)
	c.look_at(Vector3(at.x, h + 0.8, at.y))
	var n := 0
	for part: Array in [[BirdView.State.CIRCLE, 1.0], [BirdView.State.AIM, 1.0], [BirdView.State.DIVE, 0.6], [BirdView.State.STUCK, 1.6], [BirdView.State.CARRY, 1.4]]:
		var t := 0.0
		var shot := 0
		while t < part[1]:
			await get_tree().process_frame
			t += get_process_delta_time()
			b.show_at(get_process_delta_time(), at, 0.8, part[0], t / part[1])
			if shot < 2 and t / part[1] > [0.4, 0.8][shot]:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "b_%d.png" % n))
				n += 1
				shot += 1
	get_tree().quit()
