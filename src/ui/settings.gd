class_name Settings
extends CanvasLayer
## Esc opens one plain column on the paper colour: Back, Less motion, Sound, Music, Full screen, Picture, Gentle islands, Controls, Back to the table, Back to title. No box.
## Controls turns the column into a list of what the mouse and the keys do; any click, Enter or Esc turns it back.
## Up and Down choose, Left and Right change, Enter confirms; the mouse does the same (click a line; click left or right half of a
## number to lower or raise it). Kept in user://settings.cfg (path set in the constructor, so tests use their own).
##
## Signals: changed(key, value) for "less_motion", "invert", "flash" (bool), "sound" (0..10), "music" (0..10), "look_speed" (1..10),
## "fullscreen" (bool), "picture" (-1 by itself, 0 light, 1 plain, 2 full); quit_requested (the line "Quit", asked about first on an island);
## opened, closed (Back or Esc), title_requested (the line "Back to title").
## The owner pauses playback on opened and resumes on closed. Esc anywhere is the owner's call: it calls toggle().
## F11 is handled here whether or not the column is open.

signal changed(key: String, value: Variant)
signal opened
signal closed
signal title_requested
signal table_requested
signal quit_requested

const PAPER := Ink.PAPER
const TEXT := Ink.INK
## what to press on keys and mouse, what to press on a gamepad, what it does. The page shows the column of the hands in use.
const HELP := [
	["On the island", "On the island", ""],
	["[WASD], mouse", "Left stick, right stick", "Walk and look around"],
	["Shift", "Right trigger", "Run"],
	["Space", "A", "Jump. With wings, hold it to glide"],
	["Click", "X", "Attack"],
	["[E]", "B", "Eat, build a nest, lay eggs, dig, pick things up"],
	["[F] or right-click", "Y", "Use your special part"],
	["[R] or middle-click", "D-pad right", "Switch to the next special part"],
	["[Q]", "LB", "Call your pack"],
	["[C] or Ctrl", "RB", "Crouch"],
	["Tab", "View", "Switch to the young one that has grown up"],
	["Scroll", "D-pad up and down", "Zoom"],
	["While you shape the body", "While you shape the body", ""],
	["Drag a picture", "", "Put that part on the body"],
	["Click a picture", "", "Grow a part you already have"],
	["Drag a part", "", "Move it. Away from the body takes it off"],
	["Drag a foot", "", "Set where the leg stands"],
	["Drag the body", "", "Reshape it. Hold Alt to pull out a new lump"],
	["Scroll on a part", "", "Length. With Shift thickness, with Ctrl bend"],
	["M, V, X", "", "Mirror, change shape, remove"],
	["Z", "", "Undo"],
	["", "D-pad left and right, A", "Choose a picture and put that part on"],
	["", "LB and RB", "Choose a part on the body"],
	["", "Left stick", "Move it"],
	["", "Triggers, D-pad up and down", "Thickness, length"],
	["", "X", "Take it off"],
	["", "Y", "Undo"],
	["Enter", "Start", "Done"],
	["1 and 2", "", "Choose the eggs"],
	["Anywhere", "Anywhere", ""],
	["Esc", "Start", "Pause and settings"],
	["F11", "", "Fullscreen"],
]
const LEAST := Vector2i(1024, 576)      # no window smaller than this
const PICTURES: Array[int] = [-1, 2, 1, 0]          # by itself, full, plain, light: the order Left and Right go through
const PICTURE_SAYS := {-1: "auto", 2: "high", 1: "medium", 0: "low"}
const DIM := Ink.SOFT
## one line under the column for the rows whose name does not say what they change
const ABOUT := {"less_motion": "Less shaking, flashing and camera flight.", "gentle": "You take less damage, stay fed longer and pay less for eggs.",
	"fresh": "Shows every key and every next step."}
const ROWS := ["back", "controls", "sound", "music", "look_speed", "invert", "fullscreen", "picture", "less_motion", "flash", "fresh", "gentle", "credits", "table", "title", "quit"]
const ITCH_URL := ""                    # the page of the game, once the owner gives it: then the credits offer a button to it
const ASK := {"title": "Main menu? You continue from the start of this island.", "quit": "Quit? You continue from the start of this island."}

var path := "user://settings.cfg"
var less_motion := false
var gentle := false                     # the islands have no beats: only the build decides
var fresh := false                      # somebody who has never played: every step explained, three islands
var asked := false                      # they have been asked about it
var sound := 8
var music := 6
var fullscreen := true
var look_speed := 5                     # 1..10, how fast the picture turns
var invert := false                     # up and down the other way round
var flash := true                       # the red at the edges when bitten
var picture := -1                       # Look.Q, or -1: full, and it steps down by itself when the machine cannot follow
var auto_level := -1                    # the level "by itself" found last time, -1 none
var auto_fast := false                  # and it ran faster than 58 pictures a second there
var _sized := false                     # the window has been given its size once
var is_open := false
var apply_display := true               # false in tests
var show_table := false                 # the owner shows "Back to the table" while there is a table to go back to
var help_open := false                  # the list of controls is shown instead of the column
var credits_open := false               # who made it, and where to say that something is broken
var _credits: Control
var show_title := true                  # the owner may hide the "Title" line on the title screen
var device := "keys"                     # "keys" or "pad": set by the owner when the page opens
var on_island := false                  # a run is under way: leaving it is asked about first
var asking := ""                        # "title" or "quit" while that question stands
var _yes := false
var _ask: VBoxContainer
var _stick := [0, 0]                    # where the left stick is pushed, across and up

var _help: Control
var _grid: GridContainer
var _sel := 0
var _rows: Array[Label] = []
var _about: Label
var _bg: ColorRect
var _col: VBoxContainer
var _font: Font
var _font_medium: Font


func _init(p_path := "user://settings.cfg") -> void:
	path = p_path
	layer = 50


func _ready() -> void:
	_font = load("res://assets/fonts/DMMono-Regular.ttf")
	_font_medium = load("res://assets/fonts/DMMono-Medium.ttf")
	load_file()
	_bg = ColorRect.new()
	_bg.color = PAPER
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bg)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.add_child(centre)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 14)
	_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(_col)
	for k in ROWS.size():
		var l := Label.new()
		Ink.dress(l, 34)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		l.gui_input.connect(_row_input.bind(k))
		l.mouse_entered.connect(func() -> void:
			_sel = k
			_refresh())
		_col.add_child(l)
		_rows.append(l)
	_about = Label.new()
	Ink.dress(_about, 22, Ink.LINE, "", DIM)
	_about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_about.custom_minimum_size.y = 34.0              # the column does not jump when the line comes and goes
	_col.add_child(_about)
	_make_help()
	_make_credits()
	_make_ask()
	_bg.visible = false
	_refresh()
	apply_all()


## The list of controls: what to do on the left, what it does on the right.
func _make_help() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 24)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 48)
	_grid.add_theme_constant_override("v_separation", 3)
	box.add_child(_grid)
	var back := Label.new()
	back.text = "> Back <"
	Ink.dress(back, 34)
	back.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(back)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_STOP
	centre.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	centre.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			show_help(false))
	for c: Control in [box, _grid]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(box)
	_bg.add_child(centre)
	_help = centre
	_help.visible = false


## The rows of the page for the hands in use. Somebody who has never played has no zoom.
func help_rows() -> Array:
	var col := 1 if device == "pad" else 0
	var out := []
	for r: Array in HELP:
		if r[col] == "" or (fresh and r[2] == "Zoom"): continue
		out.append([WildInput.printed(r[col]).replace("[", "").replace("]", ""), r[2]])
	return out


func _fill_help() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	for r: Array in help_rows():
		var head: bool = r[1] == ""
		for k in 2:
			var l := Label.new()
			l.text = r[k]
			Ink.dress(l, 28 if head else 22, Ink.NAME if head else Ink.LINE)
			if head:
				l.custom_minimum_size.y = 46.0
				l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			_grid.add_child(l)


## Who made it and with what, the licences, and where to say that something is broken. Any click, Enter or Esc turns it back.
func _make_credits() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var rows: Array = [[WildEnding.BY, 34, Ink.NAME], [WildEnding.WITH, 26, Ink.LINE], ["", 26, Ink.LINE]]
	for t: String in WildEnding.THANKS: rows.append([t, 22, Ink.LINE])
	rows.append_array([[WildEnding.LICENCES, 22, Ink.LINE], ["", 26, Ink.LINE], ["Found something broken? Write it in the comments on the itch.io page.", 24, Ink.LINE], [Title.version(), 20, Ink.LINE]])
	for r: Array in rows:
		var l := Ink.dress(Label.new(), r[1], r[2])
		l.text = r[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	if ITCH_URL != "":
		var page := Ink.dress(Label.new(), 26, Ink.LINE, "paper")
		page.text = "Open the itch.io page"
		page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		page.mouse_filter = Control.MOUSE_FILTER_STOP
		page.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		page.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: OS.shell_open(ITCH_URL))
		box.add_child(page)
	var back := Ink.dress(Label.new(), 34)
	back.text = "> Back <"
	back.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(back)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_STOP
	centre.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	centre.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: show_credits(false))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(box)
	_bg.add_child(centre)
	_credits = centre
	_credits.visible = false


func show_credits(on: bool) -> void:
	credits_open = on
	_credits.visible = on
	_col.visible = not on


func show_help(on: bool) -> void:
	if on: _fill_help()
	help_open = on
	_help.visible = on
	_col.visible = not on


## "Quit? You continue from the start of this island." with Cancel and the word itself under it.
func _make_ask() -> void:
	_ask = VBoxContainer.new()
	_ask.add_theme_constant_override("separation", 40)
	var q := Ink.dress(Label.new(), 30)
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ask.add_child(q)
	var two := HBoxContainer.new()
	two.alignment = BoxContainer.ALIGNMENT_CENTER
	two.add_theme_constant_override("separation", 30)
	for yes: bool in [false, true]:
		var b := Label.new()
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: _answer(yes))
		b.mouse_entered.connect(func() -> void:
			_yes = yes
			_show_ask())
		two.add_child(b)
	_ask.add_child(two)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(_ask)
	_bg.add_child(centre)
	_ask.visible = false


func _show_ask() -> void:
	(_ask.get_child(0) as Label).text = ASK[asking]
	var two := _ask.get_child(1)
	(two.get_child(0) as Label).text = "Cancel"
	(two.get_child(1) as Label).text = "Quit" if asking == "quit" else "Main menu"
	for k in 2: Ink.dress(two.get_child(k), 30, Ink.LINE, "ink" if _yes == (k == 1) else "paper")


func ask(what: String) -> void:
	asking = what
	_yes = false
	_col.visible = false
	_ask.visible = true
	_show_ask()


func _answer(yes: bool) -> void:
	var what := asking
	asking = ""
	_ask.visible = false
	_col.visible = true
	if yes: _leave_by(what)


func _leave_by(what: String) -> void:
	if what == "quit": quit_requested.emit()
	else:
		close()
		title_requested.emit()


# ---------------------------------------------------------------------------------- values

func load_file() -> void:
	var c := ConfigFile.new()
	if c.load(path) != OK:
		return
	less_motion = bool(c.get_value("game", "less_motion", less_motion)) if c.get_value("game", "less_motion", false) is bool else false
	gentle = bool(c.get_value("game", "gentle", gentle)) if c.get_value("game", "gentle", false) is bool else false
	asked = c.has_section_key("game", "fresh") and c.get_value("game", "fresh") is bool
	fresh = asked and bool(c.get_value("game", "fresh", false))
	sound = clampi(int(c.get_value("game", "sound", sound)), 0, 10)
	look_speed = clampi(int(c.get_value("game", "look_speed", look_speed)), 1, 10) if c.get_value("game", "look_speed", 5) is int else 5
	invert = bool(c.get_value("game", "invert", invert)) if c.get_value("game", "invert", false) is bool else false
	flash = bool(c.get_value("game", "flash", flash)) if c.get_value("game", "flash", true) is bool else true
	music = clampi(int(c.get_value("game", "music", music)), 0, 10)
	fullscreen = bool(c.get_value("game", "fullscreen", fullscreen)) if c.get_value("game", "fullscreen", true) is bool else true
	picture = clampi(int(c.get_value("game", "picture", picture)), -1, 2)
	auto_level = clampi(int(c.get_value("game", "auto_level", -1)), -1, 2) if c.get_value("game", "auto_level", -1) is int else -1
	auto_fast = bool(c.get_value("game", "auto_fast", false)) if c.get_value("game", "auto_fast", false) is bool else false


func save_file() -> bool:
	var c := ConfigFile.new()
	c.set_value("game", "less_motion", less_motion)
	c.set_value("game", "gentle", gentle)
	if asked: c.set_value("game", "fresh", fresh)
	c.set_value("game", "sound", sound)
	c.set_value("game", "look_speed", look_speed)
	c.set_value("game", "invert", invert)
	c.set_value("game", "flash", flash)
	c.set_value("game", "music", music)
	c.set_value("game", "fullscreen", fullscreen)
	c.set_value("game", "picture", picture)
	c.set_value("game", "auto_level", auto_level)
	c.set_value("game", "auto_fast", auto_fast)
	return c.save(path) == OK


## dB for the owner's mixer: before the level of each sound. 0 is silent.
static func to_db(v: int) -> float:
	return -80.0 if v <= 0 else linear_to_db(float(v) / 10.0)


## What "by itself" found, for the next start. Nobody has to hear of it.
func remember_level(level: int, fast: bool) -> void:
	auto_level = clampi(level, -1, 2)
	auto_fast = fast
	save_file()


## 80 per cent of the usable screen, in the middle of it.
static func window_for(screen: Rect2i) -> Rect2i:
	var size := Vector2i(Vector2(screen.size) * 0.8).max(LEAST)
	return Rect2i(screen.position + (screen.size - size) / 2, size)


func apply_all() -> void:
	if apply_display:
		_apply_fullscreen()


func _apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	get_window().min_size = LEAST
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	var changed_mode := DisplayServer.window_get_mode() != want
	if changed_mode:
		DisplayServer.window_set_mode(want)
	# a window of the full 1920 x 1080 would be larger than many screens
	if want == DisplayServer.WINDOW_MODE_WINDOWED and (changed_mode or not _sized):
		var r := window_for(DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()))
		DisplayServer.window_set_size(r.size)
		DisplayServer.window_set_position(r.position)
	_sized = true


func set_value(key: String, value: Variant) -> void:
	match key:
		"less_motion":
			if less_motion == bool(value):
				return
			less_motion = bool(value)
		"gentle":
			if gentle == bool(value):
				return
			gentle = bool(value)
		"fresh":
			if asked and fresh == bool(value):
				return
			fresh = bool(value)
			asked = true
		"invert":
			if invert == bool(value):
				return
			invert = bool(value)
		"flash":
			if flash == bool(value):
				return
			flash = bool(value)
		"look_speed":
			var v := clampi(int(value), 1, 10)
			if v == look_speed:
				return
			look_speed = v
		"sound":
			var v := clampi(int(value), 0, 10)
			if v == sound:
				return
			sound = v
		"music":
			var v := clampi(int(value), 0, 10)
			if v == music:
				return
			music = v
		"fullscreen":
			if fullscreen == bool(value):
				return
			fullscreen = bool(value)
			if apply_display:
				_apply_fullscreen()
		"picture":
			var v := clampi(int(value), -1, 2)
			if v == picture:
				return
			picture = v
			if v < 0:                    # chosen anew: start at full again and find out afresh
				auto_level = -1
				auto_fast = false
		_:
			return
	save_file()
	_refresh()
	changed.emit(key, get(key))


func text_of(row: String) -> String:
	match row:
		"back": return "Continue playing" if show_title else "Back"
		"less_motion": return "Reduce motion: %s" % ("on" if less_motion else "off")
		"sound": return "-  Sound: %d  +" % sound
		"look_speed": return "-  Look speed: %d  +" % look_speed
		"invert": return "Invert up and down: %s" % ("on" if invert else "off")
		"flash": return "Red flash when bitten: %s" % ("on" if flash else "off")
		"quit": return "Quit"
		"credits": return "Credits"
		"music": return "-  Music: %d  +" % music
		"fullscreen": return "Fullscreen: %s" % ("on" if fullscreen else "off")
		"picture": return "Graphics: %s" % PICTURE_SAYS[picture]
		"gentle": return "Easy mode: %s" % ("on" if gentle else "off")
		"fresh": return "New player help: %s" % ("on" if fresh else "off")
		"controls": return "Controls"
		"table": return "Back to the table"
		"title": return "Main menu"
	return ""


# ---------------------------------------------------------------------------------- the column

func open() -> void:
	if is_open:
		return
	is_open = true
	_sel = 0
	asking = ""
	_ask.visible = false
	_stick = [0, 0]
	show_credits(false)
	show_help(false)
	_bg.visible = true
	_refresh()
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	asking = ""
	_bg.visible = false
	closed.emit()


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func _visible_rows() -> Array:
	var out := ROWS.duplicate()
	if not show_title:
		out.erase("title")
	if not show_table:
		out.erase("table")
	return out


func _refresh() -> void:
	if _rows.is_empty():
		return
	var vis := _visible_rows()
	for k in ROWS.size():
		var l := _rows[k]
		l.visible = ROWS[k] in vis
		var on := k == _sel
		l.text = ("> " if on else "  ") + text_of(ROWS[k]) + (" <" if on else "  ")
		Ink.dress(l, 34, Ink.LINE, "", TEXT if on else DIM)
	_about.text = ABOUT.get(ROWS[_sel], "")


func _change(row: String, dir: int) -> void:
	match row:
		"less_motion": set_value("less_motion", not less_motion)
		"gentle": set_value("gentle", not gentle)
		"fresh": set_value("fresh", not fresh)
		"sound":
			var was := sound
			set_value("sound", sound + dir)
			if sound != was: Sfx.play("sfx_press")          # so that the new level is heard
		"look_speed": set_value("look_speed", look_speed + dir)
		"invert": set_value("invert", not invert)
		"flash": set_value("flash", not flash)
		"music": set_value("music", music + dir)
		"fullscreen": set_value("fullscreen", not fullscreen)
		"picture": set_value("picture", PICTURES[posmod(PICTURES.find(picture) + dir, PICTURES.size())])


func _confirm(row: String) -> void:
	match row:
		"back": close()
		"controls": show_help(true)
		"credits": show_credits(true)
		"table":
			close()
			table_requested.emit()
		"title", "quit":
			if on_island: ask(row)
			else: _leave_by(row)
		_: _change(row, 1)


func _row_input(event: InputEvent, k: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_sel = k
		var row: String = ROWS[k]
		if row in ["sound", "music", "look_speed"]:
			var l := _rows[k]
			var right: bool = (event as InputEventMouseButton).position.x > l.size.x * 0.5
			_change(row, 1 if right else -1)
		else:
			_confirm(row)


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event is InputEventJoypadMotion and (event as InputEventJoypadMotion).axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		_stick_moved(event as InputEventJoypadMotion)
		get_viewport().set_input_as_handled()
		return
	if is_open and event is InputEventJoypadButton and event.pressed:
		_pad((event as InputEventJoypadButton).button_index)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_F11:
			set_value("fullscreen", not fullscreen)
			get_viewport().set_input_as_handled()
			return
		if not is_open:
			return
		if help_open or credits_open:
			if k.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				show_credits(false)
				show_help(false)
			get_viewport().set_input_as_handled()
			return
		if asking != "":
			match k.keycode:
				KEY_ESCAPE: _answer(false)
				KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: _answer(_yes)
				KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
					_yes = not _yes
					_show_ask()
			get_viewport().set_input_as_handled()
			return
		var vis := _visible_rows()
		match k.keycode:
			KEY_ESCAPE:
				close()
			KEY_UP:
				_sel = _step(-1, vis)
			KEY_DOWN:
				_sel = _step(1, vis)
			KEY_LEFT:
				_change(ROWS[_sel], -1)
			KEY_RIGHT:
				_change(ROWS[_sel], 1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				_confirm(ROWS[_sel])
		_refresh()
		get_viewport().set_input_as_handled()


## The left stick as the cross: one step for every push.
func _stick_moved(e: InputEventJoypadMotion) -> void:
	var up := 0 if e.axis == JOY_AXIS_LEFT_X else 1
	var now: int = _stick[up]
	if absf(e.axis_value) < 0.3: now = 0
	elif absf(e.axis_value) > 0.5: now = 1 if e.axis_value > 0.0 else -1
	if now == _stick[up]: return
	_stick[up] = now
	if now == 0: return
	if up == 1: _pad(JOY_BUTTON_DPAD_DOWN if now > 0 else JOY_BUTTON_DPAD_UP)
	else: _pad(JOY_BUTTON_DPAD_RIGHT if now > 0 else JOY_BUTTON_DPAD_LEFT)


## The same with a pad: the cross chooses and changes, A confirms, B or Start goes back.
func _pad(b: JoyButton) -> void:
	if help_open or credits_open:
		if b in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START]:
			show_credits(false)
			show_help(false)
		return
	if asking != "":
		match b:
			JOY_BUTTON_B, JOY_BUTTON_START: _answer(false)
			JOY_BUTTON_A: _answer(_yes)
			JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
				_yes = not _yes
				_show_ask()
		return
	match b:
		JOY_BUTTON_B, JOY_BUTTON_START: close()
		JOY_BUTTON_DPAD_UP: _sel = _step(-1, _visible_rows())
		JOY_BUTTON_DPAD_DOWN: _sel = _step(1, _visible_rows())
		JOY_BUTTON_DPAD_LEFT: _change(ROWS[_sel], -1)
		JOY_BUTTON_DPAD_RIGHT: _change(ROWS[_sel], 1)
		JOY_BUTTON_A: _confirm(ROWS[_sel])
	_refresh()


func _step(dir: int, vis: Array) -> int:
	var k := _sel
	for _i in ROWS.size():
		k = posmod(k + dir, ROWS.size())
		if ROWS[k] in vis:
			return k
	return _sel
