class_name Sim
extends RefCounted
## Runs one herd over one island. Fixed tick, no nodes, no global state.
## Same island + species = same record, always.

const H := Tuning.HERD
const DT := Tuning.DT


## keep: also store frames and events for the view. target: where the herd was pointed, INF for the missing piece.
## whistle, whistle_to: call them somewhere else once and let them wait there, as a tick and a place (INF = the piece). The proofs use it.
## live: the beats of the island, its lumps of clay and the player's orders (see Live). null is the calm island.
static func run(isl: Island, sp: Species, t: Tuning, keep := false, target := Vector2.INF, whistle := -1, whistle_to := Vector2.INF, live: Live = null) -> RunRecord:
	var rec := RunRecord.new()
	rec.mask = sp.mask
	rec.shape = sp.shape
	rec.size = sp.size
	rec.goal = isl.goal
	rec.fate.resize(H)
	rec.end_tick.resize(H)
	rec.end_pos.resize(H)
	if target == Vector2.INF: target = isl.goal
	else: target = isl.standable(target)
	if whistle_to == Vector2.INF: whistle_to = isl.goal
	else: whistle_to = isl.standable(whistle_to)
	rec.target = target
	rec.whistle_tick = whistle
	rec.whistle_to = whistle_to
	var flow := _way(isl, sp, t, target, live)
	rec.live = live

	const NX := Island.NX
	const NZ := Island.NZ
	const HX := Island.HX
	const HZ := Island.HZ
	const WAIT := RunRecord.State.WAIT
	const WALK := RunRecord.State.WALK
	const DUCK := RunRecord.State.DUCK
	const TUMBLE := RunRecord.State.TUMBLE
	const EAT := RunRecord.State.EAT
	const REST := RunRecord.State.REST
	const HOME := RunRecord.State.HOME
	const DEAD := RunRecord.State.DEAD

	var sees := sp.mask & Species.EYES != 0
	var legs := sp.mask & Species.LEGS != 0
	var senses := sp.mask & Species.ANTENNAE != 0

	# individuals: drawn from the island seed only, so the same fourteen animals meet every genome
	var r := Island.stream(isl.seed_text, "herd")
	var px := PackedFloat32Array(); px.resize(H)
	var pz := PackedFloat32Array(); pz.resize(H)
	var vx := PackedFloat32Array(); vx.resize(H)
	var vz := PackedFloat32Array(); vz.resize(H)
	var head := PackedFloat32Array(); head.resize(H)
	var state := PackedInt32Array(); state.resize(H)
	var sink := PackedFloat32Array(); sink.resize(H)
	var hp := PackedFloat32Array(); hp.resize(H)
	var en := PackedFloat32Array(); en.resize(H)
	var shine := PackedFloat32Array(); shine.resize(H)
	var girth := PackedFloat32Array(); girth.resize(H)
	var pace := PackedFloat32Array(); pace.resize(H)
	var ph := PackedFloat32Array(); ph.resize(H)
	var wait := PackedFloat32Array(); wait.resize(H)
	var bogged := PackedByteArray(); bogged.resize(H)
	var snack := PackedInt32Array(); snack.resize(H)
	var called := PackedByteArray(); called.resize(H)   # 1 = on the way to the place the player called them to
	var struck := PackedByteArray(); struck.resize(H)   # 1 = the last harm came from a beat
	var last_hit := PackedInt32Array(); last_hit.resize(H)
	for i in H:
		var a := TAU * float(i) / H + r.randf_range(-0.2, 0.2)
		var d := r.randf_range(0.5, 2.0)
		px[i] = isl.nest.x + cos(a) * d
		pz[i] = isl.nest.y + sin(a) * d
		girth[i] = 1.0 + 0.09 * clampf(r.randfn(0.0, 0.6), -1.0, 1.0)
		pace[i] = 1.0 + 0.07 * clampf(r.randfn(0.0, 0.6), -1.0, 1.0)
		ph[i] = r.randf_range(0.0, TAU)
		wait[i] = 0.35 * i
		hp[i] = 1.0
		en[i] = sp.energy * (t.live_energy if live else 1.0)
		snack[i] = -1

	var portions := PackedInt32Array()
	portions.resize(isl.food.size())
	portions.fill(t.food_portions)

	var gust := 0
	var gust_on := false
	var alive := H   # neither dead nor home
	var resting := 0 # of those, waiting at the pointed place
	var face := isl.stalker_face
	var locked := -1
	var lock_t := 0.0
	var energy_sum := 0.0
	var has_wind := isl.windy
	var tall_wind := sp.tall * 0.6
	var wander := 0.10 if sees else 0.62
	var upk := sp.upkeep * DT
	var wdx := isl.wind_dir.x
	var wdz := isl.wind_dir.y
	var gx0 := target.x
	var gz0 := target.y
	var arrive := 2.9 if target == isl.goal else 1.7

	# what a Live brings
	var next_order := 0
	var held := false
	var call_flow: Flow = null
	var call_at := Vector2.INF
	var there := false                       # somebody has reached the place: the rest need only come near
	var beat_i := 0
	var beat_said := -1
	var lumps_left := live.lumps.size() if live else 0
	var lump_gone := PackedByteArray(); lump_gone.resize(lumps_left)
	var fallen: Array[int] = []

	var tick := 0
	while tick < Tuning.MAX_TICKS and (alive > resting or (alive > 0 and tick <= whistle)):
		var now := tick * DT
		if tick == whistle:
			target = whistle_to
			flow = Flow.make(isl, sp, t, target)
			gx0 = target.x
			gz0 = target.y
			arrive = 2.9 if target == isl.goal else 1.7
			for i in H:
				snack[i] = -1
				if state[i] == REST:
					state[i] = WALK
					resting -= 1
			if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.WHISTLE, "who": -1})

		# --- the player's orders, and the beat of the island ---
		var beat := -1
		if live:
			while next_order < live.orders.size() and int(live.orders[next_order].t) <= tick:
				var o := live.orders[next_order]
				next_order += 1
				if int(o.do) == Live.Do.CALL:
					there = false
					var to: Vector2 = o.to
					if to.is_finite():
						call_at = isl.standable(to)
						call_flow = _way(isl, sp, t, call_at, live)
					else:
						call_flow = null
					for i in H:
						called[i] = 1 if call_flow != null else 0
						snack[i] = -1
					if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.WHISTLE, "who": -1})
				else:
					held = int(o.do) == Live.Do.DOWN
			while beat_i < live.beats.size() and now >= float(live.beats[beat_i].at) + float(live.beats[beat_i].len): beat_i += 1
			if beat_i < live.beats.size():
				var into_b := now - float(live.beats[beat_i].at)
				if into_b >= -Live.WARN and beat_said != beat_i:
					beat_said = beat_i
					if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.WARN, "who": -1, "kind": int(live.beats[beat_i].kind)})
				if into_b >= 0.0: beat = int(live.beats[beat_i].kind)

		# --- wind clock ---
		var blow := 0.0
		var warn := false
		if has_wind:
			var into := now - isl.gust_start[gust]
			if into > t.gust_len:
				gust += 1
				gust_on = false
			elif into > 0.0:
				var q := sin(PI * into / t.gust_len)
				blow = isl.gust_power[gust] * q * q
				if not gust_on:
					gust_on = true
					if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.GUST, "who": -1})
			warn = into > -0.8 and into < t.gust_len - 0.3

		# --- stalker ---
		if isl.watcher:
			var want := face
			var rate := t.turn_sweep
			if held and locked >= 0: locked = -1       # nothing moves: it loses them
			if locked >= 0:
				var n0 := isl.node_at(px[locked], pz[locked])
				lock_t += DT
				if state[locked] >= HOME or isl.hide[n0] >= sp.tall:
					if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.UNLOCK, "who": locked})
					locked = -1
				else:
					want = atan2(pz[locked] - isl.stalker.y, px[locked] - isl.stalker.x)
					rate = t.turn_lock
			if locked < 0:
				var swing := sin(TAU * now / t.sweep_period)
				want = isl.stalker_face + Island.GAZE_SECTOR * 0.92 * swing
				if senses:
					# the hum pulls the sweep towards whoever hums closest
					var bd := 1e9
					var bi := -1
					for i in H:
						if state[i] == WAIT or state[i] >= HOME: continue
						var ddx := px[i] - isl.stalker.x
						var ddz := pz[i] - isl.stalker.y
						var dd := ddx * ddx + ddz * ddz
						if dd < bd:
							bd = dd
							bi = i
					if bi >= 0 and bd < (Island.GAZE_RANGE + 1.0) * (Island.GAZE_RANGE + 1.0):
						var hum := atan2(pz[bi] - isl.stalker.y, px[bi] - isl.stalker.x)
						want = lerp_angle(want, hum, sp.hum)
			var turn := wrapf(want - face, -PI, PI)
			face += clampf(turn, -rate * DT, rate * DT)
			if keep:
				rec.gaze.append(face)
				rec.gaze.append(float(locked))
				rec.gaze.append(1.0)
		if keep: rec.wind_now.append(1.0 if beat == Live.Kind.GUST else blow)

		for i in H:
			var st := state[i]
			if st == REST: en[i] = maxf(1.0, en[i] - upk) # hungry, but nobody starves while waiting for you
			if st >= HOME: continue
			if st == WAIT:
				if now >= wait[i]:
					state[i] = WALK
					wait[i] = 0.0
					if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.SPAWN, "who": i})
				continue

			var x := px[i]
			var z := pz[i]
			var n := clampi(roundi(z + HZ), 0, NZ - 1) * NX + clampi(roundi(x + HX), 0, NX - 1)
			var depth := isl.bog[n]
			var cause := 0
			var mul := 1.0
			var tall := sp.tall
			var out := live != null and beat >= 0 and (x - isl.nest.x) * (x - isl.nest.x) + (z - isl.nest.y) * (z - isl.nest.y) > 12.0
			var great := out and beat == Live.Kind.GUST and not held      # held down, the great gust goes over them
			if held:
				tall *= t.held_tall
				tall_wind = tall * 0.6
			else: tall_wind = sp.tall * 0.6

			# --- wind ---
			var push := 0.0
			var ex0 := isl.gale[n]
			var blown := maxf(blow, 0.8) if ex0 > 1.05 else blow # some places never stop blowing
			if great: blown = t.great_wind
			if blown > 0.02 or warn:
				var ex := maxf(ex0, 1.0) if great else ex0
				if ex > 0.05:
					var ln := isl.lee[n] - tall_wind
					if ln > 0.0: ex *= maxf(0.0, 1.0 - ln * 2.0)
					var g := girth[i]
					var sail := sp.sail * g * g
					var hold := sp.hold * g * g * g
					if senses and ex > 0.1:
						# feels it coming: gets down and waits when standing would not hold
						if (warn or great) and ex0 <= 1.05 and t.wind_k * ex * sail > hold * 0.9:
							if st != DUCK:
								st = DUCK
								if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.DUCK, "who": i})
							sail *= sp.duck
						elif st == DUCK: st = WALK
					if held: sail *= t.held_sail if st != DUCK or not senses else 1.0
					push = t.wind_k * blown * ex * sail - hold
				elif st == DUCK: st = WALK
			elif st == DUCK: st = WALK
			if push > 0.0:
				if st != TUMBLE:
					st = TUMBLE
					if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.TUMBLE, "who": i})
				hp[i] -= t.tumble_dmg * minf(push, 1.2) * sp.vuln * DT
				last_hit[i] = RunRecord.Cause.KNOCKS
				struck[i] = 1 if great else 0
				if hp[i] <= 0.0: cause = RunRecord.Cause.KNOCKS
				wait[i] = t.get_up
			elif st == TUMBLE:
				# flat on its back for a moment
				wait[i] -= DT
				if wait[i] <= 0.0:
					st = WALK
					if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.SETTLE, "who": i})

			if held and st != TUMBLE: st = DUCK

			# --- stalker heat ---
			var lit := 0.0
			if out and beat == Live.Kind.GLARE and not held and isl.hide[n] < tall:
				# its eye is wide open: whatever moves in sight of it burns
				lit = 1.0
				hp[i] -= (t.glare_heat + (0.35 * sp.part[0])) * sp.vuln * DT
				struck[i] = 1
				if hp[i] <= 0.0 and cause == 0: cause = RunRecord.Cause.GAZE
			elif isl.watcher and isl.hide[n] < tall:
				var off := absf(wrapf(atan2(z - isl.stalker.y, x - isl.stalker.x) - face, -PI, PI))
				if off < t.gaze_half:
					lit = 1.0
					var heat := t.heat_plain
					if held: heat *= t.held_heat
					elif sees:
						heat = t.heat_plain + (t.heat_eyes - t.heat_plain) * sp.part[0]
						if locked < 0:
							locked = i
							lock_t = 0.0
							if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.LOCK, "who": i})
						if locked == i: heat += t.heat_lock * sp.part[0]
					hp[i] -= heat * sp.vuln * DT
					if not held: struck[i] = 0
					if hp[i] <= 0.0 and cause == 0: cause = RunRecord.Cause.GAZE
			shine[i] = lit

			# --- bog ---
			if depth > 0.02:
				mul = sp.bog_speed
				if bogged[i] == 0:
					bogged[i] = 1
					if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.BOG_IN, "who": i})
				sink[i] += sp.sink_rate * (0.35 + 0.65 * depth) * DT
				if out and beat == Live.Kind.SWELL and not held:
					sink[i] += t.swell_sink * (1.0 - 0.6 * sp.part[3]) * DT
					struck[i] = 1
				if sink[i] >= 1.0 and cause == 0: cause = RunRecord.Cause.BOG
			else:
				if bogged[i] == 1:
					bogged[i] = 0
					if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.BOG_OUT, "who": i})
				if sink[i] > 0.0: sink[i] = maxf(0.0, sink[i] - 0.5 * DT)
				elif isl.water > 0.0 and beat != Live.Kind.GLARE and not great and hp[i] >= 1.0: struck[i] = 0

			# --- where to ---
			if called[i] == 1:
				var cd := (x - call_at.x) * (x - call_at.x) + (z - call_at.y) * (z - call_at.y)
				if cd < 1.0: there = true
				if cd < (5.8 if there else 1.0): called[i] = 0      # been there: on to the piece
			var way := call_flow if called[i] == 1 else flow
			var dx := way.fx[n]
			var dz := way.fz[n]
			var tg := snack[i]
			if st == EAT:
				wait[i] -= DT
				if wait[i] <= 0.0: st = WALK
			elif (tick + i) % 5 == 0 and en[i] < sp.energy * 0.72:
				# look for a bite
				var reach := sp.sight
				var best := reach
				tg = -1
				var here := way.dist[n]
				for k in portions.size():
					if portions[k] <= 0: continue
					var f := isl.food[k]
					var fd := absf(f.x - x) + absf(f.y - z)
					if fd < best * 1.35:
						fd = sqrt((f.x - x) * (f.x - x) + (f.y - z) * (f.y - z))
						if fd < best and way.dist[isl.node_at(f.x, f.y)] < here + 24:
							best = fd
							tg = k
				snack[i] = tg
			if tg >= 0 and st == WALK:
				var f := isl.food[tg]
				var fx := f.x - x
				var fz := f.y - z
				var fd := sqrt(fx * fx + fz * fz)
				if portions[tg] <= 0:
					snack[i] = -1
				elif fd < 0.8:
					portions[tg] -= 1
					en[i] = minf(maxf(sp.energy, en[i]), en[i] + t.food_gain)
					snack[i] = -1
					st = EAT
					wait[i] = 0.7
					if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.EAT, "who": i, "spot": tg, "left": portions[tg]})
				else:
					dx = fx / fd
					dz = fz / fd

			# --- move ---
			var tx := 0.0
			var tz := 0.0
			if st == TUMBLE:
				var v := clampf(t.tumble_v * push, 0.0, 7.5)
				vx[i] = lerpf(vx[i], wdx * v, 0.5)
				vz[i] = lerpf(vz[i], wdz * v, 0.5)
			elif st == WALK:
				# everyone wavers a little; the blind waver a lot
				var a := wander * sin(now * 0.55 + ph[i]) + wander * 0.5 * sin(now * 1.31 + ph[i] * 2.7)
				var ca := cos(a)
				var sa := sin(a)
				var ex := dx * ca - dz * sa
				var ez := dx * sa + dz * ca
				# personal space
				for k in H:
					if k == i or state[k] == HOME or state[k] == DEAD: continue
					var ox := x - px[k]
					if ox > 0.9 or ox < -0.9: continue
					var oz := z - pz[k]
					if oz > 0.9 or oz < -0.9: continue
					var od := ox * ox + oz * oz
					if od < 0.81 and od > 0.0001:
						od = sqrt(od)
						var w := (0.9 - od) * 1.1 / od
						ex += ox * w
						ez += oz * w
				var el := sqrt(ex * ex + ez * ez)
				if el > 0.001:
					ex /= el
					ez /= el
				var grade := isl.gx[n] * ex + isl.gz[n] * ez
				if grade > sp.climb:
					# too steep: feel along the foot of it, slipping back a little
					var st_n := isl.steep[n]
					var ax := -isl.gz[n] / st_n
					var az := isl.gx[n] / st_n
					var along := ex * ax + ez * az
					ex = ax * along - isl.gx[n] / st_n * 0.3
					ez = az * along - isl.gz[n] / st_n * 0.3
					mul *= 0.7
				elif grade > 0.0: mul *= maxf(1.0 - grade / sp.climb, 0.12)
				elif not legs: mul *= 1.0 + minf(-grade, 1.0) * 0.35
				var v := sp.speed * pace[i] * mul
				vx[i] = lerpf(vx[i], ex * v, 0.35)
				vz[i] = lerpf(vz[i], ez * v, 0.35)
			else:
				vx[i] *= 0.5
				vz[i] *= 0.5
			x += vx[i] * DT
			z += vz[i] * DT
			var m := clampi(roundi(z + HZ), 0, NZ - 1) * NX + clampi(roundi(x + HX), 0, NX - 1)
			if isl.land[m] == 0:
				if st == TUMBLE:
					if cause == 0: cause = RunRecord.Cause.EDGE
				else:
					x = px[i]
					z = pz[i]
			elif isl.rock[m] == 1 and st != TUMBLE:
				# slide round the boulder
				for b in isl.boulders:
					var bx := x - b.x
					var bz := z - b.y
					var bd := sqrt(bx * bx + bz * bz)
					if bd < b.z + 0.35 and bd > 0.001:
						x = b.x + bx / bd * (b.z + 0.35)
						z = b.y + bz / bd * (b.z + 0.35)
			px[i] = x
			pz[i] = z
			if absf(vx[i]) + absf(vz[i]) > 0.05: head[i] = atan2(vz[i], vx[i])

			# --- fossils: one creature is enough ---
			if rec.fossils < 3:
				for k in isl.fossils.size():
					if rec.fossils & (1 << k): continue
					var fo := isl.fossils[k]
					if absf(x - fo.x) < 1.2 and absf(z - fo.y) < 1.2:
						rec.fossils |= 1 << k
						if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.FOSSIL, "who": i, "spot": k})

			# --- a lump of clay: one of the fallen stands up again there ---
			if lumps_left > 0 and not fallen.is_empty():
				for k in live.lumps.size():
					if lump_gone[k] == 1 or fallen.is_empty(): continue
					var lu := live.lumps[k]
					if absf(x - lu.x) < 1.1 and absf(z - lu.y) < 1.1:
						lump_gone[k] = 1
						lumps_left -= 1
						var b: int = fallen.pop_back()
						rec.deaths[rec.fate[b]] -= 1
						if rec.beat_deaths > 0 and struck[b] == 1: rec.beat_deaths -= 1
						rec.fate[b] = 0
						px[b] = lu.x
						pz[b] = lu.y
						vx[b] = 0.0
						vz[b] = 0.0
						hp[b] = 0.8
						en[b] = sp.energy * 0.7
						sink[b] = 0.0
						bogged[b] = 0
						struck[b] = 0
						snack[b] = -1
						called[b] = called[i]
						state[b] = WALK
						alive += 1
						rec.back += 1
						if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.BACK, "who": b, "spot": k})

			# --- hunger ---
			en[i] -= upk * (t.held_upkeep if held else 1.0)
			if en[i] <= 0.0 and cause == 0: cause = RunRecord.Cause.HUNGER

			if cause > 0:
				st = DEAD
				alive -= 1
				rec.fate[i] = cause
				rec.deaths[cause] += 1
				if cause == RunRecord.Cause.HUNGER: struck[i] = 0
				if struck[i] == 1: rec.beat_deaths += 1
				fallen.append(i)
				rec.end_tick[i] = tick
				rec.end_pos[i] = Vector2(x, z)
				if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.DEAD, "who": i, "cause": cause, "beat": struck[i] == 1})
			elif (x - gx0) * (x - gx0) + (z - gz0) * (z - gz0) < arrive and target != isl.goal:
				st = REST
				resting += 1
				vx[i] = 0.0
				vz[i] = 0.0
				rec.end_tick[i] = tick
				rec.end_pos[i] = Vector2(x, z)
				if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.REST, "who": i})
			elif (x - gx0) * (x - gx0) + (z - gz0) * (z - gz0) < arrive:
				st = HOME
				alive -= 1
				rec.home += 1
				energy_sum += en[i]
				rec.end_tick[i] = tick
				rec.end_pos[i] = Vector2(x, z)
				if keep: rec.events.append({"t": tick, "ev": RunRecord.Ev.HOME, "who": i})
			state[i] = st

		if keep:
			for i in H:
				rec.frames.append(px[i])
				rec.frames.append(pz[i])
				rec.frames.append(head[i])
				rec.frames.append(float(state[i]))
				rec.frames.append(sink[i])
				rec.frames.append(hp[i])
				rec.frames.append(en[i])
				rec.frames.append(shine[i])
		tick += 1
	rec.ticks = tick
	rec.rest = resting
	if alive > resting:
		for i in H:
			if state[i] < HOME:
				rec.fate[i] = RunRecord.Cause.HUNGER
				rec.deaths[RunRecord.Cause.HUNGER] += 1
				rec.end_tick[i] = tick
				rec.end_pos[i] = Vector2(px[i], pz[i])
	if rec.home > 0: rec.energy_left = energy_sum / rec.home
	return rec


## The way to a place for this species. A Live keeps the ways it has worked out: orders come again and again for the same herd.
static func _way(isl: Island, sp: Species, t: Tuning, to: Vector2, live: Live) -> Flow:
	if live == null: return Flow.make(isl, sp, t, to)
	var n := isl.node_at(to.x, to.y)
	if not live.flows.has(n): live.flows[n] = Flow.make(isl, sp, t, to)
	return live.flows[n]
