extends SceneTree
## The balance proof. Prints one line per rule and exits with the number of broken rules.
##   godot --headless --path . -s tests/balance.gd             plain builds, about 10 s
##   godot --headless --path . -s tests/balance.gd -- --clay   adds the search through moulded builds, minutes
##   ... -- --table                                            prints survival for all 64 genomes
var t := Tuning.new()
var isl: Array[Island] = []
var bad := 0
var runs := 0
var threads := 3
var MOST := 6000

func rule(ok: bool, text: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + text)
	if not ok: bad += 1

func sp(mask: int) -> Species:
	return Species.make(mask, Vector3.ZERO, t)

func many(n: int, job: Callable) -> void:
	runs += n
	var id := WorkerThreadPool.add_group_task(job, n, threads)
	WorkerThreadPool.wait_for_group_task_completion(id)

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and kv[0] == "--most": MOST = int(kv[1])
		elif kv.size() == 2: t.set(kv[0], float(kv[1])) # try a constant without editing tuning.gd, like wind_k=1.2
	if OS.get_cmdline_user_args().has("--only-clay"):
		for i in 5: isl.append(Campaign.island(i, t))
		_clay()
		quit(bad)
		return
	var t0 := Time.get_ticks_msec()
	for i in 5: isl.append(Campaign.island(i, t))
	print("5 islands made in %d ms" % (Time.get_ticks_msec() - t0))
	var N := 5 * 64
	var recs: Array[RunRecord] = []; recs.resize(N)
	t0 = Time.get_ticks_msec()
	many(N, func(k: int) -> void: recs[k] = Sim.run(isl[k / 64], sp(k % 64), t))
	var ms := Time.get_ticks_msec() - t0
	print("%d runs in %d ms on %d threads, %.1f ms of work each" % [N, ms, threads, float(ms) * threads / N])
	var home := func(i: int, m: int) -> int: return recs[i * 64 + m].home
	var wins := func(i: int, m: int) -> bool: return recs[i * 64 + m].home >= RunRecord.HEAVY

	# --- 1 to 3: no best species ---
	var clears := PackedInt32Array(); clears.resize(64)
	var winners: Array = [[], [], [], [], []]
	for i in 5:
		for m in 64:
			if wins.call(i, m):
				clears[m] += 1
				winners[i].append(m)
	var best := 0
	for m in 64: if clears[m] > clears[best]: best = m
	rule(clears[best] <= 3, "1  the best species clears at most 3 islands (%s clears %d; %d species clear 3)" % [Species.label(best), clears[best], Array(clears).count(3)])
	rule(clears[63] == 0, "2  all six parts clears none (home: %s)" % [range(5).map(func(i): return home.call(i, 63))])
	var counts := range(5).map(func(i): return winners[i].size())
	rule(counts.min() >= 3 and counts.max() <= 20, "3  every island is cleared by 3 to 20 species %s" % [counts])

	# --- 4: starters fail, small changes with owned parts fix it ---
	var fix_all := true
	var needed := 0
	for i in 5:
		var c := Campaign.ISLANDS[i]
		var can := Campaign.wearable(i)
		var st: int = c.starter
		var fixes := []
		for f in 64:
			if f & ~can or f == st or Species.count(f ^ st) > 2: continue
			if home.call(i, f) >= 10:
				fixes.append(f)
				# a removed part counts only if putting it back spoils the fix
				for g in 6:
					var bit := 1 << g
					if st & bit and not f & bit and home.call(i, f | bit) < RunRecord.HEAVY: needed |= bit
		var ok: bool = home.call(i, st) <= 2 and not fixes.is_empty() and st & ~can == 0
		fix_all = fix_all and ok
		print("      island %d  starter %s: %d home, killed by %s.  fixes: %s" % [i + 1, Species.label(st), home.call(i, st), _causes(recs[i * 64 + st]), ", ".join(fixes.map(func(f): return "%s %d" % [Species.label(f), home.call(i, f)]))])
	rule(fix_all, "4  every starter saves at most 2 of 14, and one or two changes with owned parts save 10 or more")

	var paid := true
	for i in 5:
		if Build.of(Campaign.ISLANDS[i].starter).clay() != int(Campaign.ISLANDS[i].clay): paid = false
	rule(paid, "4b every starter uses up its island's clay exactly")

	# --- 5: fossils ---
	var reach := {}
	var jobs := []
	for i in 5:
		for m in 64:
			if m & ~Campaign.wearable(i) == 0:
				for k in 2: jobs.append([i, m, k])
	var out := PackedInt32Array(); out.resize(jobs.size())
	many(jobs.size(), func(n: int) -> void:
		var q: Array = jobs[n]
		out[n] = Sim.run(isl[q[0]], sp(q[1]), t, false, isl[q[0]].fossils[q[2]]).rest)
	for n in jobs.size(): reach[jobs[n]] = out[n]
	var fossils_ok := true
	for i in 5:
		var can := Campaign.wearable(i)
		var line := "      island %d  " % (i + 1)
		var shut := 0
		for k in 2:
			var who := []
			var by_winner := false
			for m in 64:
				if m & ~can: continue
				if reach[[i, m, k]] > 0: who.append(m)
				if wins.call(i, m) and (reach[[i, m, k]] > 0 or recs[i * 64 + m].fossils & (1 << k)): by_winner = true
			if who.is_empty(): fossils_ok = false
			if not by_winner: shut += 1
			var top := 0
			for m in who: top = maxi(top, reach[[i, m, k]])
			line += "%s: %d species reach it (best %d of 14)%s   " % [Island.GUARD_NAMES[isl[i].guards[k]], who.size(), top, "" if by_winner else ", none of the winners"]
		if shut == 0: fossils_ok = false
		print(line)
	rule(fossils_ok, "5  every fossil can be reached with owned parts, and one per island only by species that lose the main route")

	# --- 6 to 9 ---
	rule(clears[0] < 5, "6  the bare ball does not win everywhere (clears %d)" % clears[0])
	var used := 0
	for i in 5:
		for m in winners[i]: used |= m
	rule(used == 63, "7  every part is worn by some winner")
	rule(needed == 63, "8  for every part there is an island where taking it off the starter is needed (%s)" % Species.label(needed))
	var same := true
	for k in [3, 64 + 7, 128 + 15, 192 + 47, 256 + 35]:
		var again := Island.make(Campaign.ISLANDS[k / 64].seed, isl[k / 64].wind, isl[k / 64].water, isl[k / 64].slope, isl[k / 64].watcher, t)
		if Sim.run(again, sp(k % 64), t).digest() != recs[k].digest(): same = false
	rule(same, "9  same seed and species give the same run every time")

	var honest := true
	for i in 5:
		for m: int in Campaign.ISLANDS[i].natives: if not wins.call(i, m): honest = false
	rule(honest, "9b natives really win on their own ground")

	# --- 10: routes ---
	var ways := []
	var far_ways := []
	for i in 5:
		var lanes := _lanes(i)
		ways.append(_apart(lanes, 2.5))
		far_ways.append(_apart(lanes, 4.0))
	rule(ways.min() >= 3, "10 species with owned parts take visibly different ways: %s ways per island at least 2.5 m apart (%s at least 4 m)" % [ways, far_ways])

	if OS.get_cmdline_user_args().has("--clay"): _clay()
	print("%s  %d rules broken, %d runs, %.1f s" % ["BALANCE OK" if bad == 0 else "BALANCE BROKEN", bad, runs, (Time.get_ticks_msec() - t0) / 1000.0])
	if OS.get_cmdline_user_args().has("--table"): _table(recs)
	quit(bad)

func _causes(r: RunRecord) -> String:
	var s := PackedStringArray()
	for c in range(1, 6): if r.deaths[c]: s.append("%s %d" % [RunRecord.CAUSE_NAMES[c], r.deaths[c]])
	return ", ".join(s)

## Mean z of the herd in each of nine strips from nest to goal, per species.
func _lanes(i: int) -> Array:
	var lines := []
	for m in 64:
		if m & ~Campaign.wearable(i): continue
		var rec := Sim.run(isl[i], sp(m), t, true)
		var sum := PackedFloat32Array(); sum.resize(9)
		var n := PackedInt32Array(); n.resize(9)
		for k in range(0, rec.frames.size(), RunRecord.STRIDE):
			var st := int(rec.frames[k + 3])
			if st < 1 or st >= 5: continue
			var g := clampi(int((rec.frames[k] + 16.0) / 4.0), 0, 8)
			sum[g] += rec.frames[k + 1]
			n[g] += 1
		var line := []
		for g in 9: line.append(sum[g] / n[g] if n[g] > 20 else NAN)
		lines.append(line)
	runs += lines.size()
	return lines

func _apart(lines: Array, least: float) -> int:
	var kept := []
	for a in lines:
		var fresh := true
		for b in kept:
			var far := 0.0
			for g in 9: if not is_nan(a[g]) and not is_nan(b[g]): far = maxf(far, absf(a[g] - b[g]))
			if far < least: fresh = false
		if fresh: kept.append(a)
	return kept.size()

## Moulded builds. Everything the player could make with an island's clay, tried or sampled.
func _clay() -> void:
	# 11: on the first three islands, no amount of moulding saves a build that keeps the doomed part
	for i in 3:
		var c := Campaign.ISLANDS[i]
		var all := builds(Campaign.wearable(i), c.doom, c.clay, MOST, 11 + i)
		var home := PackedInt32Array(); home.resize(all.size())
		many(all.size(), func(k: int) -> void: home[k] = Sim.run(isl[i], all[k].species(t), t).home)
		var top := 0
		var over := 0
		var seen := {}
		for k in all.size():
			if home[k] > home[top]: top = k
			if home[k] >= RunRecord.HEAVY:
				over += 1
				if seen.size() < 400: seen[all[k].key().rsplit(" ", true, 1)[0]] = int(seen.get(all[k].key().rsplit(" ", true, 1)[0], 0)) + 1
		rule(over == 0, "11 island %d: of %d builds that keep %s, %d carry the piece home (best %d: %s)" % [i + 1, all.size(), Species.label(c.doom), over, home[top], all[top].key()])
		if over: print("      ", seen)
	# 12: no build clears all five islands, whatever is owned, inside the largest budget. Stops at the first island it fails.
	var most := 0
	var all := builds(63, 0, Campaign.ISLANDS[4].clay, MOST, 5)
	var clears := PackedInt32Array(); clears.resize(all.size())
	many(all.size(), func(k: int) -> void:
		var s := all[k].species(t)
		for i: int in [4, 3, 1, 0, 2]:
			if Sim.run(isl[i], s, t).home < RunRecord.HEAVY: break
			clears[k] += 1)
	for k in all.size(): if clears[k] > clears[most]: most = k
	rule(clears[most] < 5, "12 of %d builds of up to %d clay none clears all five islands (best gets through %d in a row: %s)" % [all.size(), Campaign.ISLANDS[4].clay, clears[most], all[most].key()])
	# 13: moulding matters
	var moved := 0
	var tried := 0
	for i in 5:
		for m in 64:
			if m & ~Campaign.wearable(i): continue
			if m % 3: continue
			tried += 1
			var lo := 99
			var hi := 0
			for f: Vector3i in [Vector3i.ZERO, Vector3i(2, 0, 0), Vector3i(0, 2, 0), Vector3i(0, 0, 2), Vector3i(-2, 0, 0), Vector3i(0, -2, 0), Vector3i(0, 0, -2)]:
				var h := Sim.run(isl[i], Species.make(m, Vector3(f), t), t).home
				runs += 1
				lo = mini(lo, h)
				hi = maxi(hi, h)
			if hi - lo >= 3: moved += 1
	rule(moved * 5 >= tried, "13 moulding matters: two steps move survival by 3 or more for %d of %d species" % [moved, tried])

## Every build with `keep` on, made of `can`, within the clay. If there are more than `most`, an even random sample.
func builds(can: int, keep: int, clay: int, most: int, seed_: int) -> Array[Build]:
	var forms: Array = [[], [], [], [], [], [], []]
	for x in range(-2, 3): for y in range(-2, 3): for z in range(-2, 3): forms[absi(x) + absi(y) + absi(z)].append(Vector3i(x, y, z))
	var out: Array[Build] = []
	for m in 64:
		if m & ~can or m & keep != keep: continue
		var worn := []
		for g in 6: if m & (1 << g): worn.append(g)
		for q in int(pow(3, worn.size())):
			var size := PackedInt32Array([0, 0, 0, 0, 0, 0])
			var left := q
			for g in worn:
				size[g] = left % 3 - 1
				left /= 3
			var spare := clay - Build.of(m, Vector3i.ZERO, size).clay()
			for d in mini(spare, 6) + 1:
				for f in forms[d]: out.append(Build.of(m, f, size))
	if out.size() > most:
		var r := RandomNumberGenerator.new()
		r.seed = seed_
		for k in most:
			var j := r.randi_range(k, out.size() - 1)
			var b := out[k]
			out[k] = out[j]
			out[j] = b
		out.resize(most)
	return out

func _table(recs: Array[RunRecord]) -> void:
	for m in 64:
		print("%-44s %s" % [Species.label(m), "  ".join(range(5).map(func(i): return "%2d%s" % [recs[i * 64 + m].home, "*" if recs[i * 64 + m].home >= 7 else " "]))])
