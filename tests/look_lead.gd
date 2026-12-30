extends Node
## The island from behind the leader: is the clay good enough this close?
##   python tools/gpu_run.py --timeout 120 -- res://tests/look_lead.tscn
const OUT := "res://.local/shots/lead/"


func _ready() -> void:
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	var st := Studio.new()
	add_child(st)
	st.rig.locked = true
	st.rig.set_process(false)
	st.apply_quality()
	var t := Tuning.new()
	for i in [0, 1, 2]:
		var isl := Campaign.island(i, t)
		var v := IslandView.new()
		add_child(v)
		v.build(isl)
		v.reveal_all(0.0)
		var looks := Looks.roll("lead%d" % i)
		for s: float in [0.5, 0.36]:
			var pack: Array[CreatureView] = []
			var fwd := (isl.goal - isl.nest).normalized()
			var side := Vector2(-fwd.y, fwd.x)
			for k in 9:
				var c := CreatureView.new()
				add_child(c)
				c.setup(Build.of([7, 11, 15][i]), looks, CreatureView.Detail.HERD)
				c.scale = Vector3.ONE * s
				var p := isl.nest + fwd * 7.0
				if k > 0: p += (-fwd * (1.0 + 0.5 * (k / 3)) + side * ((k % 3) - 1.0) * 1.3 + Vector2(sin(k * 2.1), cos(k * 3.3)) * 0.25) * s * 1.6
				c.position = Vector3(p.x, v.ground(p), p.y)
				c.rotation.y = -atan2(fwd.y, fwd.x) - PI * 0.5
				pack.append(c)
			for f in 6:
				for c in pack: c.pose({"dt": 0.05, "time": f * 0.05, "moved": 0.06, "ground": Callable(v, "ground")})
				await get_tree().process_frame
			var cam := st.rig.camera
			cam.fov = 45.0
			for shot in 3:
				var back: float = [5.5, 9.0, 4.0][shot] * s * 1.35
				var up: float = [2.6, 5.5, 1.3][shot] * s * 1.35
				var at := pack[0].position + Vector3(0, 0.6 * s, 0)
				cam.global_position = at + Vector3(-fwd.x * back, up, -fwd.y * back)
				cam.look_at(at + Vector3(fwd.x, 0.15, fwd.y) * s * 2.0)
				cam.near = 0.05
				st.key.directional_shadow_max_distance = 40.0
				for f in 4: await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "a%d_s%d_%d.png" % [i, int(s * 100), shot]))
			for c in pack: c.queue_free()
		v.queue_free()
		await get_tree().process_frame
	get_tree().quit()
