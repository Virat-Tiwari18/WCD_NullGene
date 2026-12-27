class_name Main
extends Node3D
## The game as a few states and one function that moves between them: go(state). Each state has an enter and a leave.
## Parameterised by island index (Campaign.ISLANDS), using Game for what the player has done. Stage 1 plays island 0 only.
##
## Public, for tests and for the table / title that come next:
##   start_island(i), go(state), do_release(), toggle_part(gene), do_reshape(), reroll(text), step(dt), settle(seconds), run_until(state)
##   signals: state_changed, released, result_ready, island_won
##   hooks: handlers[state] = {"enter": Callable, "leave": Callable} for states added from outside; on_win Callable.

enum S { TITLE, CREATE, RUN, RESULT, TABLE, ENDING }

signal state_changed(state: int)
signal released(build: Build, looks: Looks, places: Dictionary)
signal result_ready(index: int, rec: RunRecord, why: Explain, win: bool)
signal island_won(index: int, rec: RunRecord, build: Build, looks: Looks)

const SETTINGS := "user://settings.cfg"

@export var autostart := true
var game := Game.new()
var tuning := Tuning.new()
var state := -1
var island_index := 0
var isl: Island
var studio: Studio
var view: IslandView
var creator: Creator
var run: RunView
var layer: CanvasLayer
var hud: Hud
var time_scale := 1.0
var manual_time := false                 # tests drive step() themselves
var species_seed_override := ""
var less_motion := false
var first_run := true
var handlers := {}                       # extra states: {state: {"enter": Callable, "leave": Callable}}
var on_win := Callable()                 # if valid, "Again" after a win calls it instead of returning to the creator

var rec: RunRecord
var why: Explain
var lines: Array[String] = []
var won := false
var build: Build                         # what was released last
var looks: Looks
var places := {}
var balls: Array = []
var runs := 0

var _built_index := -1
var _why_id := -1
var _why_box: Array = [null]
var _focus_next := -1
var _lines_alpha_goal := 0.0
var _quit_prompt := false


func _ready() -> void:
	studio = Studio.new()
	studio.name = "Studio"
	add_child(studio)
	view = IslandView.new()
	view.name = "Island"
	add_child(view)
	creator = Creator.new()
	creator.name = "Creator"
	add_child(creator)
	run = RunView.new()
	run.name = "RunView"
	add_child(run)
	layer = CanvasLayer.new()
	layer.name = "Interface"
	add_child(layer)
	hud = Hud.new()
	layer.add_child(hud)
	creator.rig = studio.rig
	creator.hud = hud
	creator.tuning = tuning
	run.rig = studio.rig
	run.hud = hud
	run.why_getter = ensure_why
	hud.bead_clicked.connect(func(g: int) -> void: toggle_part(g))
	hud.ghost_clicked.connect(func(g: int) -> void: toggle_part(g))
	hud.release_pressed.connect(do_release)
	hud.button_pressed.connect(do_reshape)
	hud.speed_pressed.connect(func() -> void: run.cycle_speed())
	hud.leave_answer.connect(_on_leave_answer)
	creator.released.connect(_on_released)
	run.finished.connect(_on_run_finished)
	_load_settings()
	if autostart:
		start_island.call_deferred(0)


# ------------------------------------------------------------------------------------------------ states

func go(next: int) -> void:
	if state == next:
		return
	var old := state
	_leave(old)
	state = next
	_enter(next)
	state_changed.emit(next)


func _enter(s: int) -> void:
	if handlers.has(s):
		(handlers[s].enter as Callable).call()
		return
	match s:
		S.CREATE: _enter_create()
		S.RUN: _enter_run()
		S.RESULT: _enter_result()


func _leave(s: int) -> void:
	if handlers.has(s):
		(handlers[s].leave as Callable).call()
		return
	match s:
		S.CREATE:
			creator.close()
			hud.prompt = false
		S.RUN:
			pass
		S.RESULT:
			hud.lines = []
			hud.lines_alpha = 0.0
			hud.button = ""
			run.stop()
			view.set_wind(0.0)
			view.set_gaze(0.0, false)


## Arrive on island i: same species, its own clay, the last build or the starter. Goes to CREATE.
func start_island(i: int) -> void:
	i = clampi(i, 0, 4)
	game.island = i
	island_index = i
	isl = Campaign.island(i, tuning)
	if _built_index != i:
		view.build(isl)
		run.clear_outlines()
		_built_index = i
		view.reveal(isl.nest, 5.0)
	if species_seed_override != "":
		game.species_seed = species_seed_override
	elif game.species_seed == "":
		game.species_seed = str(randi() % 9000 + 1000)
	looks = Looks.roll(game.species_seed)
	var b := game.build_for(i)
	balls = []
	if game.last.has(i):
		balls = (game.last[i].balls as Array).duplicate()
		looks.apply_places(game.last[i].places)
	build = b
	if state == S.CREATE:
		_leave(S.CREATE)
		_enter(S.CREATE)
		state_changed.emit(state)
	else:
		go(S.CREATE)


func _enter_create() -> void:
	hud.seed_text = "Seed " + str(Campaign.ISLANDS[island_index].seed)
	hud.lines = []
	hud.lines_alpha = 0.0
	hud.button = ""
	hud.running = false
	var c := Campaign.ISLANDS[island_index]
	var b: Array[Vector4] = []
	for k in 4:
		if balls.size() == 16:
			b.append(Vector4(balls[k * 4], balls[k * 4 + 1], balls[k * 4 + 2], balls[k * 4 + 3]))
	var nest := Vector3(isl.nest.x, IslandView.BLANK_Y, isl.nest.y)
	var yaw := view.best_yaw()
	creator.open(build, looks, int(c.owned), int(c.taken), int(c.clay), nest, Callable(view, "ground"), yaw, b, first_run)
	creator.focus_gene = _focus_next
	_focus_next = -1
	creator.frame_camera(0.0 if runs == 0 else 1.0)
	view.set_wind(0.0)
	if hud.prompt:
		hud.prompt = false


func _enter_run() -> void:
	creator.close()
	hud.show_creator = false
	run.reduced_motion = less_motion
	run.speed_mult = 1
	run.play(isl, rec, view, looks, build)


func _enter_result() -> void:
	why = ensure_why()
	lines = ResultText.lines(rec, why)
	won = rec.home >= Campaign.HEAVY
	hud.lines = lines
	hud.lines_alpha = 0.0
	hud.running = false
	hud.button = "Again" if won else "Reshape"
	_lines_alpha_goal = 1.0
	if first_run:
		first_run = false
	if not won and rec.main_cause() > 0:
		var bit := int(why.culprit.get(rec.main_cause(), 0))
		_focus_next = ResultText.gene_index(bit) if bit != 0 else -1
	result_ready.emit(island_index, rec, why, won)
	if won:
		island_won.emit(island_index, rec, build, looks)


# ------------------------------------------------------------------------------------------------ what the player does

func toggle_part(g: int) -> bool:
	if state != S.CREATE:
		return false
	return creator.toggle(g)


func do_release() -> void:
	if state != S.CREATE:
		return
	creator.release()


func _on_released(b: Build, l: Looks, p: Dictionary) -> void:
	build = b
	looks = l
	places = p
	balls = creator.balls_flat()
	runs += 1
	ensure_why()
	rec = Sim.run(isl, build.species(tuning), tuning, true)
	game.remember(build, looks, places, balls, rec.home)
	_start_why()
	released.emit(b, l, p)
	go(S.RUN)


func _on_run_finished() -> void:
	if state == S.RUN:
		go(S.RESULT)


func do_reshape() -> void:
	if state != S.RESULT:
		return
	if won and on_win.is_valid():
		on_win.call(island_index, rec, build, looks)
		return
	go(S.CREATE)
	_leave_result_cleanup()


func _leave_result_cleanup() -> void:
	pass


func reroll(text: String) -> void:
	game.species_seed = text
	if state == S.CREATE:
		creator.reroll(text)
		looks = creator.looks
		hud.species_name = looks.name


func set_less_motion(on: bool) -> void:
	less_motion = on
	ClayJoin.mode = ClayJoin.Mode.COLLAR if on else ClayJoin.Mode.FULL
	view.calm_motion = on
	run.reduced_motion = on
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("game", "less_motion", on)
	cf.save(SETTINGS)


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		set_less_motion(bool(cf.get_value("game", "less_motion", false)))


func _on_leave_answer(leave: bool) -> void:
	hud.prompt = false
	if leave:
		get_tree().quit()


func _unhandled_key_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	match ev.keycode:
		KEY_ESCAPE:
			if state == S.CREATE:
				hud.prompt = not hud.prompt
		KEY_SPACE:
			if hud.prompt:
				return
			match state:
				S.CREATE: do_release()
				S.RESULT: do_reshape()
		KEY_ENTER, KEY_KP_ENTER:
			match state:
				S.CREATE: do_release()
				S.RESULT: do_reshape()
		KEY_M:
			set_less_motion(not less_motion)
		KEY_N:
			if state == S.CREATE and not first_run:
				reroll(str(randi() % 9000 + 1000))


# ------------------------------------------------------------------------------------------------ the explanation, on a worker

func _start_why() -> void:
	_why_box = [null]
	var starter := int(Campaign.ISLANDS[island_index].starter)
	_why_id = WorkerThreadPool.add_task(_why_job.bind(isl, rec, tuning, starter, _why_box), false, "why")
	why = null


func _why_job(i: Island, r: RunRecord, t: Tuning, starter: int, box: Array) -> void:
	box[0] = Explain.make(i, r, t, starter)


## Blocks until the explanation is ready (usually it long is).
func ensure_why() -> Explain:
	if _why_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_why_id)
		_why_id = -1
		why = _why_box[0]
	return why


# ------------------------------------------------------------------------------------------------ time

func _process(delta: float) -> void:
	if manual_time:
		return
	step(delta * time_scale)
	hud.lines_alpha = move_toward(hud.lines_alpha, _lines_alpha_goal if state == S.RESULT else 0.0, delta * 1.6)


func step(dt: float) -> void:
	if state == S.RUN:
		run.advance(dt)
	if manual_time:
		hud.lines_alpha = _lines_alpha_goal if state == S.RESULT else 0.0


## Tests: let the creator's animations finish.
func settle(seconds := 1.0) -> void:
	var t := 0.0
	while t < seconds:
		creator.step(0.05)
		t += 0.05


## Tests: play on until the state is reached or `limit` seconds of playback have passed.
func run_until(target: int, dt := 0.1, limit := 400.0) -> bool:
	var t := 0.0
	while state != target and t < limit:
		step(dt)
		t += dt
	return state == target
