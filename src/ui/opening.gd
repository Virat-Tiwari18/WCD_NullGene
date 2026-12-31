class_name Opening
extends CanvasLayer
## The first thing on the screen: whose game this is, on plain paper, and nothing else. Any key goes on. It frees itself.

signal over

const HOLD := 2.2
var _t := 0.0
var _l: Label
var _back: ColorRect
var _out := false


func _ready() -> void:
	layer = 60
	_back = ColorRect.new()
	_back.color = Ink.PAPER
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_back)
	_l = Ink.dress(Label.new(), 64, Ink.NAME)
	_l.text = "A game by Virat Tiwari"
	_l.set_anchors_preset(Control.PRESET_FULL_RECT)
	_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_l.modulate.a = 0.0
	_back.add_child(_l)


func _process(dt: float) -> void:
	_t += minf(dt, 0.1)
	if not _out:
		_l.modulate.a = smoothstep(0.15, 0.6, _t)
		if _t > HOLD:
			_out = true
			_t = 0.0
		return
	_l.modulate.a = 1.0 - smoothstep(0.0, 0.3, _t)
	_back.color.a = 1.0 - smoothstep(0.3, 0.75, _t)
	if _t > 0.75:
		over.emit()
		queue_free()


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton): return
	get_viewport().set_input_as_handled()
	if not _out and _t > 0.3: _t = maxf(_t, HOLD)
