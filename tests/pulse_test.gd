extends SceneTree
## The heart, the sea and rain beds and the sounds of the water, in numbers because nobody can hear them here.
##   godot --headless --path . -s tests/pulse_test.gd
var bad := 0


class Stand extends Node3D:
	var sim: WildSim
	func ground_at(p: Vector2) -> float: return sim.ground(p)
	func body_of(_id: int) -> Object: return null


func check(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok: bad += 1


func _initialize() -> void:
	_run()


# beats and the loudness of the last one over so many seconds
func _listen(s: WildSound, seconds: float) -> Array:
	var was := int(s.played.get("pulse", 0))
	var closest := 1e9
	var last := -1.0
	var count := was
	for i in int(seconds * 60.0):
		s.step(1.0 / 60.0)
		var now := int(s.played.get("pulse", 0))
		if now > count:
			if last >= 0.0: closest = minf(closest, i / 60.0 - last)
			last = i / 60.0
			count = now
	return [count - was, closest, s._heart.volume_db]


func _run() -> void:
	var t := Tuning.new()
	var plan := RunPlan.make("voice")
	var kins: Array[Kin] = [plan.you]
	var sim := WildSim.make(plan.island(0, t), plan.islands[0], kins, plan.hunter, plan.grazer, 5, 6.0)
	var stand := Stand.new()
	stand.sim = sim
	root.add_child(stand)
	var s := WildSound.new()
	root.add_child(s)
	s.setup(sim, stand)
	Voice.flush()
	await process_frame

	var lead := sim.leader
	var hunter: WildSim.Beast = null
	for b in sim.beasts:
		if b.role != WildSim.Role.HUNTER: continue
		b.mind = WildSim.Mind.ROAM
		if hunter == null: hunter = b
	check(hunter != null, "there is a hunter to listen for")
	lead.kin.steps[Kin.EARS] = 0
	sim.bird.state = 0
	sim.fish.near = 0.0

	check(_listen(s, 8.0)[0] == 0, "nobody after the pack: no heart")
	var rows: Array = []
	for dist: float in [6.0, 4.0, 2.0]:
		hunter.mind = WildSim.Mind.STALK
		hunter.pos = lead.pos + Vector2(dist, 0.0)
		_listen(s, 3.0)
		var got := _listen(s, 20.0)
		rows.append(got)
		print("      stalking at %.0f m: %d beats a minute, %.1f dB, closest two %.2f s" % [dist, got[0] * 3, got[2], got[1]])
	check(rows[0][0] < rows[1][0] and rows[1][0] < rows[2][0] and rows[0][2] < rows[1][2], "nearer: faster and louder")
	hunter.mind = WildSim.Mind.RUSH
	hunter.pos = lead.pos + Vector2(1.0, 0.0)
	_listen(s, 3.0)
	var rush := _listen(s, 20.0)
	check(rush[0] * 3 >= 108 and rush[0] * 3 <= 114 and rush[1] >= 0.52, "rushing at 1 m: %d a minute, %.1f dB, never two at once (%.2f s apart)" % [rush[0] * 3, rush[2], rush[1]])
	hunter.mind = WildSim.Mind.ROAM
	_listen(s, 3.0)
	check(_listen(s, 6.0)[0] == 0, "gone: it calms down")
	hunter.mind = WildSim.Mind.STALK
	hunter.pos = lead.pos + Vector2(9.0, 0.0)
	check(_listen(s, 6.0)[0] == 0, "9 m off is out of hearing without ears")
	lead.kin.steps[Kin.EARS] = 2
	check(_listen(s, 6.0)[0] > 0, "with two steps of ears it is not")
	lead.kin.steps[Kin.EARS] = 0
	hunter.mind = WildSim.Mind.ROAM
	_listen(s, 3.0)
	sim.fish.near = 0.9
	_listen(s, 2.0)
	check(_listen(s, 6.0)[0] > 0, "the fish has a heart of its own")
	sim.fish.near = 0.0
	sim.bird.state = 2
	sim.bird.id = lead.id
	_listen(s, 2.0)
	check(_listen(s, 6.0)[0] >= 9, "the bird striking the leader")
	sim.bird.state = 0

	# the beds
	sim.rain = 1.0
	var sea: Sea = sim.isl.get("sea")
	if sea == null: sea = Sea.make(sim.isl)
	lead.pos = sea.place(lead.pos, -1.0)
	_listen(s, 4.0)
	check((s._beds.rain as AudioStreamPlayer).playing, "the rain bed runs")
	if sim.isl.get("sea") == null:
		print("SKIP  the sea bed: the island has no sea yet")
		sim.rain = 0.0
		_events_of_the_water(s, sim, hunter)
		return
	check((s._beds.sea as AudioStreamPlayer).playing, "the sea bed runs")
	var near: float = s._amp.sea
	lead.pos = sea.place(lead.pos, -9.0)
	_listen(s, 4.0)
	check(near > float(s._amp.sea) and float(s._amp.sea) > 0.0, "the sea is louder at the shore: %.2f, inland %.2f" % [near, s._amp.sea])
	sim.rain = 0.0
	_events_of_the_water(s, sim, hunter)


func _events_of_the_water(s: WildSound, sim: WildSim, hunter: WildSim.Beast) -> void:
	var lead := sim.leader
	var p := lead.pos
	var other := sim.beasts[1].id
	var E := WildSim.Ev
	var events: Array = [[E.WADE, lead.id], [E.SWIM, lead.id], [E.ASHORE, lead.id, p, p], [E.FISH, 1, p], [E.FISH, 2, p], [E.FISH, 3, p],
		[E.EATEN, other, p], [E.GROWL, hunter.id, lead.id], [E.RAIN, true], [E.DEEP, lead.id], [E.ATE, lead.id, p, 4]]
	Voice.warm(hunter.kin)
	Voice.warm(lead.kin)
	Voice.flush()
	for e: Array in events:
		s.take([e])
		for i in 90: s.step(1.0 / 60.0)
		for c in s.get_children():
			if c is AudioStreamPlayer3D: (c as AudioStreamPlayer3D).stop()
	for n: String in ["fish", "gulp", "shell", "splash", "whoosh", "roar"]:
		check(s.played.has(n), "%s is heard (%d)" % [n, s.played.get(n, 0)])
	var before := str(s.played)
	s.take([[E.DIED, other, "fish"]])
	check(str(s.played) == before, "swallowed: no splat, no voice")

	s.set_table(true)
	var was := int(s.played.pulse)
	sim.fish.near = 1.0
	s.step(1.0)
	check(int(s.played.pulse) == was, "no heart at the table")
	s.queue_free()
	await process_frame
	Voice.flush()
	print("%d fails" % bad)
	quit(bad)
