class_name FirstTime
extends CanvasLayer
## Asked once, before the first title: has this person played before? Two big buttons, mouse, arrows or pad. It frees itself.

signal answered(new_here: bool)

const ASK := "Have you played games like this before?"
const ANSWERS: Array = [
	["No, this is new to me", "Every step is explained.\nThree islands, easy mode."],
	["Yes", "Short tutorial,\nthen five islands."],
]
var _on := 0
var _rows: Array[Label] = []
var _under: Array[Label] = []
var _back: ColorRect
var _gone := false


func _ready() -> void:
	layer = 55
	_back = ColorRect.new()
	_back.color = Ink.PAPER
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_back)
	_line(ASK, 60, Ink.NAME, 0.5, 0.22)
	for i in ANSWERS.size():
		var x := 0.32 + 0.36 * i
		var b := _line(ANSWERS[i][0], 44, Ink.NAME, x, 0.44, "ink")
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.mouse_entered.connect(func() -> void: _to(i))
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: _say(i))
		_rows.append(b)
		_under.append(_line(ANSWERS[i][1], 26, Ink.LINE, x, 0.54))
	_line("You can change this later in the settings.", 22, Ink.LINE, 0.5, 0.80)
	_to(0)


func _line(text: String, px: int, font: String, x: float, y: float, on := "") -> Label:
	var l := Ink.dress(Label.new(), px, font, on)
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.anchor_left = x
	l.anchor_right = x
	l.anchor_top = y
	l.anchor_bottom = y
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_back.add_child(l)
	return l


func _to(i: int) -> void:
	_on = i
	for k in _rows.size(): Ink.dress(_rows[k], 44, Ink.NAME, "ink" if k == i else "paper")


func _say(i: int) -> void:
	if _gone: return
	_gone = true
	Sfx.play("sfx_press", 1.0, -5.0)
	answered.emit(i == 0)
	var t := create_tween()
	t.tween_property(_back, "modulate:a", 0.0, 0.3)
	t.tween_callback(queue_free)


func _input(event: InputEvent) -> void:
	if event is InputEventMouse: return
	if _gone or not event.is_pressed() or event.is_echo(): return
	if event is InputEventKey and event.keycode == KEY_F11: return
	if event.is_action("ui_left"): _to(0)
	elif event.is_action("ui_right"): _to(1)
	elif event.is_action("ui_accept"): _say(_on)
	get_viewport().set_input_as_handled()
