class_name RunView
extends Node3D
## Plays one RunRecord back: the herd comes out of the nest, walks, and the land rises where they see.
## It decides nothing. Deaths explain themselves on the animal: the part that doomed it shines and a small picture rises.

signal first_death(cause: int, who: int)
signal died(cause: int, who: int)
signal finished
signal lifted
signal fossil_found(who: int)           # a creature reached the fossil of this island and it was not dug up yet

const HERD_SCALE := 0.9
const WARM := Color("FFC36B")
const TICKS_PER_SECOND := 10.0 * 1.6        # playback is a little faster than the sum
const DIE_TIME := 1.25
const SLOT_GAP := 1.45
const DASH := 0.17
const GAP := 0.12

var rig: CameraRig
var hud: Hud
var isl: Island
var rec: RunRecord
var island_view: IslandView
var looks: Looks
var build: Build
var kit: SpeciesKit
var why_getter := Callable()             # () -> Explain, blocks until it is ready
var animals: Array[CreatureView] = []
var speed_mult := 1
var tick_f := 0.0
var playing := false
var done := false
var follow := true
var reduced_motion := false
var fossil: FossilView                   # the fossil that can still be dug up here, or null (Main sets it before play)

var _spawn := PackedInt32Array()
var _dead_t := PackedFloat32Array()
var _cause := PackedInt32Array()
var _shine_gene := PackedInt32Array()
var _prev := PackedVector2Array()
var _head := PackedFloat32Array()
var _appear := PackedFloat32Array()
var _gone := PackedByteArray()
var _ev_i := 0
var _slow := 0.0
var _slow_cause := {}
var _reveal_t := 0.0
var _cam_t := 0.0
var _near_stalker := false
var _beat := PackedInt32Array()          # last footfall counted, per animal
var _clock := 0.0
var _end_hold := 0.0
var _lift_at := -1
var _lift_t := -1.0
var _goal_node: Node3D
var _goal_y := 0.0
var _alive := 14
var _homed := 0
var _outline_mesh: ArrayMesh
var _outline_mm: MultiMeshInstance3D
var _fallen: Array[Dictionary] = []
var _outline_yaw := 0.0
var _all_outlines: Array[MultiMeshInstance3D] = []
var _gale_rng := RandomNumberGenerator.new()
var _slots: Array[Vector2] = []
var _slot_of := PackedInt32Array()
var _slot_taken := PackedByteArray()
var _home_t := PackedFloat32Array()
var _off := PackedVector2Array()
var _probe: Camera3D
var _look_up := 0.0                      # the whistle: every living animal looks at the camera for this long
var _dig_who := -1                       # the one that found the fossil looks at it for a moment
var _dig_t := 0.0


# ---------------------------------------------------------------------------------------------- start and stop

func play(p_isl: Island, p_rec: RunRecord, p_view: IslandView, p_looks: Looks, p_build: Build) -> void:
	stop()
	isl = p_isl
	rec = p_rec
	island_view = p_view
	looks = p_looks
	build = p_build
	kit = SpeciesKit.new(build, looks, 4, true)
	tick_f = 0.0
	done = false
	follow = true
	_ev_i = 0
	_slow = 0.0
	_slow_cause = {}
	_reveal_t = 0.0
	_cam_t = 0.0
	_near_stalker = false
	_end_hold = 0.0
	_dig_who = -1
	_dig_t = 0.0
	_lift_at = rec.lifted_at()
	_lift_t = -1.0
	_alive = Tuning.HERD
	_homed = 0
	_spawn.resize(Tuning.HERD)
	_spawn.fill(1 << 30)
	_dead_t.resize(Tuning.HERD)
	_dead_t.fill(-1.0)
	_cause.resize(Tuning.HERD)
	_shine_gene.resize(Tuning.HERD)
	_shine_gene.fill(-2)
	_prev.resize(Tuning.HERD)
	_head.resize(Tuning.HERD)
	_beat.resize(Tuning.HERD)
	_appear.resize(Tuning.HERD)
	_appear.fill(-1.0)
	_gone.resize(Tuning.HERD)
	_gone.fill(0)
	for e in rec.events:
		if int(e.ev) == RunRecord.Ev.SPAWN:
			_spawn[int(e.who)] = int(e.t)
	for i in Tuning.HERD:
		var v := CreatureView.new()
		add_child(v)
		v.setup(build, looks, CreatureView.Detail.HERD, kit)
		v.scale = Vector3.ONE * HERD_SCALE
		v.visible = false
		var f := _frame(0, i)
		_prev[i] = Vector2(f[0], f[1])
		_head[i] = f[2]
		animals.append(v)
	_goal_node = island_view.get_node_or_null("Goal") as Node3D
	if _goal_node:
		_goal_y = _goal_node.position.y
	_make_outline()
	_make_slots()
	_outline_yaw = rig.yaw
	playing = true
	if hud:
		hud.running = true
		hud.left = Tuning.HERD
		hud.home = 0
		hud.speed = speed_mult
		hud.hint = ""
	frame_island(1.2)


func stop() -> void:
	playing = false
	for a in animals:
		a.queue_free()
	animals.clear()
	if hud:
		hud.running = false
		hud.popups.clear()
	if _goal_node and is_instance_valid(_goal_node):
		_goal_node.position.y = _goal_y
	_goal_node = null
	_outline_mm = null
	if _probe:
		_probe.queue_free()
		_probe = null


func clear_outlines() -> void:
	for m in _all_outlines:
		if is_instance_valid(m):
			m.queue_free()
	_all_outlines.clear()
	_fallen.clear()


func frame_island(time := 1.2) -> void:
	rig.frame(Vector3(0, 0.2, 0), 40.0, island_view.best_yaw(), 36.0, time)


func _frame(k: int, i: int) -> PackedFloat32Array:
	var base := (clampi(k, 0, maxi(rec.ticks - 1, 0)) * Tuning.HERD + i) * RunRecord.STRIDE
	return rec.frames.slice(base, base + RunRecord.STRIDE)


func cycle_speed() -> void:
	speed_mult = 4 if speed_mult == 1 else 1
	if hud:
		hud.speed = speed_mult


# ---------------------------------------------------------------------------------------------- the frame

func _unhandled_input(ev: InputEvent) -> void:
	if not playing:
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		follow = false
	elif ev is InputEventMouseMotion and (ev as InputEventMouseMotion).button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		follow = false
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_SPACE and not done:      # on the result Space is the result's key, not the speed's
		cycle_speed()


func advance(dt: float) -> void:
	if not playing or rec == null:
		return
	_clock += dt
	_look_up = maxf(_look_up - dt, 0.0)
	_dig_t = maxf(_dig_t - dt, 0.0)
	var slow := 1.0
	if _slow > 0.0:
		_slow -= dt
		slow = 0.35
	var step := dt * TICKS_PER_SECOND * float(speed_mult) * slow
	var last := float(rec.ticks - 1)
	if tick_f < last:
		tick_f = minf(tick_f + step, last)
	var k := clampi(int(tick_f), 0, maxi(rec.ticks - 1, 0))
	var fr := tick_f - float(k)

	# events up to now
	while _ev_i < rec.events.size() and int(rec.events[_ev_i].t) <= k:
		_event(rec.events[_ev_i])
		_ev_i += 1

	# the island: wind and the stalker's gaze
	if k < rec.wind_now.size():
		island_view.set_wind(rec.wind_now[k])
	if k * 3 + 2 < rec.gaze.size():
		island_view.set_gaze(rec.gaze[k * 3], rec.gaze[k * 3 + 1] >= 0.0)

	var wd := isl.wind_dir
	var wind_axis := Vector3(-wd.y, 0.0, wd.x)
	var sim_dt := dt * float(speed_mult) * slow
	var centre := Vector3.ZERO
	var live := 0
	_reveal_t -= dt
	var do_reveal := _reveal_t <= 0.0
	if do_reveal:
		_reveal_t = 0.2
	_spread_walkers(k, fr, dt)
	var eyes := rec.mask & Species.EYES != 0
	var ants := rec.mask & Species.ANTENNAE != 0
	_alive = 0
	for i in animals.size():
		var a := animals[i]
		if _gone[i] == 1:
			continue
		if tick_f < float(_spawn[i]):
			continue
		var f0 := _frame(k, i)
		var f1 := _frame(mini(k + 1, rec.ticks - 1), i)
		var pos := Vector2(lerpf(f0[0], f1[0], fr), lerpf(f0[1], f1[1], fr))
		var st := int(f0[3])
		pos += _off[i]
		var at_piece := false
		if st == RunRecord.State.HOME and _dead_t[i] < 0.0 and not _slots.is_empty():
			pos = _gather(i, pos, dt)
			at_piece = true
		if not a.visible:
			a.visible = true
			_appear[i] = 0.0
		if _appear[i] >= 0.0:
			_appear[i] += dt
			var u := clampf(_appear[i] / 0.4, 0.0, 1.0)
			var pop := u + 0.18 * sin(u * PI) if not reduced_motion else u
			a.scale = Vector3.ONE * HERD_SCALE * maxf(pop, 0.02)
			if u >= 1.0:
				_appear[i] = -1.0
		# heading
		var want := f0[2]
		var turn := 6.0 * maxf(sim_dt, 0.0001)
		_head[i] = rotate_toward(_head[i], want, turn) if absf(angle_difference(_head[i], want)) > 0.0 else want
		if at_piece:
			var dd := isl.goal - pos
			var face := -atan2(-dd.x, -dd.y) - PI * 0.5
			_head[i] = lerp_angle(_head[i], face, 1.0 - exp(-maxf(dt, 0.0001) * 7.0))
		var moved_w := pos.distance_to(_prev[i])
		_prev[i] = pos
		var gy := island_view.ground(pos)
		var wpos := Vector3(pos.x, gy, pos.y)
		a.position = wpos
		if at_piece and _lift_t >= 0.0 and _home_t[i] >= 1.0:
			a.position.y += 0.09 * absf(sin(_clock * 6.0 + float(i) * 1.7)) * clampf(_lift_t, 0.0, 1.0)
		a.rotation.y = -_head[i] - PI * 0.5
		var pose_state := RunRecord.State.WALK
		var dead := _dead_t[i] >= 0.0
		var sink := f0[4]
		var death := {}
		var moved_b := moved_w / HERD_SCALE
		match st:
			RunRecord.State.DUCK, RunRecord.State.TUMBLE, RunRecord.State.EAT:
				pose_state = st
			RunRecord.State.HOME, RunRecord.State.REST, RunRecord.State.WAIT:
				pose_state = RunRecord.State.WAIT
				moved_b = 0.0
		if at_piece and _home_t[i] < 1.0 and not dead:
			pose_state = RunRecord.State.WALK
			moved_b = moved_w / HERD_SCALE
		if dead:
			_dead_t[i] += dt * float(speed_mult) * (slow if slow < 1.0 else 1.0)
			var t := _dead_t[i]
			pose_state = RunRecord.State.DEAD
			death = {"cause": _cause[i], "t": t}
			moved_b = 0.0
			if _cause[i] == RunRecord.Cause.EDGE:
				var q := minf(t, DIE_TIME)
				a.position += Vector3(wd.x, 0.0, wd.y) * (q * 3.0) + Vector3(0, -4.9 * q * q, 0)
				a.rotation.y += q * 5.0
			elif _cause[i] == RunRecord.Cause.BOG:
				sink = maxf(sink, minf(t / 1.0, 1.0))
			_shine(i, t)
			if t >= DIE_TIME and _gone[i] == 0:
				_gone[i] = 1
				a.visible = false
				_add_fallen(i, a)
				continue
		else:
			if st != RunRecord.State.HOME and st != RunRecord.State.DEAD:
				live += 1
				centre += wpos
			_alive += 1
			if st == RunRecord.State.HOME:
				_alive -= 1
		var wnow := rec.wind_now[k] if k < rec.wind_now.size() else 0.0
		if _look_up > 0.0 and not dead:
			a.look_at_point(rig.camera.global_position)
		elif _dig_t > 0.0 and i == _dig_who and not dead and is_instance_valid(fossil):
			a.look_at_point(fossil.body.global_position + Vector3(0, 0.4, 0))
		a.pose({"dt": maxf(dt, 0.001), "time": _clock, "moved": moved_b, "speed": moved_b / maxf(dt, 0.001), "state": pose_state, "sink": sink, "wind": wnow,
			"ground": Callable(island_view, "ground"), "axis": (a.global_transform.basis.inverse() * wind_axis).normalized(), "death": death})
		if not dead and moved_b > 0.0 and rec.mask & Species.LEGS != 0 and pose_state == RunRecord.State.WALK:
			var beat := int(a.phase * 2.0)
			if beat != _beat[i]:
				_beat[i] = beat
				Sfx.play_varied("sfx_step", -14.0)       # Sfx keeps it to six a second for the whole herd
		if do_reveal and not dead and st != RunRecord.State.WAIT:
			island_view.reveal(pos, 7.0 if eyes else 1.8)
			if ants:
				_antenna_reveal(pos)
	if hud:
		hud.left = Tuning.HERD - _dead_count()
		hud.home = _homed
		hud.speed = speed_mult

	# the piece is lifted by seven
	if _lift_at >= 0 and k >= _lift_at and _lift_t < 0.0:
		_lift_t = 0.0
		_cam_t = 0.0
		lifted.emit()
	if _lift_t >= 0.0 and _goal_node:
		_lift_t += dt
		var u := clampf(_lift_t / 1.0, 0.0, 1.0)
		_goal_node.position.y = _goal_y + 0.6 * u * u * (3.0 - 2.0 * u) + 0.05 * sin(_clock * 6.0) * u

	# the camera follows the living
	_cam_t -= dt
	if follow and _lift_t >= 0.0:
		# the moment they came for: stay with the piece and the crowd round it
		if _cam_t <= 0.0:
			_cam_t = 99.0
			rig.frame(Vector3(isl.goal.x, _goal_y + 0.4, isl.goal.y), 23.0, island_view.best_yaw(), 32.0, 1.0)
	elif follow and live > 0 and _cam_t <= 0.0:
		_cam_t = 0.45
		centre /= float(live)
		var spread := 0.0
		for i in animals.size():
			if _gone[i] == 0 and animals[i].visible and _dead_t[i] < 0.0:
				spread = maxf(spread, animals[i].position.distance_to(centre))
		if not _frame_with_stalker():
			rig.frame(centre + Vector3(0, 0.3, 0), clampf(spread * 2.6 + 12.0, 20.0, 36.0), island_view.best_yaw(), 34.0, 0.9)

	# the end
	if tick_f >= last:
		var pending := false
		for i in animals.size():
			if _dead_t[i] >= 0.0 and _gone[i] == 0:
				pending = true
		if not pending and not done:
			_end_hold += dt
			if _end_hold > (0.4 if reduced_motion else 1.6) or speed_mult > 1:
				_finish()


## Near the stalker the camera takes in its eye as well as the herd, so the player sees who is looking at whom.
func _frame_with_stalker() -> bool:
	if not isl.watcher:
		return false
	var pts := PackedVector3Array()
	var nearest := INF
	for i in animals.size():
		if _gone[i] == 0 and animals[i].visible and _dead_t[i] < 0.0:
			var p := animals[i].position
			pts.append(p)
			nearest = minf(nearest, Vector2(p.x, p.z).distance_to(isl.stalker))
	_near_stalker = nearest < Island.GAZE_RANGE + (4.0 if _near_stalker else 1.0)
	if not _near_stalker or pts.is_empty():
		return false
	var foot := Vector3(isl.stalker.x, island_view.ground(isl.stalker), isl.stalker.y)
	pts.append(foot)
	pts.append(foot + Vector3(0, IslandStalker.EYE.y + IslandStalker.EYE_R * 1.8, 0))
	var yaw := deg_to_rad(island_view.best_yaw())
	var pitch := deg_to_rad(34.0)
	var side := Vector3(cos(yaw), 0.0, -sin(yaw))
	var toward := Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
	var up := toward.cross(side)
	var lo := Vector2(INF, INF)
	var hi := -lo
	var depth := 0.0
	for p in pts:
		var q := Vector2(p.dot(side), p.dot(up))
		lo = lo.min(q)
		hi = hi.max(q)
		depth += p.dot(toward) / pts.size()
	var mid := (lo + hi) * 0.5
	var span := hi - lo
	rig.frame(side * mid.x + up * mid.y + toward * depth, clampf(maxf(span.x, span.y * 16.0 / 9.0) * 1.3 + 4.0, 22.0, 50.0), island_view.best_yaw(), 34.0, 0.9)
	return true


# ---------------------------------------------------------------------------------------------- the piece, and the herd round it

## Places for the survivors on rings round the piece's dashed outline (0.9 m outside it, then 2 m and 3.1 m if the first ring is
## full or runs off the island), only on dry land, never closer than SLOT_GAP to each other, so bodies never meet.
func _make_slots() -> void:
	_slots.clear()
	var n := clampi(rec.home, 0, Tuning.HERD)
	_slot_of.resize(Tuning.HERD)
	_slot_of.fill(-1)
	_slot_taken.resize(maxi(n, 1))
	_slot_taken.fill(0)
	_home_t.resize(Tuning.HERD)
	_home_t.fill(0.0)
	_off.resize(Tuning.HERD)
	_off.fill(Vector2.ZERO)
	if n == 0:
		return
	var yaw := island_view._view_yaw
	var c := cos(yaw)
	var sn := sin(yaw)
	var toward := Vector2(sin(deg_to_rad(island_view.best_yaw())), cos(deg_to_rad(island_view.best_yaw())))
	for off in [0.55, 1.85, 3.15, 4.45]:
		var ring := PackedVector2Array()
		for deg in 360:
			var d := Vector2.from_angle(deg_to_rad(deg))
			var r := 9.0
			while r > 0.5 and IslandView._plan(d * r) > off:
				r -= 0.04
			var l := d * (r + 0.04)
			ring.append(isl.goal + Vector2(l.x * c + l.y * sn, -l.x * sn + l.y * c))
		# start on the side facing the camera, so the near half fills first
		var start := 0
		var best := -9.0
		for i in ring.size():
			var sc := (ring[i] - isl.goal).normalized().dot(toward)
			if sc > best:
				best = sc
				start = i
		var cands: Array[Vector2] = []
		var carry := 0.0
		for j in ring.size():
			var a := ring[(start + j) % ring.size()]
			var b := ring[(start + j + 1) % ring.size()]
			var seg := a.distance_to(b)
			var t := carry
			while t < seg:
				cands.append(a.lerp(b, t / maxf(seg, 0.0001)))
				t += 0.2
			carry = t - seg
		for q in cands:
			if _slots.size() >= n:
				break
			if not _dry(q):
				continue
			var free := true
			for o in _slots:
				if o.distance_to(q) < SLOT_GAP:
					free = false
					break
			if free:
				_slots.append(q)
		if _slots.size() >= n:
			break


func _dry(p: Vector2) -> bool:
	var cx := roundi(p.x + Island.HX)
	var cz := roundi(p.y + Island.HZ)
	if cx < 1 or cz < 1 or cx >= Island.NX - 1 or cz >= Island.NZ - 1:
		return false
	var k := cz * Island.NX + cx
	return isl.land[k] == 1 and isl.coast[k] > 1.3 and isl.bog[k] < 0.02


## Where this homed animal is drawn: it walks from where it arrived to the free slot nearest to it, and then stays.
func _gather(i: int, pos: Vector2, dt: float) -> Vector2:
	if _slot_of[i] < 0:
		var best := -1
		var bd := 1e9
		for k in _slots.size():
			if _slot_taken[k] == 0 and _slots[k].distance_to(pos) < bd:
				bd = _slots[k].distance_to(pos)
				best = k
		if best < 0:
			return pos
		_slot_of[i] = best
		_slot_taken[best] = 1
	_home_t[i] = minf(_home_t[i] + dt / 1.1, 1.0)
	var u := _home_t[i]
	var e := u * u * (3.0 - 2.0 * u)
	return pos.lerp(_slots[_slot_of[i]], e)


## Walking animals that overlap heavily are drawn a little apart. Drawing only: the simulation never sees this.
func _spread_walkers(k: int, fr: float, dt: float) -> void:
	var live: Array[int] = []
	var at := PackedVector2Array()
	at.resize(animals.size())
	for i in animals.size():
		if _gone[i] == 1 or _dead_t[i] >= 0.0 or tick_f < float(_spawn[i]):
			_off[i] = _off[i].lerp(Vector2.ZERO, 0.3)
			continue
		var f0 := _frame(k, i)
		if int(f0[3]) == RunRecord.State.HOME:
			_off[i] = _off[i].lerp(Vector2.ZERO, 0.2)
			continue
		var f1 := _frame(mini(k + 1, rec.ticks - 1), i)
		at[i] = Vector2(lerpf(f0[0], f1[0], fr), lerpf(f0[1], f1[1], fr))
		live.append(i)
	var push := PackedVector2Array()
	push.resize(animals.size())
	var gap := 0.95
	for a in live.size():
		for b in range(a + 1, live.size()):
			var ia := live[a]
			var ib := live[b]
			var d := (at[ia] + _off[ia]) - (at[ib] + _off[ib])
			var len := d.length()
			if len < gap:
				var dir := d / len if len > 0.01 else Vector2.from_angle(float(ia * 7 + ib) * 2.399)
				var m := (gap - len) * 0.5
				push[ia] += dir * m
				push[ib] -= dir * m
	var ease := 1.0 - exp(-maxf(dt, 0.0001) * 5.0)
	for i in live:
		_off[i] = (_off[i] * 0.985 + push[i] * ease * 1.6).limit_length(0.9)


## Where the living animals are, island coordinates (for the natives, who turn to look).
func living_positions() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in animals.size():
		if _gone[i] == 0 and animals[i].visible and _dead_t[i] < 0.0:
			out.append(Vector2(animals[i].position.x, animals[i].position.z))
	return out


## The whistle was answered: play on from the same tick with a new record that is identical up to it. Only the tick is kept,
## never an index into the old frames; the event cursor is found again by tick.
func swap_record(new_rec: RunRecord) -> void:
	rec = new_rec
	_lift_at = rec.lifted_at()
	var k := clampi(int(tick_f), 0, maxi(rec.ticks - 1, 0))
	_ev_i = 0
	_homed = 0
	while _ev_i < rec.events.size() and int(rec.events[_ev_i].t) <= k:
		if int(rec.events[_ev_i].ev) == RunRecord.Ev.HOME:
			_homed += 1
		_ev_i += 1
	if hud:
		hud.home = _homed
	done = false
	_end_hold = 0.0


func is_lifted() -> bool:
	return _lift_t >= 0.0


func _dead_count() -> int:
	var n := 0
	for i in Tuning.HERD:
		if _dead_t[i] >= 0.0:
			n += 1
	return n


func _finish() -> void:
	done = true
	if follow:
		# the camera steps back until the whole island sits above the result text: the words stand on the empty studio, not on the clay
		var v := _fit_end(island_view.best_yaw() + 8.0, 31.0)
		rig.frame(v.centre, v.size, island_view.best_yaw() + 8.0, 31.0, 1.4)
	finished.emit()


## The tightest framing that shows the whole island, centred, above the lines of the result (y 850 of 1080).
func _fit_end(yaw_deg: float, pitch_deg: float) -> Dictionary:
	if _probe == null:
		_probe = Camera3D.new()
		_probe.fov = CameraRig.FOV
		_probe.keep_aspect = Camera3D.KEEP_HEIGHT
		_probe.current = false
		add_child(_probe)
	var pts: Array[Vector3] = []
	for z in range(0, Island.NZ, 2):
		for x in range(0, Island.NX, 2):
			var n := z * Island.NX + x
			if isl.land[n] == 1:
				pts.append(Vector3(x - Island.HX, -1.5, z - Island.HZ))
				pts.append(Vector3(x - Island.HX, isl.h[n] + 0.8, z - Island.HZ))
	pts.append(Vector3(isl.goal.x, _goal_y + 2.6, isl.goal.y))
	if isl.watcher:
		pts.append(Vector3(isl.stalker.x, island_view.ground(isl.stalker) + IslandStalker.EYE.y + 1.2, isl.stalker.y))
	var screen := rig.get_viewport().get_visible_rect().size
	var room := Rect2(screen.x * 0.05, screen.y * 0.09, screen.x * 0.90, screen.y * 0.70)
	var ty := deg_to_rad(yaw_deg)
	var tp := deg_to_rad(pitch_deg)
	var dir := Vector3(cos(tp) * sin(ty), sin(tp), cos(tp) * cos(ty))
	var centre := Vector3.ZERO
	var size := 40.0
	for sz in range(36, 92, 2):
		size = float(sz)
		var dist := rig.fit_distance(size)
		var per_px := 2.0 * dist * tan(deg_to_rad(CameraRig.FOV) * 0.5) / screen.y
		var box := Rect2()
		for _pass in 4:
			_probe.global_position = centre + dir * dist
			_probe.look_at(centre, Vector3.UP)
			box = Rect2(_probe.unproject_position(pts[0]), Vector2.ZERO)
			for q in pts:
				box = box.expand(_probe.unproject_position(q))
			var off := box.get_center() - room.get_center()
			if off.length() < 2.0:
				break
			centre += _probe.global_transform.basis.x * off.x * per_px - _probe.global_transform.basis.y * off.y * per_px
		if box.size.x <= room.size.x and box.size.y <= room.size.y:
			break
	return {"centre": centre, "size": size}


func _antenna_reveal(pos: Vector2) -> void:
	for k in 4:
		var p := pos + Vector2.from_angle(k * TAU / 4.0 + _clock * 0.3) * 6.0
		var n := clampi(roundi(p.y + Island.HZ), 0, Island.NZ - 1) * Island.NX + clampi(roundi(p.x + Island.HX), 0, Island.NX - 1)
		if isl.land[n] == 1 and isl.gale[n] > 0.6:
			island_view.reveal(p, 1.5)


# ---------------------------------------------------------------------------------------------- events

func _event(e: Dictionary) -> void:
	match int(e.ev):
		RunRecord.Ev.GUST:
			Sfx.play("sfx_gust", 1.0, -8.0)
		RunRecord.Ev.LOCK:
			Sfx.play("sfx_lock", 1.0, -8.0)
		RunRecord.Ev.BOG_IN:
			Sfx.play("sfx_glug", randf_range(0.9, 1.1), -10.0)
		RunRecord.Ev.HOME:
			_homed += 1
			Sfx.play("sfx_home", 1.0, -7.0 if _homed == Campaign.HEAVY else -16.0)
		RunRecord.Ev.WHISTLE:
			Sfx.play("sfx_chirp", 1.6, -12.0)
			get_tree().create_timer(0.16).timeout.connect(func() -> void: Sfx.play("sfx_chirp", 1.6, -12.0))
			_look_up = 0.4
		RunRecord.Ev.FOSSIL:
			if int(e.get("spot", -1)) == 0 and is_instance_valid(fossil) and not fossil.dug:
				_dig(int(e.who))
		RunRecord.Ev.SPAWN:
			if int(e.who) % 3 == 0:
				Sfx.play("sfx_chirp", randf_range(0.85, 1.25), -12.0)
		RunRecord.Ev.DEAD:
			_die(int(e.who), int(e.cause))


## The finder looks at the fossil, the fossil comes up (see FossilView), the camera takes in both for a moment, then goes on.
func _dig(who: int) -> void:
	var a: CreatureView = animals[who] if who >= 0 and who < animals.size() else null
	fossil.dig(a, looks, reduced_motion)
	_dig_who = who
	_dig_t = FossilView.DIG_TIME
	if follow and not reduced_motion and a != null:
		var mid := (a.global_position + fossil.spot()) * 0.5
		rig.frame(mid + Vector3(0, 0.7, 0), 10.0, island_view.best_yaw(), 30.0, 0.7)
		_cam_t = FossilView.DIG_TIME + 0.2
	fossil_found.emit(who)


func _die(i: int, cause: int) -> void:
	_dead_t[i] = 0.0
	_cause[i] = cause
	Sfx.play("sfx_splat", randf_range(0.9, 1.1), -9.0)
	var why: Explain = why_getter.call() if why_getter.is_valid() else null
	var bit := int(why.culprit.get(cause, 0)) if why else 0
	_shine_gene[i] = ResultText.gene_index(bit) if bit != 0 else -1
	# an icon over it that rises and fades
	if hud and i < animals.size():
		var a := animals[i]
		var cam := rig.camera
		var wp := a.global_position + Vector3(0, 1.1, 0)
		if not cam.is_position_behind(wp):
			var kind: int = [0, Glyphs.WIND, Glyphs.WIND, Glyphs.DROP, 0, Glyphs.BERRY][cause]
			var sp := cam.unproject_position(wp)
			var crowded := false
			for q in hud.popups:
				if (q.pos as Vector2).distance_to(sp) < 70.0 and float(q.age) < 0.8:
					crowded = true
			if not crowded:
				hud.popups.append({"pos": sp, "kind": kind, "age": 0.0})
	died.emit(cause, i)
	if not _slow_cause.has(cause):
		_slow_cause[cause] = true
		if not reduced_motion:
			_slow = 0.9
		first_death.emit(cause, i)


func _shine(i: int, t: float) -> void:
	var a := animals[i]
	var amount := 0.9 * absf(sin(t * PI / 0.45)) if t < 0.9 else 0.0
	a.glow(_shine_gene[i], WARM, amount)


# ---------------------------------------------------------------------------------------------- the fallen

func _make_outline() -> void:
	var hull := _side_hull()
	_outline_mesh = _dash_mesh(hull)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _outline_mesh
	mm.instance_count = Tuning.HERD
	mm.visible_instance_count = 0
	_outline_mm = MultiMeshInstance3D.new()
	_outline_mm.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.17, 0.17, 0.18, 0.82)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_outline_mm.material_override = mat
	_outline_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outline_mm.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 20, 80))
	add_child(_outline_mm)
	_all_outlines.append(_outline_mm)
	_fallen.clear()


## The silhouette of the species from the side, standing on the ground, forward to the right. Metres, already scaled.
func _side_hull() -> PackedVector2Array:
	var pts := PackedVector2Array()
	var f := kit.field
	var h := kit.height
	for q: Vector3 in BodyField.icosphere(2)[0]:
		var p := f.skin(q)
		pts.append(Vector2(-p.z, p.y + h))
	for L in kit.legs:
		var a: Vector3 = L.ankle
		pts.append(Vector2(-a.z - 0.22, a.y + h - 0.05))
		pts.append(Vector2(-a.z + 0.22, a.y + h - 0.05))
		pts.append(Vector2(-a.z, a.y + h + 0.1))
	for E in kit.eyes:
		var p: Vector3 = E.pos
		pts.append(Vector2(-p.z + float(E.r), p.y + h + float(E.r)))
		pts.append(Vector2(-p.z - float(E.r), p.y + h))
	for A in kit.ants:
		var p: Vector3 = A.p2
		pts.append(Vector2(-p.z, p.y + h + 0.12))
	for F in kit.fins:
		var p: Vector3 = (F.at as Vector3) + (F.lay as Vector3) * 0.5
		pts.append(Vector2(-p.z, p.y + h))
	for t in kit.spikes:
		pts.append(Vector2(-t.origin.z, t.origin.y + h + 0.3))
	if rec.mask & Species.SHELL:
		var ax := looks.shell_axis
		var top := f.skin(ax, SpeciesKit.SHELL_LIFT + 0.08)
		pts.append(Vector2(-top.z, top.y + h))
	var hull := Geometry2D.convex_hull(pts)
	var out := PackedVector2Array()
	for p in hull:
		out.append(p * HERD_SCALE)
	return out


func _dash_mesh(hull: PackedVector2Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	var n := hull.size()
	var run := 0.0
	var half := 0.026
	var period := DASH + GAP
	for i in n:
		var a := hull[i]
		var b := hull[(i + 1) % n]
		var len := a.distance_to(b)
		if len < 0.001:
			continue
		var dir := (b - a) / len
		var nrm := Vector2(-dir.y, dir.x) * half
		var pos := 0.0
		while pos < len:
			var ph := fposmod(run + pos, period)
			if ph < DASH:
				var e := minf(len, pos + (DASH - ph))
				var p0 := a + dir * pos
				var p1 := a + dir * e
				var base := v.size()
				v.append(Vector3(p0.x - nrm.x, p0.y - nrm.y, 0.0))
				v.append(Vector3(p0.x + nrm.x, p0.y + nrm.y, 0.0))
				v.append(Vector3(p1.x + nrm.x, p1.y + nrm.y, 0.0))
				v.append(Vector3(p1.x - nrm.x, p1.y - nrm.y, 0.0))
				idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
				pos = maxf(e, pos + 0.002)
			else:
				pos += maxf(period - ph, 0.002)
		run += len
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _add_fallen(i: int, a: CreatureView) -> void:
	var e := rec.end_pos[i]
	var f := _frame(maxi(rec.end_tick[i] - 1, 0), i)
	var face := cos(f[2] + rig.yaw)
	_fallen.append({"pos": Vector3(e.x, island_view.ground(e), e.y), "flip": face < 0.0})
	_write_outlines()


func _write_outlines() -> void:
	if _outline_mm == null:
		return
	var mm := _outline_mm.multimesh
	var yaw := rig.yaw
	_outline_yaw = yaw
	mm.visible_instance_count = mini(_fallen.size(), mm.instance_count)
	for k in mini(_fallen.size(), mm.instance_count):
		var d: Dictionary = _fallen[k]
		var bs := Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(-1.0 if d.flip else 1.0, 1.0, 1.0))
		mm.set_instance_transform(k, Transform3D(bs, (d.pos as Vector3) + Vector3(0, 0.04, 0)))


func _process(_dt: float) -> void:
	if _outline_mm and not _fallen.is_empty() and absf(angle_difference(_outline_yaw, rig.yaw)) > 0.02:
		_write_outlines()
