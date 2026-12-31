class_name Chapter
extends CanvasLayer
## The card under the planet: which island of the five, the time of the year, what lies across it, and one line about that.
## show_for() or show_words() once; it fades in by itself, leave() fades it out and frees it.

var _card: PanelContainer


func show_for(index: int, family: int, line: String, of := 5) -> void:
	show_words("%s of %s.  %s." % [WildWords.NUMBER[index], WildWords.number(of), WildWords.SEASONS[index]], WildWords.PLACE[family], line, 0.745)


## A small line, a big one and another small one on a piece of paper; y is its top, 0..1 of the screen.
func show_words(small: String, big: String, line: String, y: float) -> void:
	if layer < 20: layer = 20
	_card = PanelContainer.new()
	var b := StyleBoxFlat.new()
	b.bg_color = Color(Ink.PAPER, Ink.PLATE)
	b.set_corner_radius_all(34)
	b.content_margin_left = 46.0
	b.content_margin_right = 46.0
	b.content_margin_top = 18.0
	b.content_margin_bottom = 24.0
	b.shadow_color = Color(Ink.INK, 0.14)
	b.shadow_size = 7
	b.shadow_offset = Vector2(0, 3)
	_card.add_theme_stylebox_override("panel", b)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = y
	_card.anchor_bottom = y
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	_card.add_child(rows)
	for row: Array in [[small, 24, Ink.LINE], [big, 66, Ink.NAME], [line, 24, Ink.LINE]]:
		var l := Ink.dress(Label.new(), row[1], row[2])
		l.text = row[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rows.add_child(l)
	_card.modulate.a = 0.0
	var t := create_tween()
	t.tween_interval(0.3)
	t.tween_property(_card, "modulate:a", 1.0, 0.35)


func leave() -> void:
	create_tween().tween_property(_card, "modulate:a", 0.0, 0.2)
	get_tree().create_timer(0.3).timeout.connect(queue_free)
