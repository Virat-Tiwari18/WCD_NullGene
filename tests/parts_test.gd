extends SceneTree
## The deeper parts, checked without a window. One function per step of the plan. Exits with the number of fails.
##   godot --headless --path . --script res://tests/parts_test.gd

const DT := 1.0 / 60.0
var T := Tuning.new()
var _fails := 0


func _init() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok: _fails += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _run() -> void:
	d1()
	print("%d fails" % _fails)
	quit(_fails)


## steps: family -> step. A hunter third step with `hunter`, else the grazer's.
func kin(steps: Dictionary, hunter := false, text := "parts", generation := 1) -> Kin:
	var k := Kin.roll(text)
	k.null_gene = -1
	for f in Kin.COUNT: k.set_step(f, 0)
	for g: int in steps: k.set_step(g, steps[g])
	for f in Kin.COUNT: if k.step(f) > 0 and k.design.of_family(f).is_empty(): k.design.sprout(f, text)
	k.branch = 8191 if hunter else 0
	k.generation = generation
	k.grow()
	return k


## A quiet island with a pack of `pack` and nobody else unless asked for.
func sim_of(k: Kin, bar := Kin.MOUTH, pack := 1, text := "parts", grazers := 0, water := 0.0, wind := 0.0) -> WildSim:
	var isl := Island.make_wild(text, wind, water, 0.3, bar, T)
	var s := WildSim.make(isl, {"seed": text, "index": 1, "barrier": bar, "hunters": 0, "grazers": grazers, "bird": false}, [k] as Array[Kin],
		kin({Kin.EYES: 1, Kin.LEGS: 2, Kin.MOUTH: 2}, true, "hh"), kin({Kin.EYES: 1, Kin.LEGS: 1}, false, "gg"), pack, 0.0)
	s.hour = 20.0
	return s


func hunter_at(s: WildSim, p: Vector2) -> WildSim.Beast:
	var q := s._add(WildSim.Role.HUNTER, s.hunter, p)
	q.mind = WildSim.Mind.ROAM
	s._index()
	return q


func grazer_at(s: WildSim, p: Vector2) -> WildSim.Beast:
	var q := s._add(WildSim.Role.GRAZER, s.grazer, p)
	s._index()
	return q


func run_for(s: WildSim, sec: float, w: WildSim.Wish = null) -> void:
	if w == null: w = WildSim.Wish.new()
	for i in roundi(sec * 60.0):
		s.tick(w)
		s.events.clear()


# ------------------------------------------------------------------ D1: steps that did not work

func d1() -> void:
	# the larder in the tail
	var secs: Array[float] = []
	var portions: Array[int] = []
	for tail: int in [0, 3]:
		var k := kin({Kin.LEGS: 1, Kin.MOUTH: 1, Kin.TAIL: tail})
		var s := sim_of(k, Kin.TAIL)
		s.leader.food = 0.2
		var n := 0
		while s.leader.food < 0.98:
			s._fill(s.leader, 0.24)
			n += 1
		portions.append(n)
		s.leader.food = 1.0
		var t := 0.0
		var w := WildSim.Wish.new()
		while s.leader.food > 0.35 and t < 600.0:
			s.tick(w)
			s.events.clear()
			t += DT
		secs.append(t)
	check(secs[1] >= 180.0 and secs[1] > secs[0] * 1.4, "larder tail: full to 0.35 takes %.0f s, without the part %.0f s" % [secs[1], secs[0]])
	check(portions[1] == portions[0], "larder tail: filling up takes the same portions (%d and %d)" % [portions[1], portions[0]])
	# the dive: the fish does not count the seconds of somebody under water, but the open sea is still the edge
	for out: float in [4.0, 11.0]:
		var k := kin({Kin.LEGS: 1, Kin.FINS: 3})
		var s := sim_of(k, Kin.TAIL, 1, "dive")
		var p := s.isl.sea.place(Vector2(0, 30), out)
		var w := WildSim.Wish.new()
		w.crouch = true
		var seen := false
		for i in int(3.0 * (WildSim.FISH_WAIT[1] + 3.0) * 60):
			s.leader.pos = p
			s.leader.vel = Vector2.ZERO
			s.leader.breath = 1.0
			s.leader.food = 0.9
			s.tick(w)
			s.events.clear()
			if s.leader == null: break
			if int(s.fish.state) > 0: seen = true
		check(seen == (out > 5.0), "dive: %s fish at %.0f m out after a long time crouching in the water" % ["a" if seen else "no", out])
	# what a hunter sees of somebody diving
	var dk := kin({Kin.LEGS: 1, Kin.FINS: 3})
	var ds := sim_of(dk, Kin.TAIL)
	var h := hunter_at(ds, ds.leader.pos + Vector2(3, 0))
	ds.leader.swims = true
	check(ds._see(h, ds.leader), "dive: seen 3 m away while it swims at the surface")
	ds.leader.crouch = 1.0
	check(not ds._see(h, ds.leader), "dive: not seen there while it crouches under")
	# Sails in the storm, without a gust
	for sails: bool in [true, false]:
		var k := kin({Kin.LEGS: 1, Kin.WINGS: 3 if sails else 2}, not sails)
		var best := -9.0
		for z: float in [-6.0, 0.0, 6.0]:
			var s := sim_of(k, Kin.SPIKES, 1, "storm", 0, 0.0, 0.85)
			s.leader.pos = Vector2(s.isl.band_x(z) - 0.3, z)
			s.leader.yaw = PI                      # along the band, so that nothing throws it back
			s.leader.up = true
			s.leader.air = 1.0
			s.leader.vy = 0.0
			s._next_beat = 1e9
			var w := WildSim.Wish.new()
			w.jump_held = true
			var from := s.ground(s.leader.pos) + 1.0          # the land falls and rises under it: the height over the sea counts
			var top := from
			for i in 90:
				if not s.leader.up: break
				s.tick(w)
				s.events.clear()
				top = maxf(top, s.ground(s.leader.pos) + s.leader.air)
			best = maxf(best, top - from)
		if sails: check(best > 0.15, "sails: a glide in the storm band climbs %.2f m without a gust" % best)
		else: check(best < 0.05, "swoop wings: the same glide climbs %.2f m" % best)
	# the special that fits
	var all := {Kin.LEGS: 1, Kin.MOUTH: 1, Kin.TAIL: 3, Kin.FINS: 3, Kin.SHELL: 3, Kin.FEELERS: 3, Kin.EARS: 3, Kin.GLANDS: 2, Kin.EYES: 3}
	var sk := kin(all, false, "specials", 6)          # a grazer's thirds: dome, fan ears are no shriek
	var hk := kin(all, true, "specials", 6)           # a hunter's: lash, charge, lure, echo
	var cases: Array = [
		["a hunter at 2 m", sk, Kin.MOUTH, 2.0, false, 0, "dome"],
		["a hunter at 6 m", sk, Kin.MOUTH, 6.0, false, 0, "roar"],
		["swimming", sk, Kin.MOUTH, -1.0, true, 0, "dash"],
		["a grazer at 6 m in peace", hk, Kin.MOUTH, -1.0, false, 1, "lure"],
		["at the mist", hk, Kin.EYES, -1.0, false, 0, "echo"],
		["nothing going on", sk, Kin.MOUTH, -1.0, false, 0, ""],
	]
	for c: Array in cases:
		var s := sim_of(c[1], c[2])
		if float(c[3]) > 0.0: hunter_at(s, s.leader.pos + Vector2(c[3], 0))
		if int(c[5]) > 0: grazer_at(s, s.leader.pos + Vector2(6, 0))
		s.leader.swims = c[4]
		s.power = 0
		var want: String = c[6] if c[6] != "" else s.powers(c[1])[0]
		var got := s.current_power(s.leader)
		check(got == want, "special, %s: %s (wanted %s)" % [c[0], got, want])
	var rs := sim_of(sk)
	hunter_at(rs, rs.leader.pos + Vector2(2, 0))
	rs.next_power()
	var chosen := rs.current_power(rs.leader)
	check(chosen != "dome" and chosen == rs.powers(sk)[rs.power % rs.powers(sk).size()], "special: after R the player's choice stands (%s)" % chosen)
	rs.time += 21.0
	check(rs.current_power(rs.leader) == "dome", "special: 20 s later the fitting one again")
