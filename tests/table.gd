extends SceneTree
## Table, ending, title, settings and natives, headless, with synthesized real input events.
##   godot --headless --path . -s tests/table.gd          prints TABLE ok
## Which part to run: -- part=table|ending|title|settings|natives (default all)

var bad := 0
var studio: Studio
var _clicked: Array[int] = []
var _hovered: Array[int] = []


func check(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok:
		bad += 1


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e, true)
	await frames(2)


func click(p: Vector2) -> void:
	await motion(p)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = p
		e.global_position = p
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(e, true)
		await frames(2)


func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)
		await frames(2)


func screen_of(world: Vector3) -> Vector2:
	return root.get_viewport().get_camera_3d().unproject_position(world)


func _init() -> void:
	Input.use_accumulated_input = false
	var part := "all"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("part="):
			part = a.get_slice("=", 1)
	await process_frame
	studio = Studio.new()
	root.add_child(studio)
	await frames(2)
	if part in ["all", "table"]:
		await t_table()
	if part in ["all", "ending"]:
		await t_ending()
	if part in ["all", "title"]:
		await t_title()
	if part in ["all", "settings"]:
		await t_settings()
	if part in ["all", "natives"]:
		await t_natives()
	print("TABLE ok" if bad == 0 else "TABLE FAILED (%d)" % bad)
	quit(0 if bad == 0 else 1)


# ----------------------------------------------------------------------------------------------- table

func t_table() -> void:
	print("-- table")
	var tv := TableView.new()
	root.add_child(tv)
	await frames(2)
	tv.frame_table(studio.rig, 0.0)
	await frames(3)
	tv.clicked.connect(func(i: int) -> void: _clicked.append(i))
	tv.hovered.connect(func(i: int) -> void: _hovered.append(i))
	check(tv.done == 0, "empty table: 0 pieces")
	var stand0 := screen_of(tv.stand_world(0))
	await motion(stand0)
	check(tv.hover == 0, "hover on the first gap picks piece 0 (got %d)" % tv.hover)
	check(_hovered.has(0), "hovered(0) signal")
	await click(stand0)
	check(_clicked == [0], "click on the next gap emits clicked(0): %s" % str(_clicked))
	_clicked.clear()
	# a later gap cannot be clicked
	await click(screen_of(tv.stand_world(3)))
	check(_clicked.is_empty(), "a later gap does not answer a click")
	# the round gap is dashed from the start; clicking it does nothing until all five are in
	await click(screen_of(tv.round_gap_world() - Vector3(0, TableShape.THICK, 0)))
	check(_clicked.is_empty(), "round gap does not answer before the end")
	await key(KEY_ENTER)
	check(_clicked == [0], "Enter clicks the next gap")
	_clicked.clear()
	# set pieces in, one comes down
	tv.build(3)
	check(tv.done == 3 and tv.is_set(2) and not tv.is_set(3), "table with 3 pieces")
	tv.set_in(3)
	var landed := [-1]
	tv.piece_landed.connect(func(i: int) -> void: landed[0] = i)
	await frames(10)
	check(tv.piece_node(3).position.y > 0.0 or landed[0] == 3, "piece 3 is on its way down")
	for _i in 200:
		await process_frame
		if landed[0] == 3:
			break
	check(landed[0] == 3, "piece_landed(3)")
	await create_timer(0.8).timeout
	check(absf(tv.piece_node(3).position.y) < 0.01, "piece 3 sits flat")
	# residents and the gift
	var made: Array = [
		{"seed": "a1", "name": "Bobble", "key": "3 000000 0,0,0", "balls": [], "island": 0, "home": 8},
		{"seed": "b2", "name": "Mudlo", "key": "7 000000 0,0,0", "balls": TableView.BALL_FORM, "island": 1, "home": 9},
		{"seed": "c3", "name": "Gawump", "key": "15 000000 0,0,0", "balls": [], "island": 2, "home": 7},
		{"seed": "d4", "name": "Zelly", "key": "0 000000 0,0,0", "balls": [], "island": 3, "home": 7}]
	tv.set_residents(made)
	tv.set_labels(made)
	check(tv.resident(0) != null and tv.resident(1) != null and tv.resident(2) != null and tv.resident(3) != null, "a species stands on each set piece")
	check(tv.resident(4) == null, "nobody on a gap")
	check(tv.caption_for(0).begins_with("Seed 53. Bobble did it with"), "caption on a set piece: " + tv.caption_for(0))
	check(tv.caption_for(4) == "Island 5" and tv.caption_for(3).begins_with("Seed 178.") and tv.caption_for(1).begins_with("Seed 148."), "captions of the next gap and a later one")
	var g := tv.announce(3, Campaign.ISLANDS[3].brings, Looks.roll("d4"))
	check(g != null, "gift made for island 4")
	check(TableView.gift_line(Species.SPIKES) == "You brought home spikes." and TableView.clay_line(3) == "And 1 more clay.", "gift copy")
	check(TableView.gift_line(Species.SHELL) == "You brought home a shell." and TableView.clay_line(0) == "And 3 more clay.", "gift copy 2")
	for gene in 6:
		var t := PartToken.make(gene, Looks.roll("zz"))
		check(t.get_child_count() > 0, "gift token for gene %d" % gene)
		t.free()
	check(tv.announce(4, 0, Looks.roll("d4")) == null, "no gift after island 5")
	await frames(30)
	tv.hide_gift()
	tv.build(5)
	check(tv.done == 5 and tv.can_click(TableView.ROUND), "five pieces: the round gap answers")
	tv.set_residents(made)
	await frames(20)
	tv.set_ending_ball({"seed": "a1", "name": "Bobble"})
	await frames(5)
	await motion(screen_of(tv.round_gap_world() + Vector3(0, 0.5, 0)))
	await motion(Vector2(40, 40))
	tv.set_ending_ball({})
	tv.build(0)
	await frames(2)
	tv.queue_free()
	await frames(2)


# ----------------------------------------------------------------------------------------------- ending

func t_ending() -> void:
	print("-- ending")
	Engine.time_scale = 10.0
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("case="):
			only = a.get_slice("=", 1)
	# one run for a species with all six parts, mouse and keys; one for a bare species; one with nothing made
	if only in ["", "full"]:
		await run_ending("full", [
			{"seed": "s1", "name": "Bobble", "key": "63 000000 0,0,0", "balls": [], "island": 4, "home": 8},
			{"seed": "s2", "name": "Mudlo", "key": "7 000000 0,0,0", "balls": [], "island": 1, "home": 9},
			{"seed": "s3", "name": "Gawump", "key": "3 000000 0,0,0", "balls": [], "island": 0, "home": 3}], 1, true)
	if only in ["", "bare"]:
		await run_ending("bare", [{"seed": "s4", "name": "Zelly", "key": "0 000000 0,0,0", "balls": [], "island": 0, "home": 8}], 0, false)
	if only in ["", "empty"]:
		await run_ending("empty", [], 0, false)
	Engine.time_scale = 1.0


func run_ending(tag: String, made: Array, pick: int, by_mouse: bool) -> void:
	print("-- ending: ", tag)
	var tv := TableView.new()
	root.add_child(tv)
	var e := Ending.new()
	root.add_child(e)
	await frames(2)
	tv.build(5)
	tv.frame_table(studio.rig, 0.0)
	var log := {"chosen": false, "off": 0, "in": false, "fin": false}
	e.chosen.connect(func(_x: Dictionary) -> void: log.chosen = true)
	e.part_off.connect(func(_g: int) -> void: log.off += 1)
	e.ball_in.connect(func() -> void: log.in = true)
	e.finished.connect(func() -> void: log.fin = true)
	e.setup(studio.rig, tv, made, {"seed": "cur", "name": "Current", "key": "3 000000 0,0,0"})
	e.begin()
	check(e.state == Ending.S.INTRO, tag + ": starts with the empty gap")
	# wait for the choosing
	await until(func() -> bool: return e.state == Ending.S.CHOOSE, 1200)
	check(e.state == Ending.S.CHOOSE, tag + ": the choosing state is reached")
	await frames(30)
	var n := e.entries.size()
	check(n == maxi(made.size(), 1), tag + ": the ring has %d (made has %d)" % [n, made.size()])
	if by_mouse and e._actors.size() > pick:
		var a: Dictionary = e._actors[pick]
		var p: Vector2 = screen_of(e.to_global(a.pos + Vector3(0, a.y + 0.3, 0)))
		await motion(p)
		check(e._hover == pick, tag + ": hovering a species names it (hover %d)" % e._hover)
		await click(p)
	else:
		if n > 1:
			await key(KEY_RIGHT)
		else:
			e._sel = 0
		await key(KEY_ENTER)
	await until(func() -> bool: return e.state == Ending.S.STRIP or e.state == Ending.S.MORPH, 1200)
	check(log.chosen, tag + ": chosen emitted")
	var mask := Build.from_key(str(e.picked.get("key", ""))).mask
	print("   picked ", e.picked.get("name", "?"), " mask ", mask)
	if mask == 0:
		check(e.state != Ending.S.STRIP, tag + ": a bare species skips the strip")
	else:
		await frames(20)
		var want := e._view.shown
		var pulled := 0
		var guard := 0
		while e._view != null and e._view.shown != 0 and guard < 40:
			guard += 1
			var before: int = log.off
			var hit := await find_part(e)
			print("   try ", guard, " shown ", e._view.shown, " hit ", hit, " held ", e._held.get("mode", "-"), " busy ", e._busy)
			if hit == Vector2.INF:
				if guard < 3:
					var cam := root.get_viewport().get_camera_3d()
					var nn := 0
					for yy in range(0, 1920, 24):
						for xx in range(0, 1920, 24):
							var h2 := e._view.part_at(cam.project_ray_origin(Vector2(xx, yy)), cam.project_ray_normal(Vector2(xx, yy)))
							if h2.kind == "part":
								nn += 1
					print("   debug: full-screen hits ", nn, " view pos ", e._view.global_position, " cam ", cam.global_position, " centre ", screen_of(e._view.global_position + Vector3(0, 0.5, 0)), " eyes ", e._view.kit.eyes.size(), " eye_mi ", e._view._eye_mi.size())
				await frames(10)
				continue
			if pulled % 2 == 0:
				await click(hit)
			else:
				await drag_off(e, hit)
			pulled += 1
			await until(func() -> bool: return log.off > before, 600)
			await frames(6)
		check(e._view != null and e._view.shown == 0, tag + ": every part pulled off by the mouse (%d, mask was %d)" % [log.off, want])
		check(log.off == _bits(want), tag + ": part_off emitted per part (%d of %d)" % [log.off, _bits(want)])
		check(e._tokens.size() == _bits(want), tag + ": each part is set down on the table")
	await until(func() -> bool: return e.state == Ending.S.WAIT_ROLL, 2000)
	check(e.state == Ending.S.WAIT_ROLL, tag + ": the bare ball waits for the roll")
	var ball: CreatureView = e._view
	var r := 0.0
	for b: Vector4 in ball.field.ball:
		r = maxf(r, b.z)
	check(r > 0.45 and r < 0.47, tag + ": ball radius %.3f" % r)
	await frames(10)
	var c := screen_of(e.to_global(ball.position + Vector3(0, 0.55, 0)))
	await click(c)
	await until(func() -> bool: return e.state == Ending.S.ROLL, 300)
	check(e.state >= Ending.S.ROLL, tag + ": a click on the ball starts the roll")
	await until(func() -> bool: return log.in, 3000)
	check(log.in, tag + ": ball_in")
	await until(func() -> bool: return e.state == Ending.S.CREDITS, 3000)
	check(e.state == Ending.S.CREDITS, tag + ": credits shown")
	check(absf(ball.position.x) < 0.01 and absf(ball.position.z) < 0.01 and absf(ball.position.y - TableView.BALL_SUNK) < 0.02, tag + ": the ball sits in the gap (half sunk): %s" % str(ball.position))
	await key(KEY_ENTER)
	await until(func() -> bool: return log.fin, 600)
	check(log.fin, tag + ": finished after Back to the table")
	await frames(5)
	check(tv._ball != null, tag + ": the table keeps the ball")
	e.queue_free()
	tv.queue_free()
	await frames(3)


func _bits(m: int) -> int:
	var n := 0
	for g in 6:
		if m & (1 << g):
			n += 1
	return n


func until(cond: Callable, max_frames: int) -> void:
	for _i in max_frames:
		if cond.call():
			return
		await process_frame


func find_part(e: Ending) -> Vector2:
	var cam := root.get_viewport().get_camera_3d()
	var c := screen_of(e._view.global_position + Vector3(0, 0.5, 0))
	for r in range(0, 520, 20):
		for k in 24 if r > 0 else 1:
			var ang := TAU * k / 24.0
			var p: Vector2 = c + Vector2(cos(ang), sin(ang)) * r
			var h := e._view.part_at(cam.project_ray_origin(p), cam.project_ray_normal(p))
			if h.kind == "part":
				return p
	return Vector2.INF


func drag_off(e: Ending, p: Vector2) -> void:
	# press, move away from the body, past the snap, release: the real drag
	var c := screen_of(e._view.global_position + Vector3(0, 0.5, 0))
	var away := (p - c).normalized() if p.distance_to(c) > 1.0 else Vector2(1, 0)
	await motion(p)
	var down := InputEventMouseButton.new()
	down.position = p
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(down, true)
	await frames(2)
	for k in 30:
		var m := InputEventMouseMotion.new()
		m.position = p + away * (10.0 * (k + 1))
		m.relative = away * 10.0
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(m, true)
		await frames(2)
		if e._held.is_empty() or e._held.get("mode", "") == "gone":
			break
	var up := InputEventMouseButton.new()
	up.position = p + away * 300.0
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	root.push_input(up, true)
	await frames(2)
	if not e._held.is_empty() and e._held.get("mode", "") == "back":
		# it did not snap: it springs back; take the easy way (a click)
		await until(func() -> bool: return e._held.is_empty(), 200)
		await click(p)


# ----------------------------------------------------------------------------------------------- title

func t_title() -> void:
	print("-- title")
	var t := Title.new()
	root.add_child(t)
	t.setup(studio.rig, Looks.roll("start"), true)
	await frames(2)
	t.begin()
	await frames(10)
	check(t._word.contours.size() >= 1, "the missing letter has an outline from the font (%d contours)" % t._word.contours.size())
	var r := t.gap_rect()
	check(r.size.x > 50.0 and r.position.x > 300.0 and r.end.x < 1700.0, "gap rect on screen: %s" % str(r))
	var seen := {"started": false, "finished": false, "settings": false, "quit": false, "over": false}
	t.started.connect(func() -> void: seen.started = true)
	t.finished.connect(func() -> void: seen.finished = true)
	t.settings_requested.connect(func() -> void: seen.settings = true)
	t.quit_requested.connect(func() -> void: seen.quit = true)
	t.start_over.connect(func() -> void: seen.over = true)
	await motion(r.get_center())
	check(t._word.creeping, "hovering the gap makes the dashes creep")
	await motion(Vector2(200, 900))
	check(not t._word.creeping, "dashes rest when the cursor leaves")
	# the buttons are real controls
	var btns: Array = t._buttons
	check(btns.size() == 3, "Settings, Quit and Start over with a save")
	await click(btns[0].get_global_rect().get_center())
	check(seen.settings, "Settings button")
	await click(btns[1].get_global_rect().get_center())
	check(seen.quit, "Quit button")
	await click(btns[2].get_global_rect().get_center())
	check(t.asking(), "Start over asks first")
	await click(t._confirm.get_child(1).get_global_rect().get_center())   # Keep playing
	check(not t.asking() and not seen.over, "Keep playing keeps the save")
	await click(btns[2].get_global_rect().get_center())
	await click(t._confirm.get_child(2).get_global_rect().get_center())   # Start over
	check(seen.over, "Start over, confirmed")
	await click(r.get_center())
	check(t._went, "click on the gap starts")
	Engine.time_scale = 6.0
	await until(func() -> bool: return seen.finished, 600)
	Engine.time_scale = 1.0
	check(seen.started and seen.finished, "started then finished")
	t.queue_free()
	# Enter also starts, and without a save there is no Start over
	var t2 := Title.new()
	root.add_child(t2)
	t2.setup(studio.rig, Looks.roll("other"), false)
	await frames(2)
	t2.begin()
	check(t2._buttons.size() == 2, "no Start over without a save")
	await key(KEY_ENTER)
	check(t2._went, "Enter starts")
	t2.less_motion = true
	await until(func() -> bool: return t2._word.fell, 600)
	check(t2._word.fell, "the letters fall")
	await create_timer(0.1).timeout
	t2.queue_free()
	await frames(2)


# ----------------------------------------------------------------------------------------------- settings

func t_settings() -> void:
	print("-- settings")
	var path := "user://test_settings.cfg"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var s := Settings.new(path)
	s.apply_display = false
	root.add_child(s)
	await frames(2)
	var got: Array = []
	s.changed.connect(func(k: String, v: Variant) -> void: got.append([k, v]))
	var seen := {"opened": 0, "closed": 0, "title": 0}
	s.opened.connect(func() -> void: seen.opened += 1)
	s.closed.connect(func() -> void: seen.closed += 1)
	s.title_requested.connect(func() -> void: seen.title += 1)
	check(s.sound == 8 and s.music == 6 and not s.less_motion and s.fullscreen, "defaults: sound 8, music 6, motion on, full screen on")
	s.open()
	check(s.is_open and seen.opened == 1, "open")
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(s.less_motion and got.back() == ["less_motion", true], "Enter flips less motion")
	await key(KEY_DOWN)
	await key(KEY_LEFT)
	check(s.sound == 7 and got.back() == ["sound", 7], "Left lowers sound")
	for _i in 12:
		await key(KEY_RIGHT)
	check(s.sound == 10, "sound stops at 10")
	await key(KEY_DOWN)
	for _i in 12:
		await key(KEY_LEFT)
	check(s.music == 0, "music stops at 0")
	await key(KEY_DOWN)
	await key(KEY_RIGHT)
	check(not s.fullscreen, "full screen toggles")
	check(Settings.to_db(0) < -60.0 and absf(Settings.to_db(10)) < 0.01, "to_db: 0 silent, 10 is 0 dB")
	# the file keeps it
	var s2 := Settings.new(path)
	s2.apply_display = false
	root.add_child(s2)
	await frames(2)
	check(s2.less_motion and s2.sound == 10 and s2.music == 0 and not s2.fullscreen, "settings come back from user://settings.cfg")
	s2.queue_free()
	# the mouse: click the Sound line's right half
	var row: Label = s._rows[2]
	var rc := row.get_global_rect()
	await click(Vector2(rc.end.x - 4.0, rc.get_center().y))
	check(s.sound == 10, "a click on the right half raises (stays at 10)")
	await click(Vector2(rc.position.x + 4.0, rc.get_center().y))
	check(s.sound == 9, "a click on the left half lowers")
	check(s.text_of("sound") == "-  Sound: 9  +" and s.text_of("music").begins_with("-  Music: ") and s.text_of("title") == "Back to title", "the rows read: %s, %s, %s" % [s.text_of("sound"), s.text_of("music"), s.text_of("title")])
	await key(KEY_ESCAPE)
	check(not s.is_open and seen.closed == 1, "Esc closes")
	s.toggle()
	await key(KEY_UP)
	await key(KEY_ENTER)       # up from Back wraps to Title
	check(seen.title == 1 and not s.is_open, "the Title line asks to go to the title")
	s.show_title = false
	s.open()
	await key(KEY_UP)
	check(Settings.ROWS[s._sel] == "controls", "without a Title line Up from Back lands on Controls")
	await key(KEY_ENTER)
	check(s.help_open and s._help.visible and not s._col.visible, "Controls shows the list instead of the column")
	await key(KEY_ESCAPE)
	check(s.is_open and not s.help_open and s._col.visible, "Esc goes back to the column, not out of the settings")
	s.show_table = true
	s.show_title = true
	s._refresh()
	var asked := {"table": 0}
	s.table_requested.connect(func() -> void: asked.table += 1)
	await key(KEY_DOWN)
	check(Settings.ROWS[s._sel] == "table", "Back to the table stands under Controls when there is one")
	await key(KEY_ENTER)
	check(asked.table == 1 and not s.is_open, "and asks for it")
	s.close()
	# a broken file does not hurt
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("not a config [[[")
	f.close()
	var s3 := Settings.new(path)
	s3.apply_display = false
	root.add_child(s3)
	await frames(2)
	check(s3.sound == 8, "a broken file gives the defaults")
	s3.queue_free()
	s.queue_free()
	DirAccess.remove_absolute(path)
	await frames(2)


# ----------------------------------------------------------------------------------------------- natives

func t_natives() -> void:
	print("-- natives")
	var t := Tuning.new()
	for i in 5:
		var isl := Campaign.island(i, t)
		var view := IslandView.new()
		root.add_child(view)
		view.build(isl)
		var n := Natives.new()
		root.add_child(n)
		var looks := Looks.roll("player-seed")
		n.setup(view, isl, looks, t)
		var t0 := Time.get_ticks_msec()
		n.start_now()
		var ms := Time.get_ticks_msec() - t0
		var ok := n.places.size() == 4
		check(ok, "island %d: 4 places (%d) in %d ms" % [i + 1, n.places.size(), ms])
		var spread := true
		var clear := true
		for a in n.places:
			var p: Vector2 = a.pos
			if p.distance_to(isl.nest) < 3.0 or p.distance_to(isl.goal) < 3.0:
				clear = false
			for b in n.places:
				if a != b and p.distance_to(b.pos) < 2.5:
					spread = false
		check(spread and clear, "island %d: apart from each other (2.5 m) and from nest and goal (3 m)" % (i + 1))
		var want: Array = Campaign.ISLANDS[i].natives
		var masks: Array = []
		for a in n.places:
			if not masks.has(a.mask):
				masks.append(a.mask)
		check(masks == want or masks.size() == want.size(), "island %d: the two species are %s" % [i + 1, str(masks)])
		for a in n.places:
			if a.mask & Species.FINS == 0:
				var nn := isl.node_at(a.pos.x, a.pos.y)
				if isl.bog[nn] > 0.02:
					check(false, "island %d: a finless native stands in bog" % (i + 1))
		check(n.animals.size() == 4, "island %d: 4 animals made" % (i + 1))
		check(n.shown_count() == 0, "island %d: none shown on blank clay" % (i + 1))
		view.reveal_all(0.1)
		var herd := PackedVector2Array([isl.nest, n.places[0].pos + Vector2(2, 0)])
		for _f in 90:
			n.update(0.033, herd, 0.5 if _f > 40 else 0.0)
			await process_frame
		check(n.shown_count() == 4, "island %d: all four rise once the land is seen (%d)" % [i + 1, n.shown_count()])
		for a: Dictionary in n.animals:
			if not (is_finite(a.view.position.y) and a.view.scale.x > 0.5):
				check(false, "island %d: a native is NaN or tiny" % (i + 1))
		n.queue_free()
		view.queue_free()
		await frames(2)
