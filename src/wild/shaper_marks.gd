class_name ShaperMarks
extends Control
## Everything flat over the shaping table: the thirteen pictures and their dots, the rings, the words (see Ink).
## It only draws and says where things lie.

const INK := Ink.INK
const PAPER := Ink.PAPER
const CORAL := Color("#c8553d")

var shaper: Shaper
var names: Font
var lines: Font


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	names = load("res://assets/fonts/BagelFatOne-Regular.ttf")
	lines = load("res://assets/fonts/DMMono-Medium.ttf")


## The size of the picture it lies over.
func span() -> Vector2:
	return get_viewport_rect().size


## 1 at 1080 lines.
func unit() -> float:
	return span().y / 1080.0


## The place of the picture of family f.
func slot_rect(f: int) -> Rect2:
	var s := unit()
	var w := 98.0 * s
	return Rect2(span().x * 0.5 - w * Kin.COUNT * 0.5 + w * f, span().y - 184.0 * s, w, w)


## The two nests of eggs at the right: 0 two strong ones, 1 five small ones.
func eggs_rect(which := 0) -> Rect2:
	var s := unit()
	return Rect2(span().x - 236.0 * s, span().y - (218.0 - 100.0 * which) * s, 196.0 * s, 86.0 * s)


func back_rect() -> Rect2:
	var s := unit()
	var w := names.get_string_size("Back", HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(26 * s)).x + 44.0 * s
	return Rect2(40.0 * s, span().y - 106.0 * s, w, 54.0 * s)


## The two names over a picture whose third step is being chosen: [hunter's, grazer's].
func branch_rects(f: int) -> Array[Rect2]:
	var s := unit()
	var fs := roundi(21 * s)
	var a: String = Kin.STEPS[f][2]
	var b: String = Kin.STEPS[f][3]
	var wa := lines.get_string_size(a, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var wb := lines.get_string_size(b, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var gap := 34.0 * s
	var slot := slot_rect(f)
	var x := clampf(slot.get_center().x - (wa + gap + wb) * 0.5, 20.0, span().x - wa - gap - wb - 20.0)
	var y := slot.position.y - 40.0 * s
	return [Rect2(x, y, wa, 28.0 * s), Rect2(x + wa + gap, y, wb, 28.0 * s)]


func _dashed_loop(loop: PackedVector2Array, width: float, dash: float, colour: Color) -> void:
	var on := true
	var left := dash
	for i in loop.size():
		var a := loop[i]
		var b := loop[(i + 1) % loop.size()]
		var run := a.distance_to(b)
		var done := 0.0
		while done < run:
			var step := minf(left, run - done)
			if on: draw_line(a.lerp(b, done / run), a.lerp(b, (done + step) / run), colour, width, true)
			done += step
			left -= step
			if left <= 0.001:
				on = not on
				left = dash if on else dash * 0.75


func _ellipse(at: Vector2, rx: float, ry: float, colour: Color) -> void:
	var pts := PackedVector2Array()
	for k in 24:
		var a := TAU * k / 24.0
		pts.append(at + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, colour)


func _draw() -> void:
	if shaper == null or shaper.kin == null: return
	var s := unit()
	_draw_slots(s)
	_draw_mark(s)
	_draw_trades(s)
	var centre := span().x * 0.5
	if shaper.line != "": Ink.write(self, lines, shaper.line, Vector2(centre, span().y - 52.0 * s), roundi(24 * s), INK, 1.0, 0.5)
	if shaper.sub_line != "": Ink.write(self, lines, shaper.sub_line, Vector2(centre, span().y - 17.0 * s), roundi(20 * s), Ink.SOFT, 1.0, 0.5, false)
	for k in 2: _draw_eggs(k, s)
	var back := back_rect()
	Ink.plate(self, back, 1.0, PAPER, 27.0 * s)
	if shaper.fresh:
		if shaper.open_question():
			for f in shaper.wanted(): _arrow(slot_rect(f).get_center() - Vector2(0, 96.0 * s), s)
		else: _arrow(Vector2(eggs_rect().get_center().x, eggs_rect().position.y - 34.0 * s), s)
	Ink.write(self, names, "Back", Vector2(back.get_center().x, back.position.y + 36.0 * s), roundi(26 * s), Ink.WARM if shaper.over_back else INK, 1.0, 0.5, false)
	Ink.write(self, lines, shaper.key_hint(), Vector2(back.get_center().x, back.end.y + 33.0 * s), roundi(20 * s), Ink.SOFT, 1.0, 0.5, false)


## A dark plate with the eggs themselves on it: two big ones and the heart they leave over, or five small ones.
func _draw_eggs(which: int, s: float) -> void:
	var r := eggs_rect(which)
	var hot := shaper.over_eggs == which or shaper.focus == Kin.COUNT + which
	var waits := shaper.open_question()
	Ink.plate(self, r, 1.0, Ink.WARM if hot else INK, 34.0 * s)
	var n := 2 if which == 0 else 5
	var high := (27.0 if which == 0 else 16.0) * s
	var gap := (56.0 if which == 0 else 30.0) * s
	var mid := r.get_center() - Vector2(22.0 * s if which == 0 else 0.0, 0.0)
	if which == 0: Signs.heart(self, Vector2(r.end.x - 42.0 * s, r.get_center().y), 15.0 * s, 1.0, 0.55 if waits and not hot else 1.0)      # the heart that is left over
	for i in n:
		var at := mid + Vector2((i - (n - 1) * 0.5) * gap, 0.0 if shaper.less_motion or not hot else sin(shaper.clock * 9.0 + i) * 2.0 * s)
		var pts := PackedVector2Array()
		for k in 28:
			var a := TAU * k / 28.0
			pts.append(at + Vector2(cos(a) * high * (0.76 + 0.10 * sin(a)), sin(a) * high))
		draw_colored_polygon(pts, Color(PAPER, 0.55 if waits and not hot else 1.0))
		draw_circle(at + Vector2(-high * 0.2, high * 0.15), high * 0.16, Color(shaper.kin.looks.base, 0.9), true, -1.0, true)
		draw_circle(at + Vector2(high * 0.25, -high * 0.3), high * 0.12, Color(shaper.kin.looks.base, 0.9), true, -1.0, true)
	if shaper.device == "keys": Ink.write(self, lines, str(which + 1), Vector2(r.position.x - 20.0 * s, r.get_center().y + 7.0 * s), roundi(20 * s), Ink.SOFT, 1.0, 0.5, false)


## The same arrow as on the island, over what to click next.
func _arrow(at: Vector2, s: float) -> void:
	if not shaper.less_motion: at.y += (5.0 * sin(shaper.clock * 4.5) - 5.0) * s
	draw_circle(at, 27.0 * s, PAPER, true, -1.0, true)
	draw_circle(at, 23.0 * s, INK, true, -1.0, true)
	draw_polyline(PackedVector2Array([at + Vector2(-10.0, -5.0) * s, at + Vector2(0.0, 7.0) * s, at + Vector2(10.0, -5.0) * s]), PAPER, 5.0 * s, true)


func _draw_slots(s: float) -> void:
	var icons := shaper.icons
	var t := shaper.clock
	for f in Kin.COUNT:
		var rect := slot_rect(f)
		var step := shaper.kin.step(f)
		var picked := shaper.chosen == f
		var warm := shaper.over_slot == f or shaper.focus == f
		var grown := 1.12 if warm else 1.0
		var lift := (8.0 if picked else 0.0) + (4.0 if warm else 0.0)
		var shake := 0.0
		if shaper.shake_family == f and not shaper.less_motion:
			shake = sin(shaper.shake_t * 34.0) * 9.0 * s * clampf(shaper.shake_t * 2.0, 0.0, 1.0)
		var w := rect.size.x * 0.82 * grown
		var mid := rect.get_center() + Vector2(shake, -lift * s - 6.0 * s)
		var at := Rect2(mid - Vector2(w, w) * 0.5, Vector2(w, w))
		var no := f == shaper.kin.null_gene
		if not no:
			for k in 3:
				_ellipse(rect.get_center() + Vector2(shake + 2.0 * s, 30.0 * s), (30.0 - k * 6.0) * s, (8.0 - k * 1.8) * s, Color(INK, 0.035))
		if icons.pictures.size() == Kin.COUNT:
			if no:
				for loop: PackedVector2Array in icons.edges[f]:
					var pts := PackedVector2Array()
					for q in loop: pts.append(at.position + q * at.size)
					_dashed_loop(pts, 1.8 * s, 6.0 * s, Color(INK, 0.6))
			else:
				draw_texture_rect(icons.pictures[f], at, false, Color(1, 1, 1, 1.0 if step > 0 or warm else 0.62))
		elif no:
			var ring := PackedVector2Array()
			for k in 32: ring.append(mid + Vector2.from_angle(TAU * k / 32.0) * w * 0.36)
			_dashed_loop(ring, 1.8 * s, 6.0 * s, Color(INK, 0.6))
		if f in shaper.wanted():
			var breathe := 0.0 if shaper.less_motion else sin(t * 2.4) * 3.0
			var ring := PackedVector2Array()
			for k in 48: ring.append(mid + Vector2.from_angle(TAU * k / 48.0) * (47.0 + breathe) * s)
			_dashed_loop(ring, 1.5 * s, 6.0 * s, Color(CORAL, 0.8))
		var y := rect.end.y - 1.0 * s
		for k in step:
			var x := rect.get_center().x + (k - (step - 1) * 0.5) * 13.0 * s
			var added := picked and k == step - 1
			draw_circle(Vector2(x, y), (5.0 if added else 4.0) * s, CORAL if added else INK, true, -1.0, true)
	var c := shaper.chosen
	if c >= 0 and shaper.kin.step(c) == 3:
		var r := branch_rects(c)
		var hunter := shaper.kin.hunter_branch(c)
		for k in 2:
			var on := hunter == (k == 0)
			Ink.write(self, lines, Kin.STEPS[c][2 + k], r[k].position + Vector2(0, 21.0 * s), roundi(21 * s), INK if on else Ink.SOFT)
			if on: draw_line(r[k].position + Vector2(0, 27.0 * s), r[k].position + Vector2(r[k].size.x, 27.0 * s), CORAL, 3.0 * s, true)


func _draw_mark(s: float) -> void:
	var m := shaper.mark
	if m.is_empty(): return
	var at: Vector2 = m.at
	var round_r: float = m.r
	draw_arc(at, round_r, 0.0, TAU, 64, Color(INK, 0.28), 1.4 * s, true)
	draw_arc(at, 11.0 * s, 0.0, TAU, 32, Color(PAPER, 0.9), 5.0 * s, true)
	draw_arc(at, 11.0 * s, 0.0, TAU, 32, INK, 2.4 * s, true)


func _draw_trades(s: float) -> void:
	var at := shaper.trade_at
	for i in shaper.trades.size():
		var w: Dictionary = shaper.trades[i]
		var age: float = w.age
		if age < 0.0: continue
		var a := clampf(age * 5.0, 0.0, 1.0) * clampf((2.8 - age) * 2.0, 0.0, 1.0) * shaper.trade_fade
		var rise := 0.0 if shaper.less_motion else minf(age, 2.8) * 9.0
		if a <= 0.01: continue
		var p := at + Vector2(22.0, i * 42.0 - rise) * s
		var up: bool = w.up
		var d := -1.0 if up else 1.0
		Ink.plate(self, Rect2(p + Vector2(-14.0, -26.0) * s, Vector2(lines.get_string_size(w.text, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(22 * s)).x + 44.0 * s, 37.0 * s)), a)
		var tip := p + Vector2(0, -7.0 + d * 8.0) * s
		draw_line(p + Vector2(0, -7.0 - d * 7.0) * s, tip, Color(INK, a), 2.4 * s, true)
		draw_line(tip, tip + Vector2(-5.0, -d * 6.0) * s, Color(INK, a), 2.4 * s, true)
		draw_line(tip, tip + Vector2(5.0, -d * 6.0) * s, Color(INK, a), 2.4 * s, true)
		Ink.write(self, lines, w.text, p + Vector2(14.0, 0) * s, roundi(22 * s), INK, a, 0.0, false)
