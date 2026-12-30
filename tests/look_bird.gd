extends Node3D
## Windowed capture of the bird (src/run/bird_view.gd) to .local/shots/fun/bird_*.png: its shadow circling and aiming from the
## run camera, the dive, the stuck bird and the carry close up, and the shadow over amber, turquoise and crimson ground.
## Prints the draw calls the bird adds and how often `landed` fired.
##   python tools/gpu_run.py --timeout 180 -- res://tests/look_bird.tscn
const OUT := "res://.local/shots/fun/"
const HEADING := 0.55
const HERD_SCALE := 0.9             # as RunView draws the herd (not used from there: it is being changed)
const PLACES: Array[Vector2] = [Vector2(0.2, 0.3), Vector2(-1.1, -0.5), Vector2(0.9, -1.0), Vector2(-0.6, 1.2), Vector2(2.8, 0.9), Vector2(-3.0, 0.4)]

var studio: Studio
var view: IslandView
var bird: BirdView
var herd: Array[CreatureView] = []
var centre := Vector2.ZERO
var landings := 0


func _ready() -> void:
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	studio = Studio.new()
	add_child(studio)
	view = IslandView.new()
	add_child(view)
	await _run()
	get_tree().quit()


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _snap(name: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + "bird_" + name + ".png"))
	print("saved ", name, "  draw calls ", _draws())


func _draws() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)


func _pose(state: int, k: float, pos: Vector2, heading := HEADING, frames := 10) -> void:
	for _i in frames:
		bird.show_at(1.0 / 60.0, pos, heading, state, k)
		await get_tree().process_frame


func _island(i: int) -> Island:
	var isl := Campaign.island(i, Tuning.new())
	view.build(isl)
	view.reveal_all(0.0)
	return isl


## A spot far inside one biome, on open ground.
func _spot(isl: Island, field: PackedFloat32Array, bog: bool) -> Vector2:
	var best := isl.nest.lerp(isl.goal, 0.5)
	var score := -1e9
	for j in range(4, Island.NZ - 4):
		for i in range(4, Island.NX - 4):
			var p := Vector2(i - Island.HX, j - Island.HZ)
			var s := 0.0
			for dj in range(-2, 3):
				for di in range(-2, 3):
					var n := isl.node_at(p.x + di, p.y + dj)
					s += field[n] + (0.0 if isl.land[n] == 1 else -4.0) - 2.0 * float(isl.rock[n])
					if not bog and isl.bog[n] > 0.02:
						s -= 1.0
			s -= 0.01 * p.length()
			for q in isl.food:
				if p.distance_to(q) < 3.0:
					s -= 20.0
			if s > score:
				score = s
				best = p
	return best


func _make_herd(at: Vector2) -> void:
	for c in herd:
		c.queue_free()
	herd.clear()
	var masks := [3, 7, 11, 1, 35, 19]
	for i in masks.size():
		var v := CreatureView.new()
		add_child(v)
		v.scale = Vector3.ONE * HERD_SCALE
		v.setup(Build.of(masks[i]), Looks.roll("bird%d" % i), CreatureView.Detail.HERD)
		var p: Vector2 = at + PLACES[i]
		v.position = Vector3(p.x, view.ground(p), p.y)
		v.rotation.y = -0.7 * i
		herd.append(v)


## The herd where it was, or run off beyond the shadow, so that the bird is seen.
func _scatter(at: Vector2, out: bool) -> void:
	for i in herd.size():
		var p: Vector2 = at + (Vector2.from_angle(TAU * i / herd.size() + 0.5) * 3.3 if out else PLACES[i])
		herd[i].position = Vector3(p.x, view.ground(p), p.y)


func _far() -> void:
	studio.rig.frame(Vector3(0, 0.2, 0), 40.0, view.best_yaw(), 36.0, 0.0)


func _near(at: Vector2, size: float, up := 1.0, pitch := 22.0, turn := 0.0) -> void:
	studio.rig.frame(Vector3(at.x, view.ground(at) + up, at.y), size, view.best_yaw() + turn, pitch, 0.0)


func _run() -> void:
	var isl := _island(1)
	centre = isl.nest.lerp(isl.goal, 0.5)
	var dry := PackedFloat32Array()
	dry.resize(Island.N)
	for n in Island.N:
		dry[n] = 1.0 - absf(isl.bog[n]) * 6.0 - 0.05 * Vector2(n % Island.NX - Island.HX - centre.x, n / Island.NX - Island.HZ - centre.y).length()
	centre = _spot(isl, dry, false)
	bird = BirdView.new()
	add_child(bird)
	bird.landed.connect(func() -> void: landings += 1)
	bird.setup(view)
	_make_herd(centre)
	await get_tree().create_timer(0.5).timeout

	_far()
	await _frames(4)
	await RenderingServer.frame_post_draw
	var base_draws := _draws()
	await _pose(BirdView.State.CIRCLE, 0.3, centre + Vector2(6.0, -1.5))      # clear of the herd, which would hide it
	await _snap("01_far_circle")
	print("  circle adds ", _draws() - base_draws)
	await _pose(BirdView.State.AIM, 0.1, centre)
	await _snap("02_far_aim_01")
	print("  aim adds ", _draws() - base_draws)
	await _pose(BirdView.State.AIM, 0.5, centre)
	await _snap("03_far_aim_05")
	await _pose(BirdView.State.AIM, 0.95, centre)
	await _snap("04_far_aim_095")
	_scatter(centre, true)
	await _pose(BirdView.State.DIVE, 0.6, centre)
	await _snap("05_far_dive")
	await _pose(BirdView.State.DIVE, 1.0, centre, HEADING, 2)
	await _pose(BirdView.State.STUCK, 0.4, centre)
	await _snap("06_far_stuck")
	print("  stuck adds ", _draws() - base_draws, ", landed ", landings, " (want 1)")
	await _pose(BirdView.State.CARRY, 0.35, centre)
	await _snap("07_far_carry")
	await _pose(BirdView.State.AWAY, 0.0, centre)
	await _snap("08_far_away")
	print("  away adds ", _draws() - base_draws)

	_scatter(centre, false)
	_near(centre, 11.0, 0.8, 30.0)
	await _pose(BirdView.State.AIM, 0.5, centre)
	await _snap("10_close_aim_05")
	await _pose(BirdView.State.AIM, 0.95, centre)
	await _snap("11_close_aim_095")
	_scatter(centre, true)
	_near(centre, 17.0, 3.0, 18.0)
	await _pose(BirdView.State.DIVE, 0.7, centre)
	await _snap("12_close_dive_07")
	_near(centre, 8.0, 1.0, 20.0)
	await _pose(BirdView.State.DIVE, 1.0, centre, HEADING, 4)
	await _snap("13_close_hit")
	await _pose(BirdView.State.STUCK, 0.4, centre, HEADING, 40)
	await _snap("14_close_stuck_04")
	_near(centre, 8.0, 1.0, 16.0, 75.0)
	await _pose(BirdView.State.STUCK, 0.4, centre, HEADING, 13)
	await _snap("15_close_stuck_side")
	_near(centre, 12.0, 2.0, 18.0)
	await _pose(BirdView.State.STUCK, 0.85, centre)
	await _snap("16_close_popped")
	await _pose(BirdView.State.AWAY, 0.0, centre)
	await _pose(BirdView.State.DIVE, 1.0, centre, HEADING, 3)
	var victim := herd[0]
	var home := victim.transform
	for shot: Array in [["17_close_grab", 0.05], ["18_close_carry_03", 0.3], ["19_close_carry_06", 0.6]]:
		_near(centre, 11.0, 2.2, 16.0, 40.0)
		for _i in 14:
			bird.show_at(1.0 / 60.0, centre, HEADING, BirdView.State.CARRY, shot[1])
			var c := bird.claws()
			victim.global_transform = Transform3D(c.basis.scaled(Vector3.ONE * HERD_SCALE), c.origin)
			await get_tree().process_frame
		await _snap(shot[0])
	victim.transform = home
	print("landed ", landings, " (want 3)")

	# the face, very close
	bird.hide_now()
	await _pose(BirdView.State.CARRY, 0.28, centre)
	var at := bird.claws().origin + Vector3(0, 1.6, 0)
	studio.rig.frame(at, 4.2, rad_to_deg(atan2(cos(HEADING), sin(HEADING))) - 30.0, 10.0, 0.0)
	await _snap("20_face")

	# the shadow alone, nothing standing in it
	bird.hide_now()
	for c in herd:
		c.visible = false
	for shot: Array in [["21_bare_circle", BirdView.State.CIRCLE, 0.5], ["22_bare_aim_03", BirdView.State.AIM, 0.3], ["23_bare_aim_06", BirdView.State.AIM, 0.6], ["24_bare_aim_10", BirdView.State.AIM, 1.0]]:
		_near(centre, 8.0, 0.0, 70.0)
		await _pose(shot[1], shot[2], centre)
		await _snap(shot[0])
	_far()
	await _pose(BirdView.State.CIRCLE, 0.5, centre)
	await _snap("25_bare_far_circle")
	await _pose(BirdView.State.AIM, 0.6, centre)
	await _snap("26_bare_far_aim_06")
	for c in herd:
		c.visible = true

	# over amber
	bird.hide_now()
	isl = _island(1)
	var p := _spot(isl, isl.bog, true)
	bird.setup(view)
	_make_herd(p)
	await get_tree().create_timer(0.3).timeout
	_far()
	await _pose(BirdView.State.AIM, 0.5, p)
	await _snap("30_bog_aim_05")
	await _pose(BirdView.State.AIM, 0.95, p)
	await _snap("31_bog_aim_095")
	_near(p, 10.0, 0.5, 34.0)
	await _snap("32_bog_close")

	# over crimson
	bird.hide_now()
	isl = _island(2)
	p = _spot(isl, isl.w_ash, false)
	_make_herd(p)
	await get_tree().create_timer(0.3).timeout
	_far()
	await _pose(BirdView.State.CIRCLE, 0.5, p + Vector2(-4.5, 2.0))
	await _snap("33_crimson_circle")
	await _pose(BirdView.State.AIM, 0.1, p)
	await _snap("34_crimson_aim_01")
	await _pose(BirdView.State.AIM, 0.95, p)
	await _snap("35_crimson_aim_095")

	# over turquoise
	bird.hide_now()
	isl = _island(0)
	p = _spot(isl, isl.w_wind, false)
	_make_herd(p)
	await get_tree().create_timer(0.3).timeout
	_far()
	await _pose(BirdView.State.AIM, 0.1, p)
	await _snap("36_green_aim_01")
	await _pose(BirdView.State.AIM, 0.6, p)
	await _snap("37_green_aim_06")

	# less motion: every state once, plain
	bird.setup(view, true)
	for state: int in [BirdView.State.CIRCLE, BirdView.State.AIM, BirdView.State.DIVE, BirdView.State.STUCK, BirdView.State.CARRY, BirdView.State.AWAY]:
		for k in 11:
			bird.show_at(1.0 / 30.0, p, HEADING, state, k / 10.0)
			await get_tree().process_frame
		bird.claws()
	bird.hide_now()
	print("done")
