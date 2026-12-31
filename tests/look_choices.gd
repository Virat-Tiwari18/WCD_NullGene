extends Node
## Everything there is to choose, on the real game: the three nest places, both dashed parts on the body, the thought bubble, the table with two
## answers and two nests of eggs, and the three living mutations. Pictures in .local/shots/choices/, never the player's files.
##   python tools/gpu_run.py --timeout 400 -- res://tests/look_choices.tscn [-- sites body table odd across last planet] [fresh]

const OUT := "res://.local/shots/choices6/"
var g: WildGame
var _n := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_position(Vector2i.ZERO)
	g = load("res://scenes/wild.tscn").instantiate()
	g.autostart = false
	add_child(g)
	var want := OS.get_cmdline_user_args()
	g.settings.fresh = want.has("fresh")
	g.settings.asked = true
	g._settings()
	for p: String in ["sites", "body", "table", "odd", "across", "last", "planet"]:
		if want.is_empty() or p in want or (want.size() == 1 and want[0] == "fresh"):
			print("== ", p)
			await call("_" + p)
	get_tree().quit()


func _wait(t: float) -> void: await get_tree().create_timer(t).timeout


func _until(what: Callable, limit := 40.0) -> void:
	var t := Time.get_ticks_msec()
	while not what.call() and Time.get_ticks_msec() - t < limit * 1000.0: await get_tree().process_frame
	if not what.call(): print("TIMEOUT")


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OUT + ("new_" if g.settings.fresh else "") + what + ".jpg", 0.9)
	print("saved ", what)


func _island(word: String, i := 0) -> void:
	g.call("_leave")
	g.plan = RunPlan.make(word, [])
	g.line.assign([g.plan.you])
	g.travel(i, 2.0)
	await _until(func() -> bool:
		var odd: Variant = g.get("_odd")
		if odd != null: odd.picked.emit(-1)
		return g.state == WildGame.S.PLAY)
	g.input.enabled = false
	await _until(func() -> bool: return not g._glimpse)
	await _wait(0.5)


func _go(at: Vector2, look: Vector2) -> void:
	for b in g.sim.beasts:
		if b.role == WildSim.Role.PACK:
			b.pos = at + Vector2(randf() - 0.5, randf() - 0.5) * 0.5
			b.hp = b.full
			b.food = 1.0
	g.sim.leader.pos = at
	var d := look - at
	g.sim.leader.yaw = atan2(-d.x, -d.y)
	g.camera.setup(g.studio.rig.camera, g.view)
	g.camera.yaw = g.sim.leader.yaw
	await _wait(2.2)


func _sites() -> void:
	await _island("look")
	for i in g.sim.isl.sites.size():
		var p := g.sim.isl.sites[i]
		var kind: int = g.sim.site_kind[i]
		var from := p + (g.sim.isl.nest - p).normalized() * 3.4
		await _go(from, p)
		await _shot("site_%s" % ["berries", "shelter", "warm"][kind])
		g.sim.hearts = 12.0
		await _go(p + (from - p).normalized() * 0.8, p)
		await _shot("site_%s_near" % ["berries", "shelter", "warm"][kind])


func _body() -> void:
	for word: String in ["look", "red", "moss"]:
		await _island(word)
		var isl := g.sim.isl
		var x := isl.band_x(0.0) - 3.0
		g.sim.missing = isl.barrier
		await _go(Vector2(x, 0.0), Vector2(x + 3.0, 0.0))
		g.view._ghost_t = 6.0
		g.hud.think(g.sim.leader.kin.answers(isl.barrier))
		await _wait(0.5)
		print(Kin.FAMILIES[isl.barrier], " ", g.sim.leader.kin.answers(isl.barrier).map(func(f: int) -> String: return Kin.FAMILIES[f]))
		await _shot("body_%s" % Kin.FAMILIES[isl.barrier].to_lower())
		await _wait(8.0)
		await _shot("body_%s_later" % Kin.FAMILIES[isl.barrier].to_lower())
		await _go(isl.goal - Vector2(2.6, 0.0), isl.goal)
		await _shot("goal_%s" % Kin.FAMILIES[isl.barrier].to_lower())


func _table() -> void:
	await _island("look")
	g.sim.missing = g.sim.isl.barrier
	g.sim.hearts = 12.0
	g.open_table()
	await _until(func() -> bool: return g.shaper.body != null, 10.0)
	await _until(func() -> bool: return not g.shaper.baking(), 30.0)
	await _wait(1.5)
	await _shot("table_open")
	var m := g.shaper._marks
	var w: Array = g.shaper.wanted()
	for q: Array in [["first", m.slot_rect(w[0]).get_center(), false], ["second", m.slot_rect(w[w.size() - 1]).get_center(), true], ["strong", m.eggs_rect(0).get_center(), false], ["many", m.eggs_rect(1).get_center(), false]]:
		var e := InputEventMouseMotion.new()
		e.position = q[1]
		Input.parse_input_event(e)
		await _wait(0.4)
		if q[2]:
			for on in [true, false]:
				var c := InputEventMouseButton.new()
				c.button_index = MOUSE_BUTTON_LEFT
				c.position = q[1]
				c.pressed = on
				Input.parse_input_event(c)
			await _wait(4.5)
		await _wait(0.5)
		await _shot("table_" + str(q[0]))
	g.shaper.cancelled.emit()
	await _until(func() -> bool: return g.state == WildGame.S.PLAY and not g.get("_closing"), 10.0)


func _odd() -> void:
	g.call("_leave")
	await _wait(0.2)
	g.plan = RunPlan.make("look", [])
	g.studio.look.place(Look.Place.GLOBE)
	g._fade.modulate.a = 0.0
	g.globe.visible = true
	g.globe.process_mode = Node.PROCESS_MODE_INHERIT
	g.globe.setup(g.plan)
	var colours: Array[Color] = [Color("2ba39b"), Color("f2664b")]
	g.globe.set_done(2, colours)
	g.globe.turn_to(2, 0.0)
	g.line.assign([g.plan.you])
	g.at = 2
	var groups: Array = [[Odd.BURST, Odd.STICKY, Odd.QUICK], [Odd.HOLLOW, Odd.LOUD, Odd.DULL], [Odd.FAT, Odd.HOLLOW, Odd.QUICK]]
	for k in groups.size():
		g.call("_look_at_globe")
		var c := g.studio.rig.camera
		c.look_at(g.globe.global_position - c.global_basis.y * 1.05)
		var o := Changed.new()
		add_child(o)
		o.setup(c, g.plan.you, groups[k])
		await _until(func() -> bool: return o._acts[0].body != null)
		for i in 4:
			await _wait(0.75)
			await _shot("odd_%d_%d" % [k, i])
		o._to(k)
		await _wait(0.4)
		await _shot("odd_%d_on" % k)
		o.choose(k)
		await _wait(0.6)
		await _shot("odd_%d_pick" % k)
		o.queue_free()
		await _wait(0.2)


## The second answers at work: a shell in the thorns, jaws on a stone, long legs in the lake, ears in the mist.
func _across() -> void:
	for bar: int in [Kin.MOUTH, Kin.ARMS]:
		var word := ""
		for n in 60:
			word = "a%d" % n
			var p := RunPlan.make(word, [])
			if p.order[0] == bar and p.you.answers(bar).size() == 2 or bar == Kin.EYES and p.order[1] == bar and p.you.answers(bar).size() == 2: break
		var plan := RunPlan.make(word, [])
		var f: int = Kin.OTHER[bar][0]
		await _island(word, plan.order.find(bar))
		var k: Kin = g.line[0].copy()
		k.set_step(f, Kin.need(bar, f))
		if k.design.of_family(f).is_empty(): k.design.sprout(f, k.seed_text)
		k.grow()
		for b in g.sim.beasts: if b.role == WildSim.Role.PACK: b.kin = k
		var z := 1.0
		var x := g.sim.isl.band_x(z)
		await _go(Vector2(x - 1.6, z), Vector2(x + 3.0, z))
		var w := WildSim.Wish.new()
		for i in 6:
			g.input.enabled = false
			for t in 80:
				g.sim.leader.pos.x += 0.012 if bar in [Kin.MOUTH, Kin.FINS] else (0.03 if t < 25 and i == 0 else 0.0)
				if bar == Kin.ARMS and t % 20 == 0: g.sim._bite_wall(g.sim.leader)
				if bar == Kin.EYES and t == 0 and i == 1: g.sim.echo = 5.0
				await get_tree().process_frame
			await _shot("across_%s_%d" % [Kin.FAMILIES[bar], i])


## The last nest, which is empty.
func _last() -> void:
	await _island("look", 4)
	var isl := g.sim.isl
	await _go(isl.goal - Vector2(4.4, 0.6), isl.goal)
	await _shot("last")


## The first and the last island of the first journey on the planet, with their cards.
func _planet() -> void:
	for i: int in [0, 4]:
		g.call("_leave")
		g.plan = RunPlan.make(RunPlan.FIRST, [])
		g.line.assign([g.plan.you])
		g.travel(i, 0.0)
		await _until(func() -> bool:
			var odd: Variant = g.get("_odd")
			if odd != null: odd.picked.emit(-1)
			return g.get("_card") != null)
		await _wait(3.4)
		await _shot("planet_%d" % i)
		await _until(func() -> bool: return g.state == WildGame.S.PLAY)
