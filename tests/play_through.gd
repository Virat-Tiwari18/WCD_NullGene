extends SceneTree
## The whole game, headless, through the real scenes/main.tscn: title, five islands (starter loses, winner wins, take it home, the table,
## the next gap), the whistle, save and load, settings, the ending with a species that has parts and with a bare one, and a reload.
## Own save and settings files (user://test_play.*), never the player's.
##   godot --headless --path . -s tests/play_through.gd      prints PLAY ok
const SAVE := "user://test_play.json"
const CFG := "user://test_play.cfg"
const WINNERS := [1, 3, 10, 11, 35]            # eyes; eyes legs; legs fins; eyes legs fins; eyes legs antennae
const GIFTS := [Species.SHELL, Species.FINS, Species.ANTENNAE, Species.SPIKES, 0]

var bad := 0
var main: Main
var t0 := 0


func check(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok:
		bad += 1


func frames(n := 3) -> void:
	for _i in n:
		await process_frame


func until(cond: Callable, max_frames: int, fast := 1.0) -> bool:
	Engine.time_scale = fast
	for _i in max_frames:
		if cond.call():
			Engine.time_scale = 1.0
			return true
		await process_frame
	Engine.time_scale = 1.0
	return cond.call()


func state_is(s: int) -> Callable:
	return func() -> bool: return main.state == s


# --------------------------------------------------------------------------------------------- real input

func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	main.hud.test_mouse = p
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


## One typed character, as the keyboard sends it: the key and the letter it makes.
func type_char(c: String) -> void:
	var code: Key = KEY_SPACE if c == " " else OS.find_keycode_from_string(c.to_upper())
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.unicode = c.unicode_at(0)
		e.pressed = down
		root.push_input(e, true)
		await frames(2)


## Like until(), but in real seconds: the search for a loose island runs on worker threads.
func until_s(cond: Callable, seconds: float, fast := 10.0) -> bool:
	Engine.time_scale = fast
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			Engine.time_scale = 1.0
			return true
		await process_frame
	Engine.time_scale = 1.0
	return cond.call()


func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)
		await frames(2)


## A right press and release at once, on the spot: what the creator takes for a click. `drag` moves the mouse in between.
func right_click(p: Vector2, drag := Vector2.ZERO) -> void:
	await motion(p)
	for down in [true, false]:
		var at := p + (drag if not down else Vector2.ZERO)
		if not down and drag != Vector2.ZERO:
			var m := InputEventMouseMotion.new()
			m.position = at
			m.global_position = at
			m.relative = drag
			m.button_mask = MOUSE_BUTTON_MASK_RIGHT
			root.push_input(m, true)
			await frames(1)
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = MOUSE_BUTTON_RIGHT
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
		root.push_input(e, true)
		await frames(1)


## A point on screen where the creator's animal shows this part, or INF.
func find_creator_part(gene: int) -> Vector2:
	var c := screen_of(main.creator.view.global_position + Vector3(0, 0.3, 0))
	for r in range(0, 400, 8):
		for k in 24 if r > 0 else 1:
			var p: Vector2 = c + Vector2.from_angle(TAU * k / 24.0) * r
			var h := main.creator.pick(p)
			if h.kind == "part" and int(h.gene) == gene:
				return p
	return Vector2.INF


func screen_of(world: Vector3) -> Vector2:
	return root.get_viewport().get_camera_3d().unproject_position(world)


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


# --------------------------------------------------------------------------------------------- the game

func clean() -> void:
	for p in [SAVE, CFG, "user://test_play.tmp", "user://test_play.broken"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func new_main() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.save_path = SAVE
	main.settings_path = CFG
	main.species_seed_override = "playtest"
	root.add_child(main)
	main.manual_time = true
	await frames(3)


func free_main() -> void:
	main.queue_free()
	await frames(3)


func _initialize() -> void:
	Input.use_accumulated_input = false
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	t0 = Time.get_ticks_msec()
	clean()
	await play_all()
	clean()
	print("%d ms" % (Time.get_ticks_msec() - t0))
	print("PLAY ", "ok" if bad == 0 else "FAILED %d" % bad)
	quit(bad)


func play_all() -> void:
	# ---- title, with no save
	await new_main()
	check(main.state == Main.S.TITLE and main.title != null, "the game opens on the title")
	check(main.game.done == 0 and not main.title.has_save, "no save: the title offers no Start over")
	check(not main.view.visible and not main.run.visible, "the island is not shown behind the title")
	# esc opens settings here too, and closes it
	await key(KEY_ESCAPE)
	check(main.settings.is_open and not main.settings.show_title, "Esc opens settings on the title, without a Title line")
	await key(KEY_ESCAPE)
	check(not main.settings.is_open, "Esc closes it")
	# the real click on the gap in the word
	var gap := main.title.gap_rect().get_center()
	await click(gap)
	check(await until(state_is(Main.S.CREATE), 1500, 10.0), "a click on the gap in the title opens island 1")
	check(main.island_index == 0 and main.title == null, "island 1, the title is gone")
	await frames(3)
	main.settle(1.6)
	check(main.creator.simple and main.hud.show_release, "first start: only Release")

	for i in 5:
		await play_island(i)
		if bad > 0 and i < 4 and main.state != Main.S.CREATE:
			print("stopping: island ", i + 1, " went wrong")
			return
		if i == 2:
			await save_checks()
		if i == 4:
			break

	# ---- the ending
	await ending_from_win()
	await settings_checks()
	await reload_checks()
	await speed_checks()
	await comfort_checks()
	await live_checks()
	await bare_ending()


func play_island(i: int) -> void:
	var c := Campaign.ISLANDS[i]
	print("-- island ", i + 1)
	check(main.state == Main.S.CREATE and main.island_index == i, "island %d: the creator is open" % (i + 1))
	main.settle(1.6)
	if i == 1:
		check(main.creator.looks.shape[1] == 2 and main.creator.view.looks.shape[1] == 2, "island 2: the frog legs chosen on island 1 walk on with the species")
	check(main.creator.cap == int(c.clay) and main.creator.owned == int(c.owned) and main.creator.taken == int(c.taken), "island %d: clay %d, owned %d, taken %d" % [i + 1, c.clay, c.owned, c.taken])
	if i > 0:
		var brings := int(Campaign.ISLANDS[i - 1].brings)
		check(main.creator.build.mask & brings == brings, "island %d: the part that came home (%d) was pressed on" % [i + 1, brings])
	check(main.creator.build.mask == int(c.starter), "island %d: the starter wears %d" % [i + 1, int(c.starter)])
	check(main.creator.clay_left() == 0, "island %d: the starter uses all the clay (%d of %d)" % [i + 1, main.creator.clay_used(), main.creator.cap])
	# a part that is not owned is refused
	var not_owned := -1
	for g in 6:
		if int(c.owned) & (1 << g) == 0:
			not_owned = g
			break
	if not_owned >= 0:
		check(not main.toggle_part(not_owned), "island %d: a part not owned cannot be put on" % (i + 1))
	if i == 4:
		check(not main.toggle_part(3), "island 5: the fins are taken and cannot be put on")
		check(main.creator.can_wear(3) == false, "island 5: the creator says fins are not wearable")

	# release the starter
	if i == 0:
		await click(main.hud._release_rect().get_center())
	else:
		main.do_release()
	check(main.state == Main.S.RUN, "island %d: Release starts the run" % (i + 1))
	if i == 0:
		await whistle_checks()
	check(main.run_until(Main.S.RESULT), "island %d: the run ends" % (i + 1))
	check(main.rec.home < Campaign.HEAVY and not main.won, "island %d: the starter loses (%d got home)" % [i + 1, main.rec.home])
	check(main.hud.button == "Reshape", "island %d: a loss offers Reshape" % (i + 1))
	if i == 0:
		var cause := main.rec.main_cause()
		var why := main.ensure_why()
		check(why != null and ResultText.gene_index(int(why.culprit.get(cause, 0))) == 1, "island 1: the legs are blamed")
		await result_key_checks()
	elif i == 1:
		main.manual_time = false             # real time: the mouse works at once, whatever the keys do
		main._result_ms = Time.get_ticks_msec()
		await click(main.hud._button_rect().get_center())
		main.manual_time = true
	else:
		main.do_reshape()
	check(main.state == Main.S.CREATE, "island %d: Reshape returns to the creator" % (i + 1))
	main.settle(1.2)
	if i == 0:
		await fossil_checks()

	# the winner
	var want: int = WINNERS[i]
	for g in 6:
		var worn := main.creator.worn(g)
		var should := want & (1 << g) != 0
		if worn != should:
			check(main.toggle_part(g), "island %d: part %d toggled" % [i + 1, g])
			main.settle(1.6)
	check(main.creator.build.mask == want, "island %d: the winner wears %d" % [i + 1, want])
	main.do_release()
	check(main.state == Main.S.RUN, "island %d: the winner is released" % (i + 1))
	var steps := 0
	while main.state == Main.S.RUN and not main.run.is_lifted() and steps < 3000:
		main.step(0.05)
		steps += 1
	check(main.run.is_lifted() and main.run.decided(), "island %d: the piece is lifted, and that decides it" % (i + 1))
	check(main.run_until(Main.S.RESULT), "island %d: the winner's run ends" % (i + 1))
	check(main.won and main.rec.home >= Campaign.HEAVY, "island %d: the winner wins (%d got home)" % [i + 1, main.rec.home])
	check(main.hud.button == "Take it home", "island %d: a win offers Take it home" % (i + 1))
	check(main.game.done == i + 1, "island %d: the piece counts (done %d)" % [i + 1, main.game.done])
	if i < 4:
		check(main.gift == int(GIFTS[i]), "island %d: the gift is right (%d)" % [i + 1, main.gift])
	# take it home: the real button
	await click(main.hud._button_rect().get_center())
	check(await until(state_is(Main.S.TABLE), 1500, 10.0), "island %d: Take it home opens the table" % (i + 1))
	if i == 4:
		check(await until(state_is(Main.S.ENDING), 2500, 10.0), "island 5: the ending follows the last piece")
		return
	await until(func() -> bool: return main.table.input_enabled, 1500, 10.0)
	check(main.table.done == i + 1, "island %d: %d pieces are set in" % [i + 1, main.table.done])
	check(main.table.resident(i) != null, "island %d: the species that carried it stands on it" % (i + 1))
	await motion(Vector2(40, 540))
	await motion(screen_of(main.table.stand_world(i)))
	check(main.table._label_sub.text.begins_with(main.table.best_line(i)) and main.table._label_sub.text.ends_with("Something is still buried there." if i == 0 else "Two things are still buried there."), "island %d: hovering its piece says what is still buried (%s)" % [i + 1, main.table._label_sub.text])
	# the real click on the next gap
	var at := screen_of(main.table.stand_world(i + 1))
	await motion(at)
	check(main.table.hover == i + 1, "island %d: hovering the next gap (hover %d)" % [i + 1, main.table.hover])
	await click(at)
	check(await until(state_is(Main.S.CREATE), 2500, 10.0), "island %d: a click on the next gap opens island %d" % [i + 1, i + 2])
	check(main.island_index == i + 1, "island %d is open" % (i + 2))
	await until(func() -> bool: return main.creator.worn(ResultText.gene_index(int(Campaign.ISLANDS[i].brings))), 600, 10.0)


## Island 1 with eyes and legs: a real click on the land whistles them to the fossil, it is dug up, said, kept and saved; then the part
## gets another shape by real right clicks, by the bead and by the key, and the shape goes with the species.
func fossil_checks() -> void:
	print("-- fossil")
	var f: Vector2 = main.isl.fossils[0]
	check(main.fossil != null and not main.game.has_fossil(0) and main.game.fossils == 0, "a fossil lies on island 1 and nothing is dug up yet")
	main.do_release()
	check(main.state == Main.S.RUN and main.run.fossil == main.fossil, "the run knows the fossil")
	var t := 0
	while main.run.tick_f < 20.0 and t < 500:
		main.step(0.05)
		t += 1
	main.run.follow = false
	main.studio.rig.frame(Vector3(0, 0.2, 0), 40.0, main.view.best_yaw(), 36.0, 0.0)      # a still camera, so the click lands where it is aimed
	await frames(2)
	var nest := main.isl.nest
	await motion(screen_of(Vector3(nest.x, main.view.ground(nest), nest.y)))
	main.step(0.0)
	check(main._aim.visible and main._aim.at.distance_to(nest) < 1.0, "a small ring follows the cursor on the land")
	await motion(Vector2(4, 4))
	main.step(0.0)
	check(not main._aim.visible, "and is gone when the cursor is off the island")
	await click(Vector2(4, 4))
	check(main.live.orders.is_empty(), "a click off the island gives no order")
	await click(screen_of(Vector3(f.x, main.view.ground(f), f.y)))
	check(main.live.orders.size() == 1 and (main.live.orders[0].to as Vector2).distance_to(f) < 1.0, "a real click on the land calls the herd to the fossil (%s)" % str(main.live.orders))
	check(main._called.visible and main._called.at.distance_to(f) < 1.0 and main._called.mesh != null, "a ring stays where they were called")
	var n := 0
	while main.state == Main.S.RUN and not main.game.has_fossil(0) and n < 3000:
		if main._whistle.pending():
			var guard := 0
			while not main._whistle.ready() and guard < 2000:
				OS.delay_msec(2)
				guard += 1
		main.step(0.05)
		n += 1
	check(main.game.has_fossil(0) and main.game.fossils == 1, "the fossil is found: bit 1 is set (%d)" % main.game.fossils)
	check(main.hud.note.size() == 1 and main.hud.note[0] == "They dug up frog legs.", "the line is said: %s" % str(main.hud.note))
	check(main.fossil != null and main.fossil.dug, "the fossil is being dug up")
	var saved := Save.new(SAVE).load_game()
	check(saved != null and saved.fossils == 1, "it is saved at once")
	check(main.run_until(Main.S.RESULT), "the run goes on to its end")
	await frames(3)
	check(not is_instance_valid(main.fossil), "the fossil has gone into the finder")
	check(not main.won and main.lines.size() == 2 and main.lines[1] == "They dug up frog legs.", "line 2 of the result says it: %s" % str(main.lines))
	check(main._focus_next == -1, "no blame on a part in a run that dug something up")
	main.do_reshape()
	check(main.state == Main.S.CREATE, "Reshape returns to the creator")
	main.settle(1.2)
	var cr := main.creator
	check(cr.fossils == 1 and cr.shape_open(1) and not cr.shape_open(0) and not cr.shape_open(3), "the legs have another shape to choose, nothing else does")
	check(main.hud.bead_shape[1] >= 0 and main.hud.bead_shape[0] == -1 and main.hud.bead_shape[2] == -1, "three dots under the legs bead and nowhere else")
	var clay := cr.clay_left()
	var mask := cr.build.mask
	var at := find_creator_part(1)
	check(at.is_finite(), "the legs can be found on screen")
	await motion(at)
	await frames(3)
	check(main.hud.hint.ends_with(Creator.KIND_TAIL), "the hint on the legs ends with the right-click words: %s" % main.hud.hint)
	var first := cr.looks.shape[1]
	await right_click(at)
	check(cr.looks.shape[1] == (first + 1) % 3, "a right click on the legs goes to the next shape (%d to %d)" % [first, cr.looks.shape[1]])
	check(cr.clay_left() == clay and cr.build.mask == mask and cr.build.size == Build.of(mask).size, "it costs nothing and changes nothing else")
	# a right drag still turns the camera
	cr.frame_camera(0.0)                  # the glide that opened the creator is still going on, and would take the yaw back
	await frames(2)
	var yaw0: float = main.studio.rig._yaw_g
	var shape0 := cr.looks.shape[1]
	at = find_creator_part(1)
	await right_click(at, Vector2(70, 0))
	check(cr.looks.shape[1] == shape0 and absf(main.studio.rig._yaw_g - yaw0) > 0.1, "a right drag turns the camera and does not change the shape (%d to %d, yaw %.2f to %.2f, from %s)" % [shape0, cr.looks.shape[1], yaw0, main.studio.rig._yaw_g, str(at)])
	n = 0
	while cr.looks.shape[1] != 2 and n < 3:
		await right_click(find_creator_part(1))
		n += 1
	check(cr.looks.shape[1] == 2, "the third shape (frog) is reached by right clicks")
	await key(KEY_RIGHT)
	await key(KEY_RIGHT)
	await key(KEY_C)
	check(cr.looks.shape[1] == 0, "C changes the shape of the chosen bead (%d)" % cr.looks.shape[1])
	await right_click(main.hud._bead_pos(1))
	check(cr.looks.shape[1] == 1, "a right click on the bead does the same (%d)" % cr.looks.shape[1])
	await right_click(find_creator_part(1))
	check(cr.looks.shape[1] == 2, "and the legs are frog legs again")
	main.settle(0.6)
	check(cr.view.looks.shape[1] == 2 and cr.clay_left() == clay, "the animal on the nest wears them")
	main.do_release()
	check(main.state == Main.S.RUN, "released")
	check(int(main.game.last[0].places.shape[1]) == 2, "the shape goes with the species: kept in the game")
	var h := Save.new(SAVE).load_game()
	check(h != null and int(h.last[0].places.shape[1]) == 2 and h.fossils == 1, "and in the save")
	check(main.run_until(Main.S.RESULT), "the run ends")
	check(not main.lines[1].begins_with("They dug up"), "a fossil that was found before says nothing again: %s" % main.lines[1])
	main.do_reshape()
	check(main.state == Main.S.CREATE and main.creator.looks.shape[1] == 2, "back in the creator with the same shape")
	main.settle(1.2)


## Space and Enter wait a moment after the result comes up; then Space goes on to the creator.
func result_key_checks() -> void:
	print("-- result keys")
	main.manual_time = false
	main._result_ms = Time.get_ticks_msec()
	await key(KEY_SPACE)
	check(main.state == Main.S.RESULT and main.run.speed_mult == 1, "Space right at the result is ignored (and does not change the speed)")
	await key(KEY_ENTER)
	check(main.state == Main.S.RESULT, "so is Enter")
	await create_timer(1.3).timeout
	await key(KEY_SPACE)
	check(main.state == Main.S.CREATE, "Space works after 1.2 s")
	main.manual_time = true


## The speed the player chose stays, on this island and on the next, a loose one too.
func speed_checks() -> void:
	print("-- speed")
	await new_main()
	main.start_island(0)
	main.do_release()
	check(main.state == Main.S.RUN and main.run.speed_mult == 1 and main.hud.speed == 1, "a run starts at speed 1")
	main.run.cycle_speed()
	check(main.run.speed_mult == 2 and main.hud.speed == 2, "the speed word switches to 2")
	check(main.run_until(Main.S.RESULT), "the run ends")
	main.do_reshape()
	main.do_release()
	check(main.state == Main.S.RUN and main.run.speed_mult == 2 and main.hud.speed == 2, "Reshape keeps the speed for the next run")
	check(main.run_until(Main.S.RESULT), "the run ends again")
	main.do_reshape()
	main.start_island(1)
	main.do_release()
	check(main.state == Main.S.RUN and main.run.speed_mult == 2 and main.hud.speed == 2, "another island keeps the speed")
	check(main.run_until(Main.S.RESULT), "the run ends")
	main.start_loose(Loose.solve_now("fern 412"))
	main.do_release()
	check(main.state == Main.S.RUN and main.run.speed_mult == 2, "a loose island keeps it too")
	check(main.run_until(Main.S.RESULT), "the run ends")
	await free_main()


## The things that save time: skip a run that is decided, leave an island for the table, and find the body there again.
func comfort_checks() -> void:
	print("-- comfort")
	await new_main()
	main.start_island(0)
	main.do_release()
	var full := main.rec
	main.step(0.1)
	check(not main.run.decided() and not main.hud.show_skip, "at the start nothing is decided and there is no skip")
	await key(KEY_ENTER)
	check(not main.run.skipping, "Enter does nothing then")
	var t := 0
	while not main.run.decided() and main.state == Main.S.RUN and t < 4000:
		main.step(0.05)
		t += 1
	main.step(0.05)
	check(main.state == Main.S.RUN and main.hud.show_skip, "with fewer than seven left the words come up")
	var from := main.run.tick_f
	await click(main.hud._skip_rect().get_center())
	check(main.run.skipping and not main.hud.show_skip and not main.can_lead(), "a click on them skips, and there is nobody left to lead")
	var secs := 0.0
	while main.state == Main.S.RUN and secs < 60.0:
		main.step(0.02)
		secs += 0.02
	check(main.state == Main.S.RESULT and secs < 5.0, "the rest (%d ticks) takes %.1f s" % [int(full.ticks - from), secs])
	check(main.rec == full and main.run._dead_count() == Tuning.HERD - full.home and main.run._homed == full.home, "the same run with the same end: everybody is counted")
	check(main.run.speed_mult == 1, "the speed is as it was")
	check(not main.can_go_to_table(), "with no piece set in there is no table to go to")
	main.do_reshape()
	check(not main.run.skipping or main.state == Main.S.CREATE, "back at the nest")
	# to the table from the creator, and back to the same body
	main.game.done = 1
	main.start_island(1)
	main.settle(1.0)
	main.creator.mould(1, Vector3(0, 0.12, 0))
	main.creator.pull(1)
	main.settle(1.2)
	var mask := main.creator.build.mask
	var body: Array = main.creator.balls_flat()
	var species := main.game.made.size()
	await key(KEY_ESCAPE)
	check(main.settings.show_table, "the settings offer the table")
	main.settings._confirm("table")
	check(await until(state_is(Main.S.TABLE), 1500, 10.0), "Back to the table goes there")
	check(main.game.made.size() == species, "a body that was never released is no species of the table")
	var h := Save.new(SAVE).load_game()
	check(h != null and h.last.has(1), "the draft is in the save")
	main.start_island(1)
	main.settle(1.0)
	check(main.creator.build.mask == mask and main.creator.balls_flat().size() == 16 and absf(float(main.creator.balls_flat()[4]) - float(body[4])) < 0.001 and absf(float(main.creator.balls_flat()[5]) - float(body[5])) < 0.001, "the same body waits on the nest")
	# from the middle of a run
	main.do_release()
	main.step(0.5)
	check(await until(func() -> bool: return not main._fading, 1500), "the fade is over")
	main._to_table()
	check(await until(state_is(Main.S.TABLE), 1500, 10.0) and main.run.animals.is_empty(), "and from the middle of a run")
	# a new species needs Shift
	main.start_island(1)
	main.settle(1.0)
	main.first_run = false
	var seed_was := main.game.species_seed
	await key(KEY_N)
	check(main.game.species_seed == seed_was, "N alone keeps the species")
	main.reroll("another")
	check(main.game.species_seed == "another" and main.creator.looks.seed_text == "another", "a new species is on the nest and in the game")
	await free_main()


func whistle_checks() -> void:
	print("-- orders")
	var t := 0
	while main.run.tick_f < 20.0 and t < 500:
		main.step(0.05)
		t += 1
	var rec0 := main.rec
	check(main.hud.show_hold and not main.run.is_lifted(), "the words Hold still are shown while running")
	await key(KEY_W)
	check(main.live.orders.size() == 1 and not (main.live.orders[0].to as Vector2).is_finite(), "W calls them to the piece")
	var n := 0
	# a slow computer: the playback runs on 8 ticks before each answer is ready, so the first tries always come too late
	while main.rec == rec0 and n < 20 and main.state == Main.S.RUN:
		answer()
		main.run.advance(0.5)
		main.step(0.0)
		n += 1
	check(main.rec != rec0 and int(main.rec.live.orders[0].t) >= 20, "a slow computer still gets its order through: the new record is swapped in (tick %d, try %d)" % [main.rec.live.orders[0].t, n])
	check(main.state == Main.S.RUN or main.state == Main.S.RESULT, "the run goes on")


## Wait for the order that is being worked in.
func answer() -> void:
	var guard := 0
	while main._whistle.pending() and not main._whistle.ready() and guard < 2000:
		OS.delay_msec(2)
		guard += 1


## The island as it is played: beats, holding still with the real key, and a lump of clay that brings one back.
func live_checks() -> void:
	print("-- live")
	await new_main()
	main.settings.gentle = false
	main.game.last[0] = {"key": Build.of(1).key(), "balls": [], "places": {}}
	main.start_island(0)
	main.do_release()
	check(not main.live.beats.is_empty() and main.live.lumps.size() == Live.LUMPS and main.run._lumps.size() == Live.LUMPS, "the island has beats, and lumps of clay lie about")
	check(main.rec.home < Campaign.HEAVY and main.rec.beat_deaths > 0, "left alone the right build loses to the beats (%d home, %d caught)" % [main.rec.home, main.rec.beat_deaths])
	var warned := false
	while main.state == Main.S.RUN and main.run.tick_f < main.rec.ticks - 3:
		answer()
		main.step(0.03)
		var b := main.hud.beat
		if not b.is_empty():
			warned = true
		var want: bool = not b.is_empty() and (b.on or float(b.k) > 0.6)
		if want != main.held:
			await space(want)
			check(main.held == want and main.hud.held == want, "Space %s" % ("holds them still" if want else "let go lets them go")) if main.live.orders.size() <= 2 else null
	check(warned, "the beats are announced on the screen")
	check(main.run_until(Main.S.RESULT) and main.won, "held still for every beat the same build wins (%d home)" % main.rec.home)
	check(main.hud.beat.is_empty() and not main.held and not main.hud.show_hold, "on the result nothing of it is left")
	# the same seed and the same orders give the same run
	check(Sim.run(main.isl, main.build.species(main.tuning), main.tuning, false, Vector2.INF, -1, Vector2.INF, main.rec.live.same_for_other()).digest() == main.rec.digest(), "the same orders give the same run")
	# a loss to a beat blames no part
	main.go(Main.S.CREATE)
	main.settle(1.0)
	main.do_release()
	check(main.run_until(Main.S.RESULT) and not main.won and main.lines[0].ends_with("Hold still when it comes.") and main._focus_next == -1, "a loss to a beat says what to do and blames no part (%s)" % main.lines[0])
	# a lump: after the first deaths the herd is called to one
	main.do_reshape()
	main.settle(1.0)
	main.do_release()
	var asked := false
	var got := {"n": 0}
	main.run.came_back.connect(func(_w: int) -> void: got.n += 1)
	while main.state == Main.S.RUN and got.n == 0:
		answer()
		main.step(0.03)
		if not asked and main.run._dead_count() > 0 and main.hud.beat.is_empty():
			asked = main.whistle(main.live.lumps[1])
	check(asked and got.n >= 1 and main.rec.back >= 1, "a lump of clay brings one of the fallen back (%d)" % got.n)
	check(main.run_until(Main.S.RESULT), "and the run ends")
	check(main.run._dead_count() == Tuning.HERD - main.rec.home and main.run._homed == main.rec.home, "everybody is counted once")
	await free_main()


func space(down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_SPACE
	ev.physical_keycode = KEY_SPACE
	ev.pressed = down
	root.push_input(ev, true)
	await frames(1)


func save_checks() -> void:
	print("-- save")
	var g := Save.new(SAVE).load_game()
	check(g != null and g.done == 3, "the save on disk says 3 pieces (%s)" % (str(g.done) if g else "none"))
	var d := Save.to_dict(main.game)
	var g2 := Save.from_dict(JSON.parse_string(JSON.stringify(d)))
	check(g2.done == main.game.done and g2.made.size() == main.game.made.size() and g2.last.size() == main.game.last.size() and g2.species_seed == main.game.species_seed, "write, load into a new Game: the same (made %d, last %d)" % [g2.made.size(), g2.last.size()])
	var bp := "user://test_play_b.json"
	var f := FileAccess.open(bp, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	check(Save.new(bp).load_game() == null and FileAccess.file_exists("user://test_play_b.broken"), "a broken file is moved aside, no error")
	f = FileAccess.open(bp, FileAccess.WRITE)
	f.store_string('{"v":1,"done":99,"ended":true,"island":9,"made":[{"seed":3}]}')
	f.close()
	var g3 := Save.new(bp).load_game()
	check(g3 != null and g3.done == 5 and g3.island == 4 and g3.made.is_empty(), "done 99 becomes 5, island clamps, a bad entry is dropped")
	for p in [bp, "user://test_play_b.broken", "user://test_play_b.tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func ending_from_win() -> void:
	print("-- ending with a species that has parts")
	var e: Ending = main.ending
	check(main.state == Main.S.ENDING and e != null, "the ending is running")
	var log := {"off": 0, "fin": false, "in": false}
	e.part_off.connect(func(_g: int) -> void: log.off += 1)
	e.ball_in.connect(func() -> void: log.in = true)
	check(await until(func() -> bool: return e.state == Ending.S.CHOOSE, 2500, 10.0), "it waits for the player to choose")
	await frames(30)
	check(e.entries.size() == mini(main.game.made.size(), 12) and e.entries.size() > 1, "the ring holds the species made (%d)" % e.entries.size())
	await key(KEY_RIGHT)
	await key(KEY_ENTER)
	check(await until(func() -> bool: return e.state == Ending.S.STRIP or e.state == Ending.S.MORPH, 2500, 10.0), "the chosen one is stripped")
	var mask := Build.from_key(str(e.picked.get("key", ""))).mask
	check(mask != 0, "it has parts (%d)" % mask)
	await frames(20)
	var want := 0
	for g in 6:
		if mask & (1 << g):
			want += 1
	var guard := 0
	Engine.time_scale = 10.0
	while e._view != null and e._view.shown != 0 and guard < 40:
		guard += 1
		var before: int = log.off
		var hit := find_part(e)
		if hit == Vector2.INF:
			await frames(10)
			continue
		await click(hit)
		await until(func() -> bool: return log.off > before, 400, 10.0)
		await frames(6)
	Engine.time_scale = 1.0
	check(log.off == want, "every part comes off one by one (%d of %d)" % [log.off, want])
	check(await until(func() -> bool: return e.state == Ending.S.WAIT_ROLL, 3000, 10.0), "the bare ball waits for the roll")
	await frames(10)
	await click(screen_of(e.to_global(e._view.position + Vector3(0, 0.55, 0))))
	check(await until(func() -> bool: return e.state == Ending.S.CREDITS, 4000, 10.0), "the ball rolls in, the credits show")
	check(log.in, "ball_in was emitted")
	await key(KEY_ENTER)
	check(await until(state_is(Main.S.TABLE), 1500, 10.0), "Back to the table")
	check(main.game.ended and not main.game.final.is_empty(), "ended is set and the species that went in is kept (%s)" % str(main.game.final))
	check(main.table._ball != null, "the table shows the ball in the hole")
	var g := Save.new(SAVE).load_game()
	check(g != null and g.ended and g.done == 5 and not g.final.is_empty(), "ended is saved")


func settings_checks() -> void:
	print("-- settings")
	await key(KEY_ESCAPE)
	check(main.settings.is_open and main.settings.show_title, "Esc opens settings on the table, with a Title line")
	main.settings.set_value("less_motion", true)
	check(main.less_motion and ClayJoin.mode == ClayJoin.Mode.COLLAR and main.table.less_motion, "less motion applies everywhere")
	main.settings.set_value("less_motion", false)
	main.settings.set_value("sound", 3)
	main.settings.set_value("music", 0)
	check(Sfx.sound == 3 and Sfx.music == 0, "sound and music levels reach Sfx")
	main.settings.set_value("sound", 8)
	main.settings.set_value("music", 6)
	await key(KEY_ESCAPE)
	check(not main.settings.is_open, "Esc closes settings")
	var cf := ConfigFile.new()
	check(cf.load(CFG) == OK and int(cf.get_value("game", "sound", -1)) == 8, "settings are kept in their own file")
	main.settings.open()
	main.settings._sel = 5
	main.settings._confirm("title")
	check(await until(state_is(Main.S.TITLE), 300), "the Title line goes to the title")
	check(main.title != null and main.title.has_save, "the title now offers Start over")


func reload_checks() -> void:
	print("-- reload")
	await free_main()
	await new_main()
	check(main.state == Main.S.TITLE and main.game.done == 5 and main.game.ended, "a reload finds the finished game")
	check(main.title.has_save, "the title offers Start over")
	check(main.game.fossils == 1 and int(main.game.last[0].places.shape[1]) == 2, "the fossil and the shape of the legs are still there after a reload")
	await click(main.title.gap_rect().get_center())
	check(await until(state_is(Main.S.TABLE), 1500, 10.0), "with pieces on the table the title goes to the table")
	await frames(5)
	check(main.table.resident(0) != null and main.table.resident(0).looks.shape[1] == 2, "the species on piece 1 wears the frog legs")
	main.start_island(1)
	check(main.creator.looks.shape[1] == 2, "after a reload the frog legs are still on the feet on island 2")
	main.go(Main.S.TABLE)
	await frames(3)
	check(main.table.piece_node(0).find_children("Buried*", "", true, false).size() == 1 and main.table.piece_node(1).find_children("Buried*", "", true, false).size() == 2, "piece 1 shows the part and one dashed silhouette, the others two (%d, %d)" % [main.table.piece_node(0).find_children("Buried*", "", true, false).size(), main.table.piece_node(1).find_children("Buried*", "", true, false).size()])
	check(main.table.done == 5 and main.table._ball != null, "the ball is in the hole after a reload")
	# Start over, asked and answered
	main.go(Main.S.TITLE)
	await frames(3)
	main.title.start_over.emit()
	await frames(3)
	check(main.game.done == 0 and not FileAccess.file_exists(SAVE) and main.table._ball == null, "Start over forgets everything")
	await free_main()


func bare_ending() -> void:
	print("-- ending with a bare species")
	var g := Game.new()
	g.done = 5
	g.island = 4
	g.species_seed = "barespecies"
	g.made.append({"seed": "barespecies", "name": "Zelly", "key": "0 000000 0,0,0", "balls": [], "places": {}, "island": 0, "home": 8})
	check(Save.new(SAVE).write(g), "a save with five pieces and one bare species")
	await new_main()
	await click(main.title.gap_rect().get_center())
	check(await until(state_is(Main.S.TABLE), 1500, 10.0), "to the table")
	print("   fading when the test used to click: ", main._fading)
	check(await until(func() -> bool: return not main._fading, 1500), "the fade ends, clicks count again")
	await frames(3)
	var round_at := screen_of(main.table.round_gap_world())
	await click(round_at)
	check(await until(state_is(Main.S.ENDING), 600, 10.0), "a click on the round gap starts the ending")
	var e: Ending = main.ending
	check(await until(func() -> bool: return e.state == Ending.S.CHOOSE, 2500, 10.0), "choose")
	await frames(20)
	await key(KEY_ENTER)
	check(await until(func() -> bool: return e.state == Ending.S.WAIT_ROLL, 3500, 10.0), "a bare species skips the strip and waits for the roll")
	await frames(10)
	await click(screen_of(e.to_global(e._view.position + Vector3(0, 0.55, 0))))
	check(await until(func() -> bool: return e.state == Ending.S.CREDITS, 4000, 10.0), "the bare ball rolls in")
	await key(KEY_ENTER)
	check(await until(state_is(Main.S.TABLE), 1500, 10.0), "back to the table")
	check(main.game.ended and Save.new(SAVE).load_game().ended, "ended, and saved")
	await loose_checks()
	await free_main()
	Campaign.loose = {}


func loose_checks() -> void:
	print("-- loose islands")
	check(await until(func() -> bool: return not main._fading, 1500), "the fade ends")
	var t := main.table
	check(t.ended and t.pebble_count() == 0, "after the ending the table has the dashed slot and no pebbles")
	var slot := TableView.slot_point(0)
	var at := screen_of(t.to_global(Vector3(slot.x, 0.0, slot.y)))
	await motion(at)
	check(t.hover == TableView.LOOSE, "hovering the dashed slot (hover %d)" % t.hover)
	# a click on the slot opens the line; a click elsewhere closes it again
	await click(at)
	check(t.seed_line_open(), "a click on the dashed slot opens the seed line")
	check(t._seed_edit.has_focus() and t._seed_edit.text != "", "it has the focus and a suggested word (%s)" % t._seed_edit.text)
	await click(Vector2(300, 300))
	check(not t.seed_line_open() and main.state == Main.S.TABLE, "a click elsewhere closes it")
	await click(at)
	check(t.seed_line_open(), "opened again")
	await key(KEY_ESCAPE)
	check(not t.seed_line_open() and not main.settings.is_open, "Esc closes the line and not the settings")
	await click(at)
	check(t.seed_line_open(), "opened a third time")
	# letters must not trigger the shortcuts while it has the focus; m would switch less motion, n and w do things elsewhere
	var motion_before := main.less_motion
	for c in "snowman 7":
		await type_char(c)
	check(t._seed_edit.text == "snowman 7", "the typed word is in the line (%s)" % t._seed_edit.text)
	check(main.less_motion == motion_before and main.state == Main.S.TABLE and not main.settings.is_open, "m, n, w and space did nothing else")
	await key(KEY_ENTER)
	check(main._search != null or main.state != Main.S.TABLE, "Enter starts the search")
	check(await until_s(state_is(Main.S.CREATE), 90.0), "the island of the word opens")
	check(main.island_index == 5 and main.game.island == 5 and Campaign.at(5).seed == "snowman 7", "it is island 6, the loose one, from the word")
	var row: Dictionary = Campaign.at(5)
	check(main.hud.seed_text == "Seed snowman 7", "the corner says the seed (%s)" % main.hud.seed_text)
	main.settle(1.6)
	check(main.creator.cap == 13 and main.creator.owned == 63 and main.creator.taken == 0, "13 clay, every part owned, none taken")
	check(main.creator.build.mask == int(row.starter), "the starter is worn (%d)" % int(row.starter))
	check(main.natives != null and main.natives.masks.size() == 2 and main.natives.masks[0] == int(row.natives[0]), "the natives carry the masks of the row")
	# the starter loses
	main.do_release()
	check(main.state == Main.S.RUN, "Release starts the run")
	check(main.run_until(Main.S.RESULT), "the run ends")
	check(main.rec.home < Campaign.HEAVY and not main.won, "the starter loses (%d got home)" % main.rec.home)
	check(main.game.pebbles.size() == 0 and main.game.done == 5, "a loss changes nothing on the table")
	await until(func() -> bool: return not main._fading, 1500, 10.0)
	main.do_reshape()
	check(main.state == Main.S.CREATE, "Reshape returns to the creator")
	main.settle(1.2)
	# a native's genome wins
	var want := int(row.natives[0])
	if Build.of(want).clay() > Loose.CLAY:
		want = int(row.natives[1])
	for pass_on in [false, true]:
		for g in 6:
			var worn := main.creator.worn(g)
			var should := want & (1 << g) != 0
			if worn != should and should == pass_on:
				check(main.toggle_part(g), "part %d toggled" % g)
				main.settle(1.6)
	check(main.creator.build.mask == want, "the winner wears %d" % want)
	main.do_release()
	check(main.run_until(Main.S.RESULT), "the winner's run ends")
	check(main.won and main.rec.home >= Campaign.HEAVY, "the winner wins (%d got home)" % main.rec.home)
	await until(func() -> bool: return not main._fading, 1500, 10.0)
	check(main.hud.button == "Take it home" and main.game.done == 5 and main.gift == 0, "Take it home, no gift, the pieces stay five")
	check(main.game.pebbles.size() == 1 and main.game.pebbles[0].seed == "snowman 7", "the win is a pebble in the game")
	check(Save.new(SAVE).load_game().pebbles.size() == 1, "and it is saved")
	await click(main.hud._button_rect().get_center())
	check(await until(state_is(Main.S.TABLE), 1500, 10.0), "Take it home opens the table")
	check(await until(func() -> bool: return main.table.input_enabled, 1500, 10.0), "the pebble comes down and the table is ready")
	check(main.table.pebble_count() == 1 and main.table._pebble_nodes[0] != null, "there is a pebble on the table")
	check(main.table.done == 5, "still five pieces")
	# a reload shows it
	await free_main()
	await new_main()
	check(main.game.pebbles.size() == 1 and Campaign.loose.get("seed", "") == "snowman 7", "a reload finds the pebble and the loose row")
	await click(main.title.gap_rect().get_center())
	check(await until(state_is(Main.S.TABLE), 1500, 10.0), "to the table")
	check(await until(func() -> bool: return not main._fading, 1500), "the fade ends")
	await frames(5)
	t = main.table
	check(t.ended and t.pebble_count() == 1, "the pebble is there after a reload")
	var pat := screen_of(t.to_global(Vector3(slot.x, TableShape.PEBBLE_H, slot.y)))
	await motion(pat)
	check(t.hover == TableView.PEBBLE, "hovering the pebble (hover %d)" % t.hover)
	await click(pat)
	check(await until_s(state_is(Main.S.CREATE), 30.0), "a click on the pebble plays that island again")
	check(main.island_index == 5 and main.build.mask == want, "with the winning build on (%d)" % main.build.mask)
	check(main.hud.seed_text == "Seed snowman 7", "the same seed")
