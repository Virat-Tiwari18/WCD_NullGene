class_name Chapter
extends CanvasLayer
## The card under the planet: which island of the five, the time of the year, what lies across it, and one line about that.
## show_for() once; it fades in by itself, leave() fades it out and frees it.

const INK := Color("#2b2622")
const PAPER := Color("#E7E3DB")

var _all: Array[Label] = []


func show_for(index: int, family: int, line: String) -> void:
	layer = 20
	_text("%s of five.  %s." % [WildWords.NUMBER[index], WildWords.SEASONS[index]], "DMMono-Medium", 21, 0.755, 0.9)
	_text(WildWords.PLACE[family], "BagelFatOne-Regular", 66, 0.79, 1.0)
	_text(line, "DMMono-Medium", 21, 0.885, 0.9)
	for i in _all.size():
		_all[i].modulate.a = 0.0
		var t := create_tween()
		t.tween_interval(0.35 + 0.22 * i)
		t.tween_property(_all[i], "modulate:a", 1.0, 0.35)


func leave() -> void:
	for l in _all: create_tween().tween_property(l, "modulate:a", 0.0, 0.2)
	get_tree().create_timer(0.3).timeout.connect(queue_free)


func _text(t: String, font: String, px: int, y: float, wide: float) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", load("res://assets/fonts/%s.ttf" % font))
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", INK)
	l.add_theme_color_override("font_outline_color", Color(PAPER, 0.85))
	l.add_theme_constant_override("outline_size", roundi(px * (0.42 if px < 40 else 0.18)))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.anchor_left = 0.5 - wide * 0.5
	l.anchor_right = 0.5 + wide * 0.5
	l.anchor_top = y
	l.anchor_bottom = y
	add_child(l)
	_all.append(l)
