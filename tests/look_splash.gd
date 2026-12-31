extends Node
## The pack looking at you on its first island, for the splash screen. Pictures in .local/shots/portraits/.
##   python tools/gpu_run.py --timeout 90 -- res://tests/look_splash.tscn
const OUT := "res://.local/shots/portraits/"


func _ready() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_position(Vector2i.ZERO)
	for word: String in [RunPlan.FIRST, RunPlan.LESSON]:
		var g: WildGame = load("res://scenes/wild.tscn").instantiate()
		g.autostart = false
		g.flights = false
		g.brain = func(_s: WildSim) -> WildSim.Wish: return WildSim.Wish.new()
		add_child(g)
		g.begin(word)
		var t := Time.get_ticks_msec()
		while g.state != WildGame.S.PLAY and Time.get_ticks_msec() - t < 40000: await get_tree().process_frame
		await get_tree().create_timer(2.0).timeout
		g.set_process(false)
		g.hud.visible = false
		if g.lesson: g.lesson.visible = false
		var s := g.sim
		var cam := g.studio.rig.camera
		s.leader.pos = s.isl.nest
		g.view.land.reveal(s.isl.nest, 16.0)
		var n := 0
		for turn: float in [0.0, 1.6, 3.1, 4.7]:
			var way := Vector2.from_angle(turn)
			var side := way.orthogonal()
			var pack := s.pack()
			for i in pack.size():
				var x: float = [0.0, 0.62, -0.66, 1.22, -1.25][i % 5]
				var b := g.view.body_of(pack[i].id)
				pack[i].pos = s.isl.nest + way * (0.9 - 0.32 * absf(x)) + side * x
				pack[i].vel = Vector2.ZERO
				if b:
					b.vel = Vector2.ZERO
					b.at = Vector3(pack[i].pos.x, g.view.ground_at(pack[i].pos), pack[i].pos.y)
					b.yaw = atan2(-way.x, -way.y)
					b.snap_feet()
			var eye := s.isl.nest + way * 3.4
			cam.fov = 40.0
			cam.global_position = Vector3(eye.x, g.view.ground_at(s.isl.nest) + 0.62, eye.y)
			var mid := s.isl.nest + way * 0.5
			cam.look_at(Vector3(mid.x, g.view.ground_at(s.isl.nest) + 0.62, mid.y))
			for i in 60:
				for q in pack:
					var b := g.view.body_of(q.id)
					if b:
						b.look = cam.global_position
						b.step(1.0 / 60.0)
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OUT + "scene_%s_%d.jpg" % [word, n], 0.95)
			n += 1
		g.queue_free()
		await get_tree().create_timer(0.5).timeout
	get_tree().quit()
