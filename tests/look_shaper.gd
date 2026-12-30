extends Node
## The shaping table, driven by pointer events, with pictures of each state.
##   python tools/gpu_run.py --timeout 120 -- res://tests/look_shaper.tscn
const OUT := "res://.local/shots/shaper/"

var st: Studio
var sh: Shaper
var worst := 0.0
var frames := 0
var total := 0.0
var last := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	st = Studio.new()
	add_child(st)
	st.apply_quality()
	sh = Shaper.new()
	add_child(sh)
	sh.done.connect(func(k: Kin) -> void: print("done: generation %d, %d clay" % [k.generation, sh.used_clay()]))

	# the first egg: a young species
	var young := Kin.roll("look:you", [Kin.EYES, Kin.LEGS] as Array[int])
	young.set_step(Kin.LEGS, 2)
	young.steps[young.null_gene] = 0
	for k in 2: young.design.grow_up(0.45)
	young.grow()
	sh.open(young, 8, Kin.ARMS, 0.2, st)
	await _settle()
	await _shot("01_open")
	for cell: float in [FleshBaker.DRAFT, FleshBaker.FINE]:
		var t0 := Time.get_ticks_usec()
		FleshBaker.bake(sh.kin.design, sh.kin.steps, sh.kin.branch, cell)
		print("bake at cell %.3f: %d ms" % [cell, (Time.get_ticks_usec() - t0) / 1000])

	# point at a part: it lightens
	await _move(_part_screen(Kin.LEGS))
	await _frames(6)
	await _shot("02_over_leg")

	# drag a ball of the spine, in small steps as a hand would
	var i := sh.kin.design.spine.size() - 2
	var at := sh._screen(sh._ball_at(i))
	await _move(at)
	await _button(MOUSE_BUTTON_LEFT, true, at)
	print("holding: ", sh._drag.get("kind", "nothing"))
	worst = 0.0
	frames = 0
	total = 0.0
	for k in 40:
		at += Vector2(-3.0, -5.5)
		await _move(at)
	print("while dragging a ball: %.1f ms a frame, worst %.1f ms" % [total / maxi(frames, 1), worst])
	await _shot("03_dragging_spine")
	await _button(MOUSE_BUTTON_LEFT, false, at)
	await _frames(20)
	await _shot("04_moved_spine_words")
	await _settle()
	await _shot("05_moved_spine")

	# alt drag a leg: a copy
	var from := _part_screen(Kin.LEGS)
	await _move(from)
	await _button(MOUSE_BUTTON_LEFT, true, from, true)
	var had := sh.kin.design.of_family(Kin.LEGS).size()
	var to := sh._screen(sh._ball_at(sh.kin.design.spine.size() / 2)) + Vector2(40, -45)
	for k in 16: await _move(from.lerp(to, (k + 1) / 16.0))
	await _button(MOUSE_BUTTON_LEFT, false, to)
	print("legs %d -> %d, clay %d of %d" % [had, sh.kin.design.of_family(Kin.LEGS).size(), sh.used_clay(), sh.clay])
	await _settle()
	await _move(_part_screen(Kin.LEGS))
	await _frames(4)
	await _shot("06_copied_leg")

	# the wheel on a ball, then turned round
	await _move(sh._screen(sh._ball_at(1)))
	for k in 6: await _button(MOUSE_BUTTON_WHEEL_UP, true, sh._screen(sh._ball_at(1)))
	await _settle()
	await _shot("07_thicker")
	var side := Vector2(1600, 400)
	await _move(side)
	await _button(MOUSE_BUTTON_LEFT, true, side)
	for k in 20: await _move(side + Vector2(k * 16.0, k * 1.5))
	await _button(MOUSE_BUTTON_LEFT, false, side + Vector2(320, 30))
	await _settle()
	await _shot("08_turned")

	# click a picture, then the null gene
	sh._cam_yaw = -0.95
	await _frames(20)
	var slot := _free_slot()
	await _click(sh._marks.slot_rect(slot).get_center())
	await _settle()
	await _shot("09_new_part")
	await _move(sh._marks.slot_rect(sh.kin.null_gene).get_center())
	await _frames(8)
	await _shot("10_null_gene")

	# no clay left
	await _click(sh._marks.slot_rect(sh.chosen).get_center())     # take the step back first, or a swap would free clay
	sh.clay = sh.used_clay()
	await _settle()
	await _click(sh._marks.slot_rect(_free_slot()).get_center())
	print("after a click with no clay: chosen %d, used %d of %d, '%s'" % [sh.chosen, sh.used_clay(), sh.clay, sh._said])
	await _frames(9)
	await _shot("11_no_clay")

	# the third step
	var grown := Kin.roll("look:old", [Kin.EYES, Kin.LEGS] as Array[int])
	for g: int in [Kin.EYES, Kin.LEGS, Kin.MOUTH, Kin.TAIL, Kin.ARMS]:
		if g != grown.null_gene: grown.set_step(g, 2)
	for g: int in [Kin.SPIKES, Kin.EARS]:
		if g != grown.null_gene: grown.set_step(g, 1)
	grown.steps[grown.null_gene] = 0
	grown.generation = 4
	for k in 3: grown.design.grow_up(0.5)
	grown.grow()
	sh.open(grown, 26, Kin.WINGS if grown.null_gene != Kin.WINGS else Kin.FINS, 0.8, st)
	await _settle()
	await _shot("12_grown")
	var leg := _part_screen(Kin.LEGS)
	await _move(leg)
	await _button(MOUSE_BUTTON_LEFT, true, leg, true)
	var was := sh.kin.design.of_family(Kin.LEGS).size()
	var flank := sh._screen(sh._ball_at(sh.kin.design.spine.size() / 2)) + Vector2(20, -10)
	for k in 16: await _move(leg.lerp(flank, (k + 1) / 16.0))
	await _button(MOUSE_BUTTON_LEFT, false, flank)
	await _settle()
	await _frames(100)
	print("legs on the grown one: %d -> %d, clay %d of %d" % [was, sh.kin.design.of_family(Kin.LEGS).size(), sh.used_clay(), sh.clay])
	await _shot("12b_grown_copy")
	sh.undo()
	await _settle()
	var third := Kin.LEGS if grown.null_gene != Kin.LEGS else Kin.MOUTH
	await _click(sh._marks.slot_rect(third).get_center())
	await _settle()
	await _move(sh._marks.slot_rect(third).get_center())
	await _frames(4)
	await _shot("13_third_step")
	await _click(sh._marks.branch_rects(third)[1].get_center())
	await _settle()
	await _shot("14_other_branch")

	# the gamepad
	sh.undo()
	for b: int in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		e.pressed = true
		get_viewport().push_input(e)
		await _frames(3)
	await _frames(20)
	await _shot("15_pad")
	sh.finish()
	sh.close()
	await _frames(20)
	await _shot("16_closed")
	get_tree().quit()


func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if last > 0:
			var ms := (now - last) / 1000.0
			worst = maxf(worst, ms)
			total += ms
			frames += 1
		last = now


func _settle() -> void:
	var t0 := Time.get_ticks_msec()
	await _frames(4)
	while sh.baking() and Time.get_ticks_msec() - t0 < 8000: await _frames(1)
	print("fine skin after %d ms" % (Time.get_ticks_msec() - t0))
	await _frames(40)


func _move(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	get_viewport().push_input(e, true)
	await _frames(1)


func _button(b: MouseButton, down: bool, at: Vector2, alt := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	e.position = at
	e.global_position = at
	e.alt_pressed = alt
	get_viewport().push_input(e, true)
	await _frames(1)


func _click(at: Vector2) -> void:
	await _move(at)
	await _button(MOUSE_BUTTON_LEFT, true, at)
	await _button(MOUSE_BUTTON_LEFT, false, at)


# a place on the screen where the pointer lands on a part of this family, nearest the camera first
func _part_screen(f: int) -> Vector2:
	var best := Vector2(960, 500)
	var near := 1e9
	for i in sh.kin.design.parts.size():
		if int(sh.kin.design.parts[i].f) != f: continue
		for line in sh._part_lines(i):
			var mid := line[0].lerp(line[line.size() - 1], 0.8)
			var at := sh._screen(mid)
			var hit := sh._pick(at)
			var far := st.rig.camera.global_position.distance_to(mid + sh._offset())
			if hit.get("kind", "") == "part" and int(sh.kin.design.parts[hit.i].f) == f and far < near:
				near = far
				best = at
	if near > 1e8: print("no place found to point at family ", f)
	return best


func _free_slot() -> int:
	for f: int in [Kin.ARMS, Kin.TAIL, Kin.SPIKES, Kin.EARS, Kin.SHELL, Kin.FINS, Kin.MOUTH]:
		if f != sh.kin.null_gene and sh.kin.step(f) == 0: return f
	return Kin.WINGS


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + n + ".png"))
