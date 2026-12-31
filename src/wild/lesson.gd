class_name Lesson
extends TaskCard
## The practice island: one small calm island with one cliff, and one thing to do at a time. A mark shows where to go, and the task stands at the
## top of the screen only when somebody is stuck at it. It also keeps the island kind: hearts come in when they are needed, the young grow fast, and
## the one hunter comes when it is its turn and goes again.
## `fresh` before setup(): for somebody who has never played, smaller tasks and the drawing of the keys.
## setup(); every frame take() the events of the ticks and step(); table() while the studio table is open. `skipped` when Enter was held.

signal skipped

const STEPS: Array[String] = ["walk", "jump", "call", "eat", "hearts", "nest", "hunter", "wall", "lay", "hatch", "young", "climb"]
const SAYS := {
	"walk": ["Walk around", "[WASD] to walk. [Mouse] to look around.", "[Left stick] to walk. [Right stick] to look around."],
	"jump": ["Run and jump", "Hold [Shift] to run. Press [Space] to jump.", "Press [L3] to run. Press [A] to jump."],
	"call": ["Call your pack", "Press [Q]. If you die, you carry on as the next one in the pack.", "Press [LB]. If you die, you carry on as the next one in the pack."],
	"eat": ["Eat some berries", "Stand next to the marked bush and press [E].", "Stand next to the marked bush and press [B]."],
	"hearts": ["Collect three hearts", "A fed pack makes hearts. The counter is at the top left.", "A fed pack makes hearts. The counter is at the top left."],
	"nest": ["Build a nest", "Go to the marked spot and press [E]. If everyone dies, you start again here.", "Go to the marked spot and press [B]. If everyone dies, you start again here."],
	"hunter": ["Fight off the hunter", "The red line at the edge points at it. Get close and [click] to pounce.", "The red line at the edge points at it. Get close and press [X] to pounce."],
	"wall": ["Try to climb the cliff", "Walk to the marker and keep going.", "Walk to the marker and keep going."],
	"lay": ["Lay eggs", "You can't climb, but your young can. Press [E] at a nest.", "You can't climb, but your young can. Press [B] at a nest."],
	"hatch": ["Wait for the eggs", "They hatch and grow up quickly here.", "They hatch and grow up quickly here."],
	"young": ["Switch to the young one", "Press [Tab]. The old ones can't climb, so they stay behind.", "Press [View], the small button left of the middle. The old ones stay behind."],
	"climb": ["Reach the egg", "Climb the cliff with at least three of you. The egg sign shows the way.", "Climb the cliff with at least three of you. The egg sign shows the way."],
	"legs": ["Put on legs or arms", "Both get you up the cliff. Drag one of the dashed rings onto the body.", "Both get you up the cliff. Move to a dashed ring and press [A]."],
	"eggs": ["Lay the eggs", "Two strong ones [1] or five small ones [2]. You can paint and reshape the body first.", "Two strong ones or five small ones. You can paint and reshape the body first."],
	"again": ["They still can't climb", "Press [E] at the nest again and put on legs or arms.", "Press [B] at the nest again and put on legs or arms."],
	"done": ["Tutorial complete", "Every island needs a different part. Your first journey starts now.", "Every island needs a different part. Your first journey starts now."],
}

## The same island for somebody who has never held a mouse in a game: one hand, one key, one thing at a time.
const STEPS_FRESH: Array[String] = ["look", "fwd", "steer", "jump", "run", "call", "eat", "hearts", "nest", "hunter", "wall", "lay", "hatch", "young", "climb"]
const SAYS_FRESH := {
	"look": ["Look around", "Move the [mouse] to the left and right.", "Push the [right stick] to the left and right.", ["Mouse"]],
	"fwd": ["Walk forward", "Hold down [W].", "Push the [left stick] up.", ["W"]],
	"steer": ["Walk to the arrow", "Hold down [W]. The way you look is the way you walk.\nTurn with the [mouse].", "Push the [left stick] up. The way you look is the way you walk.\nTurn with the [right stick].", ["W", "Mouse"]],
	"jump": ["Jump", "Press [Space], the long key at the bottom.", "Press [A].", ["Space"]],
	"run": ["Run", "Hold down [Shift] and [W] at the same time.", "Press the [left stick] in and push it up.", ["Shift", "W"]],
	"call": ["Call the others", "Press [Q]. Your pack comes to you.\nIf you die, you carry on as one of them.", "Press [LB]. Your pack comes to you.\nIf you die, you carry on as one of them.", ["Q"]],
	"eat": ["Eat some berries", "Walk to the bush with the arrow.\nThen press [E].", "Walk to the bush with the arrow.\nThen press [B].", ["W", "E"]],
	"hearts": ["Collect three hearts", "They appear by themselves when your pack has eaten.\nThe number is at the top left.", "They appear by themselves when your pack has eaten.\nThe number is at the top left."],
	"nest": ["Build a nest", "Walk to the arrow. Then press [E].", "Walk to the arrow. Then press [B].", ["W", "E"]],
	"hunter": ["Chase the hunter away", "Walk up to it and press the [left mouse button]\na few times.", "Walk up to it and press [X] a few times.", ["W", "Click"]],
	"wall": ["Try to climb the cliff", "Walk to the arrow and keep holding [W].", "Walk to the arrow and keep going.", ["W"]],
	"lay": ["Go to a nest", "You can't climb this, but your young can.\nWalk to the arrow and press [E].", "You can't climb this, but your young can.\nWalk to the arrow and press [B].", ["W", "E"]],
	"hatch": ["Wait for the eggs", "They hatch by themselves, and the young grow up quickly here.", "They hatch by themselves, and the young grow up quickly here."],
	"young": ["Become the young one", "Press [Tab], at the left edge of the keyboard.\nThis one can climb.", "Press [View], the small button left of the middle.\nThis one can climb.", ["Tab"]],
	"climb": ["Climb up to the egg", "Walk to the arrow. The young ones follow you.\nAt least three of you have to get there.", "Walk to the arrow. The young ones follow you.\nAt least three of you have to get there.", ["W", "Mouse"]],
	"legs": ["Put on legs or arms", "Hold the left mouse button on a picture with an arrow and pull it onto the body.", "Move to a picture with an arrow and press [A]."],
	"eggs": ["Now lay the eggs", "Two strong ones or five small ones? Click one at the bottom right.", "Two strong ones or five small ones? Move to one and press [A]."],
	"again": ["They still can't climb", "Go back to the nest, press [E]\nand put on legs or arms.", "Go back to the nest, press [B]\nand put on legs or arms.", ["W", "E"]],
	"done": ["Tutorial complete", "Every island needs a different part.\nThe card at the top always tells you what to do next.", "Every island needs a different part.\nThe card at the top always tells you what to do next."],
	"good": ["", "", ""],
}

## What stands on the card before any word does: [keys, pictures]. The arrow in the world says where.
const SHOWS := {
	"look": [["Mouse"], []],
	"walk": [["W", "A", "S", "D", "Mouse"], []],
	"fwd": [["W"], []],
	"steer": [["W", "Mouse"], []],
	"jump": [["Space"], []],
	"run": [["Shift", "W"], []],
	"call": [["Q"], ["pack"]],
	"eat": [["E"], ["berries"]],
	"hearts": [[], ["pack", "heart:1", "heart:2", "heart:3"]],
	"nest": [["E"], ["nest"]],
	"hunter": [["Click"], ["hunter"]],
	"wall": [["W"], []],
	"lay": [["E"], ["nest", "eggs"]],
	"hatch": [[], ["eggs", "young"]],
	"young": [["Tab"], ["young"]],
	"climb": [["W"], ["pack", "far"]],
	"legs": [[], []],
	"eggs": [[], []],
	"again": [["E"], ["nest", "eggs"]],
	"done": [[], ["tick"]],
	"good": [[], ["tick"]],
}

## how long somebody may be at a step without getting anywhere before its card comes
const PATIENCE_OF := {"look": 3.0, "walk": 3.0, "fwd": 3.0, "steer": 7.0, "jump": 5.0, "run": 5.0, "call": 5.0, "eat": 8.0, "hearts": 12.0,
	"nest": 9.0, "hunter": 5.0, "wall": 9.0, "lay": 9.0, "hatch": 12.0, "young": 5.0, "climb": 12.0}

var sim: WildSim
var view: WildView
var steps: Array[String] = STEPS
var at := 0
var step_t := 0.0
var _seen := {}                       # what has happened since this task began
var _walked := 0.0
var _was := Vector2.INF
var _hunter := -1
var _held := 0.0
var _looked := 0.0
var _yaw := INF
var _ran := 0.0
var _good := 0.0                       # a word of praise between two tasks
var _bush := -1
var _look_t := 0.0
var _quiet := true
var _wrong := false
var _ever := {}                       # what has been done at any time: such a task is passed when its turn comes
var _walk_mark := 0.0


func setup(p_sim: WildSim, p_hud: WildHud, p_view: WildView, p_input: WildInput, p_shaper: Shaper) -> void:
	sim = p_sim
	hud = p_hud
	view = p_view
	input = p_input
	shaper = p_shaper
	if fresh: steps = STEPS_FRESH
	calm(sim)
	if hud:
		hud.lesson = true
		hud.roof = 290.0
		hud.show_egg = false
		hud.allows = allows


## What makes this island different in the rules: always the same bright morning, no rain, no way to lose it.
static func calm(s: WildSim) -> void:
	s.hour = 42.0
	s.gentle = true
	s.free_hatch = 99
	s.hearts = 0.0


func now() -> String: return steps[at] if at < steps.size() else "done"


## What the hand may do now: nobody lays eggs before it is their turn.
func allows(offer: String) -> bool:
	match offer:
		"nest": return at >= steps.find("nest")
		"breed": return now() == "lay"
	return true


func take(events: Array) -> void:
	for e: Array in events:
		var mine: bool = sim.leader != null and e.size() > 1 and typeof(e[1]) == TYPE_INT and int(e[1]) == sim.leader.id
		match int(e[0]):
			WildSim.Ev.JUMP: if mine: _did("jump")
			WildSim.Ev.CALL: if mine: _did("call")
			WildSim.Ev.ATE:
				if mine:
					_did("eat")
					if now() == "hearts": progress()
			WildSim.Ev.HEART: if now() == "hearts": progress()
			WildSim.Ev.NEST: _did("nest")
			WildSim.Ev.FAILED, WildSim.Ev.MISSING: _seen["wall"] = true
			WildSim.Ev.EGGS:
				_seen["eggs"] = true
				_wrong = not sim.can_pass(sim.kins[sim.kins.size() - 1])


func _did(what: String) -> void:
	_seen[what] = true
	_ever[what] = true


func _already() -> bool:
	match now():
		"look": return _looked > 1.2
		"run": return _ran > 0.7
		"jump", "call", "eat", "nest": return _ever.has(now())
	return false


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
	_good = maxf(_good - dt, 0.0)
	if fresh:
		if hud and hud.camera:
			var y := hud.camera.global_rotation.y
			if is_finite(_yaw): _looked += absf(wrapf(y - _yaw, -PI, PI))
			_yaw = y
		if l and l.alive() and l.vel.length() > l.kin.speed * 1.2: _ran += dt
	_send_off(dt)
	var want := {"hearts": 3.0, "nest": sim.price_nest(), "lay": sim.price_brood()}
	if want.has(now()) and sim.hearts < want[now()]: sim.hearts = minf(sim.hearts + dt * 0.6, want[now()] + 0.01)
	if l and l.alive() and step_t > 1.0 and _done(): _next()
	_struggle(dt)
	_mark(dt)


## Whether this task is getting anywhere.
func _struggle(dt: float) -> void:
	var n := "again" if now() == "lay" and _wrong else now()
	if n != _step: _walk_mark = _walked
	wait(n, PATIENCE_OF.get(now(), 8.0), dt)
	var l := sim.leader
	if l == null or not l.alive(): return
	near(sim.isl.goal if now() == "climb" else where(), l.pos)
	if now() in ["walk", "fwd"] and _walked - _walk_mark > 0.6:
		_walk_mark = _walked
		progress()
	var h := sim.get_beast(_hunter)
	var wall := 0.0
	for hp in sim.wall_hp: wall += maxf(hp, 0.0)
	bites(h.hp if h else -1.0, wall)


func _done() -> bool:
	match now():
		"walk": return _walked > 4.0
		"look": return _looked > 1.2 or hud == null or step_t > 25.0
		"fwd": return _walked > 1.2
		"steer": return where().is_finite() and where().distance_to(sim.leader.pos) < 1.7
		"run": return _ran > 0.7 or step_t > 40.0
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
	_good = 0.9 if _was_out else 0.0            # no praise for what nobody had to be told
	at += 1
	while at < steps.size() and _already(): at += 1
	step_t = 0.0
	_seen.clear()
	_walked = 0.0
	_wrong = false
	if now() == "hunter": _bring_hunter()
	if hud: hud.show_egg = at >= steps.find("climb") and not fresh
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
		"walk", "steer", "eat":
			if _bush < 0 or sim.food_left[_bush] <= 0: _bush = _near_bush()
			return sim.isl.food[_bush] if _bush >= 0 else Vector2.INF
		"hunter":
			var h := sim.get_beast(_hunter) if fresh else null
			return h.pos if h and h.alive() else Vector2.INF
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
		"climb": return sim.isl.goal if fresh else Vector2.INF                                  # the dashed egg says that, as on every island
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
	_point(p, view, sim.leader.pos, {"wall": 1.5, "climb": 2.4}.get(now(), 1.05))


# --------------------------------------------------------------------- the words

func _wanted() -> String:
	if _table: return "eggs" if shaper and not shaper.open_question() else "legs"
	if _quiet and now() != "done": return ""
	if _good > 0.0 and now() != "done": return "good"
	if now() == "lay" and _wrong: return "again"
	return now()


func _words(key: String) -> Array:
	var w: Array = SAYS[key] if not fresh and SAYS.has(key) else SAYS_FRESH[key]
	var show: Array = SHOWS[key]
	if key == "jump" and not fresh: return [w[0], w[1], w[2], ["Shift", "Space"], []]
	return [w[0], w[1], w[2], _reach(show[0]) if key in ["eat", "nest", "hunter", "lay", "again"] else show[0], show[1]]


func sim_leader() -> WildSim.Beast: return sim.leader if sim else null


func _dots() -> Vector2i: return Vector2i(at, steps.size()) if _says not in ["done", "good"] else Vector2i.ZERO


func speaks() -> bool: return _says != "good" and super()


func _foot() -> String: return "Hold [%s] to skip" % ("Enter" if _keys() else "Start") if not _quiet and now() != "done" and (_age < 8.0 or _says not in ["", "good"]) and input else ""


func _process(dt: float) -> void:
	super(dt)
	var enter := not _table and not _quiet and input != null and input.enabled and (Input.is_physical_key_pressed(KEY_ENTER) or Input.is_physical_key_pressed(KEY_KP_ENTER) or Input.is_joy_button_pressed(input.pad_id, JOY_BUTTON_START))
	_held = _held + dt if enter else 0.0
	if _held > 1.0:
		_held = -999.0
		skipped.emit()


func _paint_foot(k: float) -> void:
	var r := Ink.keyed(_page, _small, _foot(), Vector2(40.0 * k, _page.size.y - 40.0 * k), roundi(20 * k), Ink.SOFT, 1.0, 0.0)
	if _held > 0.0: _page.draw_line(Vector2(r.position.x + 14.0 * k, r.end.y - 2.0 * k), Vector2(lerpf(r.position.x + 14.0 * k, r.end.x - 14.0 * k, minf(_held, 1.0)), r.end.y - 2.0 * k), Ink.WARM, 4.0 * k, true)


## The last word, when everybody has reached the egg.
func finish() -> void:
	at = steps.size()
	_good = 0.0
	if hud: hud.target = Vector3.INF
