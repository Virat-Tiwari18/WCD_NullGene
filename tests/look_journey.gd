extends Node
## The first journey as a player gets it, on the real WildGame: title, planet, flight, an island played by the bot, the win, the way to the next.
## Writes sheets of small pictures and some big ones to .local/shots/journey/, never the player's files.
##   python tools/gpu_run.py --timeout 500 -- res://tests/look_journey.tscn [-- islands=1 from=0 ending live cross]

const OUT := "res://.local/shots/journey/"
var g: WildGame
var bot: Variant
var _of: WildSim
var _line_was := 1
var _kept: Array[Image] = []
var _every := 0.0
var _next := 0.0
var _t0 := 0
var cross := false                      # the bot runs straight at the barrier, without the part: for pictures of what is missing
var live := false                       # a big picture every second and a half, for the documents
var _live_next := 0
var _live_n := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_position(Vector2i.ZERO)
	var a := OS.get_cmdline_user_args()
	live = a.has("live")
	cross = a.has("cross")
	DirAccess.make_dir_recursive_absolute(OUT + "live")
	var islands := 1
	var from := 0
	for q in a:
		if q.begins_with("islands="): islands = int(q.get_slice("=", 1))
		if q.begins_with("from="): from = int(q.get_slice("=", 1))
	g = load("res://scenes/wild.tscn").instantiate()
	g.autostart = false
	g.set("_word", RunPlan.FIRST)
	add_child(g)
	RenderingServer.frame_post_draw.connect(_record)
	if a.has("ending"):
		await _ending()
		get_tree().quit()
		return
	if from == 0:
		g.save.practised = true
		g.to_title()
		await _wait(2.0)
		await _big("0_title")
		_film(0.6)
		g.title.start()
		# the first animal: a player makes it at the table
		await _until(func() -> bool: return g.shaper != null and g.shaper.is_inside_tree(), 30.0)
		await _wait(3.0)
		for f in [Kin.EYES, Kin.MOUTH, Kin.LEGS]:
			g.shaper.add_part(f)
			await _wait(0.7)
		g.shaper.add_part(Kin.LEGS, 0.1, Vector3(0.8, -0.6, 0.0))
		await _wait(1.5)
		await _big("0_table")
		g.shaper.finish(0)
		g.shaper.finish(0)
	else:
		_film(0.6)
		g.begin(RunPlan.FIRST, from)
	for i in range(from, from + islands):
		await _until(func() -> bool:
			if g.get("_odd") != null: g.get("_odd").picked.emit(Odd.QUICK)
			return g.state == WildGame.S.PLAY, 60.0)
		await _until(func() -> bool: return g.camera != null and not g.camera.arriving(), 20.0)
		await _wait(2.5)
		_sheet("%d_way_in" % (i + 1))
		await _big("%d_there" % (i + 1))
		g.brain = _think
		Engine.time_scale = 3.0
		_film(9.0)
		await _until(func() -> bool: return g.state != WildGame.S.PLAY and g.state != WildGame.S.DEAD or g.sim.time > (45.0 if cross else 600.0), 330.0)
		print("island %d: %s after %.0f s, pack %d, lost %d, %d generations" % [i + 1, g.sim.over, g.sim.time, g.sim.pack().size(), g.lost, g.line.size()])
		_sheet("%d_played" % (i + 1))
		Engine.time_scale = 1.0
		g.brain = Callable()
		if g.state != WildGame.S.WON: break
		_film(0.6)
		await _wait(3.4)
		await _big("%d_won" % (i + 1))
	if g.state == WildGame.S.WON:
		await _until(func() -> bool: return g.state != WildGame.S.WON, 20.0)
		await _wait(5.5)
		_sheet("on")
	get_tree().quit()


func _think(s: WildSim) -> WildSim.Wish:
	if s != _of:
		_of = s
		_line_was = g.line.size()
		bot = load("res://tests/wild_bot.gd").get_script_constant_map()["Bot"].new(s, g.plan.islands[g.at].clay)
	var b := g.heir()
	if b: s.lead_young(b)
	if cross: bot.cross_only = true
	bot.broods = g.line.size() - _line_was                 # the game takes the events away before the bot could read them
	return bot.wish()


func _ending() -> void:
	g.plan = RunPlan.make(RunPlan.FIRST)
	var list: Array[Kin] = [g.plan.you]
	for f: int in [Kin.MOUTH, Kin.MOUTH, Kin.LEGS, Kin.FINS, Kin.FINS, Kin.SPIKES, Kin.TAIL, Kin.TAIL, Kin.WINGS, Kin.WINGS]:
		var k := list[list.size() - 1].copy()
		k.generation += 1
		if k.design.of_family(f).is_empty(): k.design.sprout(f, k.seed_text)
		k.set_step(f, k.step(f) + 1)
		k.design.grow_up(0.35)
		k.grow()
		list.append(k)
	g.line.assign(list)
	g.lost = 17
	g.finish()
	_film(2.0)
	await _until(func() -> bool: return int(g.ending.get("_stage")) == 2, 90.0)
	await _wait(7.5)
	await _big("ending_nest")
	await _wait(8.0)
	await _big("ending_card")
	_sheet("ending")


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _until(what: Callable, limit := 40.0) -> void:
	var t := Time.get_ticks_msec()
	while not what.call() and Time.get_ticks_msec() - t < limit * 1000.0: await get_tree().process_frame
	if not what.call(): print("TIMEOUT")


func _big(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OUT + what + ".jpg", 0.92)


func _film(every: float) -> void:
	_kept = []
	_every = every
	_next = 0.0
	_t0 = Time.get_ticks_msec()


func _record() -> void:
	if live and Time.get_ticks_msec() > _live_next:
		_live_next = Time.get_ticks_msec() + (350 if cross else 1500)
		var big := get_viewport().get_texture().get_image()
		big.convert(Image.FORMAT_RGB8)
		big.save_jpg(OUT + "live/%04d.jpg" % _live_n, 0.9)
		_live_n += 1
	if _every <= 0.0: return
	var t := (Time.get_ticks_msec() - _t0) / 1000.0
	if t < _next: return
	_next = t + _every
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(480, 270, Image.INTERPOLATE_BILINEAR)
	_kept.append(img)


func _sheet(what: String) -> void:
	_every = 0.0
	var n := mini(_kept.size(), 40)
	if n == 0: return
	var out := Image.create_empty(480 * 5, 270 * ((n + 4) / 5), false, Image.FORMAT_RGB8)
	for i in n: out.blit_rect(_kept[roundi(float(i) * (_kept.size() - 1) / maxi(n - 1, 1))], Rect2i(0, 0, 480, 270), Vector2i(i % 5 * 480, i / 5 * 270))
	out.save_jpg(OUT + what + ".jpg", 0.88)
