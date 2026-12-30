extends SceneTree
## Is there a game in it? Every plain build on every island: calm, live with no hand on it, and live with a player who holds still for each beat
## (a little late, as people are).  godot --headless --path . -s tests/challenge.gd [-- name=value for a Tuning constant]
var t := Tuning.new()
var bad := 0
var late := 0.4


func check(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok: bad += 1


static func holds(live: Live, late := 0.4, after := 0.4) -> void:
	for b in live.beats:
		live.add(int((float(b.at) - Live.WARN + 1.2 + late) / Tuning.DT), Live.Do.DOWN)
		live.add(int((float(b.at) + float(b.len) + after) / Tuning.DT), Live.Do.UP)


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and kv[0] == "late": late = float(kv[1])
		elif kv.size() == 2: t.set(kv[0], float(kv[1]))
	for i in 5:
		var c := Campaign.at(i)
		var isl := Campaign.island(i, t)
		var home := [[], [], []]
		var len_s := [[], [], []]
		for q in 3:
			home[q].resize(64)
			len_s[q].resize(64)
		var why := []; why.resize(192)
		var job := func(k: int) -> void:
			var sp := Species.make(k % 64, Vector3.ZERO, t)
			var live: Live = null
			if k >= 64: live = Live.make(isl)
			if k >= 128: holds(live, late, late)
			var r := Sim.run(isl, sp, t, false, Vector2.INF, -1, Vector2.INF, live)
			home[k / 64][k % 64] = r.home
			why[k] = str(r.deaths) + "b%d" % r.beat_deaths
			len_s[k / 64][k % 64] = r.ticks * Tuning.DT / 1.6
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, 192, 3))
		var can: Array[int] = []
		for m in 64:
			if m & ~Campaign.wearable(i) == 0 and Build.of(m).clay() <= int(c.clay): can.append(m)
		var text := ["", "", ""]
		var wins := [0, 0, 0]
		for q in 3:
			for m in can:
				if home[q][m] >= Campaign.HEAVY:
					wins[q] += 1
					text[q] += " %s %d (%.0fs)" % [Species.label(m), home[q][m], len_s[q][m]]
		var live0 := Live.make(isl)
		print("island %d: %d builds; lumps %d; first beats %s" % [i + 1, can.size(), live0.lumps.size(), str(live0.beats.slice(0, 3).map(func(b: Dictionary) -> String: return "%s@%.0f" % [Live.Kind.keys()[b.kind], b.at]))])
		for q in 3: print("   %s %d:%s" % [["calm ", "alone", "held "][q], wins[q], text[q]])
		if OS.get_cmdline_user_args().has("why"):
			for m in can:
				if home[0][m] >= Campaign.HEAVY: print("      %s: calm %d %s, alone %d %s, held %d %s" % [Species.label(m), home[0][m], why[m], home[1][m], why[64 + m], home[2][m], why[128 + m]])
		print("   starter: calm %d alone %d held %d" % [home[0][c.starter], home[1][c.starter], home[2][c.starter]])
		check(live0.lumps.size() == Live.LUMPS, "island %d has its lumps" % (i + 1))
		check(wins[1] == 0 if i > 0 else wins[1] <= 1, "island %d: %d builds win with no hand on them" % [i + 1, wins[1]])
		check(wins[2] >= 2, "island %d: %d builds win for a player who only holds still" % [i + 1, wins[2]])
		check(home[2][c.starter] < Campaign.HEAVY, "island %d: the starter still loses when it is held (%d)" % [i + 1, home[2][c.starter]])
	quit(bad)
