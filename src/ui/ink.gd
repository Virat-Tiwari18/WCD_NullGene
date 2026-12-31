class_name Ink
extends RefCounted
## The one way words are written in this game. Dark ink on paper: over the land and the sky the words bring their own piece of paper with
## them, so they read the same on snow, on red clay and at night. Nothing is smaller than SMALLEST, nothing fainter than SOFT.
## tests/ink_test.gd checks the colours, and that no other script of the game writes words by itself.

const INK := Color("#2b2622")
const PAPER := Color("#E7E3DB")
const SOFT := Color("#554b43")        # words that matter less. Still seven to one on paper
const WARM := Color("#98351f")        # the word under the hand
const SMALLEST := 20                  # at 1080 lines
const RATIO := 4.5                    # what every word must reach against what is behind it, whatever that is
const PLATE := 0.94                   # how much of the paper is there
const NAME := "BagelFatOne-Regular"
const LINE := "DMMono-Medium"

static var _box: StyleBoxFlat


## A piece of paper with round ends.
static func plate(on: CanvasItem, r: Rect2, a := 1.0, col := PAPER, round_by := 26.0) -> void:
	if a <= 0.0: return
	if _box == null:
		_box = StyleBoxFlat.new()
		_box.anti_aliasing_size = 1.0
	_box.bg_color = Color(col, a * (PLATE if col == PAPER else 1.0))
	_box.set_corner_radius_all(int(minf(minf(r.size.x, r.size.y) * 0.5, round_by)))
	_box.shadow_color = Color(INK, 0.16 * a)
	_box.shadow_size = 5
	_box.shadow_offset = Vector2(0, 2)
	on.draw_style_box(_box, r)


## Words from the left end of their baseline. `align` 0 starts at `at`, 0.5 centres on it, 1 ends there. Returns the paper's rectangle.
static func write(on: CanvasItem, font: Font, text: String, at: Vector2, px: int, col := INK, a := 1.0, align := 0.0, plated := true) -> Rect2:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var p := at - Vector2(w * align, 0.0)
	var r := Rect2(p + Vector2(-0.62 * px, -1.12 * px), Vector2(w + 1.24 * px, 1.62 * px))
	if plated: plate(on, r, a)
	on.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(col, a))
	return r


## "Go home. [E] at the nest": what stands in brackets is drawn as a key. Centred on `at`, the baseline.
static func keyed(on: CanvasItem, font: Font, text: String, at: Vector2, px: int, col := INK, a := 1.0, align := 0.5, plated := true) -> Rect2:
	var bits := _bits(text)
	var wide := 0.0
	for b: Array in bits: wide += font.get_string_size(b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + (px * 0.72 if b[1] else 0.0)
	var x := at.x - wide * align
	var r := Rect2(Vector2(x - 0.62 * px, at.y - 1.22 * px), Vector2(wide + 1.24 * px, 1.82 * px))
	if plated: plate(on, r, a)
	for b: Array in bits:
		var w := font.get_string_size(b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if b[1]:
			plate(on, Rect2(x, at.y - 0.98 * px, w + px * 0.72, 1.34 * px), a, col, px * 0.32)
			on.draw_string(font, Vector2(x + px * 0.36, at.y), b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(PAPER, a))
			x += w + px * 0.72
		else:
			on.draw_string(font, Vector2(x, at.y), b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(col, a))
			x += w
	return r


static func _bits(text: String) -> Array:
	var out := []
	var rest := WildInput.printed(text)
	while rest != "":
		var i := rest.find("[")
		var j := rest.find("]", i)
		if i < 0 or j < 0:
			out.append([rest, false])
			break
		if i > 0: out.append([rest.left(i), false])
		out.append([rest.substr(i + 1, j - i - 1), true])
		rest = rest.substr(j + 1)
	return out


## "WASD  walk.   Mouse  look." -> "[WASD] walk.   [Mouse] look.": two spaces stand after a key.
static func caps(hint: String) -> String:
	var out := PackedStringArray()
	for part in hint.split("   ", false):
		var i := part.find("  ")
		out.append("[%s] %s" % [part.left(i), part.substr(i + 2)] if i > 0 else part)
	return "   ".join(out)


## A Label in this hand. `on` = "" bare (only where paper is behind it), "paper" its own piece of paper, "ink" the other way round.
static func dress(l: Label, px: int, font := LINE, on := "", col := INK) -> Label:
	l.add_theme_font_override("font", load("res://assets/fonts/%s.ttf" % font))
	l.add_theme_font_size_override("font_size", maxi(px, SMALLEST))
	l.add_theme_color_override("font_color", PAPER if on == "ink" else col)
	if on == "":
		l.remove_theme_stylebox_override("normal")
		return l
	var b := StyleBoxFlat.new()
	b.bg_color = col if on == "ink" else Color(PAPER, PLATE)
	b.set_corner_radius_all(roundi(px * 0.9))
	b.content_margin_left = px * 0.7
	b.content_margin_right = px * 0.7
	b.content_margin_top = px * 0.18
	b.content_margin_bottom = px * 0.22
	b.shadow_color = Color(INK, 0.16)
	b.shadow_size = 5
	b.shadow_offset = Vector2(0, 2)
	l.add_theme_stylebox_override("normal", b)
	return l


## A big letter in the colour of an animal, for names: ink round it, because yellow on paper cannot be read.
static func letter(on: CanvasItem, font: Font, at: Vector2, text: String, px: int, clay: Color, a := 1.0) -> void:
	on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, roundi(px * 0.07), Color(INK, a))
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(clay, a))


## How far two colours are apart, 1 to 21, the way the web counts it.
static func contrast(a: Color, b: Color) -> float:
	var x := a.srgb_to_linear().get_luminance()
	var y := b.srgb_to_linear().get_luminance()
	return (maxf(x, y) + 0.05) / (minf(x, y) + 0.05)
