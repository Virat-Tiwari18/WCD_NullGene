class_name Shaper
extends Node3D
## The studio table where the next generation is made. The species stands there at size 1 and is moulded by hand: parts are dragged out of
## their pictures onto the body, about on it and off it again, feet are set where they should stand, balls of the spine move and swell, and
## it is painted. A new family costs its clay, one more part of the same is free. What it already had when the table was opened may grow on:
## one family, one genetic step a generation. A copy of the kin is worked on; `done` hands it back.
##
## Usage: add it, connect `done` and `cancelled`, call open(kin, clay, missing, meat, studio); close() when it has answered.
## Every change can also be made by the functions below (add_part, choose, shed, move_ball, slide_part, paint, ...); undo() takes
## one back. The new skin is baked on a worker: coarse while a hand is on it, fine when it lets go.

signal done(kin: Kin)              # `brood` says how many eggs: 0 two strong ones, 1 five small ones
signal cancelled

const GAP_MIN := 0.08              # between two balls of the spine
const GAP_MAX := 0.55
const MERGE := 0.06                # pushed closer than this, two balls become one
const PULL := 0.57                 # an end pulled further than this grows a new ball
const UNDO_STEPS := 30
const COPIES_NOT: Array[int] = [Kin.MOUTH, Kin.NOSE, Kin.SHELL]      # the body draws only one of these, down the middle
const REACH: Array[float] = [0.14, 0.15, 0.16, 0.13, 0.13, 0.14, 0.12, 0.16, 0.10, 0.09, 0.12, 0.12, 0.10]
const NO_CLAY := "Not enough clay. Take something off first."
const LAP_AFTER := 0.25            # seconds between the choice and the lap, at the earliest
const LAP_ACT_AT := 0.55           # how far round the act comes, when it can be done running
const LAP_LONGEST := 3.6           # seconds of running: a slow animal is hurried to fit
const BACK_TIME := 0.2             # a hand stops the lap: this long to get home
const PULL_OFF := 64.0             # pixels at 1080 lines beside the body: here a part comes away in the hand
const PUT_ON := 30.0               # and here it takes hold
const PAINTS: Array[Color] = [Color("f2664b"), Color("e08a2e"), Color("f5b921"), Color("8fb23c"), Color("4f9b62"), Color("2ba39b"),
	Color("5a9bd8"), Color("5561c2"), Color("a77be8"), Color("ee8094"), Color("f1e6d2"), Color("4a4148")]
const RUNNING_ACTS: Array[int] = [Kin.EYES, Kin.MOUTH, Kin.LEGS, Kin.ARMS, Kin.FINS, Kin.WINGS, Kin.EARS]
const GLOW := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform vec4 a[24];
uniform vec4 b[24];
uniform int count = 0;
uniform float strength = 0.12;
varying vec3 rest;
void vertex() { rest = CUSTOM0.xyz; }
void fragment() {
	float m = 0.0;
	for (int i = 0; i < count; i++) {
		vec3 q = rest - a[i].xyz;
		vec3 d = b[i].xyz - a[i].xyz;
		float h = clamp(dot(q, d) / max(dot(d, d), 1e-5), 0.0, 1.0);
		m = max(m, 1.0 - smoothstep(a[i].w * 0.75, a[i].w * 1.15, length(q - d * h)));
	}
	ALBEDO = vec3(1.0, 0.93, 0.82) * m * strength;
}
"""

var kin: Kin                        # the one being made
var clay := 0
var missing := -1                   # the family the island asks for
var meat := 0.0
var studio: Studio
const NEVER := "Your species can never grow this part."
var chosen := -1                    # the family that takes this generation's genetic step
var less_motion := false
var device := "keys"
var fresh := false                  # for somebody who has never played: an arrow over what to take, and only the words that matter
var practice := false               # the practice island: how it is done is shown sooner
var first := false                  # the first of its line: a bare body, and no eggs yet

# what ShaperMarks reads
var icons := ShaperIcons.new()
var clock := 0.0
var line := ""
var sub_line := ""
var mark: Dictionary = {}           # {at, r}: the ring on the ball under the hand, screen pixels
var trades: Array[Dictionary] = []  # {text, up, age}
var trade_at := Vector2.ZERO
var trade_fade := 1.0               # the words step aside while the animal runs over them
var over_slot := -1
const BARE_AGAIN := 6.0              # seconds a body is empty again before the card comes back
var _bare_t := 0.0                    # seconds the first body has had nothing on it, after something was
var _dressed := false                 # it has had a part
var over_eggs := -1                 # which of the two nests of eggs the hand is over
var brood := 0
var over_back := false
var focus := -1                     # the picture the gamepad stands on; Kin.COUNT and the one after it: the two ways to lay
var shake_family := -1
var shake_t := 0.0
var in_hand: Dictionary = {}        # {f, at}: a part between its picture and the body
var over_paint: Dictionary = {}     # {row, i}: the dab of colour or the pattern under the hand

var body: FleshBody
var _base := PackedInt32Array()     # the steps without this generation's one
var _had := PackedInt32Array()      # the steps it came with: only these parts can grow on
var _put := 0                       # parts put on since the table was opened
var _idle := 0.0                    # seconds since a hand did anything
var _undo: Array[Dictionary] = []
var _holding := false
var _open := false
var _warned := false
var _field: FleshBaker
var _mats: Array[ShaderMaterial] = []
var _glow: ShaderMaterial
var _hair: ShaderMaterial            # of a furry one, null
var _layer: CanvasLayer
var _marks: ShaperMarks
var _clay_balls: Array[Dictionary] = []
var _cam_yaw := -0.95
var _cam_pitch := 0.27
var _zoom := 1.0
var _dist := 5.0
var _target := Vector3.ZERO
var _saved: Dictionary = {}
var _rev := 1                       # counts changes of the shape
var _shown_rev := 0
var _shown_cell := 0.0
var _job: Dictionary = {}           # the one bake that runs: {task, out, rev, cell}
var _mouse := Vector2.ZERO
var _drag: Dictionary = {}
var _over: Dictionary = {}          # {kind: "ball" or "part", i}
var _said := ""
var _said_t := 0.0
var _wheel_tag := ""
var _wheel_t := 0.0
var _rest_t := 0.0                   # just after a hand let go: the fine bake waits, another drag may follow
var _before: Dictionary = {}        # the numbers before the change that is under way
var _lap_due := -1                   # the family the animal still has to show off
var _lap_pair := -1                  # and the pair of parts it has just completed, shown instead
var _tied := 0                       # bit per pair that is complete on the body
var _lap_wait := 0.0
var _lap: Dictionary = {}            # the lap that runs, see _start_lap
var _back: Dictionary = {}           # on the way home after a hand stopped it: {t, at, yaw, air}
var _lap_look := Vector3.ZERO        # the camera looking after it
var _lap_far := 0.0
var _puff: Array[Dictionary] = []    # the glands' little balls: {mi, vel, age}


# ------------------------------------------------------------------ open and close

## A copy of `p_kin` goes on the table, one generation older and grown a little. p_missing: the family the island asks
## for, or -1. p_meat: share of meat eaten, it picks the third step. p_studio may be null (no picture, for tests).
## p_first: the first of its line, which stays the generation it is.
func open(p_kin: Kin, p_clay: int, p_missing: int, p_meat: float, p_studio: Studio, p_first := false) -> void:
	close()
	kin = p_kin.copy()
	first = p_first
	if not first:
		kin.generation += 1
		kin.design.grow_up()
	clay = p_clay
	missing = p_missing
	meat = p_meat
	studio = p_studio
	chosen = -1
	focus = -1
	brood = 0
	_forget_lap()
	_base = kin.steps.duplicate()
	_had = kin.steps.duplicate()
	_put = 0
	_idle = 0.0
	_undo = []
	_drag = {}
	_over = {}
	in_hand = {}
	over_paint = {}
	trades = []
	_holding = false
	_said_t = 0.0
	_warned = false
	_dressed = false
	_bare_t = 0.0
	line = ""
	_apply_steps()
	_changed()
	_tied = _pair_mask()
	_open = true
	if studio == null: return
	_enter_studio()
	_mats = FleshBody.materials(kin.looks, kin.has(Kin.GLANDS, false))
	var shader := Shader.new()
	shader.code = GLOW
	_glow = ShaderMaterial.new()
	_glow.shader = shader
	_mats[0].next_pass = _glow
	_coat()
	body = FleshBody.new()
	add_child(body)
	body.size = 1.0
	body.at = Vector3(0.0, Studio.TABLE_Y, 0.0)
	body.less_motion = less_motion
	body.setup(FleshBaker.bake(kin.design, kin.steps, kin.branch, FleshBaker.HERD), _mats)
	body.mi.set_instance_shader_parameter("tint", kin.tint())
	body.step(1.0 / 60.0)
	_shown_rev = _rev
	_shown_cell = FleshBaker.HERD
	_frame(1.0)
	_make_clay()
	_layer = CanvasLayer.new()
	_layer.layer = 6
	add_child(_layer)
	_marks = ShaperMarks.new()
	_marks.shaper = self
	_layer.add_child(_marks)
	_mouse = get_viewport().get_visible_rect().size * Vector2(0.5, 0.4)
	if DisplayServer.get_name() != "headless":
		icons.render(self, FleshBody.vivid(kin.looks.base), FleshBody.vivid(kin.looks.second))


## Take everything off the table and give the studio back as it was.
func close() -> void:
	_finish_job()
	if not _open: return
	_open = false
	for c in get_children(): c.queue_free()
	_forget_lap()
	body = null
	_marks = null
	_layer = null
	_clay_balls = []
	_field = null
	if studio and not _saved.is_empty():
		var cam := studio.rig.camera
		cam.global_transform = _saved.cam
		cam.near = _saved.near
		cam.fov = _saved.fov
		cam.v_offset = _saved.v
		studio.rig.locked = _saved.locked
		studio.rig.set_process(_saved.process)
		studio.key.rotation = _saved.key
		studio.key.light_angular_distance = _saved.angle
		studio.key.shadow_blur = _saved.blur
		studio.key.directional_shadow_max_distance = _saved.far
	_saved = {}


func _exit_tree() -> void:
	_finish_job()


func _enter_studio() -> void:
	var cam := studio.rig.camera
	_saved = {"cam": cam.global_transform, "near": cam.near, "fov": cam.fov, "v": cam.v_offset, "locked": studio.rig.locked, "process": studio.rig.is_processing(),
		"key": studio.key.rotation, "angle": studio.key.light_angular_distance, "blur": studio.key.shadow_blur, "far": studio.key.directional_shadow_max_distance}
	studio.rig.locked = true
	studio.rig.set_process(false)
	studio.close_up()
	studio.key.directional_shadow_max_distance = 24.0
	cam.near = 0.05
	cam.fov = CameraRig.FOV
	cam.current = true
	_cam_yaw = -0.95
	_cam_pitch = 0.27
	_zoom = 1.0


# ------------------------------------------------------------------ the genome

## Clay the body takes. It counts families and how far they have grown: one more pair of legs is free.
func used_clay() -> int:
	return kin.clay()


## Whether there is clay enough for the picture of family f to become a part, or for one more of what it has.
func can_take(f: int) -> bool:
	return kin.step(f) > 0 or used_clay() + Kin.clay_of(f, _first_step(f)) <= clay


## The families that get it past what is in the way, while it has none of them: two to choose from, or one.
func wanted() -> Array[int]:
	if missing < 0 or kin == null: return []
	return kin.answers(missing)


## They are marked for as long as nothing that helps has been chosen.
func open_question() -> bool:
	if missing < 0 or kin == null or kin.passes(missing) > 0: return false
	for f in wanted(): if kin.step(f) > _had[f]: return false
	return true


# how many steps the choice is worth: one, or as many as it takes to answer this island. One brood with the right part gets across
func _rise(f: int) -> int:
	if missing < 0 or f not in wanted(): return 1
	return maxi(Kin.need(missing, f) - _base[f], 1)


# the step a family starts with when it is put on: the one it came with, if it was only taken off for a moment, or the first
func _first_step(f: int) -> int:
	if _had[f] > 0: return _had[f]
	return maxi(Kin.need(missing, f), 1) if missing >= 0 and f in wanted() else 1


# It came with a small one of what this island asks for: one more of it makes it as strong as it has to be.
func _grow_on(f: int) -> void:
	if missing < 0 or _had[f] == 0 or _base[f] < _had[f] or chosen == f or f not in wanted() or kin.passes(missing) > 0: return
	var was := chosen
	chosen = f
	_apply_steps()
	if used_clay() > clay:
		chosen = was
		_apply_steps()
		_shake(f)
		say(NO_CLAY)
		return
	if kin.step(f) == 3 and _base[f] < 3: _set_bit(f, _helps(f))
	_changed()
	_owe_lap(f)


## Put one part of family f on the body, at `u` along the spine looking `dir` off it, or (u below 0) where this species would wear it. The first of a
## family takes its clay, more of the same are free. Returns its place in the list, or -1 when it cannot be.
func add_part(f: int, u := -1.0, dir := Vector3.ZERO) -> int:
	if not _open: return -1
	if f == kin.null_gene:
		_shake(f)
		say(NEVER)
		return -1
	var d := kin.design
	var have := d.of_family(f)
	if not have.is_empty() and f in COPIES_NOT:
		if u < 0.0:
			say("You can only have one of these.")
			return -1
		var one := d.parts.find(have[0])
		slide_part(one, u, dir)
		_grow_on(f)
		return one
	if d.parts.size() >= Design.MAX_PARTS:
		say("There's no room for more parts.")
		return -1
	if not can_take(f):
		_shake(f)
		say(NO_CLAY)
		return -1
	_push()
	var p := _own_part(f)
	if u >= 0.0:
		p.u = clampf(u, 0.0, 1.0)
		_turn_part(p, dir)
	elif not have.is_empty(): p.u = _free_place(have)
	if f == Kin.LEGS: p.b = -0.5 if float(p.u) > 0.5 else 0.8                # knees to the front before the middle, to the back behind it
	d.parts.append(p)
	if have.is_empty():
		_base[f] = _first_step(f)
		if _base[f] == 3 and _had[f] < 3: _set_bit(f, _helps(f))
	else: p["x"] = 1
	_put += 1
	_apply_steps()
	_wobble(2.0)
	_changed()
	if have.is_empty(): _owe_lap(f)
	else: _grow_on(f)
	return d.parts.size() - 1


# a part of family f the way this species would wear it
func _own_part(f: int) -> Dictionary:
	var d := Design.new()
	d.spine = kin.design.spine.duplicate()
	d.plan = kin.design.plan
	d.sprout(f, kin.seed_text)
	return d.parts[0]


# the place along the back that is furthest from the others of its family
static func _free_place(have: Array[Dictionary]) -> float:
	var best := 0.5
	var far := -1.0
	for k in 17:
		var u := 0.1 + 0.05 * k
		var near := 1.0
		for p in have: near = minf(near, absf(float(p.u) - u))
		if near > far + 0.001:
			far = near
			best = u
	return best


# which of the two third steps: the one that helps here, if one does, or the one for what it has eaten
func _helps(f: int) -> bool:
	var o: Array = Kin.OTHER[missing] if missing >= 0 else []
	return int(o[2]) == 1 if not o.is_empty() and int(o[0]) == f and int(o[1]) == 3 else meat >= 0.5


## A click on the picture of family f. New to this body: it gets one part. What it came with takes this generation's genetic step, or gives it
## back if it has it; another family's step goes back.
func choose(f: int) -> bool:
	if not _open: return false
	if f == kin.null_gene:
		say(NEVER)
		return false
	if _had[f] == 0 or _base[f] == 0: return add_part(f) >= 0
	if chosen != f and _base[f] >= 3:
		say("This part is fully grown.")
		return false
	_push()
	var was := used_clay()
	chosen = -1 if chosen == f else f
	_apply_steps()
	if chosen == f:
		if used_clay() > clay and used_clay() > was:
			_restore(_undo.pop_back())
			_shake(f)
			say(NO_CLAY)
			return false
		if kin.step(f) == 3 and _base[f] < 3: _set_bit(f, _helps(f))
		_wobble(2.6)
	_changed()
	_owe_lap(chosen)
	return true


func _wobble(v: float) -> void:
	if body and not less_motion: body.poke(v)


## Lose one step of family f: free, gives its clay back. At nothing its parts go.
func shed(f: int) -> void:
	if not _open: return
	if f == kin.null_gene:
		say(NEVER)
		return
	if chosen != f and _base[f] == 0: return
	_push()
	if chosen == f: chosen = -1
	elif _base[f] > _had[f]: _base[f] = _had[f]                # put on just now: all of it goes
	else: _base[f] -= 1
	_apply_steps()
	_wobble(-2.0)
	_changed()


## Which of the two third steps the chosen family takes.
func set_branch(hunter: bool) -> void:
	if not _open or chosen < 0 or kin.step(chosen) != 3 or kin.hunter_branch(chosen) == hunter: return
	_push()
	_set_bit(chosen, hunter)
	_changed()
	_owe_lap(chosen)


func _set_bit(f: int, on: bool) -> void:
	kin.branch = kin.branch | (1 << f) if on else kin.branch & ~(1 << f)


## The steps from what it had and what was chosen; parts come with a first step and go with the last.
func _apply_steps() -> void:
	for g in Kin.COUNT:
		kin.set_step(g, _base[g] + (_rise(g) if chosen == g else 0))
		if kin.step(g) == 0: kin.design.drop_family(g)
		elif kin.design.of_family(g).is_empty():
			kin.design.sprout(g, kin.seed_text)


# ------------------------------------------------------------------ the spine

## Move ball i of the spine to `to` (y up, z back). Its neighbours follow a little. Pushed into a neighbour the two become
## one; an end pulled far out (or, with alt, pulled at all) grows a new ball. Returns which ball the hand now holds.
func move_ball(i: int, to: Vector2, alt := false, from := Vector2.INF) -> int:
	if not _open or i < 0 or i >= kin.design.spine.size(): return i
	_push()
	var d := kin.design
	var n := d.spine.size()
	var here := _yz(i)
	to = _held_in(to)
	var was := from if from.is_finite() else here
	for j: int in [i - 1, i + 1]:
		if j < 0 or j >= n or n <= Design.MIN_NODES: continue
		if Geometry2D.get_closest_point_to_segment(_yz(j), was, to).distance_to(_yz(j)) < MERGE:
			var k := _merge(i, j)
			d.moulded = true
			_changed()
			return k
	if (i == 0 or i == n - 1) and n < Design.MAX_NODES:
		var near := _yz(1 if i == 0 else n - 2)
		var out := to.distance_to(near) - here.distance_to(near)
		if out > 0.0 and (to.distance_to(near) > PULL or (alt and to.distance_to(here) > 0.12)):
			var k := _split(i, to)
			d.moulded = true
			_changed()
			return k
	var goal := to
	for j: int in [i - 1, i + 1]:
		if j >= 0 and j < n: goal = _spaced(_yz(j), goal)
	var step := goal - here
	_set_yz(i, goal)
	for k in n:
		var far := absi(k - i)
		if far == 1: _set_yz(k, _held_in(_yz(k) + step * 0.3))
		elif far == 2: _set_yz(k, _held_in(_yz(k) + step * 0.1))
	for k in range(i + 1, n): _set_yz(k, _held_in(_spaced(_yz(k - 1), _yz(k))))
	for k in range(i - 1, -1, -1): _set_yz(k, _held_in(_spaced(_yz(k + 1), _yz(k))))
	d.moulded = true
	_changed()
	return i


## Thicker or thinner.
func swell_ball(i: int, by: float) -> void:
	if not _open or i < 0 or i >= kin.design.spine.size(): return
	_push()
	kin.design.spine[i].z = clampf(kin.design.spine[i].z + by, Design.R_MIN, Design.R_MAX)
	kin.design.moulded = true
	_changed()


## Wider or flatter.
func widen_ball(i: int, by: float) -> void:
	if not _open or i < 0 or i >= kin.design.spine.size(): return
	_push()
	kin.design.spine[i].w = clampf(kin.design.spine[i].w + by, 0.5, 1.8)
	kin.design.moulded = true
	_changed()


func _yz(i: int) -> Vector2:
	return Vector2(kin.design.spine[i].x, kin.design.spine[i].y)


func _set_yz(i: int, p: Vector2) -> void:
	kin.design.spine[i].x = p.x
	kin.design.spine[i].y = p.y


# the same bounds a saved shape is held in
static func _held_in(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, -1.6, 1.6), clampf(p.y, -1.8, 1.8))


# p moved along the line from q until it is neither too near nor too far
static func _spaced(q: Vector2, p: Vector2) -> Vector2:
	var v := p - q
	var l := v.length()
	if l < 1e-4: return q + Vector2(0.0, -GAP_MIN)
	return q + v / l * clampf(l, GAP_MIN, GAP_MAX)


func _merge(i: int, j: int) -> int:
	var d := kin.design
	var a := d.spine[i]
	var b := d.spine[j]
	var one := Vector4((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, maxf(a.z, b.z), (a.w + b.w) * 0.5)
	var n := d.spine.size()
	for p in d.parts:
		var x: float = p.u * (n - 1)
		if x > j: x -= 1.0
		p.u = clampf(x / (n - 2), 0.0, 1.0)
	d.spine[i] = one
	d.spine.remove_at(j)
	return i if i < j else i - 1


func _split(i: int, to: Vector2) -> int:
	var d := kin.design
	var n := d.spine.size()
	var front := i == n - 1
	var near := _yz(n - 2 if front else 1)
	var end := _yz(i)
	# the old end steps back to the middle, so both pieces have room
	var tip := _spaced(end, to)
	if tip.distance_to(near) > GAP_MAX * 2.0: tip = near + (tip - near).normalized() * GAP_MAX * 2.0
	var mid := _spaced(near, (near + tip) * 0.5)
	_set_yz(i, mid)
	tip = _held_in(_spaced(mid, tip))
	var q := d.spine[i]
	var new_ball := Vector4(tip.x, tip.y, maxf(q.z * 0.92, Design.R_MIN), q.w)
	for p in d.parts:
		var u: float = p.u
		# what sits on this end goes out with it
		if front and u <= 0.8: p.u = clampf(u * (n - 1) / n, 0.0, 1.0)
		elif not front and u >= 0.2: p.u = clampf((u * (n - 1) + 1.0) / n, 0.0, 1.0)
	if front:
		d.spine.append(new_ball)
		return n
	d.spine.insert(0, new_ball)
	return 0


# ------------------------------------------------------------------ parts

func _part(i: int) -> Dictionary:
	return kin.design.parts[i] if _open and i >= 0 and i < kin.design.parts.size() else {}


## Put part i at u along the spine, looking `dir` off it. Near the middle line it snaps to it.
func slide_part(i: int, u: float, dir: Vector3) -> void:
	var p := _part(i)
	if p.is_empty() or dir.length() < 0.01: return
	_push()
	p.u = clampf(u, 0.0, 1.0)
	_turn_part(p, dir)
	_changed()


static func _turn_part(p: Dictionary, dir: Vector3) -> void:
	dir = dir.normalized()
	var mid := int(p.f) in COPIES_NOT or absf(dir.x) < sin(deg_to_rad(6.0))
	if mid:
		dir.x = 0.0
		if dir.length() < 0.01: dir = Vector3.UP
		p.s = Design.Side.MIDDLE
	elif int(p.s) == Design.Side.MIDDLE:
		p.s = Design.Side.PAIR
		dir.x = absf(dir.x)
	elif int(p.s) == Design.Side.PAIR: dir.x = absf(dir.x)
	else: p.s = Design.Side.RIGHT if dir.x > 0.0 else Design.Side.LEFT
	p.d = dir.normalized()


## Set the foot of leg i somewhere else: `out` from the body, `back` towards the tail, and the leg `longer`.
func set_foot(i: int, out: float, back: float, longer: float) -> void:
	var p := _part(i)
	if p.is_empty() or int(p.f) != Kin.LEGS: return
	_push()
	p["fx"] = clampf(float(p.get("fx", 0.0)) + out, -0.25, Design.FOOT_FAR)
	p["fz"] = clampf(float(p.get("fz", 0.0)) + back, -Design.FOOT_FAR, Design.FOOT_FAR)
	p.l = clampf(float(p.l) + longer, 0.4, 2.2)
	_changed()


## Longer or shorter.
func stretch_part(i: int, by: float) -> void:
	_tune(i, "l", by, 0.4, 2.2)


## Thicker or thinner.
func thicken_part(i: int, by: float) -> void:
	_tune(i, "t", by, 0.4, 2.2)


## Bent further one way or the other.
func bend_part(i: int, by: float) -> void:
	_tune(i, "b", by, -1.0, 1.0)


func _tune(i: int, key: String, by: float, low: float, high: float) -> void:
	var p := _part(i)
	if p.is_empty(): return
	_push()
	p[key] = clampf(float(p[key]) + by, low, high)
	_changed()


## A pair or a single one.
func pair_part(i: int) -> void:
	var p := _part(i)
	if p.is_empty() or int(p.f) in COPIES_NOT: return
	var v: Vector3 = p.d
	if int(p.s) == Design.Side.MIDDLE: return
	_push()
	p.s = Design.Side.PAIR if int(p.s) != Design.Side.PAIR else (Design.Side.LEFT if _over_left else Design.Side.RIGHT)
	p.d = Vector3(-absf(v.x) if int(p.s) == Design.Side.LEFT else absf(v.x), v.y, v.z)
	_changed()


var _over_left := false             # which side of the body the hand is on


## The next form of its family.
func form_part(i: int) -> void:
	var p := _part(i)
	if p.is_empty(): return
	_push()
	p.k = (int(p.k) + 1) % (Design.FORMS[int(p.f)] as Array).size()
	_changed()


## Take a part off. The last one of a family takes the family's steps with it.
func remove_part(i: int) -> void:
	var p := _part(i)
	if p.is_empty(): return
	_push()
	var f := int(p.f)
	var was_copy := p.has("x")
	kin.design.parts.remove_at(i)
	var left := kin.design.of_family(f)
	if left.is_empty():
		if chosen == f: chosen = -1
		_base[f] = 0
		_apply_steps()
	elif not was_copy:
		# the first one went: a copy takes its place and is free
		for q in left:
			if q.has("x"):
				q.erase("x")
				break
	_wobble(-1.6)
	_changed()


## One more like part i, for nothing. Returns its place in the list, or -1.
func copy_part(i: int) -> int:
	var p := _part(i)
	if p.is_empty(): return -1
	var f := int(p.f)
	if f in COPIES_NOT:
		say("You can only have one of these.")
		return -1
	if kin.design.parts.size() >= Design.MAX_PARTS:
		say("There's no room for more parts.")
		return -1
	_push()
	var q := p.duplicate(true)
	q["x"] = 1
	kin.design.parts.append(q)
	_changed()
	return kin.design.parts.size() - 1


# ------------------------------------------------------------------ paint

## A dab of paint. row 0: the body, 1: the pattern, i of PAINTS; row 2: the pattern i itself, the one after the last is the fur. It costs nothing.
func paint(row: int, i: int) -> void:
	if not _open: return
	var l := kin.looks
	_push()
	match row:
		0: kin.dye(PAINTS[i], l.second, l.pattern, kin.furry())
		1: kin.dye(l.base, PAINTS[i], maxi(l.pattern, 1), kin.furry())             # nobody mixes a colour for a pattern that is not there
		2: kin.dye(l.base, l.second, l.pattern if i == Looks.PATTERNS else i, kin.furry() != (i == Looks.PATTERNS))
	_wobble(1.2)
	_repaint()


func _repaint() -> void:
	_coat()
	_changed()
	if studio and DisplayServer.get_name() != "headless": icons.render(self, FleshBody.vivid(kin.looks.base), FleshBody.vivid(kin.looks.second))


# the fur is a second pass over the skin
func _coat() -> void:
	if _glow == null or _mats.is_empty(): return
	_hair = FleshBody.fringe(_mats[0], kin.design) if kin.furry() else null
	_glow.next_pass = _hair


# ------------------------------------------------------------------ changes, undo, the end

func _snapshot() -> Dictionary:
	var d := kin.design
	return {"spine": d.spine.duplicate(), "target": d.target.duplicate(), "parts": d.parts.duplicate(true), "moulded": d.moulded,
		"base": _base.duplicate(), "chosen": chosen, "branch": kin.branch, "looks": kin.looks, "dyed": kin.dyed}


func _restore(s: Dictionary) -> void:
	var d := kin.design
	d.spine.assign(s.spine)
	d.target.assign(s.target)
	d.parts.assign(s.parts)
	d.moulded = s.moulded
	_base = s.base
	chosen = s.chosen
	kin.branch = s.branch
	for g in Kin.COUNT: kin.set_step(g, _base[g] + (_rise(g) if chosen == g else 0))
	var other: bool = kin.looks != s.looks
	kin.looks = s.looks
	kin.dyed = s.dyed
	if other: _repaint()
	else: _changed()


func _push() -> void:
	if _holding: return
	_undo.append(_snapshot())
	if _undo.size() > UNDO_STEPS: _undo.pop_front()


## Take the last change back.
func undo() -> void:
	if not _open or _undo.is_empty(): return
	_drag = {}
	in_hand = {}
	_holding = false
	_wheel_tag = ""
	_over = {}
	_restore(_undo.pop_back())


# Round everything the way it is saved, so that saving and loading gives it back unchanged.
func _tidy() -> void:
	var d := kin.design
	for i in d.spine.size():
		var q := d.spine[i]
		d.spine[i] = Vector4(snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001), snappedf(q.w, 0.001))
	for p in d.parts:
		for key: String in ["u", "l", "t", "b", "fx", "fz"]: if p.has(key): p[key] = snappedf(float(p[key]), 0.001)
		var v: Vector3 = p.d
		for k in 4:
			var s := Vector3(snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001))
			v = s.normalized()
			if Vector3(snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)).is_equal_approx(s): break
		p.d = v


func _changed() -> void:
	_end_lap()
	_tidy()
	kin.grow()
	_tied &= _pair_mask()
	_field = null
	_rev += 1
	if _mats.is_empty(): return
	FleshBody.paint(_mats, kin.looks, kin.has(Kin.GLANDS, false))
	if _hair: FleshBody.comb(_hair, _mats[0], kin.design)


## Lay the eggs: hand the new generation over. how: 0 two strong ones, 1 five small ones, -1 the ones looked at last.
func finish(how := -1) -> void:
	if not _open: return
	if not _warned and (first and kin.design.parts.is_empty() or fresh and open_question()):
		_warned = true                                    # once; whoever wants it that way presses again
		_idle = 99.0                                      # and is shown how
		if first: say("Drag some parts onto the body first.")
		else:
			_shake(wanted()[0])
			say("Put on a part from a dashed ring first.")
		return
	if how >= 0: brood = how
	_end_lap()
	_drag = {}
	in_hand = {}
	_holding = false
	kin.grow()
	done.emit(kin)


## What to do with a bare body, for the hands in use.
func first_words() -> String: return "Move to a picture and press [A]." if device == "pad" else "Drag a picture onto the body."


## The card for somebody who has never made one: from the start, gone with the first part, back when the body has been bare for a while.
func first_card() -> bool: return first and fresh and kin != null and kin.design.parts.is_empty() and (not _dressed or _bare_t >= BARE_AGAIN)


func _count_bare(delta: float) -> void:
	if not first: return
	if kin.design.parts.is_empty(): _bare_t += delta
	else:
		_dressed = true
		_bare_t = 0.0


## Show a line at the bottom for a moment.
func say(text: String) -> void:
	_said = text
	_said_t = 2.6


func _shake(f: int) -> void:
	shake_family = f
	shake_t = 0.6


func _numbers() -> Dictionary:
	return {"speed": kin.speed, "hunger": kin.hunger, "grip": kin.grip, "tough": kin.tough, "sight": kin.sight}


# up to three words for what the change since `before` is worth
func _trade(before: Dictionary) -> void:
	if before.is_empty(): return
	const WORDS := {"speed": ["faster", "slower"], "hunger": ["hungrier", "eats less"], "grip": ["stands firmer", "easy to blow over"], "tough": ["softer", "tougher"], "sight": ["sees further", "sees less"]}
	var found: Array[Dictionary] = []
	var now := _numbers()
	for key: String in WORDS:
		var was: float = before[key]
		var rel: float = (float(now[key]) - was) / maxf(absf(was), 1e-4)
		if absf(rel) < 0.012: continue
		var more := rel > 0.0
		# tough counts what gets through: less of it is tougher, and the arrow points up
		found.append({"text": WORDS[key][0 if more else 1], "up": more != (key == "tough"), "size": absf(rel)})
	if found.is_empty(): return
	found.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.size > y.size)
	trades = []
	for i in mini(found.size(), 3):
		found[i]["age"] = -0.09 * i
		trades.append(found[i])
	_before = {}


# ------------------------------------------------------------------ where things are. "rest" is the body's own space.

func _cam() -> Camera3D:
	return studio.rig.camera


func _offset() -> Vector3:
	# while it runs, everything measures from where it stood
	if not _lap.is_empty(): return _lap.stand
	if not _back.is_empty(): return _back.stand
	var n := body.flesh.nodes.size()
	return body.place(float((n - 1) / 2) / (n - 1), Vector3.ZERO)


func _screen(x: Vector3) -> Vector2:
	return _cam().unproject_position(_offset() + x)


# pixels per unit at this place
func _scale_at(x: Vector3) -> float:
	var cam := _cam()
	return cam.unproject_position(_offset() + x + cam.global_basis.x).distance_to(_screen(x))


func _spine_field() -> FleshBaker:
	if _field == null: _field = FleshBaker.spine_field(kin.design)
	return _field


func _skin_under(screen: Vector2) -> Dictionary:
	var cam := _cam()
	return _spine_field().skin_ray(cam.project_ray_origin(screen) - _offset(), cam.project_ray_normal(screen))


# how many pixels beside the body this place is, 0 on it
func _gap(screen: Vector2) -> float:
	var hit := _skin_under(screen)
	return 0.0 if hit.hit else maxf(_spine_field()._spine_sdf(hit.at), 0.0) * _scale_at(hit.at)


func _ball_at(i: int) -> Vector3:
	var q := kin.design.spine[i]
	return Vector3(0.0, q.x, q.y)


## Part i as lines in rest space, one for each of its sides: where it is pointed at and lit.
func _part_lines(i: int) -> Array[PackedVector3Array]:
	var p := _part(i)
	var out: Array[PackedVector3Array] = []
	if p.is_empty(): return out
	var f := int(p.f)
	var field := _spine_field()
	var fl := body.flesh
	for sd: Array in FleshBaker._sides(p):
		var root := field.skin_at(p.u, sd[1])
		var n := field._normal
		var have: Array[PackedVector3Array] = []
		match f:
			Kin.EYES:
				for e in fl.eyes: have.append(PackedVector3Array([e.at, (e.at as Vector3) + (e.face as Vector3) * float(e.r)]))
			Kin.LEGS:
				for l in fl.legs: have.append(PackedVector3Array([l.root, l.knee, l.foot]))
			Kin.ARMS:
				for l in fl.arms: have.append(PackedVector3Array([l.root, l.knee, l.foot]))
			Kin.TAIL:
				for t in fl.tails: have.append(PackedVector3Array(t.pts))
			Kin.FEELERS, Kin.EARS, Kin.NOSE:
				for t in fl.stalks: have.append(PackedVector3Array(t.pts))
			Kin.WINGS:
				for w in fl.wings: have.append(PackedVector3Array([w.at, w.mid, (w.at as Vector3) + (w.way as Vector3) * float(w.len)]))
			Kin.FINS:
				for w in fl.fins: have.append(PackedVector3Array([w.at, (w.at as Vector3) + (w.way as Vector3) * 0.3 * float(p.l)]))
		var best := 0.4
		var found := PackedVector3Array()
		for h in have:
			var far := h[0].distance_to(root)
			if far < best:
				best = far
				found = h
		if not found.is_empty():
			var shift := root - found[0]
			for k in found.size(): found[k] += shift * (1.0 if k == 0 else 0.9)
		elif f == Kin.MOUTH: found = PackedVector3Array([root, root + n * 0.12])
		elif f in [Kin.SHELL, Kin.SPIKES, Kin.GLANDS]:
			for k in 3:
				var at := field.skin_at(clampf(p.u + (k - 1) * 0.28 * p.l, 0.03, 0.95), sd[1])
				found.append(at + field._normal * 0.07)
		else: found = PackedVector3Array([root, root + n * 0.1])
		out.append(found)
	return out


## What the hand is on at this place of the screen: {kind: "part" or "ball", i} or {}.
func _pick(screen: Vector2) -> Dictionary:
	var s := _marks.unit()
	var ball := -1
	var ball_far := 1e9
	for i in kin.design.spine.size():
		var far := _screen(_ball_at(i)).distance_to(screen)
		if far < ball_far:
			ball_far = far
			ball = i
	var hits: Array[Dictionary] = []
	for i in kin.design.parts.size():
		var f := int(kin.design.parts[i].f)
		var r := REACH[f] * clampf(float(kin.design.parts[i].t), 0.75, 1.5)
		var best := 1.0
		var at := Vector3.ZERO
		for pts in _part_lines(i):
			for k in maxi(pts.size() - 1, 1):
				var a := pts[k]
				var b := pts[mini(k + 1, pts.size() - 1)]
				var sa := _screen(a)
				var sb := _screen(b)
				var on := Geometry2D.get_closest_point_to_segment(screen, sa, sb)
				var score := on.distance_to(screen) / maxf(r * _scale_at(a), 14.0 * s)
				if score < best:
					best = score
					at = a.lerp(b, clampf(sa.distance_to(on) / maxf(sa.distance_to(sb), 0.001), 0.0, 1.0))
		if best < 1.0: hits.append({"i": i, "score": best, "at": at, "r": r, "f": f})
	hits.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.score < y.score)
	var part := {}
	var from := _cam().global_position - _offset()
	for h in hits:
		var to: Vector3 = (h.at as Vector3) - from
		var seen := _spine_field().skin_ray(from, to.normalized())
		if seen.hit and float(seen.t) < to.length() - float(h.r) - 0.16: continue    # behind the body
		part = h
		break
	if not part.is_empty() and float(part.score) < 0.75 and not int(part.f) in [Kin.SHELL, Kin.SPIKES, Kin.GLANDS]: return {"kind": "part", "i": part.i}
	if ball_far < 22.0 * s: return {"kind": "ball", "i": ball}
	if not part.is_empty(): return {"kind": "part", "i": part.i}
	var hit := _skin_under(screen)
	if hit.hit: return {"kind": "ball", "i": clampi(roundi(float(hit.u) * (kin.design.spine.size() - 1)), 0, kin.design.spine.size() - 1)}
	return {}


# ------------------------------------------------------------------ hands

func _hover(at: Vector2) -> void:
	over_slot = -1
	over_eggs = -1
	for k in (1 if first else 2): if _marks.eggs_rect(k).grow(4.0).has_point(at): over_eggs = k
	if over_eggs >= 0: brood = over_eggs
	over_back = _marks.back_rect().grow(8.0).has_point(at)
	over_paint = _marks.paint_at(at)
	for f in Kin.COUNT:
		if _marks.slot_rect(f).has_point(at): over_slot = f
	_over = {}
	if not _lap.is_empty(): return
	if over_slot < 0 and over_eggs < 0 and not over_back and not _marks.paint_rect().has_point(at):
		_over = _pick(at)
		_over_left = _skin_under(at).at.x < 0.0


# start of a change by hand: one step of undo for the whole of it
func _take_hold() -> void:
	_push()
	_before = _numbers()
	_holding = true


func _press(at: Vector2, alt: bool) -> void:
	_end_lap()
	if chosen >= 0 and kin.step(chosen) == 3:
		var names := _marks.branch_rects(chosen)
		for k in 2:
			if names[k].grow(6.0).has_point(at):
				set_branch(k == 0)
				return
	_hover(at)
	if over_slot >= 0:                                     # let go here it is a click, pulled away it comes along
		_end_wheel()
		_drag = {"kind": "slot", "f": over_slot, "start": at, "last": at}
		return
	if not over_paint.is_empty():
		_end_wheel()
		paint(over_paint.row, over_paint.i)
		return
	if _marks.paint_rect().has_point(at): return
	if over_eggs >= 0:
		finish(over_eggs)
		return
	if over_back:
		cancelled.emit()
		return
	_end_wheel()
	if _over.is_empty():
		_drag = {"kind": "turn", "button": MOUSE_BUTTON_LEFT, "last": at}
		return
	var i: int = _over.i
	_take_hold()
	if _over.kind == "ball": _drag = {"kind": "ball", "i": i, "last": at, "raw": _yz(i), "alt": alt, "moved": false, "start": at, "rev": _rev}
	else:
		var lines := _part_lines(i)
		if int(kin.design.parts[i].f) == Kin.LEGS and not alt:
			for l in lines:
				if l.size() > 2 and _screen(l[2]).distance_to(at) < maxf(0.14 * _scale_at(l[2]), 22.0 * _marks.unit()):
					_drag = {"kind": "foot", "i": i, "side": -1.0 if l[2].x < 0.0 else 1.0, "last": at, "moved": false, "start": at, "rev": _rev}
					return
		var root := lines[0][0]
		for l in lines:
			if _screen(l[0]).distance_to(at) < _screen(root).distance_to(at): root = l[0]
		_drag = {"kind": "part", "f": int(kin.design.parts[i].f), "i": i, "from": i, "snap": _snapshot(), "on": true, "grab": _screen(root) - at, "stood": _screen(Vector3.ZERO), "alt": alt, "moved": false, "start": at, "rev": _rev}


func _drag_to(at: Vector2) -> void:
	if _drag.get("pad", false): return                    # the stick has it
	match _drag.kind:
		"turn", "right":
			var by: Vector2 = at - (_drag.last as Vector2)
			_drag.last = at
			if _drag.kind == "right":
				if at.distance_to(_drag.start) < 6.0: return
				_drag.kind = "turn"
			_turn(by.x * 0.008, by.y * 0.005)
		"slot": if at.distance_to(_drag.start) > 9.0: _take_up(int(_drag.f), at)
		"new": _carry(at)
		"ball", "part", "foot":
			if not _drag.moved:
				if at.distance_to(_drag.start) < 4.0: return
				_drag.moved = true
			if _drag.kind == "part":
				_carry(at)
				return
			if _drag.kind == "ball": _push_ball(at - (_drag.last as Vector2))
			else: _pull_foot(at - (_drag.last as Vector2))
			if not _drag.is_empty(): _drag.last = at


# a part comes out of its picture, into the hand
func _take_up(f: int, at: Vector2) -> void:
	_drag = {}
	if f == kin.null_gene:
		_shake(f)
		say(NEVER)
		return
	_take_hold()
	_drag = {"kind": "new", "f": f, "i": -1, "snap": _snapshot(), "on": false, "grab": Vector2.ZERO, "stood": _screen(Vector3.ZERO), "alt": false, "moved": true, "start": at, "rev": _rev}
	_carry(at)


# A part in the hand sits on the skin where it is pointed at. Further off it is loose, and what is let go there is gone.
func _carry(at: Vector2) -> void:
	if _drag.alt:                                          # one more of it comes along, this one stays
		var c := copy_part(_drag.i)
		if c < 0:
			_let_go()
			return
		_drag.i = c
		_drag.from = c
		_drag.snap = _snapshot()
		_drag.alt = false
	var to := _held_at(at)
	var on: bool = _drag.on
	var want := to.y < _marks.slot_rect(0).position.y and _gap(to) < (PULL_OFF if on else PUT_ON) * _marks.unit()
	if want != on:
		_restore((_drag.snap as Dictionary).duplicate(true))        # as it was before this hand
		if want and _drag.kind == "new":
			var place := _place_at(to)
			_drag.i = add_part(int(_drag.f), place.u, place.dir)
			if int(_drag.i) < 0:                           # no clay, no room: it falls back into its picture
				_drag.on = false
				_let_go()
				return
		elif want: _drag.i = _drag.from
		elif _drag.kind == "part": remove_part(int(_drag.from))
		_drag.on = want
	if want:
		_drag_part(at)
		in_hand = {}
	else:
		_over = {}
		in_hand = {"f": int(_drag.f), "at": at, "off": _drag.kind == "part"}


# Where the hand is on the body. With legs under it the body stands up, and the hand goes up with it: else the leg would drop off again.
func _held_at(at: Vector2) -> Vector2:
	var here := _screen(Vector3.ZERO)
	return at + (_drag.grab as Vector2) + here - (_drag.get("stood", here) as Vector2)


# the place on the skin under this place of the screen: {u, dir}
func _place_at(screen: Vector2) -> Dictionary:
	var hit := _skin_under(screen)
	var q := kin.design.at(hit.u)
	var out: Vector3 = (hit.at as Vector3) - Vector3(0.0, q.x, q.y)
	return {"u": float(hit.u), "dir": kin.design.frame(hit.u).transposed() * out if out.length() > 0.02 else Vector3.ZERO}


# a foot goes with the hand: along the ground to the side, and up or down with a shorter or a longer leg
func _pull_foot(by: Vector2) -> void:
	var k := 1.0 / maxf(_scale_at(Vector3.ZERO), 1.0)
	var go := _cam().global_basis.x * by.x * k
	set_foot(int(_drag.i), go.x * float(_drag.side), go.z, by.y * k * 1.3)
	_over = {"kind": "part", "i": int(_drag.i)}


# the hand moved by `by` pixels while it holds a ball
func _push_ball(by: Vector2) -> void:
	var i: int = _drag.i
	var b := _ball_at(i)
	var here := _screen(b)
	var up := (_screen(b + Vector3(0, 0.1, 0)) - here) * 10.0
	var back := (_screen(b + Vector3(0, 0, 0.1)) - here) * 10.0
	# the least squares way: seen nearly end on, the plane of the spine does not run off
	var soft := pow(0.3 * _scale_at(b), 2.0)
	var a := up.dot(up) + soft
	var c := back.dot(back) + soft
	var m := up.dot(back)
	var det := maxf(a * c - m * m, 1e-6)
	var move := Vector2((c * up.dot(by) - m * back.dot(by)) / det, (a * back.dot(by) - m * up.dot(by)) / det)
	var was: Vector2 = _drag.raw
	var raw := was + move
	raw = _yz(i) + (raw - _yz(i)).limit_length(0.3)
	var n := kin.design.spine.size()
	var k := move_ball(i, raw, _drag.alt, was)
	_drag.i = k
	_drag.raw = _yz(k) if kin.design.spine.size() != n else raw
	if kin.design.spine.size() != n: _drag.alt = false
	_over = {"kind": "ball", "i": k}


func _drag_part(at: Vector2) -> void:
	var place := _place_at(_held_at(at))
	if (place.dir as Vector3) == Vector3.ZERO: return
	slide_part(_drag.i, place.u, place.dir)
	_over = {"kind": "part", "i": _drag.i}


func _let_go() -> void:
	if _drag.is_empty(): return
	var d := _drag
	var kind: String = d.kind
	_drag = {}
	in_hand = {}
	if kind == "slot":
		_before = _numbers()
		if choose(int(d.f)): _trade(_before)
		return
	if kind not in ["ball", "part", "new", "foot"]: return
	_holding = false
	_rest_t = 0.3
	if d.get("rev", _rev) == _rev or kind == "new" and not d.on:
		_undo.pop_back()
		return
	_trade(_before)
	if kind == "new" and not (d.snap.parts as Array).any(func(p: Dictionary) -> bool: return int(p.f) == int(d.f)): _owe_lap(int(d.f))


## Nobody has put anything on yet: which picture glides over to the body to show how it is done, and where to. {} when nobody needs it.
func show_how() -> Dictionary:
	if _put > 0 or _idle < (2.2 if first or fresh or practice else 9.0) or not _drag.is_empty() or body == null or not _lap.is_empty(): return {}
	if not first and not open_question(): return {}
	var f := Kin.EYES if kin.null_gene != Kin.EYES else Kin.MOUTH
	if not first: f = wanted()[0]
	var u: float = [0.93, 0.98, 0.35, 0.7, 0.05, 0.4, 0.5, 0.6, 0.45, 0.95, 0.93, 1.0, 0.4][f]
	return {"f": f, "to": _screen(_spine_field().skin_at(u, Vector3(0.8, -0.5 if f in [Kin.LEGS, Kin.ARMS] else 0.5, 0.0)))}


func _turn(yaw: float, pitch: float) -> void:
	_cam_yaw = wrapf(_cam_yaw - yaw, -PI, PI)
	_cam_pitch = clampf(_cam_pitch + pitch, 0.03, 1.0)


# a run of small changes on the same thing is one step of undo
func _wheel(tag: String, change: Callable) -> void:
	if not _drag.is_empty(): return
	if tag != _wheel_tag:
		_end_wheel()
		_take_hold()
		_wheel_tag = tag
	_wheel_t = 0.55
	_holding = true
	change.call()


func _end_wheel() -> void:
	if _wheel_tag == "": return
	_wheel_tag = ""
	_holding = false
	_trade(_before)


func _wheeled(way: float, shift: bool, ctrl: bool) -> void:
	_hover(_mouse)
	if _over.is_empty():
		_zoom = clampf(_zoom * (1.0 - way * 0.08), 0.6, 1.5)
		return
	var i: int = _over.i
	if _over.kind == "ball":
		if shift: _wheel("widen%d" % i, widen_ball.bind(i, way * 0.07))
		else: _wheel("swell%d" % i, swell_ball.bind(i, way * 0.022))
	elif ctrl: _wheel("bend%d" % i, bend_part.bind(i, way * 0.15))
	elif shift: _wheel("thick%d" % i, thicken_part.bind(i, way * 0.1))
	else: _wheel("long%d" % i, stretch_part.bind(i, way * 0.1))


func _over_part() -> int:
	return int(_over.i) if _over.get("kind", "") == "part" else -1


func _unhandled_input(event: InputEvent) -> void:
	if not _open or studio == null: return
	if event.is_pressed(): _idle = 0.0
	if event is InputEventMouseMotion:
		device = "keys"
		focus = -1
		_mouse = event.position
		if _drag.is_empty(): _hover(_mouse)
		else: _drag_to(_mouse)
	elif event is InputEventMouseButton: _click(event)
	elif event is InputEventKey:
		if event.pressed: _key(event)
	elif event is InputEventJoypadButton:
		if event.pressed: _pad(event.button_index)
	else: return
	get_viewport().set_input_as_handled()


func _click(e: InputEventMouseButton) -> void:
	_mouse = e.position
	if e.pressed: _end_lap()
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed: _wheeled(1.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0, e.shift_pressed, e.ctrl_pressed)
		MOUSE_BUTTON_LEFT:
			if e.pressed:
				if _drag.is_empty(): _press(e.position, e.alt_pressed)
			elif not _drag.is_empty() and _drag.get("button", MOUSE_BUTTON_LEFT) == MOUSE_BUTTON_LEFT: _let_go()
		MOUSE_BUTTON_RIGHT:
			if e.pressed:
				if not _drag.is_empty(): return
				_end_wheel()
				_hover(e.position)
				if over_slot >= 0:
					_before = _numbers()
					shed(over_slot)
					_trade(_before)
				else: _drag = {"kind": "right", "button": MOUSE_BUTTON_RIGHT, "last": e.position, "start": e.position}
			elif _drag.get("button", 0) == MOUSE_BUTTON_RIGHT:
				var click: bool = _drag.kind == "right"
				_drag = {}
				_hover(e.position)
				if click and _over_part() >= 0: _take_off(_over_part())


func _take_off(i: int) -> void:
	_before = _numbers()
	remove_part(i)
	_over = {}
	_trade(_before)


func _key(e: InputEventKey) -> void:
	device = "keys"
	_end_lap()
	if e.keycode == KEY_Z:
		undo()
		return
	if e.echo: return
	_end_wheel()
	match e.keycode:
		KEY_ENTER, KEY_KP_ENTER: finish()
		KEY_1, KEY_KP_1: finish(0)
		KEY_2, KEY_KP_2: finish(1)
		KEY_ESCAPE: cancelled.emit()
		KEY_M:
			if _over_part() >= 0: pair_part(_over_part())
		KEY_V:
			if _over_part() >= 0: form_part(_over_part())
		KEY_X:
			_let_go()
			if _over_part() >= 0: _take_off(_over_part())


## The pad has the hand now: whatever the mouse was over is let go, so that never two things look chosen.
func _to_pad() -> void:
	device = "pad"
	over_eggs = -1
	over_back = false
	over_paint = {}
	over_slot = -1


func _pad(button: int) -> void:
	_to_pad()
	_end_lap()
	_end_wheel()
	match button:
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			var way := 1 if button == JOY_BUTTON_DPAD_RIGHT else -1
			focus = posmod(focus + way, Kin.COUNT + 2) if focus >= 0 else (wanted()[0] if not wanted().is_empty() else 0)
			if focus >= Kin.COUNT: brood = focus - Kin.COUNT
			_over = {}
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			if _over_part() >= 0: _wheel("long%d" % _over_part(), stretch_part.bind(_over_part(), 0.1 if button == JOY_BUTTON_DPAD_UP else -0.1))
		JOY_BUTTON_A:
			if focus >= Kin.COUNT: finish(focus - Kin.COUNT)
			elif focus >= 0:
				_before = _numbers()
				if choose(focus): _trade(_before)
		JOY_BUTTON_X:
			if focus >= 0 and focus < Kin.COUNT:
				_before = _numbers()
				shed(focus)
				_trade(_before)
			elif _over_part() >= 0: _take_off(_over_part())
		JOY_BUTTON_Y: undo()
		JOY_BUTTON_B: cancelled.emit()
		JOY_BUTTON_START: finish()
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			# balls from the tail to the head, then the parts
			var balls := kin.design.spine.size()
			var all := balls + kin.design.parts.size()
			var now := -1 if button == JOY_BUTTON_RIGHT_SHOULDER else 0
			if not _over.is_empty(): now = int(_over.i) + (0 if _over.kind == "ball" else balls)
			now = posmod(now + (1 if button == JOY_BUTTON_RIGHT_SHOULDER else -1), all)
			_over = {"kind": "ball", "i": now} if now < balls else {"kind": "part", "i": now - balls}
			focus = -1


func _pad_sticks(dt: float) -> void:
	for id: int in Input.get_connected_joypads().slice(0, 1):
		var right := Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y))
		if right.length() > 0.2: _turn(right.x * 2.2 * dt, right.y * 1.2 * dt)
		var left := Vector2(Input.get_joy_axis(id, JOY_AXIS_LEFT_X), Input.get_joy_axis(id, JOY_AXIS_LEFT_Y))
		if left.length() > 0.25 and not _over.is_empty():
			_to_pad()
			focus = -1
			var by := left * 320.0 * _marks.unit() * dt
			if _drag.is_empty():
				_end_wheel()
				_take_hold()
				var i: int = _over.i
				if _over.kind == "ball": _drag = {"kind": "ball", "i": i, "raw": _yz(i), "alt": false, "pad": true, "rev": _rev}
				else: _drag = {"kind": "part", "i": i, "at": _screen(_part_lines(i)[0][0]), "grab": Vector2.ZERO, "alt": false, "pad": true, "rev": _rev}
			if _drag.get("pad", false):
				if _drag.kind == "ball": _push_ball(by)
				else:
					_drag.at = (_drag.at as Vector2) + by
					_drag_part(_drag.at)
		elif _drag.get("pad", false): _let_go()
		var squeeze := Input.get_joy_axis(id, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(id, JOY_AXIS_TRIGGER_LEFT)
		if absf(squeeze) > 0.15 and not _over.is_empty() and _drag.is_empty():
			var i: int = _over.i
			if _over.kind == "ball": _wheel("swell%d" % i, swell_ball.bind(i, squeeze * 0.25 * dt))
			else: _wheel("thick%d" % i, thicken_part.bind(i, squeeze * 1.2 * dt))


## The key for "Back", for the device in the hand.
func key_hint() -> String: return "B" if device == "pad" else "Esc"


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	if not _open or body == null: return
	clock += delta
	_idle += delta
	_said_t = maxf(_said_t - delta, 0.0)
	_rest_t = maxf(_rest_t - delta, 0.0)
	shake_t = maxf(shake_t - delta, 0.0)
	if shake_t <= 0.0: shake_family = -1
	for w in trades: w.age = float(w.age) + delta
	if not trades.is_empty() and float(trades[0].age) > 2.8: trades = []
	if _wheel_tag != "":
		_wheel_t -= delta
		if _wheel_t <= 0.0: _end_wheel()
	_pad_sticks(delta)
	_count_bare(delta)
	_due(delta)
	_bake()
	_frame(1.0 - exp(-6.0 * delta))
	_pose(delta)
	_roll_clay(delta)
	_marking()
	_lines()
	_marks.queue_redraw()


# one bake at a time, always of the newest shape
func _bake() -> void:
	if not _job.is_empty():
		if not WorkerThreadPool.is_task_completed(_job.task): return
		WorkerThreadPool.wait_for_task_completion(_job.task)
		var f: Flesh = _job.out[0]
		_shown_rev = _job.rev
		_shown_cell = _job.cell
		_job = {}
		body.swap(f, _mats)
		body.mi.set_instance_shader_parameter("tint", kin.tint())
	var fine := not _holding and _rest_t <= 0.0
	if _rev == _shown_rev and not (fine and _shown_cell != FleshBaker.FINE): return
	var cell := FleshBaker.FINE if fine else FleshBaker.DRAFT
	var out: Array = []
	var design := kin.design.copy()
	var steps := kin.steps.duplicate()
	var branch := kin.branch
	_job = {"out": out, "rev": _rev, "cell": cell}
	_job["task"] = WorkerThreadPool.add_task(func() -> void: out.append(FleshBaker.bake(design, steps, branch, cell, not fine)), true)


func _finish_job() -> void:
	if _job.is_empty(): return
	WorkerThreadPool.wait_for_task_completion(_job.task)
	_job = {}


## True while the skin on the table is not yet the fine one of the shape as it is.
func baking() -> bool:
	return not _job.is_empty() or _rev != _shown_rev or _shown_cell != FleshBaker.FINE


# the camera: round the animal, far enough for all of it, above the pictures. It does not move while a hand is on the body.
func _frame(k: float) -> void:
	var cam := _cam()
	var half := tan(deg_to_rad(CameraRig.FOV) * 0.5)
	if _drag.is_empty() and _wheel_tag == "":
		var f := body.flesh
		var top := f.ride + f.box.end.y
		var across := maxf(f.box.size.z, f.box.size.x)
		var want := clampf(maxf(top / (2.0 * 0.56), across / (2.0 * 1.78 * 0.40)) / half, 3.4, 16.0)
		_dist = lerpf(_dist, want, k)
		_target = _target.lerp(Vector3(0.0, Studio.TABLE_Y + top * 0.5, f.box.get_center().z), k)
	var away := Vector3.ZERO
	# half the way over the table and most of the way up: a leap must not leave the picture
	if not _lap.is_empty(): away = Vector3(body.at.x * 0.5, body.air * 0.8, body.at.z * 0.5)
	var after := 1.0 - pow(1.0 - k, 1.0 if not _lap.is_empty() else 2.5)     # quicker back than out
	_lap_look = _lap_look.lerp(away, after)
	_lap_far = lerpf(_lap_far, 0.0 if _lap.is_empty() else 1.0, after)
	var d := _dist * _zoom * (1.0 + 0.12 * _lap_far + 0.12 * maxf(_lap_look.y, 0.0))
	var dir := Vector3(sin(_cam_yaw) * cos(_cam_pitch), sin(_cam_pitch), -cos(_cam_yaw) * cos(_cam_pitch))
	cam.global_position = _target + _lap_look + dir * d
	cam.look_at(_target + _lap_look, Vector3.UP)
	cam.v_offset = -0.20 * d * half
	# the light stays where it is to the eye, as if the animal turned on the table
	studio.key.rotation_degrees = Vector3(-50.0, -128.0 - rad_to_deg(_cam_yaw), 0.0)


func _pose(delta: float) -> void:
	var cam := _cam()
	body.less_motion = less_motion
	var dt := minf(delta, 0.05)
	_roll_puff(dt)
	if not _lap.is_empty():
		_run_lap(dt)
		body.step(dt)
		body.nudge_spine(kin.design.spine)
		return
	if not _back.is_empty(): _go_back(dt)
	body.look = body.head_at() + Vector3(0.0, 0.0, -3.0)          # the head stays still so that it can be pointed at
	body.step(dt)
	body.nudge_spine(kin.design.spine)
	var at := _mouse
	if device == "pad" and not _over.is_empty(): at = _screen(_over_at())
	body.eyes_to(cam.project_ray_origin(at) + cam.project_ray_normal(at) * _dist * _zoom * 0.6)


func _over_at() -> Vector3:
	if _over.kind == "ball": return _ball_at(mini(_over.i, kin.design.spine.size() - 1))
	return _part_lines(_over.i)[0][0]


func _marking() -> void:
	mark = {}
	if int(_over.get("i", 0)) >= (kin.design.spine.size() if _over.get("kind", "") == "ball" else kin.design.parts.size()): _over = {}
	if _over.get("kind", "") == "ball":
		var i: int = _over.i
		var b := _ball_at(i)
		mark = {"at": _screen(b), "r": kin.design.spine[i].z * _scale_at(b)}
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	var p := _over_part()
	if p >= 0:
		var r := REACH[int(kin.design.parts[p].f)] * float(kin.design.parts[p].t) * 0.85
		for pts in _part_lines(p):
			for k in maxi(pts.size() - 1, 1):
				if a.size() >= 24: break
				var from := pts[k]
				var to := pts[mini(k + 1, pts.size() - 1)]
				a.append(Vector4(from.x, from.y, from.z, r))
				b.append(Vector4(to.x, to.y, to.z, 0.0))
	_glow.set_shader_parameter("count", a.size())
	a.resize(24)
	b.resize(24)
	_glow.set_shader_parameter("a", a)
	_glow.set_shader_parameter("b", b)
	# while it runs the words stay where they were, and fade if it runs into them
	var clear := 1.0
	if _lap.is_empty():
		trade_at = _screen(Vector3(0.0, body.flesh.box.get_center().y, body.flesh.box.get_center().z))
		trade_at.x = minf(trade_at.x + maxf(body.flesh.box.size.z, body.flesh.box.size.x) * 0.5 * _scale_at(Vector3.ZERO), _marks.span().x - 260.0)
	else:
		var u := _marks.unit()
		var words := Rect2(trade_at + Vector2(0.0, -40.0) * u, Vector2(220.0, 130.0) * u)
		var at := body.place(0.5, Vector3(0.0, body.flesh.box.get_center().y, 0.0))
		var on := _cam().unproject_position(at)
		var across := on.distance_to(_cam().unproject_position(at + _cam().global_basis.x * _half_size()))
		if on.distance_to(on.clamp(words.position, words.end)) < across: clear = 0.0
	trade_fade = move_toward(trade_fade, clear, get_process_delta_time() * 6.0)


func _lines() -> void:
	var pad := device == "pad"
	var slot := over_slot if not pad else (focus if focus < Kin.COUNT else -1)
	line = ""
	sub_line = ""
	if slot >= 0:
		if slot == kin.null_gene: line = NEVER
		else:
			var s := kin.step(slot)
			var hunter := kin.hunter_branch(slot) if s == 3 else meat >= 0.5
			line = "%s. %s" % [Kin.step_name(slot, maxi(s, 1), hunter), Kin.does(slot, maxi(s, 1), hunter)]
			var asked := slot in wanted() and kin.passes(missing) == 0
			var price := Kin.clay_of(slot, maxi(Kin.need(missing, slot), 1) if asked else _first_step(slot)) - Kin.clay_of(slot, s)
			if s == 0 or asked: sub_line = "%s   Costs %d clay." % ["A to put it on." if pad else "Drag it onto the body.", price]
			elif _had[slot] == 0: sub_line = "A to put on one more.   X to take it off." if pad else "Drag over one more, for free.   Right-click to take it off."
			else: sub_line = "A to grow it.   X to take a step off." if pad else "Click to grow it.   Drag over one more, for free."
	elif _over_part() >= 0:
		var p := kin.design.parts[_over_part()]
		var f := int(p.f)
		var s := maxi(kin.step(f), 1)
		line = "%s. %s" % [Kin.step_name(f, s, kin.hunter_branch(f)), Kin.does(f, s, kin.hunter_branch(f))]
		sub_line = "Stick: move.   Triggers: thickness.   D-pad: length.   X: remove." if pad else "Drag: move, or pull it off.   Scroll: length.   Shift+scroll: thickness.   M: mirror.   V: shape."
		if not pad and f == Kin.LEGS: sub_line = "Drag the foot: stance.   " + sub_line
	elif _over.get("kind", "") == "ball":
		line = "Body"
		sub_line = "Stick: move.   Triggers: thickness." if pad else "Drag: move.   Scroll: thickness.   Shift+scroll: width.   Alt+drag: pull out a new lump."
	if fresh and slot < 0:
		line = ""
		sub_line = ""
	# what the two answers are like, side by side with what they do elsewhere
	var way := wanted().find(slot if slot >= 0 else chosen)
	if way >= 0 and (slot >= 0 or line == ""):
		var own := missing == wanted()[way]
		line = str(WildWords.WAYS[missing][0 if own else 1])
	var eggs := over_eggs if not pad else focus - Kin.COUNT
	if eggs >= 0:
		line = WildWords.BROODS[eggs]
		sub_line = ""
	line = line.replace("F: ", "%s: " % ("Y" if pad else WildInput.name_of(KEY_F)))      # the key as printed, or the button the special part has on a pad
	if not in_hand.is_empty() or first and eggs >= 0:
		line = ""
		sub_line = ""
	# the one pattern that does something
	if over_paint.get("row", -1) == 2 and int(over_paint.i) == Looks.PATTERNS:
		line = "Fur. Keeps the hunger down in the first frost."
		sub_line = ""
	# a bare body, and nothing else to say. Somebody new has it on a card at the top instead
	if first and not fresh and line == "" and kin.design.parts.is_empty() and in_hand.is_empty() and over_eggs < 0: line = "%s Every part costs clay." % first_words()
	if _said_t > 0.0: line = _said


# ------------------------------------------------------------------ the lap: one small round to show what the new part is for

## True while it runs round the table.
func lapping() -> bool:
	return not _lap.is_empty()


func _owe_lap(f: int) -> void:
	var now := _pair_mask()
	for p in Kin.PAIRS.size():
		if now & ~_tied & (1 << p):
			_lap_pair = p
			Sfx.play("sfx_lock", 0.8, -9.0)          # the thread has become a rope
			break
	_tied = now
	_lap_due = f
	_lap_wait = LAP_AFTER if not first else 1.6          # the first body gets many parts, one after the other


func _pair_mask() -> int:
	var m := 0
	for p in Kin.PAIRS.size(): if kin.pair(p): m |= 1 << p
	return m


## What the tray ties together: a rope for every pair that is complete, and at most one thread, where one half is on and the other can be paid.
func ties() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if kin == null: return out
	var thread := {}
	var free := clay - used_clay()
	for p in Kin.PAIRS.size():
		var a: int = Kin.PAIRS[p][0]
		var b: int = Kin.PAIRS[p][1]
		if kin.pair(p):
			out.append({"a": a, "b": b, "done": true})
			continue
		if not thread.is_empty(): continue
		for half: Array in [[a, b], [b, a]]:
			var on: int = half[0]
			var other: int = half[1]
			# the eel's jolt is a third step, the grazer's: from a second step of the glands it can still be taken
			var want := 3 if p == Kin.Pair.EEL and other == Kin.GLANDS else 2
			if kin.step(on) >= (3 if p == Kin.Pair.EEL and on == Kin.GLANDS else 2) and other != kin.null_gene \
					and kin.step(other) < want and Kin.clay_of(other, want) - Kin.clay_of(other, kin.step(other)) <= free:
				thread = {"a": a, "b": b, "done": false}
				break
	if not thread.is_empty(): out.append(thread)
	return out


func _forget_lap() -> void:
	_lap_pair = -1
	_lap_due = -1
	_lap = {}
	_back = {}
	_lap_look = Vector3.ZERO
	_lap_far = 0.0
	_puff = []


# start it once the hand is free and the fine skin is on
func _due(delta: float) -> void:
	if _lap_due < 0: return
	_lap_wait = maxf(_lap_wait - delta, 0.0)
	if _lap_wait > 0.0 or baking() or not _drag.is_empty() or _wheel_tag != "" or _rest_t > 0.0: return
	if less_motion or studio == null:
		_lap_due = -1
		return
	_start_lap(_lap_due)
	_lap_due = -1


func _start_lap(f: int) -> void:
	var third := kin.step(f) == 3
	var hunter := third and kin.hunter_branch(f)
	var way := _free_round(clampf(0.9 + 0.55 * body.flesh.box.size.z, 1.3, 2.3))
	var r := way.y
	var round_len := TAU * r
	var speed := kin.speed / WildSim.S * (1.0 if not third else (1.2 if hunter else 0.85))
	_back = {}
	_over = {}
	var pair := _lap_pair
	_lap_pair = -1
	_lap = {"pair": pair, "f": f, "r": r, "side": way.x, "len": round_len, "v": maxf(speed, round_len / LAP_LONGEST), "s": 0.0, "t": 0.0,
		"act": -1.0, "act_time": 1.7 if pair >= 0 else (1.1 if not third else (0.95 if hunter else 1.3)), "high": 1.0 if not third else (0.7 if hunter else 1.3),
		"beat": 0, "stand": _offset()}


# half the animal, in units, as a ball round its middle
func _half_size() -> float:
	var size := body.flesh.box.size
	return 0.42 * maxf(size.y, maxf(size.x, size.z))


# which way round and how wide, so that it stays in the picture and off the loose clay: (side 1 or -1, radius). Tries the
# camera as it will follow.
func _free_round(r: float) -> Vector2:
	var cam := _cam()
	var was := cam.global_transform
	var view := get_viewport().get_visible_rect().size
	var u := minf(view.x / 1920.0, view.y / 1080.0)
	var free := clay - mini(used_clay(), clay)
	var balls := Rect2(Vector2(70.0, 728.0) * u, Vector2(290.0, 50.0 * ceilf(free / 6.0)) * u)
	var dir := Vector3(sin(_cam_yaw) * cos(_cam_pitch), sin(_cam_pitch), -cos(_cam_yaw) * cos(_cam_pitch))
	var d := _dist * _zoom * 1.12
	var mid := body.flesh.ride + body.flesh.box.get_center().y
	var stood := _target + dir * (_dist * _zoom)
	cam.global_position = stood
	cam.look_at(_target, Vector3.UP)
	var centre := Vector3(0.0, Studio.TABLE_Y + mid, 0.0)
	var home := cam.unproject_position(centre).distance_to(cam.unproject_position(centre + cam.global_basis.x * _half_size()))
	var best := Vector2(1.0, r)
	var least := INF
	for wide: float in [1.0, 0.85, 0.7, 0.55]:
		for side: float in [1.0, -1.0]:
			var bad := (1.0 - wide) * 300.0            # a wide round is the better one
			for k in range(1, 16):
				var phi := TAU * k / 16.0
				var rr := maxf(r * wide, 1.0)
				var at := Vector3(side * rr * (1.0 - cos(phi)), Studio.TABLE_Y + mid, -rr * sin(phi))
				var follow := _target + Vector3(at.x, 0.0, at.z) * 0.5 * minf(k / 5.0, 1.0)     # it is late at the start
				cam.global_position = follow + dir * d
				cam.look_at(follow, Vector3.UP)
				if cam.is_position_behind(at):
					bad += 2000.0
					continue
				var p := cam.unproject_position(at)
				var half := p.distance_to(cam.unproject_position(at + cam.global_basis.x * _half_size()))
				if free > 0: bad += maxf(half - p.distance_to(p.clamp(balls.position, balls.end)), 0.0) * 2.5
				bad += maxf(half - p.x, 0.0) * 0.3 + maxf(p.x + half - view.x, 0.0) * 0.3 + maxf(p.y + half * 0.75 - (view.y - 200.0 * u), 0.0) * 3.0 + p.y * 0.002
				bad += maxf(half - home * 1.3, 0.0) * 2.0
			if bad < least:
				least = bad
				best = Vector2(side, maxf(r * wide, 1.0))
	cam.global_transform = was
	return best


func _run_lap(dt: float) -> void:
	var l := _lap
	var f: int = l.f
	var total: float = l.len
	var act_time: float = l.act_time
	var s: float = l.s
	l.t = float(l.t) + dt
	var pair: int = l.pair
	var running := f in RUNNING_ACTS if pair < 0 else pair in [Kin.Pair.SKIM, Kin.Pair.BALL]
	if running and float(l.act) < 0.0 and s >= total * LAP_ACT_AT: l.act = 0.0

	# how fast: eased in and out, and slow enough that a running act has room before the end
	var v: float = l.v
	if running and float(l.act) >= 0.0: v = minf(v, total * (1.0 - LAP_ACT_AT) / act_time)
	var rest := total - s
	var pace := v * smoothstep(0.0, 1.0, minf(float(l.t) / 0.35, 1.0) * 0.85 + 0.15) * clampf(sqrt(rest / (v * 0.225)), 0.12, 1.0)
	s = minf(s + pace * dt, total)
	l.s = s

	var was := body.at
	var side: float = l.side
	var r: float = l.r
	var phi := s / r
	if s >= total: body.at = Vector3(0.0, Studio.TABLE_Y, 0.0)
	else: body.at = Vector3(side * r * (1.0 - cos(phi)), Studio.TABLE_Y, -r * sin(phi))
	body.yaw = 0.0 if s >= total else -side * phi
	body.vel = Vector2(body.at.x - was.x, body.at.z - was.z) / dt

	_calm_body()
	if float(l.act) < 0.0 and s >= total: l.act = 0.0
	if float(l.act) >= 0.0 and float(l.act) < 1.0:
		var k := minf(float(l.act) + dt / act_time, 1.0)
		l.act = k
		if pair < 0: _act(f, k)
		else: _pair_act(pair, k)
	if s >= total and float(l.act) >= 1.0:
		_calm_body()
		body.vel = Vector2.ZERO
		_lap = {}
		_back = {}


# the moods the lap may have set, back to nothing
func _calm_body() -> void:
	body.air = 0.0
	body.crouch = 0.0
	body.swim = 0.0
	body.glide = 0.0
	body.hold = 0.0
	body.wag = 0.0
	body.angry = 0.0
	body.roll = 0.0
	body.dig = 0.0
	body.skim = 0.0
	body.perk = 0.0
	body.gape = 0.0
	body.look = Vector3.INF


# once each time k passes `at`
func _beat(k: float, at: float, number: int) -> bool:
	if k < at or int(_lap.beat) >= number: return false
	_lap.beat = number
	return true


# up from a to b, down from c to d
static func _swell(k: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, k) * (1.0 - smoothstep(c, d, k))


# a place seen from the head, turned `side` radians from straight ahead
func _seen(side: float, up: float, far: float) -> Vector3:
	return body.head_at() + Vector3(0.0, up, 0.0) + Vector3(0.0, 0.0, -far).rotated(Vector3.UP, body.yaw + side)


# the act itself, k 0..1
func _act(f: int, k: float) -> void:
	var high: float = _lap.high
	var bump := _swell(k, 0.0, 0.2, 0.8, 1.0)
	match f:
		Kin.EYES:
			if k < 0.3: body.look = _seen(1.1, 0.0, 3.0)
			elif k < 0.55: body.look = _seen(-1.1, 0.0, 3.0)
			elif k < 0.82: body.look = _seen(0.0, 2.5, 2.0)
			if _beat(k, 0.85, 1): body.set("_blink", 1.0)
		Kin.MOUTH:
			if _beat(k, 0.1, 1) or _beat(k, 0.55, 2): body.bite()
		Kin.LEGS:
			var j := clampf((k - 0.1) / 0.75, 0.0, 1.0)
			body.air = 0.9 * high * 4.0 * j * (1.0 - j)
			if _beat(k, 0.1, 1): body.poke(3.0)
			if _beat(k, 0.85, 2): body.poke(-3.5)
		Kin.ARMS:
			body.hold = bump * (0.72 + 0.28 * sin(k * TAU * 4.0))
		Kin.TAIL:
			body.wag = 1.0 if k < 0.95 else 0.0
			body.yaw = PI * _swell(k, 0.0, 0.4, 0.6, 1.0) * float(_lap.side)
		Kin.SHELL:
			body.crouch = _swell(k, 0.0, 0.18, 0.66, 0.72)
			if _beat(k, 0.7, 1): body.poke(3.5 * high)
		Kin.FINS:
			body.swim = bump
			body.air = 0.35 * high * bump
		Kin.WINGS:
			body.air = 1.0 * high * _swell(k, 0.0, 0.4, 0.45, 0.92)
			body.glide = 0.3 if k < 0.45 else _swell(k, 0.45, 0.55, 0.85, 0.95)
			if _beat(k, 0.92, 1): body.poke(-2.0)
		Kin.SPIKES:
			body.angry = bump
			if _beat(k, 0.12, 1): body.poke(4.0)
			if _beat(k, 0.42, 2) or _beat(k, 0.68, 3): body.poke(-4.0 * high)
		Kin.FEELERS:
			body.look = _seen(0.0, -1.6, 0.9)
			body.crouch = 0.28 * bump
		Kin.NOSE:
			body.look = _seen(sin(k * TAU * 2.0) * 0.8, -1.6, 0.9)
			body.crouch = 0.22 * bump
			if _beat(k, 0.45, 1) or _beat(k, 0.75, 2): body.poke(1.0)
		Kin.EARS:
			if body.has_method("fidget"):
				if _beat(k, 0.05, 1) or _beat(k, 0.55, 2): body.call("fidget", "ear")
			elif k < 0.75: body.look = _seen(0.7, 0.9, 2.0)
		Kin.GLANDS:
			body.crouch = 0.45 * _swell(k, 0.0, 0.3, 0.42, 0.5)
			body.angry = 0.6 * _swell(k, 0.0, 0.3, 0.42, 0.5)
			if _beat(k, 0.46, 1):
				body.poke(-2.0)
				_puff_out()
	if k >= 1.0: _calm_body()


# what two parts do together, k 0..1: each one gathers itself, does it, and settles
func _pair_act(p: int, k: float) -> void:
	var bump := _swell(k, 0.0, 0.2, 0.8, 1.0)
	var ahead := Vector3(-sin(body.yaw), 0.0, -cos(body.yaw))
	match p:
		Kin.Pair.SKIM:
			# down low as if in the water, then out in one stretch and a glide
			body.swim = _swell(k, 0.0, 0.14, 0.2, 0.3)
			var j := clampf((k - 0.27) / 0.66, 0.0, 1.0)
			body.air = 1.15 * sin(PI * pow(j, 0.75))
			body.skim = _swell(k, 0.25, 0.3, 0.45, 0.55)
			body.glide = _swell(k, 0.42, 0.55, 0.82, 0.92)
			if _beat(k, 0.02, 1): body.poke(-3.0)
			if _beat(k, 0.27, 2):
				body.poke(5.0)
				_puff_out(Color("9fd0e0"), body.at)
			if _beat(k, 0.93, 3):
				body.poke(-4.0)
		Kin.Pair.BALL:
			body.roll = 1.0 if k > 0.08 and k < 0.72 else 0.0
			if _beat(k, 0.1, 1) or _beat(k, 0.4, 2) or _beat(k, 0.74, 3): _puff_out(Color("#cfc3b0"), body.at + Vector3(0.0, 0.1, 0.0))
		Kin.Pair.DIG:
			body.dig = _swell(k, 0.05, 0.2, 0.75, 0.9)
			if _beat(k, 0.25, 1) or _beat(k, 0.45, 2) or _beat(k, 0.65, 3): _puff_out(Color("5a3d28"), body.at + ahead * (body.flesh.box.size.z * 0.6))
			if _beat(k, 0.9, 4): body.poke(2.5)
		Kin.Pair.THORN:
			if _beat(k, 0.12, 1): body.pluck()
			body.look = _seen(0.0, -0.2, 3.0)
			if _beat(k, 0.45, 2):
				body.bite()
				_puff_out(FleshBody.vivid(kin.looks.second), body.head_at(), ahead * 3.0)
			if _beat(k, 0.6, 3): body.poke(-2.5)
		Kin.Pair.EEL:
			body.swim = bump
			if _beat(k, 0.38, 1): body.poke(-3.5)
			if _beat(k, 0.48, 2):
				body.poke(4.5)
				for i in 2: _puff_out(Color("e9e2cf"), body.at + Vector3(0.0, 0.12, 0.0))
		Kin.Pair.CALL:
			body.perk = _swell(k, 0.0, 0.2, 0.8, 1.0)
			body.look = _seen(0.0, 0.4, 3.0)
			body.crouch = 0.45 * _swell(k, 0.0, 0.25, 0.75, 1.0)
			body.gape = 0.9 * (_swell(k, 0.3, 0.36, 0.44, 0.5) + _swell(k, 0.52, 0.58, 0.66, 0.72))
			if _beat(k, 0.45, 1) or _beat(k, 0.68, 2): _puff_out(Color("e9e2cf"), body.at + ahead * 2.6 + Vector3(0.0, 0.5, 0.0))
	if k >= 1.0: _calm_body()


# a hand wants the animal: home within a quarter of a second, and no lap is owed any more
func _end_lap() -> void:
	_lap_due = -1
	if _lap.is_empty() or body == null: return
	_back = {"t": 0.0, "at": body.at, "yaw": body.yaw, "air": body.air, "stand": _lap.stand}
	_lap = {}
	_calm_body()
	body.air = _back.air


func _go_back(dt: float) -> void:
	var t := minf(float(_back.t) + dt / BACK_TIME, 1.0)
	_back.t = t
	var e := 1.0 - (1.0 - t) * (1.0 - t)
	var was := body.at
	var from: Vector3 = _back.at
	body.at = from.lerp(Vector3(0.0, Studio.TABLE_Y, 0.0), e)
	body.yaw = lerp_angle(float(_back.yaw), 0.0, e)
	body.air = float(_back.air) * (1.0 - e)
	body.vel = Vector2(body.at.x - was.x, body.at.z - was.z) / dt
	if t >= 1.0:
		body.at = Vector3(0.0, Studio.TABLE_Y, 0.0)
		body.yaw = 0.0
		body.air = 0.0
		body.vel = Vector2.ZERO
		_back = {}


# six small balls of the gland colour, out of the back
func _puff_out(colour := Color(0, 0, 0, 0), from := Vector3.INF, ahead := Vector3.ZERO) -> void:
	if colour.a <= 0.0:
		colour = Color("e8327c") if absf(kin.looks.base.h - 0.93) > 0.10 else Color("8fe02a")
		if kin.has(Kin.GLANDS, false): colour = Color("ffd21f")
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	var mat := _table_clay()
	mat.set_shader_parameter("colour", colour)
	var back := from if from.is_finite() else body.place(0.25, Vector3(0.0, body.flesh.box.end.y, body.flesh.nodes[0].z * 0.5))
	for i in 6:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		add_child(mi)
		mi.global_position = back
		var a := TAU * i / 6.0 + 0.4
		_puff.append({"mi": mi, "vel": ahead + Vector3(cos(a) * 1.3, 0.7 + 0.3 * (i % 3), sin(a) * 1.3) * (0.2 if ahead != Vector3.ZERO else 1.0), "age": 0.0, "r": 0.09 + 0.02 * (i % 2)})


func _roll_puff(dt: float) -> void:
	for i in range(_puff.size() - 1, -1, -1):
		var p := _puff[i]
		p.age = float(p.age) + dt
		p.vel = (p.vel as Vector3) + Vector3(0.0, -5.0, 0.0) * dt
		var mi: MeshInstance3D = p.mi
		var at := mi.position + (p.vel as Vector3) * dt
		at.y = maxf(at.y, Studio.TABLE_Y + 0.02)
		if at.y <= Studio.TABLE_Y + 0.02: p.vel = Vector3.ZERO
		mi.position = at
		mi.scale = Vector3.ONE * float(p.r) * clampf((1.3 - float(p.age)) * 2.5, 0.0, 1.0)
		if float(p.age) > 1.3:
			mi.queue_free()
			_puff.remove_at(i)


# ------------------------------------------------------------------ clay: a ball for every piece the body may carry

# the clay of the island, indoors: no rain, no frost, no season on it
static func _table_clay() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Look.shader("clay")
	m.set_shader_parameter("weathered", 0.0)
	return m

func _make_clay() -> void:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	for i in clay:
		var mi := MeshInstance3D.new()
		mi.mesh = s
		var m := _table_clay()
		mi.material_override = m
		add_child(mi)
		_clay_balls.append({"mi": mi, "mat": m, "k": 0.0})
	_roll_clay(10.0)


func _roll_clay(delta: float) -> void:
	var cam := _cam()
	var view := get_viewport().get_visible_rect().size
	var s := minf(view.x / 1920.0, view.y / 1080.0)
	var half := tan(deg_to_rad(CameraRig.FOV) * 0.5)
	var free := clay - mini(used_clay(), clay)
	var colour := FleshBody.vivid(kin.looks.base)
	for i in _clay_balls.size():
		var c := _clay_balls[i]
		var k := move_toward(float(c.k), 0.0 if i < free else 1.0, delta * 1.6)
		c.k = k
		var at := Vector2(96.0 + (i % 6) * 48.0, 752.0 + (i / 6) * 50.0) * s
		var from := cam.project_ray_origin(at)
		var dir := cam.project_ray_normal(at)
		var hit: Variant = Plane(Vector3.UP, Studio.TABLE_Y).intersects_ray(from, dir)
		if hit == null: continue
		var home: Vector3 = hit
		var r := 18.0 * s * home.distance_to(from) * 2.0 * half / view.y
		var to := Vector3(sin(i * 2.4) * 0.18, Studio.TABLE_Y, _target.z + cos(i * 2.4) * 0.18)
		var e := k * k * (3.0 - 2.0 * k)
		var mi: MeshInstance3D = c.mi
		mi.position = home.lerp(to, e) + Vector3(0.0, r + sin(PI * e) * (0.0 if less_motion else 0.12), 0.0)
		mi.scale = Vector3.ONE * r * (1.0 - smoothstep(0.82, 1.0, k))
		mi.visible = k < 0.999
		(c.mat as ShaderMaterial).set_shader_parameter("colour", Color("#cfc3b0").lerp(colour, smoothstep(0.1, 0.7, k)))
