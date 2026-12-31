extends Node
## Pictures and GPU milliseconds of the painted island, on the real Studio, WildSim, WildView and LeadCamera.
##   python tools/gpu_run.py --timeout 280 -- res://tests/look_painted.tscn -- [names ...]
## Pictures go to .local/shots/look/. Writes no save and no settings.

const OUT := "res://.local/shots/look/"
const ALL: Array[String] = ["start", "coast", "land", "wade", "dusk", "night", "rain", "heat", "spring", "late", "autumn", "frost", "fur", "curl30", "curl60", "curl100", "unseen",
	"barrier_0", "barrier_1", "barrier_2", "barrier_3", "barrier_4", "barrier_5", "barrier_6", "barrier_7", "barrier_8", "barrier_9"]
const SEASON_OF := {"spring": 0, "late": 2, "autumn": 3, "frost": 4}

var st: Studio
var cam: Camera3D
var sim: WildSim
var view: WildView
var lead: LeadCamera
var planet: Planet
var isl: Island
var barrier := -1
var fur := false
var _cpu := 0.0
var _steps := 0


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
	st.look.auto = false
	cam = st.rig.camera
	cam.near = LeadCamera.NEAR
	planet = Planet.new()
	add_child(planet)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var want := OS.get_cmdline_user_args()
	if want.is_empty(): want = PackedStringArray(ALL)
	for name in want:
		if name.begins_with("barrier_"): await _barrier(int(name.get_slice("_", 1)))
		elif name.begins_with("win_"): await _won(int(name.get_slice("_", 1)))
		else: await _view_of(name)
	print("WildView.step: %.2f ms on the CPU, average of %d" % [_cpu / maxi(_steps, 1) / 1000.0, _steps])
	get_tree().quit()


## A new island, the animals on it, the whole land seen.
func _world(p_barrier: int, p_fur: bool) -> void:
	if view and barrier == p_barrier and fur == p_fur: return
	if view:
		lead.queue_free()
		view.queue_free()
		await get_tree().process_frame
	barrier = p_barrier
	fur = p_fur
	var plan := RunPlan.make("next0")
	for g: int in [Kin.LEGS, Kin.EYES, Kin.EARS]:
		if g != plan.you.null_gene and plan.you.step(g) < 2: plan.you.set_step(g, 2)
	for g in Kin.COUNT:
		if plan.you.step(g) > 0 and plan.you.design.of_family(g).is_empty(): plan.you.design.sprout(g, plan.you.seed_text)
	plan.you.design.grow_up(1.0)
	plan.you.grow()
	if p_fur: plan.you.looks.fur = 1.0
	var spec: Dictionary = plan.islands[1].duplicate()
	if p_barrier >= 0:
		spec["barrier"] = p_barrier
		isl = Island.make_wild("sea%d:0" % p_barrier, 0.85 if p_barrier == Kin.SPIKES else 0.0, 0.6 if p_barrier == Kin.FINS else 0.0, 0.5, p_barrier, Tuning.new())
	else:
		isl = plan.island(1, Tuning.new())
	var kins: Array[Kin] = [plan.you]
	seed(7)
	sim = WildSim.make(isl, spec, kins, plan.hunter, plan.grazer, 5, 3.0)
	sim._next_beat = sim.time + 9999.0
	view = WildView.new()
	add_child(view)
	view.setup(sim, st)
	if not view.bank.ready(sim.leader.kin): await view.ready_to_play
	view.land.reveal_all(0.0)
	lead = LeadCamera.new()
	add_child(lead)
	lead.planet = planet
	lead.setup(cam, view, sim)
	_hour(0.0, 0.45)
	for i in 30:
		sim.tick(WildSim.Wish.new())
		view.take(sim.events.duplicate())
		sim.events.clear()
		_step()
		await get_tree().process_frame


## dark 0..1, sun as WildSim.sun() should read
func _hour(dark: float, sun: float) -> void:
	sim.dark = dark
	var day: float = WildSim.DUSK[sim.season()] + 18.0
	var d := sun * day if sun <= 1.0 else day + (sun - 1.0) * (190.0 - day)
	sim.time = fposmod(d - 10.0 + 180.0, 190.0)


func _step() -> void:
	var t := Time.get_ticks_usec()
	view.step(WildSim.DT)
	_cpu += Time.get_ticks_usec() - t
	_steps += 1


## Everybody stands still: only the bodies move.
func _settle(n: int) -> void:
	for f in n:
		for b in sim.beasts: b.vel = Vector2.ZERO
		_step()
		st.look.curl(planet.k)
		await get_tree().process_frame


## A point `inland` metres inside the shore on the way th.
func _at(th: float, inland: float) -> Vector2:
	var d := Vector2.from_angle(th)
	return isl.sea.place(d, -inland) if isl.sea else d * 12.0


## A way along the beach, leaning out to sea.
func _along(th: float, out := 0.35) -> Vector2:
	return ((_at(th + 0.12, 0.0) - _at(th, 0.0)).normalized() + Vector2.from_angle(th) * out).normalized()


func _face(b: WildSim.Beast, way: Vector2) -> void:
	b.yaw = atan2(-way.x, -way.y)


func _wet_state(b: WildSim.Beast) -> void:
	var d := isl.sea.beyond(b.pos) if isl.sea else -9.0
	b.out = d
	b.wade = clampf((d + 0.1) / 1.4, 0.0, 1.0)
	b.swims = d > 1.8


func _pack(at: Vector2, way: Vector2, spread: Array[Vector2] = []) -> void:
	if spread.is_empty(): spread = [Vector2(-0.75, 1.25), Vector2(0.85, 0.95), Vector2(0.15, 2.3), Vector2(0.9, -0.4), Vector2(-1.4, 1.9)]
	var l := sim.leader
	l.pos = at
	_face(l, way)
	_wet_state(l)
	var side := Vector2(-way.y, way.x)
	var n := 0
	for b in sim.beasts:
		if b == l or b.role != WildSim.Role.PACK or n >= spread.size(): continue
		b.pos = at + side * spread[n].x + way * spread[n].y
		_face(b, way.rotated(0.5 - 0.35 * n))
		_wet_state(b)
		n += 1


## The camera of the game behind the leader, looking along way.
func _game_cam(way: Vector2, zoom := 0.0, pitch := -1.0) -> void:
	lead.yaw = atan2(-way.x, -way.y)
	if pitch >= 0.0: lead.pitch = pitch
	lead.zoom = zoom
	lead._body_id = 0
	lead._fly = 1.0
	var body := view.leader_body()
	lead._focus = body.at
	lead._body_id = body.get_instance_id()
	lead.step(0.0)


func _eye(from: Vector3, to: Vector3, fov := 52.0) -> void:
	cam.fov = fov
	cam.global_position = from
	cam.look_at(to)


func _view_of(name: String) -> void:
	await _world(-1, name == "fur")
	var th := 1.95
	var way := _along(th, 0.6)
	sim.rain = 0.0
	sim.wet = 0.0
	sim.heat = 0.0
	sim.plan["index"] = SEASON_OF.get(name, 1)
	_hour(0.0, 0.45)
	match name:
		"start":
			way = (isl.goal - isl.nest).normalized()
			_pack(isl.nest + way * 0.6, way, [Vector2(-0.6, 0.2), Vector2(0.6, 0.0), Vector2(-0.3, -0.5), Vector2(0.4, 0.8), Vector2(-0.8, 0.9)])
			await _settle(12)
			_game_cam(way)
		"coast":
			way = Vector2.from_angle(th).rotated(0.35)
			_pack(_at(th, 2.2), way)
			await _settle(12)
			_game_cam(way)
		"land", "spring", "late", "autumn", "frost", "rain":
			_pack(_at(th, 5.0), way)
			await _settle(12)
			_game_cam(way.rotated(-0.4), 0.3)
		"wade":
			way = _along(2.45, 0.1)
			var out := Vector2.from_angle(2.45)
			var shore := _at(2.45, 0.0)
			_pack(shore + out * 1.1 + way * 0.0, way, [Vector2(-0.9, 2.4), Vector2(1.1, 0.4)])
			# whoever is third stands on the beach, the second swims
			var n := 0
			for b in sim.beasts:
				if b == sim.leader or b.role != WildSim.Role.PACK: continue
				n += 1
				if n == 1: b.pos = shore + out * 2.8 + way * 1.8
				elif n == 2: b.pos = shore + out * 0.7 + way * 1.0
				else: b.pos = shore - out * 0.8 + way * (0.4 * n)
				_wet_state(b)
			await _settle(30)
			var p := sim.leader.pos
			view.ring(p, 0.8)
			await _settle(8)
			_eye(Vector3(p.x - way.x * 1.9 - out.x * 0.5, Sea.LEVEL + 0.95, p.y - way.y * 1.9 - out.y * 0.5), Vector3(p.x + way.x * 0.6, Sea.LEVEL + 0.2, p.y + way.y * 0.6))
		"dusk":
			_hour(0.3, 0.93)
			_pack(_at(th, 2.0), way)
			await _settle(12)
			_game_cam(way)
		"night":
			_hour(1.0, 1.5)
			_pack(_at(th, 2.0), way)
			await _settle(12)
			_game_cam(way)
		"heat":
			sim.heat = 30.0
			_pack(_at(th, 5.0), way)
			await _settle(30)
			_game_cam(way, 0.2)
		"fur":
			_pack(_at(th, 1.6), way)
			await _settle(20)
			var p := sim.leader.pos
			var y := view.ground_at(p)
			var from := p + way.rotated(2.45) * 0.95
			_eye(Vector3(from.x, maxf(view.ground_at(from) + 0.12, y + 0.42), from.y), Vector3(p.x, y + 0.20, p.y), 34.0)
		"unseen":
			# the island as one first sees it: low pale clay standing in the sea, only the land by the leader has risen
			way = Vector2.from_angle(th).rotated(0.9)
			_pack(_at(th, 3.0), way)
			view.land.clear_reveal()
			view.land.reveal(sim.leader.pos, 5.0)
			await _settle(80)
			_game_cam(way, 0.3)
		_:
			if name.begins_with("curl"):
				_pack(_at(th, 5.0), way)
				await _settle(12)
				_game_cam(way, float(name.trim_prefix("curl")) / 100.0)
	if name == "rain":
		sim.rain = 1.0
		sim.wet = 1.0
		await _settle(20)
	await _picture(name)


func _barrier(k: int) -> void:
	await _world(k, false)
	var half: float = Island.BAND_HALF[isl.barrier]
	var x := isl.band_x(0.0) - half - 3.0
	var way := Vector2(1.0, 0.2).normalized()
	_pack(Vector2(x, 0.0), way)
	await _settle(20)
	_game_cam(way, 0.12, 0.45)
	await _picture("barrier_%d" % k)


## The egg of the far nest opens: win_<family>, five pictures.
func _won(k: int) -> void:
	await _world(k, false)
	var way := (isl.nest - isl.goal).normalized()
	_pack(isl.goal + way * 1.35, -way, [Vector2(-1.5, 0.5), Vector2(1.45, 0.7), Vector2(-0.8, -0.55), Vector2(0.9, -0.5), Vector2(-1.7, 1.6)])
	await _settle(20)
	_game_cam(-way)
	view.still = true
	sim.over = "won"
	view.take([[WildSim.Ev.WIN, isl.goal]])
	var said := 0
	for f in 290:
		if f in [0, 70, 130, 190, 280]:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path(OUT + "win_%d_%d.jpg" % [k, said]), 0.92)
			said += 1
		if f == 0: lead.behold(view.goal_at())
		_step()
		lead.step(1.0 / 60.0)
		await get_tree().process_frame
	print("win_%d done" % k)


func _gpu() -> float:
	var vps: Array[RID] = [get_viewport().get_viewport_rid()]
	var mirror: SubViewport = view._sea._mirror if view._sea else null
	if mirror:
		RenderingServer.viewport_set_measure_render_time(mirror.get_viewport_rid(), true)
		vps.append(mirror.get_viewport_rid())
	for f in 20: await _frame()
	var all := 0.0
	for f in 40:
		await _frame()
		for i in vps.size():
			if i == 0 or mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS: all += RenderingServer.viewport_get_measured_render_time_gpu(vps[i])
	return all / 40.0


func _frame() -> void:
	_step()
	st.look.curl(planet.k)
	await get_tree().process_frame


func _picture(name: String) -> void:
	for f in 10: await _frame()
	var ms := await _gpu()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path(OUT + name + ".jpg"), 0.92)
	print("%s: gpu %.2f ms" % [name, ms])
