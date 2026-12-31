extends Node
## The creator by hand, with real pointer events and a picture of each state: an empty body, parts dragged on and off, many legs, a foot set
## somewhere else, paints.
##   python tools/gpu_run.py --timeout 150 -- res://tests/look_hands.tscn
const OUT := "res://.local/shots/hands1/"

var st: Studio
var sh: Shaper


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	st = Studio.new()
	add_child(st)
	st.apply_quality()
	sh = Shaper.new()
	add_child(sh)
	sh.done.connect(func(k: Kin) -> void: print("done: generation %d, %d clay, %d parts" % [k.generation, k.clay(), k.design.parts.size()]))
	var plan := RunPlan.make("handson1", [], false)
	sh.open(plan.bare(), RunPlan.START_CLAY, -1, 0.0, st, true)
	await _settle()
	await _shot("01_bare")
	print("parts at the start: ", sh.kin.design.parts.size(), ", null gene ", Kin.FAMILIES[sh.kin.null_gene])
	await _frames(170)                                     # the hand that shows how
	await _shot("02_how")
	var open_f: Array[int] = []
	for f: int in [Kin.EYES, Kin.MOUTH, Kin.LEGS]: if f != sh.kin.null_gene: open_f.append(f)
	# an eye, dragged to the front
	await _drag_new(open_f[0], _at(0.94, Vector3(0.8, 0.5, 0.0)), "03_eye")
	await _drag_new(open_f[1], _at(0.98, Vector3(0.0, -0.4, 0.0)), "04_mouth")
	if Kin.LEGS in open_f:
		for u: float in [0.8, 0.55, 0.3, 0.1]: await _drag_new(Kin.LEGS, _at(u, Vector3(0.8, -0.55, 0.0)), "05_legs_%d" % roundi(u * 100))
		await _settle()
		await _shot("06_many_legs")
		print("legs: ", sh.kin.design.of_family(Kin.LEGS).size(), ", clay ", sh.used_clay(), " of ", sh.clay)
		# a foot, pulled out
		var i := sh.kin.design.parts.size() - 1
		var foot := sh._screen(sh._part_lines(i)[0][2])
		await _move(foot)
		await _button(MOUSE_BUTTON_LEFT, true, foot)
		print("holding: ", sh._drag.get("kind", "nothing"))
		for k in 24: await _move(foot + Vector2(4.0, -1.0) * (k + 1))
		await _button(MOUSE_BUTTON_LEFT, false, foot + Vector2(96, -24))
		await _settle()
		await _shot("07_foot")
		# one leg pulled off
		var had := sh.kin.design.parts.size()
		var leg := _part_screen(Kin.LEGS)
		await _move(leg)
		await _button(MOUSE_BUTTON_LEFT, true, leg)
		print("holding: ", sh._drag.get("kind", "nothing"))
		for k in 20: await _move(leg.lerp(Vector2(1500, 300), (k + 1) / 20.0))
		await _frames(4)
		await _shot("08_off_in_hand")
		await _button(MOUSE_BUTTON_LEFT, false, Vector2(1500, 300))
		await _settle()
		await _shot("09_off")
		print("parts %d -> %d" % [had, sh.kin.design.parts.size()])
	# paints
	await _click(_dab(0, 6))
	await _click(_dab(1, 2))
	await _click(_dab(2, 2))
	await _settle()
	await _shot("10_blue_stripes")
	await _click(_dab(0, 8))
	await _click(_dab(1, 11))
	await _click(_dab(2, 1))
	await _click(_dab(2, 9))
	await _settle()
	await _shot("11_fur_spots")
	# a dear part with too little clay
	var was := sh.kin.design.parts.size()
	await _drag_new(Kin.WINGS if sh.kin.null_gene != Kin.WINGS else Kin.SHELL, _at(0.5, Vector3(0.7, 0.7, 0.0)), "12_dear")
	print("dear part: %d -> %d, '%s'" % [was, sh.kin.design.parts.size(), sh._said])
	sh.finish()
	sh.close()
	# a later one, on the second island
	var k := plan.you.copy()
	k.set_step(Kin.LEGS, 1)
	k.set_step(Kin.EYES, 1)
	for n in 2: k.design.grow_up(0.5)
	k.grow()
	sh.open(k, 9, plan.order[1], 0.0, st)
	await _settle()
	await _shot("13_second_island")
	sh.close()
	get_tree().quit()


func _at(u: float, dir: Vector3) -> Vector2:
	return sh._screen(sh._spine_field().skin_at(u, dir.normalized()))


func _dab(row: int, i: int) -> Vector2:
	var d := sh._marks.dab(row, i)
	return Vector2(d.x, d.y)


func _drag_new(f: int, to: Vector2, shot: String) -> void:
	var from := sh._marks.slot_rect(f).get_center()
	await _move(from)
	await _button(MOUSE_BUTTON_LEFT, true, from)
	for k in 9: await _move(from.lerp(to, (k + 1) / 18.0))
	await _frames(3)
	if shot.begins_with("03") or shot.begins_with("12"): await _shot(shot + "_way")
	for k in 9: await _move(from.lerp(to, (k + 10) / 18.0))
	# a hand is never quite still
	var flips := 0
	var was: bool = sh._drag.get("on", false)
	for k in 70:
		await _move(to + Vector2(sin(k * 0.9), cos(k * 1.3)) * 2.0)
		var on: bool = sh._drag.get("on", false)
		if on != was:
			flips += 1
			if OS.get_cmdline_user_args().has("why"): print("   flip %d to %s: hand %s, stood %s, here %s, held %s, gap %.0f, cam %s, ride %.2f, lap %s, frame %d" % [k, on, get_viewport().get_mouse_position().round(), sh._drag.get("stood"), sh._screen(Vector3.ZERO), sh._held_at(to), sh._gap(sh._held_at(to)), sh._cam().global_position, sh.body.flesh.ride, not sh._lap.is_empty(), Engine.get_process_frames()])
		was = on
	print("%s: on %s, %d flips, stands %.2f" % [shot, was, flips, sh.body.flesh.ride])
	if shot.begins_with("03"): await _shot(shot + "_on")
	await _button(MOUSE_BUTTON_LEFT, false, to)
	await _frames(50)
	await _shot(shot)


func _frames(n: int) -> void:
	for k in n: await get_tree().process_frame


func _settle() -> void:
	var t0 := Time.get_ticks_msec()
	await _frames(24)
	while (sh.baking() or not sh._lap.is_empty() or sh._lap_due >= 0) and Time.get_ticks_msec() - t0 < 6000: await _frames(1)
	await _frames(30)


func _move(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	sh.set_process_unhandled_input(false)      # the mouse of whoever sits at this computer has no say here
	sh._unhandled_input(e)
	await _frames(1)


func _button(b: MouseButton, down: bool, at: Vector2, alt := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	e.position = at
	e.global_position = at
	e.alt_pressed = alt
	sh.set_process_unhandled_input(false)      # the mouse of whoever sits at this computer has no say here
	sh._unhandled_input(e)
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
			var mid := line[0].lerp(line[mini(1, line.size() - 1)], 0.7)
			var at := sh._screen(mid)
			var hit := sh._pick(at)
			var far := st.rig.camera.global_position.distance_to(mid + sh._offset())
			if hit.get("kind", "") == "part" and int(sh.kin.design.parts[hit.i].f) == f and far < near:
				near = far
				best = at
	if near > 1e8: print("no place found to point at family ", f)
	return best


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + n + ".png"))
