class_name TableView
extends Node3D
## The world as a thing on a table: five clay pieces round one round gap. Pieces that are set in are clay (the biome colour of
## their island, a few of its rocks and tufts on top). Pieces that are missing are dashed outlines on the table top; the next
## one is drawn at full strength and creeps, the later ones at 35 %. The round gap in the middle is dashed from the first visit.
## It talks through signals and plain functions only. The camera belongs to the caller (see frame_table).
##
## Index i: 0..4 is a piece and its gap, ROUND (5) is the round gap in the middle.
## Signals: hovered(i) with -1 for nothing, clicked(i), piece_landed(i).
## Functions the game calls: build(done), set_in(i), announce(i, brings, looks), say(main, sub), frame_table(rig), frame_piece(rig, i),
## set_residents(made), set_labels(made), stand(i, node), round_gap_world(), set_less_motion(on), pick(screen).

signal hovered(i: int)
signal clicked(i: int)
signal piece_landed(i: int)

const ROUND := 5
const INK := Color(0.17, 0.17, 0.18)
const TEXT := Color("#2B2B2E")
## the biome colours of the island shader: turquoise wind, amber bog, crimson ash
const TURQUOISE := Color(0.36, 0.70, 0.65)
const AMBER := Color(0.80, 0.50, 0.09)
const CRIMSON := Color(0.50, 0.13, 0.20)
const BASE: Array[Color] = [TURQUOISE, AMBER, CRIMSON, TURQUOISE, CRIMSON]
const SECOND: Array[Color] = [Color(0.42, 0.78, 0.72), Color(0.88, 0.60, 0.16), Color(0.60, 0.19, 0.26), AMBER, TURQUOISE]
const SHADERS := "res://src/creature/shaders/"
const MODELS := "res://assets/models/island/"
const FRAME_SIZE := 8.2
const BALL_FIT := 1.15              # the bare ball in the round gap: its radius is then just under the hole's
const BALL_SUNK := -0.12            # and half of it sits below the table top

var done := 0                       # pieces set in, 0..5
var hover := -1
var input_enabled := true
var less_motion := false
var labels: Dictionary = {}         # piece index -> text for hovering a set piece, set by the game ("Seed 53. Bobble did it with 4 clay.")
var auto_caption := true

var _pieces: Array = [null, null, null, null, null]        # MeshInstance3D roots of the set pieces
var _gaps: Array = [null, null, null, null, null]          # MeshInstance3D of the dashed outlines
var _round: MeshInstance3D
var _gap_mats: Array = [null, null, null, null, null]
var _cuts: Dictionary = {}                                 # i -> {"mesh", "mat"}: the cut between missing pieces i and i + 1, drawn once
var _round_mat: ShaderMaterial
var _lift: Array = [0.0, 0.0, 0.0, 0.0, 0.0]               # smooth hover lift per piece
var _residents: Dictionary = {}                            # piece index -> CreatureView standing on it
var _time := 0.0
var _round_k := 1.0                                       # how much of the round gap's dashes show
var _ball: CreatureView                                    # the species that went into the round gap, once the ending is over
var _ball_entry: Dictionary = {}
var _gift: Node3D
var _label_main: Label
var _label_sub: Label
var _layer: CanvasLayer
var _say_tween: Tween
var _tex: Texture2D
var _font: Font
var _mesh_cache := {}
var _polys: Array = []
var _probe: Camera3D


func _ready() -> void:
	position.y = Studio.TABLE_Y
	_tex = load("res://assets/textures/tex_clay.png")
	_font = load("res://assets/fonts/DMMono-Regular.ttf")
	for i in 5:
		_polys.append(TableShape.outline(i, 160))
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	box.offset_top = -170.0
	box.offset_bottom = -50.0
	box.alignment = BoxContainer.ALIGNMENT_END
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	_layer.add_child(box)
	_label_main = _new_label(26)
	_label_sub = _new_label(22)
	box.add_child(_label_main)
	box.add_child(_label_sub)
	_label_main.modulate.a = 0.0
	_label_sub.modulate.a = 0.0
	if _pieces.all(func(p: Variant) -> bool: return p == null) and _round == null:
		build(done)


func _new_label(px: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ---------------------------------------------------------------------------------- building

## Lay out the table with `p_done` pieces set in (0..5).
func build(p_done: int) -> void:
	for n in _pieces:
		if n:
			n.queue_free()
	_free_gaps()
	if _round:
		_round.queue_free()
	clear_residents()
	hide_gift()
	_pieces = [null, null, null, null, null]
	done = clampi(p_done, 0, 5)
	for i in 5:
		if i < done:
			_pieces[i] = _make_piece(i)
	_make_round()
	_rebuild_gaps()
	_refresh_gaps()


func _clay_mat(i: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADERS + "clay_part.gdshader")
	m.set_shader_parameter("tex_clay", _tex)
	m.set_shader_parameter("base_colour", BASE[i])
	m.set_shader_parameter("second_colour", SECOND[i])
	m.set_shader_parameter("dent", 0.6)
	return m


func _piece_mesh(i: int) -> ArrayMesh:
	if _mesh_cache.has(i):
		return _mesh_cache[i]
	var src := TableShape.piece(i)
	var mesh := src
	if i >= 3:
		# two colours: the second shows in soft swirls
		var arr := src.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var col := PackedColorArray()
		col.resize(v.size())
		for k in v.size():
			var r := smoothstep(-0.2, 0.5, sin(v[k].x * 2.1 + 0.6) + sin(v[k].z * 2.6))
			col[k] = Color(r, 0.0, 0.0, 1.0)
		arr[Mesh.ARRAY_COLOR] = col
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mesh_cache[i] = mesh
	return mesh


func _make_piece(i: int) -> Node3D:
	# holder: moved by the drop and the neighbours' nudge. Its child "Clay" is the mesh and is lifted by hovering.
	var holder := Node3D.new()
	holder.name = "Piece%d" % i
	add_child(holder)
	var mi := MeshInstance3D.new()
	mi.name = "Clay"
	mi.mesh = _piece_mesh(i)
	mi.material_override = _clay_mat(i)
	holder.add_child(mi)
	_scatter(i, mi)
	return holder


## A few rocks and tufts of the island on the piece, small, in the same clay.
func _scatter(i: int, root: Node3D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash("table-props-%d" % i)
	var names := ["rock_a", "rock_b", "rock_c", "tuft", "tuft", "reed", "berry"]
	var colours := {"rock_a": Color(0.80, 0.72, 0.60), "rock_b": Color(0.80, 0.72, 0.60), "rock_c": Color(0.80, 0.72, 0.60),
		"tuft": Color(0.36, 0.78, 0.70), "reed": Color(0.62, 0.72, 0.30), "berry": Color(0.86, 0.22, 0.26)}
	var centre := stand_point(i)
	var placed := 0
	for _try in 40:
		if placed >= 8:
			break
		var u := r.randf_range(0.16, 0.84)
		var v := r.randf_range(0.16, 0.86)
		var p := TableShape.plan(i, u, v)
		if Vector2(p.x - centre.x, p.y - centre.z).length() < 0.42:
			continue            # keep the middle free: someone stands there
		var nm: String = names[r.randi() % names.size()]
		var mesh := _prop_mesh(nm)
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var m := _clay_mat(i)
		m.set_shader_parameter("base_colour", colours[nm])
		m.set_shader_parameter("second_colour", (colours[nm] as Color).lightened(0.15))
		mi.material_override = m
		mi.position = Vector3(p.x, TableShape.top(i, u, v) - 0.01, p.y)
		mi.rotation.y = r.randf() * TAU
		mi.scale = Vector3.ONE * (0.12 * r.randf_range(0.8, 1.25))
		root.add_child(mi)
		placed += 1


func _prop_mesh(name: String) -> Mesh:
	if _mesh_cache.has(name):
		return _mesh_cache[name]
	var out: Mesh = null
	var path := MODELS + name + ".glb"
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		if ps:
			var inst := ps.instantiate()
			var found: Array = inst.find_children("*", "MeshInstance3D", true, false)
			if inst is MeshInstance3D:
				found.push_front(inst)
			if not found.is_empty():
				out = (found[0] as MeshInstance3D).mesh
			inst.free()
	_mesh_cache[name] = out
	return out


# ---------------------------------------------------------------------------------- dashed gaps

func _dash_material(loop_len: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/table/table_dash.gdshader")
	m.set_shader_parameter("ink", INK)
	m.set_shader_parameter("period", loop_len / maxf(roundf(loop_len / 0.17), 6.0))
	return m


## A flat ribbon along a closed loop, UV.x = distance along it, UV.y across.
static func ribbon(loop: PackedVector2Array, width: float) -> ArrayMesh:
	var n := loop.size()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var s := 0.0
	for k in n + 1:
		var a := loop[posmod(k - 1, n)]
		var b := loop[(k + 1) % n]
		var c := loop[k % n]
		var tg := (b - a).normalized()
		var nm := Vector2(-tg.y, tg.x) * width * 0.5
		if k > 0:
			s += c.distance_to(loop[posmod(k - 1, n)])
		verts.append(Vector3(c.x + nm.x, 0.0, c.y + nm.y))
		verts.append(Vector3(c.x - nm.x, 0.0, c.y - nm.y))
		uvs.append(Vector2(s, 0.0))
		uvs.append(Vector2(s, 1.0))
	for k in n:
		var q := k * 2
		idx.append_array([q, q + 2, q + 1, q + 1, q + 2, q + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func loop_length(loop: PackedVector2Array) -> float:
	var t := 0.0
	for k in loop.size():
		t += loop[k].distance_to(loop[(k + 1) % loop.size()])
	return t


func _free_gaps() -> void:
	for n in _gaps:
		if n:
			n.queue_free()
	for k in _cuts:
		(_cuts[k].mesh as Node).queue_free()
	_gaps = [null, null, null, null, null]
	_gap_mats = [null, null, null, null, null]
	_cuts = {}


## The dashed outlines of every missing piece. A cut that two missing pieces share is drawn once (as its own line, on the
## cut itself); the arc on the round gap is left to the round gap's own dashes. Edges next to a set piece sit 5 cm inside,
## so that the neighbour's rolled lip does not hide them.
func _rebuild_gaps() -> void:
	_free_gaps()
	for i in 5:
		if _pieces[i] != null:
			continue
		var prev_missing: bool = _pieces[posmod(i - 1, 5)] == null
		var next_missing: bool = _pieces[(i + 1) % 5] == null
		var centre := TableShape.plan(i, 0.5, 0.5)
		var path := PackedVector2Array()
		if not prev_missing:
			for k in 41:
				path.append(_inward(TableShape.plan(i, 0.0, k / 40.0), centre))
		for k in 61:
			path.append(_inward(TableShape.plan(i, k / 60.0, 1.0), centre))
		if not next_missing:
			for k in 41:
				path.append(_inward(TableShape.plan(i, 1.0, 1.0 - k / 40.0), centre))
		_gaps[i] = _gap_line(path, "Gap%d" % i)
		_gap_mats[i] = (_gaps[i] as MeshInstance3D).material_override
		if next_missing:
			var cut := PackedVector2Array()
			for k in 41:
				cut.append(TableShape.plan(i, 1.0, k / 40.0))
			var mi := _gap_line(cut, "Cut%d" % i)
			_cuts[i] = {"mesh": mi, "mat": mi.material_override}
	_refresh_gaps()


func _inward(p: Vector2, centre: Vector2) -> Vector2:
	return p + (centre - p).normalized() * 0.05


func _gap_line(path: PackedVector2Array, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = ribbon_open(path, 0.045)
	mi.position.y = 0.012
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var len := 0.0
	for k in path.size() - 1:
		len += path[k].distance_to(path[k + 1])
	mi.material_override = _dash_material(len)
	add_child(mi)
	return mi


## Like `ribbon`, for a line that does not close.
static func ribbon_open(path: PackedVector2Array, width: float) -> ArrayMesh:
	var n := path.size()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var s := 0.0
	for k in n:
		var a := path[maxi(k - 1, 0)]
		var b := path[mini(k + 1, n - 1)]
		var c := path[k]
		var tg := (b - a).normalized()
		var nm := Vector2(-tg.y, tg.x) * width * 0.5
		if k > 0:
			s += c.distance_to(path[k - 1])
		verts.append(Vector3(c.x + nm.x, 0.0, c.y + nm.y))
		verts.append(Vector3(c.x - nm.x, 0.0, c.y - nm.y))
		uvs.append(Vector2(s, 0.0))
		uvs.append(Vector2(s, 1.0))
	for k in n - 1:
		var q := k * 2
		idx.append_array([q, q + 2, q + 1, q + 1, q + 2, q + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _make_round() -> void:
	var loop := PackedVector2Array()
	var r := TableShape.GAP - 0.04
	for k in 96:
		var a := TAU * k / 96.0
		loop.append(Vector2(cos(a), sin(a)) * r)
	_round = MeshInstance3D.new()
	_round.name = "RoundGap"
	_round.mesh = ribbon(loop, 0.04)
	_round.position.y = 0.012
	_round.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_round_mat = _dash_material(loop_length(loop))
	_round.material_override = _round_mat
	add_child(_round)


## Fade the dashes of the round gap away (the ending). `round_back()` brings them back.
func hide_round_gap(time := 0.8) -> void:
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		_round_k = k
		_refresh_gaps(), _round_k, 0.0, maxf(time, 0.01))


func round_back() -> void:
	_round_k = 1.0
	_refresh_gaps()


## Where the species that went into the round gap sits for good. `entry` is a Game.made entry or {} for a bare ball of seed `seed_text`.
## Hovering it says its name. Pass {} and "" to take it out.
func set_ending_ball(entry: Dictionary, with_name := true) -> void:
	if _ball and is_instance_valid(_ball):
		_ball.queue_free()
	_ball = null
	_ball_entry = {}
	if entry.is_empty():
		return
	var e := entry.duplicate()
	e["key"] = "0 000000 0,0,0"
	e["balls"] = BALL_FORM.duplicate()
	var v := make_view(e)
	v.scale = Vector3.ONE * BALL_FIT
	add_child(v)
	paint_bare(v)
	v.position = Vector3(0.0, BALL_SUNK, 0.0)
	_ball = v
	_ball_entry = entry
	_round_k = 0.0
	_refresh_gaps()
	if not with_name:
		_ball_entry = {}


const BALL_FORM: Array = [0.0, 0.045, 0.46, 1.0, 0.0, 0.015, 0.46, 1.0, 0.0, -0.015, 0.46, 1.0, 0.0, -0.045, 0.46, 1.0]
const UNWORKED := Color("#E9DFCF")


## Pale unworked clay with no pattern: the ball every species started as.
static func paint_bare(v: CreatureView) -> void:
	for m: ShaderMaterial in v.kit.mats.values():
		if m == v.kit.mats["eye"]:
			continue
		m.set_shader_parameter("base_colour", UNWORKED)
		m.set_shader_parameter("second_colour", UNWORKED)
		m.set_shader_parameter("pattern", 0.0)
	for m in v.kit.body_mats:
		m.set_shader_parameter("lump", 0.008)
	v.kit.field.lump = 0.008


## A piece node (holder) for animations; null if not set in.
func piece_node(i: int) -> Node3D:
	return _pieces[i] if i >= 0 and i < 5 else null


static var _surf: PackedFloat32Array
const SURF_STEP := 0.1
const SURF_N := 56


## Height of the table top at a plan point (table space, x and z); 0 off the pieces. Smooth enough for feet.
static func surface_y(p: Vector2) -> float:
	if _surf.is_empty():
		_surf.resize(SURF_N * SURF_N)
		for i in 5:
			for a in 41:
				for b in 31:
					var u := a / 40.0
					var v := b / 30.0
					var q := TableShape.plan(i, u, v)
					var cx := int(roundf(q.x / SURF_STEP)) + SURF_N / 2
					var cz := int(roundf(q.y / SURF_STEP)) + SURF_N / 2
					if cx >= 0 and cx < SURF_N and cz >= 0 and cz < SURF_N:
						_surf[cz * SURF_N + cx] = maxf(_surf[cz * SURF_N + cx], TableShape.top(i, u, v))
	var fx := p.x / SURF_STEP + SURF_N / 2.0
	var fz := p.y / SURF_STEP + SURF_N / 2.0
	var ix := clampi(int(floorf(fx)), 0, SURF_N - 2)
	var iz := clampi(int(floorf(fz)), 0, SURF_N - 2)
	var tx := clampf(fx - ix, 0.0, 1.0)
	var tz := clampf(fz - iz, 0.0, 1.0)
	var a0 := lerpf(_surf[iz * SURF_N + ix], _surf[iz * SURF_N + ix + 1], tx)
	var a1 := lerpf(_surf[(iz + 1) * SURF_N + ix], _surf[(iz + 1) * SURF_N + ix + 1], tx)
	return lerpf(a0, a1, tz)


func _refresh_gaps() -> void:
	for i in 5:
		var m: ShaderMaterial = _gap_mats[i]
		if m == null:
			continue
		var next := i == done
		var lit := next or hover == i
		m.set_shader_parameter("strength", 1.0 if lit else 0.35)
		m.set_shader_parameter("speed", 0.0 if less_motion else (0.9 if (next or hover == i) else 0.0))
	for k in _cuts:
		var cm: ShaderMaterial = _cuts[k].mat
		var lit_cut: bool = (k == done or (k + 1) % 5 == done) or hover == k or hover == (k + 1) % 5
		cm.set_shader_parameter("strength", 1.0 if lit_cut else 0.35)
		cm.set_shader_parameter("speed", 0.0 if less_motion else (0.9 if lit_cut else 0.0))
	_round_mat.set_shader_parameter("strength", 0.85 * _round_k)
	_round_mat.set_shader_parameter("speed", 0.0 if less_motion or hover != ROUND else 0.9)


# ---------------------------------------------------------------------------------- where things are

## Middle of piece i on its top, table space (local to this node).
func stand_point(i: int) -> Vector3:
	var p := TableShape.plan(i, 0.5, 0.52)
	return Vector3(p.x, TableShape.top(i, 0.5, 0.52), p.y)


## The same in world space.
func stand_world(i: int) -> Vector3:
	return to_global(stand_point(i))


## The middle of the round gap on the table, world space.
func round_gap_world() -> Vector3:
	return to_global(Vector3(0.0, TableShape.THICK, 0.0))


func is_set(i: int) -> bool:
	return i >= 0 and i < done


## What a click on i does: a set piece (play it again), the next gap, the round gap once all five are in.
func can_click(i: int) -> bool:
	if i == ROUND:
		return done >= 5
	return i >= 0 and i < 5 and i <= done


## The piece or gap under a screen point, ROUND for the round gap, -1 for none. Pieces are tested at their top, gaps on the table.
func pick(screen: Vector2) -> int:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return -1
	var from := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	var top: Variant = Plane(Vector3.UP, global_position.y + TableShape.THICK - 0.05).intersects_ray(from, dir)
	if top != null:
		var lp := to_local(top as Vector3)
		var p := Vector2(lp.x, lp.z)
		for i in 5:
			if _pieces[i] != null and Geometry2D.is_point_in_polygon(p, _polys[i]):
				return i
	var flat: Variant = Plane(Vector3.UP, global_position.y).intersects_ray(from, dir)
	if flat == null:
		return -1
	var local := to_local(flat as Vector3)
	var q := Vector2(local.x, local.z)
	if q.length() < TableShape.GAP:
		return ROUND
	for i in 5:
		if _pieces[i] == null and Geometry2D.is_point_in_polygon(q, _polys[i]):
			return i
	return -1


# ---------------------------------------------------------------------------------- the creatures' places

## Put a node on piece i (it keeps its own scale). Whatever was standing there stays; the caller owns it.
func stand(i: int, node: Node3D) -> void:
	var parent: Node3D = _pieces[i] if (i >= 0 and i < 5 and _pieces[i] != null) else self
	if node.get_parent() != parent:
		if node.get_parent():
			node.reparent(parent, false)
		else:
			parent.add_child(node)
	node.position = stand_point(i)


## The species that carried each piece stands on it, small, breathing and looking about. `made` is Game.made.
## For piece i the entry of island i with the most home; if none is there (an old save) the newest one carried.
func set_residents(made: Array) -> void:
	clear_residents()
	for i in mini(done, 5):
		var best: Dictionary = {}
		for e: Dictionary in made:
			if int(e.get("island", -1)) == i and int(e.get("home", 0)) >= Campaign.HEAVY:
				if best.is_empty() or int(e.home) > int(best.home):
					best = e
		if best.is_empty():
			continue
		var v := make_view(best)
		v.scale = Vector3.ONE * 0.45
		stand(i, v)
		v.rotation.y = TableShape.angle_of(i) * -1.0 + PI * 0.5 + 0.4 * sin(i * 2.1)
		_residents[i] = v


## A herd-detail CreatureView of a `made` entry {seed, key, balls}: for the table and the ending.
static func make_view(e: Dictionary, detail := CreatureView.Detail.HERD) -> CreatureView:
	var looks := Looks.roll(str(e.get("seed", "x")))
	var b := Build.from_key(str(e.get("key", "")))
	var v := CreatureView.new()
	v.setup(b, looks, detail)
	var balls: Array = e.get("balls", [])
	if balls.size() == 16:
		var bb: Array[Vector4] = []
		for k in 4:
			bb.append(Vector4(float(balls[k * 4]), float(balls[k * 4 + 1]), float(balls[k * 4 + 2]), float(balls[k * 4 + 3])))
		v.set_form(bb)
	return v


func clear_residents() -> void:
	for k in _residents:
		var v: Node = _residents[k]
		if is_instance_valid(v):
			v.queue_free()
	_residents.clear()


func resident(i: int) -> CreatureView:
	return _residents.get(i, null)


## Words for hovering a set piece: "Seed 53. Bobble did it with 4 clay." from Game.made.
func set_labels(made: Array) -> void:
	labels.clear()
	for e: Dictionary in made:
		var i := int(e.get("island", -1))
		if i < 0 or i > 4 or int(e.get("home", 0)) < Campaign.HEAVY:
			continue
		var n := Build.from_key(str(e.get("key", ""))).clay()
		var text := "Seed %s. %s did it with %d clay." % [Campaign.ISLANDS[i].seed, str(e.get("name", "")), n]
		if not labels.has(i) or n <= int(labels.get("_n%d" % i, 99)):
			labels[i] = text
			labels["_n%d" % i] = n


func set_less_motion(on: bool) -> void:
	less_motion = on
	_refresh_gaps()


## A part, hung over the piece that was just set in, turning once.
func show_gift(node: Node3D, i := -1) -> void:
	hide_gift()
	var at := (done - 1) if i < 0 else i
	_gift = node
	if node.get_parent() != self:
		if node.get_parent():
			node.reparent(self, false)
		else:
			add_child(node)
	node.position = stand_point(clampi(at, 0, 4)) + Vector3(0.0, 1.3, 0.0)
	node.rotation = Vector3.ZERO
	node.scale = Vector3.ZERO
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector3.ONE * 0.75, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if not less_motion:
		tw.parallel().tween_property(node, "rotation:y", TAU, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func hide_gift() -> void:
	if _gift and is_instance_valid(_gift):
		_gift.queue_free()
	_gift = null


# ---------------------------------------------------------------------------------- setting a piece in

## Piece i comes down from 1.6 m, tilted 8 degrees, in `time` seconds, presses in with a small spring; its neighbours give
## way by 2 cm and back. Emits piece_landed(i). With less motion it simply appears.
func set_in(i: int, time := 0.9) -> void:
	if i < 0 or i > 4 or _pieces[i] != null:
		return
	done = maxi(done, i + 1)
	var p := _make_piece(i)
	_pieces[i] = p
	_rebuild_gaps()
	if less_motion:
		piece_landed.emit(i)
		return
	p.position.y = 1.6
	p.rotation_degrees.x = 8.0
	var tw := create_tween()
	tw.tween_property(p, "position:y", 0.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(p, "rotation_degrees:x", 0.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		TableSound.play("sfx_press", 1.0, -5.0)
		_nudge_neighbours(i)
		piece_landed.emit(i))
	tw.tween_property(p, "position:y", -0.03, 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "position:y", 0.0, 0.22).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _nudge_neighbours(i: int) -> void:
	for j in 5:
		if j == i or _pieces[j] == null:
			continue
		var a := TableShape.angle_of(j)
		var out := Vector3(cos(a), 0.0, sin(a)) * 0.02
		var n: Node3D = _pieces[j]
		var tw := create_tween()
		tw.tween_property(n, "position", out, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "position", Vector3.ZERO, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Frame the whole table. `time` 0 cuts.
func frame_table(rig: CameraRig, time := 0.8) -> void:
	fit_view(rig, -20.0, 38.0, 70.0, 850.0, 1.0, 0.0 if less_motion else time)


## Frame the whole table so that all of it, and `height` metres above its top, lies between screen rows `top` and `bottom`
## (of 1080): the lines of text then sit on the empty studio and never on clay. `bias` shifts the middle sideways in metres.
func fit_view(rig: CameraRig, yaw_deg: float, pitch_deg: float, top: float, bottom: float, height: float, time: float, centre_local := Vector3.ZERO, max_size := 12.0) -> void:
	if _probe == null:
		_probe = Camera3D.new()
		_probe.fov = CameraRig.FOV
		_probe.keep_aspect = Camera3D.KEEP_HEIGHT
		_probe.current = false
		add_child(_probe)
	var vs := get_viewport().get_visible_rect().size
	top *= vs.y / 1080.0
	bottom *= vs.y / 1080.0
	var pts: Array[Vector3] = []
	for k in 32:
		var a := TAU * k / 32.0
		var r := TableShape.rim(a) + 0.15
		pts.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		pts.append(Vector3(cos(a) * r, TableShape.THICK + height, sin(a) * r))
	var tilt := deg_to_rad(pitch_deg)
	var ty := deg_to_rad(yaw_deg)
	var dir := Vector3(cos(tilt) * sin(ty), sin(tilt), cos(tilt) * cos(ty))
	var base_c := to_global(centre_local)
	var best_size := max_size
	var best_c := base_c
	var size := 3.5
	while size <= max_size:
		var dist := rig.fit_distance(size)
		var c := base_c
		for _pass in 2:
			_probe.global_position = c + dir * dist
			_probe.look_at(c, Vector3.UP)
			var lo := 1e9
			var hi := -1e9
			for q in pts:
				var y := _probe.unproject_position(to_global(q)).y
				lo = minf(lo, y)
				hi = maxf(hi, y)
			# move the target along the ground so the middle of the table lands in the middle of the band
			var want := (top + bottom) * 0.5
			var mid := (lo + hi) * 0.5
			var o := _probe.project_ray_origin(Vector2(vs.x * 0.5, mid))
			var n := _probe.project_ray_normal(Vector2(vs.x * 0.5, mid))
			var o2 := _probe.project_ray_origin(Vector2(vs.x * 0.5, want))
			var n2 := _probe.project_ray_normal(Vector2(vs.x * 0.5, want))
			var h1: Variant = Plane(Vector3.UP, base_c.y).intersects_ray(o, n)
			var h2: Variant = Plane(Vector3.UP, base_c.y).intersects_ray(o2, n2)
			if h1 != null and h2 != null:
				c += (h1 as Vector3) - (h2 as Vector3)
		_probe.global_position = c + dir * dist
		_probe.look_at(c, Vector3.UP)
		var lo2 := 1e9
		var hi2 := -1e9
		var xl := 1e9
		var xh := -1e9
		for q in pts:
			var sp := _probe.unproject_position(to_global(q))
			lo2 = minf(lo2, sp.y)
			hi2 = maxf(hi2, sp.y)
			xl = minf(xl, sp.x)
			xh = maxf(xh, sp.x)
		best_size = size
		best_c = c
		if hi2 - lo2 <= bottom - top and xh - xl <= vs.x * 0.958:
			break
		size += 0.1
	rig.frame(best_c, best_size, yaw_deg, pitch_deg, time)


## Sink towards one gap or piece: frame size 6.2 down to 3.2. Used when the player picks an island.
func frame_piece(rig: CameraRig, i: int, time := 1.1) -> void:
	var c := stand_world(clampi(i, 0, 4))
	rig.frame(c, 3.2, -20.0, 40.0, 0.0 if less_motion else time)


# ---------------------------------------------------------------------------------- words

## One line at the bottom, 26 px, and optionally a smaller one under it, 22 px. Fades in; "" fades out.
func say(main: String, sub := "") -> void:
	if _label_main == null:
		return
	if _say_tween:
		_say_tween.kill()
	_say_tween = create_tween()
	if main == "":
		_say_tween.tween_property(_label_main, "modulate:a", 0.0, 0.25)
		_say_tween.parallel().tween_property(_label_sub, "modulate:a", 0.0, 0.25)
		return
	_label_main.text = main
	_label_sub.text = sub
	_say_tween.tween_property(_label_main, "modulate:a", 1.0, 0.3)
	_say_tween.parallel().tween_property(_label_sub, "modulate:a", 1.0 if sub != "" else 0.0, 0.3)


func caption_for(i: int) -> String:
	if i == ROUND:
		return ""
	if i < 0 or i > 4:
		return ""
	if i < done:
		return str(labels.get(i, "Seed %s" % Campaign.ISLANDS[i].seed))
	if i == done:
		return "Island %d" % (i + 1)
	return ""


# ---------------------------------------------------------------------------------- input and time

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not is_inside_tree():
		return
	if event is InputEventMouseMotion:
		var h := pick((event as InputEventMouseMotion).position)
		if _ball_entry.has("name") and _ball and auto_caption:
			var on_ball := _on_ball((event as InputEventMouseMotion).position)
			if on_ball != _ball_hot:
				_ball_hot = on_ball
				say(str(_ball_entry.name) if on_ball else "")
		if h != hover:
			hover = h
			_refresh_gaps()
			hovered.emit(h)
			if auto_caption:
				var c := caption_for(h)
				if h == done and h < 5:
					say(c, "Seed %s" % Campaign.ISLANDS[h].seed)
				else:
					say(c)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var h := pick(mb.position)
			if h >= 0 and can_click(h):
				clicked.emit(h)
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER):
			clicked.emit(done if done < 5 else ROUND)


var _ball_hot := false


func _on_ball(screen: Vector2) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _ball == null:
		return false
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	var c := _ball.global_position + Vector3(0.0, 0.5, 0.0)
	var t := (c - o).dot(d)
	return t > 0.0 and (o + d * t).distance_to(c) < 0.55


func _process(delta: float) -> void:
	_time += delta
	if _ball and is_instance_valid(_ball):
		_ball.pose({"dt": delta, "time": _time, "state": RunRecord.State.WAIT})
	var k := 1.0 - exp(-14.0 * delta)
	for i in 5:
		var holder: Node3D = _pieces[i]
		if holder == null:
			continue
		var want := 0.025 if (hover == i and not less_motion and input_enabled) else 0.0
		_lift[i] = lerpf(_lift[i], want, k)
		var clay := holder.get_node_or_null("Clay") as Node3D
		if clay:
			clay.position.y = _lift[i]
	var cam := get_viewport().get_camera_3d()
	var mouse := get_viewport().get_mouse_position()
	for i in _residents:
		var v: CreatureView = _residents[i]
		if not is_instance_valid(v):
			continue
		v.pose({"dt": delta, "time": _time, "state": RunRecord.State.WAIT})
		if cam and input_enabled:
			var near := cam.project_ray_origin(mouse) + cam.project_ray_normal(mouse) * 6.0
			v.look_at_point(near if int(_time * 0.25 + i) % 3 == 0 else cam.global_position)


# ---------------------------------------------------------------------------------- the gift

const GIFT_NAMES := {Species.EYES: "eyes", Species.LEGS: "legs", Species.SHELL: "a shell", Species.FINS: "fins", Species.SPIKES: "spikes", Species.ANTENNAE: "antennae"}


## "You brought home a shell." for the part that came home with a piece.
static func gift_line(brings: int) -> String:
	return "You brought home %s." % str(GIFT_NAMES.get(brings, "a piece"))


## "And 3 more clay." for the island after piece i; "" after the last.
static func clay_line(i: int) -> String:
	if i < 0 or i >= 4:
		return ""
	var n := int(Campaign.ISLANDS[i + 1].clay) - int(Campaign.ISLANDS[i].clay)
	return "And %d more clay." % n


## After set_in(i) has landed: the gift over the piece, turning, and its two lines. brings = the part's mask (Campaign.ISLANDS[i].brings).
## After island 5 there is no gift and no words. Returns the gift node or null.
func announce(i: int, brings: int, looks: Looks) -> Node3D:
	if brings == 0 or i >= 4:
		say("")
		return null
	var gene := 0
	while (brings >> gene) & 1 == 0 and gene < 5:
		gene += 1
	var g := PartToken.make(gene, looks)
	show_gift(g, i)
	say(gift_line(brings), clay_line(i))
	return g
