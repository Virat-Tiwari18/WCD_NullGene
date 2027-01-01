class_name WildHud
extends CanvasLayer
## Everything written or drawn over the island: hearts, the pack, breath, one spoken line, one hint, specials, where danger comes from.
## Every word stands on its own piece of paper (see Ink). setup() once; each frame take() the events of the ticks, then step(). It changes one thing in the rules: the chosen special.

const INK := Ink.INK
const PAPER := Ink.PAPER
const CORAL := Color("#e9756b")
const GREY := Color("#6f6873")
const AIR := Color("#7f95a8")
const DOT := 6.0                              # radius of a grown animal's dot at 1080p
const RING := 9.6                             # the ring round the leader's dot: inside the paper of the next dot, 21 away
const RING_WIDE := 2.8
const RING_STAYS := 2.0
const LINE_SIZE := 24
const HINT_SIZE := 23
const NAME_SIZE := 22
const COUNT_SIZE := 28
const TEACH := ["walk", "eat", "call", "nest", "breed", "cross"]
const UNTIL := {"walk": 120.0, "eat": 120.0, "call": 120.0, "nest": 260.0, "breed": 320.0, "cross": 600.0}   # island seconds; after that it is not said
const BIG := 3                                # priorities of a spoken line
const IMPORTANT := 2
const NORMAL := 1
const IDLE := 0

## What the world shows by itself, or a picture says: no sentence for it.
const SILENT := ["at_nest"]
## The key that takes you across once you have the part, [by barrier] for the part of that name and for the other one. "" is just walking.
const ACROSS := {"keys": [["", "[Click]", "", "[E]", "", "", "", "[Space]", "", ""], ["[Q]", "", "", "[Click]", "", "[F]", "", "[Space]", "[C]", ""]],
	"pad": [["", "[X]", "", "[B]", "", "", "", "[A]", "", ""], ["[LB]", "", "", "[X]", "", "[Y]", "", "[A]", "[RB]", ""]]}

var less_motion := false
var flash := true                             # the red at the edges when bitten
var skip_hint := false                        # over a new island: any key hurries the flight
var icons := ShaperIcons.new()                # the little pictures of the parts, for thoughts
var heir: WildSim.Beast                       # a grown young one that you could become
var sim: WildSim
var camera: Camera3D
var view: WildView
var input: WildInput
var words := WildWords.new()

var _page := Control.new()
var _font_name: Font = load("res://assets/fonts/BagelFatOne-Regular.ttf")
var _font_line: Font = load("res://assets/fonts/DMMono-Medium.ttf")
var _heart := PackedVector2Array()            # a heart 2 wide round the origin
var _clock := 0.0

var _now := {}                                # {text, t, len, pri} of the line being said, empty when quiet
var _waiting: Array[Dictionary] = []          # at most two, the important first
var _forced := ""                             # a hint set from outside
var _hint := ""
var _meal := false                            # food in reach to say something about
var _eaten := 0                               # mouthfuls so far
var _fed := 0.0                               # 1 just after a mouthful: the food ring swells
var _red := 0.0                               # 1 just after a blow: the edges go red
var _red_from := Vector2.ZERO                 # the side it came from, on the screen (x right, y down)
var _hp_was := 1.0                            # the leader's health as a share
var _ring_a := 0.0                            # the ring of health round the leader's dot: there while it is hurt
var _ring_full := 0.0                         # seconds since it was full again
var _struck := 0                              # which one that was
var _hint_shown := ""
var _hint_a := 0.0
var _hint_dim := false
var quiet := false                           # no hints: a glimpse, a win
var _lesson_t := {}                          # lesson -> seconds it has been up: eight, then a minute of peace, eight more, then never again
var _lesson_back := {}                       # lesson -> when it may come back
var _taught := {}
var _walked := 0.0
var _arrived := Vector2.INF                   # where the island was begun
var _set_out := false                         # the leader has gone more than two metres from there
var _was_at := Vector2.INF
var _once := {}                               # first times already said
var _last_said := {}                          # key -> clock, so some things are not repeated at once

var _hearts_was := 0
var _bump := 0.0
var _rising: Array[Dictionary] = []           # {at: Vector3, t}
var _dangers: Array[Dictionary] = []          # {kind, id, a}
var _breath_a := 0.0
var _specials: Array[String] = []
var _egg_a := 0.0                            # the dashed egg that says where the far nest is
var lesson := false                          # the practice island speaks for itself: only deaths and prices are said here
var guided := false                          # a card at the top says what to do: no lessons and no small talk from here
var _corner_plate := Rect2()                   # the hearts and the pack, top left: no mark of the world is drawn over it
var roof := 40.0                             # marks stay below this line, at 1080 lines
var allows := Callable()                     # func(offer) -> bool: what the hand may do now, for the prompts
var target := Vector3.INF                    # a place to go to: a mark over it, or at the edge of the screen
var show_egg := true
var _target_a := 0.0
var _target_at := Vector3.INF
var _seasoned := false                       # the time of the year has been mentioned


func _init() -> void:
	layer = 10
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.draw.connect(_paint)
	add_child(_page)
	for i in 40:
		var t := TAU * i / 40.0
		_heart.append(Vector2(16.0 * pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)) - 2.5) / 16.0)


func setup(p_sim: WildSim, p_camera: Camera3D, p_view: WildView, p_input: WildInput) -> void:
	sim = p_sim
	camera = p_camera
	view = p_view
	input = p_input
	if input and not input.next_pressed.is_connected(_next_special): input.next_pressed.connect(_next_special)
	_now = {}
	_waiting.clear()
	_rising.clear()
	_dangers.clear()
	_was_at = Vector2.INF
	_arrived = sim.leader.pos if sim.leader else Vector2.INF
	_set_out = false
	_hearts_was = int(sim.hearts)
	if DisplayServer.get_name() != "headless" and icons.pictures.is_empty():
		var looks := sim.kins[sim.kins.size() - 1].looks
		icons.render(self, FleshBody.vivid(looks.base), FleshBody.vivid(looks.second))


# ---- what somebody has in mind: a bubble with pictures

var _mind: Array[int] = []                    # families of parts
var _mind_t := 0.0
var _mind_a := 0.0
var _stuck := {}                              # lesson -> seconds it has been the trouble
var _had_isl: Island
var _had := false                             # the part that gets you over has been shown on this island
var _had_t := 0.0
var _had_family := 0
var _at_bar := false
var _fails := 0
var _me_t := 0.0                              # seconds the mark over your own animal is still there
var _refused := 0.0                           # the hearts under the prompt shake: not enough of them
var _pic := ""                                # the prompt that is a picture: "nest", "breed"
var _pic_a := 0.0
var _pic_was := ""


## A thought over your animal: these parts would help.
func think(families: Array[int], seconds := 5.0) -> void:
	if families.is_empty(): return
	_mind = families
	_mind_t = maxf(_mind_t, seconds)


## This one is you.
func me(seconds: float) -> void: _me_t = seconds


func _lacks() -> Array[int]:
	var k := sim.kins[sim.kins.size() - 1]
	if sim.isl.barrier < 0 or k.passes(sim.isl.barrier) > 0: return []
	return k.answers(sim.isl.barrier)


# --------------------------------------------------------------------- saying things

## Say a line at the bottom. One at a time; two may wait, the important ones first.
func say(line: String, seconds := 3.5, priority := NORMAL) -> void:
	if line == "" or (not _now.is_empty() and _now.text == line): return
	for q in _waiting:
		if q.text == line: return
	var entry := {"text": line, "t": 0.0, "len": seconds, "pri": priority, "asked": _clock}
	if _now.is_empty():
		_now = entry
		return
	var k := 0
	while k < _waiting.size() and int(_waiting[k].pri) >= priority: k += 1
	_waiting.insert(k, entry)
	if _waiting.size() > 2: _waiting.pop_back()
	# something that matters more does not wait for small talk to finish
	if priority > int(_now.pri): _now.len = minf(float(_now.len), maxf(float(_now.t), 1.0) + 0.4)


## Says it now, over whatever is being said, a size larger: for the flight over a new island.
func tell(line: String, seconds: float) -> void:
	_waiting.clear()
	_now = {"text": line, "t": 0.0, "len": seconds, "pri": BIG, "asked": _clock, "big": true}


## What the player has learnt on the islands before. The dictionary is kept by the owner and filled here.
func remember(knows: Dictionary) -> void:
	if not knows.has("taught"): knows.merge({"taught": {}, "once": {}})
	_taught = knows.taught
	_once = knows.once


## Hold a hint of your own at the bottom; "" gives the place back.
func hint(line: String) -> void:
	_forced = line


func hide_all(on: bool) -> void:
	_page.visible = not on


## E at the nest without the hearts for it.
func short_of(price: float) -> void:
	_refused = 0.7
	if _pic_was == "": _say_key("short_hearts", IMPORTANT, {"need": WildWords.number(int(ceilf(price))), "have": WildWords.number(int(sim.hearts))})


## A rival has grown something in answer to you.
func answered(family: int, hunts: bool) -> void:
	say(words.answer(family, hunts), 5.0, IMPORTANT)


## The first time there is a chance to use what two parts do together, one sentence says so.
func _pair_hints() -> void:
	var l := sim.leader
	if l == null or not l.alive() or quiet or guided or lesson: return
	for p in Kin.PAIRS.size():
		if _once.has("pair:%d" % p) or not l.kin.pair(p): continue
		var near := 99.0
		for q in sim.beasts: if q.role == WildSim.Role.HUNTER and q.alive(): near = minf(near, q.pos.distance_to(l.pos))
		var now := false
		match p:
			Kin.Pair.SKIM, Kin.Pair.EEL: now = l.swims
			Kin.Pair.BALL: now = near < 8.0 and not l.swims
			Kin.Pair.DIG: now = sim.larders.any(func(q: Dictionary) -> bool: return not q.used and l.pos.distance_to(q.p) < 5.0)
			Kin.Pair.THORN: now = near > 2.9 and near < 6.0 and l.hold < 0
			Kin.Pair.CALL: now = near < 12.0
		if not now: continue
		_once["pair:%d" % p] = true
		say(str(WildWords.PAIR_HINTS[p][input.device if input else "keys"]), 6.0, IMPORTANT)
		return


func _say_key(key: String, priority := NORMAL, vars := {}, gap := 0.0) -> void:
	if gap > 0.0 and _clock - float(_last_said.get(key, -1e9)) < gap: return
	if lesson and not (key.begins_with("died:") or key.begins_with("leader:") or key.begins_with("blocked:") or key in ["short_hearts", "at_nest"]): return
	if guided and priority == IDLE or key in SILENT: return
	_last_said[key] = _clock
	say(words.line(key, vars), (3.5 if priority < BIG else 4.5) * (1.4 if guided else 1.0), priority)


func _first(key: String, priority := IDLE) -> bool:
	if _once.has(key): return false
	_once[key] = true
	_say_key(key, priority)
	return true


func _next_special() -> void:
	if sim: sim.next_power()


# --------------------------------------------------------------------- what happened

func take(events: Array) -> void:
	if sim == null: return
	for e in events:
		match int(e[0]):
			WildSim.Ev.DIED:
				var b := sim.get_beast(e[1])
				if b and b.role == WildSim.Role.PACK:
					var how: String = e[2]
					var key := "died:" + ("spikes" if how == "burrs" else how)
					_say_key(key if WildWords.LINES.has(key) else "died:other", IMPORTANT)
			WildSim.Ev.LEADER:
				# everybody started again: that is the one thing to say, and whatever was waiting is old news
				if str(e[2]) == "again": tell(words.line("leader:paid" if sim.paid > 0.0 else "leader:again", {"n": WildWords.number(int(sim.paid))}), 4.5)
				elif str(e[2]) != "died" or not sim.pack().is_empty(): _say_key("leader:" + str(e[2]), IMPORTANT)
			WildSim.Ev.MISSING:
				think(_lacks(), 7.0)
			WildSim.Ev.FAILED:
				think(_lacks())
				if _clock - float(_last_said.get("fail", -9.0)) > 4.0 and not _lacks().is_empty():
					_last_said["fail"] = _clock
					_fails += 1
					if _fails % 4 == 0: say(words.line("stuck", {"x": WildWords.either(sim.kins[sim.kins.size() - 1], sim.isl.barrier)}), 6.0, BIG)      # pictures did not do it
			WildSim.Ev.ATE:
				if sim.leader and int(e[1]) == sim.leader.id:
					_taught["eat"] = true
					_eaten += 1
					_fed = 1.0
			WildSim.Ev.HEART:
				var b := sim.get_beast(e[1])
				if b: _rising.append({"at": _place(b) + Vector3.UP * 0.35, "t": 0.0})
			WildSim.Ev.CALL:
				if sim.leader and int(e[1]) == sim.leader.id: _taught["call"] = true
			WildSim.Ev.GASP:
				_say_key("gasp", NORMAL, {}, 40.0)
			WildSim.Ev.TIRED:
				_say_key("tired", NORMAL, {}, 12.0)
			WildSim.Ev.NEST:
				_taught["nest"] = true
			WildSim.Ev.EGGS:
				_taught["breed"] = true
			WildSim.Ev.BLOCKED:
				var why: String = e[1]
				if why == "hearts": short_of(sim.price_brood() if sim.near_nest() >= 0 else sim.price_nest())
				elif why in ["high", "nut", "shell"]:
					var part: Array[int] = [Kin.ARMS if why == "high" else Kin.MOUTH]
					if part[0] != sim.kins[sim.kins.size() - 1].null_gene: think(part, 3.0)
				elif why == "tool" and sim.leader and sim.leader.kin.step(Kin.ARMS) >= 1: _say_key("blocked:tool_later", IMPORTANT, {}, 4.0)     # it has arms: its young will know
				else: _say_key("blocked:" + why, IMPORTANT, {}, 4.0)
			WildSim.Ev.NIGHT:
				if sim.time > 2.0 and e[1]: _say_key("night")
			WildSim.Ev.WARN:
				_warned(e)
			WildSim.Ev.BIRD:
				_say_key("bird_dive", NORMAL, {}, 30.0)
			WildSim.Ev.TOOK:
				if not e[2]: _say_key("bird_kept")
			WildSim.Ev.DEEP:
				_say_key("deep", NORMAL, {}, 25.0)
			WildSim.Ev.ASHORE:
				if sim.leader and int(e[1]) == sim.leader.id: _say_key("ashore", IMPORTANT, {}, 8.0)
			WildSim.Ev.FISH:
				if int(e[1]) == 1: _say_key("fish", IMPORTANT, {}, 20.0)
				elif int(e[1]) == 2:
					_say_key("fish_fin", BIG, {}, 12.0)
					_danger("fish", -1)
			WildSim.Ev.GROWL:
				_say_key("growl", IMPORTANT, {}, 14.0)
				_danger("guard", int(e[1]))
			WildSim.Ev.GONE:
				_say_key("gone:hunter" if int(e[1]) == WildSim.Role.HUNTER else "gone:grazer", BIG)
			WildSim.Ev.WIN:
				if bool(sim.plan.get("last", false)): _say_key("win_last", BIG)
				else:
					var x: String = WildWords.PART[sim.isl.barrier]
					_say_key("win", BIG, {"x": x, "X": x.capitalize()})


func _warned(e: Array) -> void:
	var kind: String = e[1]
	var id: int = e[3]
	if kind == "hunter":
		var h := sim.get_beast(id)
		var prey := sim.get_beast(h.prey) if h else null
		if prey == null or prey.role != WildSim.Role.PACK: return
	elif kind == "bird":
		_say_key("bird", NORMAL, {}, 40.0)
	elif kind == "gust":
		_first("gust")
	_danger(kind, id)


func _danger(kind: String, id: int) -> void:
	for d in _dangers:
		if d.kind == kind and d.id == id: return
	_dangers.append({"kind": kind, "id": id, "a": 0.0})


func _place(b: WildSim.Beast) -> Vector3:
	var body: FleshBody = view.body_of(b.id)
	if body: return body.at + Vector3(0, body.air, 0)
	var h: float = view.ground_at(b.pos)
	return Vector3(b.pos.x, h, b.pos.y)


# --------------------------------------------------------------------- the frame

func step(dt: float) -> void:
	if sim == null: return
	_clock += dt
	if not _now.is_empty():
		_now.t = float(_now.t) + dt
		if _now.t >= _now.len:
			_now = {}
			while _now.is_empty() and not _waiting.is_empty():
				var q: Dictionary = _waiting.pop_front()
				if _clock - float(q.asked) < 9.0 or int(q.pri) >= IMPORTANT: _now = q      # old small talk is dropped
	_step_hint(dt)
	_hurt_step(dt)
	_ring_step(dt)
	_mind_t = maxf(_mind_t - dt, 0.0)
	_mind_a = move_toward(_mind_a, 1.0 if _mind_t > 0.0 and not quiet else 0.0, dt * 5.0)
	_me_t = maxf(_me_t - dt, 0.0)
	_refused = maxf(_refused - dt, 0.0)

	var l := sim.leader
	var alive := l != null and l.alive()
	_breath_a = move_toward(_breath_a, 1.0 if alive and (l.breath < 0.98 or l.winded) else 0.0, dt * (5.0 if alive and l.breath < 0.98 else 1.6))
	if alive: _specials = sim.powers(l.kin)
	else: _specials.clear()

	if not _seasoned and sim.time > 6.0:
		_seasoned = true
		_say_key("season:%d" % sim.season(), IDLE)

	var whole := int(sim.hearts)
	if whole > _hearts_was and not less_motion: _bump = 1.0
	_hearts_was = whole
	_bump = maxf(_bump - dt * 3.0, 0.0)
	for i in range(_rising.size() - 1, -1, -1):
		_rising[i].t = float(_rising[i].t) + dt
		if _rising[i].t > 1.0: _rising.remove_at(i)
	for i in range(_dangers.size() - 1, -1, -1):
		var d := _dangers[i]
		var on := _danger_on(d)
		d.a = move_toward(float(d.a), 1.0 if on else 0.0, dt * (5.0 if on else 2.0))
		if d.a <= 0.0 and not _danger_lives(d): _dangers.remove_at(i)
	_page.queue_redraw()


func _danger_lives(d: Dictionary) -> bool:
	match str(d.kind):
		"hunter":
			var h := sim.get_beast(d.id)
			if h == null or not h.alive() or h.mind not in [WildSim.Mind.STALK, WildSim.Mind.RUSH]: return false
			var prey := sim.get_beast(h.prey)
			return prey != null and prey.role == WildSim.Role.PACK
		"guard":
			var h := sim.get_beast(d.id)
			return h != null and h.alive() and (h.mind == WildSim.Mind.GUARD or (h.mind == WildSim.Mind.RUSH and h.leash))
		"fish": return int(sim.fish.state) in [2, 3]
		"bird": return int(sim.bird.state) in [1, 2]
	return sim.beat.kind == d.kind


## It is still coming, and this body can know it: by ear or feeler, or by eye. Wind everybody sees in the grass.
func _danger_on(d: Dictionary) -> bool:
	var l := sim.leader
	if l == null or not l.alive() or not _danger_lives(d): return false
	if d.kind in ["gust", "fish", "guard"] or l.kin.step(Kin.EARS) >= 1 or l.kin.step(Kin.FEELERS) >= 1: return true
	return _danger_from(d).distance_to(l.pos) <= l.kin.sight


## The place it comes from, on the ground.
func _danger_from(d: Dictionary) -> Vector2:
	match str(d.kind):
		"hunter", "guard":
			var h := sim.get_beast(d.id)
			return h.pos if h else sim.leader.pos
		"fish": return sim.fish.p
		"bird": return sim.bird.p
	return sim.leader.pos - sim.isl.wind_dir * 6.0


## Lost health reddens the edges, more for a harder blow.
func _hurt_step(dt: float) -> void:
	_red = maxf(_red - dt * 2.0, 0.0)
	_fed = maxf(_fed - dt * 3.0, 0.0)
	var l := sim.leader
	if l == null or not l.alive(): return
	var hp := l.hp / maxf(l.full, 0.01)
	if l.id == _struck and hp < _hp_was - 0.02:
		_red = maxf(_red, clampf(0.55 + (_hp_was - hp) * 2.5, 0.0, 1.0))
		_red_from = Vector2.ZERO
		var near := 3.0
		for q in sim.beasts:
			if q.role == WildSim.Role.PACK or not q.alive() or q.pos.distance_to(l.pos) > near or camera == null: continue
			near = q.pos.distance_to(l.pos)
			var to := (q.pos - l.pos).normalized()
			var b := camera.global_transform.basis
			_red_from = Vector2(to.dot(Vector2(b.x.x, b.x.z).normalized()), to.dot(Vector2(b.z.x, b.z.z).normalized()))
	_struck = l.id
	_hp_was = hp


## The ring is hidden at full health, so the corner stays quiet. It comes with the first bite, stays while the leader is hurt and
## goes two seconds after it is whole again.
func _ring_step(dt: float) -> void:
	var l := sim.leader
	if l == null or not l.alive():
		_ring_a = 0.0
		_ring_full = RING_STAYS
		return
	if health_of(l) < 0.999: _ring_full = 0.0
	else: _ring_full = minf(_ring_full + dt, RING_STAYS)
	_ring_a = move_toward(_ring_a, 1.0 if _ring_full < RING_STAYS else 0.0, dt * 4.0)


static func health_of(b: WildSim.Beast) -> float: return clampf(b.hp / maxf(b.full, 0.01), 0.0, 1.0)


## Dark under it, and in coral what is left, from the top clockwise.
func _paint_health(at: Vector2, k: float) -> void:
	if _ring_a <= 0.01: return
	var hp := health_of(sim.leader)
	_page.draw_arc(at, RING * k, 0.0, TAU, 40, Color(INK, _ring_a), RING_WIDE * k, true)
	if hp > 0.0: _page.draw_arc(at, RING * k, -PI * 0.5, -PI * 0.5 + TAU * hp, 40, Color(CORAL, _ring_a), RING_WIDE * k, true)


## A soft warm red coming in from the edges. A slow faint breath of it while health is low.
func _paint_hurt(size: Vector2) -> void:
	var l := sim.leader
	var low := 0.0
	if l and l.alive() and sim.over == "" and l.hp < 0.35 * l.full:
		low = 0.22 if less_motion else 0.22 + 0.10 * sin(_clock * 2.6)
	var red_now := _red * (0.45 if less_motion else 0.78)
	if not flash:                        # switched off: only the low health edge, and it stands still
		red_now = 0.0
		if low > 0.0: low = 0.22
	if red_now <= 0.01 and low <= 0.0: return
	var deep := minf(size.x, size.y) * 0.24
	var outer: Array[Vector2] = []
	var inner: Array[Vector2] = []
	var strong: Array[float] = []
	var corner := [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]
	var in_corner := [Vector2(deep, deep), Vector2(size.x - deep, deep), size - Vector2(deep, deep), Vector2(deep, size.y - deep)]
	for side in 4:
		for i in 6:
			var p: Vector2 = (corner[side] as Vector2).lerp(corner[(side + 1) % 4], i / 6.0)
			outer.append(p)
			inner.append((in_corner[side] as Vector2).lerp(in_corner[(side + 1) % 4], i / 6.0))
			var way := ((p - size * 0.5) / (size * 0.5)).normalized()
			var towards := 0.6 if _red_from == Vector2.ZERO else 0.3 + 0.7 * smoothstep(-0.2, 0.9, way.dot(_red_from.normalized()))
			strong.append(minf(maxf(red_now * towards, low), 0.85))
	var red := Color(0.86, 0.16, 0.10)
	for i in outer.size():
		var j := (i + 1) % outer.size()
		_page.draw_polygon(PackedVector2Array([outer[i], outer[j], inner[j], inner[i]]), PackedColorArray([Color(red, strong[i]), Color(red, strong[j]), Color(red, 0.0), Color(red, 0.0)]))


func _step_hint(dt: float) -> void:
	var l := sim.leader
	if l and l.alive():
		if _was_at.is_finite() and l.pos.distance_to(_was_at) < 1.0: _walked += l.pos.distance_to(_was_at)
		_was_at = l.pos
		if _walked > 2.0: _taught["walk"] = true
		if sim.crossed: _taught["cross"] = true
	_hint = ""
	_hint_dim = false
	_pair_hints()
	var device := input.device if input else "keys"
	if l:
		var offer := sim.offers()
		if offer == "grab" and not l.kin.can_tool(): offer = ""
		# eggs are not the first thing to be offered on an island, unless they can be paid for
		_set_out = _set_out or (_arrived.is_finite() and l.pos.distance_to(_arrived) > 2.0)
		if offer == "breed" and sim.hearts < sim.price_brood() and not _set_out: offer = ""
		if allows.is_valid() and not allows.call(offer): offer = ""
		# food in reach: the key and a berry, until that is known, and again when it runs low
		_meal = offer == "eat" and l.do != WildSim.Do.EAT and (_eaten < 3 or l.food < 0.35)
		if offer != "":
			var price := 0.0
			if offer == "nest": price = sim.price_nest()
			elif offer == "breed": price = sim.price_brood()
			_hint = WildWords.prompt(offer, device, int(price))
			_hint_dim = sim.hearts < price
	# at the far nest, and not enough of them
	if l and l.alive() and not guided and sim.over == "" and l.pos.distance_to(sim.isl.goal) < 2.4:
		var all := sim.pack()
		var here := 0
		for b in all: if b.pos.distance_to(sim.isl.goal) < 1.9: here += 1
		if here < mini(3, all.size()):
			_hint = ""                                 # the bubble over you says so, see _paint_bubbles
			_hint_dim = false
	# what the hand can do here comes first. The young one that waits, then a lesson, go where nothing is offered or the offer cannot be paid for
	if _forced != "" and (_hint == "" or _hint_dim):
		_hint = _forced
		_hint_dim = false
	elif not quiet and not lesson and not guided and (_hint == "" or _hint_dim):
		var what := _lesson(dt)
		if what != "":
			_lesson_t[what] = float(_lesson_t.get(what, 0.0)) + dt
			if float(_lesson_t[what]) >= 8.0:                   # eight seconds, then a minute of peace
				_lesson_back[what] = sim.time + 60.0
				_lesson_t[what] = 0.0
			_hint = WildWords.HINTS[what][device]
			_hint_dim = false
	if quiet: _hint = ""
	_step_barrier(dt)
	_pic = "eat" if _meal and not quiet and l != null else ""
	for what: String in ["nest", "breed"]:
		if _hint != "" and _hint == WildWords.prompt(what, device, int(sim.price_nest() if what == "nest" else sim.price_brood())): _pic = what
	if _pic != "":
		_pic_was = _pic
		_hint = ""
	_pic_a = move_toward(_pic_a, 1.0 if _pic != "" else 0.0, dt * 5.0)
	if _pic_a <= 0.0: _pic_was = ""
	if _hint != "": _hint_shown = _hint
	_hint_a = move_toward(_hint_a, 1.0 if _hint != "" else 0.0, dt * 4.0)


## The first thing not yet learnt that somebody is stuck at, or "".
func _lesson(dt: float) -> String:
	var l := sim.leader
	if l == null or not l.alive(): return ""
	var spread := 0.0
	var others := 0
	for b in sim.pack():
		if b == l: continue
		spread += b.pos.distance_to(l.pos)
		others += 1
	var bar := sim.isl.barrier
	var at_it := bar >= 0 and not sim.crossed and l.kin.passes(bar) > 0 and absf(l.pos.x - sim.isl.band_x(l.pos.y)) < Island.BAND_HALF[bar] + 3.0
	# beyond the barrier nobody needs a nest any more: the egg is there
	var before := bar < 0 or sim.isl.side_of(l.pos) < 1
	# how long each has been the trouble
	_stuck["walk"] = 0.0 if l.vel.length() > 0.3 else float(_stuck.get("walk", 0.0)) + dt
	_stuck["nest"] = float(_stuck.get("nest", 0.0)) + dt if sim.hearts >= sim.price_nest() and before else 0.0
	_stuck["breed"] = float(_stuck.get("breed", 0.0)) + dt if sim.hearts >= sim.price_brood() and before else 0.0
	_stuck["cross"] = float(_stuck.get("cross", 0.0)) + dt if at_it else 0.0
	var now := {"walk": float(_stuck.walk) >= 6.0, "eat": l.food < 0.35, "call": others > 0 and spread / maxi(others, 1) > 8.0,
		"nest": float(_stuck.nest) >= 20.0, "breed": float(_stuck.breed) >= 20.0, "cross": float(_stuck.cross) >= 10.0}
	for what: String in TEACH:
		if _taught.has(what) or sim.time > float(UNTIL[what]) or not now[what]: continue
		if _lesson_back.has(what) and sim.time < float(_lesson_back[what]): continue
		return what
	return ""


## At what lies across the island: without the part, the parts that would do hang over you as long as you stand there; with it, the first
## time, the part of yours that does it, ticked.
func _step_barrier(dt: float) -> void:
	var l := sim.leader
	var bar := sim.isl.barrier
	if _had_isl != sim.isl:
		_had_isl = sim.isl
		_had = false
		_had_t = 0.0
		_at_bar = false
	var near := false
	if l and l.alive() and bar >= 0 and not quiet and sim.over == "" and not sim.crossed and not sim.at_sea(l.pos):
		var u := l.pos.x - sim.isl.band_x(l.pos.y)
		near = u < Island.BAND_HALF[bar] and u > -Island.BAND_HALF[bar] - 2.5
	var how := l.kin.passes(bar) if near else 0
	if near and how == 0:
		think(_lacks(), 0.2)
		_at_bar = true
	elif _at_bar:
		_at_bar = false
		_mind_t = 0.0                                          # walked off
	if near and how > 0 and not _had:
		_had = true
		_had_t = 3.0
		_had_family = bar if how == 1 else int(Kin.OTHER[bar][0])
		_mind_t = 0.0
	if not quiet: _had_t = maxf(_had_t - dt, 0.0)


# --------------------------------------------------------------------- drawing

func _paint() -> void:
	if sim == null: return
	var size := _page.size
	var k := minf(size.x / 1920.0, size.y / 1080.0)
	_paint_hurt(size)
	_paint_egg(size, k)
	_paint_target(size, k)
	_paint_dangers(size, k)
	_paint_rising(k)
	_paint_heard(k)
	_paint_breath(k)
	_paint_heart(k)
	_paint_pack(k)
	_paint_specials(size, k)
	_paint_sites(k)
	_paint_bubbles(k)
	_paint_offer(size, k)
	if skip_hint: Ink.keyed(_page, _font_line, "[any key] to skip", Vector2(40.0 * k, size.y - 40.0 * k), roundi(20 * k), Ink.SOFT, 1.0, 0.0)
	if _hint_a > 0.01:
		Ink.keyed(_page, _font_line, Ink.caps(_hint_shown), Vector2(size.x * 0.5, size.y - 40.0 * k), roundi(HINT_SIZE * k), Ink.SOFT if _hint_dim else INK, _hint_a)
	if not _now.is_empty():
		var a := clampf(minf(float(_now.t) / 0.25, (float(_now.len) - float(_now.t)) / 0.4), 0.0, 1.0)
		var lift := 0.0 if less_motion else (1.0 - minf(float(_now.t) / 0.25, 1.0)) * 5.0 * k
		var big: bool = _now.has("big")
		Ink.write(_page, _font_line, str(_now.text), Vector2(size.x * 0.5, size.y - ((118.0 if big else 94.0) + 42.0 * _pic_a) * k + lift), roundi((32 if big else LINE_SIZE) * k), INK, a, 0.5)


# where a thing of the world is on the screen, or INF when it cannot be seen
func _on_screen(at: Vector3) -> Vector2:
	if camera == null or camera.is_position_behind(at): return Vector2.INF
	var p := camera.unproject_position(at)
	return p if p.is_finite() and Rect2(Vector2.ZERO, _page.size).has_point(p) else Vector2.INF


func _clay() -> Color: return FleshBody.vivid(sim.kins[sim.kins.size() - 1].looks.base)


## Over every place for a nest that is not far: what it is good for.
func _paint_sites(k: float) -> void:
	if sim.leader == null or quiet: return
	for i in sim.isl.sites.size():
		var p := sim.isl.sites[i]
		var built := false
		for n in sim.nests: built = built or int(n.site) == i
		var far := sim.leader.pos.distance_to(p)
		var a := 1.0 - smoothstep(4.0, 5.5, far) if built else 1.0 - smoothstep(9.0, 11.0, far)
		if a <= 0.01: continue
		var foot := _on_screen(Vector3(p.x, view.ground_at(p) + 0.75, p.y))
		if not foot.is_finite() or foot.y - 100.0 * k < roof * k: continue
		var grown := lerpf(0.78, 1.0, 1.0 - smoothstep(2.0, 9.0, far))
		if _corner_plate.grow(8.0 * k).intersects(Rect2(foot - Vector2(39.0, 98.0) * k * grown, Vector2(78.0, 98.0) * k * grown)): continue
		var mid := Signs.bubble(_page, foot, 78.0 * k * grown, 78.0 * k * grown, k * grown, a, false)
		Signs.site(_page, mid, 27.0 * k * grown, sim.site_kind[i], _clay(), 0.0 if less_motion else _clock, a)


## Over your animal: the part it misses, or the key that takes it across. Over a grown young one: the key to become it.
func _paint_bubbles(k: float) -> void:
	var l := sim.leader
	if l == null or not l.alive() or quiet: return
	var body: FleshBody = view.leader_body()
	var top := _place(l) + Vector3.UP * ((body.flesh.box.end.y * body.size if body and body.flesh else l.kin.tall) + 0.12)
	var foot := _on_screen(top)
	if foot.is_finite():
		foot.y = maxf(foot.y, (roof + 170.0) * k)
		var device := input.device if input else "keys"
		var key := _key_across(device)
		if _had_t > 0.0 and icons.pictures.size() == Kin.COUNT:
			var a := minf(minf(_had_t * 3.0, (3.0 - _had_t) * 5.0), 1.0)
			var mid := Signs.bubble(_page, foot, 132.0 * k, 104.0 * k, k, a, true)
			_page.draw_texture_rect(icons.pictures[_had_family], Rect2(mid - Vector2(58.0, 44.0) * k, Vector2(88.0, 88.0) * k), false, Color(1, 1, 1, a))
			Signs.tick(_page, mid + Vector2(40.0, 18.0) * k, 19.0 * k, a)
		elif _mind_a > 0.01 and icons.pictures.size() == Kin.COUNT:
			var n := _mind.size()
			var mid := Signs.bubble(_page, foot, (30.0 + 92.0 * n) * k, 104.0 * k, k, _mind_a, true)
			for i in n:
				var at := mid + Vector2((i - (n - 1) * 0.5) * 92.0 * k, 0.0)
				_page.draw_texture_rect(icons.pictures[_mind[i]], Rect2(at - Vector2(44.0, 44.0) * k, Vector2(88.0, 88.0) * k), false, Color(1, 1, 1, _mind_a))
				if i > 0: _page.draw_line(at + Vector2(-52.0, 26.0) * k, at + Vector2(-40.0, -26.0) * k, Color(Ink.SOFT, _mind_a), 3.0 * k, true)       # this one or that one
		elif key != "":
			var px := roundi(30 * k)
			var wide: float = 0.0
			for b: Array in Ink._bits(key): wide += _font_line.get_string_size(b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + px * 0.72
			var pack := _short_at_goal()
			var mid := Signs.bubble(_page, foot, wide + (34.0 + (84.0 if pack else 0.0)) * k, 66.0 * k, k, 1.0, false)
			Ink.keyed(_page, _font_line, key, mid + Vector2(-42.0 * k if pack else 0.0, 11.0 * k), px, INK, 1.0, 0.5, false)
			if pack:
				for q: Vector2 in [Vector2(-0.68, 0.25), Vector2(0.68, 0.25), Vector2(0.0, -0.15)]: Signs.face(_page, mid + (Vector2(wide * 0.5 / k + 2.0, 0.0) + q * 27.0) * k, 14.0 * k, _clay())
		elif _me_t > 0.0:
			var at := foot - Vector2(0.0, (24.0 + (0.0 if less_motion else absf(sin(_clock * 4.5)) * 12.0)) * k)
			var a := minf(_me_t * 2.0, 1.0)
			_page.draw_circle(at, 27.0 * k, Color(PAPER, a), true, -1.0, true)
			_page.draw_circle(at, 23.0 * k, Color(INK, a), true, -1.0, true)
			_page.draw_polyline(PackedVector2Array([at + Vector2(-10.0, -5.0) * k, at + Vector2(0.0, 7.0) * k, at + Vector2(10.0, -5.0) * k]), Color(PAPER, a), 5.0 * k, true)
	if heir and heir.alive() and heir != l:
		var young: FleshBody = view.body_of(heir.id)
		var p := _on_screen(_place(heir) + Vector3.UP * ((young.flesh.box.end.y * young.size if young and young.flesh else heir.kin.tall) + 0.10))
		if p.is_finite():
			p.y = maxf(p.y, (roof + 80.0) * k)
			var hop := 0.0 if less_motion else absf(sin(_clock * 4.5)) * 8.0 * k
			var mid := Signs.bubble(_page, p - Vector2(0.0, hop), 92.0 * k, 60.0 * k, k, 1.0, false)
			Ink.keyed(_page, _font_line, "[Tab]" if input == null or input.device == "keys" else "[View]", mid + Vector2(0.0, 9.0 * k), roundi(26 * k), INK, 1.0, 0.5, false)


## At the far nest, and not enough of them there.
func _short_at_goal() -> bool:
	if sim.over != "" or sim.leader.pos.distance_to(sim.isl.goal) >= 2.4: return false
	var all := sim.pack()
	var here := 0
	for b in all: if b.pos.distance_to(sim.isl.goal) < 1.9: here += 1
	return here < mini(3, all.size())


## The key that is needed right here to get across, once you have the part. "" when walking does it.
func _key_across(device: String) -> String:
	var l := sim.leader
	if _short_at_goal(): return "[Q]" if device == "keys" else "[LB]"
	var bar := sim.isl.barrier
	if bar < 0 or sim.crossed or sim.at_sea(l.pos): return ""
	var how := l.kin.passes(bar)
	var u := l.pos.x - sim.isl.band_x(l.pos.y)
	if how == 0 or u < -Island.BAND_HALF[bar] - 2.6 or u > Island.BAND_HALF[bar]: return ""
	if bar == Kin.EYES and sim.echo > 1.0 or bar == Kin.SHELL and l.hidden > 1.2: return ""
	if bar == Kin.SPIKES and l.crouch > 0.5 or bar == Kin.ARMS and l.stone >= 0: return ""
	if bar in [Kin.MOUTH, Kin.ARMS] and sim._wall_near(1.4) < 0: return ""
	return ACROSS[device][how - 1][bar]


## At a nest, or where one could be: the key, what it makes, and the hearts it takes.
func _paint_offer(size: Vector2, k: float) -> void:
	if _pic_a <= 0.01 or _pic_was == "": return
	var price := int(sim.price_nest() if _pic_was == "nest" else sim.price_brood())
	var key := "[E]" if input == null or input.device == "keys" else "[B]"
	var kind := -1
	if _pic_was == "nest" and sim.near_site() >= 0: kind = sim.site_kind[sim.near_site()]
	var wide := (232.0 + 44.0 * price) * k
	if _pic_was == "eat": wide = 190.0 * k
	var shake := 0.0 if less_motion else sin(_refused * 40.0) * 9.0 * _refused * k
	var r := Rect2(size.x * 0.5 - wide * 0.5, size.y - 116.0 * k, wide, 88.0 * k)
	Ink.plate(_page, r, _pic_a, PAPER, 34.0 * k)
	var y := r.get_center().y
	Ink.keyed(_page, _font_line, key, Vector2(r.position.x + 28.0 * k, y + 12.0 * k), roundi(34 * k), INK if sim.hearts >= price or _pic_was == "eat" else Ink.SOFT, _pic_a, 0.0, false)
	var at := Vector2(r.position.x + 136.0 * k, y)
	if _pic_was == "eat":
		Signs.berries(_page, at, 34.0 * k, _pic_a)
		return
	if _pic_was == "nest":
		Signs.nest(_page, at + Vector2(0.0, 8.0) * k, 34.0 * k, _pic_a)
		if kind >= 0: Signs.site(_page, at + Vector2(0.0, -6.0) * k, 17.0 * k, kind, _clay(), 0.0, _pic_a)
	else:
		for i in 3: Signs.egg(_page, at + Vector2((i - 1) * 25.0, 5.0 if i != 1 else -6.0) * k, 21.0 * k, _clay(), _pic_a)
	for i in price: Signs.heart(_page, Vector2(r.position.x + (216.0 + 44.0 * i) * k + shake, y), 17.0 * k, clampf(sim.hearts - i, 0.0, 1.0), _pic_a)


## Where the far nest is: a small dashed egg over it, or at the edge of the screen when it is out of the picture. The only dashed thing besides the drawing on the egg itself.
func _paint_egg(size: Vector2, k: float) -> void:
	if camera == null or sim.leader == null: return
	var far := sim.leader.pos.distance_to(sim.isl.goal)
	var want := 0.0 if quiet or not show_egg or sim.over != "" or not sim.leader.alive() else smoothstep(5.0, 8.0, far)
	_egg_a = move_toward(_egg_a, want, 0.03)
	if _egg_a <= 0.01: return
	var at: Vector2 = _spot(Vector3(sim.isl.goal.x, view.ground_at(sim.isl.goal) + 2.3, sim.isl.goal.y), size, k)[0]
	var r := 14.0 * k
	_page.draw_circle(at, r + 9.0 * k, Color(PAPER, Ink.PLATE * _egg_a), true, -1.0, true)
	for ring: Array in [[1.2 * k, Color(INK, 0.5 * _egg_a)]]:
		for i in 9:
			var pts := PackedVector2Array()
			for j in 5:
				var t := TAU * (i + j * 0.155) / 9.0
				pts.append(at + Vector2(cos(t) * r * (0.80 + 0.10 * sin(t)), sin(t) * r))
			_page.draw_polyline(pts, ring[1], ring[0], true)


## Where a place in the world is on the screen: [the point, whether it is out of the picture, the way to it (0 is up)]. Out of the picture it is at the edge.
func _spot(top: Vector3, size: Vector2, k: float) -> Array:
	var edge := 46.0 * k
	var top_line := roof * k                                     # under the card
	var room := Rect2(Vector2(edge, top_line), size - Vector2(edge * 2.0, top_line + 170.0 * k))
	var at := camera.unproject_position(top)
	if not camera.is_position_behind(top) and room.has_point(at): return [at, false, PI]
	var basis := camera.global_transform.basis
	var to := Vector2(top.x, top.z) - sim.leader.pos
	var angle := atan2(to.dot(Vector2(basis.x.x, basis.x.z).normalized()), to.dot(Vector2(-basis.z.x, -basis.z.z).normalized()))
	at = room.get_center() + Vector2(sin(angle) * room.size.x, -cos(angle) * room.size.y) * 0.75
	return [at.clamp(room.position, room.end), true, angle]


## The place the practice island sends you to: a dark drop with an arrow, over it or at the edge of the screen on its side.
func _paint_target(size: Vector2, k: float) -> void:
	if camera == null or sim.leader == null: return
	var on := target.is_finite() and not quiet and sim.over == ""
	if on: _target_at = target
	_target_a = move_toward(_target_a, 1.0 if on else 0.0, 0.06)
	if _target_a <= 0.01 or not _target_at.is_finite(): return
	var s := _spot(_target_at, size, k)
	var way := Vector2(sin(s[2]), -cos(s[2]))
	var at: Vector2 = s[0]
	if not less_motion: at += way * (5.0 * sin(_clock * 4.5) - 5.0) * k
	var r := 23.0 * k
	_page.draw_circle(at, r + 4.0 * k, Color(PAPER, _target_a), true, -1.0, true)
	_page.draw_circle(at, r, Color(INK, _target_a), true, -1.0, true)
	var side := way.orthogonal()
	_page.draw_polyline(PackedVector2Array([at - way * 5.0 * k + side * 10.0 * k, at + way * 7.0 * k, at - way * 5.0 * k - side * 10.0 * k]), Color(PAPER, _target_a), 5.0 * k, true)


func _shape(at: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for p in _heart: pts.append(at + p * r)
	_page.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	_page.draw_polyline(pts, col, 1.2, true)


## A small clay heart that fills like a cup towards the next one, and how many whole ones there are.
func _paint_heart(k: float) -> void:
	var r := 19.0 * k * (1.0 + 0.18 * sin(_bump * PI))
	var at := Vector2(54.0, 52.0) * k
	# one piece of paper for the hearts and the pack
	var many := 0
	for b in sim.beasts: if b.role == WildSim.Role.PACK and b.alive() and b.do != WildSim.Do.OLD: many += 1
	var count := _font_name.get_string_size(str(int(sim.hearts)), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(COUNT_SIZE * k)).x
	_corner_plate = Rect2(Vector2(20.0, 20.0) * k, Vector2(maxf(66.0 * k + count + 16.0 * k, (30.0 + 21.0 * mini(many, 12)) * k), (90.0 + 21.0 * (maxi(many - 1, 0) / 12)) * k))
	Ink.plate(_page, _corner_plate, 1.0, PAPER, 26.0 * k)
	_shape(at + Vector2(1.5, 2.5) * k, r, Color(INK, 0.16))
	_shape(at, r, CORAL.lerp(PAPER, 0.66))
	var part := fposmod(sim.hearts, 1.0)
	if part > 0.03:
		var pts := PackedVector2Array()
		for p in _heart: pts.append(at + p * r)
		# the heart reaches from -0.91 to 0.91 of r
		var top := at.y + r * (0.92 - 1.84 * part)
		var cup := PackedVector2Array([Vector2(at.x - r * 2.0, top), Vector2(at.x + r * 2.0, top), Vector2(at.x + r * 2.0, at.y + r * 2.0), Vector2(at.x - r * 2.0, at.y + r * 2.0)])
		for piece in Geometry2D.intersect_polygons(pts, cup):
			_page.draw_colored_polygon(piece, CORAL)
	_page.draw_circle(at + Vector2(-0.45, -0.38) * r, r * 0.17, Color(1, 1, 1, 0.45), true, -1.0, true)
	Ink.write(_page, _font_name, str(int(sim.hearts)), at + Vector2(r + 11.0 * k, 10.0 * k), roundi(COUNT_SIZE * k), INK, 1.0, 0.0, false)


## One dot an animal, filled from below by its food. The young are small, with a ring that closes as they grow.
func _paint_pack(k: float) -> void:
	var colour := FleshBody.vivid(sim.kins[sim.kins.size() - 1].looks.base)
	var newest := 1
	for b in sim.beasts:
		if b.role == WildSim.Role.PACK and b.alive(): newest = maxi(newest, b.gen)
	var n := 0
	var lead_at := Vector2.INF
	for b in sim.beasts:
		if b.role != WildSim.Role.PACK or not b.alive() or b.do == WildSim.Do.OLD: continue
		var at := Vector2(45.0 + 21.0 * (n % 12), 91.0 + 21.0 * (n / 12)) * k
		n += 1
		var young := not b.grown
		var r := DOT * k * (0.66 if young else 1.0)
		if b == sim.leader:
			r *= 1.0 + 0.9 * _fed * _fed + 0.6 * _red
			if not less_motion: at.y -= sin(minf(_red, 1.0) * PI) * 9.0 * k
		var own := colour if b.gen >= newest else colour.lerp(PAPER, 0.35)
		own = own.lerp(Color.WHITE, clampf(b.hurt * 1.4, 0.0, 1.0))
		if b == sim.leader: own = own.lerp(Color(0.86, 0.16, 0.10), clampf(_red * 1.5, 0.0, 1.0))
		_page.draw_circle(at, r + 2.2 * k, Color(PAPER, 0.85), true, -1.0, true)
		_page.draw_circle(at, r, PAPER.lerp(INK, 0.10), true, -1.0, true)          # empty is blank clay, whatever the species
		_fill_dot(at, r, clampf(b.food, 0.0, 1.0), own)
		_page.draw_arc(at, r, 0.0, TAU, 20, Color(INK, 0.75 if b.hurt < 0.3 else 0.2), 1.1 * k, true)
		if young:
			_page.draw_arc(at, r + 3.0 * k, -PI * 0.5, -PI * 0.5 + TAU * clampf(b.age, 0.02, 1.0), 20, Color(INK, 0.7), 1.2 * k, true)
		if b == sim.leader: lead_at = at
	if lead_at.is_finite(): _paint_health(lead_at, k)       # last, so that no neighbour lies over it


func _fill_dot(at: Vector2, r: float, part: float, col: Color) -> void:
	if part >= 0.97:
		_page.draw_circle(at, r, col, true, -1.0, true)
	elif part > 0.05:
		var a := asin(clampf(1.0 - 2.0 * part, -1.0, 1.0))        # y grows downwards: the cap below this height
		var pts := PackedVector2Array()
		for i in 13: pts.append(at + Vector2.from_angle(lerpf(a, PI - a, i / 12.0)) * r)
		_page.draw_colored_polygon(pts, col)


## One thin line under the leader. It is only there while breath is missing.
func _paint_breath(k: float) -> void:
	var l := sim.leader
	if _breath_a <= 0.01 or l == null or camera == null: return
	var body: FleshBody = view.leader_body()
	var h: float = view.ground_at(l.pos)
	var foot := body.at if body else Vector3(l.pos.x, h, l.pos.y)
	if camera.is_position_behind(foot): return
	var at := camera.unproject_position(foot) + Vector2(0, 16.0 * k)
	if l.winded and not less_motion: at.x += sin(_clock * 34.0) * 2.0 * k
	var half := 23.0 * k
	_page.draw_line(at + Vector2(-half - 1.0, 0), at + Vector2(half + 1.0, 0), Color(PAPER, 0.75 * _breath_a), 5.0 * k, true)
	_page.draw_line(at + Vector2(-half, 0), at + Vector2(half, 0), Color(INK, 0.16 * _breath_a), 2.0 * k, true)
	if l.breath > 0.01:
		_page.draw_line(at + Vector2(-half, 0), at + Vector2(-half + 2.0 * half * l.breath, 0), Color(INK, 0.7 * _breath_a), 2.0 * k, true)


func _paint_rising(k: float) -> void:
	if camera == null: return
	for h in _rising:
		var at: Vector3 = h.at
		if camera.is_position_behind(at): continue
		var t: float = h.t
		var p := camera.unproject_position(at) + Vector2(0, -34.0 * k * t * (0.5 if less_motion else 1.0))
		if not p.is_finite() or p.length() > 20000.0: continue      # right beside the lens it lands far off the screen, too far to draw
		var a := clampf(minf(t / 0.12, (1.0 - t) / 0.35), 0.0, 1.0)
		_shape(p, 11.5 * k, Color(PAPER, a * 0.8))
		_shape(p, 9.0 * k, Color(CORAL, a))


## Over everybody the ears have picked out: two short rings, fading as the mark does.
func _paint_heard(k: float) -> void:
	for b in sim.beasts:
		if b.tag <= 0.0 or not b.alive(): continue
		var p := _on_screen(Vector3(b.pos.x, view.ground_at(b.pos) + 0.75, b.pos.y))
		if not p.is_finite(): continue
		var a := clampf(b.tag, 0.0, 1.0)
		for r: float in [8.0, 14.0]: _page.draw_arc(p, r * k, -2.4, -0.74, 12, Color(PAPER, 0.9 * a), 3.0 * k, true)


func _paint_specials(size: Vector2, k: float) -> void:
	if _specials.is_empty() or sim.leader == null or quiet or guided: return
	var chosen := _specials.find(sim.current_power(sim.leader))
	var key: String = WildWords.KEYS[input.device if input else "keys"].special
	for i in _specials.size():
		var at := Vector2(size.x - 44.0 * k, size.y - 40.0 * k - 46.0 * k * (_specials.size() - 1 - i))
		var name: String = WildWords.POWERS[_specials[i]]
		if i == chosen: Ink.keyed(_page, _font_line, "[%s] %s" % [key, name], at, roundi(NAME_SIZE * k), INK, 1.0, 1.0)
		else: Ink.write(_page, _font_line, name, at, roundi(NAME_SIZE * k), Ink.SOFT, 1.0, 1.0)


## A soft curved stroke at the edge of the screen, towards where it comes from. Thicker when nearer.
func _paint_dangers(size: Vector2, k: float) -> void:
	if camera == null or sim.leader == null: return
	var basis := camera.global_transform.basis
	var fwd := Vector2(-basis.z.x, -basis.z.z).normalized()
	var right := Vector2(basis.x.x, basis.x.z).normalized()
	var mid := size * 0.5
	for d in _dangers:
		var a: float = d.a
		if a <= 0.01: continue
		var to := _danger_from(d) - sim.leader.pos
		var angle := atan2(to.dot(right), to.dot(fwd))
		var near := clampf(inverse_lerp(10.0, 2.0, to.length()), 0.0, 1.0)
		var col := CORAL
		if d.kind == "bird":
			col = GREY
			angle = sin(angle) * 0.6               # it comes from above: the top edge, leaning its way
		elif d.kind == "gust":
			col = AIR
			near = 0.45
		var wide := lerpf(5.0, 15.0, near) * k
		if not less_motion: wide *= 1.0 + 0.12 * sin(_clock * (5.0 + 5.0 * near))
		_stroke(mid, size, angle, wide * 3.8, 0.23, Color(col, 0.07 * a), k)
		_stroke(mid, size, angle, wide * 2.6, 0.24, Color(col, 0.12 * a), k)
		_stroke(mid, size, angle, wide * 1.6, 0.27, Color(col, 0.20 * a), k)
		_stroke(mid, size, angle, wide, 0.25, Color(col, 0.92 * a), k)


func _stroke(mid: Vector2, size: Vector2, angle: float, wide: float, span: float, col: Color, k: float) -> void:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var rx := size.x * 0.5 - 34.0 * k
	for i in 21:
		var s := i / 10.0 - 1.0
		var b := angle + s * span
		var up := cos(b) > 0.0
		var ry := size.y * 0.5 - (34.0 if up else 122.0) * k     # the bottom of the screen belongs to the words
		var p := mid + Vector2(sin(b) * rx, -cos(b) * ry)
		var n := Vector2(sin(b) / rx, -cos(b) / ry).normalized()
		var w := maxf(wide * (1.0 - s * s), 0.8) * 0.5
		outer.append(p + n * w)
		inner.append(p - n * w)
	inner.reverse()
	outer.append_array(inner)
	_page.draw_colored_polygon(outer, col)
