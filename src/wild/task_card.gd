class_name TaskCard
extends CanvasLayer
## The card at the top of the screen: one thing to do now. For somebody who has never played it also shows where the key is: a small
## drawing of keyboard and mouse, with the key to press standing out, and going down when it is pressed.
## Lesson (the practice island) and Guide (every other island, for new players) say what stands on it.

const KEYS := {                               # x, y and width in keys
	"Tab": [KEY_TAB, 0.0, 0.0, 1.5], "Q": [KEY_Q, 1.5, 0.0, 1.0], "W": [KEY_W, 2.5, 0.0, 1.0], "E": [KEY_E, 3.5, 0.0, 1.0],
	"A": [KEY_A, 1.75, 1.0, 1.0], "S": [KEY_S, 2.75, 1.0, 1.0], "D": [KEY_D, 3.75, 1.0, 1.0],
	"Shift": [KEY_SHIFT, 0.0, 2.0, 1.95], "Space": [KEY_SPACE, 1.75, 3.0, 3.1],
}
const KEY := 41.0                             # a key at 1080 lines
const PICTURE := Vector2(300.0, 164.0)        # keyboard and mouse together

var hud: WildHud
var input: WildInput
var shaper: Shaper
var less_motion := false
var fresh := false                            # somebody who has never played: the drawing, and one thing at a time
var _page := Control.new()
var _big: Font = load("res://assets/fonts/%s.ttf" % Ink.NAME)
var _small: Font = load("res://assets/fonts/%s.ttf" % Ink.LINE)
var _says := ""                       # what stands there now
var _shown: Array = []                # its words: [title, line with keys, line with a pad, the keys of the drawing]
var _a := 0.0
var _table := false
var _beat := 0.0


func _init() -> void:
	layer = 12
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.draw.connect(_paint)
	add_child(_page)


## Overridden: which text belongs there now ("" none), its words, how far it is as (this one, all), and where to go.
func _wanted() -> String: return ""
func _words(_key: String) -> Array: return []
func _dots() -> Vector2i: return Vector2i.ZERO
func _foot() -> String: return ""
func where() -> Vector2: return Vector2.INF


## While the studio table is open it lies behind the pictures of the parts.
func table(on: bool) -> void:
	_table = on
	layer = 12 if not on else 8


func _process(dt: float) -> void:
	_beat += dt
	var want := _wanted()
	if want != _says:
		_a = move_toward(_a, 0.0, dt * 6.0)
		if _a <= 0.0: _says = want
	elif _says != "": _a = move_toward(_a, 1.0, dt * 4.0)
	if _says != "" and (want == _says or _shown.is_empty()): _shown = _words(_says)
	_page.queue_redraw()


func _keys() -> bool: return input == null or input.device == "keys"


func _paint() -> void:
	var k := minf(_page.size.x / 1920.0, _page.size.y / 1080.0)
	var mid := _page.size.x * 0.5
	if _says != "" and _a > 0.01 and not _shown.is_empty():
		var line: String = _shown[1 if _keys() else 2]
		var lift := 0.0 if less_motion else (1.0 - _a) * -12.0 * k
		if _table: _strip(str(_shown[0]), line, mid, lift, k)
		else: _card(str(_shown[0]), line, mid, lift, k)
	if not _table and _foot() != "": _paint_foot(k)


func _paint_foot(k: float) -> void:
	Ink.keyed(_page, _small, _foot(), Vector2(40.0 * k, _page.size.y - 40.0 * k), roundi(20 * k), Ink.SOFT, 1.0, 0.0)


func _wide(line: String, px: int) -> float:
	var w := 0.0
	for b: Array in Ink._bits(line): w += _small.get_string_size(b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + (px * 0.72 if b[1] else 0.0)
	return w


## At the table: one line, the animal needs the room.
func _strip(title: String, line: String, mid: float, lift: float, k: float) -> void:
	var head: float = _big.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(32 * k)).x + 26.0 * k
	var line_w := _wide(line, roundi(24 * k))
	var x := mid - (head + line_w) * 0.5
	Ink.plate(_page, Rect2(x - 32.0 * k, 22.0 * k + lift, head + line_w + 64.0 * k, 66.0 * k), _a, Ink.PAPER, 33.0 * k)
	Ink.write(_page, _big, title, Vector2(x, 66.0 * k + lift), roundi(32 * k), Ink.INK, _a, 0.0, false)
	Ink.keyed(_page, _small, line, Vector2(x + head, 64.0 * k + lift), roundi(24 * k), Ink.INK, _a, 0.0, false)


func _card(title: String, text: String, mid: float, lift: float, k: float) -> void:
	var px := roundi(26 * k)
	var lines := text.split("\n", false)
	var marks: Array = _shown[3] if _shown.size() > 3 else []
	var drawn := fresh and _keys() and not marks.is_empty()
	var wide: float = _big.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(48 * k)).x
	for l in lines: wide = maxf(wide, _wide(l, px))
	var side := (PICTURE.x + 40.0) * k if drawn else 0.0
	var dots := _dots()
	var high := (74.0 + 44.0 * lines.size() + (40.0 if dots.y > 0 else 14.0)) * k
	if drawn: high = maxf(high, (PICTURE.y + 44.0) * k)
	var r := Rect2(mid - (wide + side) * 0.5 - 44.0 * k, 30.0 * k + lift, wide + side + 88.0 * k, high)
	Ink.plate(_page, r, _a, Ink.PAPER, 32.0 * k)
	if drawn: _picture(r.position + Vector2(44.0 * k, (high - PICTURE.y * k) * 0.5), marks, k)
	var cx := r.position.x + side + 44.0 * k + wide * 0.5
	var y := r.position.y + (high - (74.0 + 44.0 * lines.size() + (40.0 if dots.y > 0 else 14.0)) * k) * 0.5
	Ink.write(_page, _big, title, Vector2(cx, y + 58.0 * k), roundi(48 * k), Ink.INK, _a, 0.5, false)
	for i in lines.size(): Ink.keyed(_page, _small, lines[i], Vector2(cx, y + (104.0 + 42.0 * i) * k), px, Ink.INK, _a, 0.5, false)
	# how far it is
	for i in dots.y:
		var p := Vector2(cx + (i - (dots.y - 1) * 0.5) * 20.0 * k, r.end.y - 21.0 * k)
		if i < dots.x: _page.draw_circle(p, 5.0 * k, Color(Ink.INK, _a), true, -1.0, true)
		elif i == dots.x: _page.draw_circle(p, 7.0 * k, Color(Ink.WARM, _a), true, -1.0, true)
		else: _page.draw_arc(p, 4.5 * k, 0.0, TAU, 20, Color(Ink.SOFT, _a), 1.6 * k, true)


## The left hand's part of a keyboard and a mouse. What is needed is dark and nudges; the rest is only there to find it by.
func _picture(at: Vector2, marks: Array, k: float) -> void:
	var u := KEY * k
	for name: String in KEYS:
		var d: Array = KEYS[name]
		var on := marks.has(name)
		var down := on and Input.is_physical_key_pressed(d[0])
		var nudge := 0.0 if not on or less_motion else maxf(sin(_beat * 5.0), 0.0) * 3.0 * k
		var r := Rect2(at + Vector2(d[1], d[2]) * u + Vector2(1.5, 1.5) * k, Vector2(float(d[3]) * u - 3.0 * k, u - 3.0 * k))
		if on and not down: r.position.y -= nudge
		var middle := Vector2(r.get_center().x, r.get_center().y + 7.0 * k)
		if on:
			Ink.plate(_page, r, _a, Ink.WARM if down else Ink.INK, 8.0 * k)
			Ink.write(_page, _small, name, middle, roundi(21 * k), Ink.PAPER, _a, 0.5, false)
		else:
			_box(r, 7.0 * k, Color(Ink.SOFT, 0.45 * _a), 1.5 * k)
			Ink.write(_page, _small, name, middle, roundi(20 * k), Ink.SOFT, 0.62 * _a, 0.5, false)
	var m := Rect2(at + Vector2(232.0, 22.0) * k, Vector2(66.0, 108.0) * k)
	var move := marks.has("Mouse")
	if move and not less_motion: m.position.x += sin(_beat * 3.0) * 9.0 * k - 6.0 * k
	_box(m, 32.0 * k, Color(Ink.INK if move or marks.has("Click") else Ink.SOFT, _a if move or marks.has("Click") else 0.45 * _a), (3.0 if move else 1.8) * k)
	var half := m.position + Vector2(0.0, 44.0 * k)
	if marks.has("Click"):
		var down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		var pts := PackedVector2Array([Vector2(m.get_center().x, half.y), half])
		for i in 9: pts.append(m.position + Vector2(32.0, 32.0) * k + Vector2.from_angle(PI + PI * 0.5 * i / 8.0) * 32.0 * k)
		pts.append(Vector2(m.get_center().x, m.position.y))
		var beat := 1.0 if less_motion or down else 0.75 + 0.25 * sin(_beat * 5.0)
		_page.draw_colored_polygon(pts, Color(Ink.WARM if down else Ink.INK, _a * beat))
	var thin := Color(Ink.INK if move or marks.has("Click") else Ink.SOFT, 0.6 * _a)
	_page.draw_line(half, half + Vector2(m.size.x, 0.0), thin, 1.6 * k, true)
	_page.draw_line(Vector2(m.get_center().x, m.position.y), Vector2(m.get_center().x, half.y), thin, 1.6 * k, true)


func _box(r: Rect2, round_by: float, col: Color, wide: float) -> void:
	var pts := PackedVector2Array()
	for c in 4:
		var mid: Vector2 = [Vector2(r.end.x - round_by, r.end.y - round_by), Vector2(r.position.x + round_by, r.end.y - round_by), r.position + Vector2.ONE * round_by, Vector2(r.end.x - round_by, r.position.y + round_by)][c]
		for i in 7: pts.append(mid + Vector2.from_angle(PI * 0.5 * (c + i / 6.0)) * round_by)
	pts.append(pts[0])
	_page.draw_polyline(pts, col, wide, true)


## Put the arrow over a place, or take it away.
func _point(p: Vector2, view: WildView, me: Vector2, high := 1.05) -> void:
	if hud == null: return
	var near: bool = p.is_finite() and p.distance_to(me) < 1.2
	hud.target = Vector3(p.x, view.ground_at(p) + high, p.y) if p.is_finite() and not near else Vector3.INF
