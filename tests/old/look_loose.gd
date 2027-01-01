extends Node
## The table after the ending with 0, 1, 5 and 12 pebbles, the dashed slot hovered, the seed line open, and a loose island in the
## creator, to .local/shots/loose/ (not tracked).
##   python tools/gpu_run.py --timeout 180 -- res://tests/old/look_loose.tscn
## It drives the real main.tscn with its own save and settings files and never touches the player's.
const OUT := "res://.local/shots/loose/"
const SAVE := "user://look_loose_save.json"
const CFG := "user://look_loose_settings.cfg"
const WORDS := ["fern 412", "moss", "borro", "53", "hello", "café", "1", "zebra", "clay 7", "tuba", "reed-9", "north"]
var main: Main
var saved := 0


func _ready() -> void:
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for p in [SAVE, CFG]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	await _game()
	print("CAPTURE done, %d images" % saved)
	for p in [SAVE, CFG]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	get_tree().quit()


func frames(n := 3) -> void:
	for _i in n:
		await get_tree().process_frame


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func snap(name: String) -> void:
	await frames(4)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	saved += 1
	print("saved ", name, " ", img.get_size())


func motion(p: Vector2) -> void:
	main.hud.test_mouse = p
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	get_viewport().push_input(ev, true)
	await frames(2)


func screen_of(world: Vector3) -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(world)


## n pebbles, each a different word with the pressures of its own dials, a winning species standing on it.
func pebbles(n: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k in n:
		var word: String = WORDS[k % WORDS.size()] + ("" if k < WORDS.size() else " %d" % k)
		var row := Loose.row_from(word, 0, 3, [8, 10])
		var mask: int = [1, 3, 10, 35, 9, 7, 12, 33, 5, 18, 2, 6][k % 12]
		var b := Build.of(mask, Vector3i(k % 3 - 1, 0, (k / 3) % 3 - 1))
		out.append({"seed": word, "row": row, "name": Looks.roll("sp%d" % k).name, "species_seed": "sp%d" % k, "key": b.key(), "balls": [], "clay": b.clay()})
	return out


func table_with(n: int, name: String) -> void:
	main.game.pebbles = pebbles(n)
	main._enter_table()
	await wait(1.4)
	await motion(Vector2(40, 40))
	await snap(name)


func _game() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.save_path = SAVE
	main.settings_path = CFG
	main.species_seed_override = "capture"
	main.fullscreen_apply = false
	add_child(main)
	await frames(3)
	var g := main.game
	g.done = 5
	g.ended = true
	g.final = {"seed": "capture", "name": "Bobble"}
	for k in 5:
		g.made.append({"seed": "m%d" % k, "name": Looks.roll("m%d" % k).name, "key": Build.of([1, 3, 10, 11, 35][k]).key(), "balls": [], "places": {}, "island": k, "home": 9})
	main.go(Main.S.TABLE)
	await wait(2.0)
	await table_with(0, "01_pebbles_0")
	await table_with(1, "02_pebbles_1")
	await table_with(5, "03_pebbles_5")
	await table_with(12, "04_pebbles_12")
	await table_with(5, "05_hover_check")
	var t := main.table
	var slot := TableView.slot_point(t._slot_index())
	await motion(screen_of(t.to_global(Vector3(slot.x, 0.0, slot.y))))
	await wait(0.6)
	await snap("05_hover_slot")
	var pb := TableView.slot_point(1)
	await motion(screen_of(t.to_global(Vector3(pb.x, TableShape.PEBBLE_H, pb.y))))
	await wait(0.6)
	await snap("06_hover_pebble")
	await motion(Vector2(40, 40))
	t.open_seed_line("fern 412")
	await wait(0.8)
	await snap("07_seed_line")
	t.close_seed_line()
	await wait(0.4)
	# a loose island in the creator
	main.start_loose(Loose.solve_now("fern 412"))
	await wait(3.0)
	await snap("08_creator_loose")
	main.queue_free()
	await frames(5)
