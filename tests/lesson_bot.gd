extends RefCounted
## A player who does what the practice island says. Used by lesson_test.gd and look_lesson.gd.

var s: WildSim
var l: Lesson
var walker: Variant
var wrong_first := false
var _t := 0


func _init(sim: WildSim, lesson: Lesson) -> void:
	s = sim
	l = lesson
	walker = load("res://tests/wild_bot.gd").get_script_constant_map()["Bot"].new(s, 9)


func _to(w: WildSim.Wish, p: Vector2) -> void:
	if p.is_finite(): w.move = walker.go(p)


func wish() -> WildSim.Wish:
	var w := WildSim.Wish.new()
	_t += 1
	var me := s.leader
	if me == null or not me.alive(): return w
	var p := l.where()
	match l.now():
		"walk", "steer": _to(w, p)
		"fwd": w.move = Vector2(-1, 0)
		"run":
			_to(w, l.sim.isl.nest if _t % 400 < 200 else l.sim.isl.food[l._near_bush()])
			w.run = true
		"jump":
			w.run = true
			w.jump = _t % 40 == 0
		"call": w.call = _t % 60 == 0
		"eat":
			if me.pos.distance_to(p) > 0.7: _to(w, p)
			w.grab = _t % 30 == 0
		"nest":
			if me.pos.distance_to(p) > 1.0: _to(w, p)
			else: w.grab = _t % 30 == 0
		"hunter":
			var h := s.get_beast(l._hunter)
			if h:
				if h.pos.distance_to(me.pos) > 1.2: _to(w, h.pos)
				w.act = _t % 40 == 0
		"wall": w.move = (p + Vector2(4.0, 0) - me.pos).normalized() if me.pos.distance_to(p) < 2.0 else walker.go(p)
		"lay":
			if me.pos.distance_to(p) > 1.0: _to(w, p)
			else: w.grab = _t % 30 == 0
		"young":
			var b := l._heir()
			if b: s.lead_young(b)
		"climb":
			walker.cross_only = true
			return walker.wish()
	return w


## What the studio table would hand back.
func next_kin() -> Kin:
	var k: Kin = s.kins[s.kins.size() - 1].copy()
	k.generation += 1
	if not wrong_first:
		if k.design.of_family(Kin.LEGS).is_empty(): k.design.sprout(Kin.LEGS, k.seed_text)
		k.set_step(Kin.LEGS, 2)
	wrong_first = false
	k.grow()
	return k


func breed() -> void: s.breed(next_kin(), 3)
