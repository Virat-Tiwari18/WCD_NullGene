class_name Guide
extends TaskCard
## For somebody who has never played: on every island one thing to do now, and an arrow to it. It looks at how things stand and says the
## next step of the way every island goes: see what is in the way, collect hearts, lay eggs, wait, become the young one, cross.
## setup(); every frame step(). table() while the studio table is open.

## what stands in the way, and what to do once you have the part for it
const CROSS: Array = [
	["Walk to the arrow. You can see the holes now,\nso walk around them.", "", ["W", "Mouse"]],
	["Walk to the thorns with the arrow. Press the [left mouse button]\nuntil there is a gap.", "Walk to the thorns with the arrow. Press [X] until there is a gap.", ["W", "Click"]],
	["Walk to the arrow. Your legs are long enough to climb.", "", ["W", "Mouse"]],
	["Walk to a stone, press [E] to hold it and walk backwards with [S].\nPress [E] again to let go.", "Walk to a stone, press [B] to hold it and pull it back.\nPress [B] again to let go.", ["E", "S"]],
	["Walk to the arrow. You don't slip any more.", "", ["W", "Mouse"]],
	["Walk to the arrow. The stare hardly hurts you now.", "", ["W", "Mouse"]],
	["Swim to the arrow. You don't sink any more.", "", ["W", "Mouse"]],
	["Run to the edge with [Shift] and [W].\nThen hold down [Space] to glide across.", "Run to the edge. Then hold down [A] to glide across.", ["Shift", "W", "Space"]],
	["Walk to the arrow. The storm can't push you back now.", "", ["W", "Mouse"]],
	["Walk to the arrow. You notice the snappers now,\nso walk around them.", "", ["W", "Mouse"]],
]
## the same for the second part, see Kin.OTHER
const CROSS_OTHER: Array = [
	["Press [Q] to call. You hear where the holes are,\nand you can walk around them.", "Press [LB] to call. You hear where the holes are,\nand you can walk around them.", ["Q", "W"]],
	["Walk straight into the thorns and keep holding [W].\nYour shell pushes through.", "Walk straight into the thorns.\nYour shell pushes through.", ["W"]],
	["Walk to the arrow. You climb the cliff with your arms.", "", ["W"]],
	["Walk to a stone and press the [left mouse button]\nuntil it breaks.", "Walk to a stone and press [X] until it breaks.", ["W", "Click"]],
	["Walk to the arrow. Your claws hold on.", "", ["W"]],
	["Press [F]. While the cloud is around you,\nnothing can see you. Then walk to the arrow.", "Press [Y]. While the cloud is around you,\nnothing can see you. Then walk to the arrow.", ["F", "W"]],
	["Walk through the water to the arrow.\nYou can stand in it now.", "", ["W"]],
	["Run to the edge with [Shift] and [W].\nThen press [Space] to leap across.", "Run to the edge. Then press [A] to leap across.", ["Shift", "W", "Space"]],
	["Hold down [C] to crouch under your shell,\nand walk with [W].", "Hold down [RB] to crouch under your shell, and walk.", ["C", "W"]],
	["Press [F]. While the cloud is around you,\nthe snappers stay shut. Then walk to the arrow.", "Press [Y]. While the cloud is around you,\nthe snappers stay shut. Then walk to the arrow.", ["F", "W"]],
]
const HOLD := 1.4                             # seconds a task stays at least, so that nothing flickers
## how long somebody may be at a task without getting anywhere before its card comes
const PATIENCE_OF := {"hungry": 8.0, "hunter": 4.0, "home": 4.0, "find": 15.0, "hearts": 15.0, "lay": 10.0, "grow": 15.0, "young": 8.0, "cross": 10.0, "egg": 15.0, "gather": 8.0}

var sim: WildSim
var view: WildView
var now := ""
var _held := 0.0
var _quiet := true
var _t := 0.0
var _bush := -1
var _food := -1.0
var _hearts := -1.0


func setup(p_sim: WildSim, p_hud: WildHud, p_view: WildView, p_input: WildInput, p_shaper: Shaper) -> void:
	fresh = true
	sim = p_sim
	hud = p_hud
	view = p_view
	input = p_input
	shaper = p_shaper
	if hud:
		hud.guided = true
		hud.show_egg = false                       # one mark on the screen, and that is the arrow
		hud.allows = shows
		hud.roof = 290.0


func step(dt: float, quiet := false) -> void:
	_quiet = quiet
	if sim == null or quiet: return
	_held += dt
	_struggle(dt)
	_t -= dt
	if _t > 0.0: return
	_t = 0.15
	var want := pick()
	# danger does not wait, the rest does
	if want != now and (_held > HOLD or want in ["hunter", "home"] or now == ""):
		if now in ["hunter", "home"] and _held < 2.5: return
		now = want
		_held = 0.0
		_bush = -1
	if hud:
		if sim.leader and sim.leader.alive(): _point(where(), view, sim.leader.pos, 2.4 if now == "egg" else 1.05)
		else: hud.target = Vector3.INF


## Whether the task is getting anywhere: closer to the place, fed, a heart more, or a bite that lands.
func _struggle(dt: float) -> void:
	wait(now, PATIENCE_OF.get(now, 10.0), dt)
	var l := sim.leader
	if l == null or not l.alive(): return
	near(where(), l.pos)
	if now in ["hungry", "hearts", "grow"] and (_food >= 0.0 and l.food > _food + 0.01 or now == "hearts" and _hearts >= 0.0 and sim.hearts > _hearts + 0.01): progress()
	_food = l.food
	_hearts = sim.hearts
	var h := _hunter()
	var wall := 0.0
	for hp in sim.wall_hp: wall += maxf(hp, 0.0)
	bites(h.hp if h else -1.0, wall)


## Which prompt at the bottom fits what the card says. The key itself works all the same.
func shows(offer: String) -> bool:
	match offer:
		"breed": return now == "lay"
		"nest": return now not in ["hunter", "home"]                # a choice, not a step: the badge over the place says what it is good for
		"drag", "drop": return now == "cross" or offer == "drop"
	return true


## Whether this body gets over what lies across this island.
func fit(k: Kin) -> bool:
	return k.passes(sim.isl.barrier) > 0


## The next step, from how things stand.
func pick() -> String:
	var l := sim.leader
	if sim.over != "" or l == null or not l.alive(): return ""
	var h := _hunter()
	if h: return "home" if h.mind == WildSim.Mind.GUARD or h.leash else "hunter"
	var across := sim.isl.side_of(l.pos) > 0
	var ready := fit(l.kin)
	if l.food < 0.3 and not across: return "hungry"
	if (ready or sim.crossed) and across: return "gather" if l.pos.distance_to(sim.isl.goal) < 1.25 else "egg"          # the rules want the leader within 1.5
	if ready: return "cross"
	if _heir(): return "young"
	if _coming(): return "grow"
	if sim.missing < 0: return "find"
	if sim.hearts < sim.price_brood(): return "hearts"
	return "lay"


func _hunter() -> WildSim.Beast:
	for q in sim.beasts:
		if q.role != WildSim.Role.HUNTER or not q.alive() or q.pos.distance_to(sim.leader.pos) > 4.0: continue
		if q.mind == WildSim.Mind.GUARD: return q
		if q.mind not in [WildSim.Mind.STALK, WildSim.Mind.RUSH]: continue
		var prey := sim.get_beast(q.prey)
		if prey and prey.role == WildSim.Role.PACK: return q
	return null


func _heir() -> WildSim.Beast:
	for b in sim.pack(true):
		if b.gen > sim.leader.gen and fit(b.kin): return b
	return null


func _coming() -> bool:
	for e: Dictionary in sim.eggs:
		if fit(e.kin): return true
	for b in sim.pack():
		if b.young() and fit(b.kin): return true
	return false


## Where that is.
func where() -> Vector2:
	if sim == null or sim.leader == null: return Vector2.INF
	var l := sim.leader
	match now:
		"hunter":
			var h := _hunter()
			return h.pos if h else Vector2.INF
		"hungry", "hearts", "grow":
			if _bush < 0 or sim.food_left[_bush] <= 0: _bush = _near_bush()
			return sim.isl.food[_bush] if _bush >= 0 else Vector2.INF
		"find": return _front()
		"lay":
			var best := Vector2.INF
			for n in sim.nests:
				if sim.isl.side_of(n.p) > 0: continue
				if not best.is_finite() or l.pos.distance_to(n.p) < l.pos.distance_to(best): best = n.p
			return best
		"cross": return _front() if not sim.wall_hp.is_empty() else sim.isl.goal
		"egg", "gather": return sim.isl.goal
	return Vector2.INF


## A good place at what lies across the island: where there is a gap, or straight on the way to the egg.
func _front() -> Vector2:
	var l := sim.leader
	var z := clampf(lerpf(l.pos.y, sim.isl.goal.y, 0.35), -9.0, 9.0)
	var best := -1
	for i in sim.wall_hp.size():
		var open: bool = sim.wall_hp[i] <= 0.0 or sim.wall_at[i].distance_to(sim.isl.wall[i]) > 1.0
		if best < 0: best = i
		var open_best: bool = sim.wall_hp[best] <= 0.0 or sim.wall_at[best].distance_to(sim.isl.wall[best]) > 1.0
		if open and not open_best or open == open_best and absf(sim.isl.wall[i].y - z) < absf(sim.isl.wall[best].y - z): best = i
	if best >= 0:
		if sim.wall_hp[best] <= 0.0 or sim.wall_at[best].distance_to(sim.isl.wall[best]) > 1.0: return sim.isl.wall[best] + Vector2(1.6, 0.0)
		return sim.wall_at[best]
	return Vector2(sim.isl.band_x(z), z)


func _near_bush() -> int:
	var best := -1
	var bd := 1e9
	for i in sim.isl.food.size():
		if sim.food_left[i] <= 0 or sim.isl.food_kind[i] == 3 or not sim.can_eat(sim.leader.kin, i) or sim.isl.side_of(sim.isl.food[i]) != -1: continue
		var d := sim.isl.food[i].distance_to(sim.leader.pos)
		for h: Dictionary in sim.homes:
			if int(h.id) >= 0 and sim.isl.food[i].distance_to(h.p) < float(h.r) + 0.5: d += 30.0      # not into somebody's home
		if d < bd:
			bd = d
			best = i
	return best


# --------------------------------------------------------------------- the words

func _wanted() -> String:
	if _table: return "eggs" if shaper and not shaper.open_question() else "part"
	return "" if _quiet else now


func _foot() -> String: return "[Esc] to take a break" if not _quiet and _keys() and (_age < 8.0 or _says != "") else ""


## The two parts that help here, as words: "jaws or a shell".
func _parts() -> String:
	return WildWords.either(sim.kins[sim.kins.size() - 1], sim.isl.barrier)


func _parts_shown() -> Array:
	return sim.kins[sim.kins.size() - 1].answers(sim.isl.barrier).map(func(g: int) -> String: return "part:%d" % g)


func sim_leader() -> WildSim.Beast: return sim.leader if sim else null


## [title, line with keys, line with a pad, the keys, the pictures]
func _words(key: String) -> Array:
	match key:
		"hungry": return ["Eat something", "Walk to the bush with the arrow.\nThen press [E].", "Walk to the bush with the arrow.\nThen press [B].", _reach(["W", "E"]), ["berries"]]
		"hunter": return ["A hunter is coming", "Walk up to it and press the [left mouse button],\nor run away with [Shift] and [W].", "Walk up to it and press [X],\nor run away.", ["Click", "Shift", "W"], ["hunter"]]
		"home": return ["Get away from here", "This is a hunter's home. Turn around and run.", "This is a hunter's home. Turn around and run.", ["Shift", "W", "Mouse"], ["hunter"]]
		"find": return ["See what is in the way", "Walk to the arrow and try to get past.", "Walk to the arrow and try to get past.", ["W"], []]
		"hearts":
			var n := int(sim.price_brood())
			var hearts: Array = ["berries"]
			for i in n: hearts.append("heart:%d" % (i + 1))
			return ["Collect %s hearts" % WildWords.number(n), "Your pack makes them when it has eaten.\nEat berries with [E].", "Your pack makes them when it has eaten.\nEat berries with [B].", _reach(["W", "E"]), hearts]
		"lay": return ["Go to the nest", "Your young need %s.\nWalk to the arrow and press [E]." % _parts(), "Your young need %s.\nWalk to the arrow and press [B]." % _parts(), _reach(["W", "E"]), ["nest", "eggs"]]
		"grow": return ["Wait for the young ones", "They have to grow up first.\nEat berries while you wait.", "They have to grow up first.\nEat berries while you wait.", _reach(["W", "E"]), ["berries", "young"]]
		"young": return ["Become the young one", "It can get across. Press [Tab],\nat the left edge of the keyboard.", "It can get across. Press [View],\nthe small button left of the middle.", ["Tab"], ["young"]]
		"cross":
			var c: Array = CROSS_OTHER[sim.isl.barrier] if sim.leader and sim.leader.kin.passes(sim.isl.barrier) == 2 else CROSS[sim.isl.barrier]
			return ["Go to the egg", c[0], c[1] if c[1] != "" else c[0], c[2], ["far"]]
		"egg": return ["Go to the egg", "You made it across. Walk to the arrow.\nAt least three of you have to get there.", "You made it across. Walk to the arrow.\nAt least three of you have to get there.", ["W"], ["pack", "far"]]
		"gather": return ["Call the others", "At least three of you have to be at the nest.\nPress [Q] and wait for them.", "At least three of you have to be at the nest.\nPress [LB] and wait for them.", ["Q"], ["pack", "far"]]
		"part": return ["Put on %s" % _parts(), "Hold the left mouse button on a picture with an arrow and pull it onto the body.", "Move to a picture with an arrow and press [A].", [], []]
		"eggs": return ["Now lay the eggs", "Two strong ones or five small ones? Click one at the bottom right.", "Two strong ones or five small ones? Move to one and press [A].", [], []]
	return []
