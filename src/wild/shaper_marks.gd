class_name ShaperMarks
extends Control
## Everything flat over the shaping table: the thirteen pictures and their dots, the paints, the part in the hand, the rings, the words (see Ink).
## It only draws and says where things lie.

const INK := Ink.INK
const PAPER := Ink.PAPER
const CORAL := Color("#c8553d")
const EGGS_WIDE := 252.0
const EGG_WORDS: Array[String] = ["2 strong", "5 weak"]
const EGG_SAVES := "saves 1 heart"              # WildSim.breed takes one heart less for two strong ones, in easy mode too
const SAVES := Color("#f0a097")                 # that line on the dark plate
const WORDS_AT: Array[float] = [118.0, 148.0]   # where the words stand, after the eggs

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


## 1 at 1920 x 1080. On a narrower picture, 16:10 or 4:3, the width decides: the row of parts must not run under the eggs.
func unit() -> float:
	return minf(span().x / 1920.0, span().y / 1080.0)


## The place of the picture of family f.
func slot_rect(f: int) -> Rect2:
	var s := unit()
	var w := 98.0 * s
	return Rect2(span().x * 0.5 - w * Kin.COUNT * 0.5 + w * f, span().y - 184.0 * s, w, w)


## The two nests of eggs at the right: 0 two strong ones, 1 five small ones. The first of its line has one button there, Done.
func eggs_rect(which := 0) -> Rect2:
	var s := unit()
	if shaper and shaper.first: return Rect2(span().x - 236.0 * s, span().y - (218.0 - 100.0 * which) * s, 196.0 * s, 86.0 * s)
	var high := 108.0 if which == 0 else 84.0
	return Rect2(span().x - 268.0 * s, span().y - (232.0 if which == 0 else 116.0) * s, EGGS_WIDE * s, high * s)


## The paints: twelve for the body, the same twelve for its pattern, and the patterns themselves with the fur as the last of them.
func paint_rect() -> Rect2:
	var s := unit()
	return Rect2(40.0 * s, 40.0 * s, 300.0 * s, 392.0 * s)


## The middle of one of them and how large it is: (x, y, radius).
func dab(row: int, i: int) -> Vector3:
	var s := unit()
	var from := paint_rect().position
	match row:
		0: return Vector3(from.x + (40.0 + 44.0 * (i % 6)) * s, from.y + (66.0 + 44.0 * (i / 6)) * s, 18.0 * s)
		1: return Vector3(from.x + (40.0 + 44.0 * (i % 6)) * s, from.y + (188.0 + 34.0 * (i / 6)) * s, 13.0 * s)
	return Vector3(from.x + (42.0 + 54.0 * (i % 5)) * s, from.y + (276.0 + 62.0 * (i / 5)) * s, 23.0 * s)


static func dabs(row: int) -> int:
	return Shaper.PAINTS.size() if row < 2 else Looks.PATTERNS + 1


## Which of them lies here: {row, i} or {}.
func paint_at(at: Vector2) -> Dictionary:
	if not paint_rect().has_point(at): return {}
	for row in 3:
		for i in dabs(row):
			var d := dab(row, i)
			if at.distance_to(Vector2(d.x, d.y)) < d.z * 1.18: return {"row": row, "i": i}
	return {}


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
	_draw_paints(s)
	_draw_slots(s)
	_draw_ties(s)
	_draw_mark(s)
	_draw_trades(s)
	var centre := span().x * 0.5
	if shaper.line != "": Ink.write(self, lines, shaper.line, Vector2(centre, span().y - 52.0 * s), roundi(24 * s), INK, 1.0, 0.5)
	if shaper.sub_line != "": Ink.write(self, lines, shaper.sub_line, Vector2(centre, span().y - 17.0 * s), roundi(20 * s), Ink.SOFT, 1.0, 0.5, false)
	if shaper.first: _draw_done(s)
	else:
		for k in 2: _draw_eggs(k, s)
	var back := back_rect()
	Ink.plate(self, back, 1.0, PAPER, 27.0 * s)
	if shaper.fresh and shaper.in_hand.is_empty():
		if shaper.open_question():
			for f in shaper.wanted(): _arrow(slot_rect(f).get_center() - Vector2(0, 96.0 * s), s)
		elif not shaper.first: _arrow(Vector2(eggs_rect().get_center().x, eggs_rect().position.y - 34.0 * s), s)
	Ink.write(self, names, "Back", Vector2(back.get_center().x, back.position.y + 36.0 * s), roundi(26 * s), Ink.WARM if shaper.over_back else INK, 1.0, 0.5, false)
	Ink.write(self, lines, shaper.key_hint(), Vector2(back.get_center().x, back.end.y + 33.0 * s), roundi(20 * s), Ink.SOFT, 1.0, 0.5, false)
	if shaper.first_card(): _draw_first(s)
	_draw_how(s)
	_draw_in_hand(s)


## One card at the top for the first animal somebody ever makes: the button to hold, an arrow, what to do and what it costs.
func _draw_first(s: float) -> void:
	var pad := shaper.device == "pad"
	var one := shaper.first_words()
	var two := "Every part costs clay."
	var big := roundi(26 * s)
	var small := roundi(22 * s)
	var words := maxf(lines.get_string_size(one, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x, lines.get_string_size(two, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x)
	var sign_w := 118.0 * s                       # the picture of the hand and its arrow
	var r := Rect2(span().x * 0.5 - (words + sign_w + 68.0 * s) * 0.5, 30.0 * s, words + sign_w + 68.0 * s, 108.0 * s)
	Ink.plate(self, r, 1.0, PAPER, 30.0 * s)
	var mid := Vector2(r.position.x + 50.0 * s, r.get_center().y)
	if pad: Ink.keyed(self, lines, "[A]", mid + Vector2(0.0, 11.0 * s), roundi(30 * s), INK, 1.0, 0.5, false)
	else: _mouse(mid, s)
	var from := mid + Vector2(38.0, 0.0) * s
	var to := from + Vector2(48.0, 0.0) * s
	draw_line(from, to, INK, 4.0 * s, true)
	draw_colored_polygon(PackedVector2Array([to + Vector2(12.0, 0.0) * s, to + Vector2(-4.0, -9.0) * s, to + Vector2(-4.0, 9.0) * s]), INK)
	var x := r.position.x + sign_w + 36.0 * s
	Ink.write(self, lines, one, Vector2(x, r.position.y + 47.0 * s), big, INK, 1.0, 0.0, false)
	Ink.write(self, lines, two, Vector2(x, r.position.y + 83.0 * s), small, Ink.SOFT, 1.0, 0.0, false)


## A mouse as the card on the island draws it, filled, with the left button in coral.
func _mouse(mid: Vector2, s: float) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = INK
	box.set_corner_radius_all(int(20.0 * s))
	var m := Rect2(mid - Vector2(20.0, 32.0) * s, Vector2(40.0, 64.0) * s)
	draw_style_box(box, m)
	var left := StyleBoxFlat.new()
	left.bg_color = CORAL
	left.corner_radius_top_left = int(17.0 * s)
	draw_style_box(left, Rect2(m.position + Vector2(3.0, 3.0) * s, Vector2(15.0, 22.0) * s))
	draw_line(m.position + Vector2(2.0, 27.0) * s, m.position + Vector2(38.0, 27.0) * s, PAPER, 2.0 * s, true)
	draw_line(m.position + Vector2(20.0, 2.0) * s, m.position + Vector2(20.0, 27.0) * s, PAPER, 2.0 * s, true)


## The part between its picture and the body. Taken off the body it hangs, about to go.
func _draw_in_hand(s: float) -> void:
	var h := shaper.in_hand
	if h.is_empty() or shaper.icons.pictures.size() != Kin.COUNT: return
	var w := 118.0 * s
	var swing := 0.0 if shaper.less_motion else sin(shaper.clock * 7.0) * 0.07
	for k in 3: _ellipse((h.at as Vector2) + Vector2(6.0, 58.0) * s, (34.0 - k * 7.0) * s, (9.0 - k * 2.0) * s, Color(INK, 0.05))
	draw_set_transform(h.at, swing + (0.35 if h.off else 0.0))
	draw_texture_rect(shaper.icons.pictures[int(h.f)], Rect2(-w * 0.5, -w * 0.5, w, w), false, Color(1, 1, 1, 0.62 if h.off else 1.0))
	draw_set_transform(Vector2.ZERO)


## Nobody has taken a part yet: a hand shows how one is dragged over.
func _draw_how(s: float) -> void:
	var how := shaper.show_how()
	if how.is_empty() or shaper.icons.pictures.size() != Kin.COUNT: return
	var t := fposmod(shaper.clock, 2.9)
	var k := smoothstep(0.35, 1.7, t) if not shaper.less_motion else 0.6
	var a := smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(2.1, 2.5, t)) if not shaper.less_motion else 0.8
	var from := slot_rect(int(how.f)).get_center()
	var at := from.lerp(how.to, k) - Vector2(0.0, sin(k * PI) * 60.0 * s)
	var w := 100.0 * s
	draw_texture_rect(shaper.icons.pictures[int(how.f)], Rect2(at - Vector2(w, w) * 0.5, Vector2(w, w)), false, Color(1, 1, 1, 0.75 * a))
	var tip := at + Vector2(10.0, 12.0) * s
	var hand := PackedVector2Array()
	for q: Vector2 in [Vector2(0, 0), Vector2(0, 34), Vector2(8, 27), Vector2(13.5, 39), Vector2(19.5, 36), Vector2(14, 24.5), Vector2(24.5, 24)]: hand.append(tip + q * 1.25 * s)
	draw_colored_polygon(hand, Color(PAPER, a))
	hand.append(hand[0])
	draw_polyline(hand, Color(INK, a), 2.4 * s, true)


## The first of its line lays no eggs: it is done and goes.
func _draw_done(s: float) -> void:
	var r := eggs_rect(0)
	var hot := shaper.over_eggs == 0 or shaper.focus == Kin.COUNT
	Ink.plate(self, r, 1.0, Ink.WARM if hot else INK, 34.0 * s)
	Ink.write(self, names, "Done", r.get_center() + Vector2(0.0, 13.0 * s), roundi(38 * s), PAPER, 1.0, 0.5, false)
	Ink.write(self, lines, "Enter" if shaper.device == "keys" else "Start", Vector2(r.get_center().x, r.end.y + 33.0 * s), roundi(20 * s), Ink.SOFT, 1.0, 0.5, false)


## Colours for the body, colours for its pattern, and the patterns, each painted on a small ball.
func _draw_paints(s: float) -> void:
	var r := paint_rect()
	var l := shaper.kin.looks
	Ink.plate(self, r, 0.8, PAPER, 30.0 * s)
	Ink.write(self, lines, "Body", r.position + Vector2(24.0, 32.0) * s, roundi(20 * s), Ink.SOFT, 1.0, 0.0, false)
	Ink.write(self, lines, "Pattern", r.position + Vector2(24.0, 164.0) * s, roundi(20 * s), Ink.SOFT, 1.0, 0.0, false)
	for row in 3:
		for i in dabs(row):
			var d := dab(row, i)
			var at := Vector2(d.x, d.y)
			var hot: bool = shaper.over_paint.get("row", -1) == row and int(shaper.over_paint.i) == i
			var on: bool
			match row:
				0: on = l.base.is_equal_approx(Shaper.PAINTS[i])
				1: on = l.second.is_equal_approx(Shaper.PAINTS[i])
				2: on = l.pattern == i or i == Looks.PATTERNS and shaper.kin.furry()
			var size := d.z * (1.14 if hot else 1.0)
			if on: draw_arc(at, size + 4.5 * s, 0.0, TAU, 40, INK, 2.6 * s, true)
			if row < 2:
				var c := FleshBody.vivid(Shaper.PAINTS[i])
				draw_circle(at, size, c.darkened(0.14), true, -1.0, true)
				draw_circle(at - Vector2(size, size) * 0.09, size * 0.86, c, true, -1.0, true)
			else: _pattern(i, at, size, FleshBody.vivid(l.base), FleshBody.vivid(l.second if i < 4 else Looks.mark(l.base, l.second)), s)


# one pattern on a ball: what the skin does with it, in a few strokes
func _pattern(i: int, at: Vector2, r: float, base: Color, mark: Color, s: float) -> void:
	draw_circle(at, r, base, true, -1.0, true)
	match i:
		1: for q: Vector3 in [Vector3(-0.42, -0.35, 0.24), Vector3(0.3, -0.45, 0.17), Vector3(0.45, 0.15, 0.22), Vector3(-0.15, 0.2, 0.19), Vector3(-0.55, 0.32, 0.13), Vector3(0.12, 0.62, 0.2)]:
			draw_circle(at + Vector2(q.x, q.y) * r, q.z * r, mark, true, -1.0, true)
		2: for x: float in [-0.55, 0.0, 0.55]:
			var high := sqrt(1.0 - x * x) * 0.92 * r
			draw_line(at + Vector2(x * r, -high), at + Vector2(x * r, high), mark, 0.22 * r, true)
		3: _cut(at, r * 0.97, 0.12, PI, mark)
		4: for k: float in [0.72, 0.34]: draw_arc(at, r * k, 0.0, TAU, 32, mark, 0.15 * r, true)
		5: for line: Array in [[Vector2(-0.8, -0.3), Vector2(-0.2, -0.1), Vector2(0.1, -0.55), Vector2(0.35, -0.85)], [Vector2(-0.2, -0.1), Vector2(0.05, 0.35), Vector2(-0.25, 0.85)], [Vector2(0.05, 0.35), Vector2(0.85, 0.2)]]:
			var pts := PackedVector2Array()
			for q: Vector2 in line: pts.append(at + q * r)
			draw_polyline(pts, mark, 0.12 * r, true)
		6: _cut(at, r * 0.98, 0.0, PI * 0.5, mark)
		7: for y: float in [-0.35, 0.3]:
			var pts := PackedVector2Array()
			for k in 7: pts.append(at + Vector2(-0.78 + 0.26 * k, y + (0.16 if k % 2 == 0 else -0.16)) * r)
			draw_polyline(pts, mark, 0.17 * r, true)
		8:
			var pts := PackedVector2Array()
			for k in 34: pts.append(at + Vector2.from_angle(k * 0.36) * r * (0.10 + 0.021 * k))
			draw_polyline(pts, mark, 0.13 * r, true)
		9:
			for k in 26:
				var way := Vector2.from_angle(TAU * k / 26.0)
				draw_line(at + way * r * 0.8, at + (way * 1.22 + way.orthogonal() * 0.12) * r, base.darkened(0.12 if k % 2 == 0 else 0.0), 2.4 * s, true)


# the part of a ball beyond a straight cut, `off` from the middle, on the side `turn` points to
func _cut(at: Vector2, r: float, off: float, turn: float, colour: Color) -> void:
	var half := acos(off)
	var pts := PackedVector2Array()
	for k in 21: pts.append(at + Vector2.from_angle(turn - PI * 0.5 + lerpf(-half, half, k / 20.0)) * r * Vector2(1.0, 1.0))
	draw_colored_polygon(pts, colour)


## A dark plate with the eggs themselves on it, and in words what they are: two strong ones and the heart that saves, or five weak ones.
func _draw_eggs(which: int, s: float) -> void:
	var r := eggs_rect(which)
	var hot := shaper.over_eggs == which or shaper.focus == Kin.COUNT + which
	Ink.plate(self, r, 1.0, Ink.WARM if hot else INK, 34.0 * s)
	var n := 2 if which == 0 else 5
	var high := (24.0 if which == 0 else 17.0) * s
	var gap := (48.0 if which == 0 else 25.0) * s
	var mid := Vector2(r.position.x + (38.0 if which == 0 else 25.0) * s, r.position.y + (40.0 if which == 0 else 42.0) * s)
	for i in n:
		var at := mid + Vector2(i * gap, 0.0 if shaper.less_motion or not hot else sin(shaper.clock * 9.0 + i) * 2.0 * s)
		var pts := PackedVector2Array()
		for k in 28:
			var a := TAU * k / 28.0
			pts.append(at + Vector2(cos(a) * high * (0.76 + 0.10 * sin(a)), sin(a) * high))
		draw_colored_polygon(pts, PAPER)
		draw_circle(at + Vector2(-high * 0.2, high * 0.15), high * 0.16, shaper.kin.looks.base, true, -1.0, true)
		draw_circle(at + Vector2(high * 0.25, -high * 0.3), high * 0.12, shaper.kin.looks.base, true, -1.0, true)
	var x := r.position.x + (WORDS_AT[which]) * s
	Ink.write(self, lines, EGG_WORDS[which], Vector2(x, r.position.y + (49.0 if which == 0 else 51.0) * s), roundi(26 * s), PAPER, 1.0, 0.0, false)
	if which == 0: Ink.write(self, lines, EGG_SAVES, Vector2(r.get_center().x, r.position.y + 92.0 * s), roundi(20 * s), PAPER if hot else SAVES, 1.0, 0.5, false)
	if shaper.device == "pad" and hot: Ink.keyed(self, lines, "[A]", Vector2(r.position.x - 24.0 * s, r.get_center().y + 7.0 * s), roundi(20 * s), INK, 1.0, 0.5, false)
	if shaper.device == "keys": Ink.write(self, lines, str(which + 1), Vector2(r.position.x - 20.0 * s, r.get_center().y + 7.0 * s), roundi(20 * s), Ink.SOFT, 1.0, 0.5, false)


## The same arrow as on the island, over what to click next.
func _arrow(at: Vector2, s: float) -> void:
	if not shaper.less_motion: at.y += (5.0 * sin(shaper.clock * 4.5) - 5.0) * s
	draw_circle(at, 27.0 * s, PAPER, true, -1.0, true)
	draw_circle(at, 23.0 * s, INK, true, -1.0, true)
	draw_polyline(PackedVector2Array([at + Vector2(-10.0, -5.0) * s, at + Vector2(0.0, 7.0) * s, at + Vector2(10.0, -5.0) * s]), PAPER, 5.0 * s, true)


## Two pictures that belong together: a clay rope over them when both are on, a thin dashed thread while one half is still to be had.
func _draw_ties(s: float) -> void:
	for tie: Dictionary in shaper.ties():
		var a := slot_rect(int(tie.a))
		var b := slot_rect(int(tie.b))
		var from := Vector2(a.get_center().x, a.position.y + 8.0 * s)
		var to := Vector2(b.get_center().x, b.position.y + 8.0 * s)
		var up := (22.0 + absf(to.x - from.x) * 0.07) * s
		if not shaper.less_motion: up += sin(shaper.clock * 1.8 + from.x) * 1.5 * s
		var pts := PackedVector2Array()
		for k in 33:
			var t := k / 32.0
			pts.append(from.lerp(to, t) - Vector2(0.0, sin(PI * t) * up))
		if bool(tie.done):
			draw_polyline(pts, Color(INK, 0.8), 11.0 * s, true)
			draw_polyline(pts, Color("#c99a68"), 7.0 * s, true)
			for k in range(2, 31, 3): draw_line(pts[k] + Vector2(-2.5, -3.0) * s, pts[k] + Vector2(2.5, 3.0) * s, Color(INK, 0.45), 1.6 * s, true)
			for p: Vector2 in [from, to]: draw_circle(p, 6.0 * s, INK, true, -1.0, true)
		else:
			for k in range(0, 32, 2): draw_line(pts[k], pts[k + 1], Color(INK, 0.45), 1.8 * s, true)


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
				var out: bool = not shaper.in_hand.is_empty() and int(shaper.in_hand.f) == f and not shaper.in_hand.off
				draw_texture_rect(icons.pictures[f], at, false, Color(1, 1, 1, 0.25 if out else (1.0 if shaper.can_take(f) else 0.38)))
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
		if step == 3: _draw_diet(Vector2(rect.get_center().x + 24.0 * s, y), shaper.kin.hunter_branch(f), shaper.kin.diet(), s)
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


## Beside the third dot: a bone for a hunter's third step, a bush for a grazer's, as large as the body leans that way.
func _draw_diet(at: Vector2, hunter: bool, diet: int, s: float) -> void:
	var size := (1.0 + 0.3 * maxf((diet if hunter else -diet) - 1, 0.0)) * s
	if hunter:
		draw_line(at + Vector2(-4.0, 2.0) * size, at + Vector2(4.0, -2.0) * size, INK, 2.6 * size, true)
		for q: Vector2 in [Vector2(-5.0, 0.6), Vector2(-4.0, 3.6), Vector2(4.0, -3.6), Vector2(5.0, -0.6)]: draw_circle(at + q * size, 1.8 * size, INK, true, -1.0, true)
	else:
		for q: Vector3 in [Vector3(-3.4, 1.2, 3.4), Vector3(3.4, 1.2, 3.4), Vector3(0.0, -2.6, 4.0)]: draw_circle(at + Vector2(q.x, q.y) * size, q.z * size, Color("#5f7a3a"), true, -1.0, true)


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
