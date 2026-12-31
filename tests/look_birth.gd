extends Node
## From the title over the bare body and the turning planet to the first island, with an animal on many legs.
##   python tools/gpu_run.py --timeout 200 -- res://tests/look_birth.tscn
const OUT := "res://.local/shots/hands2/"

var game: WildGame
var t0 := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	game = WildGame.new()
	game.autostart = false
	add_child(game)
	await _wait(0.5)
	game.save = WildSave.new("")
	game.save.practised = true
	game.settings.fresh = OS.get_cmdline_user_args().has("--fresh")
	game.to_title()
	await _wait(3.0)
	await _shot("01_title")
	game._word = "handson5"
	game._journey()
	await _wait(1.5)
	await _shot("02_bare")
	var sh := game.shaper
	print("state ", WildGame.S.keys()[game.state], ", plan ", sh.kin.design.plan, ", null ", Kin.FAMILIES[sh.kin.null_gene])
	for f: int in [Kin.EYES, Kin.MOUTH]: if f != sh.kin.null_gene: sh.add_part(f)
	if sh.kin.null_gene != Kin.LEGS: for u: float in [0.85, 0.5, 0.15]: sh.add_part(Kin.LEGS, u, sh.kin.design.local_dir(u, Vector3(0.8, -0.5, 0.0)))
	sh.paint(0, 5)
	sh.paint(2, 1)
	sh.paint(1, 10)
	await _wait(4.5)
	await _shot("03_made")
	sh.finish(0)
	await _wait(1.0)
	for k in 6:
		await _wait(0.55)
		await _shot("04_planet_%d" % k)
	var t := 0.0
	while game.state != WildGame.S.PLAY and t < 60.0:
		await _wait(0.25)
		t += 0.25
	await _wait(1.0)
	if game.camera.arriving(): game.camera.hurry()
	await _wait(3.0)
	await _shot("05_island")
	var w := WildSim.Wish.new()
	game.input.enabled = false
	game.brain = func(_s: WildSim) -> WildSim.Wish: return w
	var go := (game.sim.isl.goal - game.sim.leader.pos).normalized()
	w.move = go.rotated(0.5)
	await _wait(0.8)
	for k in 4:
		await _wait(0.13)
		await _shot("06_walk_%d" % k)
	print("leader has ", game.sim.leader.kin.design.of_family(Kin.LEGS).size(), " pairs of legs, line ", game.line.size(), ", generation ", game.line[0].generation, ", save ", game.save.run.keys())
	get_tree().quit()


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path(OUT + n + ".jpg"), 0.9)
