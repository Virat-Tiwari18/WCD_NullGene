extends SceneTree
## Wild hands: random keys, broods of anything, switching leaders at any moment, for a while. The rules must stay whole, and then a sensible bot takes over and must be able to win from there.
##   godot --headless --path . --script res://tests/fuzz_test.gd -- [normal] [easy]   (cases of each, 12 and 8)
const P := preload("person.gd")
var bad := {}
var _t := Tuning.new()
func _add(k: String, tag: String) -> void:
	var l: Array = bad.get_or_add(k, [])
	if l.is_empty() or l.back() != tag: l.append(tag)
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	_cases(int(a[0]) if a.size() > 0 else 12, 0, false)
	_cases(int(a[1]) if a.size() > 1 else 8, 100, true)
	for q: String in bad: print("FAIL  %s: %d  %s" % [q, bad[q].size(), "; ".join((bad[q] as Array).slice(0, 6))])
	print("%d fails" % bad.size())
	quit(bad.size())


func _cases(many: int, from: int, gentle: bool) -> void:
	var res := {}
	var slow := []
	for n in range(from, from + many):
		var r := RandomNumberGenerator.new()
		r.seed = n * 7 + 1
		var plan := RunPlan.make("fz%d" % n)
		var i := n % 5
		if i > 0 and plan.keep_asking(i, plan.you): plan.fit(plan.you)
		var k := plan.you.copy()
		for f in Kin.COUNT:
			if f != k.null_gene and r.randf() < 0.25: k.set_step(f, r.randi_range(0, 3))
		k.branch = r.randi() & 8191
		k.odd = r.randi() & 4095 if r.randf() < 0.3 else 0
		k.generation = r.randi_range(1, 8)
		k.grow()
		var kins: Array[Kin] = [k]
		var s := WildSim.make(plan.island(i, _t), plan.islands[i], kins, plan.hunter, plan.grazer, r.randi_range(1, 8), r.randf_range(0, 12))
		s.gentle = gentle
		var tag := "fz%d:%d %s" % [n, i, Kin.BARRIERS[s.isl.barrier]]
		var end := r.randf_range(60.0, 200.0)
		var w := WildSim.Wish.new()
		var dir := 0.0
		var toward := false
		while s.time < end and s.over != "won":
			if s.over == "gone":
				if not s.again(): break
			if s._tick % 20 == 0:
				if r.randf() < 0.25:
					dir = r.randf() * TAU
					toward = r.randf() < 0.5
				w.move = (Vector2(1, 0).rotated(sin(dir) * 0.8) if toward else Vector2.from_angle(dir)) * (0.0 if r.randf() < 0.1 else 1.0)
				w.run = r.randf() < 0.5
				w.crouch = r.randf() < 0.15
				w.jump_held = r.randf() < 0.4
			w.jump = r.randf() < 0.02
			w.act = r.randf() < 0.03
			w.special = r.randf() < 0.01
			w.grab = r.randf() < 0.04
			w.call = r.randf() < 0.004
			s.tick(w)
			s.events.clear()
			if s.leader and s.leader.alive():
				if r.randf() < 0.001:
					var g := s.pack()
					s.lead_young(g[r.randi_range(0, g.size() - 1)])
				if s.offers() == "breed" and s.hearts >= s.price_brood() and r.randf() < 0.01:
					var c := s.kins.back().copy() as Kin
					c.generation += 1
					c.set_step(r.randi_range(0, 12), r.randi_range(0, 3))
					if c.null_gene >= 0: c.set_step(c.null_gene, 0)
					c.grow()
					s.breed(c, 2 if r.randf() < 0.5 else 5, WildSim.STRONG if r.randf() < 0.5 else WildSim.MANY)
			_whole(s, tag)
		var start := s.time
		if s.over == "" or s.over == "gone" and s.again():
			var b := P.Eye.new(s, 14, n)
			b.how = WildSim.STRONG
			while s.time < start + 700.0 and s.over != "won":
				if s.over == "gone":
					if not s.again(): break
					b.reset()
				s.tick(b.wish())
				_whole(s, tag)
				b.read()
			if s.over == "": _add("bot cannot finish", "%s at %s why %s stuck do %d pack %d hearts %.1f crossed %s kin %s missing %d" % [tag, s.leader.pos if s.leader else null, b.why, s.leader.do if s.leader else -1, s.pack().size(), s.hearts, s.crossed, s.leader.kin.steps if s.leader else null, s.missing])
		res[s.over] = int(res.get(s.over, 0)) + 1
		slow.append(roundi(s.time - start))
	print("fuzz%s: %d cases %s, bot needed %s s" % [" easy" if gentle else "", many, res, slow])

func _whole(s: WildSim, tag: String) -> void:
	if s.over != "": return
	if s.leader == null: _add("no leader, not over", tag)
	elif not s.leader.alive() and s.eggs.is_empty() and not s.pack().is_empty(): _add("dead leader with a pack", tag)
	elif s.leader.do == WildSim.Do.OLD: _add("the leader sits down for good", tag)
	if s.hearts < 0.0: _add("hearts below zero", "%s %.2f" % [tag, s.hearts])
	if s._tick % 30 != 0: return
	if s.beasts.size() > 60: _add("over 60 animals", tag)
	# the rules set no limit, and wild hands that lay eggs again and again pass twenty now that holes and ponds spare the followers
	if s.pack().size() > 32: _add("pack over 32", tag)
	for b in s.beasts:
		if not (b.pos.is_finite() and b.vel.is_finite() and is_finite(b.air) and is_finite(b.hp) and is_finite(b.food)): _add("not a number", tag)
		if absf(b.pos.x) > 40.0 or absf(b.pos.y) > 34.0: _add("off the map", "%s %s" % [tag, b.pos])
		if b.air > 8.0: _add("flies away", "%s %.1f" % [tag, b.air])
		if b.role == 0 and b.alive() and b.do != WildSim.Do.OLD and s.isl.side_of(b.pos) == 1 and b.came != 1 and not b.up: _add("over the barrier without leave", "%s id %d %s" % [tag, b.id, b.pos])
		if b.stone >= 0 and b != s.leader: _add("a follower still holds a stone", tag)
		if b.do == WildSim.Do.HELD and b.t < -3.0: _add("held for long", tag)
