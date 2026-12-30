extends Node
## The new bodies: six plans, four generations each, standing and walking.
##   python tools/gpu_run.py --timeout 120 -- res://tests/look_flesh.tscn
const OUT := "res://.local/shots/flesh/"


static func steps_for(gen: int, text: String) -> PackedInt32Array:
	var s := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	var want: Array = [
		[[0, 1]], [[0, 1], [2, 1], [4, 1]], [[0, 2], [1, 1], [2, 2], [4, 2], [10, 2], [11, 1]], [[0, 2], [1, 2], [2, 3], [4, 3], [10, 3], [11, 2], [12, 2], [3, 2]]][gen]
	for w in want: s[w[0]] = w[1]
	if gen == 3:
		var r := Island.stream(text, "s")
		for k in 2: s[r.randi_range(3, 12)] = r.randi_range(0, 3)
	return s


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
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
	var plans: Array[int] = []
	for a in OS.get_cmdline_user_args(): plans.append(int(a))
	if plans.is_empty(): plans = [0, 1, 2, 3, 5, 6, 7, 8]
	for set_no in 2:
		for plan in plans:
			var text := "f%d_%d" % [plan, set_no]
			var looks := Looks.roll(text)
			var mats := FleshBody.materials(looks)
			var d := Design.roll(text, plan)
			for f in Kin.COUNT: d.sprout(f, text)
			var all: Array[FleshBody] = []
			for gen in 4:
				if gen > 0: d.grow_up([0.0, 0.3, 0.6, 1.0][gen])
				var t0 := Time.get_ticks_usec()
				var fl := FleshBaker.bake(d, steps_for(gen, text), plan * 37 + set_no * 11, FleshBaker.HERD if gen < 3 else FleshBaker.FINE)
				var ms := (Time.get_ticks_usec() - t0) / 1000.0
				var b := FleshBody.new()
				add_child(b)
				b.setup(fl, mats)
				b.size = 1.0
				b.at = Vector3([-3.3, -1.75, 0.0, 2.35][gen], 0, 0)
				b.yaw = -0.75
				all.append(b)
				print("%s gen %d: %d ms, %d tris, %d soft, %d bones, ride %.2f" % [text, gen, ms, fl.tris(), fl.soft_count, fl.rest.size(), fl.ride])
			for f in 40:
				for b in all: b.step(0.05)
			cam.global_position = Vector3(0.0, 2.0, -9.2)
			cam.look_at(Vector3(0, 0.62, 0))
			for f in 3: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			_shot("gen_%s" % text)
			# the adult close, walking
			var b := all[3]
			for f in 30:
				b.vel = Vector2(-sin(b.yaw), -cos(b.yaw)) * 1.7
				b.at += Vector3(b.vel.x, 0, b.vel.y) * 0.03
				b.step(0.03)
			cam.global_position = b.at + Vector3(-1.6, 1.5, -5.6)
			cam.look_at(b.at + Vector3(0, 0.6, 0))
			b.gape = 0.8
			for f in 6: b.step(0.03)
			for f in 2: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			_shot("walk_%s" % text)
			for q in all: q.queue_free()
			await get_tree().process_frame
	get_tree().quit()


func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + n + ".png"))
