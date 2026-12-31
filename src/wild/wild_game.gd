class_name WildGame
extends Node3D
## The leader version from title to ending: which island, when the studio table opens, who takes over, what is saved.
## Rules are in WildSim, pictures in WildView, words and hints in WildHud. This only moves between them.
##   --seed WORD   --island N   for trying things out
##   --shot PATH.png   pictures of the opening card, the title and the tutorial island, then it quits (never touches a save)

enum S { TITLE, TRAVEL, PLAY, TABLE, WON, DEAD, ENDING }

const PACK_MAX := 12
const PAPER := Color("#E7E3DB")

@export var autostart := true
var brain := Callable()                # tests: func(sim) -> Wish plays instead of the player
var state := S.TITLE
var at := 0
var plan: RunPlan
var line: Array[Kin] = []              # every generation of this run, oldest first
var sim: WildSim
var studio: Studio
var view: WildView
var input: WildInput
var camera: LeadCamera
var hud: WildHud
var shaper: Shaper
var sound: WildSound
var planet: Planet
var globe: PlanetModel
var settings: Settings
var save: WildSave
var words := WildWords.new()
var title: Title
var ending: WildEnding
var _clock := 0.0
var _epoch := 0
var _presses := 0                       # keys and buttons pressed: a wait ends on the next one
var _fly_t := 0.0                       # seconds of the flight over a new island so far
var _fade: ColorRect
var _fade_tween: Tween
var _glimpse := false
var _dead_t := 0.0
var _said_wits := 1
var _odd: Changed
var _curled := false                   # the land is bent into a ball: marks tied to flat places are put away
var _globe_of: RunPlan                 # the run the globe has been built for
var knows := {}                        # lessons learnt and first times seen: they are not said again on the next island
var _own_files := false                # this is the player's own game, not a test or a picture
var lost := 0                          # how many of the pack this run has cost
var flights := true                    # tests: false goes straight to the pack
var _word := ""                        # the word of the run that the title is about to start
var save_files: Array[String] = ["user://wild_run.json", WildSave.FRESH]      # the two ways to play, one file each; tests name their own
var _started := false                  # the file has been chosen once since the game started
var _card: Chapter
var lesson: Lesson                     # the practice island
var guide: Guide                       # for somebody who has never played, on every other island
var _practise := false                 # the title was left through the practice island
var _closing := false                  # the studio table is being put away
var _birth := false                    # the table is open for the very first of a species
static var _ahead := -1                # the worker that makes what is the same on every island, -1 none
static var _made := false


func _ready() -> void:
	studio = Studio.new()
	add_child(studio)
	studio.rig.locked = true
	var a := OS.get_cmdline_user_args()
	var shot: String = a[a.find("--shot") + 1] if a.has("--shot") and a.find("--shot") + 1 < a.size() else ""
	var own := autostart and shot == ""        # the player's own files
	_own_files = own
	settings = Settings.new("user://settings.cfg" if own else "user://settings_test.cfg")
	settings.apply_display = own
	add_child(settings)
	save = WildSave.new("user://wild_run.json" if own else "")
	planet = Planet.new()
	add_child(planet)
	globe = PlanetModel.new()
	globe.process_mode = Node.PROCESS_MODE_DISABLED      # nothing to turn before its first setup()
	add_child(globe)
	globe.visible = false
	input = WildInput.new()
	add_child(input)
	input.enabled = false
	input.pause_pressed.connect(_pause)
	shaper = Shaper.new()
	add_child(shaper)
	shaper.done.connect(_eggs)
	shaper.cancelled.connect(_no_eggs)
	var top := CanvasLayer.new()
	top.layer = 30
	add_child(top)
	_fade = ColorRect.new()
	_fade.color = PAPER
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.modulate.a = 0.0
	top.add_child(_fade)
	settings.opened.connect(func() -> void:
		settings.on_island = state not in [S.TITLE, S.ENDING]
		settings.device = input.device
		if _odd: _odd.process_mode = Node.PROCESS_MODE_DISABLED      # the choice behind the page takes no keys
		if title: title.input_enabled = false)          # Enter is for the page, not for the title behind it
	settings.closed.connect(func() -> void:
		if _odd: _odd.process_mode = Node.PROCESS_MODE_INHERIT
		_away = false                                      # whoever closes the page is here
		_play_input(state == S.PLAY)
		if title: title.input_enabled = true)
	settings.changed.connect(func(k: String, v: Variant) -> void:
		if k == "fresh":
			if bool(v): settings.set_value("gentle", true)      # switching the help off leaves easy mode as it was chosen
			if state == S.TITLE and title: to_title()             # another save, another button
		if k == "picture" and int(v) < 0: studio.look.quality(Look.Q.FULL)     # by itself starts at full again
		_settings())
	settings.quit_requested.connect(func() -> void: get_tree().quit())
	settings.title_requested.connect(func() -> void:
		settings.close()
		to_title())
	_settings()
	studio.look.stepped.connect(func(level: int) -> void: settings.remember_level(level, false))
	_start_level()
	if not autostart: return
	if shot != "":
		_shots(shot)
		return
	if a.has("--seed"):
		begin(a[a.find("--seed") + 1], int(a[a.find("--island") + 1]) - 1 if a.has("--island") else 0)
	else:
		# whose game this is, first. The title is made behind it
		var o := Opening.new()
		add_child(o)
		await _wait(0.7)
		if not settings.asked:
			var q := FirstTime.new()
			add_child(q)
			await o.over
			settings.set_value("fresh", await q.answered)
			settings.set_value("gentle", settings.fresh)          # the first question sets both
			to_title()
			return
		to_title()
		title.input_enabled = false
		await o.over
		if title: title.input_enabled = true


## Proof that an exported file runs: pictures of the title, the way in and the island.
func _shots(path: String) -> void:
	var o := Opening.new()
	add_child(o)
	await _wait(1.3)
	await _picture(path.get_basename() + "_opening.png")
	to_title()
	await o.over
	await _wait(1.5)
	await _picture(path)
	if title: title.queue_free()
	title = null
	flights = false
	begin(RunPlan.LESSON)
	var t := 0.0
	while state != S.PLAY and t < 60.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(4.0).timeout
	await _picture(path.get_basename() + "_island.png")
	print("shot: %s, %d fps" % [S.keys()[state], Engine.get_frames_per_second()])
	get_tree().quit()


func _picture(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


func _exit_tree() -> void:
	_made_ahead()
	_keep_knows()
	if _own_files and settings.picture < 0 and studio.look.fps > 0.0: settings.remember_level(studio.look.level, studio.look.fps > 58.0)


## "Graphics: auto" begins where it ended last time, one level higher if that ran well.
func _start_level() -> void:
	if settings.picture < 0 and settings.auto_level >= 0: studio.look.quality(mini(settings.auto_level + int(settings.auto_fast), Look.Q.FULL))


## What has been explained goes into the run, so that a continued one does not explain walking again.
func _keep_knows() -> void:
	if save == null or not save.has_run() or practising() or knows.is_empty(): return
	save.knows = knows
	if save.run.get("knows", null) == knows: return
	save.run["knows"] = knows.duplicate(true)
	save.write()


## Whoever goes to another window finds the game waiting, also when that happened while the planet turned, at the table or while all were dead.
## Not for bots: they have no input.
var _away := false                    # another window has the focus

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_away = true
		if state == S.PLAY and input and input.enabled: _pause()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN: _away = false


## The bird, the nest, the owl, the sea, the footprints: the same on every island and more than a second of work, made on a worker while the title is up.
static func _make_ahead() -> void:
	if _made or _ahead >= 0: return
	_ahead = WorkerThreadPool.add_task(func() -> void:
		BigBird.bake()
		GoalView.bake()
		SeaView.bake()
		Prints.bake()
		Voice.hoot(), false, "for every island")


## Waits until that is done. Nothing that uses it may start before.
static func _made_ahead() -> void:
	if _ahead < 0: return
	WorkerThreadPool.wait_for_task_completion(_ahead)
	_ahead = -1
	_made = true


const LOOK_SPEEDS: Array[float] = [0.35, 0.5, 0.65, 0.8, 1.0, 1.25, 1.55, 1.9, 2.4, 3.0]


func _settings() -> void:
	Sfx.set_levels(settings.sound, settings.music)
	if input:
		input.look = LOOK_SPEEDS[settings.look_speed - 1]
		input.up = -1.0 if settings.invert else 1.0
	if hud: hud.flash = settings.flash
	studio.look.auto = settings.picture < 0                  # only then does it step down by itself
	if settings.picture >= 0: studio.look.quality(settings.picture)
	if sim: sim.gentle = _gentle()
	for n: Node in [view, camera, hud, shaper]:
		if n: n.set("less_motion", settings.less_motion)


## The very first island of the first journey is always a kind one.
func _gentle() -> bool:
	return settings.gentle or practising() or (plan != null and plan.seed_text == RunPlan.FIRST and at == 0)


## Somebody who has never played: every step on a card, a camera that helps, a journey of three islands.
func fresh() -> bool: return settings.fresh


func practising() -> bool: return plan != null and plan.seed_text == RunPlan.LESSON


# --------------------------------------------------------------------- title

func to_title() -> void:
	_keep_knows()
	_leave()
	state = S.TITLE
	_own_save()
	settings.show_title = false
	studio.rig.set_process(true)
	studio.rig.camera.fov = CameraRig.FOV
	studio.rig.camera.near = 1.0
	studio.rig.camera.transform = Transform3D.IDENTITY
	studio.table.position.y = Studio.TABLE_Y
	title = Title.new()
	title.less_motion = settings.less_motion
	add_child(title)
	_word = str(save.run.seed) if save.has_run() else RunPlan.next_word(save.past)
	title.practice = "" if fresh() and not save.practised and not save.has_run() else "Skip tutorial" if not save.practised and not save.has_run() else "Tutorial"
	var run := save.summary()
	if not run.is_empty():                                   # which run Continue means, and in whose colour
		title.where = "Island %d of %d" % [run.at, run.of]
		title.clay = run.base
	title.setup(studio.rig, Looks.roll(_word + ":you"), save.has_run())        # the clay on the title is the animal you are about to be
	Sfx.level("music_table", -15.0)
	Sfx.level("amb_table", -24.0)
	title.settings_requested.connect(settings.open)
	title.quit_requested.connect(func() -> void: get_tree().quit())
	title.start_over.connect(func() -> void:
		save.run = {}
		save.write()
		_word = RunPlan.next_word(save.past))
	title.started.connect(_start)
	title.finished.connect(func() -> void:
		if title: title.queue_free()
		title = null)
	title.begin()
	_make_ahead()
	_fade_to(0.0)


## Each of the two ways to play has its own file. A run that is under way is never swapped away: the file changes only while it
## holds none. At the start of the game an empty file also gives way to the other one, so a run is always found again.
func _own_save() -> void:
	if not save.path in save_files: return
	var first := not _started
	_started = true
	if not first and save.has_run(): return
	var want: String = save_files[1 if fresh() else 0]
	var got := save if save.path == want else WildSave.new(want)
	if first and not got.has_run():
		var other := WildSave.new(save_files[0 if fresh() else 1])
		if other.has_run(): got = other
	save = got


## The letters fall, the paper closes over them, and only then the heavy work begins.
func _start() -> void:
	var e := _epoch
	# the first time the way leads over the practice island, unless the small button says no. Later that button leads there
	var chosen := title != null and title.practice_chosen
	_practise = chosen if save.practised or save.has_run() else not chosen
	await _wait(0.2 if settings.less_motion else 0.8)
	await _fade_to(1.0)
	if e != _epoch: return
	if _practise: begin(RunPlan.LESSON)
	else: _journey()


## The run in the save file, or a new one. Whoever gets here needs no practice.
func _journey() -> void:
	_practise = false
	if not save.practised:
		save.practised = true
		save.write()
	if save.has_run(): resume()
	else: _first_body(_word if _word != "" else RunPlan.next_word(save.past))


## A new species stands on the table with nothing on it: what it starts with is put on by hand.
func _first_body(word: String) -> void:
	var e := _leave()
	state = S.TABLE
	plan = RunPlan.make(word, save.past, fresh())
	settings.show_title = true
	_birth = true
	shaper.fresh = fresh()
	shaper.less_motion = settings.less_motion
	shaper.device = input.device
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.level("music_table", -15.0)
	Sfx.level("amb_table", -24.0)
	shaper.open(plan.bare(), RunPlan.START_CLAY, -1, 0.0, studio, true)
	await _settle(8)
	if e == _epoch: _fade_to(0.0)


## It is done: the first of the line, and off to the first island.
func _born(k: Kin) -> void:
	if _closing: return
	_closing = true
	var e := _epoch
	await _fade_to(1.0)
	_closing = false
	if e != _epoch: return
	_birth = false
	shaper.close()
	plan.you = k
	plan.fit(k)
	line.assign([k])
	lost = 0
	travel(0, _first_hearts())


## Out of the practice island, by its egg or by the key.
func _leave_practice() -> void:
	if not practising() or state == S.TRAVEL: return
	var e := _epoch
	state = S.WON
	_play_input(false)
	await _fade_to(1.0)
	if e == _epoch: _journey()


## Three hearts to begin with, so that the first eggs do not mean a minute of eating. Two in easy mode, on the first word and on the practice
## island, so that eating is learned there.
func _first_hearts() -> float:
	return 2.0 if settings.gentle or plan.seed_text in [RunPlan.FIRST, RunPlan.LESSON] else 3.0


## A new run from a word.
func begin(word: String, from := 0) -> void:
	plan = RunPlan.make(word, save.past, fresh())
	line.assign([plan.you])
	lost = 0
	travel(from, _first_hearts())


## The run in the save file, from the start of its island.
func resume() -> void:
	var r := save.run
	# how long this run is was decided when it began, whatever the help says now
	var islands := int(r.get("islands", 3 if save.path == save_files[1] else 5))
	plan = RunPlan.make(r.seed, save.past, islands < 5)
	var order := WildSave.order_of(r)
	if not order.is_empty() and not order.has(plan.you.null_gene): plan.set_order(order)
	line.clear()
	for k: Dictionary in r.kins: line.append(Kin.from_dict(k))
	if not line.is_empty(): plan.fit(line[0])
	plan.hunter = Kin.from_dict(r.hunter)
	plan.grazer = Kin.from_dict(r.grazer)
	lost = int(r.get("lost", 0))
	knows = WildSave.knows_of(r)
	travel(mini(int(r.at), plan.length - 1), float(r.get("hearts", 2.0)), 4, false)


# --------------------------------------------------------------------- the planet turns, the next island grows

func travel(i: int, hearts: float, count := 4, ask := true) -> void:
	var e := _leave()
	# not on the way back into a saved island: that one stands as it was
	if ask and i > 0 and not practising() and plan.keep_asking(i, line[line.size() - 1]):
		plan.fit(line[0])
		_globe_of = null
	state = S.TRAVEL
	at = i
	save.knows = knows
	if not practising(): save.keep(plan.seed_text, at, line, plan.hunter, plan.grazer, hearts, lost, plan.order, plan.length)      # whoever stops while the planet turns has won the last island all the same
	settings.show_title = true
	Sfx.level("music_table", -17.0)
	Sfx.level("amb_table", -60.0)
	if practising():
		await _practice_card(e)
		if e != _epoch: return
	else:
		await _planet(e, i)
		if e != _epoch: return
	await _build(e, i, hearts, count)


## The practice island has no place on the planet: a card on the paper, and it is there.
func _practice_card(e: int) -> void:
	_card = Chapter.new()
	_card.layer = 31                                        # over the closed paper
	add_child(_card)
	_card.show_words("Learn the basics on a small island", "Tutorial", "Takes about three minutes", 0.38)
	await _wait(1.3)
	if e != _epoch: return
	studio.look.place(Look.Place.GLOBE)


func _planet(e: int, i: int) -> void:
	globe.visible = true
	globe.less_motion = settings.less_motion
	if _globe_of != plan:                                  # half a second, so only once a run
		globe.setup(plan)
		_globe_of = plan
	globe.process_mode = Node.PROCESS_MODE_INHERIT
	var colours: Array[Color] = []
	for k in i: colours.append(line[mini(k, line.size() - 1)].looks.base)
	globe.set_done(i, colours)
	_look_at_globe()
	await _settle()                                        # the island before goes now, and leaves the table's light behind it
	if e != _epoch: return
	studio.look.place(Look.Place.GLOBE)
	await _settle()
	if e != _epoch: return
	_fade_to(0.0)
	globe.turn_to(i, 1.6)
	if (i == 2 or i == 4) and not brain.is_valid() and _odds() < i / 2:
		await _change(e)
		if e != _epoch: return
	_card = Chapter.new()
	add_child(_card)
	var family := plan.order[i]
	_card.show_for(i, family, words.line("ahead:" + Kin.FAMILIES[family]), plan.length)
	await _wait_or_key(1.7)
	if e != _epoch: return
	globe.grow(i, 1.4)
	await _wait_or_key(2.7)
	if e != _epoch: return
	_card.leave()
	_card = null
	await _fade_to(1.0)


func _build(e: int, i: int, hearts: float, count: int) -> void:
	# building the island holds the picture for a second: that happens under the closed paper
	_made_ahead()
	var d: Dictionary = plan.islands[i]
	d["last"] = i == plan.length - 1
	d["next"] = plan.order[i + 1] if i < plan.length - 1 else -1
	sim = WildSim.make(plan.island(i, Tuning.new()), d, line, plan.hunter, plan.grazer, count, hearts)
	sim.gentle = _gentle()
	save.knows = knows
	if not practising(): save.keep(plan.seed_text, at, line, plan.hunter, plan.grazer, hearts, lost, plan.order, plan.length)
	view = WildView.new()
	view.less_motion = settings.less_motion
	view.visible = false
	if i == plan.length - 1: view.goal_override = -1                    # the last nest is empty
	add_child(view)
	var built := [false]
	view.ready_to_play.connect(func() -> void: built[0] = true)
	view.setup(sim, studio)
	while e == _epoch and not built[0]: await get_tree().process_frame
	if e != _epoch: return
	globe.visible = false
	view.visible = true
	view.step(1.0 / 60.0)                                  # now everybody has a body, and the camera finds its leader
	camera = LeadCamera.new()
	add_child(camera)
	camera.less_motion = settings.less_motion
	camera.planet = planet
	camera.helps = fresh()
	input.fresh = fresh()
	input.hold_pause = practising()
	shaper.fresh = fresh()
	shaper.practice = practising()
	camera.setup(studio.rig.camera, view, sim, input)
	camera.glimpse_over.connect(func() -> void: _glimpse = false)
	view.shook.connect(camera.shake)
	hud = WildHud.new()
	hud.less_motion = settings.less_motion
	hud.flash = settings.flash
	add_child(hud)
	hud.setup(sim, studio.rig.camera, view, input)
	hud.remember(knows if not practising() else {})
	if practising():
		lesson = Lesson.new()
		lesson.less_motion = settings.less_motion
		lesson.fresh = fresh()
		add_child(lesson)
		lesson.setup(sim, hud, view, input, shaper)
		lesson.skipped.connect(_leave_practice)
		if _card:
			_card.leave()
			_card = null
	elif fresh():
		guide = Guide.new()
		guide.less_motion = settings.less_motion
		add_child(guide)
		guide.setup(sim, hud, view, input, shaper)
	sound = WildSound.new()
	add_child(sound)
	sound.setup(sim, view)
	_clock = 0.0
	_curled = false
	_glimpse = false
	_said_wits = line[line.size() - 1].generation
	await _settle_land()
	if e != _epoch: return
	if flights: _fly_in()
	state = S.PLAY
	_fly_t = 0.0
	_play_input(not settings.is_open)
	Sfx.level("music_table", -60.0, 2.5)
	_fade_to(0.0)


## The way of a new island, backwards: the far egg, what lies before it, and you. Nothing moves until the camera is home.
func _fly_in() -> void:
	var g := view.goal_at()
	var z := lerpf(sim.isl.goal.y, sim.leader.pos.y, 0.4)
	var over := Vector2(sim.isl.band_x(z), z)
	var first := at == 0
	_glimpse = true
	camera.passed.connect(_passing)
	camera.arrive(g, Vector3(over.x, view.ground_at(over), over.y), 8.6 if first else 5.6, 2.4 if first else 1.5)


func _passing(what: String) -> void:
	match what:
		"egg":
			if at == plan.length - 1 and not practising(): hud.tell(words.line("arrive:last"), 2.8)
		"over":
			# it rises out of the blank clay as the camera passes, and from then on it can be seen from home
			var a := sim.leader.pos
			var b := sim.isl.goal
			for k: float in [-0.18, 0.0, 0.18]:
				var z := lerpf(b.y, a.y, 0.4) + k * 34.0
				view.land.reveal(Vector2(sim.isl.band_x(z), z), 6.5)
			sound.hear("sfx_pull", Vector2(sim.isl.band_x(lerpf(b.y, a.y, 0.4)), lerpf(b.y, a.y, 0.4)))
		"you":
			hud.me(5.0)                                    # which of them is you
		"home":
			_glimpse = false
			input.call("_forget")                          # the click that hurried it is not a bite


## How many things have gone odd in the line so far: one is due before the third island and one before the last.
func _odds() -> int:
	var n := 0
	for k in 12: n += line[line.size() - 1].odd >> k & 1
	return n


## A few frames under the closed paper: whatever is drawn for the first time gets ready there.
func _settle(frames := 4) -> void:
	for _i in frames: await get_tree().process_frame


## The same before the paper opens on an island, with the camera turned all the way round: the shaders of sea, sky,
## animals and barriers are compiled before anybody looks.
func _settle_land() -> void:
	var e := _epoch
	var c := studio.rig.camera
	var was := c.global_transform
	for i in 6:
		c.global_transform = Transform3D(Basis(Vector3.UP, TAU * i / 4.0) * was.basis, was.origin) if i >= 1 and i <= 4 else was
		view.step(1.0 / 60.0)                              # the mirror of the sea follows the camera
		await get_tree().process_frame
		if e != _epoch: return
	c.global_transform = was


func _look_at_globe() -> void:
	var c := studio.rig.camera
	c.fov = CameraRig.FOV
	c.near = 0.1
	c.global_position = globe.global_position + Vector3(0, 0.55, 1.0).normalized() * 5.6
	c.look_at(globe.global_position)


## After every second island something in the line has changed. Three of your animal show it, one of them lives on.
func _change(e: int) -> void:
	var k := line[line.size() - 1].copy()
	var c := studio.rig.camera
	c.look_at(globe.global_position - c.global_basis.y * 1.05)     # the planet goes up, there is room in front of it
	_odd = Changed.new()
	_odd.less_motion = settings.less_motion
	_odd.pad = input.device == "pad"
	add_child(_odd)
	_odd.setup(c, k, Odd.offer(plan.seed_text + str(at), k.odd, plan.islands[at], Changed.WILD))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var got: int = await _odd.picked
	if e != _epoch: return
	_odd.queue_free()
	_odd = null
	_look_at_globe()
	if got < 0: return
	k.odd |= 1 << got
	k.grow()
	line[line.size() - 1] = k


# --------------------------------------------------------------------- playing

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	match state:
		S.PLAY, S.WON, S.DEAD: _play(dt)
		S.TABLE: pass


var _stop := 0.0


func _play(dt: float) -> void:
	if view == null or settings.is_open: return
	hud.quiet = _glimpse or state != S.PLAY
	view.still = hud.quiet
	if state == S.PLAY and not _glimpse:
		var w: WildSim.Wish = brain.call(sim) if brain.is_valid() else input.read(camera.yaw)
		if lesson and w.grab and not lesson.allows(sim.offers()): w.grab = false
		if w.grab and sim.offers() == "breed":
			w.grab = false
			open_table()
			if state != S.PLAY: return
		if _stop > 0.0:      # a hit holds everything for a blink, so that it is felt
			_stop -= dt
			dt *= 0.15
		else: _clock += dt
		var n := 0
		while _clock >= WildSim.DT and n < 4:
			sim.tick(w)
			_clock -= WildSim.DT
			n += 1
			if not brain.is_valid(): input.used()
			w.act = false
			w.jump = false
			w.special = false
			w.grab = false
			w.call = false
		if n == 4: _clock = 0.0
	var ev := sim.events.duplicate()
	sim.events.clear()
	for e: Array in ev:
		if int(e[0]) == WildSim.Ev.DIED:
			var b := sim.get_beast(e[1])
			if b and b.role == WildSim.Role.PACK: lost += 1
	for e: Array in ev:
		if int(e[0]) == WildSim.Ev.BITE and sim.leader and (int(e[1]) == sim.leader.id or int(e[2]) == sim.leader.id) and not settings.less_motion: _stop = 0.06
	view.take(ev)
	view.step(dt)
	if camera.helps:
		camera.toward = lesson.where() if lesson and lesson.now() not in ["look", "hatch", "young"] else guide.where() if guide and guide.now != "young" else Vector2.INF
	camera.step(dt)
	if planet.k != studio.look.bend: studio.look.curl(planet.k)     # the sky loses its horizon with the land
	var flying := state == S.PLAY and camera.arriving()
	_fly_t = _fly_t + dt if flying else 0.0
	hud.skip_hint = flying and _fly_t > 1.5 and not knows.get("skipped", false)
	hud.take(ev)
	hud.step(dt)
	if lesson:
		lesson.take(ev)
		lesson.step(dt, hud.quiet)
	if guide: guide.step(dt, hud.quiet)
	sound.take(ev)
	sound.step(dt)
	if (planet.k > 0.0) != _curled:
		_curled = planet.k > 0.0
		hud.hide_all(_curled)
	if _curled:
		var nest := view.land.get_node_or_null("Goal") as GoalView
		if nest: nest.show_line(false)                         # it comes back by itself with the next pose
	_young()
	if state == S.PLAY and sim.over == "won": _won()
	elif state == S.PLAY and sim.over == "gone":
		state = S.DEAD
		_dead_t = 0.0
	elif state == S.DEAD:
		_dead_t += dt
		if _dead_t > 2.6: _after_death()


## A grown one of a newer generation waits: Tab makes you that one. So nobody loses its animal in the middle of a fight.
func _young() -> void:
	hud.heir = heir()                                       # the bubble over it shows the key


func heir() -> WildSim.Beast:
	if state != S.PLAY or sim.leader == null: return null
	var best: WildSim.Beast = null
	for b in sim.pack(true):
		if b.gen > sim.leader.gen and (best == null or b.gen > best.gen): best = b
	return best


func _unhandled_input(event: InputEvent) -> void:
	# between the islands and after a win nothing reads the hands: Esc and Start still bring up the page
	if state in [S.TRAVEL, S.WON] and not settings.is_open and event.is_action_pressed("wild_pause"):
		get_viewport().set_input_as_handled()
		settings.open()
		return
	if state != S.PLAY or not input.enabled: return
	if camera and camera.arriving():
		if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
			camera.hurry()
			knows["skipped"] = true                        # said once is enough
		return
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK)
	if pressed:
		var b := heir()
		if b: sim.lead_young(b)
		get_viewport().set_input_as_handled()


func _pause() -> void:
	if state in [S.TITLE, S.TABLE]: return
	_play_input(false)
	settings.open()


func _play_input(on: bool) -> void:
	# play begins while somebody looks at another window: it begins with the pause
	if on and _away and state == S.PLAY and not settings.is_open and not brain.is_valid():
		_pause()
		return
	input.enabled = on and not brain.is_valid()
	input.capture(input.enabled)


# --------------------------------------------------------------------- the studio table

func open_table() -> void:
	if sim.hearts < sim.price_brood():
		sim.events.append([WildSim.Ev.BLOCKED, "hearts"])
		return
	var e := _epoch
	state = S.TABLE
	_play_input(false)
	if brain.is_valid(): return
	await _fade_to(1.0)
	if e != _epoch: return
	camera.zoom = 0.0                                      # from far above the land is bent into a ball: the table stands on flat ground
	planet.set_curl(0.0, Vector3.ZERO)
	view.visible = false
	hud.hide_all(true)
	if lesson: lesson.table(true)
	if guide: guide.table(true)
	sound.set_table(true)
	view.studio_light(true)
	shaper.less_motion = settings.less_motion
	shaper.device = input.device
	var all := sim.meat_eaten + sim.plants_eaten
	shaper.open(line[line.size() - 1], plan.islands[at].clay, sim.missing, sim.meat_eaten / all if all > 0.0 else 0.0, studio)
	await _settle()
	if e == _epoch and not _closing: _fade_to(0.0)


func _close_table() -> void:
	var e := _epoch
	await _fade_to(1.0)
	if e != _epoch: return
	shaper.close()
	view.visible = true
	hud.hide_all(false)
	if lesson: lesson.table(false)
	if guide: guide.table(false)
	view.studio_light(false)
	sound.set_table(false)
	state = S.PLAY
	_play_input(true)
	camera.setup(studio.rig.camera, view)
	_fade_to(0.0)


## The table takes no second answer while it is put away: Enter twice would lay two broods and pay for both.
func _no_eggs() -> void:
	if _closing: return
	if _birth:
		_closing = true
		await _fade_to(1.0)
		_closing = false
		if _birth: to_title()
		return
	_closing = true
	await _close_table()
	_closing = false


func _eggs(k: Kin) -> void:
	if _birth:
		_born(k)
		return
	if _closing: return
	_closing = true
	var e := _epoch
	await _close_table()
	_closing = false
	if e == _epoch: lay(k, WildSim.STRONG if shaper.brood == 0 else WildSim.MANY)


## The eggs are laid, the others answer, and the run is written down.
func lay(k: Kin, how: Array = WildSim.STRONG) -> void:
	state = S.PLAY
	sim.breed(k, clampi(PACK_MAX - sim.pack().size(), 1, how[0]), how)
	var r := Island.stream(plan.seed_text + str(k.generation), "answer")
	var h := sim.answer(plan.hunter, true, r) if not practising() else -1
	var g := sim.answer(plan.grazer, false, r) if not practising() else -1
	save.knows = knows
	if not practising(): save.keep(plan.seed_text, at, line, plan.hunter, plan.grazer, sim.hearts, lost, plan.order, plan.length)
	var hunts := h >= 0 and (g < 0 or k.generation % 2 == 0)
	if h >= 0 or g >= 0: _show_rival(WildSim.Role.HUNTER if hunts else WildSim.Role.GRAZER, h if hunts else g, hunts)
	for w: int in Kin.WITS if not (fresh() or practising()) else {}:
		# the roar needs a mouth and heat sight needs eyes: without them there is nothing to press
		if w == k.generation and w > _said_wits and (w != Kin.SHOUT or k.can_roar()) and (w != Kin.WARMTH or k.can_heat()):
			hud.say(Kin.WITS[w].format({"special": "Y" if input.device == "pad" else WildInput.name_of(KEY_F)}), 4.0)
			_said_wits = w


## Three seconds of somebody else, and one sentence.
func _show_rival(role: int, family: int, hunts: bool) -> void:
	var who := view.glimpse_target(role)
	if who == null: return
	_glimpse = true
	camera.look_at_for(who, 3.0)
	hud.answered(family, hunts)


# --------------------------------------------------------------------- how it goes on

func _won() -> void:
	state = S.WON
	_play_input(false)
	Sfx.level("music_table", -17.0, 3.0)
	var e := _epoch
	var hearts := maxf(sim.hearts, 2.0)
	var count := clampi(sim.pack().size(), 3, 8)
	# first where the egg, what comes out of it and all of them are in the picture, then up until the land is a ball
	if camera.zoom > 0.4: create_tween().tween_property(camera, "zoom", 0.3, 0.9)
	view.win_side = camera.behold(view.goal_at())
	if lesson:
		lesson.finish()
		for what: String in WildHud.TEACH + ["cross"]: (knows.get_or_add("taught", {}) as Dictionary)[what] = true      # no need to hear it again
		knows.get_or_add("once", {})
	if lesson and not save.practised: await _wait(7.0)          # the first time everybody sees it all
	else: await _wait_or_key(4.9 if not lesson else 7.0, 1.5)   # least long enough to see what came out of the egg
	if e != _epoch: return
	if lesson:
		await _fade_to(1.0)
		if e == _epoch: _journey()
		return
	if at < plan.length - 1 and not settings.less_motion:
		camera.let_go()
		create_tween().tween_property(camera, "zoom", 1.0, 3.2).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		await _wait_or_key(2.9, 1.5)
	if e != _epoch: return
	await _fade_to(1.0)
	if e != _epoch: return
	if at < plan.length - 1: travel(at + 1, hearts, count)
	else: finish()


func _after_death() -> void:
	if sim.again():
		state = S.PLAY
		_clock = 0.0
		_play_input(true)                                  # a pause while they were all dead had taken it away
		return
	var e := _epoch
	state = S.WON
	hud.tell(words.line("over"), 5.0)                 # over whatever was still being said
	save.finish(line[line.size() - 1], false)
	await _wait_or_key(5.0)
	if e != _epoch: return
	await _fade_to(1.0)
	if e == _epoch: to_title()


## The last nest is empty. Everybody who got you here walks past.
func finish() -> void:
	_leave()
	state = S.ENDING
	save.finish(line[line.size() - 1], true)
	ending = WildEnding.new()
	add_child(ending)
	ending.less_motion = settings.less_motion
	ending.over.connect(func() -> void:
		await _fade_to(1.0)
		to_title())
	ending.begin(line, plan, studio)
	Sfx.level("music_table", -13.0)
	_fade_to(0.0)


## Put away whatever is up. Everything that waits for something checks the number this returns before it goes on.
func _leave() -> int:
	_epoch += 1
	_birth = false
	_play_input(false)
	for n: Node in [view, camera, hud, sound, ending, title, _odd, _card, lesson, guide]:
		if is_instance_valid(n): n.queue_free()
	view = null
	camera = null
	hud = null
	sound = null
	ending = null
	title = null
	_odd = null
	_card = null
	lesson = null
	guide = null
	sim = null
	shaper.close()
	planet.set_curl(0.0, Vector3.ZERO)
	globe.visible = false
	studio.look.place(Look.Place.TABLE)
	studio.rig.set_process(false)
	return _epoch


## Seconds of the game: the clock stands while the settings are open.
func _wait(t: float) -> void:
	var left := t
	while left > 0.0:
		await get_tree().process_frame
		if not settings.is_open: left -= get_process_delta_time()


## The same, and a key or a button ends it early, but never before `least` seconds. It takes a fresh press: one that skipped the
## screen before, or is still held from it, does not count.
func _wait_or_key(seconds: float, least := 0.6) -> void:
	var gone := 0.0
	var seen := -1
	while gone < seconds:
		await get_tree().process_frame
		if settings.is_open:
			seen = -1
			continue
		gone += get_process_delta_time()
		if gone < least: continue
		if seen < 0: seen = _presses
		elif _presses != seen: return


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or settings.is_open: return
	if event is InputEventKey and event.keycode not in [KEY_ESCAPE, KEY_F11]: _presses += 1
	elif event is InputEventJoypadButton and event.button_index != JOY_BUTTON_START: _presses += 1
	elif event is InputEventMouseButton and event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]: _presses += 1


func _fade_to(a: float, t := 0.28) -> void:
	if _fade_tween: _fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "modulate:a", a, t)
	await get_tree().create_timer(t).timeout
	await get_tree().process_frame                         # the last step of the tween comes after the timer: now the full paper has been drawn
