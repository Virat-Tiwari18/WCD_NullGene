extends Node
## The world of the leader version as the player sees it: three islands played by the bot, pictures from behind the leader, frame times.
##   python tools/gpu_run.py --timeout 300 -- res://tests/look_wild.tscn
##   python tools/gpu_run.py --timeout 300 -- res://tests/look_wild.tscn -- barriers [first] [last]
##   python tools/gpu_run.py --timeout 300 -- res://tests/look_wild.tscn -- crowd        (22 animals in view: the cost of step())
const OUT := "res://.local/shots/view/"
const Play := preload("res://tests/wild_bot.gd")

var st: Studio
var sim: WildSim
var view: WildView
var bot: Play.Bot
var cam: Camera3D
var _times: Array[float] = []
var _bodies: Array[float] = []
var _gpu: Array[float] = []
var _steps: Array[float] = []
var _last := 0
var _measure := false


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
	cam.fov = 50.0
	cam.near = 0.03
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] == "barriers":
		await _barriers(int(args[1]) if args.size() > 1 else 0, int(args[2]) if args.size() > 2 else 9)
	elif args.size() > 0 and args[0] == "crowd":
		await _crowd()
	else:
		await _islands(int(args[0]) if args.size() > 0 else 0, int(args[1]) if args.size() > 1 else 2)
	get_tree().quit()


func _open(isl: Island, plan: Dictionary, kins: Array[Kin], hunter: Kin, grazer: Kin, count: int) -> void:
	sim = WildSim.make(isl, plan, kins, hunter, grazer, count, 3.0)
	view = WildView.new()
	add_child(view)
	view.setup(sim, st)
	bot = Play.Bot.new(sim, int(plan.get("clay", 9)))
	var t0 := Time.get_ticks_msec()
	if not view.bank.ready(sim.leader.kin): await view.ready_to_play
	print("ready after %d ms" % (Time.get_ticks_msec() - t0))


func _close() -> void:
	view.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


## Run the game for so many seconds, one tick a frame. The bot plays unless `wish` is given.
func _run(seconds: float, idle := false, fix := Callable(), turn := INF) -> void:
	for f in int(seconds / WildSim.DT):
		var w := WildSim.Wish.new() if idle else bot.wish()
		sim.tick(w)
		var events := sim.events.duplicate()
		bot.read()
		view.take(events)
		if fix.is_valid(): fix.call()
		var s0 := Time.get_ticks_usec()
		view.step(WildSim.DT)
		if _measure: _steps.append((Time.get_ticks_usec() - s0) / 1000.0)
		_look(turn)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if _measure and _last > 0:
			_times.append((now - _last) / 1000.0)
			_bodies.append(view.body_usec / 1000.0)
			_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
		_last = now
		if sim.over != "": return


var _yaw := 0.0
## The camera of the game, near enough: behind the leader, 1.9 m back and 1.0 up.
func _look(turn := INF, back := 1.9, up := 1.0) -> void:
	if sim.leader == null: return
	var l := sim.leader
	_yaw = turn if is_finite(turn) else lerp_angle(_yaw, l.yaw, 0.03)
	var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var p := Vector3(l.pos.x, view.ground_at(l.pos), l.pos.y)
	var from := p - fwd * back + Vector3(0, up, 0)
	from.y = maxf(from.y, view.ground_at(Vector2(from.x, from.z)) + 0.25)
	cam.global_position = from
	cam.look_at(p + fwd * 0.8 + Vector3(0, 0.28, 0))


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	_last = 0


func _put(at: Vector2, yaw: float) -> void:
	var l := sim.leader
	l.pos = at
	l.yaw = yaw
	l.vel = Vector2.ZERO
	l.up = false
	l.air = 0.0
	sim.trail.clear()
	sim.trail_jump.clear()
	sim._mark_trail(true)
	var n := 0
	for b in sim.beasts:
		if b == l or b.role != 0 or not b.alive(): continue
		n += 1
		b.trail = 0
		b.vel = Vector2.ZERO
		b.pos = at + Vector2.from_angle(PI - yaw * 0.0 + 0.8 * n - 2.0) * (0.55 + 0.12 * n)
		b.yaw = yaw
		b.do = WildSim.Do.GO


func _bush(kind: int) -> int:
	var best := -1
	var bd := 1e9
	for i in sim.isl.food.size():
		if sim.isl.food_kind[i] != kind or sim.isl.side_of(sim.isl.food[i]) != -1: continue
		var d := sim.isl.food[i].distance_to(sim.isl.nest)
		if d < bd:
			bd = d
			best = i
	return best


func _near_food(i: int, back := 0.7) -> void:
	var f := sim.isl.food[i]
	_put(f - Vector2(back, 0.0), -PI * 0.5)
	sim.food_left[i] = 4


func _calm() -> void:
	sim.beat.kind = ""
	sim.gust = 0.0
	sim.bird.state = 0
	sim._next_beat = sim.time + 999.0


func _rival(role: int) -> WildSim.Beast:
	for b in sim.beasts:
		if b.role == role and b.alive(): return b
	return null


func _islands(first: int, last: int) -> void:
	var t := Tuning.new()
	for i in range(first, last + 1):
		var plan := RunPlan.make("look%d" % i)
		var kins: Array[Kin] = [plan.you]
		# a body that has grown a bit, so there is something to look at
		if i > 0:
			for g: int in [Kin.LEGS, Kin.EYES, Kin.EARS, Kin.TAIL, Kin.ARMS, Kin.NOSE, Kin.SHELL]:
				if g != plan.you.null_gene and plan.you.step(g) < i: plan.you.set_step(g, i)
			for g in Kin.COUNT:
				if plan.you.step(g) > 0 and plan.you.design.of_family(g).is_empty(): plan.you.design.sprout(g, plan.you.seed_text)
			plan.you.design.grow_up(0.5 * i)
			plan.you.grow()
		var idx: int = [0, 1, 3][i]
		await _open(plan.island(idx, t), plan.islands[idx], kins, plan.hunter, plan.grazer, 5)
		var name := "i%d_" % i
		_yaw = sim.leader.yaw
		_measure = true
		await _run(6.0)
		await _shot(name + "0_start")
		await _run(34.0)
		print("island %d (%s) after 40 s: pack %d, beasts %d, %s" % [i, Kin.BARRIERS[sim.isl.barrier], sim.pack().size(), sim.beasts.size(), bot.why])
		_report("island %d, played" % i)
		_measure = false
		await _shot(name + "1_played")
		if sim.over == "won":
			# the egg of the far nest opens over three seconds
			for f in 210:
				view.step(WildSim.DT)
				await get_tree().process_frame
			await _shot(name + "1_hatch")
		sim.over = ""                                  # the pictures below need the clock running
		_calm()
		# eating
		var bush := _bush(0)
		_near_food(bush)
		sim.time = 20.0
		sim.leader.food = 0.2
		var side := -PI * 0.5 + 0.0
		var eat := func() -> void:
			if sim.leader.do != WildSim.Do.EAT and sim.food_left[bush] > 0: sim._start_eat(sim.leader)
		await _run(1.6, true, eat, side)
		await _shot(name + "2_eating")
		# a hunter close
		_put(sim.leader.pos + Vector2(-1.0, 0.5), -PI * 0.5)
		var h := _rival(WildSim.Role.HUNTER)
		if h == null: h = sim._new_hunter()
		h.pos = sim.leader.pos + Vector2(2.2, 0.55)
		h.yaw = PI * 0.5
		h.mind = WildSim.Mind.RUSH
		h.prey = sim.leader.id
		h.mind_t = 6.0
		h.food = 0.3
		sim.leader.hp = 3.0
		await _run(0.55, true, Callable(), -PI * 0.5)
		await _shot(name + "3_hunter")
		# dead one and its splat, and meat
		var g := _rival(WildSim.Role.GRAZER)
		if g:
			g.pos = sim.leader.pos + Vector2(1.0, -0.4)
			sim._harm(g, 9.0, sim.leader, "bite")
		for b in sim.beasts:
			if b.role == WildSim.Role.HUNTER and b.alive(): b.pos = Vector2(15, 10)
		await _run(1.4, true, Callable(), -PI * 0.5)
		await _shot(name + "4_death")
		# a nest and eggs
		var site := sim.isl.sites[0]
		_put(site + Vector2(-1.1, 0.0), -PI * 0.5)
		sim.hearts = 20.0
		sim.leader.pos = site + Vector2(-1.0, 0.0)
		var made := sim.near_site() >= 0
		if made:
			var w := WildSim.Wish.new()
			w.grab = true
			sim.tick(w)
		var next: Kin = plan.you.copy()
		next.generation += 1
		next.set_step(sim.isl.barrier, 1)
		next.design.sprout(sim.isl.barrier, next.seed_text)
		next.grow()
		if sim.nests.size() > 1: sim.breed(next, 3)
		await _run(2.6, true, Callable(), -PI * 0.5)
		await _shot(name + "5_eggs")
		await _run(3.4, true, Callable(), -PI * 0.5)
		await _shot(name + "6_young")
		# night, with a hunter and its eyes
		sim.time = 150.0
		_near_food(_bush(1) if _bush(1) >= 0 else bush, 1.0)
		var h2 := _rival(WildSim.Role.HUNTER)
		if h2:
			h2.pos = sim.leader.pos + Vector2(2.0, 0.7)
			h2.yaw = PI * 0.5
			h2.mind = WildSim.Mind.REST
			h2.mind_t = 99.0
		await _run(3.0, true, Callable(), -PI * 0.5)
		await _shot(name + "7_night")
		# a gust, at dusk
		sim.time = 112.0
		var ahead := sim.isl.nest + Vector2(5.0, 1.0)
		_put(ahead, -PI * 0.5)
		sim.beat = {"kind": "gust", "t": 0.5, "warn": 2.0}
		sim.events.append([WildSim.Ev.GUST])
		await _run(1.2, true, Callable(), -PI * 0.5)
		await _shot(name + "8_gust")
		_calm()
		# warmth
		sim.time = 30.0
		var h3 := _rival(WildSim.Role.HUNTER)
		if h3:
			h3.pos = sim.leader.pos + Vector2(4.0, -1.2)
			h3.mind = WildSim.Mind.REST
			h3.mind_t = 99.0
		sim.heat = 7.0
		await _run(1.0, true, Callable(), -PI * 0.5)
		await _shot(name + "9_heat")
		sim.heat = 0.0
		# echo and the dashed part
		sim.missing = sim.isl.barrier
		sim.echo = 6.0
		sim.events.append([WildSim.Ev.ECHO, sim.leader.id])
		await _run(0.7, true, Callable(), -PI * 0.5)
		await _shot(name + "10_echo_dashed")
		sim.echo = 0.0
		# the dashed part from close behind
		_look(-PI * 0.5, 1.2, 0.7)
		view.step(0.001)
		await get_tree().process_frame
		await _shot(name + "11_dashed_near")
		# the bird
		sim.missing = -1
		sim.time = 40.0
		sim.beat = {"kind": "bird", "t": -1.0, "warn": 3.0}
		sim.bird.state = 1
		sim.bird.p = sim.leader.pos + Vector2(2.6, 0.5)
		sim.bird.t = 0.0
		sim.bird.id = -1
		await _run(1.1, true, Callable(), -PI * 0.5)
		await _shot(name + "12_bird_shadow")
		sim.beat.t = 0.0
		sim.bird.p = sim.leader.pos + Vector2(1.6, 0.2)
		sim.bird.state = 2
		sim.bird.t = 0.0
		var k := func() -> void:
			if int(sim.bird.state) == 2: sim.bird.p = sim.leader.pos + Vector2(1.6, 0.2)
		await _run(0.5, true, k, -PI * 0.5)
		await _shot(name + "13_bird_dive")
		await _run(0.9, true, Callable(), -PI * 0.5)
		await _shot(name + "14_bird_after")
		await _close()


## Twenty-two animals close in front of the camera, all walking: the most the view has to animate.
func _crowd() -> void:
	var plan := RunPlan.make("look0")
	var kins: Array[Kin] = [plan.you]
	await _open(plan.island(0, Tuning.new()), plan.islands[0], kins, plan.hunter, plan.grazer, 12)
	view.land.reveal_all(0.0)
	while sim.beasts.size() < 22: sim._new_grazer()
	sim._next_beat = sim.time + 999.0
	var n := 0
	for b in sim.beasts:
		if b == sim.leader: continue
		var fwd := Vector2(-sin(sim.leader.yaw), -cos(sim.leader.yaw))
		b.pos = sim.leader.pos + fwd * (0.4 + 0.22 * n) + fwd.orthogonal() * sin(n * 2.4) * (0.3 + 0.06 * n)
		n += 1
	await _run(1.0, true)
	_measure = true
	await _run(12.0)
	_measure = false
	print("crowd: %d animals" % sim.beasts.size())
	_report("crowd")
	await _shot("crowd")
	await _close()


func _barriers(first: int, last: int) -> void:
	var t := Tuning.new()
	for bar in range(first, last + 1):
		var plan := RunPlan.make("barrier%d" % bar)
		var kins: Array[Kin] = [plan.you]
		var isl := Island.make_wild("barrier%d" % bar, 0.85 if bar == 8 else 0.4, 0.6 if bar == 6 else 0.2, 0.5, bar, t)
		await _open(isl, {"seed": "barrier%d" % bar, "clay": 9, "hunters": 1, "grazers": 4}, kins, plan.hunter, plan.grazer, 4)
		view.land.reveal_all(0.0)
		var z := clampf(isl.goal.y * 0.3, -5.0, 5.0)
		var front := Vector2(isl.band_x(z) - Island.BAND_HALF[bar] - 1.3, z)
		if bar == 5: front.x = isl.stalker.x - 9.0
		_put(front, -PI * 0.5)
		_calm()
		sim.time = 20.0
		await _run(1.2, true, Callable(), -PI * 0.5)
		_times.clear()
		_bodies.clear()
		_gpu.clear()
		_measure = true
		await _run(1.0, true, Callable(), -PI * 0.5)
		_measure = false
		_report("barrier %d %s" % [bar, Kin.BARRIERS[bar]])
		await _shot("b%d_near" % bar)
		# from twelve metres
		var p := Vector2(isl.band_x(z), z)
		var at := Vector3(p.x, view.ground_at(p), p.y)
		cam.global_position = at + Vector3(-11.0, 4.6, 2.5)
		cam.look_at(at + Vector3(0.0, 0.3, 0.0))
		view.step(0.016)
		await get_tree().process_frame
		await _shot("b%d_far" % bar)
		if bar == Kin.EYES or bar == Kin.FEELERS:
			sim.echo = 6.0
			sim.events.append([WildSim.Ev.ECHO, sim.leader.id])
			if bar == Kin.FEELERS:
				var near := 0
				for i in isl.pits.size():
					if isl.pits[i].distance_to(front + Vector2(2.0, 0.0)) < isl.pits[near].distance_to(front + Vector2(2.0, 0.0)): near = i
				_put(isl.pits[near] + Vector2(-1.2, 0.3), -PI * 0.5)
				await _run(0.6, true, Callable(), -PI * 0.5)
				sim.events.append([WildSim.Ev.SNAP, near, isl.pits[near]])
				await _run(0.3, true, Callable(), -PI * 0.5)
			else:
				_put(front + Vector2(1.6, 0.0), -PI * 0.5)
				await _run(1.0, true, Callable(), -PI * 0.5)
			await _shot("b%d_seen" % bar)
		if bar == Kin.MOUTH:
			for i in sim.wall_at.size():
				var d := sim.wall_at[i].y - z
				if absf(d) < 1.6: sim.wall_hp[i] = [0.0, 0.3, 0.6, 1.0][clampi(int(absf(d) / 0.4), 0, 3)]
			await _run(0.3, true, Callable(), -PI * 0.5)
			await _shot("b%d_chewed" % bar)
		await _close()


func _report(what: String) -> void:
	if _times.is_empty(): return
	var a := _times.duplicate()
	a.sort()
	var sum := 0.0
	for x in a: sum += x
	var bs := 0.0
	var bw := 0.0
	for x in _bodies:
		bs += x
		bw = maxf(bw, x)
	var gs := 0.0
	for x in _gpu: gs += x
	print("%s: frame avg %.2f ms, 99%% %.2f, worst %.2f; animals avg %.2f ms, worst %.2f; gpu avg %.2f ms (%d frames)" % [what, sum / a.size(), a[int(a.size() * 0.99) - 1], a[a.size() - 1], bs / _bodies.size(), bw, gs / _gpu.size(), a.size()])
	var steps := _steps.duplicate()
	steps.sort()
	if not steps.is_empty():
		print("  step(): median %.2f ms, 99%% %.2f, worst %.2f" % [steps[steps.size() / 2], steps[int(steps.size() * 0.99) - 1], steps[steps.size() - 1]])
	_steps.clear()
	_times.clear()
	_bodies.clear()
	_gpu.clear()
