class_name Main
extends Node3D
## The whole game as a few states and one function that moves between them: go(state). Each state has an enter and a leave.
##   TITLE -> CREATE -> RUN -> RESULT -> (won, "Take it home") TABLE -> CREATE ...; after the fifth TABLE -> ENDING -> TABLE.
## Everything about an island comes from Campaign.at(i): ISLANDS[i], or the loose island's row for 5. Game holds what the player has done; Save writes it.
##
## Public, for tests: start_island(i, arrive), start_loose(row), go(state), do_release(), toggle_part(gene), do_reshape(), reroll(text), whistle(place),
##   hold(on), step(dt), settle(seconds), run_until(state), settings, table, title, ending, natives.
## Signals: state_changed, released, result_ready, island_won.
## Hooks: handlers[state] = {"enter": Callable, "leave": Callable} for states added from outside; on_win Callable.
## Tests that drive the scene themselves set autostart = false; then nothing is saved or read unless save_path / settings_path are set.

enum S { TITLE, CREATE, RUN, RESULT, TABLE, ENDING }

signal state_changed(state: int)
signal released(build: Build, looks: Looks, places: Dictionary)
signal result_ready(index: int, rec: RunRecord, why: Explain, win: bool)
signal island_won(index: int, rec: RunRecord, build: Build, looks: Looks)

const DEFAULT_SAVE := "user://save.json"
const DEFAULT_SETTINGS := "user://settings.cfg"
const CHOOSE_FIRST := "Click the one that carries on."
const CHOOSE_AFTER := "The next ones take after this one."
const LINK_NEAR := "Choose who carries on"
const LINK_FAR := "Whole island"
const RESULT_KEYS_MS := 1200             # Space and Enter do nothing for this long after the result comes up (the mouse works at once)

@export var autostart := true
var fullscreen_apply := true            # false when a test scene shares the window
var save_path := DEFAULT_SAVE
var settings_path := DEFAULT_SETTINGS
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
var settings: Settings
var table: TableView
var title: Title
var ending: Ending
var natives: Natives
var natives_on := true
var fossil: FossilView                   # the fossil of the island that is built, until it is dug up
var old_skin: FossilView                 # the second thing buried there, the same way
var time_scale := 1.0
var manual_time := false                 # tests drive step() themselves
var species_seed_override := ""
var less_motion := false
var first_run := true
var handlers := {}                       # extra states: {state: {"enter": Callable, "leave": Callable}}
var on_win := Callable()                 # if valid, "Take it home" calls it instead of going to the table

var rec: RunRecord
var why: Explain
var lines: Array[String] = []
var won := false
var build: Build                         # what was released last
var looks: Looks
var places := {}
var balls: Array = []
var runs := 0
var gift := 0                            # the part mask that came home with the last new piece

var _built_index := -1
var _built_loose := ""                   # word and attempt of the loose island that is built
var _search: Loose.Search                # a loose island being worked out
var _pebble_fresh := -1                  # pebble that comes down as the table opens
var _why_id := -1
var _why_box: Array = [null]
var _lines_alpha_goal := 0.0
var _epoch := 0                          # every go() makes a new one; late callbacks compare it before they act
var _fading := false
var _cut_camera := false
var _arrive_gene := -1
var _dug := 0                            # a bit for each thing dug up in the run that is playing or has just ended (see Fossils)
var _table_fresh := -1                   # island whose piece is set in as the table opens
var live: Live                           # the beats of the island and the orders given in this run
var held := false                        # the herd is held still
var _whistle := Whistle.new()            # orders being worked into the run
var _lead := 2                           # ticks ahead of the playback an order is meant for, at normal speed
var _sent := 0                           # how many of the orders the record that plays knows
var _why_rec: RunRecord                  # what the explanation was made for
var _quiet := 0.0                        # seconds since the last order
var _aim: AimRing                        # follows the cursor over the land while the herd can be led
var _called: AimRing                     # stays where the herd was called, until somebody is there
var _called_t := -1.0
var _result_ms := 0                      # when the result came up (real time): Space and Enter wait a moment
var _shot := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var shot_at := args.find("--shot")
	if shot_at >= 0 and shot_at + 1 < args.size():
		_shot = args[shot_at + 1]
		save_path = "user://shot_save.json"
		settings_path = "user://shot_settings.cfg"
		for p in [save_path, settings_path]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(p)
	if not autostart:
		if save_path == DEFAULT_SAVE:
			save_path = ""
		if settings_path == DEFAULT_SETTINGS:
			settings_path = "user://settings_test.cfg"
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
	settings = Settings.new(settings_path)
	settings.name = "Settings"
	settings.apply_display = fullscreen_apply and autostart and _shot == ""
	add_child(settings)
	creator.rig = studio.rig
	creator.hud = hud
	creator.tuning = tuning
	run.rig = studio.rig
	run.hud = hud
	run.why_getter = peek_why
	hud.bead_clicked.connect(func(g: int) -> void: toggle_part(g))
	hud.ghost_clicked.connect(func(g: int) -> void: toggle_part(g))
	hud.release_pressed.connect(do_release)
	hud.button_pressed.connect(do_reshape)
	hud.speed_pressed.connect(func() -> void: run.cycle_speed())
	hud.skip_pressed.connect(skip_run)
	hud.hold_changed.connect(hold)
	hud.pick_animal = Callable(run, "pick_animal")
	hud.animal_clicked.connect(_on_animal_clicked)
	hud.link_pressed.connect(_on_link)
	hud.leave_answer.connect(_on_leave_answer)
	creator.released.connect(_on_released)
	run.finished.connect(_on_run_finished)
	run.fossil_found.connect(_on_fossil_found)
	run.gathered.connect(_on_gathered)
	run.first_death.connect(func(_c: int, _w: int) -> void: Sfx.duck(-6.0, 1.2))
	run.lifted.connect(func() -> void:
		Sfx.duck(-6.0, 1.2))
	settings.changed.connect(_on_setting)
	settings.title_requested.connect(_to_title)
	settings.opened.connect(func() -> void: if title: title.input_enabled = false)          # Esc is for the page, not for the title behind it
	settings.closed.connect(func() -> void: if title: title.input_enabled = true)
	settings.table_requested.connect(_to_table)
	_load_game()
	set_less_motion(settings.less_motion)
	Sfx.set_levels(settings.sound, settings.music)
	Sfx.level("amb_table", -24.0, 0.0)
	Sfx.level("music_table", -16.0, 0.0)
	if autostart:
		go(S.TITLE)
		if _shot != "":
			_take_shots.call_deferred()


func _load_game() -> void:
	if save_path != "":
		var g := Save.new(save_path).load_game()
		if g != null:
			game = g
			if not game.loose_row.is_empty():
				Campaign.loose = game.loose_row
	first_run = game.made.is_empty() and game.done == 0


func _save() -> void:
	if save_path != "":
		Save.new(save_path).write(game)


func _has_save() -> bool:
	return save_path != "" and FileAccess.file_exists(save_path)


# ------------------------------------------------------------------------------------------------ states

func go(next: int) -> void:
	if state == next:
		return
	var old := state
	_epoch += 1
	_leave(old, next)
	state = next
	_enter(next)
	state_changed.emit(next)


func _enter(s: int) -> void:
	if handlers.has(s):
		(handlers[s].enter as Callable).call()
		return
	match s:
		S.TITLE: _enter_title()
		S.CREATE: _enter_create()
		S.RUN: _enter_run()
		S.RESULT: _enter_result()
		S.TABLE: _enter_table()
		S.ENDING: _enter_ending()


func _leave(s: int, next := -1) -> void:
	if handlers.has(s):
		(handlers[s].leave as Callable).call()
		return
	match s:
		S.TITLE:
			_free_title()
		S.CREATE:
			run.end_gather()
			creator.close()
			hud.prompt = false
		S.RUN:
			_stop_leading()
			if next != S.RESULT:
				_clear_called()
				run.stop()
				view.set_wind(0.0)
				view.set_gaze(0.0, false)
		S.RESULT:
			_clear_called()
			hud.link = ""
			hud.lines = []
			hud.lines_alpha = 0.0
			hud.button = ""
			run.stop()
			view.set_wind(0.0)
			view.set_gaze(0.0, false)
		S.TABLE:
			_cancel_search()
			if table:
				table.input_enabled = false
				table.close_seed_line()
				table.say("")
				table.hide_gift()
				table.clear_residents()
		S.ENDING:
			_free_ending()


## Island view, run and creator are shown in the island states, the table in TABLE and ENDING, none of them on the title.
func _show_world(island_mode: bool, table_mode: bool) -> void:
	view.visible = island_mode
	run.visible = island_mode
	creator.visible = island_mode
	if natives:
		natives.visible = island_mode
	for f in _in_ground():
		if f.dug and not island_mode:
			f.queue_free()                   # a dig that is still going on is over
		f.visible = island_mode
	if table:
		table.visible = table_mode
		table.input_enabled = false
	studio.rig.locked = not island_mode
	studio.small_things(table_mode)


func _clear_hud() -> void:
	hud.clear_note()
	hud.seed_text = ""
	hud.lines = []
	hud.link = ""
	hud.lines_alpha = 0.0
	hud.button = ""
	hud.running = false
	hud.show_hold = false
	hud.show_creator = false
	hud.hint = ""


## A short cover of paper while the views swap. `mid` runs when the screen is covered, unless the state has changed since.
func _fade(mid: Callable, total := 0.7) -> void:
	if less_motion:
		total = 0.25
	var ep := _epoch
	_fading = true
	PaperFade.run(self, func() -> void:
		if ep == _epoch and is_inside_tree():
			mid.call(), total)
	get_tree().create_timer(total).timeout.connect(func() -> void: _fading = false)


func _wait(seconds: float, ep: int) -> bool:
	if seconds > 0.0:
		await get_tree().create_timer(seconds).timeout
	return ep == _epoch and is_inside_tree()


# ------------------------------------------------------------------------------------------------ title

func _enter_title() -> void:
	_show_world(false, false)
	_clear_hud()
	if game.species_seed == "":
		game.species_seed = species_seed_override if species_seed_override != "" else str(randi() % 9000 + 1000)
	_free_title()
	title = Title.new()
	title.name = "Title"
	add_child(title)
	title.less_motion = less_motion
	title.setup(studio.rig, Looks.roll(game.species_seed), _has_save())
	title.begin()
	title.started.connect(_on_title_started)
	title.settings_requested.connect(_open_settings)
	title.quit_requested.connect(func() -> void: get_tree().quit())
	title.start_over.connect(_start_over)
	Sfx.level("music_table", -16.0)


func _free_title() -> void:
	if title and is_instance_valid(title):
		title.queue_free()
	title = null


func _on_title_started() -> void:
	if state != S.TITLE:
		return
	if game.done >= 1:
		_fade(func() -> void: go(S.TABLE), 0.9)
	else:
		_cut_camera = true
		_fade(func() -> void: start_island(mini(game.done, 4)), 0.9)


func _start_over() -> void:
	if save_path != "":
		if FileAccess.file_exists(save_path):
			DirAccess.remove_absolute(save_path)
	_cancel_search()
	game = Game.new()
	Campaign.loose = {}
	_built_index = -1
	_built_loose = ""
	run.speed_mult = 1
	runs = 0
	first_run = true
	won = false
	rec = null
	if table:
		table.build(0)
		table.set_ending_ball({})
		table.round_back()
	if natives:
		natives.queue_free()
		natives = null
	_clear_fossils()
	if state == S.TITLE:
		_enter_title()
	else:
		go(S.TITLE)


func _to_title() -> void:
	_keep_draft()
	_save()
	if state == S.TITLE:
		return
	_fading = false
	go(S.TITLE)


## Is there a table to go back to from here: on an island, with at least one piece set in.
func can_go_to_table() -> bool:
	return game.done > 0 and state in [S.CREATE, S.RUN, S.RESULT]


## From an island back to the table, to look round or to play another piece. What was shaped here waits here.
func _to_table() -> void:
	if not can_go_to_table() or _fading:
		return
	_keep_draft()
	if state == S.RESULT:
		_carry_on()
	_save()
	_fade(func() -> void: go(S.TABLE), 0.7)


## Leaving the creator without a release: the body that is on the nest is kept for the next visit.
func _keep_draft() -> void:
	if state == S.CREATE and creator.active:
		game.keep_draft(creator.build, creator.places(), creator.balls_flat())


## The window is closed in the middle of shaping: the same.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and held:
		hold(false)                          # the key is let go somewhere else
	if what == NOTIFICATION_WM_CLOSE_REQUEST and state == S.CREATE:
		_keep_draft()
		_save()


# ------------------------------------------------------------------------------------------------ islands

## Arrive on island i: same species, its own clay, the last build or the starter. Goes to CREATE.
## `arrive`: coming from the table to a fresh island: the part that came home last is pressed on while the player watches.
func start_island(i: int, arrive := false) -> void:
	i = clampi(i, 0, Loose.INDEX)
	game.island = i
	island_index = i
	isl = Campaign.island(i, tuning)
	if species_seed_override != "":
		game.species_seed = species_seed_override
	elif game.species_seed == "":
		game.species_seed = str(randi() % 9000 + 1000)
	looks = Looks.roll(game.species_seed)
	var loose_key := "%s:%d" % [isl.seed_text, int(Campaign.at(i).get("attempt", 0))] if i == Loose.INDEX else ""
	if _built_index != i or _built_loose != loose_key:
		view.build(isl)
		run.clear_mounds()
		_built_index = i
		_built_loose = loose_key
		view.reveal(isl.nest, 5.0)
		_make_natives()
		_make_fossils()
		if i < game.done:
			for f in _in_ground():
				view.reveal(f.pos, 4.0)       # they have been here: the table said something is still buried, so show where
	var b := game.build_for(i)
	balls = []
	if game.last.has(i):
		balls = (game.last[i].balls as Array).duplicate()
		looks.apply_places(game.last[i].places)
	else:
		looks.apply_places(game.latest_places(game.species_seed))      # no build here yet: the same species, its form starts again
		var carried := game.latest_balls(game.species_seed)           # and its moulded body too, squeezed to the size of the starter that waits here
		if carried.size() == 16:
			var four: Array = []
			for k in 4:
				four.append(Vector4(carried[k * 4], carried[k * 4 + 1], carried[k * 4 + 2], carried[k * 4 + 3]))
			var fitted := Creator.fit_form(four, b.form)
			if fitted.size() == 4:
				for v in fitted:
					balls.append_array([v.x, v.y, v.z, v.w])
	_arrive_gene = -1
	if arrive and i > 0 and i < Loose.INDEX and not game.last.has(i):
		var brings := int(Campaign.ISLANDS[i - 1].brings)
		if brings & b.mask != 0 and brings & Campaign.wearable(i) != 0:
			b = Build.of(b.mask & ~brings, b.form, b.size)
			_arrive_gene = ResultText.gene_index(brings)
	build = b
	if state == S.CREATE:
		_leave(S.CREATE)
		_enter(S.CREATE)
		state_changed.emit(state)
	else:
		go(S.CREATE)


## Go to the loose island of `row` (see Loose.entry). `from` is a pebble to play again: its build and species are put on.
func start_loose(row: Dictionary, from := {}) -> void:
	game.set_loose(row)
	if not from.is_empty():
		game.last[Loose.INDEX] = {"key": str(from.key), "balls": (from.balls as Array).duplicate(), "places": (from.get("places", {}) as Dictionary).duplicate(true)}
		if str(from.get("species_seed", "")) != "":
			game.species_seed = str(from.species_seed)
	start_island(Loose.INDEX)


func _make_natives() -> void:
	if natives:
		natives.queue_free()
		natives = null
	if not natives_on:
		return
	natives = Natives.new()
	natives.name = "Natives"
	add_child(natives)
	natives.setup(view, isl, looks, tuning, Campaign.at(island_index).natives)
	natives.start()


## What still lies in the ground here, or is coming up.
func _in_ground() -> Array[FossilView]:
	var out: Array[FossilView] = []
	if is_instance_valid(fossil):
		out.append(fossil)
	if is_instance_valid(old_skin):
		out.append(old_skin)
	return out


func _clear_fossils() -> void:
	for f in _in_ground():
		f.queue_free()
	fossil = null
	old_skin = null


## What a campaign island still hides: the part, and once the island is won the old skin. Each lies there until a creature touches it.
func _make_fossils() -> void:
	_clear_fossils()
	if island_index < Loose.INDEX and not game.has_fossil(Fossils.bit(island_index, 1)):
		FossilView.make(FossilView.SKIN + island_index)      # made now, while the island is built, not in the moment of the win
	fossil = _bury(0)
	old_skin = _bury(1)


func _bury(spot: int) -> FossilView:
	if island_index >= Loose.INDEX or game.has_fossil(Fossils.bit(island_index, spot)) or isl.fossils.size() <= spot:
		return null
	if spot == 1 and island_index >= game.done:
		return null                          # a first herd walks over it by chance, and would learn less from its own end
	var f := FossilView.new()
	f.name = ["Fossil", "OldSkin"][spot]
	add_child(f)
	f.setup(view, isl, island_index, spot)
	return f


## A creature reached a fossil. It is kept at once, so closing the game cannot lose it.
func _on_fossil_found(_who: int, spot: int) -> void:
	var find := Fossils.bit(island_index, spot)
	if not game.dig(find):
		return
	_dug |= 1 << find
	_clear_called()                      # the call has done its work, and the fossil has a ring of its own
	_save()
	var say: Array[String] = [Fossils.line(find)]
	if spot == 0 and Fossils.found_all(game.fossils):
		say.append("All five parts found. You also get wing fins.")
	hud.say_note(say)


func _enter_create() -> void:
	_show_world(true, false)
	studio.close_up()                       # seen from close: eye stalks and lids are small casters too
	Sfx.level("music_table", -16.0)
	hud.seed_text = "Seed " + str(Campaign.at(island_index).seed)
	hud.lines = []
	hud.lines_alpha = 0.0
	hud.button = ""
	hud.running = false
	hud.show_hold = false
	var c := Campaign.at(island_index)
	var b: Array[Vector4] = []
	for k in 4:
		if balls.size() == 16:
			b.append(Vector4(balls[k * 4], balls[k * 4 + 1], balls[k * 4 + 2], balls[k * 4 + 3]))
	var nest := Vector3(isl.nest.x, IslandView.BLANK_Y, isl.nest.y)
	var yaw := view.best_yaw()
	creator.fossils = game.fossils
	creator.generation = game.generation
	creator.skip = Traits.absent(c)
	creator.open(build, looks, int(c.owned), int(c.taken), int(c.clay), nest, Callable(view, "ground"), yaw, b, first_run)
	creator.focus_gene = _focus_next
	_focus_next = -1
	creator.frame_camera(0.0 if (runs == 0 or _cut_camera) else 1.0)
	_cut_camera = false
	view.set_wind(0.0)
	if hud.prompt:
		hud.prompt = false
	if _arrive_gene >= 0:
		var g := _arrive_gene
		_arrive_gene = -1
		var ep := _epoch
		if await _wait(0.9, ep) and creator.active:
			creator.press(g)


var _focus_next := -1


func _enter_run() -> void:
	studio.small_things(false)
	creator.close()
	hud.show_creator = false
	run.reduced_motion = less_motion
	_dug = 0
	_clear_called()
	run.fossil = fossil if is_instance_valid(fossil) and not fossil.dug else null
	run.old_skin = old_skin if is_instance_valid(old_skin) and not old_skin.dug else null
	_whistle = Whistle.new()
	held = false
	_sent = 0
	_lead = 2
	_quiet = 0.0
	run.play(isl, rec, view, looks, build, balls, game.generation)
	hud.show_hold = true
	hud.held = false
	_ensure_rings()
	_aim.pulse = not less_motion
	if game.done == 0 and runs <= 2:
		hud.say_note(["Click the land to lead them.", "Hold Space to hold them still."] as Array[String], 5.0)
	Sfx.level("music_table", -26.0)


func _enter_result() -> void:
	_result_ms = Time.get_ticks_msec()
	why = ensure_why()
	lines = ResultText.lines(rec, why, _dug)
	hud.clear_note()
	won = rec.home >= Campaign.HEAVY
	game.remember(build, looks, places, balls, rec.home)
	if won and island_index == game.done and game.done < 5:
		gift = game.win()
		_table_fresh = island_index
	elif won and island_index == Loose.INDEX:
		_pebble_fresh = game.add_pebble(_pebble_entry())
	if won:
		if not is_instance_valid(old_skin):
			old_skin = _bury(1)
		view.reveal_all(2.5)                 # the whole island comes alive, and with it whatever is still buried there
	hud.lines = lines
	hud.lines_alpha = 0.0
	hud.running = false
	hud.show_hold = false
	hud.button = "Take it home" if won else "Reshape"
	_show_choice()
	_lines_alpha_goal = 1.0
	if first_run:
		first_run = false
	if not won and rec.main_cause() > 0 and _dug == 0 and not ResultText.by_beat(rec):
		var bit := int(why.culprit.get(rec.main_cause(), 0))
		_focus_next = ResultText.gene_index(bit) if bit != 0 else -1
	_save()
	result_ready.emit(island_index, rec, why, won)
	if won:
		island_won.emit(island_index, rec, build, looks)


func _pebble_entry() -> Dictionary:
	return {"seed": str(Campaign.loose.seed), "row": Campaign.loose.duplicate(true), "name": looks.name,
		"species_seed": looks.seed_text, "key": build.key(), "balls": balls.duplicate(), "places": places.duplicate(true), "clay": build.clay()}


# ------------------------------------------------------------------------------------------------ who carries on

## The words on the result. From far away: what happened, and the way to those that got home. Near them: what a click does, or did.
func _show_choice() -> void:
	hud.link = "" if not run.can_choose() else (LINK_FAR if run.near else LINK_NEAR)
	if not run.near:
		hud.lines = lines
	else:
		hud.lines = [CHOOSE_AFTER if run.chosen >= 0 else CHOOSE_FIRST] as Array[String]


## The link: to those that got home, or back to the whole island.
func _on_link() -> void:
	if state != S.RESULT or _fading:
		return
	if run.near:
		run.go_far()
	else:
		run.go_near()
	_show_choice()


## The player clicked a homed animal: from far away the camera goes to them, near it is chosen. Clicking the chosen one again takes the choice back.
func _on_animal_clicked(i: int) -> void:
	if state != S.RESULT or _fading:
		return
	if run.near:
		run.choose(i)
	else:
		run.go_near()
	_show_choice()


## Left and right on the result go to those that got home and step through them.
func choose_step(dir: int) -> bool:
	if state != S.RESULT or _fading:
		return false
	if not run.near:
		run.go_near()
	var ok := run.step_choice(dir)
	_show_choice()
	return ok


## Leaving the result with somebody chosen: its looks and body become the species', and the parent goes into the line of ancestors.
## With nobody chosen nothing changes: the player's own design carries on as it is.
func _carry_on() -> void:
	var h := run.chosen_hatch()
	if h.is_empty():
		return
	game.hand_on({"balls": balls, "places": places, "key": build.key()})
	looks = h.looks
	places = looks.places()
	balls = (h.balls as Array).duplicate()
	var at := game.island
	game.island = island_index             # a win has already moved it on to the next island
	game.remember(build, looks, places, balls, rec.home, true)
	game.island = at
	if won and island_index == Loose.INDEX:
		game.add_pebble(_pebble_entry())
	_save()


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
	_drop_why()
	live = Live.make(isl)
	if settings.gentle:
		live.beats.clear()
	rec = Sim.run(isl, build.species(tuning), tuning, true, Vector2.INF, -1, Vector2.INF, live.snapshot())
	game.remember(build, looks, places, balls, 0)
	_save()
	_start_why()
	released.emit(b, l, p)
	go(S.RUN)


## A ball of the clay that fell has reached the nest: the creature takes it in.
func _on_gathered(loud: bool) -> void:
	if state != S.CREATE or creator == null or creator.view == null:
		return
	creator.view.kick(0.04)
	if loud:
		Sfx.play("sfx_press", randf_range(0.95, 1.1), -16.0)


func _on_run_finished() -> void:
	if state == S.RUN:
		_stop_leading()
		go(S.RESULT)


## The button under the result: "Reshape" after a loss, "Take it home" after a win.
func do_reshape() -> void:
	if state != S.RESULT or _fading:
		return
	_carry_on()
	if won:
		if on_win.is_valid():
			on_win.call(island_index, rec, build, looks)
			return
		_fade(func() -> void: go(S.TABLE), 0.7)
		return
	go(S.CREATE)
	if state == S.CREATE:
		run.start_gather(isl.nest, less_motion)          # the clay of the ones that fell goes home while the camera glides over


func reroll(text: String) -> void:
	if state == S.CREATE and not creator.reroll(text):
		return                               # a part is still on its way: the species stays, and so does its line
	game.species_seed = text
	game.restart_line()                      # a new species starts again from the first generation, with the seed's own colours
	for k in game.last:
		(game.last[k].places as Dictionary).erase("tone")
		(game.last[k].places as Dictionary).erase("skin")
	if state == S.CREATE:
		looks = creator.looks
		hud.species_name = looks.name
		creator.generation = game.generation
		hud.generation = game.generation


## Once the outcome is decided the player may have the rest go by fast.
func skip_run() -> void:
	if state != S.RUN or settings.is_open or not run.skip():
		return
	_stop_leading()


# ------------------------------------------------------------------------------------------------ leading the herd

## Can an order still be given: running, not over, and time left to answer it.
func can_lead() -> bool:
	if state != S.RUN or run.done or run.skipping or rec == null or settings.is_open:
		return false
	return int(run.tick_f) + _lead * run.speed_mult < rec.ticks - 2


## Call the herd to `place` (island coordinates; INF = the missing piece). When it has been there it goes on to the piece by itself. As often as you like.
func whistle(place := Vector2.INF) -> bool:
	if not can_lead():
		return false
	if place.is_finite() and place.distance_to(isl.goal) < 2.2:
		place = Vector2.INF
	_order(Live.Do.CALL, place)
	_ensure_rings()
	_called.put(place if place.is_finite() else isl.goal)
	_called_t = -1.0 if place.is_finite() else 0.0
	return true


## Hold the whole herd still, or let it go. Still, it gives the wind nothing to catch, the stalker nothing to see, and it floats on a swell.
func hold(on: bool) -> void:
	if on == held or (on and not can_lead()):
		return
	held = on
	hud.held = on
	if can_lead():
		_order(Live.Do.DOWN if on else Live.Do.UP)
	Sfx.play("sfx_press" if on else "sfx_pull", 0.8 if on else 1.2, -12.0)


func _order(what: int, to := Vector2.INF) -> void:
	live.add(int(run.tick_f) + _lead * run.speed_mult, what, to)
	_quiet = 0.0
	if not _whistle.pending():
		_send()


## Have the run worked out again with every order given so far.
func _send() -> void:
	if _sent < live.orders.size():
		_whistle.start(isl, build.species(tuning), tuning, live, int(live.orders[_sent].t))


func _whistle_poll() -> void:
	if not _whistle.pending() or not _whistle.ready():
		return
	var new_rec := _whistle.take()
	if new_rec == null:
		return
	if int(run.tick_f) < _whistle.from and not run.done:
		rec = new_rec
		_sent = _whistle.count
		run.swap_record(new_rec)
	elif not run.done:
		# too late: this computer needs longer, so the orders that are still on their way move on, and the next ones look further ahead
		_lead = mini(_lead + 2, 12)
		var at := int(run.tick_f) + _lead * run.speed_mult
		for k in range(_sent, live.orders.size()):
			live.orders[k]["t"] = maxi(int(live.orders[k].t), at)
	_send()


func _stop_leading() -> void:
	_whistle.cancel()
	held = false
	hud.held = false
	hud.show_hold = false
	if _aim and is_instance_valid(_aim):
		_aim.hide_ring()


func _ensure_rings() -> void:
	if _aim == null or not is_instance_valid(_aim) or _called == null or not is_instance_valid(_called):
		for r in [_aim, _called]:
			if r and is_instance_valid(r):
				r.queue_free()
		_aim = AimRing.new()
		_aim.name = "AimRing"
		_aim.radius = 0.6
		add_child(_aim)
		_aim.setup(view)
		_called = AimRing.new()
		_called.name = "CalledRing"
		add_child(_called)
		_called.setup(view)
		_called.pulse = false


func _clear_called() -> void:
	if _called and is_instance_valid(_called):
		_called.hide_ring()


## The small ring follows the cursor over the land. The big one lies where they were called until the first of them has been there.
func _lead_step(dt: float) -> void:
	_quiet += dt
	hud.show_hold = can_lead()
	if held and not can_lead():
		held = false
		hud.held = false
	_aim.update(dt)
	_aim.follow(Vector2.INF if not can_lead() or hud.hover.kind != "" else _pick_at(hud.mouse_at()))
	_called.update(dt, true)
	if _called.visible:
		if _called_t < 0.0:
			for p in run.living_positions():
				if p.distance_to(_called.at) < 1.2:
					_called_t = 0.0
					break
		else:
			_called_t += dt
			if _called_t > 0.9:
				_called.hide_ring()
	if _quiet > 1.5 and _why_id < 0 and _why_rec != rec and not run.done:
		_start_why()                         # they stopped giving orders for a moment: work out what kills this herd now


func _pick_at(screen: Vector2) -> Vector2:
	var cam := studio.rig.camera
	return view.pick(cam.project_ray_origin(screen), cam.project_ray_normal(screen))


func _unhandled_input(ev: InputEvent) -> void:
	if state == S.RUN and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var p := _pick_at(ev.position)
		if p.is_finite():
			whistle(p)


# ------------------------------------------------------------------------------------------------ the table

func _ensure_table() -> void:
	if table and is_instance_valid(table):
		return
	table = TableView.new()
	table.name = "Table"
	table.done = game.done
	add_child(table)
	table.clicked.connect(_on_table_clicked)
	table.word_entered.connect(_on_word)
	table.set_less_motion(less_motion)
	table.visible = false
	table.input_enabled = false


func _enter_table() -> void:
	_ensure_table()
	_show_world(false, true)
	_clear_hud()
	var fresh := _table_fresh
	var fresh_pebble := _pebble_fresh if game.ended else -1
	_table_fresh = -1
	_pebble_fresh = -1
	table.set_less_motion(less_motion)
	table.fossils = game.fossils
	table.build(game.done - 1 if fresh >= 0 else game.done)
	table.set_labels(game.made)
	table.set_residents(game.made)
	table.ended = game.ended
	if game.ended:
		table.set_ending_ball(_final_entry())
		table.set_pebbles(game.pebbles, fresh_pebble)
	else:
		table.set_ending_ball({})
		table.set_pebbles([])
		table.round_back()
	table.frame_table(studio.rig, 0.0)
	Sfx.level("music_table", -16.0)
	table.input_enabled = fresh < 0 and fresh_pebble < 0
	if fresh >= 0:
		_set_in_piece(fresh, _epoch)
	elif fresh_pebble >= 0:
		_set_in_pebble(fresh_pebble, _epoch)


func _final_entry() -> Dictionary:
	if not game.final.is_empty():
		return game.final
	return {"seed": game.species_seed, "name": looks.name if looks else ""}


## The piece comes down, the gift turns over it, and after the fifth one the ending follows.
func _set_in_piece(i: int, ep: int) -> void:
	if not await _wait(0.5, ep):
		return
	table.set_in(i)
	if not await _wait(0.0 if less_motion else 1.25, ep):
		return
	table.set_residents(game.made)
	table.set_labels(game.made)
	table.announce(i, int(Campaign.ISLANDS[i].brings), looks)
	table.input_enabled = true
	if i >= 4:
		if await _wait(1.2, ep):
			_start_ending()


## A loose island's pebble comes down into its place and the table says there is room for more.
func _set_in_pebble(k: int, ep: int) -> void:
	if not await _wait(0.5, ep):
		return
	table.set_pebble_in(k)
	if not await _wait(0.0 if less_motion else 1.25, ep):
		return
	table.say("One more.", "Any word makes another.")
	table.input_enabled = true


func _on_table_clicked(i: int) -> void:
	if state != S.TABLE or _fading or _search != null:
		return
	if i == TableView.LOOSE:
		if game.ended:
			var r := RandomNumberGenerator.new()
			r.randomize()
			table.open_seed_line(Loose.word(r))
		return
	if i >= TableView.PEBBLE:
		var k := i - TableView.PEBBLE
		if game.ended and k < game.pebbles.size():
			var e := game.pebbles[k]
			table.input_enabled = false
			_cut_camera = true
			_fade(func() -> void: start_loose(e.row.duplicate(true), e), 0.7)
		return
	if i == TableView.ROUND:
		if game.done >= 5 and not game.ended:
			_start_ending()
		return
	if i < 0 or i > 4 or i > game.done:
		return
	_fading = true
	table.input_enabled = false
	table.frame_piece(studio.rig, i, 1.1)
	var ep := _epoch
	get_tree().create_timer(0.0 if less_motion else 0.8).timeout.connect(func() -> void:
		_fading = false
		if ep != _epoch or state != S.TABLE:
			return
		_cut_camera = true
		_fade(func() -> void: start_island(i, true), 0.5))


## A word was typed on the table: work out its island on the workers, then go there.
func _on_word(text: String) -> void:
	var w := Loose.clean(text)
	if state != S.TABLE or _fading or _search != null or w == "":
		return
	_search = Loose.Search.new()
	_search.start(w)
	table.input_enabled = false
	table.say("Making an island from %s." % w)


func _cancel_search() -> void:
	if _search != null:
		_search.cancel()
		_search = null


func _poll_search() -> void:
	if _search == null or not _search.poll():
		return
	var row := _search.result
	_search = null
	_cut_camera = true
	_fade(func() -> void: start_loose(row), 0.7)


func _exit_tree() -> void:
	_cancel_search()


func _start_ending() -> void:
	if state != S.TABLE:
		return
	go(S.ENDING)


func _enter_ending() -> void:
	_ensure_table()
	_show_world(false, true)
	_clear_hud()
	table.build(5)
	var cur := {"seed": game.species_seed, "name": looks.name if looks else "", "key": build.key() if build else "3 000000 0,0,0",
		"balls": balls, "places": places, "island": 4, "home": rec.home if rec else 0}
	_free_ending()
	ending = Ending.new()
	ending.name = "Ending"
	add_child(ending)
	ending.less_motion = less_motion
	ending.line = game.line
	ending.setup(studio.rig, table, game.made, cur)
	ending.chosen.connect(func(e: Dictionary) -> void:
		game.final = {"seed": str(e.get("seed", "")), "name": str(e.get("name", ""))})
	ending.finished.connect(_on_ending_finished)
	ending.begin()


func _on_ending_finished() -> void:
	if state != S.ENDING:
		return
	game.ended = true
	if game.final.is_empty():
		game.final = {"seed": game.species_seed, "name": looks.name if looks else ""}
	_save()
	go(S.TABLE)


func _free_ending() -> void:
	if ending and is_instance_valid(ending):
		ending.queue_free()
	ending = null


# ------------------------------------------------------------------------------------------------ settings

func _open_settings() -> void:
	hold(false)
	settings.show_title = state != S.TITLE
	settings.show_table = can_go_to_table()
	settings.open()


func _on_setting(key: String, value: Variant) -> void:
	match key:
		"less_motion": set_less_motion(bool(value))
		"sound", "music": Sfx.set_levels(settings.sound, settings.music)


func set_less_motion(on: bool) -> void:
	less_motion = on
	ClayJoin.mode = ClayJoin.Mode.COLLAR if on else ClayJoin.Mode.FULL
	view.calm_motion = on
	run.reduced_motion = on
	if table:
		table.set_less_motion(on)
	if title and is_instance_valid(title):
		title.less_motion = on
	if ending and is_instance_valid(ending):
		ending.less_motion = on
	if settings and settings.less_motion != on:
		settings.set_value("less_motion", on)


func _on_leave_answer(_leave: bool) -> void:
	hud.prompt = false


func _unhandled_key_input(ev: InputEvent) -> void:
	if held and ev is InputEventKey and not ev.pressed and ev.keycode == KEY_SPACE:
		hold(false)
		return
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	if settings.is_open or (table and table.seed_line_open()):
		return
	match ev.keycode:
		KEY_ESCAPE:
			if state == S.RESULT and run.near:
				_on_link()                   # and it steps back from those that got home
			else:
				_open_settings()
			get_viewport().set_input_as_handled()
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			match state:
				S.CREATE: do_release()
				S.RUN:
					if ev.keycode == KEY_SPACE:
						hold(true)
					else:
						skip_run()
				S.RESULT:
					if manual_time or Time.get_ticks_msec() - _result_ms >= RESULT_KEYS_MS:
						do_reshape()
		KEY_LEFT:
			if state == S.RESULT:
				choose_step(-1)
				get_viewport().set_input_as_handled()
		KEY_RIGHT:
			if state == S.RESULT:
				choose_step(1)
				get_viewport().set_input_as_handled()
		KEY_W:
			if state == S.RUN:
				whistle(Vector2.INF)
		KEY_M:
			settings.set_value("less_motion", not less_motion)
		KEY_N:
			if state == S.CREATE and not first_run and ev.shift_pressed:      # Shift, because the old species and its ancestors do not come back
				reroll(str(randi() % 9000 + 1000))


# ------------------------------------------------------------------------------------------------ the explanation, on a worker

func _start_why() -> void:
	_drop_why()
	_why_box = [null]
	_why_rec = rec
	var starter := int(Campaign.at(island_index).starter)
	_why_id = WorkerThreadPool.add_task(_why_job.bind(isl, rec, tuning, starter, _why_box), false, "why")


## An explanation that is still being made is of no use any more.
func _drop_why() -> void:
	if _why_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_why_id)
		_why_id = -1
		_why_rec = null


func _why_job(i: Island, r: RunRecord, t: Tuning, starter: int, box: Array) -> void:
	box[0] = Explain.make(i, r, t, starter)


## The explanation of the run as it went. Blocks until it is ready (usually it long is).
func ensure_why() -> Explain:
	if rec == null:
		return why
	if _why_id < 0 and _why_rec != rec:
		_start_why()
	if _why_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_why_id)
		_why_id = -1
		why = _why_box[0]
		if _why_rec != rec:
			return ensure_why()
	return why


## For the dying animals: the newest explanation there is. It never waits: a run being played must not stutter.
func peek_why() -> Explain:
	if _why_id >= 0 and WorkerThreadPool.is_task_completed(_why_id):
		WorkerThreadPool.wait_for_task_completion(_why_id)
		_why_id = -1
		why = _why_box[0]
	return why


# ------------------------------------------------------------------------------------------------ time

func _process(delta: float) -> void:
	_poll_search()
	if manual_time:
		return
	step(delta * time_scale)
	hud.lines_alpha = move_toward(hud.lines_alpha, _lines_alpha_goal if state == S.RESULT else 0.0, delta * 1.6)
	if state == S.ENDING and ending and is_instance_valid(ending):
		var rolling: bool = ending.state >= Ending.S.ROLL and ending.state <= Ending.S.CREDITS
		Sfx.level("music_table", -12.0 if rolling else -16.0)


func step(dt: float) -> void:
	if settings and settings.is_open:
		dt = 0.0
	run.gather_step(dt)
	if state == S.RESULT:
		var over := hud.widget_at(hud.mouse_at())
		run.result_step(dt, int(over.id) if over.kind == "animal" else -1)
	if state == S.RUN:
		run.advance(dt)
		_whistle_poll()
		if state == S.RUN:
			_lead_step(dt)
	if natives and is_instance_valid(natives) and state in [S.CREATE, S.RUN, S.RESULT]:
		natives.update(dt, run.living_positions() if state == S.RUN else PackedVector2Array(), view.wind_strength)
	if state in [S.CREATE, S.RUN, S.RESULT]:
		for f in _in_ground():
			f.update(dt)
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


# ------------------------------------------------------------------------------------------------ the picture for the exported build

## `-- --shot path.png`: the title after a few seconds, then island one, saved next to it; then the game quits.
func _take_shots() -> void:
	await get_tree().create_timer(3.0).timeout
	_save_png(_shot)
	if title and is_instance_valid(title):
		title.start()
	await get_tree().create_timer(4.5).timeout
	_save_png(_shot.get_basename() + "_island.png")
	get_tree().quit()


func _save_png(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("SHOT failed: no image")
		return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := img.save_png(path)
	print("SHOT ", path, " ", img.get_size(), " ", "ok" if err == OK else "error %d" % err)
