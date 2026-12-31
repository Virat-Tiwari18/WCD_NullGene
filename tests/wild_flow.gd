extends SceneTree
## The real game without a window, at the places a player passes through: starting again after everybody died, the waits between islands,
## the pad, the keys as printed, and the small memories of the save. Uses its own files, never the player's.
##   godot --headless --path . --script res://tests/wild_flow.gd -- [restart|...]

var _bad := 0


func ok(what: bool, name: String) -> void:
	print("PASS  " if what else "FAIL  ", name)
	if not what: _bad += 1


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var only := OS.get_cmdline_user_args()
	for part: String in ["restart", "window"]:
		if only.is_empty() or part in only: await call("_" + part)
	print("%d fails" % _bad)
	quit(_bad)


func _sim() -> WildSim:
	var plan := RunPlan.make("flowwords")
	var kins: Array[Kin] = [plan.you]
	return WildSim.make(plan.island(0, Tuning.new()), plan.islands[0], kins, plan.hunter, plan.grazer, 4, 10.0)


## Everybody dies, the nest hatches three again, and the line says so.
func _restart() -> void:
	for free: bool in [true, false]:
		var sim := _sim()
		if not free: sim.free_hatch = 0
		for b in sim.pack(): sim._die(b, "bite")
		for i in 120:
			sim.tick(WildSim.Wish.new())
			if sim.over == "gone": break
		ok(sim.over == "gone", "the whole pack is dead (%s)" % sim.over)
		var hud := WildHud.new()                     # not in the tree: nothing to draw, only the lines
		hud.sim = sim
		sim.events.clear()
		hud.say("something older", 3.0)
		hud.say("and another", 3.0)
		ok(sim.again(), "the nest hatches again")
		hud.take(sim.events)
		var now: String = str(hud._now.get("text", ""))
		ok(now.begins_with("Everyone died"), "the line says that everyone died: %s" % now)
		ok((not free) == ("three" in now or "two" in now), "and names the hearts paid (%.0f): %s" % [sim.paid, now])
		ok(not hud._waiting.any(func(q: Dictionary) -> bool: return str(q.text).begins_with("You died")), "nothing about one of you waits behind it")
		hud.free()


## The name on the title follows the window.
func _window() -> void:
	var screen := SubViewport.new()
	screen.size = Vector2i(1920, 1080)
	root.add_child(screen)
	var word := Title._Word.new()
	word.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.add_child(word)
	word.prepare(load("res://assets/fonts/%s.ttf" % Ink.NAME))
	await process_frame
	ok(absf(word.word_rect().get_center().x - 960.0) < 2.0, "in the middle at 1920 x 1080 (%.0f)" % word.word_rect().get_center().x)
	screen.size = Vector2i(1720, 720)
	await process_frame
	await process_frame
	ok(absf(word.word_rect().get_center().x - 860.0) < 2.0, "and after the window is 1720 x 720 (%.0f)" % word.word_rect().get_center().x)
	screen.queue_free()
