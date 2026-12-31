class_name TaskCard
extends CanvasLayer
## The card at the top of the screen: one thing to do now, as a picture. A small drawing of keyboard and mouse shows the key to press, standing
## out and going down when it is pressed; next to it stands what it is for. It only comes when somebody struggles: nothing useful has happened
## for the patience of the step. The words for it come a while after that, and any progress takes it all away again.
## Lesson (the practice island) and Guide (every other island, for new players) say what stands on it.

const KEYS := {                               # x, y and width in keys
	"Tab": [KEY_TAB, 0.0, 0.0, 1.5], "Q": [KEY_Q, 1.5, 0.0, 1.0], "W": [KEY_W, 2.5, 0.0, 1.0], "E": [KEY_E, 3.5, 0.0, 1.0],
	"A": [KEY_A, 1.75, 1.0, 1.0], "S": [KEY_S, 2.75, 1.0, 1.0], "D": [KEY_D, 3.75, 1.0, 1.0],
	"F": [KEY_F, 4.75, 1.0, 1.0], "Shift": [KEY_SHIFT, 0.0, 2.0, 1.95], "C": [KEY_C, 4.25, 2.0, 1.0], "Space": [KEY_SPACE, 1.75, 3.0, 3.1],
}
const KEY := 41.0                             # a key at 1080 lines
const PICTURE := Vector2(330.0, 164.0)        # keyboard and mouse together
const LOOK_GAP := 46.0                        # the mouse of the first task stands further off, so that its arrows leave the F key alone
const CORAL := Color("#e9756b")
const GOAL := 96.0                            # one of the little pictures beside it
const MORE := 7.0                             # seconds after the card until the words come
const TABLE_PATIENCE := 12.0                  # at the table: seconds without a change

var hud: WildHud
var input: WildInput
var shaper: Shaper
var less_motion := false
var fresh := false                            # somebody who has never played: smaller steps
var _page := Control.new()
var _big: Font = load("res://assets/fonts/%s.ttf" % Ink.NAME)
var _small: Font = load("res://assets/fonts/%s.ttf" % Ink.LINE)
var _says := ""                       # what stands there now
var _shown: Array = []                # its words: [title, line with keys, line with a pad, the keys of the drawing, the pictures beside it]
var _there := false                           # the leader has reached the place the arrow shows
var _stood := 0.0                     # how long it has stood there
var _talk := 0.0                      # how far the words are out, 0..1
var _step := ""                               # the step the clock runs for
var _limit := 0.0                             # its patience
var _patient := 0.0                           # seconds without progress
var _best := INF                              # the closest it has been to the place of this step
var _was_out := false                         # the card of this step has been seen
var _foe := -1.0
var _wall := -1.0
var _age := 0.0                               # seconds on this island
var _table_t := 0.0
var _table_rev := -1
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


## The clock of one step. Called every frame of play; a new step starts it afresh. Somebody who has never played is helped sooner.
func wait(key: String, seconds: float, dt: float) -> void:
	_age += dt
	if key != _step:
		_step = key
		_limit = seconds * (0.6 if fresh else 1.0)
		_patient = 0.0
		_best = INF
		_was_out = false
		_foe = -1.0
		_wall = -1.0
	_patient += dt
	if out(): _was_out = true


## Something useful happened: the card goes and the clock starts again.
func progress() -> void:
	_patient = 0.0


## Closer to the place than ever before in this step.
func near(p: Vector2, me: Vector2) -> void:
	if not p.is_finite(): return
	var d := me.distance_to(p)
	if not is_finite(_best): _best = d
	elif d <= _best - 0.6:
		_best = d
		progress()


## A bite that lands, on the hunter or on what lies across, is progress too.
func bites(foe: float, wall: float) -> void:
	if foe >= 0.0 and foe < _foe - 0.001 or wall >= 0.0 and wall < _wall - 0.001: progress()
	_foe = foe
	_wall = wall


func out() -> bool: return _step != "" and _patient >= _limit


## Which card may stand there: praise at once, everything else only when somebody is stuck.
func gate(want: String) -> String:
	if want in ["", "good", "done"]: return want
	if _table: return want if _table_t >= TABLE_PATIENCE else ""
	return want if out() else ""


## While the studio table is open it lies behind the pictures of the parts.
func table(on: bool) -> void:
	_table = on
	_table_t = 0.0
	_table_rev = -1
	layer = 12 if not on else 8


func _process(dt: float) -> void:
	_beat += dt
	if _table and shaper:
		_table_t = _table_t + dt if shaper._rev == _table_rev else 0.0
		_table_rev = shaper._rev
	var want := gate(_wanted())
	if want != _says:
		_a = move_toward(_a, 0.0, dt * 6.0)
		if _a <= 0.0:
			_says = want
			_stood = 0.0
			_talk = 0.0
	elif _says != "": _a = move_toward(_a, 1.0, dt * 4.0)
	if _says != "" and (want == _says or _shown.is_empty()): _shown = _words(_says)
	_stood += dt
	if want == _says: _talk = move_toward(_talk, 1.0 if speaks() else 0.0, dt * (99.0 if less_motion else 3.0))
	_page.queue_redraw()


## Whether the words are out: somebody is stuck, or there is no picture for it.
func speaks() -> bool:
	if _table: return true
	if _says == "done": return _stood > 6.0
	return _patient >= _limit + MORE or _shown.size() < 4 or (_shown[3] as Array).is_empty() and (_shown.size() < 5 or (_shown[4] as Array).is_empty())


## One key at a time: W while the place is still away, and the other one when it can be reached.
func _reach(keys: Array) -> Array:
	var to := where()
	if sim_leader() == null or not to.is_finite(): return keys
	var last: Array = keys.filter(func(k: String) -> bool: return k != "W")
	if last.is_empty(): return keys
	var edge := 1.35 if last.has("E") and _says not in ["eat", "hungry", "hearts", "grow"] else 1.0      # a nest can be used from 1.5 metres
	_there = sim_leader().pos.distance_to(to) < (edge + 0.12 if _there else edge)
	return last if _there else ["W"]


func sim_leader() -> WildSim.Beast: return null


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


## At the table: one line, the animal needs the room. The rings, the arrows and the eggs speak first.
func _strip(title: String, line: String, mid: float, lift: float, k: float) -> void:
	var a := _a * _talk
	if a <= 0.01: return
	var head: float = _big.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(32 * k)).x + 26.0 * k
	var line_w := _wide(line, roundi(24 * k))
	var x := mid - (head + line_w) * 0.5
	Ink.plate(_page, Rect2(x - 32.0 * k, 22.0 * k + lift, head + line_w + 64.0 * k, 66.0 * k), a, Ink.PAPER, 33.0 * k)
	Ink.write(_page, _big, title, Vector2(x, 66.0 * k + lift), roundi(32 * k), Ink.INK, a, 0.0, false)
	Ink.keyed(_page, _small, line, Vector2(x + head, 64.0 * k + lift), roundi(24 * k), Ink.INK, a, 0.0, false)


func _card(title: String, text: String, mid: float, lift: float, k: float) -> void:
	var px := roundi(26 * k)
	var lines := text.split("\n", false)
	var marks: Array = _shown[3] if _shown.size() > 3 else []
	var goals: Array = _shown[4] if _shown.size() > 4 else []
	var out := smoothstep(0.0, 1.0, _talk)
	var words_w := 0.0
	if out > 0.0:
		words_w = _big.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(48 * k)).x
		for l in lines: words_w = maxf(words_w, _wide(l, px))
	# the keys: the drawing, or for a pad its buttons
	var caps := "" if _keys() else _caps(text)
	var looking := _says == "look"                # the very first task: the mouse or the stick itself, large and dark
	var keys_w := (PICTURE.x * k if _keys() else _wide(caps, roundi(44 * k))) if not marks.is_empty() else 0.0
	if looking: keys_w = (PICTURE.x + LOOK_GAP) * k if _keys() else 150.0 * k
	var goals_w := GOAL * goals.size() * k
	var gap := 40.0 * k
	var drawn := keys_w + goals_w + (gap if keys_w > 0.0 and goals_w > 0.0 else 0.0)
	var wide := drawn + out * (words_w + (gap if drawn > 0.0 else 0.0))
	var dots := _dots()
	var foot := (34.0 if dots.y > 0 else 0.0) * k
	var high := ((PICTURE.y if keys_w > 0.0 else GOAL) + 40.0) * k
	high = maxf(high, out * (74.0 + 44.0 * lines.size() + 10.0) * k) + foot
	var r := Rect2(mid - wide * 0.5 - 40.0 * k, 30.0 * k + lift, wide + 80.0 * k, high)
	Ink.plate(_page, r, _a, Ink.PAPER, 32.0 * k)
	var middle := r.position.y + (high - foot) * 0.5
	var x := r.position.x + 40.0 * k
	if keys_w > 0.0:
		if _keys(): _picture(Vector2(x, middle - PICTURE.y * 0.5 * k), marks, k)
		elif looking: _stick(Vector2(x + 75.0 * k, middle), k)
		else: Ink.keyed(_page, _small, caps, Vector2(x, middle + 15.0 * k), roundi(44 * k), Ink.INK, _a, 0.0, false)
		x += keys_w + (gap if goals_w > 0.0 else 0.0)
	for g: String in goals:
		_goal(g, Vector2(x + GOAL * 0.5 * k, middle), GOAL * 0.40 * k, k)
		x += GOAL * k
	if out > 0.0:
		var a := _a * smoothstep(0.55, 1.0, _talk)
		var cx := r.end.x - 40.0 * k - words_w * 0.5
		var y := middle - (74.0 + 44.0 * lines.size()) * 0.5 * k
		if a > 0.01:
			Ink.write(_page, _big, title, Vector2(cx, y + 50.0 * k), roundi(48 * k), Ink.INK, a, 0.5, false)
			for i in lines.size(): Ink.keyed(_page, _small, lines[i], Vector2(cx, y + (96.0 + 42.0 * i) * k), px, Ink.INK, a, 0.5, false)
	var cx := r.get_center().x
	# how far it is
	for i in dots.y:
		var p := Vector2(cx + (i - (dots.y - 1) * 0.5) * 20.0 * k, r.end.y - 21.0 * k)
		if i < dots.x: _page.draw_circle(p, 5.0 * k, Color(Ink.INK, _a), true, -1.0, true)
		elif i == dots.x: _page.draw_circle(p, 7.0 * k, Color(Ink.WARM, _a), true, -1.0, true)
		else: _page.draw_arc(p, 4.5 * k, 0.0, TAU, 20, Color(Ink.SOFT, _a), 1.6 * k, true)


## Only the buttons out of a line for the pad: "Press [X] at the bush" -> "[X]".
static func _caps(line: String) -> String:
	var out := PackedStringArray()
	for b: Array in Ink._bits(line.replace("\n", " ")): if b[1]: out.append("[%s]" % b[0])
	return " ".join(out)


## The rules, for the hearts there are and the colours of everybody.
func _sim() -> WildSim: return hud.sim if hud else null


## One little picture. "heart:2" is the second heart to collect, "part:4" the picture of a family of parts.
func _goal(what: String, at: Vector2, r: float, k: float) -> void:
	var s := _sim()
	var clay := FleshBody.vivid(s.kins[s.kins.size() - 1].looks.base) if s else Color("#8c5bd0")
	var hop := 0.0 if less_motion else absf(sin(_beat * 3.0)) * 5.0 * k
	match what.get_slice(":", 0):
		"berries": Signs.berries(_page, at, r, _a)
		"heart": Signs.heart(_page, at, r * 0.9, clampf((s.hearts if s else 0.0) - what.get_slice(":", 1).to_float() + 1.0, 0.0, 1.0), _a)
		"nest": Signs.nest(_page, at, r, _a)
		"eggs":
			for i in 3: Signs.egg(_page, at + Vector2((i - 1) * 0.72, 0.22 if i != 1 else -0.12) * r, r * 0.55, clay, _a)
		"far": Signs.far_egg(_page, at, r * 0.95, _a)
		"young":
			Signs.face(_page, at - Vector2(0, hop), r * 0.62, clay, _a)
			_page.draw_arc(at - Vector2(0, hop), r * 0.86, -PI * 0.5, -PI * 0.5 + TAU * (fmod(_beat, 3.0) / 3.0 if not less_motion else 0.7), 32, Color(Ink.INK, _a), 4.0 * k, true)
		"face": Signs.face(_page, at - Vector2(0, hop), r * 0.85, clay, _a)
		"pack":
			for q: Vector2 in [Vector2(-0.68, 0.25), Vector2(0.68, 0.25), Vector2(0.0, -0.15)]: Signs.face(_page, at + q * r - Vector2(0, hop * (0.5 + q.x)), r * 0.52, clay, _a)
		"hunter": Signs.face(_page, at, r * 0.9, FleshBody.vivid(s.hunter.looks.base) if s else Color("#a03c3c"), _a, true)
		"part":
			var f := what.get_slice(":", 1).to_int()
			if hud and f < hud.icons.pictures.size(): _page.draw_texture_rect(hud.icons.pictures[f], Rect2(at - Vector2(r, r) * 1.2, Vector2(r, r) * 2.4), false, Color(1, 1, 1, _a))
		"tick": Signs.tick(_page, at, r * 0.9, _a)


## Where the mouse of the first task stands, from the corner of the drawing.
static func look_mouse(k: float) -> Rect2: return Rect2(Vector2(262.0 + LOOK_GAP, 22.0) * k, Vector2(66.0, 108.0) * k)


## How far the arrows go out from what has to be moved, 0..1 and back. It goes on with "Reduce motion" too: it is the whole message.
func _outward() -> float: return sin(_beat * 3.0) * 0.5 + 0.5


## Two coral arrows, left and right of something `half` wide.
func _arrows(mid: Vector2, half: float, k: float) -> void:
	var out := half + (8.0 + 7.0 * _outward()) * k
	for way: float in [-1.0, 1.0]:
		var tip := mid + Vector2(way * (out + 15.0 * k), 0.0)
		var base := mid + Vector2(way * out, 0.0)
		_page.draw_line(base - Vector2(way * 7.0 * k, 0.0), base + Vector2(way * 2.0 * k, 0.0), Color(CORAL, _a), 7.0 * k, true)
		_page.draw_colored_polygon(PackedVector2Array([tip, base + Vector2(0.0, -12.0 * k), base + Vector2(0.0, 12.0 * k)]), Color(CORAL, _a))


## The mouse as a key that is pressed: dark all over.
func _filled_mouse(m: Rect2, k: float) -> void:
	Ink.plate(_page, m, _a, Ink.INK, 32.0 * k)
	var half := m.position + Vector2(0.0, 44.0 * k)
	_page.draw_line(half, half + Vector2(m.size.x, 0.0), Color(Ink.PAPER, _a), 2.6 * k, true)
	_page.draw_line(Vector2(m.get_center().x, m.position.y + 2.0 * k), Vector2(m.get_center().x, half.y), Color(Ink.PAPER, _a), 2.6 * k, true)
	_arrows(m.get_center(), m.size.x * 0.5, k)


## The right stick of a pad, the same way.
func _stick(mid: Vector2, k: float) -> void:
	_page.draw_circle(mid, 40.0 * k, Color(Ink.INK, _a), true, -1.0, true)
	_page.draw_arc(mid, 28.0 * k, 0.0, TAU, 32, Color(Ink.PAPER, _a), 2.6 * k, true)
	Ink.write(_page, _small, "R", mid + Vector2(0.0, 9.0 * k), roundi(24 * k), Ink.PAPER, _a, 0.5, false)
	_arrows(mid, 40.0 * k, k)


## What stands on a key of the drawing: letters as they are printed on this keyboard.
static func label(name: String) -> String:
	return WildInput.name_of(KEYS[name][0]) if name.length() == 1 else name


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
			Ink.write(_page, _small, label(name), middle, roundi(21 * k), Ink.PAPER, _a, 0.5, false)
		else:
			_box(r, 7.0 * k, Color(Ink.SOFT, 0.45 * _a), 1.5 * k)
			Ink.write(_page, _small, label(name), middle, roundi(20 * k), Ink.SOFT, 0.62 * _a, 0.5, false)
	if _says == "look":
		var big := look_mouse(k)
		big.position += at
		_filled_mouse(big, k)
		return
	var m := Rect2(at + Vector2(262.0, 22.0) * k, Vector2(66.0, 108.0) * k)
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
