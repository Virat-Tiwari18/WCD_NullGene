extends SceneTree
## The shape of the sea, checked without a window: the shore, the bed, reefs nobody can wade through, a way round every reef.
##   godot --headless --path . --script res://tests/sea_test.gd

const BODY := 0.17                   # radius of a grown animal
var _fails := 0


func _init() -> void:
	var t := Tuning.new()
	print("depth at 0/1/2/3/3.5/4.5/6/7/9/10/13 m: ", [0.0, 1.0, 2.0, 3.0, 3.5, 4.5, 6.0, 7.0, 9.0, 10.0, 13.0].map(func(d: float) -> float: return snappedf(Sea.depth(d), 0.01)))
	print("an animal can wade to %.2f m, a young one to %.2f m" % [Sea.reach(0.193), Sea.reach(0.087)])
	var last := -1.0
	var falls := true
	for i in 140:
		var d := Sea.depth(i * 0.1 - 0.5)
		if d < last: falls = false
		last = d
	check(falls, "the bed only ever gets deeper")
	check(absf(Sea.reach(Sea.depth(4.0)) - 4.0) < 0.01, "reach() turns depth() round")
	for bar in Kin.GATES:
		for seed_n in 4:
			var text := "sea%d:%d" % [bar, seed_n]
			var isl := Island.make_wild(text, 0.85 if bar == Kin.SPIKES else 0.0, 0.6 if bar == Kin.FINS else 0.0, 0.5, bar, t)
			var sea: Sea = isl.get("sea") if isl.get("sea") else Sea.make(isl)
			_one(isl, sea, "%s %d" % [Kin.BARRIERS[bar], seed_n], seed_n == 0)
	print("%d fails" % _fails)
	quit(_fails)


func check(ok: bool, what: String, quiet := false) -> void:
	if not ok: _fails += 1
	if not ok or not quiet: print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _one(isl: Island, sea: Sea, name: String, tell: bool) -> void:
	var t0 := Time.get_ticks_usec()
	Sea.make(isl)
	var took := (Time.get_ticks_usec() - t0) / 1000.0
	var small := 99.0
	var big := 0.0
	var jump := 0.0
	for a in Sea.N:
		small = minf(small, sea.rim[a])
		big = maxf(big, sea.rim[a])
		jump = maxf(jump, absf(sea.rim[a] - sea.rim[(a + 1) % Sea.N]))
	check(small > 11.0 and big < 24.0 and jump < 0.6, "%s: the shore runs %.1f to %.1f m from the middle, steps of at most %.2f m, made in %.1f ms" % [name, small, big, jump, took], not tell)
	check(sea.beyond(isl.nest) < -1.5 and sea.beyond(isl.goal) < -1.5, "%s: nest and goal lie inland (%.1f, %.1f)" % [name, sea.beyond(isl.nest), sea.beyond(isl.goal)], not tell)
	check(sea.mussels.size() >= 3, "%s: %d mussel beds" % [name, sea.mussels.size()], not tell)
	for s: float in [-1.0, 1.0]:
		# walk along the shore at every depth an animal can wade to: the reef has to stop it
		var through := -9.0
		for k in 27:
			var d := -0.55 + k * 0.1
			if _runs(isl, sea, s, d, BODY * 0.95): through = d
		check(through < -8.0, "%s: the reef at the %s end is shut%s" % [name, "near" if s < 0 else "far", "" if through < -8.0 else ", but open at %.2f m" % through], not tell)
		var way := -1.0
		for k in 30:
			var d := 2.6 + k * 0.1
			if _runs(isl, sea, s, d, BODY * 1.4):
				way = d
				break
		check(way > 0.0 and way < 5.2, "%s: a swimmer gets round the %s end at %.1f m" % [name, "near" if s < 0 else "far", way], not tell)


## Whether a body this wide gets past the end of the barrier on a line d metres off the shore, with half a metre to give.
func _runs(isl: Island, sea: Sea, s: float, d: float, body: float) -> bool:
	var half := Island.BAND_HALF[isl.barrier]
	var x0 := isl.band_x(14.0 * s) - half - 1.6
	var x1 := isl.band_x(14.0 * s) + half + 1.6
	var x := x0
	while x < x1:
		var p := sea.place(Vector2(x, 14.0 * s), d)
		for i in sea.rocks.size():
			var q := sea.rocks[i]
			if Sea.in_the_way(q) and Vector2(q.x, q.y).distance_to(p) < q.z * 0.86 + body: return false
		x += 0.05
	return true
