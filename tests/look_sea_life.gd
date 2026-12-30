extends Node
## The big fish in all its states, the hunters' homes and the mussels, with a plain half clear plane standing in for the sea.
##   python tools/gpu_run.py --timeout 60 -- res://tests/look_sea_life.tscn -- [fish|close|shore|unseen]
const OUT := "res://.local/shots/V/"
const DT := 1.0 / 30.0

var st: Studio
var land: IslandView
var isl: Island
var sea: Sea
var cam: Camera3D
var fish: BigFish
var homes_view: HomeMarks
var sea_life: SeaLife
var shots := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1280, 720)
	var args := OS.get_cmdline_user_args()
	var what: String = args[0] if not args.is_empty() else "fish"
	st = Studio.new()
	add_child(st)
	st.rig.locked = true
	st.rig.set_process(false)
	st.close_up()
	st.env.background_color = Color(0.45, 0.66, 0.86)
	st.env.background_energy_multiplier = 1.15
	st.table.visible = false
	var plan := RunPlan.make("bird")
	isl = plan.island(1, Tuning.new())
	sea = Sea.make(isl)
	land = IslandView.new()
	add_child(land)
	land.build(isl)
	if what != "unseen": land.reveal_all(0.01)
	_sea()
	cam = st.rig.camera
	cam.fov = 45.0
	cam.near = 0.05
	cam.far = 300.0
	match what:
		"close": await _close()
		"shore": await _shore()
		"unseen": await _unseen()
		_: await _fish()
	get_tree().quit()


func _sea() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.10, 0.55, 0.64, 0.80)
	m.roughness = 0.35
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = m
	mi.position.y = Sea.LEVEL
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _ground(p: Vector2) -> float:
	var d: float = sea.beyond(p)
	if d > -Sea.LIP: return sea.floor_at(p, d)
	return land.ground(p)


func _animal(seed_text: String, at: Vector3) -> FleshBody:
	var kin := Kin.roll(seed_text, [Kin.LEGS, Kin.EYES, Kin.MOUTH, Kin.FINS])
	var body := FleshBody.new()
	add_child(body)
	body.setup(FleshBaker.bake(kin.design, kin.steps, kin.branch), FleshBody.materials(kin.looks))
	body.size = 0.4
	body.at = at
	body.yaw = 0.8
	body.step(0.016)
	return body


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + name + ".png"))


func _info() -> Array[int]:
	return [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]


## The fish as the player meets it: seen from behind a swimmer some way out.
func _fish() -> void:
	fish = BigFish.new()
	add_child(fish)
	fish.setup(_ground)
	print("bake ms ", BigFish.bake_ms, "  triangles ", BigFish.triangles())
	var knocks: Array[String] = []
	var clock := [0.0]
	fish.burst.connect(func(_p: Vector2, s: float) -> void: knocks.append("%.2f at %.2f" % [s, clock[0]]))
	var way := Vector2.from_angle(PI - 0.5)
	var prey: Vector2 = sea.place(way, 7.0)
	var swimmer := _animal("sea you", Vector3(prey.x, Sea.LEVEL - 0.12, prey.y))
	var back := -way
	var eye: Vector2 = prey + back * 5.2 + Vector2(-back.y, back.x) * 1.0
	cam.global_position = Vector3(eye.x, 2.9, eye.y)
	cam.look_at(Vector3(prey.x + way.x * 0.6, 0.5, prey.y + way.y * 0.6))
	await _frames(40)
	var plain := _info()
	var d := {"state": 1, "p": prey + way * 5.0, "dir": 0.0, "t": 0.0, "id": -1, "near": 0.6, "full": 0.0}
	var side := Vector2(-way.y, way.x)
	var t := 0.0
	# gliding in as a shadow, from the right and beyond
	while t < 3.0:
		t += DT
		d.p = prey + way * lerpf(5.0, 2.4, t / 3.0) + side * lerpf(4.0, -0.6, t / 3.0)
		fish.show_at(DT, d, isl)
		await get_tree().process_frame
		if absf(t - 1.8) < DT * 0.5: await _shot("fish_1a")
	await _shot("fish_1b")
	print("shadow draws ", _info()[0] - plain[0])
	d.state = 2
	t = 0.0
	var a := atan2(way.y, way.x)
	var n := 0
	var marks: Array[float] = [0.8, 1.8, 2.8, 3.7]
	while t < 3.8:
		t += DT
		a += DT * 1.4
		d.p = prey + Vector2.from_angle(a) * 2.3
		fish.show_at(DT, d, isl)
		await get_tree().process_frame
		if n < marks.size() and t >= marks[n]:
			await _shot("fish_2_%d" % n)
			n += 1
	var now := _info()
	print("fin draws ", now[0] - plain[0], " primitives ", now[1] - plain[1])
	d.state = 3
	d.p = prey
	t = 0.0
	n = 0
	clock[0] = 0.0
	marks = [0.25, 0.5, 0.66, 0.8, 0.96, 1.25, 1.5, 1.75, 2.1, 3.0]
	var most := 0
	var tris := 0
	while t < 3.05:
		t += DT
		clock[0] = t
		if t > 0.9:
			d.state = 4
			swimmer.visible = false
		fish.show_at(DT, d, isl)
		await get_tree().process_frame
		now = _info()
		most = maxi(most, now[0] - plain[0])
		tris = maxi(tris, now[1] - plain[1])
		if n < marks.size() and t >= marks[n] - 0.001:
			await _shot("fish_3_%d" % n)
			n += 1
	print("strike draws ", most, " primitives ", tris)
	print("bursts ", knocks)


## The fish itself, lifted out of the water, for judging its shape.
func _close() -> void:
	fish = BigFish.new()
	add_child(fish)
	fish.setup(_ground)
	print("bake ms ", BigFish.bake_ms, "  triangles ", BigFish.triangles())
	var way := Vector2.from_angle(PI - 0.5)
	var at: Vector2 = sea.place(way, 9.0)
	fish.show_at(DT, {"state": 2, "p": at, "dir": 0.0}, isl)
	fish.set_process(false)
	var body: Node3D = fish.get("_body")
	var upper: Node3D = fish.get("_upper")
	var lower: Node3D = fish.get("_lower")
	body.visible = true
	body.global_position = Vector3(at.x, 2.4, at.y)
	for c in fish.get_children():
		if c != body: c.visible = false
	var centre := body.global_position
	var views := {"side": Vector3(1, 0.08, 0), "front": Vector3(0.45, 0.18, -1), "top": Vector3(0.01, 1, 0.0), "quarter": Vector3(0.8, 0.45, -0.75)}
	cam.fov = 38.0
	for open: float in [0.0, 0.8]:
		upper.rotation.x = open
		lower.rotation.x = -open * 1.08 - 0.03
		for name: String in views:
			body.basis = Basis.IDENTITY
			cam.global_position = centre + (views[name] as Vector3).normalized() * 8.6
			cam.look_at(centre + Vector3(0, 0.1, 0), Vector3.UP if name != "top" else Vector3.LEFT)
			await _frames(4)
			await _shot("close_%s_%d" % [name, int(open > 0.0)])


func _shore() -> void:
	homes_view = HomeMarks.new()
	add_child(homes_view)
	homes_view.setup(isl, _ground, land)
	sea_life = SeaLife.new()
	add_child(sea_life)
	# mussels by hand where the island has none of its own yet
	var spot := -1
	for i in isl.food.size():
		if isl.food_kind[i] == 3 and spot < 0: spot = i
	print("mussel spots ", Array(isl.food_kind).count(3))
	if spot < 0:
		for k in sea.mussels.size():
			isl.food.append(sea.mussels[k])
			isl.food_kind.append(3)
			if spot < 0: spot = isl.food.size() - 1
	sea_life.setup(isl, _ground, land)
	var left := PackedInt32Array()
	left.resize(isl.food.size())
	left.fill(4)
	var mid := Vector2(-10.0, 1.0)
	for k in isl.food.size():
		if isl.food_kind[k] == 0 and sea.beyond(isl.food[k]) < -6.0:
			mid = isl.food[k]
			break
	var kin := Kin.roll("bird:hunter", [Kin.LEGS, Kin.EYES, Kin.MOUTH])
	var homes: Array[Dictionary] = [{"p": mid, "r": 3.8, "id": 2, "warn": 0.0, "calm": 0.0, "kin": kin}]
	var y := land.ground(mid)
	_animal("bird:hunter", Vector3(mid.x, y, mid.y))
	cam.global_position = Vector3(mid.x - 4.0, y + 4.6, mid.y + 6.6)
	cam.look_at(Vector3(mid.x, y, mid.y + 0.4))
	await _frames(40)
	var plain := _info()
	homes_view.show_at(DT, homes, -1)
	await _frames(4)
	await _shot("home_0")
	var now := _info()
	print("home draws ", now[0] - plain[0], " primitives ", now[1] - plain[1])
	cam.global_position = Vector3(mid.x + 3.8 - 0.4, land.ground(mid + Vector2(3.8, 0)) + 1.1, mid.y + 2.0)
	cam.look_at(Vector3(mid.x + 3.6, land.ground(mid + Vector2(3.8, 0)) + 0.15, mid.y - 0.2))
	await _frames(4)
	await _shot("home_1")
	for i in 6:
		homes_view.show_at(DT, homes, 0)
		await get_tree().process_frame
	await _shot("home_2_growl")
	homes[0].id = -1
	for i in 36:
		homes_view.show_at(DT, homes, -1)
		await get_tree().process_frame
	await _shot("home_3_sinking")

	var p := isl.food[spot]
	var seaward := p.normalized()
	var eye := p - seaward * 1.9 + Vector2(-seaward.y, seaward.x) * 0.6
	cam.global_position = Vector3(eye.x, 1.35, eye.y)
	cam.look_at(Vector3(p.x, 0.05, p.y))
	_animal("sea you", Vector3(p.x - seaward.y * 0.75, _ground(p), p.y + seaward.x * 0.75))
	sea_life.visible = false
	await _frames(20)
	plain = _info()
	sea_life.visible = true
	sea_life.show_at(DT, left)
	await _frames(4)
	await _shot("mussel_0")
	print("mussel draws ", _info()[0] - plain[0])
	left[spot] = 1
	for i in 10:
		sea_life.show_at(DT, left)
		await get_tree().process_frame
	await _shot("mussel_1_eaten")
	left[spot] = 3
	for i in 9:
		sea_life.show_at(DT, left)
		await get_tree().process_frame
	await _shot("mussel_2_grown")


## Cairns on land nobody has seen stay away, and rise with it.
func _unseen() -> void:
	homes_view = HomeMarks.new()
	add_child(homes_view)
	homes_view.setup(isl, land.real_ground, land)
	var mid := Vector2(-6.0, 1.0)
	var homes: Array[Dictionary] = [{"p": mid, "r": 3.8, "id": 2, "warn": 0.0, "calm": 0.0, "kin": Kin.roll("bird:hunter")}]
	homes_view.show_at(DT, homes, -1)
	cam.global_position = Vector3(mid.x - 4.0, 6.0, mid.y + 7.0)
	cam.look_at(Vector3(mid.x, 0.5, mid.y))
	await _frames(30)
	await _shot("unseen_0")
	land.reveal_all(2.0)
	await _frames(45)
	await _shot("unseen_1")
	await _frames(120)
	await _shot("unseen_2")
