extends SceneTree
## The practice island, without a window: a player who does what the words say gets through every task, one who does nothing right is not
## stuck, and nothing of it is a trap.   godot --headless --path . --script res://tests/lesson_test.gd

const LIMIT := 600.0
var _bad := 0


func ok(what: bool, name: String) -> void:
	print("PASS  " if what else "FAIL  ", name)
	if not what: _bad += 1


func _init() -> void:
	var p := RunPlan.make(RunPlan.LESSON)
	ok(int(p.islands[0].barrier) == Kin.LEGS and p.you.step(Kin.LEGS) < 2 and p.you.null_gene != Kin.LEGS, "it is the cliff, and the legs are still to be grown")
	ok(int(p.islands[0].hunters) == 0 and not p.islands[0].bird and float(p.islands[0].wind) == 0.0, "a calm island")
	for n in 6: _play(n, false)
	_play(9, true)
	for n in 6: _play(n, false, true)
	_play(9, true, true)
	_lost()
	_quiet_card()
	for key: String in Lesson.STEPS: ok(Lesson.SAYS.has(key), "words for %s" % key)
	for key: String in Lesson.STEPS_FRESH + ["legs", "eggs", "again", "done", "good"]: ok(Lesson.SAYS_FRESH.has(key), "words for somebody new for %s" % key)
	print("%d fails" % _bad)
	quit(_bad)


static func make(fresh := false) -> Array:
	var p := RunPlan.make(RunPlan.LESSON)
	var kins: Array[Kin] = [p.you]
	var s := WildSim.make(p.island(0, Tuning.new()), p.islands[0], kins, p.hunter, p.grazer, 4, 2.0)
	var l := Lesson.new()
	l.fresh = fresh
	l.setup(s, null, null, null, null)
	return [s, l]


## slow: lays eggs without the legs the first time.
func _play(n: int, slow: bool, fresh := false) -> void:
	var a := make(fresh)
	var s: WildSim = a[0]
	var l: Lesson = a[1]
	s._r.seed = n
	var bot: Variant = load("res://tests/lesson_bot.gd").new(s, l)
	bot.wrong_first = slow
	var times := {}
	while s.time < LIMIT and s.over != "won":
		var w: WildSim.Wish = bot.wish()
		if not l.allows(s.offers()): w.grab = false
		if w.grab and s.offers() == "breed":
			w.grab = false
			if s.hearts >= s.price_brood(): bot.breed()
		s.tick(w)
		var was := l.now()
		l.take(s.events)
		s.events.clear()
		l.step(WildSim.DT)
		times[was] = float(times.get(was, 0.0)) + WildSim.DT
		if s.over == "gone": s.again()
	var list := ""
	for k: String in times: list += "%s %.0f  " % [k, times[k]]
	ok(s.over == "won", "player %d%s%s reaches the egg after %.0f s, pack %d: %s" % [n, " who is new" if fresh else "", " who forgets the legs" if slow else "", s.time, s.pack().size(), list])
	l.free()


## Nothing on the screen until somebody is stuck, and nothing about what was done already.
func _quiet_card() -> void:
	var a := make()
	var s: WildSim = a[0]
	var l: Lesson = a[1]
	_idle(s, l, 0.5)
	ok(l.gate(l._wanted()) == "", "no card at the start")
	_idle(s, l, float(Lesson.PATIENCE_OF.walk))
	ok(l.gate(l._wanted()) == "walk", "the card after the patience")
	l._says = "walk"
	l._shown = l._words("walk")
	ok(not l.speaks(), "no words with it yet")
	_idle(s, l, TaskCard.MORE)
	ok(l.speaks(), "the words later")
	l.progress()
	ok(l.gate(l._wanted()) == "", "gone after progress")
	l.take([[WildSim.Ev.JUMP, s.leader.id]])
	l._next()
	ok(l.now() == "call" and l.gate("good") == "good", "a jump made early: that task is passed (%s)" % l.now())
	l.free()


func _idle(s: WildSim, l: Lesson, seconds: float) -> void:
	for i in ceili(seconds / WildSim.DT) + 1:
		s.tick(WildSim.Wish.new())
		l.take(s.events)
		s.events.clear()
		l.step(WildSim.DT)


## Everybody dies in the middle: it goes on.
func _lost() -> void:
	var a := make()
	var s: WildSim = a[0]
	for round in 5:
		for b in s.pack(): s._die(b, "fell")
		for i in 200: s.tick(WildSim.Wish.new())
		if s.over == "gone": s.again()
	ok(s.over == "" and s.leader.alive(), "five times lost, and still there")
	a[1].free()
