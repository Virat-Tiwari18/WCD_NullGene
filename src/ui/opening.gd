class_name Opening
extends CanvasLayer
## The first thing on the screen: the name of the game with its missing letter, whose game it is, and five animals that look up from the
## bottom edge. The name stands where the title shows it, so nothing jumps when the paper goes. Any key goes on. It frees itself.
## The picture the engine shows while it loads (assets/boot.png) is this one before anybody has come up: tests/look_opening.gd makes it.

signal over

const HOLD := 3.4
const DOWN := 0.45                            # seconds they take to go again
const WHO: Array = [["lime", 0.17, 0.0], ["pink", 0.335, 24.0], ["orange", 0.665, 24.0], ["yellow", 0.83, 0.0], ["purple", 0.5, 0.0]]      # across the screen, and how much deeper
const HIGH := 330.0                           # what is seen of them, at 1080 lines

var less_motion := false
var _t := 0.0
var _word: Title._Word
var _line: Label
var _back: ColorRect
var _out := false
var _all: Array[TextureRect] = []
var _open: Array[Texture2D] = []
var _shut: Array[Texture2D] = []


func _ready() -> void:
	layer = 60
	_back = ColorRect.new()
	_back.color = Ink.PAPER
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.clip_contents = true
	add_child(_back)
	_word = Title._Word.new()
	_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_word.size = get_viewport().get_visible_rect().size
	_back.add_child(_word)
	_word.prepare(load("res://assets/fonts/%s.ttf" % Ink.NAME))
	_line = Ink.dress(Label.new(), 46, Ink.NAME)
	_line.text = "A game by Virat Tiwari"
	_line.anchor_right = 1.0
	_line.offset_top = 556.0
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.modulate.a = 0.0
	_back.add_child(_line)
	for w: Array in WHO:
		_open.append(load("res://assets/portraits/%s.png" % w[0]))
		_shut.append(load("res://assets/portraits/%s_shut.png" % w[0]))
		var r := TextureRect.new()
		r.texture = _open[_open.size() - 1]
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.size = Vector2.ONE * (560.0 if w[0] == "purple" else 480.0)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_back.add_child(r)
		_all.append(r)
	_place()


## Where everybody is at this moment.
func _place() -> void:
	var all := get_viewport().get_visible_rect().size
	if _word.size != all: _word.size = all               # the name stays in the middle of a window that changes
	var gone := smoothstep(0.0, DOWN, _t) if _out else 0.0
	for i in _all.size():
		var r := _all[i]
		var t: float = _t - 0.35 - 0.11 * [1, 3, 2, 4, 0][i]
		var up: float = 1.0 if _out else 0.0 if t <= 0.0 else smoothstep(0.0, 0.3, t) if less_motion else 1.0 - exp(-7.0 * t) * cos(11.0 * t)
		up *= 1.0 - gone
		var high: float = (HIGH + (60.0 if i == 4 else 0.0)) - float(WHO[i][2])
		r.position = Vector2(all.x * float(WHO[i][1]) - r.size.x * 0.5, all.y - high * up + 40.0 * (1.0 - up))
		var b: float = _t - 1.5 - 0.23 * [2, 0, 3, 1, 4][i]
		r.texture = _shut[i] if not _out and (b > 0.0 and b < 0.13 or b > 0.95 and b < 1.06) else _open[i]


func _process(dt: float) -> void:
	_t += minf(dt, 0.05)
	_place()
	if not _out:
		_line.modulate.a = smoothstep(0.15, 0.6, _t)
		if _t > HOLD:
			_out = true
			_t = 0.0
		return
	_line.modulate.a = 1.0 - smoothstep(0.0, 0.3, _t)
	_back.self_modulate.a = 1.0 - smoothstep(DOWN - 0.1, DOWN + 0.4, _t)
	_word.modulate.a = _back.self_modulate.a
	if _t > DOWN + 0.4:
		over.emit()
		queue_free()


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton): return
	get_viewport().set_input_as_handled()
	if not _out and _t > 0.3: _t = maxf(_t, HOLD)
