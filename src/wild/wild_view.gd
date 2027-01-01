class_name WildView
extends Node3D
## Draws one island of the leader version: the land, the animals, the food and nests, the barrier, the weather and the hour.
## It decides nothing. setup() once, then every frame take() the sim's events and step() it.

signal ready_to_play                       # island built and all bodies baked
signal shook(amount: float)                # something heavy hit the water: the camera knocks

const SHADERS := "res://src/wild/shaders/"
const EGG_HIGH := 0.30                     # metres
const BERRIES := 4
const CRUMBS := 128
const LITTER_TILE := 7.0
const PUFFS := 14
const WATER_RINGS := 16                    # rings on the sea at once
const WATER_BODIES := 8
const PAINTED := ["eye_night", "splat", "marks", "fish", "ripple", "drape"]   # these come from Look, the rest from SHADERS
const PAW := 0.105                          # metres a footprint is wide, for an animal of size 1
const INK := Color("#2b2622")
const DASH := 0.030                        # metres of a dash and of the gap after it
const GAP := 0.030
const OPENS := 3.0                         # seconds the far egg takes to open

var less_motion := false
var win_side := Vector2.INF              # from the far nest to where the camera watches it open
var _win_at := {}                        # id -> where it stands then
var goal_override := -99                   # set before setup() to say what lies in the far egg (-1 none)
var body_usec := 0                         # what all the animals' step() took last frame
var still := false                         # the rules stand still (a look at a rival, a win): so does everybody

var sim: WildSim
var studio: Studio
var land: IslandView
var bank := FleshBank.new()
var barrier: BarrierView

var _recs := {}                            # beast id -> Rec
var _role_mats := {}                       # "role:mats" -> Array[ShaderMaterial]
var _ready_said := false
var _time := 0.0
var _frame := 0
var _splats: Splats
var _bird: BirdView
var _bird_at := Vector2.ZERO
# the sea
var rings: Array[Vector4] = []             # on the water: x, z, seconds old, strength; its shader takes them
var bodies: Array[Vector4] = []            # who stands or swims in it: x, z, radius, metres a second
var ways: Array[Vector2] = []              # and which way each of them goes
var _fish: BigFish
var _homes: HomeMarks
var _sea_life: SeaLife
var _sea: SeaView
var _prints: Prints
var _growl := -1                           # the home whose owner has just growled
# food
var _berry_mm: Array[MultiMesh] = []       # per food kind
var _berry_mat: Array[ShaderMaterial] = []
var _berry_slot := PackedInt32Array()      # per spot: its number among the spots of its kind
var _berry_s := PackedFloat32Array()       # per spot and berry: how swollen
var _berry_base: Array[Transform3D] = []
const SWAY := 0.45                          # seconds a bush sways after a bite
var _leaf_mm: Array[MultiMesh] = []
var _leaf_base := {}                        # spot -> where its leaves stand
var _bush_shake := {}                       # spot -> seconds left
# things, meat, nests, eggs, finds
var _things: Array[Node3D] = []
var _meats := {}                           # key -> Node3D
var _meat_mesh: ArrayMesh
var _meat_mat: ShaderMaterial
var _rings: Array[Node3D] = []             # per site: the dish and the dashed ring
var _ring_line: Array[Node3D] = []
var _walls := {}                           # site (-1 the home nest) -> {node, t, p}
var _nest_mesh: ArrayMesh
var _nest_mat: ShaderMaterial
var _eggs := {}                            # key -> {node, mat, up, down, t}
var _shells: Array[Dictionary] = []
var _finds: Array[FindView] = []
# small things that move
var _crumbs: MultiMesh
const SWIPE := 0.24                         # seconds the crescent of a bite is seen
var _swipes: Array[Dictionary] = []        # {node, id, t}
var _crumb_list: Array[Dictionary] = []
var _puffs: MultiMesh
var _home: MultiMesh
var _glint: MultiMesh                        # what sharp eyes and feelers pick out from far off
const GLINTS := 24
const RINGS := 9
const LARDERS := 5
const SPIKED := 4
var _pulses: MultiMesh
var _ring_list: Array[Dictionary] = []
var _mounds: MultiMesh
var _spikes: MultiMesh
var _echo: MeshInstance3D
var _echo_mat: ShaderMaterial
var _echo_t := 99.0
# hour and seeing
var _dark := 0.0
var _heat := 0.0
var _heat_pass: ShaderMaterial
var _pale_pass: ShaderMaterial
var _faint_pass: ShaderMaterial
var _seen_at := Vector2.INF
var _seen_next := 0.0
var _win := -1.0
# the dashed part
var _dash_mesh := ImmediateMesh.new()
var _dash_node: MeshInstance3D
var _dash_mats: Array[ShaderMaterial] = []
var _ghosts: Array[Kin] = []           # the animal with one of the parts that would help, one for each answer
var _ghost_gs: Array[int] = []
var _ghost_for := ""
var _ghost_a := 0.0
var _ghost_t := 0.0
var _steam: Array[Dictionary] = []     # over a warm nest place: {node, foot, turn}


## One animal as the view holds it.
class Rec:
	var id := 0
	var body: FleshBody
	var kin: Kin
	var role := 0
	var key := ""
	var pos := Vector2.ZERO
	var scale := 1.0
	var tint := Color.WHITE
	var acc := 0.0
	var dead := -1.0
	var carried := false
	var hop := -1.0
	var speak_in := -1.0
	var hurt := -1.0
	var dark := -1.0
	var hurt_was := 0.0
	var sunk := 0.0                         # how far it has come down since the rules stopped
	var hit_from := Vector2.INF             # where the last blow came from, if anybody knows
	var drip := 0.0                         # seconds on dry land until it shakes the sea off
	var joy := 0.0                          # seconds since it began to hop
	var mats: Array[ShaderMaterial] = []
	var turned := false                     # it has been faced once, from then on it turns round
	var flash := 0.0                        # seconds of the red double flash left
	var eating := false
	var glee := 0.0                         # full: seconds until its happy hop
	var skim := 0.0                         # seconds of drops still trailing off it after a jump out of the water
	var perk := 0.0                         # seconds the ears stay turned forward


# ------------------------------------------------------------------ setting up

func setup(p_sim: WildSim, p_studio: Studio) -> void:
	sim = p_sim
	studio = p_studio
	land = IslandView.new()
	land.goal_gene = goal_override if goal_override != -99 else (GoalView.OF_FAMILY + sim.isl.barrier if sim.isl.barrier >= 0 else GoalView.PEBBLE)
	land.goal_looks = sim.kins[sim.kins.size() - 1].looks
	land.calm_motion = less_motion
	add_child(land)
	land.build(sim.isl)
	_prints = Prints.new()
	add_child(_prints)
	if sim.isl.sea:
		_sea = SeaView.new()
		add_child(_sea)
		_sea.setup(sim.isl, land, studio.look, studio.rig.camera)
	barrier = BarrierView.new()
	barrier.less_motion = less_motion
	add_child(barrier)
	barrier.setup(sim, land)
	_splats = Splats.new()
	add_child(_splats)
	_splats.setup(ground_at)
	_heat_pass = _shader_mat("heat")
	_heat_pass.render_priority = 5
	_pale_pass = _shader_mat("pale")
	_pale_pass.render_priority = 4
	_faint_pass = _shader_mat("pale")
	_faint_pass.render_priority = 4
	_faint_pass.set_shader_parameter("strength", 0.45)
	_build_bushes()
	_build_litter()
	_build_things()
	_build_sites()
	_build_finds()
	_build_small()
	_bird = BigBird.new()
	add_child(_bird)
	_bird.setup(land, less_motion)
	_fish = BigFish.new()
	add_child(_fish)
	_fish.setup(ground_at, less_motion)
	_fish.own_shadow = _sea == null              # the water draws it
	_fish.burst.connect(_fish_bursts)
	_homes = HomeMarks.new()
	_homes.less_motion = less_motion
	add_child(_homes)
	_homes.setup(sim.isl, land.real_ground, land)
	_sea_life = SeaLife.new()
	add_child(_sea_life)
	_sea_life.setup(sim.isl, _bed_at, land)
	studio.look.place(Look.Place.LAND)
	_hour(10.0)
	if sim.leader:
		land.reveal(sim.leader.pos, maxf(sim.leader.kin.sight * 1.8, 9.0))
		_seen_at = sim.leader.pos
	for b in sim.beasts: bank.want(b.kin)
	bank.want(sim.hunter)
	bank.want(sim.grazer)


func _exit_tree() -> void:
	bank.drain()
	if studio and is_instance_valid(studio.look): studio.look.place(Look.Place.TABLE)


func _process(_dt: float) -> void:
	if _ready_said or sim == null: return
	for b in sim.beasts:
		if b.alive() and not bank.ready(b.kin): return
	_ready_said = true
	ready_to_play.emit()


func _shader_mat(name: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Look.shader(name) if name in PAINTED else load(SHADERS + name + ".gdshader")
	return m


func _clay_mat(base: Color, second: Color, rough := 0.7) -> ShaderMaterial:
	var m := land.make_prop_mat(base, second, rough)
	m.set_shader_parameter("pop", true)
	return m


## Leaves and grass: the light comes through them and the season stains them all the way.
func _leaf_mat(base: Color, second: Color) -> ShaderMaterial:
	var m := _clay_mat(base, second)
	m.set_shader_parameter("thin", 1.0)
	m.set_shader_parameter("turns", 1.0)
	return m


func _mm(mesh: Mesh, count: int, mat: Material, colours := false, shadows := true) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colours
	mm.use_custom_data = not colours
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
		if colours: mm.set_instance_color(i, Color(1, 1, 1, 0))
		else: mm.set_instance_custom_data(i, Color(randf(), 0, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.custom_aabb = AABB(Vector3(-28, -5, -22), Vector3(56, 18, 44))
	if not shadows: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mm


func _part(mesh: Mesh, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	(parent if parent else self).add_child(mi)
	return mi


# ------------------------------------------------------------------ what the others ask

## What feet stand on as it is drawn now: the land, its rounded edge, and the bed of the sea beyond.
func ground_at(p: Vector2) -> float:
	var sea := sim.isl.sea
	if sea and sim.isl.coast[sim.isl.node_at(p.x, p.y)] < 1.2:
		var d := sea.beyond(p)
		if d > -Sea.LIP: return sea.floor_at(p, d)
	return land.ground(p)


func _ground_xz(x: float, z: float) -> float:
	return ground_at(Vector2(x, z))


func _bed_at(p: Vector2) -> float:
	return sim.isl.sea.floor_at(p, sim.isl.sea.beyond(p)) if sim.isl.sea else land.real_ground(p)


## A ring that runs out over the water. strength about 0.3 a foot, 1 a body that falls in.
func ring(p: Vector2, strength := 0.5) -> void:
	if rings.size() >= WATER_RINGS: rings.pop_front()
	rings.append(Vector4(p.x, p.y, 0.0, strength))


## Drops thrown up out of the water.
func splash(p: Vector2, drops: int, up := 1.6, out := 0.5) -> void:
	_fish.splash(p, drops, 0.10, up, out)


func body_of(id: int) -> FleshBody:
	var r: Rec = _recs.get(id)
	return r.body if r else null


func leader_body() -> FleshBody:
	return body_of(sim.leader.id) if sim.leader else null


## An animal of a rival species, the nearest to the leader, for the short look after a brood.
func glimpse_target(role: int) -> Node3D:
	var best: Node3D = null
	var bd := 1e9
	for r: Rec in _recs.values():
		if r.role != role or r.dead >= 0.0 or r.body == null: continue
		var d := r.pos.distance_to(sim.leader.pos) if sim.leader else 0.0
		if r.pos.distance_to(sim.isl.goal) < 2.2: d += 100.0        # hard to see in the far nest
		if d < bd:
			bd = d
			best = r.body
	return best


# ------------------------------------------------------------------ events

func take(events: Array) -> void:
	barrier.take(events)
	for e: Array in events:
		match int(e[0]):
			WildSim.Ev.CALL:
				for r: Rec in _recs.values():
					if r.role == WildSim.Role.PACK and r.id != int(e[1]): r.speak_in = randf_range(0.15, 0.6)
				_speak(int(e[1]), 0.4)
			WildSim.Ev.ROAR: _speak(int(e[1]), 0.8)
			WildSim.Ev.TEETER:
				var q := sim.get_beast(int(e[1]))
				if q:
					for k in 7: _rim_crumb(q.pos, q, e[2])
			WildSim.Ev.ROLL:
				var q := sim.get_beast(int(e[1]))
				if q: _burst(q, -q.aim, 14)
			WildSim.Ev.SKIM:
				var r := _rec_of(int(e[1]))
				if r:
					r.skim = 0.7
					if r.body: r.body.poke(5.0)
				_ring(e[2], Sea.LEVEL + 0.02, 0.15, 1.1, 0.7)
			WildSim.Ev.DUG:
				var q := sim.get_beast(int(e[1]))
				if q:
					for k in 14: _earth(e[2])
			WildSim.Ev.PLUCK:
				var body := body_of(int(e[1]))
				if body: body.pluck()
			WildSim.Ev.EEL:
				for k in 3: _ring(e[2], Sea.LEVEL + 0.03, 0.2 - 0.35 * k, 3.1, 0.9)
			WildSim.Ev.FOOL:
				var r := _rec_of(int(e[1]))
				if r: r.perk = 1.6
				# rings in the caller's own colour go on at the false spot for as long as somebody might look there
				var caller := sim.get_beast(int(e[1]))
				var own: Color = caller.kin.looks.base.srgb_to_linear() if caller else Color(0.97, 0.94, 0.86)
				for k in 6: _ring(e[2], ground_at(e[2]) + 0.12, 0.1 - 0.45 * k, 2.0, 1.3, own)
				for k in 10: _earth(e[2])
			WildSim.Ev.BORN:
				var r := _rec_of(int(e[1]))
				if r: r.hop = 0.0
			WildSim.Ev.ATE:
				var r := _rec_of(int(e[1]))
				if r and r.body: r.body.munch()
				var eater := sim.get_beast(int(e[1]))
				_crumbs_from(e[2], int(e[3]), int(e[1]), 1.0 if eater == null or int(e[3]) == 4 else eater.kin.worth(int(e[3]) == 3))
			WildSim.Ev.POUNCE:
				var r := _rec_of(int(e[1]))
				if r and r.body and r.scale > 0.0:
					r.body.bite()
					_swipe(int(e[1]))
			WildSim.Ev.BITE:
				var r := _rec_of(int(e[2]))
				var q := sim.get_beast(int(e[1]))
				if r and q: r.hit_from = q.pos
				var by := body_of(int(e[1]))
				if by: by.snap()
				if sim.leader and (int(e[1]) == sim.leader.id or int(e[2]) == sim.leader.id): shook.emit(1.1)
			WildSim.Ev.LAND:
				var b := body_of(int(e[1]))
				var q := sim.get_beast(int(e[1]))
				if b: b.land(float(e[2]))
				if q and q.out > 0.1:
					ring(q.pos, clampf(float(e[2]) * 0.25, 0.4, 1.0))
					splash(q.pos, 8, clampf(float(e[2]) * 0.5, 0.8, 2.2))
			WildSim.Ev.SWIM:
				var q := sim.get_beast(int(e[1]))
				if q:
					ring(q.pos, 0.7)
					splash(q.pos, 6, 1.0)
			WildSim.Ev.ASHORE:
				var r := _rec_of(int(e[1]))
				ring(e[2], 1.0)
				splash(e[2], 10, 1.8)
				if r and r.body:
					r.pos = e[3]
					r.drip = 0.5
					r.body.snap_feet()
					r.body.land(4.0)
			WildSim.Ev.EATEN:
				# inside the mouth: nothing melts, nothing is left
				var r: Rec = _recs.get(int(e[1]))
				if r: _drop(r)
			WildSim.Ev.GROWL:
				_speak(int(e[1]), 0.7)
				for h in sim.homes.size():
					if int(sim.homes[h].id) == int(e[1]): _growl = h
			WildSim.Ev.JUMP:
				var b := body_of(int(e[1]))
				if b: b.poke(2.0)
			WildSim.Ev.TOOK:
				if e[2]:
					var r := _rec_of(int(e[1]))
					if r: r.carried = true
			WildSim.Ev.DIED: _dies(int(e[1]), str(e[2]))
			WildSim.Ev.MISSING, WildSim.Ev.FAILED: _ghost_t = 6.0
			WildSim.Ev.NEST: _nest_rises(e[1])
			WildSim.Ev.EGGS:
				for q in sim.eggs: bank.want(q.kin)
			WildSim.Ev.FIND:
				for f in _finds:
					if is_instance_valid(f) and Vector2(f.position.x, f.position.z).distance_to(e[1]) < 0.3: f.take(less_motion)
			WildSim.Ev.ECHO:
				_echo_t = 0.0
				if sim.leader: _echo.position = Vector3(sim.leader.pos.x, 0, sim.leader.pos.y)
			WildSim.Ev.WIN: _win = 0.0


func _rec_of(id: int) -> Rec:
	var r: Rec = _recs.get(id)
	if r: return r
	var b := sim.get_beast(id)
	if b == null or not b.alive(): return null
	return _new_rec(b)


func _speak(id: int, time: float) -> void:
	var b := body_of(id)
	if b: b.speak(time)


func _dies(id: int, how: String) -> void:
	var r: Rec = _recs.get(id)
	if r == null: return
	if how == "bird" and r.carried: return
	if how == "fish":
		_drop(r)
		return
	r.dead = 0.0


# ------------------------------------------------------------------ every frame

func step(dt: float) -> void:
	if sim == null or dt <= 0.0: return
	_time += dt
	_frame += 1
	_hour(dt)
	_see(dt)
	var t0 := Time.get_ticks_usec()
	_animals(dt)
	body_usec = Time.get_ticks_usec() - t0
	_bushes(dt)
	_stuff(dt)
	_nests_step(dt)
	_eggs_step(dt)
	_small(dt)
	_weather(dt)
	_water(dt)
	_dashed(dt)
	_steams()
	_splats.step(dt)
	if _win >= 0.0:
		_win += dt
		var goal := land.get_node_or_null("Goal") as GoalView
		if goal:
			goal.watched = studio.rig.camera.global_position
			goal.hatch(clampf(_win / OPENS, 0.0, 1.0))


## The ground under the far nest.
func goal_at() -> Vector3:
	return Vector3(sim.isl.goal.x, ground_at(sim.isl.goal), sim.isl.goal.y)


func _see(dt: float) -> void:
	if sim.leader == null or not sim.leader.alive(): return
	var p := sim.leader.pos
	if not _seen_at.is_finite() or _seen_at.distance_to(p) > 0.4:
		_seen_at = p
		land.reveal(p, sim.leader.kin.sight * 1.5)
	_seen_next -= dt
	if _seen_next <= 0.0:
		_seen_next = 0.5
		for b in sim.beasts:
			if b.role == WildSim.Role.PACK and b.alive() and b != sim.leader and b.pos.distance_to(p) > 1.5: land.reveal(b.pos, b.kin.sight * 0.6)


# ------------------------------------------------------------------ animals

func _new_rec(b: WildSim.Beast) -> Rec:
	var r := Rec.new()
	r.id = b.id
	r.kin = b.kin
	r.role = b.role
	r.pos = b.pos
	var rnd := RandomNumberGenerator.new()
	rnd.seed = int(b.seed * 1000.0) + b.id
	r.scale = rnd.randf_range(0.94, 1.06)
	var v := rnd.randf_range(0.93, 1.05)
	r.tint = Color(v * rnd.randf_range(0.97, 1.03), v, v * rnd.randf_range(0.97, 1.03))
	_recs[b.id] = r
	bank.want(b.kin)
	return r


func _mats_for(kin: Kin, role: int) -> Array[ShaderMaterial]:
	var base := bank.mats(kin)
	var key := "%d:%d" % [role, base[0].get_instance_id()]
	if not _role_mats.has(key):
		var out: Array[ShaderMaterial] = [base[0].duplicate(), base[1].duplicate()]
		if role == WildSim.Role.HUNTER: out[1] = _shader_mat("eye_night")
		if kin.furry(): out.append(FleshBody.fringe(base[0], bank.flesh(kin).design))
		_role_mats[key] = out
	return _role_mats[key]


func _dress(r: Rec) -> void:
	r.key = FleshBank.key_of(r.kin)
	r.mats = _mats_for(r.kin, r.role)
	var fresh := r.body == null
	if fresh:
		r.body = FleshBody.new()
		add_child(r.body)
		r.body.ground = _ground_xz
		r.body.less_motion = less_motion
		r.body.on_step = _steps_on.bind(r)
		r.body.on_shake = _shakes
	r.body.setup(bank.flesh(r.kin), r.mats)
	r.body.skel.scale = r.kin.figure()
	r.body.mi.set_instance_shader_parameter("tint", r.tint * r.kin.tint())
	r.hurt = -1.0
	r.dark = -1.0
	r.acc = 0.0


func _animals(dt: float) -> void:
	var cam := studio.rig.camera
	var seen := {}
	for b in sim.beasts:
		seen[b.id] = true
		if not _recs.has(b.id):
			if not b.alive(): continue
			_new_rec(b)
		var r: Rec = _recs[b.id]
		if r.kin != b.kin or (_frame + b.id) % 30 == 0:
			r.kin = b.kin
			if r.body and r.key != FleshBank.key_of(r.kin):
				bank.want(r.kin)
				if bank.ready(r.kin): _dress(r)
		if r.body == null:
			if not bank.ready(b.kin): continue
			_dress(r)
		if r.dead < 0.0 and not r.carried: _animate(r, b, dt, cam)
	for id: int in _recs.keys():
		var r: Rec = _recs[id]
		if r.carried: _hang(r, dt)
		elif r.dead >= 0.0: _melt(r, dt)
		elif not seen.has(id): _drop(r)


func _animate(r: Rec, b: WildSim.Beast, dt: float, cam: Camera3D) -> void:
	var body := r.body
	var leader := b == sim.leader
	var place := _round_nest(b) if _win >= 0.0 else Vector2.INF
	if not place.is_finite() and r.pos.distance_squared_to(b.pos) > 4.0:
		r.pos = b.pos
		body.snap_feet()
	if place.is_finite(): r.pos = _to_place(r.pos, place, dt)
	else: r.pos = b.pos if leader else r.pos.lerp(b.pos, 1.0 - exp(-12.0 * dt))
	if r.speak_in >= 0.0:
		r.speak_in -= dt
		if r.speak_in < 0.0: body.speak(0.35)
	# how often it is worth moving it
	var y := ground_at(r.pos)
	var at := Vector3(r.pos.x, y, r.pos.y)
	var far := cam.global_position.distance_to(at)
	var every := 1
	if not leader:
		if not cam.is_position_in_frustum(at + Vector3(0, 0.3, 0)) and far > 2.0: every = 6
		elif far > 16.0: every = 4
		elif far > (9.0 if b.role == WildSim.Role.PACK or sim.beasts.size() <= 14 else 3.5): every = 2          # a crowd: only the near ones move every frame
	r.acc += dt
	if every > 1 and (_frame + b.id) % every != 0: return
	var step_dt := minf(r.acc, 0.1)
	r.acc = 0.0

	var deep: float = sim.isl.bog[sim.isl.node_at(r.pos.x, r.pos.y)]
	var swims := b.swims or (deep > 0.12 and not b.up and b.kin.step(Kin.FINS) >= 1)
	var air := b.air
	if still and sim.over == "won":                      # whoever jumped into the nest comes down in it
		r.sunk += step_dt * 2.0
		air = maxf(air - r.sunk, 0.0)
	body.swim = move_toward(body.swim, 1.0 if swims else 0.0, step_dt * 3.0)
	body.wade = b.wade
	body.size = WildSim.S * b.size * r.scale
	# in deep water it hangs under the surface, and over the sea the rules count its height from just below it
	if b.up and b.out > -0.3: at.y = maxf(at.y, Sea.LEVEL - 0.18)
	elif body.swim > 0.0: at.y = lerpf(at.y, (Sea.LEVEL if b.out > -0.3 else at.y) - 0.12 * body.size, body.swim)
	if r.hop >= 0.0:
		r.hop += step_dt
		air += sin(PI * clampf(r.hop / 0.55, 0.0, 1.0)) * 0.30
		if r.hop > 0.55:
			r.hop = -1.0
			body.poke(-2.0)
	if b.swims: at.y += SeaView.level(r.pos, b.out, studio.look.clock) - Sea.LEVEL        # it rides the swell
	body.at = at - Vector3(0, b.sink * 0.35, 0)
	# round fast, but never in one frame
	body.yaw = lerp_angle(body.yaw, b.yaw, 1.0 - exp(-22.0 * step_dt)) if r.turned else b.yaw
	r.turned = true
	if _win >= 0.0 and b.role == WildSim.Role.PACK and b.do != WildSim.Do.OLD: air += _joy(r, b, step_dt)
	body.vel = Vector2.ZERO if still else b.moved        # what it really covers: nobody walks on the spot or slides
	if place.is_finite() and r.pos.distance_to(place) > 0.06: body.vel = (place - r.pos).normalized() * 1.7
	body.air = air
	body.crouch = b.crouch
	body.teeter = 1.0 if b.rim > 0.0 else 0.0
	# small clay crumbs fall from the rim into the hole
	if b.rim > 0.0 and not still and randf() < 0.45: _rim_crumb(r.pos, b)
	body.glide = 1.0 if b.glide and not still else 0.0
	body.chew = 1.0 if b.do == WildSim.Do.EAT else 0.0
	var old := b.do == WildSim.Do.OLD
	body.asleep = move_toward(body.asleep, 1.0 if old else 0.0, step_dt * 1.5)
	body.scared = 0.0 if old else b.fear
	body.angry = (1.0 if b.mind == WildSim.Mind.RUSH else (0.6 if b.mind == WildSim.Mind.GUARD else 0.0)) if b.role == WildSim.Role.HUNTER else 0.0
	body.pant = clampf(1.0 - b.breath, 0.0, 1.0) if b.breath < 0.45 or b.winded else 0.0
	body.hold = 1.0 if b.hold >= 0 else 0.0
	body.roll = 1.0 if b.do == WildSim.Do.ROLL else 0.0
	body.dig = 1.0 if b.do == WildSim.Do.DIG else (0.3 if leader and sim.isl.barrier == Kin.FEELERS and b.kin.step(Kin.NOSE) >= 2 and Array(sim.isl.pits).any(func(q: Vector2) -> bool: return q.distance_to(b.pos) < 1.6) else 0.0)
	r.skim = maxf(r.skim - step_dt, 0.0)
	r.perk = maxf(r.perk - step_dt, 0.0)
	body.skim = 1.0 if r.skim > 0.0 and b.up else 0.0
	body.perk = 1.0 if r.perk > 0.0 or (b.crouch > 0.5 and b.kin.pair(Kin.Pair.CALL)) else 0.0
	if r.skim > 0.0 and not still:
		# a line of drops behind it
		_crumb({"from": body.at + Vector3(randf_range(-0.08, 0.08), body.air + body.size * 0.4, randf_range(-0.08, 0.08)), "t": 0.0, "life": 0.55, "size": 0.035, "vel": Vector3(0, -0.2, 0), "colour": Color(0.62, 0.82, 0.90).srgb_to_linear()})
	if b.do == WildSim.Do.ROLL and randf() < 0.35: _burst(b, -b.aim, 2)
	if b.do == WildSim.Do.DIG and randf() < 0.5: _earth(b.pos + Vector2(-sin(b.yaw), -cos(b.yaw)) * 0.3)
	body.look = Vector3.INF if old else _look(r, b, cam)
	if b.hurt > r.hurt_was + 0.25:
		var from := (r.hit_from if r.hit_from.is_finite() else _blow_from(b)) - b.pos
		body.flinch(from, 1.7)
		body.poke(-2.0 if less_motion else -4.5)
		r.flash = 0.44
		_burst(b, -from.normalized(), 12 if leader else 9)
		if leader: shook.emit(1.6)
		r.hit_from = Vector2.INF
	r.hurt_was = b.hurt
	# full after eating: one small hop
	var eats := b.do == WildSim.Do.EAT
	if r.eating and not eats and b.food >= 0.98 and not less_motion: r.glee = 0.55
	r.eating = eats
	if r.glee > 0.0:
		r.glee -= step_dt
		if r.glee <= 0.0 and r.hop < 0.0: r.hop = 0.0
	if b.swims: r.drip = 0.6
	elif r.drip > 0.0 and b.out < -0.2 and not b.up:
		r.drip -= step_dt
		if r.drip <= 0.0: body.shake_off()
	body.step(step_dt)
	var hurt := snappedf(b.hurt, 0.05)
	# two hard blinks of red; above 1 the skin goes further towards it
	if r.flash > 0.0:
		r.flash -= step_dt
		if less_motion: hurt = maxf(hurt, 0.9 if r.flash > 0.22 else 0.0)
		else: hurt = 1.6 if r.flash > 0.32 or (r.flash < 0.22 and r.flash > 0.08) else 0.1
	if hurt != r.hurt:
		r.hurt = hurt
		body.mi.set_instance_shader_parameter("hurt", hurt)
	var dim := 0.35 if old else (0.45 if b.hidden > 0.0 else 0.0)
	if dim != r.dark:
		r.dark = dim
		body.mi.set_instance_shader_parameter("dark", dim)


## Where one of them stands when the egg opens: round the nest, on the side the camera is on, with the middle left free. INF before the camera is known.
func _round_nest(b: WildSim.Beast) -> Vector2:
	if not win_side.is_finite() or b.role != WildSim.Role.PACK or b.do == WildSim.Do.OLD or not b.alive(): return Vector2.INF
	if _win_at.is_empty():
		var all := sim.pack()
		var turn := {}
		for q in all: turn[q.id] = win_side.angle_to(q.pos - sim.isl.goal)
		all.sort_custom(func(p: WildSim.Beast, q: WildSim.Beast) -> bool: return turn[p.id] < turn[q.id])      # nobody crosses anybody's way
		var n := all.size()
		for i in n:
			var left := i < n / 2
			var k := float(n / 2 - i) if left else float(i - n / 2 + 1)
			var most := maxi(n / 2, n - n / 2)
			var a := (0.42 + 1.35 * (k - 1.0) / maxf(most, 3.0)) * (-1.0 if left else 1.0)
			_win_at[all[i].id] = sim.isl.goal + win_side.normalized().rotated(a) * (2.05 + 0.12 * (i % 2))
	return _win_at.get(b.id, Vector2.INF)


## A step towards its place at the win: first out to the ring, then along it, so that nobody walks through the nest. Whoever comes late runs.
func _to_place(from: Vector2, place: Vector2, dt: float) -> Vector2:
	var o := sim.isl.goal
	var a := from - o
	var b := place - o
	var turn := a.angle_to(b)
	var pace := clampf(from.distance_to(place) / maxf(2.2 - _win, 0.4), 1.7, 4.5) * dt
	if absf(turn) < 0.35 or a.length() < 0.1: return from.move_toward(place, pace)
	if absf(a.length() - b.length()) > 0.3: return o + a.normalized() * move_toward(a.length(), b.length(), pace)
	return o + a.rotated(signf(turn) * minf(pace / a.length(), absf(turn)))


## The egg opens: everybody turns to it, and when the part is out they hop, each in its own time. Returns the height of the hop.
func _joy(r: Rec, b: WildSim.Beast, dt: float) -> float:
	var to := sim.isl.goal - r.pos
	r.body.yaw = lerp_angle(b.yaw, atan2(-to.x, -to.y), smoothstep(0.0, 0.7, _win - 0.08 * (b.id % 5)))
	r.body.wag = clampf(_win - 1.2, 0.0, 1.0)
	if less_motion or _win < OPENS * 0.62: return 0.0
	r.joy += dt
	var beat := 0.52 + 0.05 * (b.id % 4)
	var t := fposmod(r.joy + 0.31 * (b.id % 7), beat * 2.6)          # a hop, then a breath
	if t > beat: return 0.0
	if t + dt > beat: r.body.poke(-1.6)
	return sin(PI * t / beat) * (0.16 + 0.05 * (b.id % 3))


## Where a blow without a known sender came from: the nearest stranger, or straight ahead.
func _blow_from(b: WildSim.Beast) -> Vector2:
	var best := b.pos + Vector2(-sin(b.yaw), -cos(b.yaw))
	var d := 2.5
	for q in sim.beasts:
		if q.role == b.role or not q.alive() or q.pos.distance_to(b.pos) > d: continue
		d = q.pos.distance_to(b.pos)
		best = q.pos
	return best


## A foot has landed: on dry clay it leaves a print, in the water it makes a ring.
func _steps_on(at: Vector3, _limb: int, strength: float, r: Rec) -> void:
	var b := sim.get_beast(r.id)
	if b == null or b.up: return
	if b.wade < 0.03 and studio.look.level > Look.Q.LIGHT:
		var n := sim.isl.node_at(at.x, at.z)
		if sim.isl.rock[n] == 0 and not land.is_bog(Vector2(at.x, at.z)): _prints.press(at, b.yaw, PAW * b.size * r.scale, strength)
	if b.wade < 0.06: return
	ring(Vector2(at.x, at.z), clampf(strength * 0.45, 0.12, 0.6))
	if strength > 0.7: splash(Vector2(at.x, at.z), 3, 0.9, 0.4)


## In the middle of a shake: drops fly off the back.
func _shakes(at: Vector3) -> void:
	_fish.splash(Vector2(at.x, at.z), 10, 0.12, 1.3, 1.1, at.y)


func _head(id: int) -> Vector3:
	var b := body_of(id)
	return b.head_at() if b and b.flesh else Vector3.INF


func _look(r: Rec, b: WildSim.Beast, cam: Camera3D) -> Vector3:
	if _win >= 0.0 and r.role == WildSim.Role.PACK:                       # the egg, then what comes out of it
		return goal_at() + Vector3.UP * lerpf(1.1, GoalView.RISE_TO, smoothstep(OPENS * 0.45, OPENS * 0.85, _win))
	match r.role:
		WildSim.Role.HUNTER:
			return _head(b.prey) if b.prey >= 0 and b.mind in [WildSim.Mind.STALK, WildSim.Mind.RUSH, WildSim.Mind.GUARD] else Vector3.INF
		WildSim.Role.GRAZER:
			for q in sim.beasts:
				if q.role != WildSim.Role.GRAZER and q.alive() and q.pos.distance_to(b.pos) < 3.5: return _head(q.id)
			return Vector3.INF
	if b == sim.leader:
		var near: WildSim.Beast = null
		var d := 2.2
		for q in sim.beasts:
			if q.role == WildSim.Role.PACK or not q.alive(): continue
			var dd := q.pos.distance_to(b.pos)
			if dd < d:
				d = dd
				near = q
		if near: return _head(near.id)
		var fwd := -cam.global_basis.z
		return r.body.head_at() + Vector3(fwd.x, fwd.y * 0.6, fwd.z).normalized() * 3.0
	for q in sim.beasts:
		if q.role == WildSim.Role.HUNTER and q.alive() and q.pos.distance_to(b.pos) < 5.0: return _head(q.id)
	return _head(sim.leader.id) if sim.leader else Vector3.INF


## Death: it goes limp, then its clay runs into a flat drop and is gone.
func _melt(r: Rec, dt: float) -> void:
	r.dead += dt
	var body := r.body
	if body == null:
		_recs.erase(r.id)
		return
	var was := r.dead - dt
	body.limp = clampf(r.dead / 0.5, 0.0, 1.0)
	body.vel = Vector2.ZERO
	body.look = Vector3.INF
	body.air = maxf(body.air - dt, 0.0)
	body.step(dt)
	if was < 0.45 and r.dead >= 0.45:
		_splats.add(r.pos, FleshBody.vivid(r.kin.looks.base), 0.34 * r.scale * body.size / WildSim.S)
	if r.dead > 0.45:
		body.size = WildSim.S * r.scale * maxf(1.0 - (r.dead - 0.45) / 0.35, 0.01)
		body.step(0.001)
	if r.dead > 0.8: _drop(r)


func _hang(r: Rec, dt: float) -> void:
	if r.body == null or int(sim.bird.state) != 3:
		_drop(r)
		return
	var hold := _bird.claws()
	r.body.at = hold.origin
	r.body.ground = Callable()
	r.body.air = 0.0
	r.body.limp = 0.3
	r.body.scared = 1.0
	r.body.step(dt)


func _drop(r: Rec) -> void:
	if r.body: r.body.queue_free()
	_recs.erase(r.id)


# ------------------------------------------------------------------ bushes and berries

func _leaves(kind: int) -> ArrayMesh:
	var clay := BirdView.Clay.new()
	var light := Color(1, 0, 0)
	if kind == 0:
		for i in 7:
			var a := TAU * i / 6.0
			var out := 0.20 if i < 6 else 0.0
			var p := Vector3(cos(a) * out * 0.9, 0.07 if i < 6 else 0.16, sin(a) * out * 0.9)
			clay.ball(p, 0.13 if i < 6 else 0.15, Color(0.35 * float(i % 3), 0, 0), Vector2.ZERO, 2)
		for i in 5:
			var a := TAU * (i + 0.5) / 5.0
			clay.sausage([Vector3(cos(a) * 0.25, 0.10, sin(a) * 0.25), Vector3(cos(a) * 0.40, 0.17, sin(a) * 0.40), Vector3(cos(a) * 0.50, 0.11, sin(a) * 0.50)], [0.035, 0.070, 0.015], Vector2(1.0, 0.35), light, light)
	elif kind == 1:
		clay.sausage([Vector3(0.0, -0.04, 0.0), Vector3(0.05, 0.22, 0.0), Vector3(0.02, 0.42, 0.04), Vector3(-0.05, 0.54, 0.02)], [0.060, 0.048, 0.040, 0.046], Vector2.ONE, Color(0.25, 0.2, 0), Color(0.25, 0.2, 0))
		for i in 4:
			var a := TAU * i / 4.0 + 0.4
			var h := 0.10 + 0.10 * (i % 3)
			clay.sausage([Vector3(0.03, h, 0.0), Vector3(cos(a) * 0.16, h + 0.08, sin(a) * 0.16), Vector3(cos(a) * 0.30, h + 0.02, sin(a) * 0.30)], [0.025, 0.070, 0.012], Vector2(1.0, 0.35), light, light)
		clay.ball(Vector3(-0.05, 0.55, 0.02), 0.075, light, Vector2.ZERO, 2)
	else:
		for i in 6:
			var a := TAU * i / 6.0
			clay.sausage([Vector3(cos(a) * 0.08, 0.02, sin(a) * 0.08), Vector3(cos(a) * 0.30, 0.07, sin(a) * 0.30), Vector3(cos(a) * 0.46, 0.015, sin(a) * 0.46)], [0.030, 0.085, 0.014], Vector2(1.0, 0.25), light, Color(0, 0, 0))
	return clay.mesh()


func _nut() -> ArrayMesh:
	var clay := BirdView.Clay.new()
	clay.ball(Vector3(0, 0.0, 0), 0.085, Color(0, 0, 0), Vector2.ZERO, 2)
	clay.ball(Vector3(0, 0.055, 0), 0.062, Color(1, 0, 0), Vector2.ZERO, 2)
	clay.sausage([Vector3(0, 0.10, 0), Vector3(0.02, 0.15, 0)], [0.022, 0.012], Vector2.ONE, Color(1, 0, 0), Color(1, 0, 0))
	return clay.mesh()


func _berry_at(kind: int, k: int, turn: float) -> Vector3:
	var a := turn + TAU * k / BERRIES
	match kind:
		0: return Vector3(cos(a) * 0.27, 0.19 + 0.05 * (k % 2), sin(a) * 0.27)
		1: return Vector3(-0.05 + cos(a) * 0.09, 0.49 + 0.05 * (k % 2), 0.02 + sin(a) * 0.09)
	return Vector3(cos(a) * 0.24, 0.025, sin(a) * 0.24)


func _build_bushes() -> void:
	var fallback := SphereMesh.new()
	fallback.radius = 0.13
	fallback.height = 0.26
	var n := sim.isl.food.size()
	var count := [0, 0, 0]
	_berry_slot.resize(n)
	for i in n:
		var kind := sim.isl.food_kind[i]
		if kind > 2: continue                  # mussels: SeaLife shows them
		_berry_slot[i] = count[kind]
		count[kind] += 1
	var leaf_mats: Array[ShaderMaterial] = [
		_leaf_mat(Color(0.28, 0.55, 0.30), Color(0.56, 0.74, 0.30)),
		_leaf_mat(Color(0.30, 0.52, 0.24), Color(0.60, 0.72, 0.28)),
		_leaf_mat(Color(0.52, 0.56, 0.22), Color(0.74, 0.66, 0.28))]
	_berry_mat = [
		_clay_mat(Color(0.90, 0.24, 0.32), Color(0.46, 0.62, 0.26), 0.42),
		_clay_mat(Color(0.58, 0.20, 0.62), Color(0.46, 0.62, 0.26), 0.42),
		_clay_mat(Color(0.63, 0.40, 0.21), Color(0.33, 0.19, 0.12), 0.55)]
	for m in _berry_mat: m.set_shader_parameter("turns", 0.0)
	var meshes: Array[Mesh] = [land.load_mesh("berry", fallback), land.load_mesh("berry", fallback), _nut()]
	var leaves: Array[MultiMesh] = []
	_leaf_base.clear()
	_bush_shake.clear()
	_berry_mm.clear()
	for kind in 3:
		leaves.append(_mm(_leaves(kind), maxi(count[kind], 1), leaf_mats[kind]))
		_berry_mm.append(_mm(meshes[kind], maxi(count[kind], 1) * BERRIES, _berry_mat[kind]))
	_leaf_mm = leaves
	_berry_s.resize(n * BERRIES)
	_berry_base.resize(n * BERRIES)
	for i in n:
		var kind := sim.isl.food_kind[i]
		if kind > 2: continue
		var p := sim.isl.food[i]
		var y := land.real_ground(p)
		var turn := i * 1.7
		_leaf_base[i] = Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * 0.92), Vector3(p.x, y - 0.01, p.y))
		leaves[kind].set_instance_transform(_berry_slot[i], _leaf_base[i])
		for k in BERRIES:
			var sc := 0.66 if kind < 2 else 1.05
			var at := Vector3(p.x, y, p.y) + _berry_at(kind, k, turn + 0.6)
			_berry_base[i * BERRIES + k] = Transform3D(Basis(Vector3.UP, i + k * 2.0).scaled(Vector3.ONE * sc), at)
			_berry_s[i * BERRIES + k] = -1.0


func _bushes(dt: float) -> void:
	for i in sim.isl.food.size():
		if sim.isl.food_kind[i] > 2: continue
		var left := sim.food_left[i]
		# pulled at, it sways to and fro
		var shaking := _bush_shake.has(i)
		var lean := Basis()
		var foot := Vector3.ZERO
		if shaking:
			var t: float = float(_bush_shake[i]) - dt
			_bush_shake[i] = t
			var amp := maxf(t, 0.0) / SWAY * (0.09 if less_motion else 0.26)
			lean = Basis(Vector3(1, 0, 0.6).normalized(), sin(t * 38.0) * amp)
			foot = _leaf_base[i].origin
			var at := Transform3D(lean * _leaf_base[i].basis, foot)
			_leaf_mm[sim.isl.food_kind[i]].set_instance_transform(_berry_slot[i], at)
			if t <= 0.0: _bush_shake.erase(i)
		for k in BERRIES:
			var j := i * BERRIES + k
			var want := 1.0 if k < left else 0.0
			var s := _berry_s[j]
			if s == want and not shaking: continue
			# eaten ones pop off at once, new ones swell back
			s = want if s < 0.0 or want == 0.0 else move_toward(s, want, dt * 0.8)
			_berry_s[j] = s
			var t := _berry_base[j]
			t.basis = t.basis.scaled(Vector3.ONE * s)
			if shaking: t = Transform3D(lean * t.basis, foot + lean * (t.origin - foot))
			_berry_mm[sim.isl.food_kind[i]].set_instance_transform(_berry_slot[i] * BERRIES + k, t)


## A bit of earth thrown up by digging hands.
func _earth(p: Vector2) -> void:
	_crumb({"from": Vector3(p.x, ground_at(p) + 0.05, p.y), "t": 0.0, "life": randf_range(0.35, 0.6), "size": randf_range(0.03, 0.055),
		"vel": Vector3(randf_range(-0.7, 0.7), randf_range(1.0, 2.0), randf_range(-0.7, 0.7)), "colour": Color(0.36, 0.25, 0.17).srgb_to_linear()})


## A crumb of ground breaks off under its front and drops into the hole.
func _rim_crumb(at: Vector2, b: WildSim.Beast, hole := Vector2.INF) -> void:
	var way := (hole - at).normalized() if hole.is_finite() else Vector2(-sin(b.yaw), -cos(b.yaw))
	# to either side of it: straight under its front the body would hide them from the camera behind
	var side := way.orthogonal() * (randf_range(0.28, 0.46) if randf() < 0.5 else randf_range(-0.46, -0.28))
	var from := at + way * 0.16 + side + Vector2(randf_range(-0.05, 0.05), randf_range(-0.05, 0.05))
	_crumb({"from": Vector3(from.x, ground_at(from) + 0.07, from.y), "t": 0.0, "life": randf_range(0.4, 0.7), "size": randf_range(0.022, 0.042),
		"vel": Vector3(way.x * randf_range(0.1, 0.5), randf_range(0.2, 0.9), way.y * randf_range(0.1, 0.5)), "colour": Color(0.46, 0.30, 0.20).srgb_to_linear()})


## A ring of pale clay that spreads and fades. A negative delay makes it come later than the others.
func _ring(p: Vector2, y: float, delay: float, reach: float, life: float, colour := Color(0.97, 0.94, 0.86)) -> void:
	_ring_list.append({"p": p, "y": y, "t": delay, "reach": reach, "life": life, "colour": colour})
	if _ring_list.size() > RINGS: _ring_list.pop_front()


## The rings, the larders a nose and arms can find, and the spikes in the air.
func _pair_things(dt: float) -> void:
	for i in RINGS:
		var colour := Color(1, 1, 1, 0)
		var at := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
		if i < _ring_list.size():
			var q := _ring_list[i]
			q.t = float(q.t) + dt
			var u := clampf(float(q.t) / float(q.life), 0.0, 1.0)
			if float(q.t) > 0.0 and u < 1.0:
				var rad := float(q.reach) * (1.0 - (1.0 - u) * (1.0 - u))
				var p: Vector2 = q.p
				at = Transform3D(Basis().scaled(Vector3(rad, 0.5, rad)), Vector3(p.x, float(q.y), p.y))
				colour = Color(q.colour, 0.85 * (1.0 - u))
		_pulses.set_instance_transform(i, at)
		_pulses.set_instance_color(i, colour)
	for i in range(_ring_list.size() - 1, -1, -1):
		if float(_ring_list[i].t) >= float(_ring_list[i].life): _ring_list.remove_at(i)
	# a dark swell over a larder, only for who can find it and only close by; dug out it lies flat
	var digs := sim.leader != null and sim.leader.kin.pair(Kin.Pair.DIG)
	for i in LARDERS:
		var at := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
		var colour := Color(1, 1, 1, 0)
		if digs and i < sim.larders.size():
			var p: Vector2 = sim.larders[i].p
			var far := sim.leader.pos.distance_to(p)
			if far < 6.0:
				var used: bool = sim.larders[i].used
				var swell := 0.0 if used or less_motion else 0.006 * sin(_time * 3.0 + i)
				at = Transform3D(Basis().scaled(Vector3(0.22, 0.02 if used else 0.065 + swell, 0.22)), Vector3(p.x, ground_at(p), p.y))
				colour = Color(0.66, 0.52, 0.37).srgb_to_linear() if used else Color(0.55, 0.40, 0.28).srgb_to_linear()
		_mounds.set_instance_transform(i, at)
		_mounds.set_instance_color(i, colour)
	for i in SPIKED:
		var at := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
		var colour := Color(1, 1, 1, 0)
		if i < sim.spikes.size():
			var q := sim.spikes[i]
			var p: Vector2 = q.p
			var way := Vector3((q.v as Vector2).x, float(q.vz), (q.v as Vector2).y).normalized()
			var side := way.cross(Vector3.UP).normalized()
			at = Transform3D(Basis(side * 0.045, way * 0.15, side.cross(way) * 0.045), Vector3(p.x, ground_at(p) + float(q.z), p.y))
			colour = FleshBody.vivid(sim.leader.kin.looks.second if sim.leader else Color.WHITE).srgb_to_linear()
		_spikes.set_instance_transform(i, at)
		_spikes.set_instance_color(i, colour)


## rich: how much this mouthful is worth to whoever eats it, which shows as larger or smaller bits.
func _crumbs_from(from: Vector2, kind: int, id: int, rich := 1.0) -> void:
	# low berries, high ones, nuts, meat, mussels
	var colour: Color = [Color(0.90, 0.24, 0.32), Color(0.58, 0.20, 0.62), Color(0.63, 0.40, 0.21), Color(0.92, 0.62, 0.58), Color(0.93, 0.66, 0.42)][clampi(kind, 0, 4)]
	var high: float = [0.3, 0.6, 0.08, 0.1, 0.14][clampi(kind, 0, 4)]
	for i in sim.isl.food.size():
		if kind != 3 and sim.isl.food_kind[i] <= 2 and sim.isl.food[i].distance_squared_to(from) < 0.0001:
			_bush_shake[i] = SWAY
			break
	# one big berry or bite into the mouth, and when the jaws have shut a few bits fall out of it
	var at := Vector3(from.x, ground_at(from) + high + 0.06, from.y)
	_crumb({"from": at, "id": id, "t": -0.04, "life": 0.30, "size": 0.075 * rich * rich, "up": 0.30, "colour": colour.srgb_to_linear()})
	for k in 3:
		var a := randf() * TAU
		_crumb({"from": Vector3.INF, "id": id, "t": -0.30 - 0.04 * k, "life": 0.4, "size": 0.042 * rich * rich, "vel": Vector3(cos(a) * 0.9, randf_range(1.3, 1.8), sin(a) * 0.9), "colour": colour.srgb_to_linear()})


## Clay knocked out of whoever was hit, in its own colour, away from the blow.
func _burst(b: WildSim.Beast, way: Vector2, count: int) -> void:
	var body := body_of(b.id)
	if body == null: return
	var colour := FleshBody.vivid(b.kin.looks.base).srgb_to_linear()
	var at := body.at + Vector3(0, body.air + maxf(body.size * 0.6, 0.12), 0)
	for k in count:
		var a := randf_range(-1.3, 1.3)
		var v := way.rotated(a) * randf_range(0.7, 1.9)
		_crumb({"from": at, "t": 0.0, "life": randf_range(0.35, 0.55), "size": randf_range(0.03, 0.055), "vel": Vector3(v.x, randf_range(0.7, 1.8), v.y), "colour": colour})


func _crumb(c: Dictionary) -> void:
	if _crumb_list.size() >= CRUMBS: _crumb_list.pop_front()
	_crumb_list.append(c)


# ------------------------------------------------------------------ small growth

## Pebbles, sprouts, buttons, flowers and curls, in loose drifts. Nothing here can be eaten or walked into.
func _build_litter() -> void:
	var one := Color(1, 0, 0)
	var none := Color(0, 0, 0)
	var pebble := BirdView.Clay.new()
	pebble.ball(Vector3(0, 0.014, 0), 0.034, none, Vector2.ZERO, 1)
	pebble.ball(Vector3(0.055, 0.010, 0.02), 0.022, one, Vector2.ZERO, 1)
	pebble.ball(Vector3(-0.02, 0.007, 0.055), 0.016, Color(0.5, 0, 0), Vector2.ZERO, 1)
	var sprout := BirdView.Clay.new()
	for i in 4:
		var a := TAU * i / 4.0 + 0.3
		var h := 0.10 + 0.035 * (i % 2)
		sprout.sausage([Vector3(cos(a) * 0.010, -0.01, sin(a) * 0.010), Vector3(cos(a) * 0.022, h * 0.6, sin(a) * 0.022), Vector3(cos(a) * 0.055, h, sin(a) * 0.055)], [0.013, 0.015, 0.005], Vector2(1.0, 0.55), none, one)
	var button := BirdView.Clay.new()
	for q: Array in [[Vector3(0, 0, 0), 1.0], [Vector3(0.075, 0, 0.03), 0.62], [Vector3(-0.03, 0, 0.07), 0.45]]:
		var p: Vector3 = q[0]
		var k: float = q[1]
		button.sausage([p + Vector3(0, -0.01, 0), p + Vector3(0.004, 0.075 * k, 0)], [0.016 * k, 0.012 * k], Vector2.ONE, none, none)
		button.ball(p + Vector3(0.004, 0.082 * k, 0), 0.036 * k, one, Vector2.ZERO, 1)
	var flower := BirdView.Clay.new()
	flower.sausage([Vector3(0, -0.01, 0), Vector3(0.012, 0.09, 0), Vector3(0.0, 0.16, 0.012)], [0.008, 0.007, 0.006], Vector2.ONE, none, none)
	for i in 5:
		var a := TAU * i / 5.0
		flower.ball(Vector3(cos(a) * 0.028, 0.165, 0.012 + sin(a) * 0.028), 0.019, one, Vector2.ZERO, 1)
	flower.ball(Vector3(0, 0.176, 0.012), 0.016, Color(0.25, 0, 0), Vector2.ZERO, 1)
	var curl := BirdView.Clay.new()
	var path: Array = [Vector3(0, -0.01, 0), Vector3(0.0, 0.09, 0), Vector3(0.0, 0.17, 0.01)]
	var thick: Array = [0.014, 0.012, 0.011]
	for i in range(1, 8):
		var a := 1.0 * i
		var out := 0.042 - 0.0045 * i
		path.append(Vector3(0, 0.185 + sin(a) * out, 0.05 - cos(a) * out))
		thick.append(0.010 - 0.0007 * i)
	curl.sausage(path, thick, Vector2.ONE, none, one)
	var defs: Array = [
		[pebble, Color(0.66, 0.62, 0.58), Color(0.90, 0.85, 0.76), 0.0],
		[sprout, Color(0.18, 0.52, 0.46), Color(0.72, 0.92, 0.66), 1.0],
		[button, Color(0.95, 0.90, 0.80), Color(0.97, 0.72, 0.50), 0.0],
		[flower, Color(0.30, 0.58, 0.40), Color(0.98, 0.95, 0.90), 1.0],
		[curl, Color(0.42, 0.56, 0.26), Color(0.88, 0.78, 0.34), 1.0]]
	var isl := sim.isl
	var r := Island.stream(isl.seed_text, "litter")
	var put := {}                          # Vector3i(tile x, tile z, kind) -> the ones in it: a tile out of sight costs nothing
	var drift := FastNoiseLite.new()
	drift.seed = isl.seed_text.hash() & 0x7fffffff
	drift.frequency = 0.16
	for i in 5200:
		var p := Vector2(r.randf_range(-21.0, 21.0), r.randf_range(-15.0, 15.0))
		var roll := r.randf()
		var turn := r.randf() * TAU
		var size := r.randf_range(0.75, 1.5)
		var n := isl.node_at(p.x, p.y)
		var thickly := drift.get_noise_2d(p.x, p.y)
		if thickly < r.randf_range(-0.25, 0.45): continue
		if isl.land[n] == 0 or isl.coast[n] < 0.5 or isl.steep[n] > 1.0 or isl.bog[n] > 0.02 or isl.rock[n] == 1: continue
		if _taken(p): continue
		# every drift has its own kind, with some of the others in it
		var kind := int(floorf((drift.get_noise_2d(p.x * 0.7 + 91.0, p.y * 0.7) + 0.5) * 5.0)) if roll < 0.62 else int(roll * 50.0)
		kind = posmod(kind, 5)
		var tile := Vector3i(floori(p.x / LITTER_TILE), floori(p.y / LITTER_TILE), kind)
		if not put.has(tile): put[tile] = []
		put[tile].append([Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), Vector3(p.x, land.real_ground(p) - 0.004, p.y)), Color(r.randf(), 0, 0.15, 0)])
	var meshes: Array[ArrayMesh] = []
	var mats: Array[ShaderMaterial] = []
	for def: Array in defs:
		meshes.append((def[0] as BirdView.Clay).mesh())
		var mat := _leaf_mat(def[1], def[2]) if def[3] > 0.0 else _clay_mat(def[1], def[2])
		mat.set_shader_parameter("bend", def[3])
		if def[0] != pebble: mat.set_shader_parameter("ducks", 1.0)
		mats.append(mat)
	for tile: Vector3i in put:
		var list: Array = put[tile]
		var mm := _mm(meshes[tile.z], list.size(), mats[tile.z])
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_custom_data(i, list[i][1])
		var node: MultiMeshInstance3D = get_child(get_child_count() - 1)
		node.custom_aabb = AABB(Vector3(tile.x * LITTER_TILE - 0.3, -5, tile.y * LITTER_TILE - 0.3), Vector3(LITTER_TILE + 0.6, 12, LITTER_TILE + 0.6))
		node.visibility_range_end = 26.0
		node.visibility_range_end_margin = 6.0
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF        # far off they fade, they do not blink out


func _taken(p: Vector2) -> bool:
	if p.distance_to(sim.isl.nest) < 1.0 or p.distance_to(sim.isl.goal) < 1.6: return true
	if sim.isl.barrier in [Kin.MOUTH, Kin.LEGS, Kin.ARMS, Kin.TAIL, Kin.WINGS] and absf(p.x - sim.isl.band_x(p.y)) < Island.BAND_HALF[sim.isl.barrier] + 0.3: return true
	for q in sim.isl.sites:
		if p.distance_to(q) < 1.5: return true
	for q in sim.isl.food:
		if p.distance_to(q) < 0.5: return true
	for q in sim.isl.boulders:
		if p.distance_to(Vector2(q.x, q.y)) < q.z + 0.05: return true
	return false


# ------------------------------------------------------------------ things and meat

func _build_things() -> void:
	var stone := BirdView.Clay.new()
	stone.ball(Vector3.ZERO, 0.075, Color(0, 0, 0), Vector2.ZERO, 2)
	stone.ball(Vector3(0.04, 0.02, 0.01), 0.048, Color(1, 0, 0), Vector2.ZERO, 2)
	var stick := BirdView.Clay.new()
	stick.sausage([Vector3(-0.17, 0.0, 0.0), Vector3(-0.02, 0.01, 0.02), Vector3(0.17, 0.0, -0.01)], [0.034, 0.028, 0.022], Vector2.ONE, Color(0, 0, 0), Color(1, 0, 0))
	stick.sausage([Vector3(0.0, 0.01, 0.01), Vector3(0.07, 0.03, 0.09)], [0.022, 0.014])
	var meshes: Array[ArrayMesh] = [stone.mesh(), stick.mesh()]
	var mats: Array[ShaderMaterial] = [_clay_mat(Color(0.60, 0.57, 0.55), Color(0.76, 0.72, 0.66)), _clay_mat(Color(0.55, 0.34, 0.20), Color(0.80, 0.60, 0.40))]
	for q in sim.things:
		var k := int(q.kind) % 2
		var mi := _part(meshes[k], mats[k])
		_things.append(mi)
	var meat := BirdView.Clay.new()
	meat.ball(Vector3(-0.02, 0.09, 0), 0.115, Color(0, 0, 0), Vector2.ZERO, 3)
	meat.ball(Vector3(0.06, 0.08, 0), 0.08, Color(0, 0, 0), Vector2.ZERO, 2)
	meat.sausage([Vector3(0.08, 0.08, 0), Vector3(0.24, 0.07, 0)], [0.030, 0.026], Vector2.ONE, Color(1, 0, 0), Color(1, 0, 0))
	for s: float in [-1.0, 1.0]:
		meat.ball(Vector3(0.25, 0.07, s * 0.028), 0.038, Color(1, 0, 0), Vector2.ZERO, 2)
	_meat_mesh = meat.mesh()
	_meat_mat = _clay_mat(Color(0.95, 0.67, 0.62), Color(0.97, 0.93, 0.83), 0.55)
	_meat_mat.set_shader_parameter("turns", 0.0)


func _stuff(dt: float) -> void:
	for i in _things.size():
		var q := sim.things[i]
		var n := _things[i]
		var by := int(q.by)
		var p: Vector2 = q.p
		var at := Vector3(p.x, ground_at(p) + float(q.z) + 0.03, p.y)
		if by >= 0:
			var b := body_of(by)
			if b and b.flesh:
				at = b.mouth_at() + Vector3(0, -0.06, 0)
				n.rotation = Vector3(0, b.yaw, 0)
		elif by <= -2: n.rotate(Vector3(0.7, 0.7, 0.0).normalized(), dt * 12.0)
		n.position = at
	var keep := {}
	for m in sim.meats:
		var p: Vector2 = m.p
		var key := str(m.get("id", p))
		keep[key] = true
		if not _meats.has(key):
			var mi := _part(_meat_mesh, _meat_mat)
			mi.position = Vector3(p.x, ground_at(p), p.y)
			mi.rotation.y = p.x * 9.0
			_meats[key] = mi
		var node: Node3D = _meats[key]
		node.position = Vector3(p.x, ground_at(p), p.y)
		var carrier := body_of(int(m.by)) if m.has("by") else null
		if carrier and carrier.flesh: node.position = carrier.mouth_at() + Vector3(0, -0.08, 0)
		node.scale = Vector3.ONE * lerpf(0.45, 1.0, clampf(float(m.left) / 4.0, 0.0, 1.0))
	for key: String in _meats.keys():
		if keep.has(key): continue
		(_meats[key] as Node3D).queue_free()
		_meats.erase(key)
	for f in _finds:
		if not is_instance_valid(f): continue
		var p := Vector2(f.position.x, f.position.z)
		f.position.y = ground_at(p)
		f.visible = land.revealed(p) > 0.6 or f.visible
		if f.visible: f.update(dt, less_motion)


func _build_finds() -> void:
	for f in sim.finds:
		if f.taken: continue
		var v := FindView.make(int(f.kind), sim.kins[sim.kins.size() - 1].looks)
		add_child(v)
		v.position = Vector3((f.p as Vector2).x, 0, (f.p as Vector2).y)
		v.scale = Vector3.ONE * 0.7
		_finds.append(v)


# ------------------------------------------------------------------ places for nests

## A dashed circle draped on the ground round `at`.
func _dashed_circle(at: Vector2, radius: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var y0 := land.real_ground(at)
	const DASHES := 24
	for pass_k in 2:
		# a groove pressed into the clay: a soft shadow and the light on its outer edge
		var half := 0.005 if pass_k == 0 else 0.007
		var off := 0.012 if pass_k == 0 else 0.0
		var colour := Color(1.0, 0.96, 0.88, 0.24) if pass_k == 0 else Color(0.27, 0.17, 0.13, 0.30)
		for d in DASHES:
			for s in 5:
				var quad: Array[Vector3] = []
				for q in 2:
					var a := TAU * (d + 0.6 * (s + q) / 5.0) / DASHES
					for side: float in [-1.0, 1.0]:
						var p := at + Vector2.from_angle(a) * (radius + off + side * half)
						quad.append(Vector3(p.x - at.x, land.real_ground(p) - y0 + 0.02 + 0.004 * pass_k, p.y - at.y))
				for k: int in [0, 1, 2, 2, 1, 3]:
					v.append(quad[k])
					c.append(colour)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_sites() -> void:
	var dish := BirdView.Clay.new()
	var path: Array = []
	var radii: Array = []
	for i in 29:
		var a := TAU * i / 28.0
		path.append(Vector3(cos(a) * 0.46, -0.015, sin(a) * 0.46))
		radii.append(0.055)
	dish.sausage(path, radii, Vector2(1.0, 0.7))
	var mesh := dish.mesh()
	var mat := _clay_mat(Color(0.80, 0.62, 0.45), Color(0.92, 0.80, 0.66), 0.78)
	var ink := _shader_mat("ring")
	ink.render_priority = 1
	_nest_mesh = _woven()
	_nest_mat = _clay_mat(Color(0.72, 0.50, 0.34), Color(0.93, 0.78, 0.55), 0.76)
	for m: ShaderMaterial in [mat, _nest_mat]: m.set_shader_parameter("turns", 0.0)
	_nest_node(sim.isl.nest, -1, 0.6)
	for i in sim.isl.sites.size():
		var p := sim.isl.sites[i]
		var node := Node3D.new()
		node.position = Vector3(p.x, land.real_ground(p), p.y)
		add_child(node)
		_part(mesh, mat, node)
		var line := _part(_dashed_circle(p, 0.72), ink, node)
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rings.append(node)
		_ring_line.append(line)
		match sim.site_kind[i]:
			WildSim.Site.BERRIES: _bower(p)
			WildSim.Site.WARM: _embers(p)


## The nest place with food: canes bent over it from three sides, heavy with berries.
func _bower(p: Vector2) -> void:
	var leaf := _leaf_mat(Color(0.28, 0.55, 0.30), Color(0.56, 0.74, 0.30))
	var fruit := _clay_mat(Color(0.90, 0.24, 0.32), Color(0.98, 0.52, 0.44), 0.42)
	var canes := BirdView.Clay.new()
	var hung := BirdView.Clay.new()
	var wood := Color(0.1, 0, 0)
	var green := Color(1, 0, 0)
	for i in 6:
		var a := TAU * i / 6.0 + 0.35
		var high := 0.95 if i % 2 == 0 else 0.72
		var path: Array = []
		for k in 7:
			var u := k / 6.0
			var out := lerpf(1.32, 0.62, u * u)
			var q := p + Vector2.from_angle(a + 0.25 * u) * out
			path.append(Vector3(q.x - p.x, land.real_ground(q) - land.real_ground(p) - 0.04 + high * sin(u * 2.2), q.y - p.y))
		canes.sausage(path, [0.042, 0.038, 0.034, 0.030, 0.026, 0.022, 0.016], Vector2.ONE, wood, green)
		for k in range(2, 7):
			var at: Vector3 = path[k]
			var side := Vector3(-sin(a), 0, cos(a)) * (1.0 if k % 2 == 0 else -1.0)
			canes.sausage([at, at + side * 0.12 + Vector3(0, 0.05, 0), at + side * 0.24], [0.02, 0.06, 0.012], Vector2(1.0, 0.35), green, green)
			for j in 2:
				hung.ball(at + Vector3(0, -0.10 - 0.07 * j, 0) - side * 0.04 * j, 0.062 - 0.008 * j, Color(0.3 * j, 0, 0), Vector2.ZERO, 2)
	var node := Node3D.new()
	node.position = Vector3(p.x, land.real_ground(p), p.y)
	add_child(node)
	_part(canes.mesh(), leaf, node)
	_part(hung.mesh(), fruit, node)


## The warm nest place: the ground is dark and split, there is fire in the cracks and steam over them.
func _embers(p: Vector2) -> void:
	var crust := BirdView.Clay.new()
	var fire := BirdView.Clay.new()
	var y0 := land.real_ground(p)
	var node := Node3D.new()
	node.position = Vector3(p.x, y0, p.y)
	add_child(node)
	for i in 9:
		var a := TAU * i / 9.0
		var out := 1.12 + 0.16 * (i % 3)
		var q := p + Vector2.from_angle(a) * out
		var at := Vector3(q.x - p.x, land.real_ground(q) - y0, q.y - p.y)
		var big := 0.15 + 0.045 * ((i * 2) % 3)
		var high := big * (0.75 + 0.35 * (i % 2))                # a little chimney with a fire in it
		var lean := Vector3(cos(a * 3.0), 0, sin(a * 3.0)) * big * 0.18
		crust.sausage([at - Vector3(0, 0.05, 0), at + Vector3(0, high * 0.45, 0) + lean * 0.5, at + Vector3(0, high, 0) + lean], [big * 0.95, big * 0.62, big * 0.40], Vector2.ONE, Color(0, 0, 0), Color(0.6, 0, 0))
		for k in 6:
			var b := TAU * k / 6.0 + a
			crust.ball(at + lean + Vector3(cos(b) * big * 0.36, high + big * 0.10, sin(b) * big * 0.36), big * 0.21, Color(0.8, 0, 0), Vector2.ZERO, 2)
		fire.ball(at + lean + Vector3(0, high + big * 0.16, 0), big * 0.32, Color(0, 0, 0), Vector2.ZERO, 2)
		var way := Vector2.from_angle(a + 0.22)
		var crack: Array = []
		for u: float in [0.70, 0.86, 1.02, 1.30, 1.55]:
			var c := p + way.rotated(0.07 * sin(u * 19.0 + i)) * u
			crack.append(Vector3(c.x - p.x, land.real_ground(c) - y0 + 0.008, c.y - p.y))
		fire.sausage(crack, [0.006, 0.017, 0.012, 0.015, 0.004], Vector2(1.0, 0.7))
	_part(crust.mesh(), _clay_mat(Color(0.30, 0.23, 0.24), Color(0.46, 0.34, 0.31), 0.85), node)
	var hot := StandardMaterial3D.new()
	hot.albedo_color = Color(1.0, 0.42, 0.14)
	hot.emission_enabled = true
	hot.emission = Color(1.0, 0.36, 0.08)
	hot.emission_energy_multiplier = 1.5
	_part(fire.mesh(), hot, node).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 14
	puff.rings = 7
	for i in 9:
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.97, 0.92, 0.0)
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = 0.25
		var mi := _part(puff, m, node)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 24.0
		var q := p + Vector2.from_angle(TAU * i / 9.0) * (1.12 + 0.16 * (i % 3))
		_steam.append({"node": mi, "mat": m, "foot": Vector3(q.x - p.x, land.real_ground(q) - y0 + 0.2, q.y - p.y), "turn": fposmod(i * 0.37, 1.0)})


func _steams() -> void:
	for s in _steam:
		var u := fposmod(sim.time * 0.28 + float(s.turn), 1.0)
		var node: Node3D = s.node
		var drift := Vector3(sim.isl.wind_dir.x, 0, sim.isl.wind_dir.y) * 0.35 * u
		node.position = (s.foot as Vector3) + Vector3(0, 1.0 * u, 0) + drift
		node.scale = Vector3.ONE * lerpf(0.08, 0.30, u)
		(s.mat as StandardMaterial3D).albedo_color.a = 0.26 * sin(PI * pow(u, 0.6))


## A low ring as wide as the young need: two plaits of three clay rolls, one on the other. The rolls go over and under each other and never through.
static func _woven() -> ArrayMesh:
	var clay := BirdView.Clay.new()
	for level in 2:
		var turns := 8 - level                                # a whole number of plaits round the ring
		for roll in 3:
			var path: Array = []
			var thick: Array = []
			for i in 97:
				var a := TAU * i / 96.0
				var t := a * turns + TAU * roll / 3.0
				var out := 0.60 - 0.02 * level + 0.052 * sin(t)
				path.append(Vector3(cos(a) * out, 0.040 + 0.072 * level + 0.026 * sin(2.0 * t), sin(a) * out))
				thick.append(0.040 - 0.003 * level)
			var tone := Color([0.15, 0.45, 0.75][roll], 0, 0)
			clay.sausage(path, thick, Vector2.ONE, tone, tone)
	return clay.mesh()


func _nest_node(p: Vector2, key: int, built: float) -> void:
	var mi := _part(_nest_mesh, _nest_mat)
	mi.position = Vector3(p.x, land.real_ground(p), p.y)
	mi.scale = Vector3(1.0, maxf(built / 0.6, 0.01), 1.0)
	_walls[key] = {"node": mi, "t": built, "p": p}


func _nest_rises(at: Vector2) -> void:
	for i in sim.isl.sites.size():
		if sim.isl.sites[i] == at and not _walls.has(i): _nest_node(at, i, 0.0)


func _nests_step(dt: float) -> void:
	for n in sim.nests:
		var site := int(n.site)
		if site >= 0 and not _walls.has(site): _nest_rises(sim.isl.sites[site])
	for i in _rings.size():
		var p := sim.isl.sites[i]
		_rings[i].position.y = ground_at(p)
		_ring_line[i].visible = not _walls.has(i)
		if _ring_line[i].visible and sim.leader: _ring_line[i].set_instance_shader_parameter("clear", lerpf(1.0, 0.45, smoothstep(2.0, 7.0, sim.leader.pos.distance_to(p))))
	for i: int in _walls:
		var w: Dictionary = _walls[i]
		var node: Node3D = w.node
		w.t = minf(float(w.t) + dt, 0.6)
		var u := float(w.t) / 0.6
		var up := 1.0 - pow(1.0 - u, 3.0) + 0.15 * sin(PI * u)
		node.scale = Vector3(1.0, maxf(up, 0.01), 1.0)
		node.position.y = ground_at(w.p)


# ------------------------------------------------------------------ eggs

func _egg_node(kin: Kin, p: Vector2) -> Dictionary:
	var looks := kin.looks
	var cream := Color(0.98, 0.93, 0.82)
	var mat := GoalView.egg_material(FleshBody.vivid(looks.second).darkened(0.1), FleshBody.vivid(looks.base).darkened(0.25))
	mat.set_shader_parameter("shell_c", FleshBody.vivid(looks.base).lerp(cream, 0.45))
	mat.set_shader_parameter("inner_c", FleshBody.vivid(looks.base).lerp(cream, 0.15))
	mat.set_shader_parameter("cell", 0.34)
	var node := Node3D.new()
	node.position = Vector3(p.x, ground_at(p), p.y)
	node.rotation.y = p.x * 13.0
	add_child(node)
	var halves: Array[MeshInstance3D] = []
	for top in 2:
		var half := _part(GoalView.egg_half(top == 1), mat, node)
		half.scale = Vector3.ONE * (EGG_HIGH / GoalView.EGG_H)
		halves.append(half)
	return {"node": node, "mat": mat, "down": halves[0], "up": halves[1], "t": 0.0, "p": p}


func _eggs_step(dt: float) -> void:
	var keep := {}
	for q in sim.eggs:
		var p: Vector2 = q.p
		var key := str(p)
		keep[key] = true
		if not _eggs.has(key): _eggs[key] = _egg_node(q.kin, p)
		var e: Dictionary = _eggs[key]
		var node: Node3D = e.node
		var soon := 1.0 - clampf(float(q.t) / 3.0, 0.0, 1.0)
		e.t = float(e.t) + dt * lerpf(4.0, 22.0, soon)
		var tip := sin(float(e.t)) * (0.05 + 0.30 * soon) * (0.4 if less_motion else 1.0)
		node.position.y = ground_at(p) + absf(tip) * 0.03
		node.rotation.z = tip
		(e.mat as ShaderMaterial).set_shader_parameter("crack", clampf((0.9 - float(q.t)) / 0.8, 0.0, 1.0))
	for key: String in _eggs.keys():
		if keep.has(key): continue
		var e: Dictionary = _eggs[key]
		_eggs.erase(key)
		e.t = 0.0
		(e.mat as ShaderMaterial).set_shader_parameter("crack", 1.0)
		_shells.append(e)
	# the two halves fall aside, lie there and go
	for i in range(_shells.size() - 1, -1, -1):
		var e := _shells[i]
		e.t = float(e.t) + dt
		var t := float(e.t)
		var u := clampf(t / 0.4, 0.0, 1.0)
		var node: Node3D = e.node
		node.rotation.z = 0.0
		node.position.y = ground_at(e.p)
		var s := EGG_HIGH / GoalView.EGG_H
		var fade := 1.0 - clampf((t - 3.0) / 0.5, 0.0, 1.0)
		var up: MeshInstance3D = e.up
		var down: MeshInstance3D = e.down
		var hop := sin(PI * u) * 0.12
		up.transform = Transform3D(Basis(Vector3.BACK, -2.0 * u).scaled(Vector3.ONE * s * maxf(fade, 0.01)), Vector3(0.24 * u, hop + 0.11 * u, 0))
		down.transform = Transform3D(Basis(Vector3.BACK, 0.9 * u).scaled(Vector3.ONE * s * maxf(fade, 0.01)), Vector3(-0.17 * u, 0.02 * u, 0))
		if t > 3.5:
			node.queue_free()
			_shells.remove_at(i)


## The way back to the nest, as a trail of pale puffs that drifts towards it.
func _homing() -> void:
	var to := sim.way_home()
	for i in PUFFS:
		if not to.is_finite():
			_home.set_instance_color(i, Color(1, 1, 1, 0))
			continue
		var from := sim.leader.pos
		var way := (to - from).normalized()
		var f := fposmod(float(i) / PUFFS + _time * 0.14, 1.0)
		var d := 0.5 + f * minf(from.distance_to(to) - 0.5, 4.5)
		var p := from + way * d + way.orthogonal() * sin(d * 4.0 + _time * 2.0) * 0.10 * (0.4 if less_motion else 1.0)
		var s := 0.024 + 0.016 * sin(PI * f)
		_home.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s * 0.6, s)), Vector3(p.x, ground_at(p) + 0.05, p.y)))
		_home.set_instance_color(i, Color(0.95, 0.80, 0.62, 0.8 * sin(PI * f)))


## A small twinkle of two flat crosses that comes and goes over everything the leader picks out from far off.
func _glinting() -> void:
	var at := sim.glints()
	for i in GLINTS:
		var shine := 0.0
		var p := Vector2.ZERO
		if i < at.size():
			p = at[i]
			shine = pow(maxf(sin(_time * 2.6 + p.x * 3.1 + p.y * 2.3), 0.0), 3.0) if not less_motion else 0.6
		var high := ground_at(p) + 0.55
		for k in 2:
			var size := Vector3(0.085, 0.014, 0.014) * shine if k == 0 else Vector3(0.014, 0.085, 0.014) * shine
			_glint.set_instance_transform(i * 2 + k, Transform3D(Basis().scaled(size), Vector3(p.x, high, p.y)))
			_glint.set_instance_color(i * 2 + k, Color(1.0, 0.96, 0.70, 0.9 * shine))


# ------------------------------------------------------------------ crumbs, smell, echo

## A round ball of clay, fine enough to lie on the ground as a swell.
func _dome_mesh() -> Mesh:
	var dome := BirdView.Clay.new()
	dome.ball(Vector3.ZERO, 1.0, Color(1, 1, 1), Vector2.ZERO, 3)
	return dome.mesh()


func _build_small() -> void:
	var ball := BirdView.Clay.new()
	ball.ball(Vector3.ZERO, 1.0, Color(1, 1, 1), Vector2.ZERO, 1)
	var mesh := ball.mesh()
	_crumbs = _mm(mesh, CRUMBS, _shader_mat("splat"), true, false)
	_puffs = _mm(mesh, PUFFS, _shader_mat("ring"), true, false)
	_home = _mm(mesh, PUFFS, _shader_mat("ring"), true, false)
	_glint = _mm(mesh, GLINTS * 2, _shader_mat("ring"), true, false)
	var band := TorusMesh.new()
	band.inner_radius = 0.88
	band.outer_radius = 1.0
	band.rings = 40
	band.ring_segments = 6
	_pulses = _mm(band, RINGS, _shader_mat("ring"), true, false)
	_mounds = _mm(_dome_mesh(), LARDERS, _shader_mat("splat"), true, false)
	var thorn := CylinderMesh.new()
	thorn.top_radius = 0.0
	thorn.bottom_radius = 1.0
	thorn.height = 2.0
	thorn.radial_segments = 8
	_spikes = _mm(thorn, SPIKED, _shader_mat("splat"), true, true)
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(28.0, 28.0)
	sheet.subdivide_width = 90
	sheet.subdivide_depth = 90
	_echo_mat = land.make_ground_mat("gaze")
	_echo_mat.shader = load(SHADERS + "echo.gdshader")
	_echo = _part(sheet, _echo_mat)
	_echo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_echo.custom_aabb = AABB(Vector3(-15, -4, -15), Vector3(30, 14, 30))
	_echo.visible = false
	var pale := _shader_mat("ring")
	pale.render_priority = 3
	var arc := _crescent()
	for k in 5:
		var node := _part(arc, pale)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		_swipes.append({"node": node, "id": -1, "t": 9.0})
	_dash_node = MeshInstance3D.new()
	_dash_node.mesh = _dash_mesh
	_dash_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dash_node)
	for k in 2:
		var m := _shader_mat("ink")
		m.render_priority = 2 + k
		_dash_mats.append(m)


## A bite cuts a pale crescent through the air in front of the mouth, so that it can be seen from behind as well.
func _swipe(id: int) -> void:
	var s: Dictionary = _swipes[0]
	for q in _swipes: if float(q.t) > float(s.t): s = q
	s.id = id
	s.t = -0.05


func _swiping(dt: float) -> void:
	for s in _swipes:
		s.t = float(s.t) + dt
		var u := float(s.t) / SWIPE
		var body := body_of(int(s.id))
		var node: MeshInstance3D = s.node
		node.visible = u > 0.0 and u < 1.0 and body != null and body.flesh != null
		if not node.visible: continue
		var mouth := body.mouth_at()
		var long := Vector2(mouth.x - body.at.x, mouth.z - body.at.z).length() + 0.16 + 0.14 * body.size
		var out := 1.0 - pow(1.0 - u, 3.0)
		var tilt := Basis(Vector3.UP, body.yaw) * Basis(Vector3.RIGHT, 0.35)
		node.transform = Transform3D(tilt.scaled(Vector3.ONE * long * lerpf(0.75, 1.12, out)), Vector3(body.at.x, lerpf(body.at.y, mouth.y, 0.9), body.at.z))
		node.set_instance_shader_parameter("clear", (1.0 - smoothstep(0.5, 1.0, u)) * (1.0 if sim.leader and int(s.id) == sim.leader.id else 0.55))


# of radius 1, thick in the middle, open towards the back
static func _crescent() -> ArrayMesh:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	const N := 22
	for i in N:
		var quad: Array[Vector3] = []
		var tint: Array[Color] = []
		for q in 2:
			var a := lerpf(-1.05, 1.05, float(i + q) / N)
			var thick := cos(a / 1.05 * PI * 0.5)
			for side in 2:
				quad.append(Vector3(sin(a), 0.0, -cos(a)) * (1.0 - side * 0.34 * thick))
				tint.append(Color(1.0, 0.98, 0.93, smoothstep(0.0, 0.35, thick) * (1.0 if side == 0 else 0.12)))
		for k: int in [0, 1, 2, 2, 1, 3]:
			v.append(quad[k])
			c.append(tint[k])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _small(dt: float) -> void:
	_swiping(dt)
	for i in CRUMBS:
		var colour := Color(1, 1, 1, 0)
		var at := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
		if i < _crumb_list.size():
			var c := _crumb_list[i]
			c.t = float(c.t) + dt
			var t: float = c.t
			var u := clampf(t / float(c.life), 0.0, 1.0)
			var b := body_of(int(c.id)) if c.has("id") else null
			if t > 0.0 and u < 1.0:
				var p := Vector3.INF
				if not c.has("vel"):
					# into the mouth, in an arc
					if b and b.flesh: p = (c.from as Vector3).lerp(b.mouth_at(), u) + Vector3(0, sin(PI * u) * float(c.up), 0)
				else:
					if not (c.from as Vector3).is_finite() and b and b.flesh: c.from = b.mouth_at() + Vector3(0, 0.09, 0)
					if (c.from as Vector3).is_finite(): p = (c.from as Vector3) + (c.vel as Vector3) * t + Vector3(0, -4.0 * t * t, 0)
				if p.is_finite():
					at = Transform3D(Basis().scaled(Vector3.ONE * float(c.size) * (1.0 - 0.5 * u * u)), p)
					colour = c.colour
		_crumbs.set_instance_transform(i, at)
		_crumbs.set_instance_color(i, colour)
	for i in range(_crumb_list.size() - 1, -1, -1):
		if float(_crumb_list[i].t) >= float(_crumb_list[i].life): _crumb_list.remove_at(i)

	_glinting()
	_pair_things(dt)
	_homing()
	var to := sim.scent()
	for i in PUFFS:
		if not to.is_finite():
			_puffs.set_instance_color(i, Color(1, 1, 1, 0))
			continue
		var from := sim.leader.pos
		var way := (to - from).normalized()
		var f := fposmod(float(i) / PUFFS + _time * 0.18, 1.0)
		var d := 0.35 + 2.5 * f
		var p := from + way * d + way.orthogonal() * sin(d * 5.0 - _time * 3.0) * 0.14 * (0.4 if less_motion else 1.0)
		var s := 0.030 + 0.022 * sin(PI * f)
		_puffs.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s * 0.6, s)), Vector3(p.x, ground_at(p) + 0.06, p.y)))
		_puffs.set_instance_color(i, Color(0.98, 0.90, 0.55, 0.85 * sin(PI * f)))

	_echo_t += dt
	_echo.visible = _echo_t < 1.5
	if _echo.visible:
		_echo_mat.set_shader_parameter("radius", _echo_t * 9.5)
		_echo_mat.set_shader_parameter("strength", (1.0 - _echo_t / 1.5) * (0.5 if less_motion else 0.9))


# ------------------------------------------------------------------ wind and the bird

func _weather(dt: float) -> void:
	var warn := 0.0
	if sim.beat.kind == "gust" and float(sim.beat.t) < 0.0:
		warn = 1.0 - clampf(-float(sim.beat.t) / maxf(float(sim.beat.warn), 0.1), 0.0, 1.0)
	var storm := 0.75 if sim.isl.barrier == Kin.SPIKES else 0.0
	land.set_wind(maxf(maxf(sim.gust, warn * 0.35), storm * 0.6))
	var l := sim.leader
	var centre := Vector3(l.pos.x, 0, l.pos.y) if l else Vector3.ZERO
	barrier.step(dt, centre, l.kin.step(Kin.EYES) if l else 0, l.kin.step(Kin.FEELERS) if l else 0, sim.gust, warn,
		FleshBody.vivid(l.kin.looks.base) if l and l.kin.step(Kin.NOSE) >= 2 else Color(0, 0, 0, 0))
	land.set_gaze(sim.gaze, sim.gaze_on >= 0)
	_bird_step(dt)


## The sim's bird: 1 its shadow slides, 2 it dives, 3 it leaves, with somebody or not. The whole bird is drawn at half size about the strike point.
func _bird_step(dt: float) -> void:
	var state := int(sim.bird.state)
	var t := float(sim.bird.t)
	var carries := false
	for r: Rec in _recs.values():
		if r.carried: carries = true
	var show_state := BirdView.State.AWAY
	var k := 0.0
	match state:
		1:
			show_state = BirdView.State.CIRCLE
			_bird_at = sim.bird.p
		2:
			show_state = BirdView.State.DIVE
			k = t / 0.62
		3:
			show_state = BirdView.State.CARRY if carries else BirdView.State.STUCK
			k = t / 1.6
	var dir := float(sim.bird.dir)
	var heading := atan2(-cos(dir), -sin(dir))
	var pivot := Vector3(_bird_at.x, ground_at(_bird_at), _bird_at.y)
	_bird.scale = Vector3.ONE * 0.5
	_bird.position = pivot * 0.5
	_bird.show_at(dt, _bird_at, heading, show_state, k)
	var shadow: ShaderMaterial = _bird.get("_shadow_mat")
	if shadow:
		var cur: PackedFloat32Array = _bird.get("_cur")
		shadow.set_shader_parameter("radius", cur[BirdView.SR] * 0.30)
		shadow.set_shader_parameter("reach", 0.66)
		shadow.set_shader_parameter("rim_w", 0.28)
		shadow.set_shader_parameter("rim", cur[BirdView.RIM] * 0.6)
		shadow.set_shader_parameter("soft", 0.06)


# ------------------------------------------------------------------ the sea

## Who is in it, the rings, the fish, the mussels and the hunters' homes.
func _water(dt: float) -> void:
	for i in range(rings.size() - 1, -1, -1):
		rings[i].z += dt
		if rings[i].z > 2.2: rings.remove_at(i)
	bodies.clear()
	ways.clear()
	var wet: Array[WildSim.Beast] = []
	for b in sim.beasts:
		if b.alive() and not b.up and b.wade > 0.04: wet.append(b)
	if wet.size() > WATER_BODIES and sim.leader:
		var me := sim.leader.pos
		wet.sort_custom(func(a: WildSim.Beast, q: WildSim.Beast) -> bool: return a.pos.distance_squared_to(me) < q.pos.distance_squared_to(me))
		wet.resize(WATER_BODIES)
	for b in wet:
		var r: Rec = _recs.get(b.id)
		if r == null or r.body == null or r.body.flesh == null: continue
		bodies.append(Vector4(r.pos.x, r.pos.y, r.body.flesh.box.size.x * 0.42 * r.body.size, b.vel.length()))
		ways.append(b.vel.normalized() if b.vel.length() > 0.05 else Vector2(-sin(b.yaw), -cos(b.yaw)))
	_fish.show_at(dt, sim.fish, sim.isl)
	_homes.show_at(dt, sim.homes, _growl)
	_growl = -1
	_sea_life.show_at(dt, sim.food_left)
	_prints.step(dt, sim.wet, studio.look.bend <= 0.001 and studio.look.level > Look.Q.LIGHT)
	if _sea: _sea.step(dt, rings, bodies, ways, _fish.shade())


func _fish_bursts(p: Vector2, strength: float) -> void:
	ring(p, strength)
	shook.emit(strength)


# ------------------------------------------------------------------ day, night and heat

## The hour and the weather go to the look (studio.look), which owns the lamp, the sky and the air. What stays here is what shows through hills.
func _hour(dt: float) -> void:
	var was_heat := _heat
	_heat = move_toward(_heat, 1.0 if sim.heat > 0.0 else 0.0, dt * 3.0)
	_dark = move_toward(_dark, sim.dark, dt * 0.6) if dt < 5.0 else sim.dark
	# the haze starts behind the leader however far the camera has gone
	var back := 0.0
	if sim.leader: back = maxf(studio.rig.camera.global_position.distance_to(Vector3(sim.leader.pos.x, 0.0, sim.leader.pos.y)) - 3.0, 0.0)
	studio.look.weather(sim.rain, sim.wet, sim.season())
	studio.look.hour(_dark, sim.sun(), _heat, back)
	studio.look.focus = Vector3(sim.leader.pos.x, ground_at(sim.leader.pos) + 0.2, sim.leader.pos.y) if sim.leader and sim.leader.alive() else Vector3(0, -99, 0)
	var night := smoothstep(0.55, 1.0, _dark)
	# what shows through hills: warmth burns, the echo and the nose draw pale outlines
	var echo := sim.echo > 0.0
	var smells := sim.leader != null and sim.leader.kin.has(Kin.NOSE, true)
	for k: String in _role_mats:
		var role := int(k.get_slice(":", 0))
		var next: Material = null
		if sim.heat > 0.0: next = _heat_pass
		elif role != WildSim.Role.PACK and echo: next = _pale_pass
		elif role == WildSim.Role.GRAZER and smells: next = _faint_pass
		var mats: Array[ShaderMaterial] = _role_mats[k]
		# the skin takes the fringe when nothing shows through hills; a weak machine has no fur
		mats[0].next_pass = next if next or mats.size() < 3 or studio.look.level == Look.Q.LIGHT else mats[2]
		mats[1].next_pass = next
		if role == WildSim.Role.HUNTER: mats[1].set_shader_parameter("shine", night * 0.85)
	if _heat != was_heat:
		for mat in _berry_mat: mat.next_pass = _heat_pass if sim.heat > 0.0 else null


# ------------------------------------------------------------------ the dashed part: what is missing, drawn on the living body

func _dashed(dt: float) -> void:
	_dash_mesh.clear_surfaces()
	var g := sim.missing
	var l := sim.leader
	if g < 0 or l == null or not l.alive() or l.kin.passes(g) > 0: return
	# clear for a moment after the try and where a nest can be made, else no more than a trace
	_ghost_t = maxf(_ghost_t - dt, 0.0)
	var strong := 1.0 if _ghost_t > 0.0 or sim.near_site() >= 0 or sim.nests.any(func(n: Dictionary) -> bool: return l.pos.distance_to(n.p) < 2.0) else 0.24
	_ghost_a = move_toward(_ghost_a, strong, dt * 0.9)
	var body := leader_body()
	if body == null or body.flesh == null: return
	var want := "%d:%s" % [g, FleshBank.key_of(l.kin)]
	if want != _ghost_for:
		_ghost_for = want
		_ghosts.clear()
		_ghost_gs = l.kin.answers(g)
		for f in _ghost_gs:
			var k := l.kin.copy()
			k.set_step(f, Kin.need(g, f))
			if f != g and int(Kin.OTHER[g][2]) == 1: k.branch |= 1 << f
			if k.design.of_family(f).is_empty(): k.design.sprout(f, k.seed_text)
			bank.want(k, FleshBaker.DRAFT)
			_ghosts.append(k)
	var lines: Array[PackedVector3Array] = []
	for i in _ghosts.size():
		if bank.ready(_ghosts[i], FleshBaker.DRAFT): lines.append_array(_ghost_lines(body, bank.flesh(_ghosts[i], FleshBaker.DRAFT), _ghost_gs[i]))
	if lines.is_empty(): return
	var cam := studio.rig.camera.global_position
	for pass_k in 2:
		_dash_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _dash_mats[pass_k])
		var half := 0.0036 if pass_k == 0 else 0.0016
		var colour := Color(1.0, 0.97, 0.90, 0.24 * _ghost_a) if pass_k == 0 else Color(0.24, 0.16, 0.15, 0.50 * _ghost_a)
		for line: PackedVector3Array in lines: _dash_line(line, half, colour, cam)
		_dash_mesh.surface_end()


func _dash_line(line: PackedVector3Array, half: float, colour: Color, cam: Vector3) -> void:
	var run := 0.0
	# whole dashes only: a small ring gets shorter ones, never fewer than seven
	var long := 0.0
	for i in line.size() - 1: long += line[i].distance_to(line[i + 1])
	if long < 0.001: return
	var beat := long / maxf(roundf(long / (DASH + GAP)), 7.0)
	var ink := beat * DASH / (DASH + GAP)
	if long < 0.22: ink = beat
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var ln := a.distance_to(b)
		if ln < 0.0001: continue
		var way := (b - a) / ln
		var side := way.cross(cam - a).normalized() * half
		var s := 0.0
		while s < ln:
			var phase := fposmod(run + s, beat)
			var on := phase < ink
			var next := minf(s + (ink - phase if on else beat - phase) + 0.0001, ln)
			if on:
				var p := a + way * s
				var q := a + way * next
				for v: Vector3 in [p - side, q - side, p + side, p + side, q - side, q + side]:
					_dash_mesh.surface_set_color(colour)
					_dash_mesh.surface_add_vertex(v)
			s = next
		run += ln


static func _oval(at: Vector3, x: Vector3, y: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 17:
		var a := TAU * i / 16.0
		out.append(at + x * cos(a) + y * sin(a))
	return out


## A leaf from base to tip, `wide` across, turned to face the eye.
static func _leaf(base: Vector3, tip: Vector3, wide: float, cam: Vector3) -> PackedVector3Array:
	var way := tip - base
	var side := way.cross(cam - base).normalized() * wide
	var out := PackedVector3Array()
	for s: float in [1.0, -1.0]:
		for i in 9:
			var f := i / 8.0 if s > 0.0 else 1.0 - i / 8.0
			out.append(base + way * f + side * s * sin(PI * pow(f, 0.8)))
	return out


## The two sides of a limb through these points, `thick` apart, closed round the end.
static func _tube(pts: Array[Vector3], thick: float, end: float, cam: Vector3) -> PackedVector3Array:
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for i in pts.size():
		var way := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var w := lerpf(thick, end, float(i) / maxf(pts.size() - 1, 1))
		var side := way.cross(cam - pts[i]).normalized() * w
		left.append(pts[i] + side)
		right.append(pts[i] - side)
	right.reverse()
	left.append_array(right)
	return left


## World lines for the ghost's parts of family g, carried along by the living body's spine.
func _ghost_lines(body: FleshBody, ghost: Flesh, g: int) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	var cam := studio.rig.camera.global_position
	var t := body.global_transform
	var size := body.size
	var lift := Vector3(0, maxf(body.flesh.ride - ghost.ride, 0.0), 0)
	var live := func(u: float, x: Vector3) -> Vector3: return t * (body.call("_att", u, x - lift) as Vector3)
	var right := t.basis.x.normalized()
	var up := Vector3.UP
	var fwd := -t.basis.z.normalized()
	var head_r: float = body.flesh.head_r * size
	match g:
		Kin.LEGS, Kin.ARMS:
			var limbs: Array = ghost.legs if g == Kin.LEGS else ghost.arms
			var front := INF                               # with more than two pairs only the first and the last are drawn, or the dashes run into each other
			var rear := -INF
			for l: Dictionary in limbs:
				front = minf(front, float(l.u))
				rear = maxf(rear, float(l.u))
			for l: Dictionary in limbs:
				if absf(float(l.u) - front) > 0.02 and absf(float(l.u) - rear) > 0.02: continue
				var side := signf(float(l.side))
				var root: Vector3 = live.call(l.u, l.root)
				var end: Vector3
				var knee: Vector3
				if g == Kin.LEGS:
					var f: Vector3 = l.foot
					end = t * Vector3(f.x * 1.25 + side * 0.28, 0.04, f.z)
					knee = root.lerp(end, 0.5) + right * side * 0.14 * size
				else:
					end = live.call(l.u, (l.foot as Vector3) + Vector3(side * 0.12, 0.0, 0.0))
					end.y = maxf(end.y, t.origin.y + 0.04)
					knee = root.lerp(end, 0.5) + right * side * 0.12 * size
				var pts: Array[Vector3] = [root.lerp(knee, 0.3), knee, end]
				out.append(_tube(pts, 0.13 * size, 0.17 * size, cam))
		Kin.TAIL:
			for c: Dictionary in ghost.tails:
				var pts: Array[Vector3] = []
				for p: Vector3 in c.pts:
					var w: Vector3 = live.call(c.u, p)
					w.y = maxf(w.y, t.origin.y + 0.05)
					pts.append(w)
				out.append(_tube(pts, 0.15 * size, 0.04 * size, cam))
				out.append(_oval(pts[pts.size() - 1], right * 0.09 * size, up * 0.09 * size))
		Kin.FEELERS, Kin.EARS:
			for c: Dictionary in ghost.stalks:
				var pts: Array[Vector3] = []
				for p: Vector3 in c.pts: pts.append(live.call(c.u, p))
				if g == Kin.EARS:
					var far := pts[0] + (pts[pts.size() - 1] - pts[0]) * 1.25
					out.append(_leaf(pts[0], far, 0.16 * size, cam))
				else:
					out.append(_tube(pts, 0.04 * size, 0.035 * size, cam))
					out.append(_oval(pts[pts.size() - 1], right * 0.07 * size, up * 0.07 * size))
		Kin.EYES:
			for e: Dictionary in ghost.eyes:
				var at: Vector3 = live.call(e.u, e.at)
				out.append(_oval(at, right * head_r * 0.42, up * head_r * 0.42))
				out.append(_oval(at, right * head_r * 0.14, up * head_r * 0.14))
		Kin.FINS:
			for f: Dictionary in ghost.fins:
				var base: Vector3 = live.call(f.u, f.at)
				var way := (base - (live.call(f.u, Vector3(0, (f.at as Vector3).y, (f.at as Vector3).z)) as Vector3))
				if way.length() < 0.02: way = up * size
				way = way.normalized()
				out.append(_leaf(base, base + way * 0.45 * size - fwd * 0.12 * size, 0.18 * size, cam))
		Kin.WINGS:
			for w: Dictionary in ghost.wings:
				var s := signf(float(w.side))
				var base: Vector3 = live.call(w.u, w.at)
				var tip := base + (right * s * 0.70 + up * 0.90 - fwd * 0.15) * size
				out.append(_leaf(base, tip, 0.22 * size, cam))
				out.append(PackedVector3Array([base, tip]))
		Kin.SHELL:
			var u0 := 0.12
			var u1 := 0.72
			var crest := PackedVector3Array()
			for i in 13:
				var u := lerpf(u0, u1, i / 12.0)
				var q := ghost.design.at(u)
				var high := sin(PI * i / 12.0)
				crest.append(live.call(u, Vector3(0, q.x + q.z + 0.20 * high, q.y)))
			out.append(crest)
			for u: float in [0.25, 0.45, 0.62]:
				var q := ghost.design.at(u)
				var rib := PackedVector3Array()
				for i in 13:
					var a := PI * i / 12.0
					rib.append(live.call(u, Vector3(cos(a) * (q.z * q.w + 0.12), q.x + sin(a) * (q.z + 0.14), q.y)))
				out.append(rib)
		Kin.SPIKES:
			for i in 6:
				var u := 0.12 + 0.14 * i
				var q := ghost.design.at(u)
				var base: Vector3 = live.call(u, Vector3(0, q.x + q.z * 0.9, q.y))
				out.append(_leaf(base, base + up * 0.28 * size - fwd * 0.06 * size, 0.09 * size, cam))
		Kin.GLANDS:
			for s: Vector3 in [Vector3(0.0, 0.30, 0.45), Vector3(0.5, 0.40, 0.55), Vector3(-0.5, 0.55, 0.50)]:
				var q := ghost.design.at(s.y)
				var at: Vector3 = live.call(s.y, Vector3(s.x * q.z, q.x + q.z * sqrt(1.0 - s.x * s.x * 0.7), q.y))
				out.append(_oval(at + up * 0.06 * size, right * 0.13 * size, up * 0.13 * size))
		Kin.MOUTH:
			var at: Vector3 = live.call(ghost.mouth_u, ghost.mouth)
			out.append(_oval(at, right * head_r * 0.75, up * head_r * 0.32))
			for i in 5:
				var x := (i - 2) * 0.26
				out.append(_leaf(at + right * head_r * x + up * head_r * 0.22, at + right * head_r * x - up * head_r * 0.08, head_r * 0.08, cam))
		Kin.NOSE:
			var at: Vector3 = live.call(ghost.mouth_u, ghost.mouth + Vector3(0, 0.12, 0))
			var pts: Array[Vector3] = [at, at + fwd * head_r * 0.8 + up * head_r * 0.15, at + fwd * head_r * 1.5 - up * head_r * 0.15]
			out.append(_tube(pts, head_r * 0.3, head_r * 0.22, cam))
			out.append(_oval(pts[2], right * head_r * 0.24, up * head_r * 0.24))
	return out


## The studio table is opened (true): it has its own light, whatever the hour is out there. False: the island's light comes back.
func studio_light(on: bool) -> void:
	studio.look.place(Look.Place.TABLE if on else Look.Place.LAND)
	if not on: _hour(10.0)
