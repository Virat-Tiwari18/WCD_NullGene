class_name WildInput
extends Node
## Keyboard, mouse and pad turned into what the rules understand. The actions are added here, so project.godot stays as it is.
## read() once a frame, used() after a tick has taken the pressed-now flags. The camera takes look and zoom from here.

signal pause_pressed
signal next_pressed                          # next special: the owner of the sim moves its `power` on (the HUD does)

const DEADZONE := 0.22
const STICK_YAW := 2.8                        # radians a second at full stick
const STICK_PITCH := 1.8
const WHEEL_STEP := 0.07                      # zoom per notch
const CALM := 0.65                             # for somebody new the picture turns this much slower
const HOLD_PAUSE := 500                        # ms: Start let go sooner than this is a pause
const PAD_ZOOM := 0.6                         # zoom a second on the d-pad

## action -> keys (physical), mouse buttons, pad buttons, pad axes as [axis, direction]
const ACTIONS := {
	"wild_fwd": {"keys": [KEY_W, KEY_UP], "axes": [[JOY_AXIS_LEFT_Y, -1.0]]},
	"wild_back": {"keys": [KEY_S, KEY_DOWN], "axes": [[JOY_AXIS_LEFT_Y, 1.0]]},
	"wild_left": {"keys": [KEY_A, KEY_LEFT], "axes": [[JOY_AXIS_LEFT_X, -1.0]]},
	"wild_right": {"keys": [KEY_D, KEY_RIGHT], "axes": [[JOY_AXIS_LEFT_X, 1.0]]},
	"wild_look_left": {"axes": [[JOY_AXIS_RIGHT_X, -1.0]]},
	"wild_look_right": {"axes": [[JOY_AXIS_RIGHT_X, 1.0]]},
	"wild_look_up": {"axes": [[JOY_AXIS_RIGHT_Y, -1.0]]},
	"wild_look_down": {"axes": [[JOY_AXIS_RIGHT_Y, 1.0]]},
	"wild_run": {"keys": [KEY_SHIFT], "pad": [JOY_BUTTON_LEFT_STICK], "axes": [[JOY_AXIS_TRIGGER_RIGHT, 1.0]]},
	"wild_jump": {"keys": [KEY_SPACE], "pad": [JOY_BUTTON_A]},
	"wild_act": {"mouse": [MOUSE_BUTTON_LEFT], "pad": [JOY_BUTTON_X]},
	"wild_special": {"keys": [KEY_F], "mouse": [MOUSE_BUTTON_RIGHT], "pad": [JOY_BUTTON_Y]},
	"wild_next": {"keys": [KEY_R], "mouse": [MOUSE_BUTTON_MIDDLE], "pad": [JOY_BUTTON_DPAD_RIGHT]},
	"wild_hand": {"keys": [KEY_E], "pad": [JOY_BUTTON_B]},
	"wild_call": {"keys": [KEY_Q], "pad": [JOY_BUTTON_LEFT_SHOULDER]},
	"wild_crouch": {"keys": [KEY_C, KEY_CTRL], "pad": [JOY_BUTTON_RIGHT_SHOULDER]},
	"wild_out": {"mouse": [MOUSE_BUTTON_WHEEL_DOWN], "pad": [JOY_BUTTON_DPAD_UP]},
	"wild_in": {"mouse": [MOUSE_BUTTON_WHEEL_UP], "pad": [JOY_BUTTON_DPAD_DOWN]},
	"wild_pause": {"keys": [KEY_ESCAPE], "pad": [JOY_BUTTON_START]},
}

var device := "keys":                         # "keys" or "pad": what the hints name
	set(v):
		device = v
		on_pad = v == "pad"
var fresh := false                            # somebody who has never played: calmer, and no zoom
var enabled := true:                          # false while a menu is up: nothing is read
	set(v):
		enabled = v
		if not v: _forget()
var mouse_sense := 0.0026
var look := 1.0                               # the look speed of the settings, for mouse and stick
var up := 1.0                                 # -1: up and down the other way round
var pad_id := 0

static var on_pad := false                    # the hands are on a pad: its buttons are never renamed
static var namer := Callable()                # tests: func(physical: Key) -> String stands for the keyboard
static var _keys_in: RegEx

var hold_pause := false                       # on the practice island Start held skips it, so the pause waits for a short press to end
var _start_at := -1
var _act := false
var _jump := false
var _special := false
var _grab := false
var _call := false
var _pad_run := false                         # L3 clicks running on; it ends when the stick is let go
var _look := Vector2.ZERO
var _zoom := 0.0


func _ready() -> void:
	register()


## What is printed on the key that stands where QWERTY has `key`: Z for W on a French keyboard. Where nothing can be asked,
## or the sign is not one the type has, the QWERTY name.
static func name_of(key: Key) -> String:
	if namer.is_valid(): return namer.call(key)
	if DisplayServer.get_name() != "headless":
		var s := OS.get_keycode_string(DisplayServer.keyboard_get_label_from_physical(key))
		if s.length() == 1 and s.unicode_at(0) < 0x250: return s
	return OS.get_keycode_string(key)


## The letter keys of a line, "[E]" or "[WASD]", renamed to what is printed on this keyboard. Walking and using are by place,
## so the sign can differ; the table's M, V, X, Z are by letter and are never written this way.
static func printed(text: String) -> String:
	if on_pad or not "[" in text: return text
	if _keys_in == null: _keys_in = RegEx.create_from_string("\\[(WASD|[A-Z])\\]")
	var out := ""
	var from := 0
	for m in _keys_in.search_all(text):
		var names := ""
		for c in m.get_string(1): names += name_of(OS.find_keycode_from_string(c))
		out += text.substr(from, m.get_start() - from) + "[%s]" % names
		from = m.get_end()
	return out + text.substr(from)


## Puts the actions into the InputMap, once.
static func register() -> void:
	for name: String in ACTIONS:
		if InputMap.has_action(name): continue
		InputMap.add_action(name, DEADZONE if not name.ends_with("run") else 0.5)
		var d: Dictionary = ACTIONS[name]
		for k: int in d.get("keys", []):
			var e := InputEventKey.new()
			e.physical_keycode = k as Key
			e.device = -1
			InputMap.action_add_event(name, e)
		for b: int in d.get("mouse", []):
			var e := InputEventMouseButton.new()
			e.button_index = b as MouseButton
			e.device = -1
			InputMap.action_add_event(name, e)
		for b: int in d.get("pad", []):
			var e := InputEventJoypadButton.new()
			e.button_index = b as JoyButton
			e.device = -1
			InputMap.action_add_event(name, e)
		for a: Array in d.get("axes", []):
			var e := InputEventJoypadMotion.new()
			e.axis = a[0] as JoyAxis
			e.axis_value = a[1]
			e.device = -1
			InputMap.action_add_event(name, e)


## Mouse to the middle and hidden, or given back.
func capture(on: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	# which hands: the last one used
	if event is InputEventJoypadButton and event.pressed:
		device = "pad"
		pad_id = event.device
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		device = "pad"
		pad_id = event.device
	elif (event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed) or (event is InputEventMouseMotion and event.relative.length() > 3.0):
		device = "keys"


func _unhandled_input(event: InputEvent) -> void:
	if not enabled: return
	if event is InputEventMouseMotion:
		_look += Vector2(-event.screen_relative.x, event.screen_relative.y * up) * mouse_sense * (CALM if fresh else 1.0) * look      # screen pixels: the same turn at any window size
		return
	if hold_pause and event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START:
		get_viewport().set_input_as_handled()
		if event.pressed: _start_at = Time.get_ticks_msec()
		else:
			if _start_at >= 0 and Time.get_ticks_msec() - _start_at < HOLD_PAUSE: pause_pressed.emit()
			_start_at = -1
		return
	if event.is_action_pressed("wild_pause"):
		get_viewport().set_input_as_handled()      # the settings page hears it next and would shut again at once
		pause_pressed.emit()
		return
	if event.is_action_pressed("wild_act"): _act = true
	if event.is_action_pressed("wild_jump"): _jump = true
	if event.is_action_pressed("wild_special"): _special = true
	if event.is_action_pressed("wild_hand"): _grab = true
	if event.is_action_pressed("wild_call"): _call = true
	if event.is_action_pressed("wild_next"): next_pressed.emit()
	if event is InputEventJoypadButton and event.is_action_pressed("wild_run"): _pad_run = true
	if event is InputEventMouseButton and not fresh:       # a wheel turned by accident would bend the land into a ball
		if event.is_action_pressed("wild_out"): _zoom += WHEEL_STEP
		if event.is_action_pressed("wild_in"): _zoom -= WHEEL_STEP


## Walking straight on, with nothing else held: then the camera may help to steer.
func straight_on() -> bool:
	if not enabled: return false
	var s := Input.get_vector("wild_left", "wild_right", "wild_back", "wild_fwd", DEADZONE)
	return s.y > 0.5 and absf(s.x) < 0.3


## What the player wants, with walking turned to the way the camera looks. Pressed-now flags stay until used().
func read(cam_yaw: float) -> WildSim.Wish:
	var w := WildSim.Wish.new()
	if not enabled: return w
	var stick := Input.get_vector("wild_left", "wild_right", "wild_back", "wild_fwd", DEADZONE)
	if stick == Vector2.ZERO: _pad_run = false
	var fwd := Vector2(-sin(cam_yaw), -cos(cam_yaw))
	var right := Vector2(cos(cam_yaw), -sin(cam_yaw))
	w.move = (fwd * stick.y + right * stick.x).limit_length(1.0)
	w.run = _pad_run or Input.is_action_pressed("wild_run")
	w.crouch = Input.is_action_pressed("wild_crouch")
	w.act_held = Input.is_action_pressed("wild_act")
	w.jump_held = Input.is_action_pressed("wild_jump")
	w.act = _act
	w.jump = _jump
	w.special = _special
	w.grab = _grab
	w.call = _call
	return w


## A tick has taken the pressed-now flags.
func used() -> void:
	_act = false
	_jump = false
	_special = false
	_grab = false
	_call = false


## Radians to turn (x, left is positive) and to tip (y, down is positive) since the last call.
func take_look(dt: float) -> Vector2:
	var out := _look
	_look = Vector2.ZERO
	if not enabled: return Vector2.ZERO
	var s := Input.get_vector("wild_look_left", "wild_look_right", "wild_look_down", "wild_look_up", DEADZONE)
	s *= s.length()                                # fine near the middle, fast at the edge
	return out + Vector2(-s.x * STICK_YAW, -s.y * STICK_PITCH * up) * dt * look


## Change of zoom since the last call: above zero pulls the camera out.
func take_zoom(dt: float) -> float:
	var out := _zoom
	_zoom = 0.0
	if not enabled or fresh: return 0.0
	return out + (float(Input.is_joy_button_pressed(pad_id, JOY_BUTTON_DPAD_UP)) - float(Input.is_joy_button_pressed(pad_id, JOY_BUTTON_DPAD_DOWN))) * PAD_ZOOM * dt


## Both motors of the pad, only while the pad is in use. weak and strong 0..1, t seconds.
func rumble(weak: float, strong: float, t: float) -> void:
	if device == "pad": Input.start_joy_vibration(pad_id, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), t)


func _forget() -> void:
	used()
	_pad_run = false
	_start_at = -1
	_look = Vector2.ZERO
	_zoom = 0.0
