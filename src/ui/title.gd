class_name Title
extends Node3D
## The title: "Null Gene" with the first "e" of Gene missing, drawn as a dashed outline (the only dashed thing on screen).
## Press the dark button, the gap, Enter or Space: the letter comes in as clay, the word jumps, the other letters fall away.
##
## Use:  var t := Title.new(); parent.add_child(t); t.setup(studio.rig, looks, has_save); t.begin()
## Signals: started (the letter sat; the word is about to fall: pull the camera back now, the owner moves it),
##          finished (the letters are gone; free this node), settings_requested, quit_requested, start_over (confirmed).
## The camera belongs to this node while the title is up (begin() frames the ball); the owner takes it on `started`.

signal started
signal finished
signal settings_requested
signal quit_requested
signal start_over

const TEXT := Ink.INK
const WORD := "Null Gene"
const MISSING := 6               # index of the first "e" of Gene
const SIZE := 200
const CENTRE_Y := 430.0
const DASH := 15.0
const GAP := 11.0

var rig: CameraRig
var looks: Looks
var has_save := false
var less_motion := false
var input_enabled := true

var _layer: CanvasLayer
var _word: _Word
var _font: Font
var _ball: CreatureView
var _time := 0.0
var _went := false
var _hover_gap := false
var _buttons: Array[Label] = []
var _small: Array[Label] = []         # the ones under the big button
var _round: Array[Label] = []         # everything the arrows go through
var _main: Label
var _focus: Label
var _moved := false
var _yes := false
var where := ""                       # "Island 3 of 5" for a saved run, set before setup()
var clay := Color(0, 0, 0, 0)         # the colour of the leader of that run; see-through for a ball not yet coloured
var _where: Label
var practice := ""                    # what the small button about the practice island says, set before setup(); "" for none
var practice_chosen := false          # it was pressed
var _confirm: Control
var _version: Label
var _lean := Vector2.ZERO


func setup(p_rig: CameraRig, p_looks: Looks, p_has_save: bool) -> void:
	rig = p_rig
	looks = p_looks
	has_save = p_has_save
	if is_inside_tree() and _layer == null:
		_build()


func _ready() -> void:
	if looks != null:
		_build()


func _build() -> void:
	position.y = Studio.TABLE_Y
	_font = load("res://assets/fonts/BagelFatOne-Regular.ttf")
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	_word = _Word.new()
	_word.title = self
	_word.set_anchors_preset(Control.PRESET_FULL_RECT)
	_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_word)
	_word.prepare(_font)
	_buttons.append(_button("Settings", Control.PRESET_BOTTOM_LEFT, 48.0, func() -> void: settings_requested.emit()))
	_buttons.append(_button("Quit", Control.PRESET_BOTTOM_RIGHT, -48.0, func() -> void: quit_requested.emit()))
	_main = _make_main()
	# which game this is, above Quit: whoever reports a fault is asked for it
	var v := Ink.dress(Label.new(), 20, Ink.LINE, "paper", Ink.SOFT)
	v.text = version()
	v.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	v.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	v.offset_left = -48.0
	v.offset_right = -48.0
	v.offset_top = -122.0
	v.offset_bottom = -88.0
	_layer.add_child(v)
	_version = v
	# the small ones under it, side by side
	if practice != "": _small.append(_button(practice, Control.PRESET_CENTER_BOTTOM, 0.0, _to_practice))
	if has_save: _small.append(_button("Start over", Control.PRESET_CENTER_BOTTOM, 0.0, _ask))
	var wide := 0.0
	for b in _small: wide += b.get_minimum_size().x + 26.0
	var x := -(wide - 26.0) * 0.5
	for b in _small:
		var w := b.get_minimum_size().x
		b.offset_left = x
		b.offset_right = x + w
		x += w + 26.0
	_buttons.append_array(_small)
	_round.append(_main)
	_round.append_array(_small)
	_round.append(_buttons[0])
	_round.append(_buttons[1])
	# the bare ball of the current species, pale, small, under the word
	var e := {"seed": looks.seed_text, "key": "0 000000 0,0,0", "balls": TableView.BALL_FORM}
	_ball = TableView.make_view(e)
	add_child(_ball)
	TableView.paint_bare(_ball)
	if clay.a > 0.0: _colour(FleshBody.vivid(clay))


func _colour(c: Color) -> void:
	for m: ShaderMaterial in _ball.kit.mats.values():
		if m == _ball.kit.mats["eye"]: continue
		m.set_shader_parameter("base_colour", c)
		m.set_shader_parameter("second_colour", c)


static func version() -> String: return "Version %s" % ProjectSettings.get_setting("application/config/version", "")


## The one thing to press: a dark button under the clay.
func _make_main() -> Label:
	var l := Ink.dress(Label.new(), 46, Ink.NAME, "ink")
	l.text = "Continue" if has_save else "Start"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	l.anchor_left = 0.5
	l.anchor_right = 0.5
	l.anchor_top = 1.0
	l.anchor_bottom = 1.0
	l.offset_left = -150.0
	l.offset_right = 150.0
	l.offset_top = -182.0
	l.offset_bottom = -98.0
	l.pivot_offset = Vector2(150.0, 42.0)
	(l.get_theme_stylebox("normal") as StyleBoxFlat).set_corner_radius_all(42)
	l.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: start())
	l.mouse_entered.connect(func() -> void: _to(l))
	_layer.add_child(l)
	if has_save and where != "":                     # which run that is, inside the button, under the word
		l.offset_top = -204.0
		l.pivot_offset = Vector2(150.0, 53.0)
		_room(l)
		_where = Ink.dress(Label.new(), 22)
		_where.text = where
		_where.add_theme_color_override("font_color", Ink.PAPER)
		_where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_where.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_where.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_where.offset_top = -40.0
		_where.offset_bottom = -10.0
		l.add_child(_where)
	return l


## The word moves up, to leave the line under it its place.
func _room(l: Label) -> void:
	(l.get_theme_stylebox("normal") as StyleBoxFlat).content_margin_bottom = 30.0


func _button(text: String, preset: int, x: float, on_click: Callable) -> Label:
	var l := Ink.dress(Label.new(), 24, Ink.LINE, "paper")
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_preset(preset)
	var w := l.get_minimum_size().x
	match preset:
		Control.PRESET_BOTTOM_LEFT:
			l.offset_left = x
			l.offset_right = x + w
		Control.PRESET_BOTTOM_RIGHT:
			l.offset_left = x - w
			l.offset_right = x
			l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_:
			l.offset_left = x - w * 0.5
			l.offset_right = x + w * 0.5
	l.offset_top = -74.0
	l.offset_bottom = -32.0
	l.set_meta("do", on_click)
	l.gui_input.connect(func(ev: InputEvent) -> void:
		if input_enabled and not _went and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			on_click.call())
	l.mouse_entered.connect(func() -> void: _to(l))
	_layer.add_child(l)
	return l


## The one Enter means now: under the mouse, or chosen with the arrows or the cross.
func _to(l: Label) -> void:
	_focus = l
	for b in _round:
		if b == _main: Ink.dress(b, 46, Ink.NAME, "ink", Ink.WARM if b == l and _moved else Ink.INK)
		else: Ink.dress(b, 24, Ink.LINE, "ink" if b == l else "paper")
	(_main.get_theme_stylebox("normal") as StyleBoxFlat).set_corner_radius_all(42)
	if _where: _room(_main)
	_moved = true


func _step(way: int) -> void:
	if _confirm:
		_yes = not _yes
		_show_answer()
		return
	var on: Array[Label] = _round
	_to(on[posmod(maxi(on.find(_focus), 0) + way, on.size())])


func _press() -> void:
	if _confirm: _answer(_yes)
	elif _focus == null or _focus == _main: start()
	else: (_focus.get_meta("do") as Callable).call()


## The practice island instead of the journey, or the journey without it: the owner looks at `practise` when the title is over.
func _to_practice() -> void:
	if _went: return
	practice_chosen = true
	start()


func _ask() -> void:
	if _confirm:
		return
	_yes = false
	_confirm = HBoxContainer.new()
	_confirm.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_confirm.offset_left = -560.0
	_confirm.offset_right = 560.0
	_confirm.offset_top = -164.0
	_confirm.offset_bottom = -112.0
	(_confirm as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	(_confirm as HBoxContainer).add_theme_constant_override("separation", 30)
	var q := Ink.dress(Label.new(), 28)
	q.text = "Start over and lose your current run?"
	_confirm.add_child(q)
	for pair in [["Cancel", false], ["Start over", true]]:
		var b := Ink.dress(Label.new(), 28, Ink.LINE, "paper")
		b.text = pair[0]
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var yes: bool = pair[1]
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_answer(yes))
		b.mouse_entered.connect(func() -> void:
			_yes = yes
			_show_answer())
		_confirm.add_child(b)
	_layer.add_child(_confirm)
	_show_answer()
	_main.visible = false
	for b in _small: b.modulate.a = 0.0


func _show_answer() -> void:
	Ink.dress(_confirm.get_child(1), 28, Ink.LINE, "paper" if _yes else "ink")
	Ink.dress(_confirm.get_child(2), 28, Ink.LINE, "ink" if _yes else "paper")


func _answer(yes: bool) -> void:
	if _confirm:
		_confirm.queue_free()
		_confirm = null
	_main.visible = true
	for b in _small: b.modulate.a = 1.0
	if yes:
		_main.text = "Start"
		if _where:                                   # the run is gone, and with it what was said about it
			_where.queue_free()
			_where = null
			_main.offset_top = -182.0
			_main.pivot_offset = Vector2(150.0, 42.0)
			(_main.get_theme_stylebox("normal") as StyleBoxFlat).content_margin_bottom = -1.0
		TableView.paint_bare(_ball)
		start_over.emit()
	_to(_main)


## True while "Erase your progress?" is asked.
func asking() -> bool:
	return _confirm != null


func begin() -> void:
	_went = false
	var ball := to_global(Vector3(0, 0.55, 0))
	rig.frame(ball + Vector3(0, 1.0, 0), 10.9, 0.0, 24.0, 0.0)


# --------------------------------------------------------------------------------------------- the click

## The word, in screen pixels: where the gap is.
func gap_rect() -> Rect2:
	return _word.gap_rect()


## The whole word, for clicks and hover: whoever misses the gap still means it.
func word_rect() -> Rect2:
	return _word.word_rect().grow(24.0)


func start() -> void:
	if _went or not input_enabled:
		return
	_went = true
	TableSound.play("sfx_press", 1.0, -5.0)
	_word.come_in(less_motion)
	var wait := 0.45 + 0.5 if not less_motion else 0.25
	var tw := create_tween()
	tw.tween_interval(wait)
	tw.tween_callback(func() -> void:
		started.emit()
		_word.fall(less_motion))
	tw.tween_interval(0.5 if less_motion else 1.5)
	tw.tween_callback(func() -> void: finished.emit())
	for b in _buttons + [_main, _version]:
		create_tween().tween_property(b, "modulate:a", 0.0, 0.3)
	if _confirm:
		_confirm.queue_free()
		_confirm = null


func _unhandled_input(event: InputEvent) -> void:
	if _went or not input_enabled:
		return
	if event is InputEventMouseMotion:
		_hover_gap = word_rect().has_point((event as InputEventMouseMotion).position)
		_word.creeping = _hover_gap and not less_motion
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and word_rect().has_point(mb.position):
			start()
	elif event is InputEventJoypadButton:
		var b := event as InputEventJoypadButton
		if not b.pressed: return
		if b.button_index in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT]: _step(1)
		elif b.button_index in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT]: _step(-1)
		elif b.button_index == JOY_BUTTON_A: _press()
		elif _confirm != null: _answer(false)
		elif b.button_index == JOY_BUTTON_START: start()
		elif b.button_index == JOY_BUTTON_B: _to_settings()
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_press()
		elif k.pressed and k.keycode in [KEY_DOWN, KEY_RIGHT, KEY_TAB]: _step(1)
		elif k.pressed and k.keycode in [KEY_UP, KEY_LEFT]: _step(-1)
		elif k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
			if _confirm: _answer(false)
			else: _to_settings()


func _to_settings() -> void:
	get_viewport().set_input_as_handled()          # the settings page hears it next and would shut again at once
	settings_requested.emit()


func _process(delta: float) -> void:
	_time += delta
	if _ball == null:
		return
	# no eyes yet, so it leans towards the cursor
	var vp := get_viewport().get_visible_rect().size
	var m := get_viewport().get_mouse_position()
	var want := Vector2((m.x - vp.x * 0.5) / (vp.x * 0.5), (m.y - vp.y * 0.6) / (vp.y * 0.5)).limit_length(1.0)
	_lean = _lean.lerp(want, 1.0 - exp(-5.0 * delta))
	_ball.rotation = Vector3(_lean.y * 0.05, 0.0, -_lean.x * 0.07)
	_ball.pose({"dt": delta, "time": _time, "state": RunRecord.State.WAIT})
	_word.queue_redraw()
	# it breathes, so that the eye goes there
	if not _went: _main.scale = Vector2.ONE * (1.0 if less_motion else (1.05 if _focus == _main and _moved else 1.0) + 0.018 * sin(_time * 2.6))


# ----------------------------------------------------------------------------------------------- the word

class _Word extends Control:
	var title: Title
	var font: Font
	var xs: Array[float] = []             # left edge of each letter
	var widths: Array[float] = []
	var baseline := 0.0
	var origin_x := 0.0
	var contours: Array[PackedVector2Array] = []   # the missing letter's outline, relative to its own origin on the baseline
	var creeping := false
	var jump := 0.0                        # the whole word, up
	var fall_t: Array[float] = []          # per letter: seconds since it began to fall, -1 = not yet
	var coming := -1.0                     # the new letter: 0 far right .. 1 sat; -1 = not coming
	var fell := false
	var _phase := 0.0
	var _ascent := 0.0

	func prepare(f: Font) -> void:
		font = f
		for k in WORD.length(): fall_t.append(-1.0)
		_place()
		resized.connect(_place)
		contours = _clean(_outline_of("e"))

	## Where every letter stands, in this window as it is now. What is falling goes on falling.
	func _place() -> void:
		var vp := size
		if vp.x < 100.0:
			vp = get_viewport().get_visible_rect().size
		var total := font.get_string_size(WORD, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
		origin_x = (vp.x - total) * 0.5
		_ascent = font.get_ascent(SIZE)
		var h := font.get_height(SIZE)
		baseline = CENTRE_Y - h * 0.5 + _ascent
		xs.clear()
		widths.clear()
		for k in WORD.length():
			xs.append(origin_x + font.get_string_size(WORD.substr(0, k), HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x)
			widths.append(font.get_string_size(WORD[k], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x)
		queue_redraw()

	## Only the outer contour of the letter; an inner counter only if it is big enough to stay clean as dashes.
	func _clean(all: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
		var out: Array[PackedVector2Array] = []
		var best := -1
		var area := 0.0
		for k in all.size():
			var r := _bounds(all[k])
			if r.get_area() > area:
				area = r.get_area()
				best = k
		for k in all.size():
			var r := _bounds(all[k])
			if k == best or (r.size.x > 30.0 and r.size.y > 30.0):
				out.append(all[k])
		return out

	func _bounds(poly: PackedVector2Array) -> Rect2:
		var r := Rect2(poly[0], Vector2.ZERO)
		for p in poly:
			r = r.expand(p)
		return r

	func gap_rect() -> Rect2:
		return Rect2(xs[MISSING], baseline - 160.0, widths[MISSING], 175.0)

	func word_rect() -> Rect2:
		var last := WORD.length() - 1
		return Rect2(xs[0], baseline - 160.0, xs[last] + widths[last] - xs[0], 175.0)

	## The letter's contours from the font, flattened. Empty if the font does not give them: then a dashed ring is used.
	func _outline_of(ch: String) -> Array[PackedVector2Array]:
		var out: Array[PackedVector2Array] = []
		var ts := TextServerManager.get_primary_interface()
		var rids := font.get_rids()
		if ts == null or rids.is_empty():
			return out
		var gi := ts.font_get_glyph_index(rids[0], SIZE, ch.unicode_at(0), 0)
		var c := ts.font_get_glyph_contours(rids[0], SIZE, gi)
		var pts: PackedVector3Array = c.get("points", PackedVector3Array())
		var ends: PackedInt32Array = c.get("contours", PackedInt32Array())
		var start := 0
		for e in ends:
			var ring: Array[Vector3] = []
			for k in range(start, e + 1):
				ring.append(pts[k])
			start = e + 1
			var poly := _flatten(ring)
			if poly.size() > 3:
				out.append(poly)
		return out

	# TrueType: z = 1 on the curve, 0 off it (quadratic). Two off-curve points in a row have an implied on-curve point between.
	func _flatten(ring: Array[Vector3]) -> PackedVector2Array:
		var poly := PackedVector2Array()
		var first := -1
		for k in ring.size():
			if ring[k].z > 0.5:
				first = k
				break
		if first < 0:
			return poly
		var pts: Array[Vector3] = []
		for k in ring.size():
			pts.append(ring[(first + k) % ring.size()])
		pts.append(pts[0])
		var cur := Vector2(pts[0].x, pts[0].y)
		poly.append(cur)
		var i := 1
		while i < pts.size():
			var p := pts[i]
			if p.z > 0.5:
				cur = Vector2(p.x, p.y)
				poly.append(cur)
				i += 1
				continue
			var ctrl := Vector2(p.x, p.y)
			var nx := pts[i + 1]
			var end: Vector2
			if nx.z > 0.5:
				end = Vector2(nx.x, nx.y)
				i += 2
			else:
				end = (ctrl + Vector2(nx.x, nx.y)) * 0.5
				i += 1
			for st in range(1, 9):
				var t := st / 8.0
				poly.append(cur.lerp(ctrl, t).lerp(ctrl.lerp(end, t), t))
			cur = end
		return poly

	func come_in(calm: bool) -> void:
		coming = 0.0
		var tw := create_tween()
		if calm:
			tw.tween_property(self, "coming", 1.0, 0.01)
		else:
			tw.tween_property(self, "coming", 1.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func() -> void:
			if not calm:
				var j := create_tween()
				j.tween_property(self, "jump", -22.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				j.tween_property(self, "jump", 0.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN))

	func fall(calm: bool) -> void:
		fell = true
		if calm:
			for k in fall_t.size():
				fall_t[k] = 9.0
			return
		for k in fall_t.size():
			get_tree().create_timer(0.07 * k).timeout.connect(func() -> void: fall_t[k] = 0.0)

	func _process(delta: float) -> void:
		for k in fall_t.size():
			if fall_t[k] >= 0.0:
				fall_t[k] += delta
		_phase += delta * 14.0 if creeping else 0.0

	func _draw() -> void:
		if font == null:
			return
		var fall_alpha := func(k: int) -> float:
			return 1.0 - clampf((fall_t[k] - 0.15) / 0.7, 0.0, 1.0) if fall_t[k] >= 0.0 else 1.0
		var drop := func(k: int) -> float:
			var t := maxf(fall_t[k], 0.0)
			return 0.5 * 2600.0 * t * t if fall_t[k] >= 0.0 else 0.0
		for k in WORD.length():
			if WORD[k] == " " or k == MISSING:
				continue
			var a: float = fall_alpha.call(k)
			if a <= 0.0:
				continue
			var c := TEXT
			c.a = a
			Ink.write(self, font, WORD[k], Vector2(xs[k], baseline + jump + float(drop.call(k))), SIZE, Color(c, 1.0), a, 0.0, false)
		# the missing letter
		if coming < 0.0:
			_draw_dashed(Vector2(xs[MISSING], baseline))
		else:
			var k := MISSING
			var a: float = fall_alpha.call(k)
			var x := xs[k] + (1.0 - coming) * 900.0
			var clay := title.looks.base
			var p := Vector2(x, baseline + jump + float(drop.call(k)))
			Ink.letter(self, font, p, "e", SIZE, clay, a)

	func _draw_dashed(at: Vector2) -> void:
		var ink := Color(0.17, 0.17, 0.18)
		if contours.is_empty():
			var centre := at + Vector2(widths[MISSING] * 0.5, -62.0)
			_dash_loop(_circle(centre, 62.0), ink)
			return
		for poly in contours:
			var moved := PackedVector2Array()
			for p in poly:
				moved.append(p + at)
			_dash_loop(moved, Color(ink, 0.7), 7.0, 6.0, 2.2)

	func _circle(c: Vector2, r: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for k in 48:
			out.append(c + Vector2(cos(TAU * k / 48.0), sin(TAU * k / 48.0)) * r)
		return out

	func _dash_loop(poly: PackedVector2Array, ink: Color, dash := DASH, gap := GAP, width := 4.5) -> void:
		var total := 0.0
		for k in poly.size():
			total += poly[k].distance_to(poly[(k + 1) % poly.size()])
		# a whole number of dashes round the loop; short loops (the eye of the e) get shorter dashes
		var count := maxf(roundf(total / (dash + gap)), 5.0)
		var period := total / count
		var on := period * dash / (dash + gap)
		var pos := -fposmod(_phase, period)       # creeps when hovered
		var n := poly.size()
		for k in n:
			var a := poly[k]
			var b := poly[(k + 1) % n]
			var l := a.distance_to(b)
			if l < 0.001:
				continue
			var d := (b - a) / l
			var s := 0.0
			while s < l:
				var ph := fposmod(pos + s, period)
				if ph < on:
					var e := minf(l, s + maxf(on - ph, 0.05))
					draw_line(a + d * s, a + d * e, ink, width, true)
					s = e
				else:
					s += maxf(period - ph, 0.05)
			pos += l
