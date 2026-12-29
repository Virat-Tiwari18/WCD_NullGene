class_name Creator
extends Node3D
## The creator: the heart of the game as a toy. One animal stands in the nest; the mouse pulls its parts off, presses them on,
## slides them over the skin, makes them bigger or smaller and moulds the body like clay. Everything costs clay.
## It decides nothing about the island: it hands a Build, a Looks and the places of the parts to whoever listens to `released`.

signal changed(build: Build)
signal released(build: Build, looks: Looks, places: Dictionary)
signal asked_leave

const WARM := Color("FFC36B")
const NAMES: Array[String] = ["Eyes", "Legs", "Shell", "Fins", "Spikes", "Antennae"]
const DRAG_PX := 6.0
const GAIN := 1.5                        # metres of ball per metre of mouse: a 150 px drag changes the silhouette clearly
const GAIN_W := 1.2
const NO_CLAY := "No clay left. Take something off first."
const KIND_TAIL := "Right click: change shape"     # on the second line, after the clay: the hint would not fit the screen
const SAY: Array[String] = ["eyes", "legs", "a shell", "fins", "spikes", "antennae"]   # in a sentence, after "with"
const BARE: Array[String] = ["eyes", "legs", "shell", "fins", "spikes", "antennae"]    # after "bigger"
const CLICK_MS := 300                    # a right press shorter than this and moving less than DRAG_PX is a click, not the camera
const FOLLOW := 0.35                     # how much of a pull the neighbouring balls follow
const BODY_HINT := "Drag to mould, wheel for fatter or thinner\nShift and drag pulls out a bump"
const SKIN_TAIL := ". Right click: change skin"             # after the body hint, once an old skin has been dug up
const SHAPE_TAIL := "Shift and drag: longer or thicker"
const SQUEEZE_MORE := "No clay left: the rest gets thinner"
const SQUEEZE_LESS := "No clay left: the rest gets thicker"
const SIX := "Six bumps is the most"
const HINT_FIT := 1392.0                 # the widest a line of hover text may be, in pixels
const UNDO_MAX := 40
const MERGE_MS := 600                    # wheel notches and key presses on the same thing within this are one undo step
const KEY_STEP := 0.08                   # longer or thicker by key
const PX_SHAPE := 0.005                  # per pixel of a Shift drag on a part
const BUMP_R := 0.16                     # the radius a new bump starts with

static var shift_dragged := false        # a Shift drag was done this session: the hint about it fades
const HEAP: Array[Vector3] = [
	Vector3(0, 0, 0), Vector3(0.27, 0, 0), Vector3(-0.27, 0, 0), Vector3(0.13, 0, 0.24), Vector3(-0.13, 0, 0.24), Vector3(0.13, 0, -0.24), Vector3(-0.13, 0, -0.24),
	Vector3(0.0, 1, 0.14), Vector3(0.14, 1, -0.07), Vector3(-0.14, 1, -0.07), Vector3(0.0, 1, -0.2), Vector3(0.0, 1, 0.3),
	Vector3(0.05, 2, 0.0), Vector3(-0.06, 2, 0.08)]

var rig: CameraRig
var hud: Hud
var view: CreatureView
var looks: Looks
var build: Build
var tuning := Tuning.new()
var ground := Callable()                 # Callable(Vector2) -> float
var cap := 5                             # clay for this island
var owned := 0                           # parts the player has
var taken := 0                           # parts the island has taken
var skip: Array[String] = []             # attributes this island has nothing to say about (Traits.absent), set before open
var active := false
var simple := false                      # first start: only Release
var base := Vector3.ZERO                 # where the nest is
var cam_yaw := 0.0                       # degrees
var focus_gene := -1                     # after a loss: the creature looks at this part until the first input
var fossils := 0                         # Game.fossils: the parts that have another shape to choose
var generation := 1                      # Game.generation: shown beside the name from the second on
var hint_text := ""
var last_hint := ""

var _want: Array[Vector4] = []
var _drawn: Array[Vector4] = []
var _vel: Array[Vector4] = []
var _form_ok: Array[Vector4] = []
var _moulding := false
var _form_settle := 0.0
var _anims: Array[Dictionary] = []
var _drag := {}
var _time := 0.0
var _heap: Array[MeshInstance3D] = []
var _heap_k: Array[float] = []
var _heap_root: Node3D
var _heap_shake := 0.0
var _ghost_t := 0.0
var _ghost_dirty := true
var _ghost_sig: Array = []                # camera and creature when the ghosts were last drawn: nothing moved, nothing to redo
var _msg := ""
var _msg_t := 0.0
var _hover_gene := -1
var _kb_bead := -1
var _hint_hold := 0.0
var _mouse := Vector2(960, 540)
var _glow_gene := -1
var _mouse_t := -99.0
var _dish: MeshInstance3D
var _nest_hidden: Node3D
var _spot := Vector3.ZERO
var _intro_gen := 0
var _right := {}                         # a right press that may still turn out to be a click: {pos, at}
var _undo: Array[Dictionary] = []
var _undo_key := ""
var _undo_ms := 0
var _pend := {}
var _pend_key := ""
var _drag_serial := 0
var _body_t := 0.0                       # how long the cursor has rested on the body with nothing said
var _kb_ball := 3


func _ready() -> void:
	set_process(false)


# ---------------------------------------------------------------------------------------------- opening

## Put a species in the nest. `balls` is the moulded form (4 Vector4) or empty for the resting lump.
func open(p_build: Build, p_looks: Looks, p_owned: int, p_taken: int, p_cap: int, nest: Vector3, p_ground: Callable, p_yaw_deg: float, balls: Array = [], first := false) -> void:
	close()
	build = p_build.copy()
	looks = p_looks
	owned = p_owned
	taken = p_taken
	cap = p_cap
	base = nest
	ground = p_ground
	cam_yaw = p_yaw_deg
	simple = first
	focus_gene = -1
	_undo.clear()
	_undo_key = ""
	_pend = {}
	_want.clear()
	for b in (balls if balls.size() == 4 else BodyField.REST):
		_want.append(b)
	_make_view()
	_make_heap()
	_make_dish()
	active = true
	if hud:
		hud.body_cover = Callable(self, "_over_body")
	set_process(true)
	_ghost_dirty = true
	_sync_hud()
	frame_camera(0.0)


func close() -> void:
	active = false
	set_process(false)
	_anims.clear()
	_drag = {}
	if view:
		view.queue_free()
		view = null
	if _heap_root:
		_heap_root.queue_free()
		_heap_root = null
		_drop_dish()
	_heap.clear()
	if hud:
		hud.ghosts = []
		hud.hint = ""
		hud.clay_line = ""
		hud.show_creator = false


func _make_view() -> void:
	if view:
		view.queue_free()
	view = CreatureView.new()
	add_child(view)
	view.setup(build, looks, CreatureView.Detail.STAR)
	var rgt := Vector3(cos(deg_to_rad(cam_yaw)), 0.0, -sin(deg_to_rad(cam_yaw)))
	var spot := base - rgt * 0.5
	_spot = spot
	view.position = Vector3(spot.x, _ground_at(spot), spot.z)
	view.rotation.y = deg_to_rad(cam_yaw) + PI + 0.62
	view.kicked.connect(_on_kicked)
	_drawn = _want.duplicate()
	_vel.clear()
	for i in 4:
		_vel.append(Vector4.ZERO)
	_form_ok = _want.duplicate()
	if not _is_rest(_want):
		view.set_form(_drawn)
	view.set_worn(build.mask, true)
	view.shown = build.mask


func _is_rest(b: Array) -> bool:
	for i in 4:
		if (b[i] as Vector4) != BodyField.REST[i]:
			return false
	return true


func _ground_at(p: Vector3) -> float:
	if ground.is_valid():
		return float(ground.call(Vector2(p.x, p.z)))
	return p.y


func _make_heap() -> void:
	_heap_root = Node3D.new()
	add_child(_heap_root)
	var right := Vector3(cos(deg_to_rad(cam_yaw)), 0.0, -sin(deg_to_rad(cam_yaw)))
	var toward := Vector3(sin(deg_to_rad(cam_yaw)), 0.0, cos(deg_to_rad(cam_yaw)))
	# the free clay lies on the ground in front of the nest and to the right, where nothing hides it
	var c := _spot + right * 1.75 + toward * 0.75
	var gy := _ground_at(c)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.93, 0.90, 0.85)
	mat.roughness = 0.95
	var mesh := SphereMesh.new()
	mesh.radius = 0.15
	mesh.height = 0.30
	mesh.radial_segments = 24
	mesh.rings = 12
	_heap.clear()
	_heap_k.clear()
	for i in HEAP.size():
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.material_override = mat
		var o := HEAP[i] * 1.12
		m.position = Vector3(c.x + o.x * cos(0.6) - o.z * sin(0.6), gy + 0.14 + o.y * 0.22, c.z + o.x * sin(0.6) + o.z * cos(0.6))
		_heap_root.add_child(m)
		_heap.append(m)
		_heap_k.append(1.0 if i < clay_left() else 0.0)
		m.scale = Vector3.ONE * _heap_k[i]
		m.visible = _heap_k[i] > 0.01


## A low, smooth dish of clay round the creature's feet. The island's own nest bowl is hidden while the creator is open:
## its rim was higher than the legs.
func _make_dish() -> void:
	var nest := get_tree().root.find_child("Nest", true, false) if is_inside_tree() else null
	if nest is Node3D:
		_nest_hidden = nest
		_nest_hidden.visible = false
	var prof: Array[Vector2] = [Vector2(0.0, 0.012), Vector2(0.6, 0.012), Vector2(0.86, 0.03), Vector2(1.0, 0.075), Vector2(1.09, 0.112), Vector2(1.17, 0.12),
		Vector2(1.25, 0.095), Vector2(1.32, 0.05), Vector2(1.38, 0.0), Vector2(1.42, -0.04)]
	for k in prof.size():
		prof[k].x *= 0.86
	var seg := 72
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for k in prof.size() - 1:
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var p00 := Vector3(cos(a0) * prof[k].x, prof[k].y, sin(a0) * prof[k].x)
			var p01 := Vector3(cos(a1) * prof[k].x, prof[k].y, sin(a1) * prof[k].x)
			var p10 := Vector3(cos(a0) * prof[k + 1].x, prof[k + 1].y, sin(a0) * prof[k + 1].x)
			var p11 := Vector3(cos(a1) * prof[k + 1].x, prof[k + 1].y, sin(a1) * prof[k + 1].x)
			for v in [p00, p11, p10, p00, p01, p11]:
				st.add_vertex(v)
	st.generate_normals()
	_dish = MeshInstance3D.new()
	_dish.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.94, 0.86, 0.74).lerp(looks.second, 0.28)
	mat.roughness = 0.92
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_dish.material_override = mat
	_dish.position = Vector3(_spot.x, _ground_at(_spot), _spot.z)
	add_child(_dish)


func _drop_dish() -> void:
	if _dish:
		_dish.queue_free()
		_dish = null
	if _nest_hidden and is_instance_valid(_nest_hidden):
		_nest_hidden.visible = true
	_nest_hidden = null


## The camera. First start: it opens on the blank island and the dashed outline of the missing piece, then glides back
## to the creature in 2.6 s. Otherwise it stands in front of the creature, high enough to see the feet over the rim.
func frame_camera(time := 0.8) -> void:
	if rig == null:
		return
	_intro_gen += 1
	var right := Vector3(cos(deg_to_rad(cam_yaw)), 0.0, -sin(deg_to_rad(cam_yaw)))
	var centre := Vector3(_spot.x, _ground_at(_spot) + 0.22, _spot.z) + right * 0.15
	# antennae stand high: once they are owned the frame leaves room for them
	var tall := owned & (1 << CreatureView.ANTENNAE) != 0
	var size := 7.4 if tall else 6.2
	if tall:
		centre.y += 0.2
	var outline: Node3D = get_tree().root.find_child("GoalOutline", true, false) as Node3D if is_inside_tree() else null
	if simple and outline != null and time <= 0.0:
		var gen := _intro_gen
		var far := outline.global_position
		var mid := Vector3(far.x, far.y, far.z).lerp(Vector3(_spot.x, far.y, _spot.z), 0.25)
		rig.frame(mid, 26.0, cam_yaw, 33.0, 0.0)
		get_tree().create_timer(0.9).timeout.connect(func() -> void:
			if gen == _intro_gen and active:
				rig.frame(centre, size, cam_yaw, 30.0, 2.6))
		return
	rig.frame(centre, size, cam_yaw, 30.0, time)


# ---------------------------------------------------------------------------------------------- numbers

func clay_used() -> int:
	return build.clay()


func clay_left() -> int:
	return cap - build.clay() if build else cap


func worn(g: int) -> bool:
	return build.mask & (1 << g) != 0


func can_wear(g: int) -> bool:
	return owned & (1 << g) != 0 and taken & (1 << g) == 0


func species(b: Build = null) -> Species:
	return (b if b else build).species(tuning)


func _with(g: int, on: bool) -> Build:
	var b := build.copy()
	if on:
		b.mask |= 1 << g
		b.size[g] = 0
	else:
		b.mask &= ~(1 << g)
		b.size[g] = 0
	return b


func busy(g: int) -> bool:
	for a in _anims:
		if int(a.gene) == g:
			return true
	return false


func any_busy() -> bool:
	return not _anims.is_empty()


func balls_flat() -> Array:
	var out: Array = []
	for b in _want:
		out.append_array([b.x, b.y, b.z, b.w])
	return out


func places() -> Dictionary:
	return looks.places()


## The part change, and under it the clay: "Without legs: slower, catches less wind" / "Gives back 3 clay".
func part_hint(g: int, on: bool) -> String:
	if on and clay_left() < Tuning.CLAY[g]:
		var noun := _upper(SAY[g])
		var verb := "needs" if SAY[g].begins_with("a ") else "need"
		return "%s %s %d clay, you have %s" % [noun, verb, Tuning.CLAY[g], "none" if clay_left() <= 0 else str(clay_left())]
	var now := species()
	var after := species(_with(g, on))
	var change := Traits.change(now, after, tuning, 3, skip)
	var n := Tuning.CLAY[g] + (build.size[g] if worn(g) else 0)
	var cost := ("Gives back %d clay" % n) if not on else ("Costs %d clay" % n)
	var head := ("With %s" if on else "Without %s") % SAY[g]
	return "%s: %s\n%s" % [head, change, cost] if change != "" else "%s\n%s" % [head, cost]


## "This island has taken the fins".
func taken_text(g: int) -> String:
	return "This island has taken the %s" % BARE[g]


# ---------------------------------------------------------------------------------------------- changing the build

func toggle(g: int) -> bool:
	if simple or not active or not can_wear(g) or busy(g):
		return false
	if worn(g):
		pull(g)
		return true
	return press(g)


func pull(g: int) -> void:
	if not worn(g) or busy(g):
		return
	_begin_edit("part%d" % Time.get_ticks_usec())
	build.mask &= ~(1 << g)
	build.size[g] = 0
	view.build.mask = build.mask
	view.build.size[g] = 0
	view.set_worn(build.mask, false)
	var a := {"gene": g, "kind": "out", "t": 0.0, "slots": _slots(g)}
	for s: int in a.slots:
		view.joint_slot(s).take(true)
	_anims.append(a)
	_after_change()
	_end_edit()


func press(g: int) -> bool:
	if worn(g) or busy(g) or not can_wear(g):
		return false
	if clay_left() < Tuning.CLAY[g]:
		_say(NO_CLAY)
		_heap_shake = 0.35
		return false
	_begin_edit("part%d" % Time.get_ticks_usec())
	build.mask |= 1 << g
	build.size[g] = 0
	view.build.mask = build.mask
	view.build.size[g] = 0
	view.gscale[g] = 1.0
	view.set_worn(build.mask, true)
	var a := {"gene": g, "kind": "in", "t": 0.0, "slots": _slots(g)}
	for s: int in a.slots:
		var j := view.joint_slot(s)
		j.take(false)
		view.away[s] = j.out * 0.6
	if g == CreatureView.SPIKES:
		view.set_spike_amount(0.0)
	elif g == CreatureView.SHELL:
		view.set_shell_amount(0.0)
	_anims.append(a)
	_after_change()
	_end_edit()
	return true


func resize(g: int, dir: int) -> bool:
	if simple or not worn(g) or busy(g):
		return false
	var ns := clampi(build.size[g] + dir, -1, 1)
	if ns == build.size[g]:
		return false
	if dir > 0 and clay_left() < 1:
		_say(NO_CLAY)
		_heap_shake = 0.35
		return false
	var before := species()
	_begin_edit("size%d" % g)
	build.size[g] = ns
	view.build.size[g] = ns
	view.refresh()
	var ch := Traits.change(before, species(), tuning, 3, skip)
	var head := "%s %s" % ["Bigger" if dir > 0 else "Smaller", BARE[g]]
	_say("%s: %s. %d clay" % [head, ch, Tuning.CLAY[g] + ns] if ch != "" else "%s. %d clay" % [head, Tuning.CLAY[g] + ns])
	_after_change()
	_end_edit()
	return true


## First letter upper case, the rest as it is.
func _upper(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


func _slots(g: int) -> Array[int]:
	var out: Array[int] = []
	for s in view.slots_of(g):
		if g == CreatureView.EYES and s - 8 >= view.kit.eyes.size():
			continue
		out.append(s)
	return out


func _after_change() -> void:
	_ghost_dirty = true
	_sync_heap()
	_sync_hud()
	changed.emit(build)


func release() -> void:
	if not active or any_busy():
		return
	var b := build.copy()
	released.emit(Build.of(b.mask, b.form, b.size), looks, looks.places())


## Another shape of this part (0, 1, 2, 0 ...), once a fossil has given the third. The part is swapped with a small kick of the body:
## it costs no clay and changes no attribute, and the place, the size and the form stay.
func next_shape(g: int) -> bool:
	if not shape_open(g) or any_busy() or not _drag.is_empty():
		return false
	var count := mini(Fossils.SHAPE + 1, (Looks.SHAPES.values()[g] as Array).size())
	_begin_edit("shape%d" % Time.get_ticks_usec())
	looks.shape[g] = (looks.shape[g] + 1) % count
	_end_edit()
	_make_view()
	_glow_gene = -1
	view.kick(-0.12)
	Sfx.play("sfx_press", 1.0, -14.0)
	_ghost_dirty = true
	_sync_hud()
	return true


## The next marking of the whole body: its own, then the old skins that were found. No clay, no attribute.
func next_skin() -> bool:
	if not skin_open() or any_busy() or not _drag.is_empty():
		return false
	var all := Fossils.skins(fossils, looks.own_pattern)
	_begin_edit("skin%d" % Time.get_ticks_usec())
	looks.pattern = all[(all.find(looks.pattern) + 1) % all.size()]
	_end_edit()
	_make_view()
	_glow_gene = -1
	view.kick(-0.08)
	Sfx.play("sfx_press", 1.0, -14.0)
	_say(Fossils.skin_name(looks.pattern, looks.own_pattern))
	_ghost_dirty = true
	_sync_hud()
	return true


## Has an old skin been found?
func skin_open() -> bool:
	return active and not simple and fossils >> Fossils.ISLANDS != 0


## Is there more than one shape of this part to choose from?
func shape_open(g: int) -> bool:
	return active and not simple and owned & (1 << g) != 0 and Fossils.unlocked(fossils, g)


## A new species seed: same build, new colours, shapes and name.
func reroll(text: String) -> bool:
	if not active or any_busy():
		return false
	looks = Looks.roll(text)
	_undo.clear()
	_undo_key = ""
	_make_view()
	_ghost_dirty = true
	_sync_hud()
	return true


# ---------------------------------------------------------------------------------------------- moulding

func _body_basis_inv() -> Basis:
	return view.body.global_transform.affine_inverse().basis


func mould(ball: int, d: Vector3, sym := true) -> void:
	_begin_edit(String(_drag.get("key", "mould")))
	var cand := _want.duplicate()
	var b := (cand[ball] as Vector4)
	var hx := 1.0
	b.x += d.y * GAIN
	b.y += d.z * GAIN
	b.w += d.x * hx * GAIN_W / maxf(b.z, 0.1)
	cand[ball] = b
	for k in [ball - 1, ball + 1]:
		if k >= 0 and k < 4:
			var nb := (cand[k] as Vector4)
			nb.x += d.y * GAIN * FOLLOW
			nb.y += d.z * GAIN * FOLLOW
			cand[k] = nb
	_set_wanted(cand, [ball])


func fatten(ball: int, steps: float) -> void:
	_begin_edit(String(_drag.get("key", "fat%d" % ball)))
	var cand := _want.duplicate()
	var b := (cand[ball] as Vector4)
	b.z *= pow(1.06, steps)
	cand[ball] = b
	_set_wanted(cand, [ball])


## Limits, then the clay check. A form that costs too much is not blocked: what the player did stays, and the rest of the body gives way
## until it is affordable (see _fit). Only when that cannot be done is the change cut to a quarter of the way, or refused.
## `held` is the ball the player is moulding.
func _set_wanted(cand: Array, held: Array = []) -> void:
	_limit(cand)
	var form := _measure(cand)
	var cost := _cost_of(form)
	if cost > maxi(cap, _cost_of(build.form)):
		var work := cand.duplicate()
		var dir := _fit(work, held)
		if dir != 0:
			cand.assign(work)
			form = _measure(cand)
			cost = _cost_of(form)
			if not _drag.get("squeezed", false):
				_say(SQUEEZE_MORE if dir > 0 else SQUEEZE_LESS)
			if not _drag.is_empty():
				_drag["squeezed"] = true
	if cost > maxi(cap, _cost_of(build.form)):
		for i in 4:
			cand[i] = (_form_ok[i] as Vector4).lerp(cand[i], 0.25)
		_limit(cand)
		form = _measure(cand)
		if _cost_of(form) > cap and _cost_of(form) > _cost_of(build.form):
			for i in 4:
				cand[i] = _form_ok[i]
			form = build.form
		_say(NO_CLAY)
		_heap_shake = 0.35
	_want.assign(cand)
	_moulding = true
	if form != build.form:
		var before := species()
		var clay_before := build.clay()
		build.form = form
		view.build.form = form
		if build.clay() != clay_before:
			var n := absi(build.clay() - clay_before)
			var verb := "Costs %d clay" % n if build.clay() > clay_before else "Gives back %d clay" % n
			var ch := Traits.change(before, species(), tuning, 3, skip)
			_say("%s. %s" % [_upper(ch), verb] if ch != "" else verb)
		_form_ok = _want.duplicate()
		Sfx.play("sfx_press", 1.0, -14.0)
		_sync_heap()
		_after_change()
	else:
		_form_ok = _want.duplicate() if _cost_of(form) <= cap else _form_ok
	_end_edit()


## The candidate is too dear. Take it back from the other balls (never the one in the hand, until the last rounds): along each axis that went
## past the form it has now, scale what is left of the body about its middle until the step is back inside. Works on `work` in place.
## Returns 1 when the rest got smaller, -1 when it got bigger, 0 when it did not work (work is then rubbish).
func _fit(work: Array, held: Array) -> int:
	var cur := build.form
	var allowed := maxi(cap, _cost_of(cur))
	var dir := 0
	for rd in 10:
		var f := BodyField.new()
		f.ball.assign(work)
		var form := f.measure(cur)
		if _cost_of(form) <= allowed:
			return dir if dir != 0 else 1
		var s := f.steps()
		var mean := _mean_of(work)
		for k in 3:
			if absi(form[k]) <= absi(cur[k]):
				continue
			var sg := 1.0 if s[k] > cur[k] else -1.0
			var over := absf(s[k] - (float(cur[k]) + sg * 0.45))
			dir = int(sg)
			_scale_axis(work, k, pow(1.22, -sg * maxf(over, 0.06)), mean, held if rd < 6 else [])
		_limit(work)
	return 0


## The balls of a species moulded on another island, squeezed (both ways) until the body measures exactly `form`, the form of the build that is
## waiting here: so its clay, cost and attributes stay what they are, and the long neck or the hump that the player made still shows.
## Empty when it cannot be done (the resting lump is used then).
static func fit_form(balls: Array, form: Vector3i) -> Array:
	if balls.size() != 4:
		return []
	var work: Array = []
	for b in balls:
		work.append(Vector4(b.x, b.y, b.z, b.w))
	_limit(work)
	for rd in 24:
		var f := BodyField.new()
		f.ball.assign(work)
		if f.measure(form) == form:
			return work
		var s := f.steps()
		var mean := _mean_of(work)
		for k in 3:
			if absf(s[k] - float(form[k])) < 0.3:
				continue
			_scale_axis(work, k, pow(1.22, float(form[k]) - s[k]), mean, [])
		_limit(work)
	return []


static func _mean_of(work: Array) -> Vector3:
	var mean := Vector3.ZERO
	for b in work:
		mean += Vector3(b.x, b.y, 0.0) / 4.0
	return mean


## Axis 0 (long), 1 (tall) or 2 (wide) of the body gets `fct` times as big, about `mean`; balls in `held` are left as they are.
static func _scale_axis(work: Array, k: int, fct: float, mean: Vector3, held: Array) -> void:
	for i in 4:
		if i in held:
			continue
		var b := work[i] as Vector4
		match k:
			0:
				b.y = mean.y + (b.y - mean.y) * fct
				b.z *= fct
			1:
				b.x = mean.x + (b.x - mean.x) * fct
				b.z *= fct
			2:
				b.w *= fct
		work[i] = b


func _cost_of(form: Vector3i) -> int:
	var b := build.copy()
	b.form = form
	return b.clay()


func _measure(cand: Array) -> Vector3i:
	var f := BodyField.new()
	f.ball.assign(cand)
	return f.measure(build.form)


static func _limit(cand: Array) -> void:
	for i in 4:
		var b := cand[i] as Vector4
		b.z = clampf(b.z, 0.10, 0.85)
		b.w = clampf(b.w, 0.45, 2.4)
		b.x = clampf(b.x, -1.3, 1.6)
		cand[i] = b
	# order along the spine: each ball further forward (smaller y) than the one behind it
	for i in range(1, 4):
		var a := cand[i - 1] as Vector4
		var b := cand[i] as Vector4
		b.y = minf(b.y, a.y - 0.03)
		cand[i] = b
	# neighbours stay close enough to be one lump
	for i in range(1, 4):
		var a := cand[i - 1] as Vector4
		var b := cand[i] as Vector4
		var reach := 1.45 * (a.z + b.z)
		var dv := Vector2(b.x - a.x, b.y - a.y)
		if dv.length() > reach:
			dv = dv.normalized() * reach
			b.x = a.x + dv.x
			b.y = minf(a.y + dv.y, a.y - 0.03)
			cand[i] = b
	# stay over the nest
	var wsum := 0.0
	var mean := 0.0
	for i in 4:
		var b := cand[i] as Vector4
		var w := b.z * b.z * b.z
		wsum += w
		mean += b.y * w
	mean /= wsum
	for i in 4:
		var b := cand[i] as Vector4
		b.y -= mean
		cand[i] = b


# ---------------------------------------------------------------------------------------------- undo

## What undo brings back: the parts and their sizes, the form, the balls, every place, bump and part shape, and the skin.
func _snapshot() -> Dictionary:
	return {"mask": build.mask, "size": build.size.duplicate(), "form": build.form, "want": _want.duplicate(), "looks": looks.keep()}


## Call before changing something. `key` says what is being changed: the same key again (a drag, or notches of the wheel within MERGE_MS)
## is the same step. A step is only kept when something really changed (see _end_edit).
func _begin_edit(key: String) -> void:
	if not active or simple or build == null:
		return
	var now := Time.get_ticks_msec()
	var same := key == _undo_key and (key.begins_with("drag") or now - _undo_ms <= MERGE_MS)
	_pend = {} if same else _snapshot()
	_pend_key = key
	if same:
		_undo_ms = now


func _end_edit() -> void:
	if _pend_key == "":
		return
	var now := Time.get_ticks_msec()
	if not _pend.is_empty():
		if _pend != _snapshot():
			_undo.append(_pend)
			if _undo.size() > UNDO_MAX:
				_undo.pop_front()
			_undo_key = _pend_key
			_undo_ms = now
		_pend = {}
	elif _pend_key == _undo_key:
		_undo_ms = now
	_pend_key = ""


## The end of a drag that changed nothing in the end leaves no step behind.
func _trim_undo() -> void:
	if not _undo.is_empty() and _undo.back() == _snapshot():
		_undo.pop_back()
		_undo_key = ""


func can_undo() -> bool:
	return active and not simple and not any_busy() and _drag.is_empty() and not _undo.is_empty()


## Take back the last shaping or part change. Silent about clay.
func undo() -> bool:
	if not can_undo():
		return false
	var s: Dictionary = _undo.pop_back()
	_undo_key = ""
	_pend = {}
	_pend_key = ""
	build.mask = int(s.mask)
	build.size = (s.size as PackedInt32Array).duplicate()
	build.form = s.form
	looks.put_back(s.looks)
	_want.assign(s.want)
	_make_view()
	_form_ok = _want.duplicate()
	_moulding = false
	_glow_gene = -1
	_msg_t = 0.0
	_ghost_dirty = true
	_sync_heap()
	_sync_hud()
	changed.emit(build)
	return true


# ---------------------------------------------------------------------------------------------- frame

func _process(delta: float) -> void:
	step(delta)


## One frame of the creator. Tests call it directly to let animations finish.
func step(delta: float) -> void:
	if not active or view == null:
		return
	var dt := minf(delta, 0.05)
	_time += dt
	# the spring that gives clay its feel
	if _moulding:
		var still := true
		for i in 4:
			var a := (_want[i] - _drawn[i]) * 220.0 - _vel[i] * 20.0
			_vel[i] += a * dt
			_drawn[i] += _vel[i] * dt
			if (_want[i] - _drawn[i]).length() > 0.002 or _vel[i].length() > 0.02:
				still = false
		if still:
			_drawn = _want.duplicate()
			_moulding = false
			view.set_form(_drawn, true)
			_ghost_dirty = true
		else:
			view.set_form(_drawn, false)
			_form_settle = 0.0
			_ghost_dirty = true
	_run_anims(dt)
	# the creature looks at the cursor, or at what it is missing
	_look()
	view.pose({"dt": dt, "time": _time, "state": RunRecord.State.WAIT})
	_update_heap(dt)
	_update_hud(delta)


func _look() -> void:
	var cam := rig.camera
	if focus_gene >= 0:
		view.look_range = 40.0
		view.look_at_point(view.body.global_transform * _focus_point(focus_gene))
		return
	view.look_range = 24.0
	if _time - _mouse_t > 2.5:
		return                                    # nobody is moving the cursor: it looks at the player
	var o := cam.project_ray_origin(_mouse)
	var d := cam.project_ray_normal(_mouse)
	view.look_at_point(o + d * o.distance_to(view.global_position))


func _focus_point(g: int) -> Vector3:
	var k := view.kit
	match g:
		CreatureView.LEGS: return (k.legs[0].ankle as Vector3) + Vector3(0, 0.1, 0)
		CreatureView.EYES: return k.eyes[0].pos
		CreatureView.FINS: return k.fins[0].at
		CreatureView.ANTENNAE: return k.ants[0].p2
		CreatureView.SHELL: return k.field.skin(looks.shell_axis)
		CreatureView.SPIKES: return k.spikes[0].origin if not k.spikes.is_empty() else Vector3.ZERO
	return Vector3.ZERO


func _run_anims(dt: float) -> void:
	var done: Array[Dictionary] = []
	for a in _anims:
		a.t += dt
		var g: int = a.gene
		var slots: Array = a.slots
		match String(a.kind):
			"out":
				if g == CreatureView.SPIKES:
					var u := clampf(a.t / 0.3, 0.0, 1.0)
					view.set_spike_amount(1.0 - u)
					if u >= 1.0:
						view.shown = build.mask
						view.set_spike_amount(1.0)
						done.append(a)
				elif g == CreatureView.SHELL:
					var u := clampf(a.t / 0.32, 0.0, 1.0)
					view.set_shell_amount(1.0 - u)
					if u >= 1.0:
						view.shown = build.mask
						view.set_shell_amount(1.0)
						done.append(a)
				elif a.t < 0.35:
					var u: float = a.t / 0.35
					for s: int in slots:
						view.away[s] = view.joint_slot(s).out * 0.65 * u * u
				else:
					if not a.has("start"):
						a["start"] = {}
						a["target"] = {}
						for s: int in slots:
							a.start[s] = view.away[s]
							a.target[s] = _bead_away(g, s)
					var u := clampf((a.t - 0.35) / 0.4, 0.0, 1.0)
					var e := u * u * (3.0 - 2.0 * u)
					for s: int in slots:
						view.away[s] = (a.start[s] as Vector3).lerp(a.target[s], e) + Vector3.UP * sin(PI * u) * 0.35
					view.gscale[g] = 1.0 - u * u
					if u >= 1.0:
						for s: int in slots:
							view.joint_slot(s).let_go(false)
							view.away[s] = Vector3.ZERO
						view.shown = build.mask
						view.gscale[g] = 1.0
						done.append(a)
			"in":
				if g == CreatureView.SPIKES:
					var u := clampf(a.t / 0.4, 0.0, 1.0)
					view.set_spike_amount(u)
					if u >= 1.0:
						done.append(a)
				elif g == CreatureView.SHELL:
					var u := clampf(a.t / 0.45, 0.0, 1.0)
					view.set_shell_amount(u * u * (3.0 - 2.0 * u))
					if u >= 1.0:
						view.set_shell_amount(1.0)
						done.append(a)
				else:
					var u := clampf(a.t / 0.45, 0.0, 1.0)
					var k := 1.0 - u * u * (3.0 - 2.0 * u)
					for s: int in slots:
						view.away[s] = view.joint_slot(s).out * 0.6 * k
					if u >= 1.0:
						for s: int in slots:
							view.joint_slot(s).let_go(true)
							view.away[s] = Vector3.ZERO
						done.append(a)
	for a in done:
		_anims.erase(a)
		_ghost_dirty = true
		_sync_hud()


## Where the bead is, as a body-space offset from the slot's anchor.
func _bead_away(g: int, s: int) -> Vector3:
	var cam := rig.camera
	var bp: Vector2 = hud._bead_pos(g) if hud else Vector2(960, 1020)
	var dist := cam.global_position.distance_to(view.global_position)
	var w := cam.project_position(bp, dist * 0.92)
	var b := view.body.global_transform.affine_inverse() * w
	return b - view.joint_slot(s).anchor


# ---------------------------------------------------------------------------------------------- the interface

func _sync_heap() -> void:
	var left := clay_left()
	for i in _heap.size():
		_heap[i].visible = true


func _update_heap(dt: float) -> void:
	var left := clay_left()
	_heap_shake = maxf(0.0, _heap_shake - dt)
	for i in _heap.size():
		var want := 1.0 if i < left else 0.0
		_heap_k[i] = move_toward(_heap_k[i], want, dt * 4.0)
		_heap[i].visible = _heap_k[i] > 0.01
		_heap[i].scale = Vector3.ONE * (_heap_k[i] * (1.0 + 0.12 * sin(_time * 40.0 + i) * minf(1.0, _heap_shake * 4.0)))


func _say(text: String, seconds := 1.6) -> void:
	_msg = text
	_msg_t = seconds


func _sync_hud() -> void:
	if hud == null or build == null:
		return
	hud.show_creator = true
	hud.show_beads = not simple
	hud.show_attr = not simple
	hud.show_release = true
	hud.clay_line = "" if simple else (("%d clay left" % clay_left()) if clay_left() > 0 else "No clay left")
	hud.release_label = "Release"
	hud.species_name = looks.name if not simple else ""
	hud.generation = generation if not simple else 1
	hud.bead_colour = looks.base
	for g in 6:
		hud.beads[g] = {"owned": owned & (1 << g) != 0 and not simple, "worn": worn(g), "taken": taken & (1 << g) != 0}
	hud.pips = Traits.pips(species(), tuning)
	for g in 6:
		hud.bead_shape[g] = int(looks.shape[g]) if shape_open(g) else -1


func _update_hud(delta: float) -> void:
	if hud == null:
		return
	_msg_t -= delta
	var cam := rig.camera
	# what is under the cursor
	var text := ""
	var hover := hud.hover
	var gene := -1
	var about := -1                      # the part the hint is about
	var parts_on := not simple and _drag.is_empty()
	var over_body := false
	if parts_on:
		if hover.kind == "ghost":
			text = part_hint(int(hover.id), true)
			about = int(hover.id)
		elif hover.kind == "bead":
			var g := int(hover.id)
			if hud.beads[g].taken:
				text = taken_text(g)
			else:
				text = part_hint(g, not worn(g))
				about = g
		elif hover.kind == "":
			var pk := pick(_mouse)
			if pk.kind == "part" and pk.gene >= 0 and not busy(int(pk.gene)):
				gene = int(pk.gene)
				text = part_hint(gene, false)
				about = gene
			elif pk.kind == "body":
				over_body = true
	if _kb_bead >= 0 and hover.kind == "" and gene < 0 and not simple:
		text = part_hint(_kb_bead, not worn(_kb_bead)) if not hud.beads[_kb_bead].taken else taken_text(_kb_bead)
		about = _kb_bead if not hud.beads[_kb_bead].taken else -1
	if gene >= 0 and text != "":
		text = _part_text(text, about)                  # what the mouse is over on the body: it can also be shaped by hand
	elif about >= 0 and shape_open(about) and text != "":
		text += (". " if text.contains("\n") else "\n") + KIND_TAIL
	_body_t = _body_t + delta if over_body and _msg_t <= 0.0 else 0.0
	if text == "" and _body_t > 0.7 and not shift_dragged:
		text = BODY_HINT + (SKIN_TAIL if skin_open() else "")
	if _msg_t > 0.0:
		text = _msg
	hud.hint = "" if simple else text
	last_hint = text
	_set_glow(gene)
	# the ghosts of what is off
	_ghost_t -= delta
	var sig: Array = [cam.global_transform, view.global_transform, cam.fov]
	if _ghost_dirty or (_ghost_t <= 0.0 and sig != _ghost_sig):
		_ghost_t = 0.12
		_ghost_dirty = false
		_ghost_sig = sig
		var gs: Array[Dictionary] = []
		if not simple:
			for g in 6:
				if owned & (1 << g) != 0 and not worn(g) and not (busy(g) and _is_out(g)):
					gs.append({"gene": g, "hulls": view.part_outline(g, cam), "outlines": view.part_silhouette(g, cam), "taken": taken & (1 << g) != 0})
		hud.ghosts = gs


## The hint of a part under the mouse on the body, with the Shift words (and the right-click words) when they fit the screen.
func _part_text(text: String, about: int) -> String:
	var join := ". " if text.contains("\n") else "\n"
	var kind := shape_open(about)
	var full := text + join + SHAPE_TAIL + (". " + KIND_TAIL if kind else "")
	if _fits(full):
		return full
	return text + join + KIND_TAIL if kind else text


## Two lines at most, and each one narrow enough: the first at 26 px, the second at 22 px (as the interface draws them).
func _fits(text: String) -> bool:
	var rows := text.split("\n")
	if rows.size() > 2:
		return false
	if hud == null or hud.font == null:
		return true
	for k in rows.size():
		if hud.font.get_string_size(rows[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 26 if k == 0 else 22).x > HINT_FIT:
			return false
	return true


func _is_out(g: int) -> bool:
	for a in _anims:
		if int(a.gene) == g and String(a.kind) == "out":
			return true
	return false


func _set_glow(g: int) -> void:
	if g == _glow_gene:
		return
	if _glow_gene >= 0:
		view.glow(_glow_gene, WARM, 0.0)
	_glow_gene = g
	if g >= 0:
		view.glow(g, WARM, 0.18)


func _on_kicked(kind: String) -> void:
	Sfx.play("sfx_pull" if kind == "pull" else "sfx_press", randf_range(0.95, 1.05), -4.0 if kind == "pull" else -5.0)


# ---------------------------------------------------------------------------------------------- picking and input

func _over_body(pos: Vector2) -> bool:
	return active and view != null and pick(pos).kind == "body"


func pick(pos: Vector2) -> Dictionary:
	var cam := rig.camera
	return view.part_at(cam.project_ray_origin(pos), cam.project_ray_normal(pos))


func _plane_point(pos: Vector2, world_point: Vector3) -> Vector3:
	var cam := rig.camera
	var o := cam.project_ray_origin(pos)
	var d := cam.project_ray_normal(pos)
	var hit: Variant = Plane(-cam.global_transform.basis.z, world_point).intersects_ray(o, d)
	return hit if hit != null else world_point


func _unhandled_input(ev: InputEvent) -> void:
	if not active or view == null:
		return
	if ev is InputEventMouseMotion:
		_mouse = ev.position
		_mouse_t = _time
		_motion(ev.position)
	elif ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		_mouse = mb.position
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press_at(mb.position, mb.shift_pressed)
			else:
				_release_at(mb.position)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_right = {"pos": mb.position, "at": Time.get_ticks_msec()}
			else:
				_right_click(mb.position)
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if _wheel_at(mb.position, 1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1, mb.shift_pressed):
				get_viewport().set_input_as_handled()
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		if _key(ev as InputEventKey):
			get_viewport().set_input_as_handled()


## A right press and release that stayed put is a click on a part or its bead: the next shape. On the body: the next skin. A longer or wider one turns the camera.
func _right_click(pos: Vector2) -> void:
	var d := _right
	_right = {}
	if d.is_empty() or simple or pos.distance_to(d.pos) >= DRAG_PX or Time.get_ticks_msec() - int(d.at) > CLICK_MS:
		return
	var g := -1
	var w: Dictionary = hud.widget_at(d.pos) if hud else {"kind": ""}
	if w.kind == "bead":
		g = int(w.id)
	elif w.kind == "":
		var pk := pick(d.pos)
		if pk.kind == "part" and pk.gene >= 0:
			g = int(pk.gene)
		elif pk.kind == "body" and next_skin():
			get_viewport().set_input_as_handled()
			return
	if g >= 0 and next_shape(g):
		get_viewport().set_input_as_handled()


func _press_at(pos: Vector2, shift := false) -> void:
	focus_gene = -1
	var pk := pick(pos)
	_drag = {}
	_drag_serial += 1
	var key := "drag%d" % _drag_serial
	if pk.kind == "part" and pk.gene >= 0:
		var g := int(pk.gene)
		if simple or busy(g):
			return
		if shift:
			_drag = {"type": "shape", "gene": g, "start": pos, "moved": false, "last": pos, "key": key}
		else:
			_drag = {"type": "part", "gene": g, "slot": int(pk.slot), "start": pos, "moved": false, "stretch": false, "pair": int(pk.leg_pair), "key": key}
	elif pk.kind == "body":
		var hit_world: Vector3 = view.body.global_transform * (pk.point as Vector3)
		if shift and not simple:
			var idx := _bump_near(pk)
			var q: Vector3 = pk.q
			if idx < 0 and looks.bumps.size() >= Looks.MAX_BUMPS:
				_say(SIX)
				return
			_drag = {"type": "bump", "idx": idx, "q": Vector3(absf(q.x), q.y, q.z), "start": pos, "moved": false, "key": key}
			return
		_drag = {"type": "body", "ball": int(pk.ball), "start": pos, "moved": false, "world": hit_world, "last": hit_world, "local": pk.point, "key": key}


func _motion(pos: Vector2) -> void:
	if _drag.is_empty():
		return
	if not _drag.moved:
		if pos.distance_to(_drag.start) < DRAG_PX:
			return
		_drag.moved = true
	match String(_drag.type):
		"body":
			if simple:
				return
			var p := _plane_point(pos, _drag.world)
			var dw: Vector3 = p - _drag.last
			_drag.last = p
			var d := _body_basis_inv() * dw
			var sx := signf((_drag.local as Vector3).x) if absf((_drag.local as Vector3).x) > 0.05 else 1.0
			d.x *= sx
			mould(int(_drag.ball), d)
		"bump":
			_drag_bump(pos)
		"shape":
			var d: Vector2 = pos - (_drag.last as Vector2)
			_drag.last = pos
			_begin_edit(String(_drag.key))
			_shape_part(int(_drag.gene), -d.y * PX_SHAPE, d.x * PX_SHAPE, false)
			_end_edit()
		_:
			_drag_part(pos)


## Shift and drag on the body: a rounded bump comes out where it was pressed, as far as the mouse goes out, leaning where it goes sideways.
func _drag_bump(pos: Vector2) -> void:
	_begin_edit(String(_drag.key))
	if int(_drag.idx) < 0:
		var nb := Looks.clean_bump(_drag.q, 0.0, BUMP_R, Vector2.ZERO)
		if nb.is_empty() or looks.bumps.size() >= Looks.MAX_BUMPS:
			return
		looks.bumps.append(nb)
		_drag.idx = looks.bumps.size() - 1
	var i := int(_drag.idx)
	var b: Dictionary = looks.bumps[i]
	var n: Vector3 = b.n
	var fr := view.field.root_frame(n)
	var g: Vector3 = fr[1]
	var cam := rig.camera
	var wp: Vector3 = view.body.global_transform * (fr[0] as Vector3)
	var gw := (view.body.global_transform.basis * g).normalized()
	var cb := cam.global_transform.basis.z
	var np := cb - gw * cb.dot(gw)
	np = np.normalized() if np.length() > 0.25 else cb       # a plane that holds the way out, so the mouse can show how far
	var hit: Variant = Plane(np, wp).intersects_ray(cam.project_ray_origin(pos), cam.project_ray_normal(pos))
	if hit == null:
		return
	var v := _body_basis_inv() * ((hit as Vector3) - wp)
	var out := clampf(v.dot(g), 0.0, Looks.BUMP_OUT_MAX)
	var lean := Vector2(v.dot(fr[2] as Vector3), v.dot(fr[3] as Vector3)) / maxf(out, 0.12)
	if lean.length() > Looks.LEAN_MAX:
		lean = lean.normalized() * Looks.LEAN_MAX
	if n.x == 0.0:
		lean.x = 0.0
	looks.bumps[i] = {"n": n, "out": out, "r": b.r, "lean": lean}
	view.refresh(false)
	_ghost_dirty = true
	_end_edit()


## Which bump is under the pressed point of the body (its skin, or the way out from the body within a fifth of a radian), or -1.
func _bump_near(pk: Dictionary) -> int:
	var best := -1
	var bd := 0.06
	for i in looks.bumps.size():
		var d := view.field.bump_distance(i, pk.point)
		if d < bd:
			bd = d
			best = i
	if best >= 0:
		return best
	var q: Vector3 = pk.q
	var qa := Vector3(absf(q.x), q.y, q.z)
	var ba := 0.2
	for i in looks.bumps.size():
		var ang := qa.angle_to(looks.bumps[i].n)
		if ang < ba:
			ba = ang
			best = i
	return best


## Longer / shorter and thicker / thinner by hand, looks only. Part g's own bit (0..5).
func _shape_part(g: int, dlong: float, dwide: float, settle: bool) -> void:
	looks.part_long[g] = clampf(looks.part_long[g] + dlong, Looks.PART_MIN, Looks.PART_MAX)
	looks.part_wide[g] = clampf(looks.part_wide[g] + dwide, Looks.PART_MIN, Looks.PART_MAX)
	view.refresh(settle or g == CreatureView.SPIKES)
	_ghost_dirty = true


func _drag_part(pos: Vector2) -> void:
	var g := int(_drag.gene)
	var cam := rig.camera
	var o := cam.project_ray_origin(pos)
	var dir := cam.project_ray_normal(pos)
	var inv := view.body.global_transform.affine_inverse()
	var ob := inv * o
	var db := (inv.basis * dir).normalized()
	var hit := view.field.hit(ob, db)
	var slots := _slots(g)
	if g == CreatureView.SPIKES:
		return
	if hit.is_finite():
		# over the body: slide it there
		if _drag.stretch:
			_drag.stretch = false
			for s in slots:
				view.joint_slot(s).let_go(true)
				view.away[s] = Vector3.ZERO
		_slide(g, view.field.direction_of(hit), int(_drag.pair))
		return
	if g == CreatureView.SHELL:
		return
	# away from the body: the clay stretches after the mouse
	var held: int = _drag.slot
	if held not in slots:
		return
	var jh := view.joint_slot(held)
	if not _drag.stretch:
		_drag.stretch = true
		for s in slots:
			var j := view.joint_slot(s)
			if j.phase != ClayJoin.Phase.HELD:
				j.take(true)
	var anchor_w: Vector3 = view.body.global_transform * jh.anchor
	var p := _plane_point(pos, anchor_w)
	var away_b: Vector3 = inv.basis * (p - anchor_w)
	if away_b.length() > 1.0:
		away_b = away_b.normalized() * 1.0
	for s in slots:
		view.away[s] = away_b if s == held else view.joint_slot(s).out * away_b.length()


func _slide(g: int, q: Vector3, pair: int) -> void:
	_begin_edit(String(_drag.get("key", "slide")))
	var qa := Vector3(absf(q.x), q.y, q.z)
	match g:
		CreatureView.EYES:
			if qa.x < 0.10:
				qa.x = 0.0
			elif qa.x < 0.14:
				qa.x = 0.14
			looks.eye = qa.normalized()
		CreatureView.LEGS:
			qa.y = minf(qa.y, 0.1)
			qa.x = maxf(qa.x, 0.25)
			if pair == 0:
				looks.hip_front = qa.normalized()
			else:
				looks.hip_back = qa.normalized()
		CreatureView.FINS:
			qa.x = maxf(qa.x, 0.3)
			looks.fin = qa.normalized()
		CreatureView.ANTENNAE:
			qa.x = 0.0 if qa.x < 0.10 else maxf(qa.x, 0.14)
			looks.antenna = qa.normalized()
		CreatureView.SHELL:
			qa = Vector3(0.0, maxf(qa.y, 0.3), qa.z)
			looks.shell_axis = qa.normalized()
	view.refresh(false)
	_drag["slid"] = true
	_ghost_dirty = true
	_end_edit()


func _release_at(pos: Vector2) -> void:
	if _drag.is_empty():
		return
	var d := _drag
	_drag = {}
	if d.type == "body":
		if not d.moved:
			_poke(pos)
		else:
			_moulding = true
			# a form that costs too much is not kept
			if _cost_of(build.form) > cap:
				_want = _form_ok.duplicate()
			_trim_undo()
		return
	if d.type == "bump":
		if not d.moved:
			_poke(pos)
			return
		shift_dragged = true
		var i := int(d.idx)
		if i >= 0 and i < looks.bumps.size() and float(looks.bumps[i].out) < Looks.BUMP_OUT_MIN:
			looks.bumps.remove_at(i)                        # pushed back in: gone
		view.refresh(true)
		_ghost_dirty = true
		_trim_undo()
		return
	if d.type == "shape":
		if d.moved:
			shift_dragged = true
			view.refresh(true)
			_trim_undo()
		else:
			_poke(pos)
		return
	var g := int(d.gene)
	if not d.moved:
		toggle(g)
		return
	if d.stretch:
		var slots := _slots(g)
		var held: int = d.slot
		if held in slots and not view.joint_slot(held).joined:
			# it came off in the hand: let it fly home to its bead
			_begin_edit(String(d.get("key", "pull")))
			var a := {"gene": g, "kind": "out", "t": 0.36, "slots": slots}
			build.mask &= ~(1 << g)
			build.size[g] = 0
			view.build.mask = build.mask
			view.build.size[g] = 0
			view.set_worn(build.mask, false)
			a["start"] = {}
			a["target"] = {}
			for s in slots:
				a.start[s] = view.away[s]
				a.target[s] = _bead_away(g, s)
			_anims.append(a)
			_after_change()
			_end_edit()
		else:
			for s in slots:
				view.joint_slot(s).let_go(true)
	elif d.get("slid", false):
		view.refresh(true)
		_ghost_dirty = true
		_say("")


func _poke(pos: Vector2) -> void:
	view.kick(-0.12)
	view.blink_now()
	Sfx.play("sfx_chirp", randf_range(0.85, 1.25), -12.0)
	var cam := rig.camera
	view.look_at_point(cam.project_ray_origin(pos) + cam.project_ray_normal(pos) * 3.0)


func _wheel_at(pos: Vector2, dir: int, shift := false) -> bool:
	if simple or hud.widget_at(pos).kind != "":
		return false
	var pk := pick(pos)
	if shift and pk.kind == "body":
		# on a bump: fatter or thinner
		var i := _bump_near(pk)
		if i < 0:
			return false
		_begin_edit("bump%d" % i)
		looks.bumps[i]["r"] = clampf(float(looks.bumps[i].r) + 0.02 * dir, Looks.BUMP_R_MIN, Looks.BUMP_R_MAX)
		view.refresh(true)
		_ghost_dirty = true
		_end_edit()
		return true
	if pk.kind == "part" and pk.gene >= 0:
		resize(int(pk.gene), dir)
		return true
	if pk.kind == "body":
		fatten(int(pk.ball), float(dir))
		return true
	return false


## Shift and the arrow keys on the selected bead: longer or shorter, thicker or thinner, by KEY_STEP.
func _key_shape(dlong: float, dwide: float) -> void:
	var g := _kb_bead
	if g < 0 or not worn(g) or busy(g):
		return
	_begin_edit("keys%d" % g)
	_shape_part(g, dlong, dwide, true)
	_end_edit()


func _key(ev: InputEventKey) -> bool:
	if simple:
		return false
	focus_gene = -1
	var k := ev.keycode
	if k == KEY_Z and (ev.ctrl_pressed or ev.meta_pressed):
		undo()
		return true
	if k >= KEY_1 and k <= KEY_6:
		var g := k - KEY_1
		if can_wear(g):
			_kb_bead = g
			toggle(g)
		elif owned & (1 << g) != 0:
			_kb_bead = g
		return true
	var owned_list: Array[int] = []
	for g in 6:
		if owned & (1 << g) != 0:
			owned_list.append(g)
	match k:
		KEY_LEFT, KEY_RIGHT:
			if ev.shift_pressed:
				_key_shape(0.0, KEY_STEP if k == KEY_RIGHT else -KEY_STEP)
				return true
			if owned_list.is_empty():
				return true
			var i := owned_list.find(_kb_bead)
			i = 0 if i < 0 else clampi(i + (1 if k == KEY_RIGHT else -1), 0, owned_list.size() - 1)
			_kb_bead = owned_list[i]
			return true
		KEY_UP, KEY_DOWN:
			if ev.shift_pressed:
				_key_shape(KEY_STEP if k == KEY_UP else -KEY_STEP, 0.0)
			elif _kb_bead >= 0:
				resize(_kb_bead, 1 if k == KEY_UP else -1)
			return true
		KEY_C:
			if ev.shift_pressed or _kb_bead < 0:
				next_skin()
			else:
				next_shape(_kb_bead)
			return true
		KEY_Q, KEY_E:
			_kb_ball = clampi(_kb_ball + (-1 if k == KEY_Q else 1), 0, 3)      # one ball at a time, tail (0) to head (3)
			view.kick(0.05)
			return true
		KEY_W, KEY_S:
			fatten(_kb_ball, 1.0 if k == KEY_W else -1.0)
			return true
		KEY_A, KEY_D:
			mould(_kb_ball, Vector3(0, 0, 0.06 if k == KEY_A else -0.06))
			return true
		KEY_R, KEY_F:
			mould(_kb_ball, Vector3(0, 0.06 if k == KEY_R else -0.06, 0))
			return true
	return false
