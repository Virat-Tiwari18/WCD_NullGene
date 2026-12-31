extends Node
## Three to six pairs of legs, walking, seen from near: does the skin between the legs hold?
##   python tools/gpu_run.py --timeout 60 -- res://tests/look_many.tscn -- before
const OUT := "res://.local/shots/hands4/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var tag := "after"
	for a in OS.get_cmdline_user_args(): tag = a
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	var st := Studio.new()
	add_child(st)
	st.rig.locked = true
	st.rig.set_process(false)
	st.apply_quality()
	st.close_up()
	st.key.rotation_degrees = Vector3(-50.0, -128.0, 0.0)
	st.table.position.y = 0.0
	var cam := st.rig.camera
	cam.near = 0.05
	cam.fov = 28.0
	st.key.directional_shadow_max_distance = 24.0
	var all: Array[FleshBody] = []
	for k in 6:
		var plan := RunPlan.make("herd1" if k < 3 else "many%d" % k, [], false)
		plan.you.null_gene = Kin.ARMS
		var sh := Shaper.new()
		add_child(sh)
		sh.open(plan.bare(), 14, -1, 0.0, st, true)
		sh.add_part(Kin.EYES)
		sh.add_part(Kin.MOUTH)
		var pairs: int = [3, 4, 5, 6, 4, 5][k]
		for i in pairs:
			var u := 0.9 - 0.8 * i / maxi(pairs - 1, 1)
			sh.add_part(Kin.LEGS, u, sh.kin.design.local_dir(u, Vector3(0.8, -0.5, 0.0)))
		if k >= 4: sh._base[Kin.LEGS] = 2
		sh._apply_steps()
		var t0 := Time.get_ticks_usec()
		var fl := FleshBaker.bake(sh.kin.design, sh.kin.steps, 5, FleshBaker.HERD)
		print("%d pairs: %.0f ms, %d tris, %d bones" % [pairs, (Time.get_ticks_usec() - t0) / 1000.0, fl.tris(), fl.rest.size()])
		var b := FleshBody.new()
		add_child(b)
		b.setup(fl, FleshBody.materials(sh.kin.looks))
		b.at = Vector3((k % 3 - 1) * 1.75, 0, (k / 3) * 1.7 - 0.5)
		b.yaw = -0.75 if k % 2 == 0 else -1.2
		all.append(b)
		sh.close()
		sh.queue_free()
	for v: float in [1.0, 2.6]:
		for shot in 2:
			for f in 21 + shot * 4:
				for b in all:
					b.vel = Vector2(-sin(b.yaw), -cos(b.yaw)) * v
					b.at += Vector3(b.vel.x, 0, b.vel.y) * 0.02 * (1.0 if f % 2 == 0 else -1.0)
					b.step(0.02)
			cam.global_position = Vector3(-0.6, 2.6, -6.0)
			cam.look_at(Vector3(-0.1, 0.35, 0.2))
			for f in 3: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path(OUT + "%s_%d_%d.jpg" % [tag, int(v), shot]), 0.92)
	get_tree().quit()
