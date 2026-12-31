extends Node
## Windowed captures of the creator and the run end for the visual fix pass. PNGs go to .local/shots/fix/.
##   python tools/gpu_run.py --timeout 300 -- res://tests/old/look_fix.tscn -- mode=first|creator|mould|run
const OUT := "res://.local/shots/fix/"
var main: Main
var mode := "creator"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("mode="):
			mode = a.get_slice("=", 1)
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.autostart = false
	main.species_seed_override = "flowtest"
	add_child(main)
	await frames(3)
	await call("_" + mode)
	print("LOOKFIX done ", mode)
	main.queue_free()
	await frames(2)
	get_tree().quit()


func frames(n := 3) -> void:
	for _i in n:
		await get_tree().process_frame


func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func snap(name: String) -> void:
	await frames(4)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("saved ", name)


func motion(p: Vector2, held := false) -> void:
	main.hud.test_mouse = p
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	get_viewport().push_input(ev, true)
	await frames(2)


func button(p: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = p
	ev.global_position = p
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	get_viewport().push_input(ev, true)
	await frames(1)


func drag(a: Vector2, b: Vector2, steps := 12) -> void:
	await motion(a)
	await button(a, true)
	var prev := a
	for k in steps:
		var p := a.lerp(b, float(k + 1) / steps)
		var ev := InputEventMouseMotion.new()
		ev.position = p
		ev.global_position = p
		ev.relative = p - prev
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
		prev = p
		get_viewport().push_input(ev, true)
		await frames(1)
	await button(b, false)
	await frames(2)


func screen(world: Vector3) -> Vector2:
	return main.studio.rig.camera.unproject_position(world)


func body_point_q(q: Vector3) -> Vector2:
	var cv := main.creator.view
	var best := Vector3.ZERO
	var bd := 1e9
	for s in [1.0, -1.0]:
		var w: Vector3 = cv.body.global_transform * cv.field.skin(Vector3(q.x * s, q.y, q.z).normalized())
		var d := main.studio.rig.camera.global_position.distance_to(w)
		if d < bd:
			bd = d
			best = w
	return screen(best)


func open_island(i: int, seed_text: String, first := false) -> void:
	main.first_run = first
	main.species_seed_override = seed_text
	main.game.species_seed = seed_text
	main.start_island(i)
	await wait(1.8)


# ----------------------------------------------------------------------------------------------------- first start

func _first() -> void:
	main.first_run = true
	main.start_island(0)
	await wait(0.4)
	await snap("05_first_a_outline")
	await wait(1.6)
	await snap("05_first_b_moving")
	await wait(3.0)
	await snap("05_first_c_creature")


# ----------------------------------------------------------------------------------------------------- creator

func _creator() -> void:
	# one seed for each eye style, plus a few more
	var wanted := {0: "", 1: "", 2: ""}
	for k in 400:
		var st := Looks.roll("e%d" % k).shape[0]
		if wanted[st] == "":
			wanted[st] = "e%d" % k
	var seeds: Array[String] = [wanted[0], wanted[1], wanted[2], "53", "7", "flowtest"]
	var n := 0
	for sd in seeds:
		n += 1
		await open_island(1, sd)
		await motion(Vector2(1500, 300))
		await wait(3.0)             # the cursor rests: the creature looks at the player
		await snap("01_eyes_%d_%s_idle" % [n, sd])
		await motion(Vector2(300, 150))
		await motion(Vector2(320, 160))
		await wait(0.6)
		await snap("01_eyes_%d_%s_cursor_topleft" % [n, sd])
	# orbit
	await open_island(1, wanted[1])
	var cv := main.creator.view
	var ctr := cv.global_position + Vector3(0, 0.6, 0)
	var yaw := main.creator.cam_yaw
	var k := 0
	for o in [[-55.0, 24.0], [55.0, 24.0], [90.0, 18.0], [-30.0, 48.0], [0.0, 16.0]]:
		k += 1
		main.studio.rig.frame(ctr, 5.2, yaw + o[0], o[1], 0.0)
		await motion(Vector2(900, 100))
		await wait(1.5)
		await snap("01_eyes_orbit_%d_%d_%d" % [k, int(o[0]), int(o[1])])
	# a lost part: looks down at it, pupils still visible
	main.studio.rig.frame(ctr, 5.2, yaw, 30.0, 0.0)
	main.creator.pull(1)
	await wait(1.6)
	main.creator.focus_gene = 1
	await wait(1.3)
	await snap("01_eyes_focus_legs")
	main.creator.focus_gene = -1


func _layout() -> void:
	await open_island(1, "53")
	await motion(Vector2(1500, 600))
	await wait(1.0)
	await snap("02_layout_full")
	# legs off: ghosts, hint, clay
	main.creator.pull(1)
	await wait(1.8)
	var ghost: Dictionary = main.hud.ghosts[0] if main.hud.ghosts.size() > 0 else {}
	await motion(Vector2(1180, 640))
	await wait(0.5)
	await snap("02_layout_legs_off")
	await motion(main.hud._bead_pos(2))
	await wait(0.5)
	await snap("03_clay_hover_bead")
	# spend the clay so that one part cannot be afforded
	var c := main.creator
	for g in [1, 0, 2]:
		if c.worn(g):
			c.pull(g)
	await wait(1.6)
	for g in [2, 1, 0]:
		if c.clay_left() >= Tuning.CLAY[g] + 1:
			c.press(g)
			await wait(1.0)
	var pick := -1
	for g in 3:
		if not c.worn(g) and c.can_wear(g) and c.clay_left() < Tuning.CLAY[g]:
			pick = g
	print("unaffordable gene ", pick, " clay left ", c.clay_left())
	if pick >= 0:
		await motion(main.hud._bead_pos(pick))
		await wait(0.5)
		await snap("03_clay_cannot_afford")
		print("hint: ", main.hud.hint)


## A screen point where the picker says "body" and the nearest ball is `ball`; the one lowest on screen of those.
func body_spot(ball: int) -> Vector2:
	var best := Vector2.INF
	for y in range(250, 800, 10):
		for x in range(500, 1500, 10):
			var pk := main.creator.pick(Vector2(x, y))
			if pk.kind == "body" and int(pk.ball) == ball:
				if best == Vector2.INF or y > best.y:
					best = Vector2(x, y)
	return best


func _mould() -> void:
	await open_island(1, "53")
	var c := main.creator
	c.pull(1)
	c.pull(2)
	await wait(1.8)
	await motion(Vector2(1500, 300))
	await wait(0.4)
	await snap("04_mould_before")
	var before := c._want.duplicate()
	var bp := body_spot(1)
	print("belly spot ", bp, " pick ", c.pick(bp).get("kind"), " clay left ", c.clay_left())
	await drag(bp, bp + Vector2(0, -150))
	await wait(1.4)
	await snap("04_mould_up_150px")
	print("balls before ", before, " after ", c._want, " clay left ", c.clay_left(), " hint ", c.last_hint)
	var hp := body_spot(0)
	print("head spot ", hp)
	await drag(hp, hp + Vector2(-110, -150))
	await wait(1.4)
	await snap("04_mould_head_pull")
	var tp := body_spot(3)
	print("tail spot ", tp)
	await drag(tp, tp + Vector2(150, 30))
	await wait(1.4)
	await snap("04_mould_tail_pull")
	print("balls end ", c._want, " clay left ", c.clay_left())


# ----------------------------------------------------------------------------------------------------- the run end

func _run() -> void:
	await open_island(0, "flowtest")
	main.creator.pull(1)
	await wait(1.4)
	main.do_release()
	main.time_scale = 3.0
	var shots := 0
	var gathered_at := -1.0
	var t0 := Time.get_ticks_msec() / 1000.0
	var walk_done := false
	while main.state == Main.S.RUN:
		await frames(1)
		var now := Time.get_ticks_msec() / 1000.0
		if not walk_done and main.run.tick_f > main.rec.ticks * 0.22:
			walk_done = true
			await wait(0.7)
			await snap("06_walk_spacing")
		if gathered_at < 0.0 and main.run._slot_of.size() > 0 and main.run._slot_of.count(-1) < main.run._slot_of.size():
			gathered_at = now
		if gathered_at >= 0.0 and shots == 0 and now - gathered_at > 1.4:
			shots = 1
			await snap("06_gather_a")
		if gathered_at >= 0.0 and shots == 1 and now - gathered_at > 3.0:
			shots = 2
			await snap("06_gather_b")
	await wait(3.0)
	await snap("07_result_win")
	await wait(0.5)


func _lose() -> void:
	await open_island(0, "flowtest")
	await wait(0.5)
	main.do_release()
	main.time_scale = 4.0
	while main.state == Main.S.RUN:
		await frames(1)
	await wait(3.0)
	await snap("07_result_lose")
