extends Node
## Look study: the same frozen moment of the game as it is now (0) and in three new ways: 1 stop-motion set, 2 storybook, 3 painted clay.
## Nothing of the game is changed: shaders are swapped at run time, and the sea, the sky, the clouds and the far islands are made here.
##   python tools/gpu_run.py --timeout 300 -- res://tests/look_next/look_next.tscn -- 0123 coast,low,above,ball,back 0
##   ... -- 3 scan 0      small pictures all round the coast, to find a good spot
##   ... -- 3 film 0      five seconds of moving water as numbered pictures
const OUT := "res://.local/shots/next/"
const HERE := "res://tests/look_next/"
const SEA_Y := 0.10
const SEA_LAYER := 2
const MIRROR_BIT := 1 << 19
const NAMES: Array[String] = ["now", "a_set", "b_book", "c_mix"]

var st: Studio
var sim: WildSim
var view: WildView
var cam: Camera3D
var plan: RunPlan
var isl: Island
var seed_no := 0
var spot_th := 1.95
var look := 0

var _mats: Array[ShaderMaterial] = []
var _flesh: Array[ShaderMaterial] = []
var _sea: MeshInstance3D
var _sea_mat: ShaderMaterial
var _sky: ShaderMaterial
var _mirror: SubViewport
var _mcam: Camera3D
var _ink: MeshInstance3D
var _film: ColorRect
var _hulls: Array[ShaderMaterial] = []
var _coast_tex: ImageTexture
var _planet: Planet
var hour := 0                      # 0 day, 1 the end of it, 2 night
var _prints: Array[Decal] = []
var _paw: Array[Texture2D] = []
var _calm_clouds := false
var _cloud_mat: ShaderMaterial


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	st = Studio.new()
	add_child(st)
	st.rig.locked = true
	st.rig.set_process(false)
	st.apply_quality()
	cam = st.rig.camera
	cam.near = 0.03
	cam.far = 900.0
	cam.cull_mask &= ~MIRROR_BIT
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var args := OS.get_cmdline_user_args()
	var looks: String = args[0] if args.size() > 0 else "0123"
	var shots: PackedStringArray = (args[1] if args.size() > 1 else "coast,low,above,ball,back").split(",")
	seed_no = int(args[2]) if args.size() > 2 else 0
	if args.size() > 3: spot_th = float(args[3])
	if looks.contains("0"):
		await _world(false)
		await _shots(0, shots)
		await _close()
	looks = looks.replace("0", "")
	if looks != "":
		await _world(true)
		_dress()
		for c in looks:
			_apply(int(c))
			await _shots(int(c), shots)
	get_tree().quit()


# ------------------------------------------------------------------ the moment

func _world(sea: bool) -> void:
	plan = RunPlan.make("next%d" % seed_no)
	var steps := {Kin.LEGS: 2, Kin.EYES: 2, Kin.EARS: 2, Kin.TAIL: 1, Kin.FINS: 1, Kin.SPIKES: 2}
	for g: int in steps:
		if g != plan.you.null_gene and plan.you.step(g) < steps[g]: plan.you.set_step(g, steps[g])
	for g in Kin.COUNT:
		if plan.you.step(g) > 0 and plan.you.design.of_family(g).is_empty(): plan.you.design.sprout(g, plan.you.seed_text)
	plan.you.design.grow_up(1.0)
	plan.you.grow()
	isl = plan.island(1, Tuning.new())
	if sea: _beach()
	var kins: Array[Kin] = [plan.you]
	seed(7)
	sim = WildSim.make(isl, plan.islands[1], kins, plan.hunter, plan.grazer, 5, 3.0)
	view = WildView.new()
	add_child(view)
	view.setup(sim, st)
	if not view.bank.ready(sim.leader.kin): await view.ready_to_play
	view.land.reveal_all(0.0)
	_planet = Planet.new()
	add_child(_planet)
	sim._next_beat = sim.time + 9999.0
	sim.time = 20.0
	await _run(0.3)


## The land runs down to a beach on most of the coast. (The real thing would do this in the island's own height map.)
func _beach() -> void:
	var fn := FastNoiseLite.new()
	fn.seed = isl.seed_text.hash() & 0x7fffffff
	fn.frequency = 0.09
	for j in Island.NZ:
		for i in Island.NX:
			var k := j * Island.NX + i
			var x := float(i) - Island.HX
			var z := float(j) - Island.HZ
			var cliff := smoothstep(0.05, 0.35, fn.get_noise_2d(x, z))        # some of it stays a low cliff
			var wide := lerpf(3.4, 1.2, cliff)
			var low := lerpf(0.17, 0.55, cliff)
			var u := smoothstep(0.0, wide, isl.coast[k])
			isl.h[k] = lerpf(minf(low, isl.h[k]), isl.h[k], u)


func _run(seconds: float) -> void:
	for f in int(seconds / WildSim.DT):
		sim.tick(WildSim.Wish.new())
		var ev := sim.events.duplicate()
		view.take(ev)
		view.step(WildSim.DT)
		await get_tree().process_frame


## Everybody stands still from here on: the sim is not ticked, only the bodies settle.
func _settle(n := 24) -> void:
	for f in n:
		for b in sim.beasts: b.vel = Vector2.ZERO
		view.step(WildSim.DT)
		if look > 0: _light()
		await get_tree().process_frame


func _outline(th: float) -> float:
	var o: PackedFloat32Array = view.land._outline
	var f := fposmod(th / TAU, 1.0) * o.size()
	var a := int(f) % o.size()
	return lerpf(o[a], o[(a + 1) % o.size()], f - floorf(f))


func _good(p: Vector2) -> bool:
	var n := isl.node_at(p.x, p.y)
	if isl.land[n] == 0 or isl.bog[n] > 0.02 or isl.steep[n] > 0.9 or isl.rock[n] == 1: return false
	for q in isl.boulders:
		if p.distance_to(Vector2(q.x, q.y)) < q.z + 0.7: return false
	return true


## The pack at a place, the leader looking along `way`.
func _pack_at(p: Vector2, way: Vector2) -> void:
	var yaw := atan2(-way.x, -way.y)
	var l := sim.leader
	l.pos = p
	l.yaw = yaw
	l.vel = Vector2.ZERO
	var side := Vector2(-way.y, way.x)
	var spots: Array[Vector2] = [way * 1.25 - side * 0.75, way * 0.95 + side * 0.85, way * 2.3 + side * 0.15, -way * 0.4 + side * 0.9, way * 1.9 - side * 1.4]
	var turns: Array[float] = [0.5, -0.4, 0.2, 0.0, 1.2]
	var n := 0
	var g := 0
	for b in sim.beasts:
		if b == l or not b.alive(): continue
		if b.role == WildSim.Role.PACK and n < spots.size():
			b.pos = p + spots[n]
			b.yaw = yaw + turns[n]
			b.do = WildSim.Do.GO
			n += 1
		elif b.role == WildSim.Role.GRAZER and g < 3:
			g += 1
			b.pos = p + way * (4.2 + 0.9 * g) - side * (0.6 + 0.8 * (g % 2) - 0.5 * g)
			b.yaw = yaw + 1.6 + 0.7 * g
		b.vel = Vector2.ZERO
	view.land.reveal(p, 9.0)
	if look > 0: _trail()


func _coast_place(th: float, inland := 1.7) -> Vector2:
	var d := Vector2(cos(th), sin(th))
	var p := d * (_outline(th) - inland)
	for k in 30:
		if _good(p): break
		var t := th + 0.01 * k
		p = Vector2(cos(t), sin(t)) * (_outline(t) - inland - 0.02 * k)
	return p


func _along(th: float, out := 0.35, turn := 1.0) -> Vector2:
	var a := Vector2(cos(th), sin(th)) * _outline(th)
	var b := Vector2(cos(th + 0.12 * turn), sin(th + 0.12 * turn)) * _outline(th + 0.12 * turn)
	return ((b - a).normalized() + Vector2(cos(th), sin(th)) * out).normalized()


## The camera of the game: behind the leader.
func _game_cam(way: Vector2, back := 1.75, up := 0.85, turn := 0.0) -> void:
	var fwd := way.rotated(turn)
	var l := sim.leader
	var p := Vector3(l.pos.x, view.ground_at(l.pos), l.pos.y)
	var from := p - Vector3(fwd.x, 0, fwd.y) * back + Vector3(0, up, 0)
	from.y = maxf(from.y, view.ground_at(Vector2(from.x, from.z)) + 0.25)
	cam.fov = 52.0
	cam.global_position = from
	cam.look_at(p + Vector3(fwd.x, 0, fwd.y) * 0.8 + Vector3(0, 0.35, 0))


func _shots(lk: int, shots: PackedStringArray) -> void:
	look = lk
	var th := spot_th
	var turn := -1.0 if th < 0.0 else 1.0        # a negative angle: the same place, looking the other way
	th = absf(th)
	for s in shots:
		_planet.set_curl(0.0, Vector3.ZERO)
		if _sky: _sky.set_shader_parameter("round", 0.0)
		if _sea_mat: _sea_mat.set_shader_parameter("mirror_amt", 1.0 if lk != 2 else 0.0)
		match s:
			"scan":
				for i in 16:
					var a := TAU * i / 16.0
					for t: float in [1.0, -1.0]:
						var way := _along(a, 0.35, t)
						_pack_at(_coast_place(a), way)
						_game_cam(way)
						await _settle(3)
						_game_cam(way)
						await _shot("scan_%02d%s" % [i, "a" if t > 0 else "b"], 480)
			"coast":
				var way := _along(th, 0.30, turn)
				_pack_at(_coast_place(th), way)
				_game_cam(way)
				await _settle()
				_game_cam(way, 1.9, 0.95, 0.10 * turn)
				await _shot("coast_" + NAMES[lk])
			"low":
				var a := LOW_TH
				var way := _along(a, 0.10, 1.0)
				_pack_at(_coast_place(a, 1.15), way)
				_game_cam(way)
				await _settle()
				_low_cam(a, way, 0.45)
				await _shot("low_" + NAMES[lk])
			"face":
				var way := _along(FACE_TH, -0.10, -1.0)
				_pack_at(_coast_place(FACE_TH, 1.8), way)
				_game_cam(way)
				await _settle()
				var l := sim.leader
				var y := view.ground_at(l.pos)
				var eye := l.pos + way.rotated(-0.62) * 1.02
				cam.fov = 36.0
				cam.global_position = Vector3(eye.x, maxf(view.ground_at(eye) + 0.12, y + 0.25), eye.y)
				cam.look_at(Vector3(l.pos.x, y + 0.18, l.pos.y))
				await _shot(s + "_" + NAMES[lk])
			"land":
				var p := isl.nest.lerp(isl.goal, 0.80)
				for k in 60:
					if _good(p): break
					p = isl.nest.lerp(isl.goal, 0.80 + 0.002 * k) + Vector2(0, 0.10 * k)
				var way := (isl.goal - p).normalized().rotated(0.22)
				_pack_at(p, way)
				_game_cam(way)
				await _settle()
				_game_cam(way, 1.9, 0.95)
				await _shot("land_" + NAMES[lk])
			"above":
				_pack_at(_coast_place(th), _along(th))
				await _settle(6)
				cam.fov = 40.0
				cam.global_position = Vector3(-6.0, 40.0, 40.0)
				cam.look_at(Vector3(0.0, 0.0, 1.0))
				if _sea_mat: _sea_mat.set_shader_parameter("mirror_amt", 0.6 if lk != 2 else 0.0)
				await _shot("above_" + NAMES[lk])
			"ball":
				_pack_at(_coast_place(th), _along(th))
				await _settle(6)
				if _sea_mat: _sea_mat.set_shader_parameter("mirror_amt", 0.0)
				_planet.set_curl(1.0, Vector3(0.0, 0.8, 0.0))
				if _sky: _sky.set_shader_parameter("round", 1.0)
				cam.fov = 45.0
				cam.global_position = Vector3(0.0, 24.0, 44.0)
				cam.look_at(Vector3(0.0, -13.5, 0.0))
				await _shot("ball_" + NAMES[lk])
			"film":
				await _film_shots(th, turn, lk)
			"dusk", "night":
				hour = 1 if s == "dusk" else 2
				var a := th if s == "night" else 3.35
				var way := _along(a, 0.30, turn)
				if s == "dusk": way = Vector2(-0.90, -0.42).normalized().rotated(-0.30)
				_pack_at(_coast_place(a, 2.0), way)
				_light()
				_game_cam(way)
				await _settle()
				if s == "dusk": _game_cam(way, 1.75, 0.55, 0.22)
				else: _game_cam(way, 1.9, 0.95, 0.10 * turn)
				await _shot(s + "_" + NAMES[lk])
				hour = 0
				_light()
			"cost":
				var way := _along(th, 0.30, turn)
				_pack_at(_coast_place(th), way)
				_game_cam(way)
				await _settle()
				_game_cam(way, 1.9, 0.95, 0.10 * turn)
				await _shot("cost_all")
				_mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
				await _shot("cost_no_mirror_picture")
				_sea.visible = false
				await _shot("cost_no_sea")
				st.env.ssao_enabled = false
				await _shot("cost_no_ssao", 1920, false)
				st.env.glow_enabled = false
				await _shot("cost_no_glow", 1920, false)
				_film.visible = false
				await _shot("cost_no_film", 1920, false)
				for d in _prints: d.visible = false
				await _shot("cost_no_prints", 1920, false)
			"fur":
				var way := _along(LOW_TH, 0.10, 1.0)
				_pack_at(_coast_place(LOW_TH, 1.6), way)
				_game_cam(way)
				await _settle()
				var l := sim.leader
				var far := 0
				for b in sim.beasts:
					if b == l: continue
					far += 1
					b.pos = l.pos + way * (3.0 + 0.7 * far) + Vector2(-way.y, way.x) * (0.4 * far - 1.2)
				await _settle()
				var y := view.ground_at(l.pos)
				var eye := l.pos + way.rotated(2.45) * 1.05
				cam.fov = 34.0
				cam.global_position = Vector3(eye.x, maxf(view.ground_at(eye) + 0.12, y + 0.42), eye.y)
				cam.look_at(Vector3(l.pos.x, y + 0.20, l.pos.y))
				_calm_clouds = true
				for kind in 4:
					_fur(kind)
					await _shot("fur%d_%s" % [kind, NAMES[lk]])
				_fur(0)
				_calm_clouds = false


const LOW_TH := 2.75
const FACE_TH := 3.92

## From the water, low, along the beach.
func _low_cam(a: float, way: Vector2, k: float) -> void:
	var l := sim.leader
	var eye := l.pos + Vector2(cos(a), sin(a)) * lerpf(2.9, 2.2, k) - way * lerpf(1.9, 0.9, k)
	cam.fov = 46.0
	cam.global_position = Vector3(eye.x, SEA_Y + lerpf(0.34, 0.62, k), eye.y)
	cam.look_at(Vector3(l.pos.x + way.x * 0.9, 0.30, l.pos.y + way.y * 0.9))


## 0 smooth, 1 combed into the clay, 2 combed with a short fringe on the back, 3 a coat
func _fur(kind: int) -> void:
	for i in _flesh.size():
		var m := _flesh[i]
		m.set_shader_parameter("fuzz", 1.0 if kind > 0 else 0.0)
		var last: Material = _hulls[i] if look == 3 and kind < 2 else null
		if kind >= 2:
			var n := 10 if kind == 2 else 16
			for k in range(n, 0, -1):
				var s := ShaderMaterial.new()
				s.shader = _sh("next_fringe")
				for q: String in ["base_colour", "second_colour", "pattern", "coast_r", "sun_way"]: s.set_shader_parameter(q, m.get_shader_parameter(q))
				s.set_shader_parameter("look", look)
				s.set_shader_parameter("level", float(k) / n)
				s.set_shader_parameter("long", 0.12 if kind == 2 else 0.13)
				s.set_shader_parameter("where", Vector2(0.86, 0.975) if kind == 2 else Vector2(0.42, 0.80))
				s.next_pass = last
				last = s
		m.next_pass = last


## A trail of paw prints pressed into the ground behind everybody.
func _trail() -> void:
	for d in _prints: d.queue_free()
	_prints.clear()
	if _paw.is_empty(): _paw = _make_paw()
	(view.land.get_node("Slab") as MeshInstance3D).layers = 1 | 4
	for b in sim.beasts:
		if not b.alive() or b.role != WildSim.Role.PACK: continue
		var fwd := Vector2(-sin(b.yaw), -cos(b.yaw))
		var side := Vector2(-fwd.y, fwd.x)
		for k in 14:
			var s := 1.0 if k % 2 == 0 else -1.0
			var p: Vector2 = b.pos - fwd * (0.10 + 0.115 * k) + side * (0.075 * s + 0.05 * sin(k * 0.45 + b.id))
			var d := Decal.new()
			d.size = Vector3(0.105, 0.30, 0.105) * (b.size if b.size > 0.0 else 1.0)
			d.texture_albedo = _paw[0]
			d.texture_normal = _paw[1]
			d.albedo_mix = 0.55
			d.cull_mask = 4
			d.modulate = Color(1, 1, 1, 1.0 - 0.05 * k)
			add_child(d)
			d.global_position = Vector3(p.x, view.ground_at(p), p.y)
			d.rotation.y = b.yaw + 0.1 * s
			_prints.append(d)


func _make_paw() -> Array[Texture2D]:
	var n := 96
	var bump := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var ink := Image.create_empty(n, n, true, Image.FORMAT_RGBA8)
	var pads: Array[Vector4] = [Vector4(0.50, 0.62, 0.23, 0.18), Vector4(0.27, 0.34, 0.095, 0.12), Vector4(0.50, 0.25, 0.10, 0.125), Vector4(0.73, 0.34, 0.095, 0.12)]
	for y in n:
		for x in n:
			var p := Vector2((x + 0.5) / n, (y + 0.5) / n)
			var deep := 0.0
			var ring := 0.0
			for q in pads:
				var d := Vector2((p.x - q.x) / q.z, (p.y - q.y) / q.w).length()
				deep = maxf(deep, 1.0 - smoothstep(0.70, 1.05, d))
				ring = maxf(ring, exp(-pow((d - 1.22) / 0.16, 2.0)))
			ring *= 1.0 - deep
			var h := 0.5 - 0.42 * deep + 0.20 * ring
			bump.set_pixel(x, y, Color(h, h, h, 1))
			ink.set_pixel(x, y, Color(0.16, 0.10, 0.07, 0.62 * deep))
	bump.bump_map_to_normal_map(5.0)
	bump.generate_mipmaps(true)
	ink.generate_mipmaps()
	return [ImageTexture.create_from_image(ink), ImageTexture.create_from_image(bump)]


func _film_shots(_th: float, _turn: float, lk: int) -> void:
	var th := LOW_TH
	var way := _along(th, 0.10, 1.0)
	_pack_at(_coast_place(th, 1.15), way)
	_game_cam(way)
	await _settle()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "film/"))
	Engine.max_fps = 30
	for f in 150:
		_low_cam(th, way, f / 149.0)
		_follow_mirror()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path(OUT + "film/%s_%03d.jpg" % [NAMES[lk], f]), 0.92)


func _shot(what: String, wide := 1920, light := true) -> void:
	if look > 0 and light: _light()
	_follow_mirror()
	for f in (30 if wide > 1000 else 3): await get_tree().process_frame
	var gpu := 0.0
	var n := 12 if wide > 1000 else 1
	for f in n:
		await get_tree().process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		if _mirror: gpu += RenderingServer.viewport_get_measured_render_time_gpu(_mirror.get_viewport_rid())
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if wide < 1920: img.resize(wide, wide * 9 / 16, Image.INTERPOLATE_BILINEAR)
	img.save_png(ProjectSettings.globalize_path(OUT + what + ".png"))
	print("%s: gpu %.2f ms" % [what, gpu / n])


func _close() -> void:
	view.queue_free()
	_planet.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


# ------------------------------------------------------------------ the new things

func _sh(what: String) -> Shader:
	return load(HERE + what + ".gdshader")


func _mat(what: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _sh(what)
	m.set_shader_parameter("coast_r", _coast_tex)
	_mats.append(m)
	return m


func _dress() -> void:
	var o: PackedFloat32Array = view.land._outline
	var img := Image.create_empty(o.size(), 1, false, Image.FORMAT_RF)
	for i in o.size(): img.set_pixel(i, 0, Color(o[i], 0, 0))
	_coast_tex = ImageTexture.create_from_image(img)
	_swap_shaders()
	st.table.visible = false
	var contact := view.land.get_node_or_null("Contact") as Node3D
	if contact: contact.visible = false
	_make_sea()
	_make_shelf()
	_make_sunken()
	_make_far()
	_make_clouds()
	_make_mirror()
	_make_post()


func _swap_shaders() -> void:
	var map := {"slab": "next_slab", "prop": "next_prop", "flesh": "next_flesh", "flesh_eye": "next_eye", "bog": "next_bog"}
	var seen := {}
	for n in view.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var list: Array = [g.material_override]
		if g is MeshInstance3D:
			for i in (g as MeshInstance3D).get_surface_override_material_count(): list.append((g as MeshInstance3D).get_surface_override_material(i))
		for m: Variant in list:
			var sm := m as ShaderMaterial
			if sm == null or sm.shader == null or seen.has(sm): continue
			seen[sm] = true
			var key := sm.shader.resource_path.get_file().get_basename()
			if not map.has(key): continue
			var bend: Variant = sm.get_shader_parameter("bend")
			sm.shader = _sh(map[key])
			sm.set_shader_parameter("coast_r", _coast_tex)
			_mats.append(sm)
			if key == "prop":
				if String(g.name).begins_with("Rocks"): sm.set_shader_parameter("rocky", 1.0)
				elif (bend != null and float(bend) > 0.0) or _is_leaf(sm): sm.set_shader_parameter("thin", 1.0)
			if key == "flesh": _flesh.append(sm)


func _is_leaf(m: ShaderMaterial) -> bool:
	var c: Variant = m.get_shader_parameter("base_c")
	return c is Color and (c as Color).g > (c as Color).r * 1.05 and (c as Color).g > (c as Color).b


func _disc(r_max: float) -> ArrayMesh:
	var radii: Array[float] = [0.0]
	var r := 0.0
	while r < r_max:
		r += 0.45 if r < 34.0 else maxf(0.45, (r - 34.0) * 0.10 + 0.6)
		radii.append(minf(r, r_max))
	var n := 288
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	for q in radii.size():
		for a in n:
			var t := TAU * a / n
			v.append(Vector3(cos(t) * radii[q], 0.0, sin(t) * radii[q]))
			nn.append(Vector3.UP)
	return _array_mesh(v, nn, _rings(radii.size(), n))


## Triangles between rings of n points, facing up.
func _rings(rows: int, n: int) -> PackedInt32Array:
	var idx := PackedInt32Array()
	for q in rows - 1:
		for a in n:
			var a2 := (a + 1) % n
			idx.append_array([q * n + a, (q + 1) * n + a, (q + 1) * n + a2, q * n + a, (q + 1) * n + a2, q * n + a2])
	return idx


func _ring_normals(v: PackedVector3Array, rows: int, n: int) -> PackedVector3Array:
	var nn := PackedVector3Array()
	nn.resize(v.size())
	for q in rows:
		for a in n:
			var pu := v[mini(q + 1, rows - 1) * n + a] - v[maxi(q - 1, 0) * n + a]
			var pv := v[q * n + (a + 1) % n] - v[q * n + (a + n - 1) % n]
			var k := pv.cross(pu).normalized()
			nn[q * n + a] = Vector3.UP if k.length_squared() < 0.1 else (k if k.y > 0.0 else -k)
	return nn


func _array_mesh(v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array, c := PackedColorArray()) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_INDEX] = idx
	if c.size() == v.size(): arrays[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _put_mesh(mesh: Mesh, mat: Material, layer := 1, shadows := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = layer
	mi.extra_cull_margin = 60.0
	if not shadows: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _make_sea() -> void:
	_sea_mat = _mat("next_sea")
	_sea = _put_mesh(_disc(700.0), _sea_mat, SEA_LAYER)
	_sea.position.y = SEA_Y


func _shelf_y(d: float) -> float:
	if d < 1.0: return 0.115 - 0.20 * (d + 0.3)
	if d < 3.0: return lerpf(-0.145, -0.55, (d - 1.0) / 2.0)
	return lerpf(-0.55, -2.35, smoothstep(3.0, 9.0, d))


func _make_shelf() -> void:
	var rows := 44
	var n := 360
	var v := PackedVector3Array()
	var lump := FastNoiseLite.new()
	lump.frequency = 0.35
	for q in rows:
		var d := -0.55 + 10.0 * pow(float(q) / (rows - 1), 1.5)
		for a in n:
			var th := TAU * a / n
			var p := Vector2(cos(th), sin(th)) * (_outline(th) + d)
			v.append(Vector3(p.x, _shelf_y(d) + lump.get_noise_2d(p.x, p.y) * 0.16 * smoothstep(0.2, 2.5, d), p.y))
	_put_mesh(_array_mesh(v, _ring_normals(v, rows, n), _rings(rows, n)), _mat("next_shelf"))


func _rock_mat() -> ShaderMaterial:
	return view.land._prop_mats[0]


func _plain(base: Color, second: Color) -> ShaderMaterial:
	var m := _mat("next_prop")
	for k: String in ["seen", "biome", "tex_clay"]: m.set_shader_parameter(k, _rock_mat().get_shader_parameter(k))
	m.set_shader_parameter("pop", false)
	m.set_shader_parameter("base_c", base)
	m.set_shader_parameter("second_c", second)
	return m


func _make_sunken() -> void:
	var m := _plain(Color(0.60, 0.53, 0.47), Color(0.80, 0.73, 0.64))
	m.set_shader_parameter("rocky", 1.0)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var lists: Array = [[], [], []]
	for i in 70:
		var th := r.randf() * TAU
		var d := r.randf_range(0.5, 6.5)
		var s := r.randf_range(0.16, 0.42) * (1.0 if d < 2.5 else 1.8)
		if r.randf() < 0.14: s *= 2.0
		var p := Vector2(cos(th), sin(th)) * (_outline(th) + d)
		var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, s * r.randf_range(0.8, 1.5), s))
		lists[i % 3].append(Transform3D(b, Vector3(p.x, _shelf_y(d) - s * 0.25, p.y)))
	for k in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = view.land.load_mesh(["rock_a", "rock_b", "rock_c"][k], SphereMesh.new())
		mm.instance_count = lists[k].size()
		for i in lists[k].size():
			mm.set_instance_transform(i, lists[k][i])
			mm.set_instance_custom_data(i, Color(r.randf(), 0, 0, 0))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.custom_aabb = AABB(Vector3(-40, -4, -40), Vector3(80, 10, 80))
		add_child(mi)


## Other islands on the horizon: low lumps of clay, paler the further away. One in four has not been coloured yet.
func _make_far() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var colours: Array = [[Color(0.36, 0.70, 0.62), Color(0.88, 0.78, 0.60)], [Color(0.82, 0.55, 0.20), Color(0.90, 0.76, 0.52)], [Color(0.50, 0.20, 0.24), Color(0.86, 0.70, 0.56)], [Color(0.91, 0.87, 0.78), Color(0.91, 0.87, 0.78)]]
	for i in 9:
		var th := TAU * i / 9.0 + r.randf_range(-0.25, 0.25)
		var far := r.randf_range(85.0, 190.0)
		var wide := r.randf_range(11.0, 24.0)
		var high := r.randf_range(3.5, 9.0)
		var bump := FastNoiseLite.new()
		bump.seed = i * 31 + 3
		bump.frequency = 0.07
		var n := 72
		var rows := 26
		var v := PackedVector3Array()
		var c := PackedColorArray()
		for q in rows:
			var u := float(q) / (rows - 1)
			for a in n:
				var t := TAU * a / n
				var rr := wide * (1.0 + 0.35 * bump.get_noise_2d(cos(t) * 12.0, sin(t) * 12.0)) * u
				var p := Vector2(cos(t), sin(t)) * rr
				var y := high * pow(1.0 - u, 0.8) * (0.55 + 0.9 * bump.get_noise_2d(p.x + 50.0, p.y)) + 0.5 * smoothstep(1.0, 0.9, u) - 0.25
				v.append(Vector3(p.x, y, p.y))
				c.append(Color(smoothstep(0.80, 0.93, u), 0, 0))
		var pair: Array = colours[i % 4]
		var mi := _put_mesh(_array_mesh(v, _ring_normals(v, rows, n), _rings(rows, n), c), _plain(pair[0], pair[1]))
		mi.position = Vector3(cos(th) * far, SEA_Y, sin(th) * far)


## Clouds: balls of pale clay pressed into one another, the outside of all of them taken along rays from the middle.
func _make_clouds() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 9
	var ico := BodyField.icosphere(5)
	var dirs: PackedVector3Array = ico[0]
	var tris: PackedInt32Array = ico[1]
	var m := _plain(Color(0.97, 0.94, 0.90), Color(0.97, 0.94, 0.90))
	m.set_shader_parameter("emit", 0.30)
	_cloud_mat = m
	var near := {}
	for t in range(0, tris.size(), 3):
		for e in 3:
			var a := tris[t + e]
			if not near.has(a): near[a] = []
			near[a].append(tris[t + (e + 1) % 3])
	for i in 13:
		var balls: Array[Vector4] = []
		var n := r.randi_range(5, 8)
		for k in n:
			var x := lerpf(-1.0, 1.0, (k + 0.5) / n)
			balls.append(Vector4(x * 1.5 + r.randf_range(-0.1, 0.1), r.randf_range(-0.05, 0.22) + 0.25 * (1.0 - x * x), r.randf_range(-0.25, 0.25), r.randf_range(0.38, 0.62) * (1.0 - 0.35 * absf(x))))
		var v := PackedVector3Array()
		for d in dirs:
			var best := 0.05
			for b in balls:
				var o := Vector3(b.x, b.y, b.z)
				var along := d.dot(o)
				var q := b.w * b.w - (o.length_squared() - along * along)
				if q > 0.0: best = maxf(best, along + sqrt(q))
			var p := d * best
			if p.y < -0.22: p.y = -0.22 + (p.y + 0.22) * 0.25
			v.append(p)
		for pass_no in 5:                          # rub it smooth
			var w := v.duplicate()
			for k in v.size():
				var s := Vector3.ZERO
				for q: int in near[k]: s += w[q]
				v[k] = w[k].lerp(s / (near[k] as Array).size(), 0.5)
		var nn := PackedVector3Array()
		nn.resize(v.size())
		for t in range(0, tris.size(), 3):
			var f := (v[tris[t + 2]] - v[tris[t]]).cross(v[tris[t + 1]] - v[tris[t]])
			if f.dot(v[tris[t]]) < 0.0: f = -f
			for e in 3: nn[tris[t + e]] += f
		for k in nn.size(): nn[k] = nn[k].normalized()
		var th := TAU * i / 13.0 + r.randf_range(-0.15, 0.15)
		var far := r.randf_range(90.0, 170.0)
		var mi := _put_mesh(_array_mesh(v, nn, _wound(v, nn, tris)), m)
		mi.position = Vector3(cos(th) * far, far * r.randf_range(0.12, 0.34), sin(th) * far)
		mi.rotation.y = -th + PI * 0.5 + r.randf_range(-0.4, 0.4)
		mi.scale = Vector3.ONE * far * r.randf_range(0.055, 0.10)


## Godot's front faces wind clockwise.
func _wound(v: PackedVector3Array, n: PackedVector3Array, tris: PackedInt32Array) -> PackedInt32Array:
	var out := tris.duplicate()
	for t in range(0, tris.size(), 3):
		if (v[tris[t + 1]] - v[tris[t]]).cross(v[tris[t + 2]] - v[tris[t]]).dot(n[tris[t]]) > 0.0:
			out[t + 1] = tris[t + 2]
			out[t + 2] = tris[t + 1]
	return out


func _make_mirror() -> void:
	_mirror = SubViewport.new()
	_mirror.size = Vector2i(960, 540)
	_mirror.world_3d = get_viewport().find_world_3d()
	_mirror.use_hdr_2d = true
	_mirror.positional_shadow_atlas_size = 0
	_mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_mirror)
	_mcam = Camera3D.new()
	_mirror.add_child(_mcam)
	_mcam.cull_mask = (0xFFFFF & ~SEA_LAYER) | MIRROR_BIT
	_mcam.current = true
	RenderingServer.viewport_set_measure_render_time(_mirror.get_viewport_rid(), true)
	_sea_mat.set_shader_parameter("mirror_tex", _mirror.get_texture())


## The camera turned over at the surface of the water. The picture comes out upside down; the sea reads it that way.
func _follow_mirror() -> void:
	if _mcam == null: return
	var t := cam.global_transform
	var up := Vector3(1, -1, 1)
	_mcam.global_transform = Transform3D(Basis(t.basis.x * up, -(t.basis.y * up), t.basis.z * up), Vector3(t.origin.x, 2.0 * SEA_Y - t.origin.y, t.origin.z))
	_mcam.fov = cam.fov
	_mcam.near = cam.near
	_mcam.far = cam.far


func _make_post() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var im := ShaderMaterial.new()
	im.shader = _sh("next_ink")
	im.render_priority = 100
	_ink = MeshInstance3D.new()
	_ink.mesh = quad
	_ink.material_override = im
	_ink.extra_cull_margin = 16384.0
	_ink.layers = SEA_LAYER
	_ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(_ink)
	_ink.position = Vector3(0, 0, -1)
	_ink.visible = false
	var layer := CanvasLayer.new()
	add_child(layer)
	_film = ColorRect.new()
	_film.set_anchors_preset(Control.PRESET_FULL_RECT)
	_film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := ShaderMaterial.new()
	fm.shader = _sh("next_film")
	_film.material = fm
	layer.add_child(_film)
	_sky = ShaderMaterial.new()
	_sky.shader = _sh("next_sky")
	for m in _flesh:
		var hull := ShaderMaterial.new()
		hull.shader = _sh("next_hull")
		var c: Color = m.get_shader_parameter("base_colour")
		hull.set_shader_parameter("line_c", Color.from_hsv(c.h, minf(c.s * 1.15, 1.0), c.v * 0.28))
		_hulls.append(hull)


# ------------------------------------------------------------------ the three looks

func _apply(lk: int) -> void:
	look = lk
	var way := -st.key.global_transform.basis.z
	for m in _mats:
		m.set_shader_parameter("look", lk)
		m.set_shader_parameter("sun_way", way)
	_sky.set_shader_parameter("sun_way", way)
	for i in _flesh.size(): _flesh[i].next_pass = _hulls[i] if lk == 3 else null
	_ink.visible = lk == 2
	_light()


func _all(key: String, v: Variant) -> void:
	for m in _mats: m.set_shader_parameter(key, v)


func _set_on(m: ShaderMaterial, values: Dictionary) -> void:
	for k: String in values: m.set_shader_parameter(k, values[k])


func _set_env(values: Dictionary) -> void:
	for k: String in values: st.env.set(k, values[k])


func _light() -> void:
	var env := st.env
	if env.sky == null:
		env.sky = Sky.new()
		env.sky.sky_material = _sky
		env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	_set_env({"background_mode": Environment.BG_SKY, "background_energy_multiplier": 1.0, "ambient_light_source": Environment.AMBIENT_SOURCE_SKY,
		"ambient_light_sky_contribution": 1.0, "fog_enabled": true, "fog_mode": Environment.FOG_MODE_DEPTH, "fog_sky_affect": 0.0, "fog_light_energy": 1.0,
		"tonemap_exposure": 1.0, "adjustment_enabled": true, "ssao_enabled": look != 2, "ssil_enabled": look == 1, "glow_enabled": look != 2, "glow_bloom": 0.0})
	st.key.directional_shadow_max_distance = 40.0
	st.key.rotation_degrees = [Vector3(-46.0, -78.0, 0.0), Vector3(-13.0, -112.0, 0.0), Vector3(-38.0, -60.0, 0.0)][hour]
	var film := _film.material as ShaderMaterial
	_all("shade_c", Vector3(0.46, 0.44, 0.66))
	_all("ember", 0.0)
	_cloud_mat.set_shader_parameter("emit", [0.30, 0.10, 0.0][hour])
	_sky.set_shader_parameter("sun_c", Color(1.0, 0.92, 0.74))
	_sky.set_shader_parameter("low_c", Color(0.55, 0.52, 0.42))
	_sky.set_shader_parameter("stars", 0.0)
	_sea_mat.set_shader_parameter("foam_c", Color(0.98, 0.95, 0.89))
	match look:
		1:
			st.key.light_color = Color(1.0, 0.93, 0.82)
			st.key.light_energy = 1.75
			_set_env({"ambient_light_energy": 0.55, "tonemap_mode": Environment.TONE_MAPPER_ACES, "tonemap_white": 6.0, "ssao_radius": 0.45, "ssao_intensity": 3.2, "ssao_power": 1.5,
				"ssao_light_affect": 0.35, "ssil_radius": 1.2, "ssil_intensity": 0.9, "glow_intensity": 0.45, "glow_hdr_threshold": 1.15, "adjustment_saturation": 1.05, "adjustment_contrast": 1.0,
				"fog_light_color": Color(0.90, 0.90, 0.86), "fog_density": 0.75, "fog_depth_begin": 12.0, "fog_depth_end": 260.0, "fog_depth_curve": 0.8})
			_set_on(_sky, {"top_c": Color(0.33, 0.55, 0.74), "mid_c": Color(0.63, 0.78, 0.84), "hor_c": Color(0.95, 0.90, 0.80), "strokes": 0.35, "flat_steps": 0.0})
			_all("clouds", 0.45)
			_set_on(_sea_mat, {"shallow_c": Color(0.42, 0.76, 0.70), "mid_c": Color(0.08, 0.46, 0.55), "deep_c": Color(0.03, 0.20, 0.34), "mirror_max": 0.70, "clear": 1.5})
			_set_on(film, {"paper": 0.0, "grain": 0.040, "edge": 0.20})
		2:
			st.key.light_color = Color(1.0, 0.96, 0.88)
			st.key.light_energy = 1.32
			_set_env({"ambient_light_energy": 0.58, "tonemap_mode": Environment.TONE_MAPPER_LINEAR, "adjustment_saturation": 1.08, "adjustment_contrast": 1.0,
				"fog_light_color": Color(0.95, 0.91, 0.80), "fog_density": 0.72, "fog_depth_begin": 20.0, "fog_depth_end": 240.0, "fog_depth_curve": 1.0})
			_set_on(_sky, {"top_c": Color(0.52, 0.74, 0.80), "mid_c": Color(0.74, 0.86, 0.84), "hor_c": Color(0.97, 0.92, 0.78), "strokes": 0.8, "flat_steps": 1.0})
			_all("clouds", 0.0)
			_set_on(_sea_mat, {"shallow_c": Color(0.50, 0.82, 0.76), "mid_c": Color(0.24, 0.62, 0.68), "deep_c": Color(0.14, 0.42, 0.56), "clear": 1.5})
			_set_on(film, {"paper": 0.075, "grain": 0.0, "edge": 0.08})
		3:
			st.key.light_color = Color(1.0, 0.92, 0.78)
			st.key.light_energy = 1.95
			_set_env({"ambient_light_energy": 0.36, "tonemap_mode": Environment.TONE_MAPPER_FILMIC, "tonemap_white": 5.0, "ssao_radius": 0.42, "ssao_intensity": 3.0, "ssao_power": 1.5,
				"ssao_light_affect": 0.30, "glow_intensity": 0.35, "glow_hdr_threshold": 1.1, "adjustment_saturation": 1.20, "adjustment_contrast": 1.12, "tonemap_exposure": 1.04,
				"fog_light_color": Color(0.80, 0.88, 0.92), "fog_density": 0.55, "fog_depth_begin": 22.0, "fog_depth_end": 420.0, "fog_depth_curve": 0.9})
			_set_on(_sky, {"top_c": Color(0.33, 0.61, 0.82), "mid_c": Color(0.60, 0.82, 0.89), "hor_c": Color(0.98, 0.94, 0.85), "strokes": 1.0, "flat_steps": 0.0})
			_all("clouds", 0.38)
			_set_on(_sea_mat, {"shallow_c": Color(0.38, 0.80, 0.72), "mid_c": Color(0.06, 0.52, 0.62), "deep_c": Color(0.02, 0.26, 0.48), "mirror_max": 0.34, "clear": 1.35})
			_set_on(film, {"paper": 0.030, "grain": 0.015, "edge": 0.10})
	if _calm_clouds: _all("clouds", 0.0)
	if hour > 0:
		var way := -st.key.global_transform.basis.z
		_all("sun_way", way)
		_sky.set_shader_parameter("sun_way", way)
	if hour == 1:
		st.key.light_color = Color(1.0, 0.60, 0.30)
		st.key.light_energy = 2.3
		_set_env({"ambient_light_energy": 0.60, "fog_light_color": Color(0.96, 0.66, 0.50), "fog_density": 0.70, "glow_intensity": 0.7, "glow_hdr_threshold": 1.0})
		_set_on(_sky, {"top_c": Color(0.36, 0.40, 0.62), "mid_c": Color(0.86, 0.58, 0.53), "hor_c": Color(1.0, 0.78, 0.50), "low_c": Color(0.45, 0.32, 0.34), "sun_c": Color(1.0, 0.62, 0.28)})
		_all("clouds", 0.0)
		_set_on(_sea_mat, {"shallow_c": Color(0.44, 0.66, 0.62), "mid_c": Color(0.16, 0.42, 0.52), "deep_c": Color(0.09, 0.22, 0.38), "mirror_max": 0.62})
	elif hour == 2:
		st.key.light_color = Color(0.62, 0.74, 1.0)
		st.key.light_energy = 0.62
		_set_env({"ambient_light_energy": 0.95, "fog_light_color": Color(0.17, 0.19, 0.34), "fog_density": 0.75, "glow_intensity": 0.9, "glow_hdr_threshold": 0.7, "adjustment_saturation": 1.0})
		_set_on(_sky, {"top_c": Color(0.055, 0.07, 0.17), "mid_c": Color(0.13, 0.17, 0.34), "hor_c": Color(0.30, 0.31, 0.47), "low_c": Color(0.10, 0.10, 0.18), "sun_c": Color(0.35, 0.42, 0.62), "stars": 1.6})
		_all("clouds", 0.0)
		_all("ember", 2.6)
		_set_on(_sea_mat, {"shallow_c": Color(0.24, 0.46, 0.52), "mid_c": Color(0.08, 0.24, 0.36), "deep_c": Color(0.04, 0.11, 0.22), "mirror_max": 0.60})
