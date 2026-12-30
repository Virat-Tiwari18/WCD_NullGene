extends Node
## The interface over a real island, through the real camera, in the states it has to read in.
##   python tools/gpu_run.py --timeout 120 -- res://tests/look_hud.tscn
## The world is drawn by the real WildView.

const OUT := "res://.local/shots/hud/"


var _st: Studio
var _sim: WildSim
var _view: WildView
var _cam: LeadCamera
var _hud: WildHud
var _input: WildInput


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	_st = Studio.new()
	add_child(_st)
	_st.rig.locked = true
	_st.rig.set_process(false)
	_st.apply_quality()
	var plan := RunPlan.make("hudlook")
	var isl := plan.island(0, Tuning.new())
	var kins: Array[Kin] = [plan.you]
	_sim = WildSim.make(isl, plan.islands[0], kins, plan.hunter, plan.grazer, 5, 2.0)
	_sim.time = 100.0
	_input = WildInput.new()
	add_child(_input)
	_cam = LeadCamera.new()
	add_child(_cam)
	_hud = WildHud.new()
	add_child(_hud)

	# keep the others of the island out of the picture until they are asked for
	var spare := 0
	for b in _sim.beasts:
		if b.role != WildSim.Role.PACK:
			spare += 1
			b.pos = Vector2(18.0, -12.0 + spare)

	_view = WildView.new()
	add_child(_view)
	_view.setup(_sim, _st)
	await _view.ready_to_play
	await _start()
	await _hungry()
	await _winded()
	await _hunter()
	await _sky()
	await _pad()
	await _night()
	get_tree().quit()


func _lead() -> WildSim.Beast:
	return _sim.leader


## The nearest place to `at` that is dry all round, so nobody stands in the lake or behind a rock.
func _dry(at: Vector2) -> Vector2:
	for ring in 40:
		for i in 16:
			var p := at + Vector2.from_angle(i * TAU / 16.0) * ring * 0.4
			var ok := _sim.dry(p)
			for d: Vector2 in [Vector2(1.5, 0), Vector2(-1.8, 0), Vector2(0, 1.2), Vector2(0, -1.2)]:
				if ok: ok = _sim.dry(p + d) and absf(_sim.ground(p + d) - _sim.ground(p)) < 0.35
			if ok: return p
	return at


## Put the leader somewhere looking along `yaw`, the pack behind and beside it.
func _place(at: Vector2, yaw: float) -> void:
	at = _dry(at)
	_lead().pos = at
	_lead().yaw = yaw
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-fwd.y, fwd.x)
	var k := 0
	for b in _sim.pack():
		if b == _lead(): continue
		b.pos = at - fwd * (0.1 + 0.34 * (k / 2)) + side * (0.55 + 0.12 * k) * (1.0 if k % 2 == 0 else -1.0)
		b.yaw = yaw
		k += 1


## Let the world catch up, snap the camera behind the leader, give the interface its events and save the picture.
func _shot(name: String, events: Array = [], seconds := 0.7) -> void:
	_cam.setup(_st.rig.camera, _view, _sim, _input)
	for i in 60:
		_view.step(0.05)
		_cam.step(0.05)
		if i % 4 == 0: await get_tree().process_frame     # bakes finish on other threads
	_cam.setup(_st.rig.camera, _view, _sim, _input)
	_hud.setup(_sim, _st.rig.camera, _view, _input)
	_hud.take(events)
	for i in int(seconds / 0.05): _hud.step(0.05)
	for i in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("saved ", name)


func _start() -> void:
	_place(_sim.isl.nest + Vector2(0.6, 0.0), -PI * 0.5)
	await _shot("1_start")
	_hud._taught = {"walk": true, "eat": true, "call": true}


func _hungry() -> void:
	_place(_sim.isl.sites[0], -PI * 0.5)
	var pack := _sim.pack()
	var fill := [0.16, 0.06, 0.4, 0.55, 0.28]
	for i in pack.size(): pack[i].food = fill[i % fill.size()]
	pack[4].grown = false
	pack[4].age = 0.45
	pack[2].hurt = 1.0
	_sim.hearts = 3.55
	await _shot("2_hungry", [[WildSim.Ev.HEART, pack[1].id], [WildSim.Ev.ATE, _lead().id, _lead().pos, 0]], 0.55)


func _winded() -> void:
	_place(_sim.isl.nest + Vector2(4.0, 1.0), -PI * 0.6)
	for b in _sim.pack(): b.food = 0.8
	var k := _lead().kin.copy()
	k.set_step(Kin.TAIL, 3)
	k.branch |= 1 << Kin.TAIL
	k.set_step(Kin.MOUTH, 1)
	k.set_step(Kin.EARS, 3)
	k.branch |= 1 << Kin.EARS
	k.generation = 4
	k.grow()
	_lead().kin = k
	_lead().breath = 0.22
	_lead().winded = true
	_sim.power = 1
	await _shot("3_winded", [[WildSim.Ev.GASP, _lead().id]])


func _hunter() -> void:
	_place(_sim.isl.nest + Vector2(7.0, -1.0), -PI * 0.5)
	_lead().breath = 1.0
	_lead().winded = false
	var h: WildSim.Beast = null
	for b in _sim.beasts:
		if b.role == WildSim.Role.HUNTER: h = b
	h.pos = _lead().pos + Vector2(0.5, -2.6)          # to the left of somebody facing east
	h.yaw = PI
	h.mind = WildSim.Mind.STALK
	h.prey = _lead().id
	await _shot("4_hunter_left", [[WildSim.Ev.WARN, "hunter", 2.0, h.id]])
	h.pos = Vector2(18.0, -10.0)
	h.mind = WildSim.Mind.ROAM


func _sky() -> void:
	_place(_sim.isl.nest + Vector2(5.0, 3.0), -PI * 0.5)
	_sim.bird.state = 1
	_sim.bird.p = _lead().pos + Vector2(2.0, 2.5)
	_sim.beat = {"kind": "gust", "t": -0.5, "warn": 2.0}
	_sim.isl.wind_dir = Vector2(0, -1)                # from the right of somebody facing east
	await _shot("5_sky", [[WildSim.Ev.WARN, "bird", 2.0, -1], [WildSim.Ev.WARN, "gust", 2.0, -1]])
	_sim.bird.state = 0
	_sim.beat = {"kind": "", "t": 0.0, "warn": 0.0}


func _pad() -> void:
	_input.device = "pad"
	_place(_sim.isl.nest + Vector2(0.7, 0.3), -PI * 0.3)
	_sim.hearts = 4.4
	_sim.missing = Kin.EYES
	await _shot("6_pad", [[WildSim.Ev.MISSING, _sim.isl.barrier]])
	_input.device = "keys"


func _night() -> void:
	_place(_sim.isl.nest + Vector2(6.0, 2.0), -PI * 0.5)
	_sim.hearts = 1.7
	_sim.dark = 1.0
	for b in _sim.pack(): b.food = 0.45
	await _shot("7_night", [[WildSim.Ev.NIGHT, true]])
