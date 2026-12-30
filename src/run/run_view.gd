class_name RunView
extends Node3D
## Plays one RunRecord back: the herd comes out of the nest, walks, and the land rises where they see.
## It decides nothing. Deaths explain themselves on the animal: the part that doomed it shines and a small picture rises.

signal first_death(cause: int, who: int)
signal died(cause: int, who: int)
signal finished
signal came_back(who: int)               # a lump of clay brought one of the fallen back
signal lifted
signal gathered(loud: bool)               # one ball of clay has reached the nest (loud: it may make a sound)
signal fossil_found(who: int, spot: int) # a creature reached what lies at this spot (0 the part, 1 the old skin) and it was not dug up yet

const HERD_SCALE := 0.9
const WARM := Color("FFC36B")
const TICKS_PER_SECOND := 10.0 * 1.6        # playback is a little faster than the sum
const DIE_TIME := 1.25
const SKIP := 16
const SLOT_GAP := 1.45
const MOUND_R := 0.35                     # a drop of clay where one fell: 0.7 m across at herd scale, 0.11 high
const MOUND_H := 0.11
const MOUND_BULGE := 0.010                # the small swelling where it meets the ground
const MOUND_LIFT := 0.008
const MOUND_STAIN := 0.16                 # a stain is this much of the height of the drop
const BALL_R := 0.14                      # the ball of clay that goes home
const MOUND_RISE := 0.45                  # seconds from flat to full height
const MOUND_SINK := 0.05                  # the skirt goes this far under the ground, so a slope shows no gap
const MOUND_BOG := 0.55                   # a bog swallowed it: a lower mound
const PICK_PX := 28.0                     # how near (screen pixels) the cursor must be to a homed animal to choose it, at least
const NEAR_MIN := 7.0                     # metres across the screen when choosing: never nearer, never farther
const NEAR_MAX := 17.0
const RISE := 4.0                         # how much higher the carried piece goes then, so that it hides nobody
const HOP_TIME := 0.5                     # the hop of the one that was chosen
const BUILD_MS := 6.0                     # per frame, what the herd may spend on dressing the hatchlings that are not out yet

var rig: CameraRig
var hud: Hud
var isl: Island
var rec: RunRecord
var island_view: IslandView
var looks: Looks
var build: Build
var kit: SpeciesKit                      # the parent's: hatchling 0 wears it and the mounds and clay balls of the herd are made from its looks
var generation := 1                      # which generation this herd is (the hatchlings are varied from the parent by it)
var herd: Array[Dictionary] = []         # per animal: {looks: Looks, balls: Array (16 floats or empty)}; 0 is the parent exactly
var chosen := -1                         # the homed animal the player clicked on the result, or -1
var why_getter := Callable()             # () -> Explain, blocks until it is ready
var near := false                         # on the result: the camera stands close to those that got home, and a click chooses one

var animals: Array[CreatureView] = []
var speed_mult := 1
var skipping := false                    # the outcome is decided and the player asked for the end: the rest goes by at SKIP times the speed
var tick_f := 0.0
var playing := false
var done := false
var follow := true
var reduced_motion := false
var fossil: FossilView                   # the fossil that can still be dug up here, or null (Main sets it before play)
var old_skin: FossilView                 # the same for the second one
var _digging: FossilView                 # the one that comes up now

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
static var _mound_mesh: ArrayMesh
var _mound_mm: MultiMeshInstance3D
var _fallen: Array[Dictionary] = []         # every one that fell: {pos, mound (slot in the multimesh or -1 when it fell off), up, yaw, size, high, t}
var _all_mounds: Array[MultiMeshInstance3D] = []
var _rising := 0                            # mounds still rising
var gathering := false                      # the clay of the last run is on its way home
var _balls: Array[Dictionary] = []
var _sounds_left := 0
var _gale_rng := RandomNumberGenerator.new()
var _slots: Array[Vector2] = []
var _slots_done := true                    # the places are all found (they are found a little each frame, see _slots_step)
var _sr_i := 0
var _sr_deg := 0
var _sr_ring := PackedVector2Array()
var _slot_of := PackedInt32Array()
var _slot_taken := PackedByteArray()
var _home_t := PackedFloat32Array()
var _off := PackedVector2Array()
var _probe: Camera3D
var _lumps: Array[MeshInstance3D] = []   # the lumps of clay that lie about, null once taken
var _backs := 0                          # how many of them were used
var _beat_on := -1                       # the beat that is on now (its place in the list), for its sound
var _look_up := 0.0                      # the whistle: every living animal looks at the camera for this long
var _dig_who := -1                       # the one that found the fossil looks at it for a moment
var _dig_t := 0.0
var _built := PackedByteArray()          # per animal: its body is made (it is made when it hatches, or a little earlier)
var _order := PackedInt32Array()         # animals in the order they hatch
var _next_build := 0
var _kits: Array = []                    # per animal: the kit that is made but not yet worn by a body
var _hover := -1                         # the homed animal under the cursor on the result
var _hop := PackedFloat32Array()         # per animal: seconds since it was chosen, or -1
var _near_k := 0.0                        # 0 far, 1 near: the lifted piece rises out of the way
var _ring: AimRing                       # the dashed ring under the chosen one
var _warm := PackedFloat32Array()        # per animal: how warm it glows now, 0..1
var _base_y := PackedFloat32Array()      # per animal: where it stands, for the hop
var _home_ids: Array[int] = []           # the animals that got home, in the order of the herd


# ---------------------------------------------------------------------------------------------- start and stop

func play(p_isl: Island, p_rec: RunRecord, p_view: IslandView, p_looks: Looks, p_build: Build, p_balls: Array = [], p_generation := 1) -> void:
	end_gather()
	stop()
	isl = p_isl
	rec = p_rec
	island_view = p_view
	looks = p_looks
	build = p_build
	generation = p_generation
	chosen = -1
	near = false
	_near_k = 0.0
	_hover = -1
	kit = SpeciesKit.new(build, looks, 4, true)
	_dress(kit, p_balls)
	_hatch(p_balls)
	tick_f = 0.0
	done = false
	skipping = false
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
	_backs = 0
	_beat_on = -1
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
	_built.resize(Tuning.HERD)
	_built.fill(0)
	_kits.clear()
	_kits.resize(Tuning.HERD)
	_hop.resize(Tuning.HERD)
	_hop.fill(-1.0)
	_warm.resize(Tuning.HERD)
	_warm.fill(0.0)
	_base_y.resize(Tuning.HERD)
	_base_y.fill(0.0)
	_find_home()
	for i in Tuning.HERD:
		var v := CreatureView.new()               # the body is made later, one at a time, see _build_ahead
		add_child(v)
		v.scale = Vector3.ONE * HERD_SCALE
		v.visible = false
		var f := _frame(0, i)
		_prev[i] = Vector2(f[0], f[1])
		_head[i] = f[2]
		animals.append(v)
	_goal_node = island_view.get_node_or_null("Goal") as Node3D
	if _goal_node:
		_goal_y = _goal_node.position.y
	var by_spawn: Array = range(Tuning.HERD)
	by_spawn.sort_custom(func(a: int, b: int) -> bool: return _spawn[a] < _spawn[b] or (_spawn[a] == _spawn[b] and a < b))
	_order = PackedInt32Array(by_spawn)
	_next_build = 0
	_make_mounds()
	_make_lumps()
	_begin_slots()
	for i in _order:                           # the ones out at the very start are ready at once, the rest while it plays
		if _spawn[i] > 0:
			break
		_ensure_built(i)
	playing = true
	if hud:
		hud.running = true
		hud.left = Tuning.HERD
		hud.home = 0
		hud.speed = speed_mult
		hud.hint = ""
	frame_island(1.2)


func _find_home() -> void:
	_home_ids.clear()
	for i in Tuning.HERD:
		if int(rec.fate[i]) == 0:
			_home_ids.append(i)


## The balls of a moulded body onto a kit (16 floats; nothing to do for none).
func _dress(k: SpeciesKit, balls: Array) -> void:
	if balls.size() == 16:                   # the moulded body: the herd looks like the creature that was released
		var form: Array[Vector4] = []
		for i in 4:
			form.append(Vector4(balls[i * 4], balls[i * 4 + 1], balls[i * 4 + 2], balls[i * 4 + 3]))
		k.set_balls(form)
		k.layout()


## The looks and body of every hatchling: the first is the parent, the others are varied from it (Looks.vary), the same every time for this species and generation.
func _hatch(parent_balls: Array) -> void:
	herd.clear()
	var text := "%s:%d" % [looks.seed_text, generation]
	for i in Tuning.HERD:
		if i == 0:
			herd.append({"looks": looks, "balls": parent_balls})
		else:
			herd.append({"looks": looks.vary(text, i, build.mask), "balls": Looks.vary_balls(text, i, parent_balls, build.form)})


## The first half of a body: the kit of animal i, with its own materials (its own colours) and its own body.
func _kit_of(i: int) -> SpeciesKit:
	if i == 0:
		return kit
	if _kits[i] == null:
		var h: Dictionary = herd[i]
		var k := SpeciesKit.new(build, h.looks, 4, true)
		_dress(k, h.balls)
		_kits[i] = k
	return _kits[i]


## Make the body of animal i if it has none yet.
func _ensure_built(i: int) -> void:
	if i >= animals.size() or _built[i] == 1:
		return
	_built[i] = 1
	animals[i].setup(build, herd[i].looks, CreatureView.Detail.HERD, _kit_of(i))
	_kits[i] = null


## Make the bodies of the animals that hatch next, for as long as `budget_ms` allows (always at least one while any is left).
func _build_ahead(budget_ms: float) -> void:
	var t0 := Time.get_ticks_usec()
	var first := true
	while _next_build < _order.size():
		var i := _order[_next_build]
		if _built[i] == 1:
			_next_build += 1
			continue
		if not first and float(Time.get_ticks_usec() - t0) / 1000.0 >= budget_ms:
			break
		first = false
		if i > 0 and _kits[i] == null:
			_kit_of(i)                         # this frame the kit, the next the body
		else:
			_ensure_built(i)
			_next_build += 1


## Tests and pictures: every body is made now.
func build_all() -> void:
	for i in animals.size():
		_ensure_built(i)


func stop() -> void:
	playing = false
	_finish_mounds()
	for a in animals:
		a.queue_free()
	animals.clear()
	for l in _lumps:
		if l and is_instance_valid(l):
			l.queue_free()
	_lumps.clear()
	if island_view:
		island_view.set_beat(-1, 0.0)
	if hud:
		hud.running = false
		hud.beat = {}
		hud.show_skip = false
		hud.popups.clear()
	if _goal_node and is_instance_valid(_goal_node):
		_goal_node.position.y = _goal_y
	_goal_node = null
	if _ring:
		_ring.queue_free()
		_ring = null
	if _probe:
		_probe.queue_free()
		_probe = null


func clear_mounds() -> void:
	for b in _balls:
		if b.node != null and is_instance_valid(b.node):
			(b.node as Node).queue_free()
	_balls.clear()
	gathering = false
	for m in _all_mounds:
		if is_instance_valid(m):
			m.queue_free()
	_all_mounds.clear()
	_fallen.clear()
	_rising = 0
	_mound_mm = null


func frame_island(time := 1.2) -> void:
	rig.frame(Vector3(0, 0.2, 0), 40.0, island_view.best_yaw(), 36.0, time)


func _frame(k: int, i: int) -> PackedFloat32Array:
	var base := (clampi(k, 0, maxi(rec.ticks - 1, 0)) * Tuning.HERD + i) * RunRecord.STRIDE
	return rec.frames.slice(base, base + RunRecord.STRIDE)


func cycle_speed() -> void:
	speed_mult = 2 if speed_mult == 1 else 1
	if hud:
		hud.speed = speed_mult


## How many times faster than normal the playback goes now.
func rate() -> int:
	return SKIP if skipping else speed_mult


## Nothing that still happens can change whether the piece comes home: it is lifted, or fewer than seven are left, those counted that the clay could bring back.
func decided() -> bool:
	return playing and not done and (_lift_t >= 0.0 or Tuning.HERD - _dead_count() + _lumps.size() - _backs < Campaign.HEAVY)


## The player has seen enough. The rest still happens, only fast, so whatever is dug up or dies on the way counts as before.
func skip() -> bool:
	if skipping or not decided():
		return false
	skipping = true
	if hud:
		hud.show_skip = false
	return true


# ---------------------------------------------------------------------------------------------- the frame

func _unhandled_input(ev: InputEvent) -> void:
	if not playing:
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		follow = false
	elif ev is InputEventMouseMotion and (ev as InputEventMouseMotion).button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		follow = false
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_F and not done:
		cycle_speed()


func advance(dt: float) -> void:
	if not playing or rec == null:
		return
	_clock += dt
	_slots_step(BUILD_MS)
	_build_ahead(BUILD_MS)
	_grow_mounds(dt * float(rate()))
	for q in _lumps.size():
		if _lumps[q]:
			var at := rec.live.lumps[q]
			_lumps[q].position.y = island_view.ground(at) + 0.34 + (0.0 if reduced_motion else 0.09 * sin(_clock * 3.0 + q))
	_look_up = maxf(_look_up - dt, 0.0)
	_dig_t = maxf(_dig_t - dt, 0.0)
	var slow := 1.0
	if _slow > 0.0:
		_slow -= dt
		slow = 0.35 if not skipping else 1.0
	var step := dt * TICKS_PER_SECOND * float(rate()) * slow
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
	_beat_step(dt)
	if k * 3 + 2 < rec.gaze.size():
		island_view.set_gaze(rec.gaze[k * 3], rec.gaze[k * 3 + 1] >= 0.0)

	var wd := isl.wind_dir
	var wind_axis := Vector3(-wd.y, 0.0, wd.x)
	var sim_dt := dt * float(rate()) * slow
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
		_ensure_built(i)
		var f0 := _frame(k, i)
		var f1 := _frame(mini(k + 1, rec.ticks - 1), i)
		var pos := Vector2(lerpf(f0[0], f1[0], fr), lerpf(f0[1], f1[1], fr))
		var st := int(f0[3])
		if st == RunRecord.State.HOME and not _slots_done:
			_slots_step(1.0e9)                 # the first to get home: the places must be there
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
			_dead_t[i] += dt * float(rate()) * (slow if slow < 1.0 else 1.0)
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
		elif _dig_t > 0.0 and i == _dig_who and not dead and is_instance_valid(_digging):
			a.look_at_point(_digging.body.global_position + Vector3(0, 0.4, 0))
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
		hud.show_skip = decided() and not skipping
		hud.hungry = _hungry(k)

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
		_cam_t = 0.9
		centre /= float(live)
		var spread := 0.0
		for i in animals.size():
			if _gone[i] == 0 and animals[i].visible and _dead_t[i] < 0.0:
				spread = maxf(spread, animals[i].position.distance_to(centre))
		if not _frame_with_stalker():
			var ahead := Vector3(isl.goal.x, 0.0, isl.goal.y) - centre
			ahead.y = 0.0
			centre += ahead.limit_length(3.5)            # the player leads them: more of what lies before them than behind
			rig.frame(centre + Vector3(0, 0.3, 0), clampf(spread * 2.6 + 16.0, 27.0, 40.0), island_view.best_yaw(), 34.0, 1.8)

	# the end
	if tick_f >= last:
		var pending := false
		for i in animals.size():
			if _dead_t[i] >= 0.0 and _gone[i] == 0:
				pending = true
		if not pending and not done:
			_end_hold += dt
			if _end_hold > (0.4 if reduced_motion else 1.6) or rate() > 1:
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
	rig.frame(side * mid.x + up * mid.y + toward * depth, clampf(maxf(span.x, span.y * 16.0 / 9.0) * 1.3 + 4.0, 27.0, 50.0), island_view.best_yaw(), 34.0, 1.8)
	return true


# ---------------------------------------------------------------------------------------------- the piece, and the herd round it

## Places for the survivors on rings round the piece's dashed outline (0.9 m outside it, then 2 m and 3.1 m if the first ring is
## full or runs off the island), only on dry land, never closer than SLOT_GAP to each other, so bodies never meet.
func _make_slots() -> void:
	_begin_slots()
	_slots_step(1.0e9)


## The arrays for the places, and the work of finding them set to start. It is done a little each frame (see _slots_step): a ring is 360 searches along a ray.
func _begin_slots() -> void:
	_slots.clear()
	var n := Tuning.HERD                      # the player can still change how many get home
	_slot_of.resize(Tuning.HERD)
	_slot_of.fill(-1)
	_slot_taken.resize(maxi(n, 1))
	_slot_taken.fill(0)
	_home_t.resize(Tuning.HERD)
	_home_t.fill(0.0)
	_off.resize(Tuning.HERD)
	_off.fill(Vector2.ZERO)
	_slots_done = n == 0
	_sr_i = 0
	_sr_deg = 0
	_sr_ring = PackedVector2Array()


## Go on finding places for `budget_ms` (at least one step), ring by ring, a few degrees at a time.
func _slots_step(budget_ms: float) -> void:
	if _slots_done:
		return
	var t0 := Time.get_ticks_usec()
	var n := Tuning.HERD
	var yaw := island_view._view_yaw
	var c := cos(yaw)
	var sn := sin(yaw)
	var toward := Vector2(sin(deg_to_rad(island_view.best_yaw())), cos(deg_to_rad(island_view.best_yaw())))
	var offs: Array[float] = [0.55, 1.85, 3.15, 4.45]
	while not _slots_done:
		var off := offs[_sr_i]
		while _sr_deg < 360:
			var d := Vector2.from_angle(deg_to_rad(_sr_deg))
			var r := 9.0
			while r > 0.5 and IslandView._plan(d * r) > off:
				r -= 0.04
			var l := d * (r + 0.04)
			_sr_ring.append(isl.goal + Vector2(l.x * c + l.y * sn, -l.x * sn + l.y * c))
			_sr_deg += 1
			if _sr_deg % 6 == 0 and float(Time.get_ticks_usec() - t0) / 1000.0 >= budget_ms:
				return
		var ring := _sr_ring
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
		_sr_i += 1
		_sr_deg = 0
		_sr_ring = PackedVector2Array()
		if _slots.size() >= n or _sr_i >= offs.size():
			_slots_done = true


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


## An order was worked out: play on from the same tick with a new record that is identical up to it. Only the tick is kept,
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
	_find_home()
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
		_frame_overview(1.4)
	finished.emit()


func _frame_overview(time: float) -> void:
	var v := _fit_end(island_view.best_yaw() + 8.0, 31.0)
	rig.frame(v.centre, v.size, island_view.best_yaw() + 8.0, 31.0, time)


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
			Sfx.play("sfx_gust", 1.0, -15.0)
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
		RunRecord.Ev.BACK:
			_come_back(int(e.who), int(e.spot))
		RunRecord.Ev.FOSSIL:
			var spot := int(e.get("spot", -1))
			var what: Variant = [fossil, old_skin][spot] if spot in [0, 1] else null
			if is_instance_valid(what) and not what.dug:
				_dig(int(e.who), what)
		RunRecord.Ev.SPAWN:
			if int(e.who) % 3 == 0:
				Sfx.play("sfx_chirp", randf_range(0.85, 1.25), -12.0)
		RunRecord.Ev.DEAD:
			_die(int(e.who), int(e.cause), bool(e.get("beat", false)))


## The finder looks at the fossil, the fossil comes up (see FossilView), the camera takes in both for a moment, then goes on.
func _dig(who: int, what: FossilView) -> void:
	var a: CreatureView = animals[who] if who >= 0 and who < animals.size() else null
	_digging = what
	what.dig(a, looks, reduced_motion)
	_dig_who = who
	_dig_t = FossilView.DIG_TIME
	if follow and not reduced_motion and a != null:
		var mid := (a.global_position + what.spot()) * 0.5
		rig.frame(mid + Vector3(0, 0.7, 0), 16.0, island_view.best_yaw(), 30.0, 0.7)
		_cam_t = FossilView.DIG_TIME + 0.2
	fossil_found.emit(who, what.spot_index)


func _die(i: int, cause: int, by_beat := false) -> void:
	_dead_t[i] = 0.0
	_cause[i] = cause
	Sfx.play("sfx_splat", randf_range(0.9, 1.1), -9.0)
	var why: Explain = why_getter.call() if why_getter.is_valid() else null
	var bit := int(why.culprit.get(cause, 0)) if why and not by_beat else 0      # a beat caught it on the move: no part is to blame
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


# ---------------------------------------------------------------------------------------------- the beats, and the clay that brings one back

## The island draws breath: the wind lifts, the bog swells, the eye opens, and the words under it all say so.
func _beat_step(_dt: float) -> void:
	var b := rec.live.beat_at(tick_f * Tuning.DT) if rec.live and not done else {}
	if hud:
		hud.beat = b
	if b.is_empty():
		_beat_on = -1
		island_view.set_beat(-1, 0.0)
		return
	var k := float(b.k)
	island_view.set_beat(int(b.kind), k)
	if int(b.kind) == Live.Kind.GUST and not b.on:
		island_view.set_wind(maxf(island_view.wind_strength, 0.6 * k))
	if b.on and _beat_on != int(b.i) and not skipping:
		_beat_on = int(b.i)
		match int(b.kind):
			Live.Kind.GUST: Sfx.play("sfx_gust", 0.8, -1.0)
			Live.Kind.GLARE: Sfx.play("sfx_lock", 0.75, -2.0)
			Live.Kind.SWELL: Sfx.play("sfx_glug", 0.55, -1.0)


## Few enough steps left in them to worry about.
func _hungry(k: int) -> int:
	var n := 0
	for i in animals.size():
		if _dead_t[i] < 0.0 and _gone[i] == 0 and tick_f >= float(_spawn[i]):
			var f := _frame(k, i)
			if int(f[3]) != RunRecord.State.HOME and f[6] < 25.0:
				n += 1
	return n


func _make_lumps() -> void:
	_lumps.clear()
	if rec.live == null:
		return
	for p in rec.live.lumps:
		var m := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.34
		s.height = 0.6
		m.mesh = s
		m.material_override = _ball_material(0, 1.0)
		m.position = Vector3(p.x, island_view.ground(p) + 0.3, p.y)
		add_child(m)
		_lumps.append(m)


## One of the fallen stands up out of a lump of clay.
func _come_back(i: int, spot: int) -> void:
	_backs += 1
	if spot < _lumps.size() and _lumps[spot]:
		_lumps[spot].queue_free()
		_lumps[spot] = null
	if _dead_t[i] >= 0.0 and _gone[i] == 0:
		_add_fallen(i, animals[i])               # it had not quite melted yet
	_dead_t[i] = -1.0
	_gone[i] = 0
	_cause[i] = 0
	_shine_gene[i] = -2
	_off[i] = Vector2.ZERO
	_home_t[i] = 0.0
	_appear[i] = 0.0
	animals[i].glow(-1, WARM, 0.0)
	animals[i].visible = true
	Sfx.play("sfx_press", 1.2, -6.0)
	Sfx.play("sfx_chirp", 1.3, -8.0)
	came_back.emit(i)


# ---------------------------------------------------------------------------------------------- the fallen

## A low soft drop of the species' own clay lies where an animal fell: it went back to clay. One multimesh per run, one slot per animal.
func _make_mounds() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true                 # the bend to the ground, see clay_mound.gdshader
	mm.use_colors = true                      # the tint
	mm.mesh = mound_mesh()
	mm.instance_count = Tuning.HERD
	mm.visible_instance_count = 0
	_mound_mm = MultiMeshInstance3D.new()
	_mound_mm.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/creature/shaders/clay_mound.gdshader")
	mat.set_shader_parameter("tex_clay", load("res://assets/textures/tex_clay.png"))
	mat.set_shader_parameter("base_colour", looks.base)
	mat.set_shader_parameter("second_colour", looks.second)
	mat.set_shader_parameter("pattern", float(looks.pattern) if not looks.pattern in [3, 6] else 0.0)
	_mound_mm.material_override = mat
	_mound_mm.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 20, 80))
	add_child(_mound_mm)
	_all_mounds.append(_mound_mm)
	_fallen.clear()
	_rising = 0


## A drop of clay, 2 * MOUND_R across and MOUND_H high: an ellipsoid cap with a round top, steep soft sides, a rim that is a little wider than the cap
## (where it meets the ground there is a small bulge), an outline of three gentle lobes, smooth normals, and a skirt that goes under the ground.
static func mound_mesh() -> ArrayMesh:
	if _mound_mesh != null:
		return _mound_mesh
	const SEG := 48
	# rings from the top down to the ground: phi is the angle of the cap, 90 degrees is the top
	var phis: Array[float] = [88.0, 76.0, 64.0, 52.0, 41.0, 31.0, 22.0, 14.0, 8.0, 3.5, 0.0]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	st.add_vertex(Vector3(0, MOUND_H, 0))
	for k in phis.size():
		var phi := deg_to_rad(phis[k])
		for i in SEG:
			var a := TAU * i / SEG
			var edge := _mound_edge(a)
			var u := cos(phi)
			var h := MOUND_H * pow(sin(phi), 0.85)
			h *= 1.0 + 0.05 * sin(2.0 * a + 1.3) * smoothstep(0.0, 0.5, u)      # the top is one round shape; nothing that depends on the angle at the very middle
			h += MOUND_BULGE * exp(-pow((phis[k] - 6.0) / 5.0, 2.0))            # the small swelling where it meets the ground
			var r := MOUND_R * (u + 0.05 * exp(-pow((phis[k] - 3.0) / 5.0, 2.0))) * edge
			st.add_vertex(Vector3(cos(a) * r, h, sin(a) * r))
	var last := phis.size()
	for i in SEG:
		var a := TAU * i / SEG
		st.add_vertex(Vector3(cos(a) * MOUND_R * 1.0 * _mound_edge(a), -MOUND_SINK, sin(a) * MOUND_R * 1.0 * _mound_edge(a)))
	# the centre fan, the rings, then the skirt wall; Godot draws clockwise faces as the front
	for i in SEG:
		st.add_index(0)
		st.add_index(1 + i)
		st.add_index(1 + (i + 1) % SEG)
	for k in last:
		var r0 := 1 + k * SEG
		var r1 := r0 + SEG
		for i in SEG:
			var j := (i + 1) % SEG
			st.add_index(r0 + i)
			st.add_index(r1 + i)
			st.add_index(r0 + j)
			st.add_index(r0 + j)
			st.add_index(r1 + i)
			st.add_index(r1 + j)
	st.generate_normals()
	_mound_mesh = st.commit()
	_mound_mesh.custom_aabb = AABB(Vector3(-0.5, -0.1, -0.5), Vector3(1.0, 0.4, 1.0))
	return _mound_mesh


static func _mound_edge(a: float) -> float:
	return 1.0 + 0.075 * sin(3.0 * a + 0.7) + 0.035 * sin(5.0 * a + 2.1)


func _add_fallen(i: int, _a: CreatureView) -> void:
	var e := rec.end_pos[i]
	var cause := _cause[i]
	var d := {"pos": Vector3(e.x, island_view.ground(e), e.y), "mound": -1, "t": 0.0, "stain": 0.0}
	if cause != RunRecord.Cause.EDGE and _mound_mm != null:
		var mm := _mound_mm.multimesh
		var slot := mm.visible_instance_count
		if slot < mm.instance_count:
			d["mound"] = slot
			d["yaw"] = fposmod(float(i) * 2.399, TAU)
			d["size"] = 0.88 + 0.24 * fposmod(float(i) * 0.618 + 0.17, 1.0)
			d["high"] = MOUND_BOG if cause == RunRecord.Cause.BOG else 1.0
			var dark := 0.25 if cause == RunRecord.Cause.GAZE else 1.0      # the body went dark under the gaze, so does what is left
			d["who"] = i
			d["dark"] = dark
			d["tint"] = _own_tint(i) * dark
			mm.visible_instance_count = slot + 1
			_rising += 1
			_put_mound(d, 0.0)
	_fallen.append(d)


## Mound `d` at `rise` (0 flat .. 1 full height), and d.stain (0 a drop .. 1 a thin flat stain).
func _put_mound(d: Dictionary, rise: float) -> void:
	if _mound_mm == null or int(d.mound) < 0:
		return
	var e := rise * rise * (3.0 - 2.0 * rise)
	var st := float(d.get("stain", 0.0))
	var s := float(d.size) * (1.0 + 0.10 * st)
	var h := s * float(d.high) * maxf(e, 0.02) * lerpf(1.0, MOUND_STAIN, st)
	var bs := Basis(Vector3.UP, float(d.yaw)) * Basis.from_scale(Vector3(s, h, s))
	d["h"] = h                                  # what the instance was given (a headless run keeps no transforms to read back)
	var at: Vector3 = d.pos
	var c := Vector2(at.x, at.z)
	var g0 := island_view.ground(c)             # the land may still be rising under it
	at.y = g0
	d["pos"] = at
	# the ground round it: a slope and a curve for each way, the vertex shader bends the whole drop to it
	var l := MOUND_R * s * 0.95
	var ge := island_view.ground(c + Vector2(l, 0.0))
	var gw := island_view.ground(c - Vector2(l, 0.0))
	var gn := island_view.ground(c + Vector2(0.0, l))
	var gs := island_view.ground(c - Vector2(0.0, l))
	var custom := Color((ge - gw) / (2.0 * l), (gn - gs) / (2.0 * l), (ge + gw - 2.0 * g0) / (2.0 * l * l), (gn + gs - 2.0 * g0) / (2.0 * l * l))
	_mound_mm.multimesh.set_instance_transform(int(d.mound), Transform3D(bs, at + Vector3(0, MOUND_LIFT, 0)))
	_mound_mm.multimesh.set_instance_custom_data(int(d.mound), custom)
	var ti: Color = d.tint
	_mound_mm.multimesh.set_instance_color(int(d.mound), Color(ti.r, ti.g, ti.b, 1.0 - st))


func _grow_mounds(dt: float) -> void:
	if _rising <= 0 or _mound_mm == null:
		return
	for d in _fallen:
		if int(d.mound) < 0 or float(d.t) >= MOUND_RISE:
			continue
		d.t = minf(float(d.t) + dt, MOUND_RISE)
		_put_mound(d, float(d.t) / MOUND_RISE)
		if float(d.t) >= MOUND_RISE:
			_rising -= 1


## Every mound at full height: when the playback is left, nothing is stuck halfway.
func _finish_mounds() -> void:
	_grow_mounds(MOUND_RISE)


func _process(dt: float) -> void:
	if done and _rising > 0:
		_grow_mounds(dt)


# ---------------------------------------------------------------------------------------------- choosing who carries on

## The animals that got home.
func homed_animals() -> Array[int]:
	return _home_ids.duplicate()


## Is there anyone to choose: the run is over and at least one got home.
func can_choose() -> bool:
	return playing and done and not _home_ids.is_empty()


## The camera goes to those that got home, close enough to tell them apart. They stand in the upper part of the picture, clear of the words.
func go_near(time := 1.0) -> bool:
	if not can_choose():
		return false
	near = true
	var yaw := deg_to_rad(island_view.best_yaw())
	var pitch := deg_to_rad(30.0)
	var side := Vector3(cos(yaw), 0.0, -sin(yaw))
	var toward := Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
	var up := toward.cross(side)
	var lo := Vector2(INF, INF)
	var hi := -lo
	var depth := 0.0
	for i in _home_ids:
		var p := animals[i].position
		for q: Vector3 in [p, p + Vector3(0.0, _up_of(i) * 2.0, 0.0)]:
			var at := Vector2(q.dot(side), q.dot(up))
			lo = lo.min(at)
			hi = hi.max(at)
		depth += p.dot(toward) / _home_ids.size()
	var span := hi - lo
	# the herd fills at most 70 % of the width and 55 % of the height
	var size := clampf(maxf((span.x + 1.0) / 0.7, (span.y + 0.6) * 16.0 / 9.0 / 0.55), NEAR_MIN, NEAR_MAX)
	var mid := (lo + hi) * 0.5
	mid.y -= size * 9.0 / 16.0 * 0.09
	rig.frame(side * mid.x + up * mid.y + toward * depth, size, island_view.best_yaw(), 30.0, time)
	return true


## Back to the whole island.
func go_far(time := 1.0) -> void:
	if not near:
		return
	near = false
	_frame_overview(time)


## Where the middle of animal i is on the screen.
func screen_of(i: int) -> Vector2:
	var p := animals[i].global_position
	if _hop[i] >= 0.0:
		p.y -= animals[i].position.y - _base_y[i]      # the middle stays where it stands while it hops: the cursor does not chase it
	return rig.camera.unproject_position(p + Vector3(0, _up_of(i), 0))


## The homed animal under `at` (screen position), or -1: the nearest one within its own size on the screen, but never less than PICK_PX real pixels.
func pick_animal(at: Vector2) -> int:
	if not can_choose() or rig == null or rig.camera == null:
		return -1
	var cam := rig.camera
	var vis := cam.get_viewport().get_visible_rect().size
	var real := float(get_window().size.x) / maxf(vis.x, 1.0)
	var best := -1
	var best_d := INF
	for i in _home_ids:
		if _gone[i] == 1 or not animals[i].visible:
			continue
		var c := screen_of(i)
		var edge := cam.unproject_position(animals[i].global_position + Vector3(0, _up_of(i), 0) + cam.global_transform.basis.x * 0.4 * HERD_SCALE)
		var r := maxf(PICK_PX / maxf(real, 0.2), c.distance_to(edge))
		var d := c.distance_to(at)
		if d <= r and d < best_d:
			best_d = d
			best = i
	return best


func _up_of(i: int) -> float:
	return animals[i].kit.height * HERD_SCALE * 0.8 if animals[i].kit != null else 0.5


## The player clicked animal i: it hops and chirps and keeps a warm glow. Clicking the chosen one again takes the choice back.
## False when i is not one of those that got home.
func choose(i: int) -> bool:
	if not can_choose() or not (i in _home_ids):
		return false
	if chosen == i:
		chosen = -1
		return true
	chosen = i
	if _hop[i] < 0.0:
		_base_y[i] = animals[i].position.y
	_hop[i] = 0.0 if not reduced_motion else HOP_TIME
	Sfx.play("sfx_chirp", randf_range(1.1, 1.4), -10.0)
	return true


## Left (-1) or right (+1): the next homed animal along the screen is chosen. Starts at the far end when nobody is.
func step_choice(dir: int) -> bool:
	if not can_choose():
		return false
	var order: Array[int] = []
	for i in _home_ids:
		if _gone[i] == 0 and animals[i].visible:
			order.append(i)
	if order.is_empty():
		return false
	order.sort_custom(func(a: int, b: int) -> bool: return screen_of(a).x < screen_of(b).x)
	var at := order.find(chosen)
	var next := (0 if dir > 0 else order.size() - 1) if at < 0 else posmod(at + dir, order.size())
	if next == at:
		return true
	chosen = -1
	return choose(order[next])


## What the chosen animal looks like and its body (16 floats or empty), or {} when nobody is chosen.
func chosen_hatch() -> Dictionary:
	if chosen < 0 or chosen >= herd.size():
		return {}
	return {"i": chosen, "looks": herd[chosen].looks, "balls": herd[chosen].balls}


## On the result, each frame: from far away all of them glow when the cursor is on one; near, the one under the cursor glows warm, the chosen one keeps glowing and hops once when it was chosen.
func result_step(dt: float, hover := -1) -> void:
	if not playing or not done:
		return
	_hover = hover if (hover in _home_ids) else -1
	_clock += dt
	_near_k = move_toward(_near_k, 1.0 if near else 0.0, dt / 0.9)
	if _lift_t >= 0.0 and _goal_node:
		var u := _near_k * _near_k * (3.0 - 2.0 * _near_k)
		_goal_node.position.y = _goal_y + 0.6 + RISE * u + 0.05 * sin(_clock * 6.0) * (0.0 if reduced_motion else 1.0)
	_mark_chosen(dt)
	for i in _home_ids:
		if i >= animals.size() or not animals[i].visible:
			continue
		_stand(i, dt)
		var want := 0.35 if i == chosen else (0.3 if i == _hover or (_hover >= 0 and not near) else 0.0)
		var w := lerpf(_warm[i], want, 1.0 - exp(-dt * 12.0))
		if absf(w - _warm[i]) > 0.002 or want != 0.0:
			_warm[i] = w
			animals[i].glow(-1, WARM, w)
		elif _warm[i] != 0.0:
			_warm[i] = 0.0
			animals[i].glow(-1, WARM, 0.0)
		if _hop[i] >= 0.0:
			_hop[i] += dt
			var u := clampf(_hop[i] / HOP_TIME, 0.0, 1.0)
			var hop := 0.0 if reduced_motion else 0.32 * sin(PI * u) * (1.0 - 0.3 * u)
			animals[i].position.y = _base_y[i] + hop
			if u >= 1.0:
				_hop[i] = -1.0
				animals[i].position.y = _base_y[i]


## A homed animal on the result: it breathes and blinks where it stands. When the camera comes near it turns round and looks at the player.
func _stand(i: int, dt: float) -> void:
	var a := animals[i]
	var at := Vector2(a.position.x, a.position.z)
	var to := isl.goal - at
	if near:
		var cam := rig.camera.global_position - global_position
		to = (Vector2(cam.x, cam.z) - at).rotated(0.5 * sin(float(i) * 2.4))      # not all square on: a little from the side shows the shape
		a.look_at_point(rig.camera.global_position)
	_head[i] = lerp_angle(_head[i], to.angle(), 1.0 - exp(-dt * 5.0))
	a.rotation.y = -_head[i] - PI * 0.5
	a.pose({"dt": maxf(dt, 0.001), "time": _clock, "moved": 0.0, "speed": 0.0, "state": RunRecord.State.WAIT, "ground": Callable(island_view, "ground")})


## The ring lies under the chosen one and nowhere else.
func _mark_chosen(dt: float) -> void:
	if chosen < 0:
		if _ring:
			_ring.hide_ring()
		return
	if _ring == null:
		_ring = AimRing.new()
		_ring.radius = 0.8
		_ring.pulse = not reduced_motion
		add_child(_ring)
		_ring.setup(island_view)
	_ring.follow(Vector2(animals[chosen].position.x, animals[chosen].position.z))
	_ring.update(dt)


# ---------------------------------------------------------------------------------------------- the clay goes home

## After a lost run, on the way to the creator: every drop of the last run sinks to a thin stain, which stays; a small ball of that clay hops to the nest
## and is taken in by the creature there. `nest` is in island coordinates, `less`: no balls, the drops just are stains. Driven by gather_step.
func start_gather(nest: Vector2, less: bool) -> void:
	end_gather()
	_sounds_left = 3
	var k := 0
	for d in _fallen:
		if int(d.mound) < 0:
			continue
		if less:
			d["stain"] = 1.0
			_put_mound(d, 1.0)
			continue
		var from := Vector2((d.pos as Vector3).x, (d.pos as Vector3).z)
		var dist := from.distance_to(nest)
		var ball := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = BALL_R
		sph.height = BALL_R * 2.0
		sph.radial_segments = 20
		sph.rings = 10
		ball.mesh = sph
		ball.material_override = _ball_material(int(d.who), float(d.dark))
		ball.visible = false
		add_child(ball)
		_balls.append({"d": d, "node": ball, "from": from, "nest": nest, "t": -0.12 - 0.13 * k, "dur": clampf(0.7 + dist * 0.05, 0.7, 1.2), "hops": maxi(2, roundi(dist / 1.1)),
			"phase": 0.0})
		k += 1
	gathering = not _balls.is_empty()
	if not gathering:
		end_gather()


## The animal's own base colour against the herd's (what the mound material was made with), as the tint that gives it back.
func _own_tint(i: int) -> Color:
	var mine: Color = (herd[i].looks as Looks).base if i < herd.size() else looks.base
	var par := looks.base
	return Color(mine.r / maxf(par.r, 0.03), mine.g / maxf(par.g, 0.03), mine.b / maxf(par.b, 0.03), 1.0)


func _ball_material(who: int, tint: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/creature/shaders/clay_mound.gdshader")      # not clay_part: that one reads vertex colours, a sphere has none
	mat.set_shader_parameter("tex_clay", load("res://assets/textures/tex_clay.png"))
	var own: Color = (herd[who].looks as Looks).base if who < herd.size() else looks.base
	var c := Color(own.r * tint, own.g * tint, own.b * tint)
	mat.set_shader_parameter("base_colour", c)
	mat.set_shader_parameter("second_colour", c)
	mat.set_shader_parameter("lift", 0.22)
	return mat


func gather_step(dt: float) -> void:
	if not gathering:
		return
	var open := 0
	for b in _balls:
		if b.node == null:
			continue
		b.t = float(b.t) + dt
		var t := float(b.t)
		var d: Dictionary = b.d
		if t < 0.0:
			open += 1
			continue
		# the drop it came from sinks into a stain while the ball lifts out of it
		var sk := smoothstep(0.0, 1.0, clampf(t / 0.55, 0.0, 1.0))
		if sk != float(d.stain):
			d["stain"] = sk
			_put_mound(d, 1.0)
		var u := clampf(t / float(b.dur), 0.0, 1.0)
		var node := b.node as MeshInstance3D
		if u >= 1.0:
			node.queue_free()
			b["node"] = null
			var loud := _sounds_left > 0
			if loud:
				_sounds_left -= 1
			gathered.emit(loud)
			continue
		open += 1
		var from: Vector2 = b.from
		var nest: Vector2 = b.nest
		var p := from.lerp(nest, u * u * (3.0 - 2.0 * u) * 0.5 + u * 0.5)           # a little ease at both ends, mostly steady
		var hop := absf(sin(PI * float(b.hops) * u))
		var y := island_view.ground(p) + BALL_R + 0.16 * hop * (1.0 - 0.5 * u)
		var take := smoothstep(0.82, 1.0, u)                                       # taken in: it rises to the creature's middle and shrinks into it
		y += 0.26 * take
		node.visible = true
		var pop := smoothstep(0.0, 0.18, u)
		var sc := pop * (1.0 - take) + 0.001
		var squash := 1.0 - 0.18 * (1.0 - hop) * (1.0 - take)                      # flattened a little when it lands
		node.position = Vector3(p.x, y - BALL_R * (1.0 - squash) * sc, p.y)
		node.scale = Vector3(sc * (2.0 - squash), sc * squash, sc * (2.0 - squash))
	if open == 0:
		end_gather()


## Ends it where it stands: the drops are stains at once, the balls gone. Does nothing when there is nothing going on.
func end_gather() -> void:
	for b in _balls:
		if b.node != null and is_instance_valid(b.node):
			(b.node as Node).queue_free()
		var d: Dictionary = b.d
		if float(d.stain) < 1.0:
			d["stain"] = 1.0
			_put_mound(d, 1.0)
	_balls.clear()
	gathering = false
