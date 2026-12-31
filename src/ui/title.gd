class_name Title
extends Node3D
## The title: "Null Gene" with the first "e" of Gene missing, drawn as a dashed outline (the only dashed thing on screen).
## Click the gap, press Enter or Space: the letter comes in as clay, the word jumps, the other letters fall away.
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

const TEXT := Color("#2B2B2E")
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
var _font_regular: Font
var _ball: CreatureView
var _time := 0.0
var _went := false
var _hover_gap := false
var _buttons: Array[Label] = []
var _confirm: Control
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
	_font_regular = load("res://assets/fonts/DMMono-Regular.ttf")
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
	if has_save:
		_buttons.append(_button("Start over", Control.PRESET_CENTER_BOTTOM, 0.0, _ask))
	# the bare ball of the current species, pale, small, under the word
	var e := {"seed": looks.seed_text, "key": "0 000000 0,0,0", "balls": TableView.BALL_FORM}
	_ball = TableView.make_view(e)
	add_child(_ball)
	TableView.paint_bare(_ball)


func _button(text: String, preset: int, x: float, on_click: Callable) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font_regular)
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", TEXT)
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	l.set_anchors_preset(preset)
	var w := 160.0
	match preset:
		Control.PRESET_BOTTOM_LEFT:
			l.offset_left = x
			l.offset_right = x + w
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		Control.PRESET_BOTTOM_RIGHT:
			l.offset_left = x - w
			l.offset_right = x
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_:
			l.offset_left = x - w * 0.5
			l.offset_right = x + w * 0.5
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.offset_top = -64.0
	l.offset_bottom = -30.0
	l.gui_input.connect(func(ev: InputEvent) -> void:
		if input_enabled and not _went and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			on_click.call())
	l.mouse_entered.connect(func() -> void: l.add_theme_color_override("font_color", Color(0.05, 0.05, 0.06)))
	l.mouse_exited.connect(func() -> void: l.add_theme_color_override("font_color", TEXT))
	_layer.add_child(l)
	return l


func _ask() -> void:
	if _confirm:
		return
	_confirm = HBoxContainer.new()
	_confirm.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_confirm.offset_left = -460.0
	_confirm.offset_right = 460.0
	_confirm.offset_top = -150.0
	_confirm.offset_bottom = -100.0
	(_confirm as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	(_confirm as HBoxContainer).add_theme_constant_override("separation", 40)
	var q := Label.new()
	q.text = "Erase your progress?"
	q.add_theme_font_override("font", _font_regular)
	q.add_theme_font_size_override("font_size", 26)
	q.add_theme_color_override("font_color", TEXT)
	_confirm.add_child(q)
	for pair in [["Keep playing", false], ["Start over", true]]:
		var b := Label.new()
		b.text = pair[0]
		b.add_theme_font_override("font", _font_regular)
		b.add_theme_font_size_override("font_size", 26)
		b.add_theme_color_override("font_color", TEXT)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var yes: bool = pair[1]
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_answer(yes))
		b.mouse_entered.connect(func() -> void: b.add_theme_color_override("font_color", Color(0.05, 0.05, 0.06)))
		b.mouse_exited.connect(func() -> void: b.add_theme_color_override("font_color", TEXT))
		_confirm.add_child(b)
	_layer.add_child(_confirm)
	for b in _buttons:
		b.modulate.a = 0.0 if b.text == "Start over" else 1.0


func _answer(yes: bool) -> void:
	if _confirm:
		_confirm.queue_free()
		_confirm = null
	for b in _buttons:
		b.modulate.a = 1.0
	if yes:
		start_over.emit()


## True while "Erase your progress?" is asked.
func asking() -> bool:
	return _confirm != null


var _old_angular := -1.0


func _exit_tree() -> void:
	if _old_angular >= 0.0 and rig and is_instance_valid(rig) and rig.key:
		rig.key.light_angular_distance = _old_angular


func begin() -> void:
	_went = false
	# far from the camera a wide soft light makes the contact shadow grainy; a tighter one reads clean at this distance
	if rig.key and _old_angular < 0.0:
		_old_angular = rig.key.light_angular_distance
		rig.key.light_angular_distance = 0.7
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
	for b in _buttons:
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
		if b.pressed and _confirm != null: _answer(b.button_index == JOY_BUTTON_A)
		elif b.pressed and b.button_index in [JOY_BUTTON_A, JOY_BUTTON_START]: start()
		elif b.pressed and b.button_index == JOY_BUTTON_B: _to_settings()
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			if _confirm == null:
				start()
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
		var vp := size
		if vp.x < 100.0:
			vp = title.get_viewport().get_visible_rect().size
		var total := font.get_string_size(WORD, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
		origin_x = (vp.x - total) * 0.5
		_ascent = font.get_ascent(SIZE)
		var h := font.get_height(SIZE)
		baseline = CENTRE_Y - h * 0.5 + _ascent
		for k in WORD.length():
			xs.append(origin_x + font.get_string_size(WORD.substr(0, k), HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x)
			widths.append(font.get_string_size(WORD[k], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x)
			fall_t.append(-1.0)
		contours = _clean(_outline_of("e"))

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
			draw_string(font, Vector2(xs[k], baseline + jump + float(drop.call(k))), WORD[k], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, c)
		# the missing letter
		if coming < 0.0:
			_draw_dashed(Vector2(xs[MISSING], baseline))
		else:
			var k := MISSING
			var a: float = fall_alpha.call(k)
			var x := xs[k] + (1.0 - coming) * 900.0
			var clay := title.looks.base
			clay.a = a
			var p := Vector2(x, baseline + jump + float(drop.call(k)))
			draw_string(font, p, "e", HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, clay)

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
			_dash_loop(moved, ink, 8.0, 6.0, 3.4)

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
