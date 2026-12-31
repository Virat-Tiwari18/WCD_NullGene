class_name Lesson
extends CanvasLayer
## The practice island: one small calm island with one cliff, and one thing to do at a time. Each task stands at the top of the screen until
## it is done, and a mark shows where to go. It also keeps the island kind: hearts come in when they are needed, the young grow fast, and
## the one hunter comes when it is its turn and goes again.
## setup(); every frame take() the events of the ticks and step(); table() while the studio table is open. `skipped` when Enter was held.

signal skipped

const STEPS: Array[String] = ["walk", "jump", "call", "eat", "hearts", "nest", "hunter", "wall", "lay", "hatch", "young", "climb"]
const SAYS := {
	"walk": ["Walk around", "[WASD] to walk. [Mouse] to look around.", "[Left stick] to walk. [Right stick] to look around."],
	"jump": ["Run and jump", "Hold [Shift] to run. Press [Space] to jump.", "Press [L3] to run. Press [A] to jump."],
	"call": ["Call your pack", "Press [Q]. If you die, you carry on as the next one in the pack.", "Press [LB]. If you die, you carry on as the next one in the pack."],
	"eat": ["Eat some berries", "Stand next to the marked bush and [click].", "Stand next to the marked bush and press [X]."],
	"hearts": ["Collect three hearts", "A fed pack makes hearts. The counter is at the top left.", "A fed pack makes hearts. The counter is at the top left."],
	"nest": ["Build a nest", "Go to the marked spot and press [E]. If everyone dies, you start again here.", "Go to the marked spot and press [B]. If everyone dies, you start again here."],
	"hunter": ["Fight off the hunter", "The red stroke points at it. Get close and [click] to pounce.", "The red stroke points at it. Get close and press [X] to pounce."],
	"wall": ["Try to climb the cliff", "Walk to the marker and keep going.", "Walk to the marker and keep going."],
	"lay": ["Grow longer legs", "Yours are too short, but your young can have better ones. Press [E] at a nest.", "Yours are too short, but your young can have better ones. Press [B] at a nest."],
	"hatch": ["Wait for the eggs", "They hatch and grow up quickly here.", "They hatch and grow up quickly here."],
	"young": ["Switch to the young one", "Press [Tab]. The old ones can't climb, so they stay behind.", "Press [Back]. The old ones can't climb, so they stay behind."],
	"climb": ["Reach the egg", "Climb the cliff with at least three of you. The egg marker shows the way.", "Climb the cliff with at least three of you. The egg marker shows the way."],
	"legs": ["Pick the legs", "[Click] the picture in the dashed ring.", "Move to the picture in the dashed ring and press [A]."],
	"eggs": ["Lay the eggs", "Press [Enter], or drag the body first if you want another shape.", "Press [Start], or reshape the body first if you like."],
	"again": ["The legs are still too short", "Press [E] at the nest again and pick the legs this time.", "Press [B] at the nest again and pick the legs this time."],
	"done": ["Tutorial complete", "Every island needs a different part. Your first journey starts now.", "Every island needs a different part. Your first journey starts now."],
}

var sim: WildSim
var hud: WildHud
var view: WildView
var input: WildInput
var shaper: Shaper
var less_motion := false
var at := 0
var step_t := 0.0
var _page := Control.new()
var _big: Font = load("res://assets/fonts/%s.ttf" % Ink.NAME)
var _small: Font = load("res://assets/fonts/%s.ttf" % Ink.LINE)
var _says := ""                       # what stands there now, a key of SAYS
var _a := 0.0
var _goes := false                    # the text that is done fades before the next one comes
var _seen := {}                       # what has happened since this task began
var _walked := 0.0
var _was := Vector2.INF
var _hunter := -1
var _held := 0.0
var _table := false
var _bush := -1
var _look_t := 0.0
var _quiet := true
var _wrong := false


func _init() -> void:
	layer = 12
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.draw.connect(_paint)
	add_child(_page)


func setup(p_sim: WildSim, p_hud: WildHud, p_view: WildView, p_input: WildInput, p_shaper: Shaper) -> void:
	sim = p_sim
	hud = p_hud
	view = p_view
	input = p_input
	shaper = p_shaper
	calm(sim)
	if hud:
		hud.lesson = true
		hud.show_egg = false
		hud.allows = allows


## What makes this island different in the rules: always the same bright morning, no rain, no way to lose it.
static func calm(s: WildSim) -> void:
	s.hour = 42.0
	s.gentle = true
	s.free_hatch = 99
	s.hearts = 0.0


func now() -> String: return STEPS[at] if at < STEPS.size() else "done"


## What the hand may do now: nobody lays eggs before it is their turn.
func allows(offer: String) -> bool:
	match offer:
		"nest": return at >= STEPS.find("nest")
		"breed": return now() == "lay"
	return true


func take(events: Array) -> void:
	for e: Array in events:
		var mine: bool = sim.leader != null and e.size() > 1 and typeof(e[1]) == TYPE_INT and int(e[1]) == sim.leader.id
		match int(e[0]):
			WildSim.Ev.JUMP: if mine: _seen["jump"] = true
			WildSim.Ev.CALL: if mine: _seen["call"] = true
			WildSim.Ev.ATE: if mine: _seen["eat"] = true
			WildSim.Ev.NEST: _seen["nest"] = true
			WildSim.Ev.FAILED, WildSim.Ev.MISSING: _seen["wall"] = true
			WildSim.Ev.EGGS:
				_seen["eggs"] = true
				_wrong = not sim.can_pass(sim.kins[sim.kins.size() - 1])


## A tick of the lesson, after the ticks of the rules. `quiet`: a glimpse, a flight, a win.
func step(dt: float, quiet := false) -> void:
	_quiet = quiet
	if quiet or sim == null: return
	step_t += dt
	var l := sim.leader
	if l and l.alive():
		if _was.is_finite() and l.pos.distance_to(_was) < 1.0: _walked += l.pos.distance_to(_was)
		_was = l.pos
	for b in sim.pack():
		if b.age < 0.99: b.age = minf(b.age + dt / 9.0, 0.995)          # the last step is left to the rules
	_send_off(dt)
	var want := {"hearts": 3.0, "nest": sim.price_nest(), "lay": sim.price_brood()}
	if want.has(now()) and sim.hearts < want[now()]: sim.hearts = minf(sim.hearts + dt * 0.6, want[now()] + 0.01)
	if l and l.alive() and step_t > 1.0 and _done(): _next()
	_mark(dt)


func _done() -> bool:
	match now():
		"walk": return _walked > 4.0
		"hearts": return sim.hearts >= 3.0 and step_t > 6.0
		"nest": return _seen.has("nest") or sim.nests.size() > 1
		"hunter":
			var h := sim.get_beast(_hunter)
			return step_t > 5.0 and (h == null or not h.alive() or h.hp < 0.4 * h.full) or step_t > 40.0
		"wall": return _seen.has("wall") or sim.missing >= 0 or (sim.in_band(sim.leader.pos) and step_t > 12.0)
		"lay": return _seen.has("eggs") and not _wrong
		"hatch": return _heir() != null or _new_leader()
		"young": return _new_leader()
		"climb": return sim.over == "won"
	return _seen.has(now())


func _new_leader() -> bool: return sim.leader.gen > 1 and sim.can_pass(sim.leader.kin)


func _heir() -> WildSim.Beast:
	for b in sim.pack(true):
		if b.gen > sim.leader.gen and sim.can_pass(b.kin): return b
	return null


func _next() -> void:
	at += 1
	step_t = 0.0
	_seen.clear()
	_wrong = false
	if now() == "hunter": _bring_hunter()
	if hud: hud.show_egg = at >= STEPS.find("climb")
	if now() == "wall": sim.missing = -1
	if now() == "lay" and sim.missing < 0:                       # however the cliff was tried, now it is known
		sim.missing = sim.isl.barrier
		sim.events.append([WildSim.Ev.MISSING, sim.isl.barrier])
	Sfx.play("sfx_press", 1.25, -9.0)


## One tired hunter, near enough to be met and far enough to be seen first.
func _bring_hunter() -> void:
	var l := sim.leader
	var best := Vector2.INF
	for k in 48:
		var p := l.pos + Vector2.from_angle(TAU * k / 24.0) * (6.5 if k < 24 else 8.5)
		if not sim.dry(p) or sim.isl.side_of(p) != -1 or sim.isl.band(p.x, p.y) > 0.0: continue
		if best.is_finite() and p.distance_to(sim.isl.nest) > best.distance_to(sim.isl.nest): continue      # from the side of home: away from the cliff
		best = p
	if not best.is_finite(): return
	var h := sim._add(WildSim.Role.HUNTER, sim.hunter, best)
	h.food = 0.1
	h.full *= 0.8
	h.hp = h.full
	h.mind = WildSim.Mind.STALK
	h.mind_t = 30.0
	h.prey = l.id
	_hunter = h.id
	sim.events.append([WildSim.Ev.WARN, "hunter", l.kin.feel, h.id])


## Once its part is over it runs, and is gone when nobody can see it any more.
func _send_off(_dt: float) -> void:
	if _hunter < 0 or now() == "hunter": return
	var h := sim.get_beast(_hunter)
	if h == null or not h.alive():
		_hunter = -1
		return
	h.mind = WildSim.Mind.FLEE
	h.mind_t = 2.0
	h.prey = -1
	if h.pos.distance_to(sim.leader.pos) > 13.0 or step_t > 25.0:
		sim.beasts.erase(h)
		sim._sweep.erase(h)
		sim._by_id.erase(h.id)
		_hunter = -1


## Where this task is.
func where() -> Vector2:
	var l := sim.leader
	match now():
		"walk", "eat":
			if _bush < 0 or sim.food_left[_bush] <= 0: _bush = _near_bush()
			return sim.isl.food[_bush] if _bush >= 0 else Vector2.INF
		"nest":
			var best := Vector2.INF
			for p in sim.isl.sites:
				if sim.isl.side_of(p) == -1 and (not best.is_finite() or p.distance_to(l.pos) < best.distance_to(l.pos)): best = p
			return best
		"wall":
			var z := lerpf(l.pos.y, sim.isl.goal.y, 0.35)
			return Vector2(sim.isl.band_x(z) - 0.6, z)
		"lay":
			var best := Vector2.INF
			for n in sim.nests:
				if not best.is_finite() or l.pos.distance_to(n.p) < l.pos.distance_to(best): best = n.p
			return best
		"climb": return Vector2.INF                                  # the dashed egg says that, as on every island
	return Vector2.INF


func _near_bush() -> int:
	var best := -1
	var bd := 1e9
	for i in sim.isl.food.size():
		if sim.food_left[i] <= 0 or sim.isl.food_kind[i] == 3 or not sim.can_eat(sim.leader.kin, i) or sim.isl.side_of(sim.isl.food[i]) != -1: continue
		var d := sim.isl.food[i].distance_to(sim.leader.pos)
		if d < bd:
			bd = d
			best = i
	return best


func _mark(dt: float) -> void:
	_look_t -= dt
	if hud == null or _look_t > 0.0: return
	_look_t = 0.2
	var p := where() if sim.leader and sim.leader.alive() else Vector2.INF
	var near: bool = p.is_finite() and p.distance_to(sim.leader.pos) < 1.2
	hud.target = Vector3(p.x, view.ground_at(p) + (1.5 if now() == "wall" else 1.05), p.y) if p.is_finite() and not near else Vector3.INF


# --------------------------------------------------------------------- the words

## While the studio table is open: which of its two things comes next.
func table(on: bool) -> void:
	_table = on
	layer = 12 if not on else 8


func _wanted() -> String:
	if _table: return "eggs" if shaper and shaper.kin and sim.can_pass(shaper.kin) else "legs"
	if _quiet and now() != "done": return ""
	if now() == "lay" and _wrong: return "again"
	return now()


func _process(dt: float) -> void:
	var want := _wanted()
	if want != _says:
		_a = move_toward(_a, 0.0, dt * 6.0)
		if _a <= 0.0: _says = want
	elif _says != "": _a = move_toward(_a, 1.0, dt * 4.0)
	var enter := not _table and not _quiet and input != null and input.enabled and (Input.is_physical_key_pressed(KEY_ENTER) or Input.is_physical_key_pressed(KEY_KP_ENTER))
	_held = _held + dt if enter else 0.0
	if _held > 1.0:
		_held = -999.0
		skipped.emit()
	_page.queue_redraw()


func _paint() -> void:
	var k := minf(_page.size.x / 1920.0, _page.size.y / 1080.0)
	var mid := _page.size.x * 0.5
	if _says != "" and _a > 0.01:
		var t: Array = SAYS[_says]
		var line: String = t[1 if input == null or input.device == "keys" else 2]
		var lift := 0.0 if less_motion else (1.0 - _a) * -12.0 * k
		var px := roundi(26 * k)
		var wide := maxf(_big.get_string_size(t[0], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(48 * k)).x, _small.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 40.0 * k) + 88.0 * k
		if _table:                                                # one line there: the animal needs the room
			var head: float = _big.get_string_size(t[0], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(32 * k)).x + 26.0 * k
			var line_w := 0.0
			for b: Array in Ink._bits(line): line_w += _small.get_string_size(b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(24 * k)).x + (24.0 * k * 0.72 if b[1] else 0.0)
			var x := mid - (head + line_w) * 0.5
			Ink.plate(_page, Rect2(x - 32.0 * k, 22.0 * k + lift, head + line_w + 64.0 * k, 66.0 * k), _a, Ink.PAPER, 33.0 * k)
			Ink.write(_page, _big, t[0], Vector2(x, 66.0 * k + lift), roundi(32 * k), Ink.INK, _a, 0.0, false)
			Ink.keyed(_page, _small, line, Vector2(x + head, 64.0 * k + lift), roundi(24 * k), Ink.INK, _a, 0.0, false)
			return
		var r := Rect2(mid - wide * 0.5, 30.0 * k + lift, wide, 158.0 * k)
		Ink.plate(_page, r, _a, Ink.PAPER, 32.0 * k)
		Ink.write(_page, _big, t[0], Vector2(mid, r.position.y + 58.0 * k), roundi(48 * k), Ink.INK, _a, 0.5, false)
		Ink.keyed(_page, _small, line, Vector2(mid, r.position.y + 104.0 * k), px, Ink.INK, _a, 0.5, false)
		# how far it is
		for i in STEPS.size():
			var p := Vector2(mid + (i - (STEPS.size() - 1) * 0.5) * 20.0 * k, r.end.y - 21.0 * k)
			if i < at: _page.draw_circle(p, 5.0 * k, Color(Ink.INK, _a), true, -1.0, true)
			elif i == at: _page.draw_circle(p, 7.0 * k, Color(Ink.WARM, _a), true, -1.0, true)
			else: _page.draw_arc(p, 4.5 * k, 0.0, TAU, 20, Color(Ink.SOFT, _a), 1.6 * k, true)
	if not _table and not _quiet and now() != "done" and input and input.device == "keys":
		var at_p := Vector2(40.0 * k, _page.size.y - 40.0 * k)
		var r := Ink.keyed(_page, _small, "Hold [Enter] to skip", at_p, roundi(20 * k), Ink.SOFT, 1.0, 0.0)
		if _held > 0.0: _page.draw_line(Vector2(r.position.x + 14.0 * k, r.end.y - 2.0 * k), Vector2(lerpf(r.position.x + 14.0 * k, r.end.x - 14.0 * k, minf(_held, 1.0)), r.end.y - 2.0 * k), Ink.WARM, 4.0 * k, true)


## The last word, when everybody has reached the egg.
func finish() -> void:
	at = STEPS.size()
	if hud: hud.target = Vector3.INF
