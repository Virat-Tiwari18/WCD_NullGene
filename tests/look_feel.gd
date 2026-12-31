extends "res://tests/look_choices.gd"
## A bite, a blow taken and a meal, frame by frame at a quarter speed. Pictures in .local/shots/feel1/, never the player's files.
##   python tools/gpu_run.py --timeout 200 -- res://tests/look_feel.tscn

const DIR := "res://.local/shots/feel1/"
var _wish := WildSim.Wish.new()


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_position(Vector2i.ZERO)
	g = load("res://scenes/wild.tscn").instantiate()
	g.autostart = false
	add_child(g)
	g.settings.fresh = false
	g.settings.asked = true
	g._settings()
	g.brain = func(_s: WildSim) -> WildSim.Wish:
		var w := _wish
		_wish = WildSim.Wish.new()
		return w
	await _island("look")
	var spot := -1
	for i in g.sim.isl.food.size():
		if g.sim.isl.food_kind[i] == 0 and g.sim.isl.side_of(g.sim.isl.food[i]) < 0:
			spot = i
			break
	var bush := g.sim.isl.food[spot]
	var open_at := bush + Vector2(-2.5, 0.0)

	for with in [true, false]:
		await _stage(open_at, open_at + Vector2(0, -2))
		var q: WildSim.Beast = null
		if with:
			q = g.sim._add(WildSim.Role.GRAZER, g.sim.grazer, open_at + Vector2(0.0, -0.75))
			q.yaw = PI * 0.5
			await _wait(0.6)
			q.pos = open_at + Vector2(0.0, -0.75)
		_wish.act = true
		await _film("attack" if with else "snap", 8, 0.065)
		if q: g.sim.beasts.erase(q)

	await _stage(open_at, open_at + Vector2(0, -2))
	var h := g.sim._add(WildSim.Role.HUNTER, g.sim.hunter, open_at + Vector2(1.1, -0.2))
	await _wait(0.5)
	g.sim.leader.hp = g.sim.leader.full
	h.pos = open_at + Vector2(1.0, -0.2)
	g.sim._harm(g.sim.leader, g.sim.leader.full * 0.3, h, "bite")
	g.sim.events.append([WildSim.Ev.BITE, h.id, g.sim.leader.id, false])
	await _film("hurt", 6, 0.08)
	g.sim.beasts.erase(h)

	await _stage(bush + Vector2(-0.6, 0.25), bush)
	g.sim.leader.food = 0.2
	g.sim.food_left[spot] = 3
	await _wait(0.6)
	await _shot_to("eat_prompt")
	_wish.grab = true
	var pace: float = [0.85, 0.7, 0.55, 0.5][g.sim.leader.kin.step(Kin.MOUTH)]
	Engine.time_scale = 0.25
	await _game(pace - 0.02)
	await _film("eat", 8, 0.075)
	get_tree().quit()


## The others stand well off, so that only the ones in the picture are near.
func _stage(at: Vector2, look: Vector2) -> void:
	Engine.time_scale = 1.0
	for b in g.sim.beasts.duplicate():
		if b.role != WildSim.Role.PACK: g.sim.beasts.erase(b)
	await _go(at, look)
	for b in g.sim.beasts:
		if b.role == WildSim.Role.PACK and b != g.sim.leader: b.pos = at + Vector2(-2.0, 1.5)
	g.sim.leader.pos = at
	g.camera.yaw = g.sim.leader.yaw + 0.9          # from the side: a bite is seen along the way
	await _wait(1.2)
	g.camera.yaw = g.sim.leader.yaw + 0.9


func _game(t: float) -> void:
	var left := t
	while left > 0.0:
		await get_tree().process_frame
		left -= minf(get_process_delta_time(), 0.05)


func _film(word: String, frames: int, every: float) -> void:
	Engine.time_scale = 0.25
	var shots: Array[Image] = []
	for i in frames:
		await RenderingServer.frame_post_draw
		shots.append(get_viewport().get_texture().get_image())
		await _game(every)
	Engine.time_scale = 1.0
	for i in frames: shots[i].save_jpg(DIR + "%s_%d.jpg" % [word, i], 0.9)
	print("filmed ", word)


func _shot_to(word: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(DIR + word + ".jpg", 0.9)
