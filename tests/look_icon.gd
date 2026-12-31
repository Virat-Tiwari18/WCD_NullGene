extends Node
## Portraits for the icon and the splash screen: every animal twice, before black and before white, so that its exact outline can be worked out.
##   python tools/gpu_run.py --timeout 90 -- res://tests/look_icon.tscn
## Pictures in .local/shots/portraits/.

const OUT := "res://.local/shots/portraits/"
const WHO: Array = [["yellow", RunPlan.FIRST, {Kin.EYES: 1, Kin.LEGS: 1, Kin.MOUTH: 1}], ["purple", RunPlan.LESSON, {Kin.EYES: 1, Kin.LEGS: 1}],
	["orange", "star9", {}], ["pink", "star21", {}], ["lime", "star33", {}]]
const VIEWS: Array = [["face", 0.45, 0.10, 0.74], ["front", 0.0, 0.06, 0.74]]


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var win := get_window()
	win.borderless = true
	win.size = Vector2i(1000, 1000)
	win.content_scale_size = Vector2i(1000, 1000)
	var st := Studio.new()
	add_child(st)
	st.rig.locked = true
	st.rig.set_process(false)
	st.close_up()
	st.table.position.y = -50.0
	var cam := st.rig.camera
	cam.fov = 24.0
	cam.near = 0.05
	var back := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(400, 400)
	back.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	back.material_override = m
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(back)
	back.position.z = -60.0
	for c: Array in [["k", Color.BLACK], ["w", Color.WHITE]]:
		m.albedo_color = c[1]
		for i in 30: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OUT + "empty_%s.png" % c[0])
	FleshBaker.eye_fine = 4
	for w: Array in WHO:
		var k: Kin = RunPlan.make(w[1]).you
		for g: int in w[2]: k.set_step(g, w[2][g])
		k.grow()
		var b := FleshBody.new()
		add_child(b)
		b.setup(FleshBaker.bake(k.design, k.steps, k.branch, FleshBaker.HERD * 0.6), FleshBody.materials(k.looks))
		b.size = 1.0
		b.ground = func(_x: float, _z: float) -> float: return 0.0
		b.yaw = PI
		b._idle = 1e9
		b._next_blink = 1e9
		print(w[0], " ", k.name, " eyes ", k.step(Kin.EYES), " mats ", b.mi.mesh.get_surface_count())
		for v: Array in VIEWS:
			for i in 90:
				b.look = cam.global_position
				b.step(1.0 / 60.0)
				if i % 20 == 0: await get_tree().process_frame
				var h := b.head_at()
				var r: float = 5.2 * maxf(b.flesh.box.size.y, b.flesh.box.size.x) * float(v[3])
				var way := Vector3(sin(v[1]) * cos(v[2]), sin(v[2]), cos(v[1]) * cos(v[2]))
				var mid := h.lerp(b.global_position + b.flesh.box.get_center() * Vector3(-1, 1, -1), 0.62) + Vector3.UP * 0.3 * b.flesh.box.size.y
				cam.global_position = mid + way * r
				cam.look_at(mid)
			for shut in 2:
				if shut == 1:
					b._blink = 0.5
					b.step(0.0005)
				for c: Array in [["k", Color.BLACK], ["w", Color.WHITE]]:
					m.albedo_color = c[1]
					for i in 6: await get_tree().process_frame
					await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_png(OUT + "%s_%s%s_%s.png" % [w[0], v[0], "_shut" if shut else "", c[0]])
			b._blink = 0.0
		b.queue_free()
	get_tree().quit()

