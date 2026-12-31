extends SceneTree
## Switching "New player help" with a run under way: the title still says Continue, nothing of the run or of easy mode changes,
## and a save from before runs had a length of their own still loads. Uses its own files, never the player's.
##   godot --headless --path . --script res://tests/help_switch.gd

const FILES: Array[String] = ["user://test_help_a.json", "user://test_help_b.json"]
var _bad := 0


func ok(what: bool, name: String) -> void:
	print("PASS  " if what else "FAIL  ", name)
	if not what: _bad += 1


func _clear() -> void:
	for p in FILES + ["user://settings_test.cfg"]:
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)


func _initialize() -> void:
	_run()


func _run() -> void:
	_clear()
	await process_frame
	var g: WildGame = (load("res://scenes/wild.tscn") as PackedScene).instantiate()
	g.autostart = false
	root.add_child(g)
	await process_frame
	g.save_files = FILES
	g.save = WildSave.new(FILES[0])
	var plan := RunPlan.make("helpswitch")
	var line: Array[Kin] = [plan.you]
	g.save.keep(plan.seed_text, 2, line, plan.hunter, plan.grazer, 2.0, 0, plan.order, plan.length)
	g.settings.set_value("gentle", true)
	var seen: Array = []
	for on: bool in [true, false, true, false]:
		g.settings.set_value("fresh", on)
		g.to_title()
		await process_frame
		var says: String = g.title._main.text
		ok(says == "Continue", "help %s: the title says Continue (%s)" % ["on" if on else "off", says])
		ok(g.save.path == FILES[0] and str(g.save.run.seed) == "helpswitch" and int(g.save.run.at) == 2 and int(g.save.run.islands) == plan.length, "the run is the same one")
		ok(g.settings.gentle, "easy mode chosen by hand stays")
		seen.append(says)
	# a start of the game with the help switched over finds the run again
	g.settings.set_value("fresh", true)
	g._started = false
	g.save = WildSave.new(FILES[0])
	g.to_title()
	await process_frame
	ok(g.save.has_run() and g.title._main.text == "Continue", "after a restart the run is found, although the other file is wanted")
	# an old file: no length
	var old := WildSave.new(FILES[0])
	old.run.erase("islands")
	old.write()
	var again := WildSave.new(FILES[0])
	ok(again.has_run() and not again.run.has("islands"), "a save without a length still loads")
	g.save = again
	g.flights = false
	g.resume()
	ok(g.plan.length == 5 and g.at == 2, "and counts as the long journey (%d islands, island %d)" % [g.plan.length, g.at + 1])
	g.to_title()
	await process_frame
	_clear()
	print("%d fails" % _bad)
	quit(_bad)
