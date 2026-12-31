extends Node
## Every place of the leader version in the painted look, on the real WildGame: pictures, milliseconds of the GPU, the colour
## of the paper, and every second frame of the ways between places. Writes .local/shots/look/*.jpg, never the player's files.
##   python tools/gpu_run.py --timeout 280 -- res://tests/look_places.tscn [-- title table globe hud quality ending ways]

const OUT := "res://.local/shots/look/"
const PARTS := ["title", "globe", "table", "hud", "quality", "ending", "ways"]

var g: WildGame
var _rec := false
var _kept: Array[Image] = []
var _small: Image
var _frame := 0
var _dark_frames := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_position(Vector2i.ZERO)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	g = load("res://scenes/wild.tscn").instantiate()
	g.autostart = false
	add_child(g)
	g.studio.look.auto = false
	g.studio.look.quality(Look.Q.FULL)
	RenderingServer.frame_post_draw.connect(_record)
	var want := OS.get_cmdline_user_args()
	for p: String in PARTS:
		if want.is_empty() or p in want:
			print("== ", p)
			await call("_" + p)
	get_tree().quit()


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _ms() -> float:
	var sum := 0.0
	for i in 40:
		await get_tree().process_frame
		sum += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	return sum / 40.0


func _shot(what: String, paper_at := Vector2i(-1, -1)) -> void:
	var ms := await _ms()
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(OUT + what + ".jpg", 0.9)
	var note := ""
	if paper_at.x >= 0:
		var c := img.get_pixelv(paper_at)
		note = "  paper %s (%d %d %d off)" % [c.to_html(false), c.r8 - 0xE7, c.g8 - 0xE3, c.b8 - 0xDB]
	print("%s %.2f ms%s" % [what, ms, note])


func _until(what: Callable, limit := 40.0) -> void:
	var t := Time.get_ticks_msec()
	while not what.call() and Time.get_ticks_msec() - t < limit * 1000.0: await get_tree().process_frame
	if not what.call(): print("TIMEOUT")


# ------------------------------------------------------------------ the ways between places

func _record() -> void:
	if not _rec: return
	_frame += 1
	if _frame % 2: return
	var img := get_viewport().get_texture().get_image()
	img.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	var tiny := img.duplicate() as Image
	tiny.resize(16, 9, Image.INTERPOLATE_BILINEAR)
	var light := 0.0
	var change := 0.0
	for y in 9:
		for x in 16:
			var c := tiny.get_pixel(x, y)
			light += c.get_luminance() / 144.0
			if _small:
				var w := _small.get_pixel(x, y)
				change += (absf(c.r - w.r) + absf(c.g - w.g) + absf(c.b - w.b)) / 432.0
	if light < 0.06: _dark_frames += 1
	if _small == null or change > 0.035:
		_small = tiny
		_kept.append(img)


func _start_rec() -> void:
	_kept = []
	_small = null
	_dark_frames = 0
	_rec = true


func _end_rec(what: String) -> void:
	_rec = false
	var n := mini(_kept.size(), 48)
	if n == 0: return
	var sheet := Image.create_empty(320 * 6, 180 * ((n + 5) / 6), false, _kept[0].get_format())
	for i in n:
		var img := _kept[roundi(float(i) * (_kept.size() - 1) / maxi(n - 1, 1))]
		sheet.blit_rect(img, Rect2i(0, 0, 320, 180), Vector2i(i % 6 * 320, i / 6 * 180))
	sheet.save_jpg(OUT + "way_" + what + ".jpg", 0.85)
	print("way %s: %d changes, %d black frames" % [what, _kept.size(), _dark_frames])


# ------------------------------------------------------------------ the places

func _title() -> void:
	g.to_title()
	await _wait(3.0)
	await _shot("title", Vector2i(560, 760))
	g.save.run = {"seed": "x"}
	g.title.has_save = true
	g.title.call("_ask")
	await _wait(0.5)
	await _shot("title_menu", Vector2i(560, 760))
	g.save.run = {}
	g.settings.open()
	await _wait(0.5)
	await _shot("settings", Vector2i(560, 760))
	g.settings.close()


func _globe() -> void:
	g.call("_leave")
	await _frames(2)
	g.plan = RunPlan.make("look", [])
	g.studio.look.place(Look.Place.GLOBE)
	g.globe.visible = true
	g.globe.process_mode = Node.PROCESS_MODE_INHERIT
	g.globe.setup(g.plan)
	var colours: Array[Color] = [Color("2ba39b"), Color("f2664b"), Color("8a6fd1")]
	for n in 4:
		g.globe.set_done(n, colours.slice(0, n))
		g.globe.turn_to(mini(n, 4), 0.0)
		g.call("_look_at_globe")
		await _frames(30)
		await _shot("globe%d" % n)
	g.globe.turn_to(0, 0.0)
	await _frames(10)
	await _shot("globe_land")
	# the three words beside it
	g.line.assign([g.plan.you])
	g.at = 2
	g.call("_change", g.get("_epoch"))
	await _wait(0.5)
	await _shot("odd_pick")
	g.get("_odd").picked.emit(-1)
	g.globe.visible = false
	g.globe.process_mode = Node.PROCESS_MODE_DISABLED


func _island(word := "look", i := 0) -> void:
	if g.sim and g.state == WildGame.S.PLAY: return
	g.plan = RunPlan.make(word, [])
	g.line.assign([g.plan.you])
	g.travel(i, 2.0)
	await _until(func() -> bool:
		var odd: Variant = g.get("_odd")
		if odd != null: odd.picked.emit(-1)                  # the third and last island ask for a word first
		return g.state == WildGame.S.PLAY)
	g.input.enabled = false
	await _wait(1.0)


## seconds on the island clock at which the sun stands at `sun` (0 rises, 1 sets, 1.5 midnight)
func _hour(sun: float) -> void:
	var day: float = WildSim.DUSK[g.sim.season()] + 18.0
	var d := sun * day if sun <= 1.0 else day + (sun - 1.0) * (190.0 - day)
	g.sim.time = fposmod(d + 170.0, 190.0) + 190.0
	await _wait(3.0)


func _open() -> void:
	g.sim.hearts = 12.0
	g.open_table()
	await _until(func() -> bool: return g.shaper.body != null, 10.0)
	await _until(func() -> bool: return not g.shaper.baking(), 30.0)
	await _wait(1.5)


func _close() -> void:
	g.shaper.cancelled.emit()
	await _until(func() -> bool: return g.state == WildGame.S.PLAY and not g.get("_closing"), 10.0)
	await _wait(0.6)


func _table() -> void:
	await _island()
	await _hour(0.5)
	var k := g.line[g.line.size() - 1]
	var was := k.looks.fur
	for what: String in ["smooth", "furry", "wings"]:
		k.looks.fur = 1.0 if what == "furry" else 0.0
		if what == "wings":
			k.set_step(Kin.WINGS, 1)
			k.design.sprout(Kin.WINGS, k.seed_text)
			k.grow()
		await _open()
		await _shot("table_" + what, Vector2i(560, 420))
		await _close()
	await _open()
	await _shot("table_day", Vector2i(560, 420))
	await _close()
	await _hour(1.5)
	await _open()
	await _shot("table_night", Vector2i(560, 420))
	await _close()
	k.looks.fur = was


func _hud() -> void:
	await _island()
	for pair: Array in [["hud_day", 0.5], ["hud_dusk", 0.96], ["hud_night", 1.5]]:
		await _hour(pair[1])
		g.hud.say("The wind lets go of the small ones last.", 60.0, WildHud.BIG)
		g.hud.hint("Tab  become the young one")
		await _wait(0.6)
		await _shot(pair[0])
	g.hud.hint("")
	# the red land: the second island of the word "red" has it
	g.call("_leave")
	await _island("red", 1)
	await _hour(0.5)
	var isl := g.sim.isl
	for n in range(0, isl.w_ash.size(), 3):
		if isl.w_ash[n] > 0.6 and isl.coast[n] > 2.0 and isl.h[n] > 0.3:
			await _to_place(Vector2(n % Island.NX - Island.HX, n / Island.NX - Island.HZ))
			return
	print("no red land found")


func _to_place(at: Vector2) -> void:
	for b in g.sim.beasts:
		if b.role == WildSim.Role.PACK: b.pos = at + Vector2(randf() - 0.5, randf() - 0.5)
	g.camera.setup(g.studio.rig.camera, g.view)
	await _wait(2.0)
	g.hud.say("Something grows back here.", 60.0, WildHud.BIG)
	g.hud.hint("E  lay a nest")
	await _wait(0.6)
	await _shot("hud_ash")
	g.hud.hint("")
	# somebody else for three seconds
	g.call("_show_rival", WildSim.Role.GRAZER, Kin.LEGS, false)
	await _wait(1.6)
	await _shot("glimpse")
	await _wait(2.0)


func _quality() -> void:
	await _island()
	await _hour(0.5)
	# at the coast, looking out
	var sea := g.sim.isl.sea
	if sea:
		var out := Vector2.from_angle(0.6)
		var r := 0.0
		while sea.beyond(out * r) < -1.6 and r < 30.0: r += 0.2
		for b in g.sim.beasts:
			if b.role == WildSim.Role.PACK: b.pos = out * r + Vector2(randf() - 0.5, randf() - 0.5)
		g.sim.leader.yaw = atan2(-out.x, -out.y)
		await _frames(5)
		g.camera.yaw = atan2(-out.x, -out.y)
	await _wait(2.0)
	for q: Array in [["full", 2], ["plain", 1], ["light", 0]]:
		g.studio.look.quality(q[1])
		await _wait(1.0)
		await _shot("coast_" + q[0])
	g.studio.look.quality(Look.Q.FULL)


func _ending() -> void:
	g.call("_leave")
	await _frames(2)
	g.plan = RunPlan.make("look", [])
	var list: Array[Kin] = [g.plan.you]
	for f: int in [Kin.LEGS, Kin.EARS]:
		var k := list[list.size() - 1].copy()
		k.generation += 1
		if k.null_gene != f:
			k.set_step(f, k.step(f) + 1)
			if k.design.of_family(f).is_empty(): k.design.sprout(f, k.seed_text)
		k.grow()
		list.append(k)
	g.line.assign(list)
	g.finish()
	await _wait(6.0)
	await _shot("ending", Vector2i(560, 760))


func _ways() -> void:
	g.call("_leave")
	g.save.run = {}
	g.to_title()
	await _wait(2.0)
	_start_rec()
	g.call("_start")
	await _until(func() -> bool: return g.state == WildGame.S.PLAY)
	g.input.enabled = false
	await _wait(1.5)
	_end_rec("start")
	_start_rec()
	await _open()
	_end_rec("open")
	_start_rec()
	await _close()
	_end_rec("close")
	_start_rec()
	g.sim.over = "won"
	await _until(func() -> bool: return g.state == WildGame.S.TRAVEL, 20.0)
	await _until(func() -> bool: return g.state == WildGame.S.PLAY)
	g.input.enabled = false
	await _wait(1.5)
	_end_rec("win")
	_start_rec()
	g.at = 4
	g.sim.over = "won"
	await _until(func() -> bool: return g.state == WildGame.S.ENDING, 20.0)
	await _wait(3.0)
	_end_rec("ending")
