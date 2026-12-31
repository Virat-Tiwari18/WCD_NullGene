class_name IslandView
extends Node3D
## One island as a clay model: a thick slab with a rounded lip and strata, a reveal texture that raises and colours
## the land where it has been seen, props pushed up out of the clay, amber bog, wind dust, the stalker.
##
## Public API: build, clear_reveal, reveal, reveal_all, revealed, ground, blank_at, set_wind, set_gaze, set_food, pick, built.

signal built

const BLANK_Y := 0.8                 # unseen land is flat at this height (the nest and the goal are flat here too)
const BASE_Y := Studio.TABLE_Y       # the slab rests on the table
const SS := 4                        # surface samples per metre, smoothly interpolated
const HFW := (Island.NX - 1) * SS + 1
const HFH := (Island.NZ - 1) * SS + 1
const RS := 2                        # reveal texels per metre
const RW := Island.NX * RS
const RH := Island.NZ * RS
const NA := 360                      # slab segments round the outline
const TOP_RINGS := 72
const LIP := 0.6                     # radius of the rounded lip
const FOOT := 0.45                   # radius of the rounded bottom edge
const RISE_TIME := 0.8
## `size` for CameraRig.frame() that makes the island fill about 78 percent of the screen width
const FRAME_SIZE := 62.0
const MODELS := "res://assets/models/island/"
const SHADERS := "res://src/island/shaders/"
## these are drawn by the painted-clay shaders of Look; the others are still here
const PAINTED := {"slab": "land", "prop": "prop", "bog": "bog", "bubble": "bubble"}

var isl: Island
var tuning := Tuning.new()
var wind_strength := 0.0
var calm_motion := false
var coast_tex: ImageTexture              # the reach of the shore by angle; far away on an island without a sea

var _hf := PackedFloat32Array()          # real clay height, SS samples per metre
var _coast := PackedFloat32Array()
var _bio := PackedFloat32Array()         # 3 floats per sample: wind, bog, ash
var _bogd := PackedFloat32Array()        # bog depth
var _cur := PackedFloat32Array()         # reveal state per texel, 0..1
var _tgt := PackedFloat32Array()
var _born := PackedFloat32Array()
var _rnoise := PackedFloat32Array()      # -1..1 per reveal texel: makes the edge of a reveal lumpy
var _bytes := PackedByteArray()
var _clock := 0.0
var _rate := 1.0 / RISE_TIME
var _active := false
var _seen_img: Image
var _seen_tex: ImageTexture
var _bio_tex: ImageTexture
var _hf_tex: ImageTexture
var _cover_tex: ImageTexture
var _outline := PackedFloat32Array()     # slab radius per angle

var _prop_mats: Array[ShaderMaterial] = []
var _wind_mat: ShaderMaterial
var _wind_clock := 0.0
var _food_mm: MultiMesh
var _food_base: Array[Transform3D] = []
var _food_left := PackedInt32Array()
var _stalker: IslandStalker
var _textures := {}
var _view_yaw := 0.0                     # radians, see best_yaw()
var goal_gene := -2                      # what lies in the egg of the goal nest: 0..5 a part, -1 no egg, -2 a pebble. Set before build()
var goal_looks: Looks = null             # whose clay the part in the egg is; null: plain golden. Set before build()


# ------------------------------------------------------------------ public

func build(p_isl: Island) -> void:
	isl = p_isl
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_prop_mats.clear()
	_stalker = null
	_wind_mat = null
	_food_mm = null
	_food_base.clear()
	_prepare_fields()
	_view_yaw = deg_to_rad(best_yaw())
	_prepare_reveal()
	_build_slab()
	_build_contact()
	_build_bog()
	_build_props()
	if isl.barrier < 0:          # the leader version draws its own bushes (WildView)
		_build_food()
	_build_nest_goal()
	_build_wind()
	if isl.watcher:
		_build_stalker()
	set_wind(wind_strength)
	built.emit()


func clear_reveal() -> void:
	if _cur.is_empty():
		return
	_cur.fill(0.0)
	_tgt.fill(0.0)
	_born.fill(0.0)
	_active = false
	_rate = 1.0 / RISE_TIME
	_upload_seen()


## Land rises here over about 0.8 s and stays. Colour floods in from the middle outwards.
func reveal(at: Vector2, radius: float) -> void:
	if _cur.is_empty():
		return
	var tx := (at.x + 22.5) * RS - 0.5
	var tz := (at.y + 16.5) * RS - 0.5
	var rt := radius * RS
	var i0 := maxi(0, int(floor(tx - rt)))
	var i1 := mini(RW - 1, int(ceil(tx + rt)))
	var j0 := maxi(0, int(floor(tz - rt)))
	var j1 := mini(RH - 1, int(ceil(tz + rt)))
	var inner := radius * 0.4
	for j in range(j0, j1 + 1):
		var dz := (float(j) + 0.5) / RS - 16.5 - at.y
		var row := j * RW
		for i in range(i0, i1 + 1):
			var dx := (float(i) + 0.5) / RS - 22.5 - at.x
			var k := row + i
			var d := sqrt(dx * dx + dz * dz) * (1.0 + 0.30 * _rnoise[k])
			if d >= radius:
				continue
			var v := 1.0 - smoothstep(inner, radius, d)
			if v > _tgt[k] + 0.003:
				if _tgt[k] < 0.02:
					_born[k] = _clock + (d / radius) * 0.30
				_tgt[k] = v
				_active = true


func reveal_all(time := 1.5) -> void:
	if _cur.is_empty():
		return
	if time <= 0.0:
		_cur.fill(1.0)
		_tgt.fill(1.0)
		_active = false
		_upload_seen()
		return
	_rate = 1.0 / maxf(time * 0.7, 0.05)
	var c := isl.nest if isl else Vector2.ZERO
	for j in RH:
		for i in RW:
			var k := j * RW + i
			var d := Vector2((float(i) + 0.5) / RS - 22.5, (float(j) + 0.5) / RS - 16.5).distance_to(c)
			_tgt[k] = 1.0
			_born[k] = _clock + d / 45.0 * time * 0.3
	_active = true


## 0..1: how much of the land here has risen.
func revealed(at: Vector2) -> float:
	if _cur.is_empty():
		return 0.0
	return _sample_reveal(at.x, at.y)


## Drawn height, including the reveal. Feet stand on this.
func ground(at: Vector2) -> float:
	if _hf.is_empty():
		return blank_at(at)
	var real := _lerp_grid(_hf, at.x, at.y)
	if isl and isl.barrier >= 0: return maxf(real, Island.BOG_Y) if is_bog(at) else real      # the leader's islands stand from the start; only the paint spreads
	var s := _sample_reveal(at.x, at.y)
	var ss := smoothstep(0.0, 1.0, s)
	var h := lerpf(blank_at(at), real, ss + 0.12 * sin(PI * ss))
	if is_bog(at):
		h = maxf(h, Island.BOG_Y)
	return h


## Height of land nobody has seen: low at the shore, so that no island stands in the sea as a block. The same numbers, and the same
## measure of the way to the shore, as blank_at(beyond()) in look.gdshaderinc.
func blank_at(at: Vector2) -> float:
	var sea := isl.sea if isl else null
	if sea == null:
		return BLANK_Y
	var r := sea._at(sea.rim, at)
	var slant := (sea._at(sea.rim, at.rotated(TAU / 90.0)) - r) / maxf(TAU / 90.0 * r, 0.001)
	return lerpf(0.24, BLANK_Y, smoothstep(0.1, 3.2, -(at.length() - r) / sqrt(1.0 + slant * slant)))


func is_bog(at: Vector2) -> bool:
	return not _bogd.is_empty() and _lerp_grid(_bogd, at.x, at.y) > 0.05


func set_wind(strength: float) -> void:
	wind_strength = clampf(strength, 0.0, 1.0)
	if _wind_mat:
		_wind_mat.set_shader_parameter("strength", wind_strength)
	for m in _prop_mats:
		m.set_shader_parameter("gust", wind_strength)


func set_gaze(angle: float, locked: bool) -> void:
	if _stalker:
		_stalker.set_gaze(angle, locked)


## A beat of the island is near (k 0..1, 1 while it is on): the bog swells or the eye opens. The wind has its own call. -1 = none.
func set_beat(kind: int, k: float) -> void:
	var bog := get_node_or_null("Bog") as Node3D
	if bog:
		var up := k * k if kind == Live.Kind.SWELL else 0.0
		bog.position.y = move_toward(bog.position.y, Island.BOG_Y + 0.22 * up, 0.012)
	if _stalker:
		_stalker.glare = k if kind == Live.Kind.GLARE else 0.0


## How many of the three berries stand at this food spot (0..3).
func set_food(spot: int, left: int) -> void:
	if _food_mm == null or spot < 0 or spot * 3 + 2 >= _food_base.size():
		return
	_food_left[spot] = left
	for k in 3:
		var idx := spot * 3 + k
		_food_mm.set_instance_transform(idx, _food_base[idx] if k < left else Transform3D(Basis(), Vector3(0, -500, 0)))


## Camera yaw in DEGREES (what CameraRig.frame takes) from which this island reads best: the nest on the left, the
## goal on the right, and on a stalker island its eye seen from the front or the side, never from behind.
func best_yaw() -> float:
	if isl == null:
		return -24.0
	var d := (isl.goal - isl.nest).normalized()
	var base := atan2(-d.y, d.x)          # camera right-hand side along nest -> goal
	var best := base - 0.40
	if isl.watcher:
		# the eye wins: the camera sits on the side the stalker looks towards (the middle of its sweep), within about
		# 55 degrees of straight in front of it, and among those the nest-left / goal-right reading is kept
		var face := Vector2.from_angle(isl.stalker_face)
		var best_score := -1e9
		var o := 0.0
		while o < TAU:
			var yw := base - PI + o
			var cam := Vector2(sin(yw), cos(yw))
			var right := Vector2(cos(yw), -sin(yw))
			var front := cam.dot(face)
			if front > 0.55:
				var sc := 3.0 * minf(front, 0.85) + 0.8 * right.dot(d) - 0.05 * absf(wrapf(yw - base + 0.4, -PI, PI))
				if sc > best_score:
					best_score = sc
					best = yw
			o += 0.025
	return rad_to_deg(best)


## The ground point under a ray, or Vector2.INF.
func pick(from: Vector3, dir: Vector3) -> Vector2:
	if isl == null or dir.y > -0.001:
		return Vector2.INF
	var d := dir.normalized()
	var t0 := maxf(0.0, (from.y - 6.0) / -d.y)
	var t1 := (from.y - (BASE_Y + 0.5)) / -d.y
	var step := 0.35
	var t := t0
	var prev := t0
	while t <= t1:
		var p := from + d * t
		if absf(p.x) < 23.0 and absf(p.z) < 17.0:
			if p.y < ground(Vector2(p.x, p.z)):
				var a := prev
				var b := t
				for _i in 7:
					var m := (a + b) * 0.5
					var pm := from + d * m
					if pm.y < ground(Vector2(pm.x, pm.z)):
						b = m
					else:
						a = m
				var q := from + d * b
				return _on_land(Vector2(q.x, q.z))
		prev = t
		t += step
	return Vector2.INF


# ------------------------------------------------------------------ process

func _process(delta: float) -> void:
	_clock += delta
	if _wind_mat:
		_wind_clock += delta * (0.6 + 2.6 * wind_strength)
		_wind_mat.set_shader_parameter("clock", _wind_clock)
	if not _active:
		return
	var busy := false
	for k in _cur.size():
		var t := _tgt[k]
		var c := _cur[k]
		if c < t:
			busy = true
			if _clock >= _born[k]:
				_cur[k] = minf(t, c + delta * _rate)
	_write_bytes()
	_seen_tex.update(_seen_img)
	if not busy:
		_active = false
		_rate = 1.0 / RISE_TIME


# ------------------------------------------------------------------ fields

func _cr(p0: float, p1: float, p2: float, p3: float, f: float) -> float:
	return 0.5 * ((2.0 * p1) + (p2 - p0) * f + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * f * f + (3.0 * p1 - p0 - 3.0 * p2 + p3) * f * f * f)


func _upsample(src: PackedFloat32Array) -> PackedFloat32Array:
	var nx := Island.NX
	var nz := Island.NZ
	var tmp := PackedFloat32Array()
	tmp.resize(HFW * nz)
	for j in nz:
		var row := j * nx
		for i in HFW:
			var gx := float(i) / SS
			var k := mini(int(gx), nx - 2)
			var f := gx - k
			tmp[j * HFW + i] = _cr(src[row + maxi(k - 1, 0)], src[row + k], src[row + k + 1], src[row + mini(k + 2, nx - 1)], f)
	var out := PackedFloat32Array()
	out.resize(HFW * HFH)
	for j in HFH:
		var gz := float(j) / SS
		var k := mini(int(gz), nz - 2)
		var f := gz - k
		var r0 := maxi(k - 1, 0) * HFW
		var r1 := k * HFW
		var r2 := (k + 1) * HFW
		var r3 := mini(k + 2, nz - 1) * HFW
		for i in HFW:
			out[j * HFW + i] = _cr(tmp[r0 + i], tmp[r1 + i], tmp[r2 + i], tmp[r3 + i], f)
	return out


## bilinear read of an upsampled one-float field
func _lerp_grid(arr: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x + Island.HX) * SS, 0.0, HFW - 1.001)
	var fz := clampf((z + Island.HZ) * SS, 0.0, HFH - 1.001)
	var i := int(fx)
	var j := int(fz)
	fx -= i
	fz -= j
	var n := j * HFW + i
	return lerpf(lerpf(arr[n], arr[n + 1], fx), lerpf(arr[n + HFW], arr[n + HFW + 1], fx), fz)


## Let a biome weight reach further over the neutral ground: the biomes should own most of the slab.
func _spread(src: PackedFloat32Array) -> PackedFloat32Array:
	var out := src.duplicate()
	var reach := 6
	for j in Island.NZ:
		for i in Island.NX:
			var best := src[j * Island.NX + i]
			for dj in range(-reach, reach + 1):
				var jj := j + dj
				if jj < 0 or jj >= Island.NZ:
					continue
				for di in range(-reach, reach + 1):
					var ii := i + di
					if ii < 0 or ii >= Island.NX:
						continue
					var v := src[jj * Island.NX + ii]
					if v <= best:
						continue
					var f := 1.0 - sqrt(float(di * di + dj * dj)) / (reach + 1.0)
					if f > 0.0:
						best = maxf(best, v * f * 1.15)
			out[j * Island.NX + i] = minf(best, 1.0)
	return out


## Steep walls (the cliff knolls) are drawn as soft clay bluffs: blur the height field where it is steep.
func _soften_cliffs() -> void:
	for _pass in 3:
		var src := _hf.duplicate()
		for j in HFH:
			for i in HFW:
				var k := j * HFW + i
				var gx := src[j * HFW + mini(i + 1, HFW - 1)] - src[j * HFW + maxi(i - 1, 0)]
				var gz := src[mini(j + 1, HFH - 1) * HFW + i] - src[maxi(j - 1, 0) * HFW + i]
				var steep := Vector2(gx, gz).length() * 2.0       # per metre (4 samples per metre, 2 apart)
				var w := smoothstep(0.7, 1.8, steep)
				if w <= 0.0:
					continue
				var acc := 0.0
				var cnt := 0.0
				for dj in range(-3, 4):
					for di in range(-3, 4):
						acc += src[clampi(j + dj, 0, HFH - 1) * HFW + clampi(i + di, 0, HFW - 1)]
						cnt += 1.0
				_hf[k] = lerpf(src[k], acc / cnt, w)


func _prepare_fields() -> void:
	var rim := PackedFloat32Array()
	if isl.sea:
		rim = isl.sea.rim
	else:
		rim.resize(NA)
		rim.fill(1000.0)
	coast_tex = SeaView.coast_texture(rim)
	_hf = _upsample(isl.h)
	_soften_cliffs()
	_coast = _upsample(isl.coast)
	var w0 := _upsample(_spread(isl.w_wind))
	var w1 := _upsample(_spread(isl.w_bog))
	var w2 := _upsample(_spread(isl.w_ash))
	_bogd = _upsample(isl.bog)
	_flatten_islets()
	var cnt := HFW * HFH
	var bi := PackedByteArray()
	bi.resize(cnt * 4)
	var hi := Image.create_empty(HFW, HFH, false, Image.FORMAT_RH)
	for k in cnt:
		_bogd[k] = clampf(_bogd[k], 0.0, 1.0)
		if _bogd[k] > 0.02:
			# keep the bog inside the coast: a small clay lip rises at the edge, and the amber stops short of it
			var cc := _coast[k]
			var u := clampf((cc - 0.7) / 0.9, 0.0, 1.0)
			if u < 1.0:
				_hf[k] = maxf(_hf[k], Island.BOG_Y + 0.17 * (1.0 - u * u * (3.0 - 2.0 * u)))
			var m := clampf((cc - 0.25) / 0.45, 0.0, 1.0)
			_bogd[k] *= m * m * (3.0 - 2.0 * m)
		bi[k * 4] = int(clampf(w0[k], 0.0, 1.0) * 255.0)
		bi[k * 4 + 1] = int(clampf(w1[k], 0.0, 1.0) * 255.0)
		bi[k * 4 + 2] = int(clampf(w2[k], 0.0, 1.0) * 255.0)
		bi[k * 4 + 3] = int(_bogd[k] * 255.0)
		hi.set_pixel(k % HFW, k / HFW, Color(_hf[k], 0, 0))
	_bio_tex = ImageTexture.create_from_image(Image.create_from_data(HFW, HFH, false, Image.FORMAT_RGBA8, bi))
	_hf_tex = ImageTexture.create_from_image(hi)
	var hide := PackedFloat32Array()
	hide.resize(Island.N)
	for k in Island.N:
		hide[k] = clampf(isl.hide[k] / 3.0, 0.0, 1.0)
	var hu := _upsample(hide)
	var cov := Image.create_empty(HFW, HFH, false, Image.FORMAT_R8)
	for k in cnt:
		cov.set_pixel(k % HFW, k / HFW, Color(clampf(hu[k], 0.0, 1.0), 0, 0))
	_cover_tex = ImageTexture.create_from_image(cov)


## What is buried in the bog lies on one dry node: a spike in the land, half a metre high. Here it is drawn as a small flat islet.
func _flatten_islets() -> void:
	const FLAT := 1.05
	const EDGE := 1.9
	for f in isl.fossils:
		var wet := 0
		for k in 8:
			wet += int(isl.bog[isl.node_at(f.x + cos(TAU * k / 8.0) * 1.6, f.y + sin(TAU * k / 8.0) * 1.6)] > 0.02)
		if wet < 6:
			continue
		var ci := int((f.x + Island.HX) * SS)
		var cj := int((f.y + Island.HZ) * SS)
		var far := int(EDGE * SS) + 1
		for j in range(maxi(cj - far, 0), mini(cj + far, HFH - 1) + 1):
			for i in range(maxi(ci - far, 0), mini(ci + far, HFW - 1) + 1):
				var d := Vector2(float(i) / SS - Island.HX, float(j) / SS - Island.HZ).distance_to(f)
				var w := 1.0 - smoothstep(FLAT, EDGE, d)
				var k := j * HFW + i
				_hf[k] = lerpf(_hf[k], Island.BOG_Y + 0.14, w)
				_bogd[k] *= 1.0 - w


func _prepare_reveal() -> void:
	var n := RW * RH
	_cur.resize(n)
	_tgt.resize(n)
	_born.resize(n)
	_cur.fill(0.0)
	_tgt.fill(0.0)
	_born.fill(0.0)
	_rnoise.resize(n)
	var fn := FastNoiseLite.new()
	fn.seed = (isl.seed_text + ":reveal").hash() & 0x7fffffff
	fn.frequency = 0.16
	for j in RH:
		for i in RW:
			_rnoise[j * RW + i] = fn.get_noise_2d(i, j) * 1.6
	_bytes.resize(n)
	_bytes.fill(0)
	_seen_img = Image.create_from_data(RW, RH, false, Image.FORMAT_R8, _bytes)
	_seen_tex = ImageTexture.create_from_image(_seen_img)
	_active = false
	_rate = 1.0 / RISE_TIME


func _write_bytes() -> void:
	for k in _cur.size():
		_bytes[k] = int(_cur[k] * 255.0 + 0.5)
	_seen_img.set_data(RW, RH, false, Image.FORMAT_R8, _bytes)


func _upload_seen() -> void:
	_write_bytes()
	_seen_tex.update(_seen_img)


func _sample_reveal(x: float, z: float) -> float:
	var fx := clampf((x + 22.5) * RS - 0.5, 0.0, RW - 1.001)
	var fz := clampf((z + 16.5) * RS - 0.5, 0.0, RH - 1.001)
	var i := int(fx)
	var j := int(fz)
	fx -= i
	fz -= j
	var n := j * RW + i
	return lerpf(lerpf(_cur[n], _cur[n + 1], fx), lerpf(_cur[n + RW], _cur[n + RW + 1], fx), fz)


func _on_land(p: Vector2) -> Vector2:
	var n := isl.node_at(p.x, p.y)
	if absf(p.x) > 22.0 or absf(p.y) > 16.0 or isl.land[n] == 0:
		return Vector2.INF
	return p


# ------------------------------------------------------------------ materials

func _tex(name: String) -> Texture2D:
	if not _textures.has(name):
		_textures[name] = load("res://assets/textures/" + name + ".png")
	return _textures[name]


func _shader(name: String) -> Shader:
	return Look.shader(PAINTED[name]) if PAINTED.has(name) else load(SHADERS + name + ".gdshader")


func _common(m: ShaderMaterial) -> void:
	m.set_shader_parameter("seen", _seen_tex)
	m.set_shader_parameter("biome", _bio_tex)
	m.set_shader_parameter("heights", _hf_tex)
	m.set_shader_parameter("grid", Vector2(Island.NX, Island.NZ))
	m.set_shader_parameter("blank_y", BLANK_Y)
	m.set_shader_parameter("coast_r", coast_tex)
	m.set_shader_parameter("tex_clay", _tex("tex_clay"))


func _make_mat(shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(shader)
	_common(m)
	return m


func _prop_mat(base: Color, second: Color, bend := 0.0, pop := true, rough := 0.72, dent := 0.05) -> ShaderMaterial:
	var m := _make_mat("prop")
	m.set_shader_parameter("base_c", base)
	m.set_shader_parameter("second_c", second)
	m.set_shader_parameter("bend", bend)
	m.set_shader_parameter("pop", pop)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("dent_amt", dent)
	m.set_shader_parameter("wind_dir", isl.wind_dir)
	_prop_mats.append(m)
	return m


func _mesh(name: String, fallback: Mesh) -> Mesh:
	var path := MODELS + name + ".glb"
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		if ps:
			var inst := ps.instantiate()
			var found: Array = inst.find_children("*", "MeshInstance3D", true, false)
			if inst is MeshInstance3D:
				found.push_front(inst)
			var out: Mesh = null
			if not found.is_empty():
				out = (found[0] as MeshInstance3D).mesh
			inst.free()
			if out:
				return out
	push_warning("IslandView: missing model " + name + ", using a stand-in")
	return fallback


func _stand_in(r: float, h: float) -> Mesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = 12
	s.rings = 6
	return s


# ------------------------------------------------------------------ slab

func _build_slab() -> void:
	var rings := TOP_RINGS + 1 + 6 + 16 + 4 + 3
	_outline.resize(NA)
	var he := PackedFloat32Array()
	he.resize(NA)
	var bn := FastNoiseLite.new()
	bn.seed = (isl.seed_text + ":lumps").hash() & 0x7fffffff
	bn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bn.frequency = 0.55
	var wob := FastNoiseLite.new()
	wob.seed = (isl.seed_text + ":wob").hash() & 0x7fffffff
	wob.frequency = 0.35
	# the outline is the zero of the smooth coast distance
	for a in NA:
		var th := TAU * a / NA
		var cx := cos(th)
		var cz := sin(th)
		var lim := minf(21.9 / maxf(absf(cx), 0.0001), 15.9 / maxf(absf(cz), 0.0001))
		var r := 0.0
		var good := 0.0
		while r < lim:
			if _lerp_grid(_coast, cx * r, cz * r) <= 0.0:
				break
			good = r
			r += 0.1
		var lo := good
		var hi := minf(r, lim)
		for _i in 10:
			var m := (lo + hi) * 0.5
			if _lerp_grid(_coast, cx * m, cz * m) > 0.0:
				lo = m
			else:
				hi = m
		_outline[a] = lo
	for _pass in 3:          # soften any jitter in the outline
		var cp := _outline.duplicate()
		for a in NA:
			_outline[a] = cp[a] * 0.5 + (cp[(a + 1) % NA] + cp[(a + NA - 1) % NA]) * 0.25
	for a in NA:
		var th := TAU * a / NA
		_outline[a] -= 0.05
		he[a] = _lerp_grid(_hf, cos(th) * (_outline[a] - LIP), sin(th) * (_outline[a] - LIP))

	var verts := PackedVector3Array()
	verts.resize(rings * NA)
	var cust := PackedFloat32Array()
	cust.resize(rings * NA * 4)
	var cols := PackedColorArray()
	cols.resize(rings * NA)
	for a in NA:
		var th := TAU * a / NA
		var cx := cos(th)
		var cz := sin(th)
		var R := _outline[a]
		var h_e := he[a]
		var rcol := R - 0.15
		var colx := cx * rcol
		var colz := cz * rcol
		var row := 0
		for j in TOP_RINGS + 1:
			var rr := (R - LIP) * float(j) / TOP_RINGS
			var x := cx * rr
			var z := cz * rr
			var y := _lerp_grid(_hf, x, z)
			var k := row * NA + a
			verts[k] = Vector3(x, y, z)
			cust[k * 4] = y
			cust[k * 4 + 1] = x
			cust[k * 4 + 2] = z
			cols[k] = Color(0, 0, 0, 1.0)
			row += 1
		for q in range(1, 7):
			var phi := float(q) / 6.0 * PI * 0.5
			var rr := R - LIP + LIP * sin(phi)
			var y := h_e - LIP * (1.0 - cos(phi))
			var k := row * NA + a
			verts[k] = Vector3(cx * rr, y, cz * rr)
			cust[k * 4] = h_e
			cust[k * 4 + 1] = colx
			cust[k * 4 + 2] = colz
			cols[k] = Color(0, 0, 0, cos(phi))
			row += 1
		var wall_top := h_e - LIP
		var wall_bot := BASE_Y + FOOT
		var rb := R
		for q in range(1, 17):
			var t := float(q) / 16.0
			var y := lerpf(wall_top, wall_bot, t)
			var taper := pow(sin(PI * minf(t * 1.04, 1.0)), 0.55)
			var bulge := (bn.get_noise_3d(cx * R, y * 1.3, cz * R) * 0.9 + 0.22) * 0.55 * taper
			bulge += wob.get_noise_2d(th * 6.0, y * 0.8) * 0.12 * taper
			var rr := R + maxf(bulge, -0.05)
			if q == 16:
				rb = rr
			var k := row * NA + a
			verts[k] = Vector3(cx * rr, y, cz * rr)
			cust[k * 4] = h_e
			cust[k * 4 + 1] = colx
			cust[k * 4 + 2] = colz
			cols[k] = Color(0, 0, 0, 0)
			row += 1
		var rc := rb - FOOT
		for q in range(1, 5):
			var psi := float(q) / 4.0 * PI * 0.5
			var rr := rc + FOOT * cos(psi)
			var y := BASE_Y + FOOT * (1.0 - sin(psi))
			var k := row * NA + a
			verts[k] = Vector3(cx * rr, y, cz * rr)
			cust[k * 4] = h_e
			cust[k * 4 + 1] = colx
			cust[k * 4 + 2] = colz
			cols[k] = Color(0, 0, 0, 0)
			row += 1
		for q in range(1, 4):
			var rr := rc * (1.0 - float(q) / 3.0)
			var k := row * NA + a
			verts[k] = Vector3(cx * rr, BASE_Y, cz * rr)
			cust[k * 4] = h_e
			cust[k * 4 + 1] = colx
			cust[k * 4 + 2] = colz
			cols[k] = Color(0, 0, 0, 0)
			row += 1

	var normals := PackedVector3Array()
	normals.resize(rings * NA)
	for r in rings:
		var r0 := maxi(r - 1, 0)
		var r1 := mini(r + 1, rings - 1)
		for a in NA:
			var pu := verts[r1 * NA + a] - verts[r0 * NA + a]
			var pv := verts[r * NA + (a + 1) % NA] - verts[r * NA + (a + NA - 1) % NA]
			var n := pv.cross(pu)
			if n.length_squared() < 1e-10:
				n = Vector3.UP if r == 0 else Vector3.DOWN
			normals[r * NA + a] = n.normalized()
	var idx := PackedInt32Array()
	idx.resize((rings - 1) * NA * 6)
	var w := 0
	for r in rings - 1:
		for a in NA:
			var a2 := (a + 1) % NA
			var qa := r * NA + a
			var qb := (r + 1) * NA + a
			var qc := (r + 1) * NA + a2
			var qd := r * NA + a2
			idx[w] = qa
			idx[w + 1] = qb
			idx[w + 2] = qc
			idx[w + 3] = qa
			idx[w + 4] = qc
			idx[w + 5] = qd
			w += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_CUSTOM0] = cust
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	var flags := Mesh.ARRAY_FORMAT_CUSTOM0 | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	var mi := MeshInstance3D.new()
	mi.name = "Slab"
	mi.mesh = mesh
	mi.custom_aabb = AABB(Vector3(-26, BASE_Y - 1, -20), Vector3(52, 12, 40))
	var m := _make_mat("slab")
	m.set_shader_parameter("base_y", BASE_Y)
	m.set_shader_parameter("tex_wind", _tex("tex_wind"))
	m.set_shader_parameter("tex_bog", _tex("tex_bog"))
	m.set_shader_parameter("tex_ash", _tex("tex_ash"))
	mi.material_override = m
	mi.layers = 1 | Prints.LAYER
	add_child(mi)


## The soft shadow on the table. A sea has no table under it.
func _build_contact() -> void:
	if isl.sea:
		return
	var rows := 9
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for q in rows:
		var f := float(q) / (rows - 1)
		for a in NA:
			var th := TAU * a / NA
			var rr := _outline[a] - 0.6 + f * 4.2
			verts.append(Vector3(cos(th) * rr, BASE_Y + 0.02, sin(th) * rr))
			cols.append(Color(0, 0, 0, pow(1.0 - f, 1.6)))
	for q in rows - 1:
		for a in NA:
			var a2 := (a + 1) % NA
			var qa := q * NA + a
			var qb := (q + 1) * NA + a
			var qc := (q + 1) * NA + a2
			var qd := q * NA + a2
			idx.append_array([qa, qc, qb, qa, qd, qc])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Contact"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = _shader("contact")
	mi.material_override = m
	add_child(mi)


# ------------------------------------------------------------------ bog

func _build_bog() -> void:
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	var any := false
	for j in Island.NZ:
		for i in Island.NX:
			if isl.bog[j * Island.NX + i] > 0.02:
				any = true
				lo = lo.min(Vector2(i - Island.HX, j - Island.HZ))
				hi = hi.max(Vector2(i - Island.HX, j - Island.HZ))
	if not any:
		return
	lo -= Vector2(2, 2)
	hi += Vector2(2, 2)
	var pm := PlaneMesh.new()
	pm.size = hi - lo
	pm.subdivide_width = int(pm.size.x * 2.0)
	pm.subdivide_depth = int(pm.size.y * 2.0)
	var mi := MeshInstance3D.new()
	mi.name = "Bog"
	mi.mesh = pm
	mi.position = Vector3((lo.x + hi.x) * 0.5, Island.BOG_Y, (lo.y + hi.y) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := _make_mat("bog")
	m.set_shader_parameter("tex_bog", _tex("tex_bog"))
	m.set_shader_parameter("calm", 1.0 if calm_motion else 0.0)
	mi.material_override = m
	add_child(mi)

	# a few lazy bubbles
	var r := Island.stream(isl.seed_text, "bubbles")
	var spots: Array[Vector3] = []
	for _k in 400:
		if spots.size() >= 14:
			break
		var p := Vector2(r.randf_range(lo.x, hi.x), r.randf_range(lo.y, hi.y))
		if _lerp_grid(_bogd, p.x, p.y) > 0.55 and _lerp_grid(_hf, p.x, p.y) < Island.BOG_Y - 0.25:
			spots.append(Vector3(p.x, Island.BOG_Y, p.y))
	if spots.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	sph.radial_segments = 14
	sph.rings = 8
	mm.mesh = sph
	mm.instance_count = spots.size()
	for k in spots.size():
		var sc := r.randf_range(0.13, 0.30)
		mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(sc, sc * 0.85, sc)), spots[k]))
		mm.set_instance_custom_data(k, Color(r.randf(), 0, 0, 0))
	var bi := MultiMeshInstance3D.new()
	bi.name = "Bubbles"
	bi.multimesh = mm
	bi.custom_aabb = AABB(Vector3(-24, -2, -18), Vector3(48, 6, 36))
	bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bm := ShaderMaterial.new()
	bm.shader = _shader("bubble")
	bm.set_shader_parameter("seen", _seen_tex)
	bi.material_override = bm
	add_child(bi)


# ------------------------------------------------------------------ props

func _mm_node(name: String, mesh: Mesh, xf: Array[Transform3D], custom: Array[Color], mat: Material, shadows := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for k in xf.size():
		mm.set_instance_transform(k, xf[k])
		mm.set_instance_custom_data(k, custom[k])
	var mi := MultiMeshInstance3D.new()
	mi.name = name
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(-26, -4, -20), Vector3(52, 16, 40))
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _keep_out(p: Vector2) -> bool:
	if p.distance_to(isl.nest) < 3.4 or p.distance_to(isl.goal) < 3.8:
		return true
	if isl.watcher and p.distance_to(isl.stalker) < 3.6:
		return true
	for f in isl.food:
		if p.distance_to(f) < 1.5:
			return true
	for q in isl.fossils:
		if p.distance_to(q) < 2.2:
			return true
	return false


func _build_props() -> void:
	var r := Island.stream(isl.seed_text, "props")
	var rock_meshes: Array[Mesh] = [
		_mesh("rock_a", _stand_in(1.0, 1.4)), _mesh("rock_b", _stand_in(1.0, 1.4)), _mesh("rock_c", _stand_in(1.0, 1.2))]
	var groups: Array = [[], [], []]
	var gc: Array = [[], [], []]
	for b in isl.boulders:
		var k := r.randi_range(0, 2)
		var y := _lerp_grid(_hf, b.x, b.y)
		var basis := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(b.z * r.randf_range(0.95, 1.1), b.z * r.randf_range(1.25, 1.5), b.z * r.randf_range(0.95, 1.1)))
		groups[k].append(Transform3D(basis, Vector3(b.x, y, b.y)))
		gc[k].append(Color(r.randf(), 0, 0.0, 0))
	var rock_mat := _prop_mat(Color(0.58, 0.50, 0.43), Color(0.78, 0.71, 0.62), 0.0, true, 0.78, 0.04)
	rock_mat.set_shader_parameter("rocky", 1.0)
	rock_mat.set_shader_parameter("tint_wind", Vector3(0.78, 0.98, 0.98))
	rock_mat.set_shader_parameter("tint_bog", Vector3(1.05, 0.88, 0.62))
	rock_mat.set_shader_parameter("tint_ash", Vector3(0.62, 0.50, 0.55))
	for k in 3:
		if not groups[k].is_empty():
			var xf: Array[Transform3D] = []
			var cu: Array[Color] = []
			xf.assign(groups[k])
			cu.assign(gc[k])
			_mm_node("Rocks" + str(k), rock_meshes[k], xf, cu, rock_mat)

	# plants: a light scatter that suits each biome
	var kinds := ["tuft", "reed", "pad", "horn"]
	var tf := {"tuft": [], "reed": [], "pad": [], "horn": []}
	var cf := {"tuft": [], "reed": [], "pad": [], "horn": []}
	var placed: Array[Vector2] = []
	var tries := 0
	var gn := FastNoiseLite.new()
	gn.seed = (isl.seed_text + ":groups").hash() & 0x7fffffff
	gn.frequency = 0.11
	while placed.size() < 24 and tries < 2400:
		tries += 1
		var c0 := Vector2(r.randf_range(-20.8, 20.8), r.randf_range(-15.0, 15.0))
		var n0 := isl.node_at(c0.x, c0.y)
		if isl.land[n0] == 0 or isl.coast[n0] < 1.3 or _keep_out(c0):
			continue
		var far := true
		for q in placed:
			if q.distance_to(c0) < 4.2:
				far = false
				break
		if not far:
			continue
		if gn.get_noise_2d(c0.x, c0.y) < 0.05:
			continue
		var members := r.randi_range(1, 4)
		for mi in members:
			var p := c0 if mi == 0 else c0 + Vector2(r.randf_range(-1.3, 1.3), r.randf_range(-1.3, 1.3))
			var n := isl.node_at(p.x, p.y)
			if isl.land[n] == 0 or isl.coast[n] < 1.3 or isl.rock[n] == 1 or isl.steep[n] > 1.0 or _keep_out(p):
				continue
			var kind := ""
			var bog := _lerp_grid(_bogd, p.x, p.y)
			var wv := isl.w_wind[n]
			var wb := isl.w_bog[n]
			var wa := isl.w_ash[n]
			if bog > 0.3:
				if r.randf() < 0.30:
					kind = "pad"
			elif bog > 0.02:
				continue
			elif wb > 0.25:
				kind = "reed" if r.randf() < 0.75 else ""
			elif wa > 0.28:
				kind = "horn" if r.randf() < 0.6 else ""
			elif wv > 0.28:
				kind = "tuft"
			elif r.randf() < 0.2:
				kind = "tuft"
			if kind == "":
				continue
			if mi == 0:
				placed.append(c0)
			var y := Island.BOG_Y + 0.02 if kind == "pad" else _lerp_grid(_hf, p.x, p.y)
			var sc := r.randf_range(1.5, 2.3) * (1.0 if mi == 0 else 0.7)
			if kind == "pad":
				sc = r.randf_range(1.4, 2.2)
			if isl.barrier >= 0:          # seen from close behind a small animal
				sc *= 0.42
			var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(sc, sc * r.randf_range(0.9, 1.25), sc))
			tf[kind].append(Transform3D(b, Vector3(p.x, y, p.y)))
			cf[kind].append(Color(r.randf(), 0, clampf(isl.gale[n] * 1.2, 0.0, 1.0), 0))
	var plant_defs := {
		"tuft": [Color(0.24, 0.66, 0.56), Color(0.70, 0.94, 0.78), 1.0, _stand_in(0.2, 0.7)],
		"reed": [Color(0.55, 0.60, 0.22), Color(0.92, 0.68, 0.24), 0.6, _stand_in(0.15, 1.0)],
		"pad": [Color(0.40, 0.58, 0.34), Color(0.74, 0.76, 0.42), 0.0, _stand_in(0.5, 0.1)],
		"horn": [Color(0.60, 0.18, 0.25), Color(0.90, 0.52, 0.48), 0.0, _stand_in(0.25, 0.6)],
	}
	for kd in kinds:
		if tf[kd].is_empty():
			continue
		var d: Array = plant_defs[kd]
		var xf: Array[Transform3D] = []
		var cu: Array[Color] = []
		xf.assign(tf[kd])
		cu.assign(cf[kd])
		var mat := _prop_mat(d[0], d[1], d[2], true, 0.7, 0.04)
		mat.set_shader_parameter("thin", 1.0)
		mat.set_shader_parameter("turns", 1.0)
		mat.set_shader_parameter("ducks", 1.0)
		_mm_node(kd.capitalize() + "s", _mesh(kd, d[3]), xf, cu, mat)


func _build_food() -> void:
	var xf: Array[Transform3D] = []
	var cu: Array[Color] = []
	var r := Island.stream(isl.seed_text, "berries")
	for f in isl.food:
		var a0 := r.randf() * TAU
		for k in 3:
			var a := a0 + k * TAU / 3.0
			var p := Vector2(f.x + cos(a) * 0.42, f.y + sin(a) * 0.42)
			var y := _lerp_grid(_hf, p.x, p.y)
			var sc := r.randf_range(1.5, 1.8)
			var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(sc, sc, sc))
			var t := Transform3D(b, Vector3(p.x, y - 0.03, p.y))
			xf.append(t)
			_food_base.append(t)
			cu.append(Color(r.randf(), 0, 0, 0))
	_food_left.resize(isl.food.size())
	_food_left.fill(3)
	if xf.is_empty():
		return
	var mat := _prop_mat(Color(0.88, 0.26, 0.32), Color(0.46, 0.62, 0.26), 0.0, true, 0.45, 0.025)
	mat.set_shader_parameter("turns", 0.0)
	var mi := _mm_node("Food", _mesh("berry", _stand_in(0.13, 0.26)), xf, cu, mat)
	_food_mm = mi.multimesh


func _build_nest_goal() -> void:
	var r := Island.stream(isl.seed_text, "nestgoal")
	if isl.barrier < 0:          # the leader version builds its nests to the size of the pack (WildView)
		var nest := MeshInstance3D.new()
		nest.name = "Nest"
		nest.mesh = _mesh("nest_bowl", _stand_in(1.2, 0.5))
		nest.position = Vector3(isl.nest.x, BLANK_Y, isl.nest.y)
		nest.rotation.y = r.randf() * TAU
		nest.scale = Vector3(1.35, 1.35, 1.35)
		var clay := _prop_mat(Color(0.80, 0.60, 0.44), Color(0.92, 0.80, 0.66), 0.0, false, 0.76, 0.05)
		clay.set_shader_parameter("turns", 0.0)
		nest.material_override = clay
		add_child(nest)

	# the goal: a big woven nest, the missing part in it as an egg (it stands on the flat ground like the old piece did)
	var goal := GoalView.make(goal_gene, goal_looks)
	goal.position = Vector3(isl.goal.x, BLANK_Y, isl.goal.y)
	goal.rotation.y = _view_yaw              # the drawing on the egg faces the camera
	if isl.barrier >= 0: goal.rotation.y = atan2(isl.nest.x - isl.goal.x, isl.nest.y - isl.goal.y)      # or whoever comes from the first nest
	add_child(goal)


## the goal nest from above, < 0 inside: the herd gathers round it
static func _plan(p: Vector2) -> float:
	return p.length() - GoalView.ROUND


## The two surfaces of a dashed loop: pale underlay, dark ink. `fading`: both can be faded with alpha (the fossil's line goes away).
## Returns [underlay, ink] materials.
const LINE_PALE := 0.28                       # drawn softly, like a pencil on clay
const LINE_INK := 0.62

static func dress_dashes(mesh: ArrayMesh, _fading := false) -> Array[StandardMaterial3D]:
	var under := StandardMaterial3D.new()
	under.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	under.albedo_color = Color(1.0, 0.97, 0.90, LINE_PALE)
	under.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	under.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color(0.30, 0.21, 0.17, LINE_INK)
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.render_priority = 1                      # over the underlay, which is transparent too
	mesh.surface_set_material(0, under)
	mesh.surface_set_material(1, ink)
	return [under, ink]


## A corner of the slab's top as it is drawn: ring j (0 the middle, TOP_RINGS the edge) on spoke a. Skins on the land use the same corners.
func slab_corner(j: int, a: int) -> Vector2:
	return Vector2.from_angle(TAU * a / NA) * ((_outline[a] - LIP) * j / TOP_RINGS)


## The real height of the clay at a point, whatever has been revealed (props stand on this and rise by the reveal).
func real_ground(at: Vector2) -> float:
	return _lerp_grid(_hf, at.x, at.y) if not _hf.is_empty() else BLANK_Y


## A closed loop of points (about 5 cm apart) cut into even dashes, as flat ribbons in the xz plane. Surface 0 is a wide pale
## underlay, so the dark dashes read on crimson as well as on stone; surface 1 is the ink. Shared by the piece and the fossil.
static func dashed_loop(pts: Array[Vector2], fine := 1.0) -> ArrayMesh:
	var n := pts.size()
	var cum := PackedFloat32Array()
	cum.resize(n + 1)
	for i in n:
		cum[i + 1] = cum[i] + pts[i].distance_to(pts[(i + 1) % n])
	var total := cum[n]
	var count := maxi(8, roundi(total / (0.58 * fine)))
	var period := total / count
	var dash := period * 0.58
	var mesh := ArrayMesh.new()
	# a pale underlay first, so the dark dashes read on crimson as well as on stone
	for pass_k in 2:
		var wd := (0.065 if pass_k == 1 else 0.15) * fine
		var y := 0.0 if pass_k == 1 else -0.004
		var verts := PackedVector3Array()
		var idx := PackedInt32Array()
		var seg := 0
		for d in count:
			var s0 := d * period
			var steps := maxi(2, ceili(dash / 0.07))
			var base := verts.size()
			for k in steps + 1:
				var sl := s0 + dash * float(k) / steps
				while seg < n - 1 and cum[seg + 1] < sl:
					seg += 1
				var f := clampf((sl - cum[seg]) / maxf(cum[seg + 1] - cum[seg], 0.0001), 0.0, 1.0)
				var a: Vector2 = pts[seg]
				var b: Vector2 = pts[(seg + 1) % n]
				var c := a.lerp(b, f)
				var tg := (b - a).normalized()
				var nm := Vector2(-tg.y, tg.x) * wd
				verts.append(Vector3(c.x + nm.x, y, c.y + nm.y))
				verts.append(Vector3(c.x - nm.x, y, c.y - nm.y))
			seg = maxi(seg - 3, 0)
			for k in steps:
				var q := base + k * 2
				idx.append_array([q, q + 2, q + 1, q + 1, q + 2, q + 3])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# ------------------------------------------------------------------ wind

func _build_wind() -> void:
	# only where the island has a wind dial: a gale knoll alone does not draw wind
	if isl.wind <= 0.0 or isl.barrier >= 0:          # the leader version draws its own streaks
		return
	var cells: Array[Vector3] = []
	for j in Island.NZ:
		for i in Island.NX:
			var n := j * Island.NX + i
			if isl.land[n] == 1 and isl.gale[n] > 0.3 and isl.coast[n] > 1.5 and isl.bog[n] < 0.02:
				cells.append(Vector3(i - Island.HX, j - Island.HZ, isl.gale[n]))
	if cells.size() < 6:
		return
	var r := Island.stream(isl.seed_text, "dust")
	var want := 22 + int(12.0 * isl.wind)
	var chosen: Array[Vector3] = []
	for _try in 600:
		if chosen.size() >= want:
			break
		var c: Vector3 = cells[r.randi_range(0, cells.size() - 1)]
		var ok := true
		for o in chosen:
			if Vector2(o.x - c.x, o.y - c.y).length() < 2.6:
				ok = false
				break
		if ok:
			chosen.append(c)
	var xf: Array[Transform3D] = []
	var cu: Array[Color] = []
	for c in chosen:
		xf.append(Transform3D(Basis(), Vector3(c.x, 0.0, c.y)))
		cu.append(Color(r.randf(), r.randf_range(0.10, 0.17), clampf((c.z - 0.2) / 0.5, 0.0, 1.0), r.randf_range(0.0, 1.0)))
	var seg := 24
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var half_w := 0.09
	for s in seg + 1:
		var f := float(s) / seg
		var x := (f - 0.5) * 7.0
		var wv := half_w * (0.25 + 0.75 * sin(f * PI))
		verts.append(Vector3(x, 0, -wv))
		verts.append(Vector3(x, 0, wv))
		uvs.append(Vector2(f, 0.0))
		uvs.append(Vector2(f, 1.0))
	for s in seg:
		var a := s * 2
		idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_wind_mat = _make_mat("wind")
	_wind_mat.set_shader_parameter("hf_size", Vector2(HFW, HFH))
	_wind_mat.set_shader_parameter("wind_dir", isl.wind_dir)
	var mi := _mm_node("Dust", mesh, xf, cu, _wind_mat, false)
	mi.extra_cull_margin = 14.0


# ------------------------------------------------------------------ stalker

func _build_stalker() -> void:
	_stalker = IslandStalker.new()
	_stalker.name = "Stalker"
	add_child(_stalker)
	_stalker.setup(self)


## helpers for the stalker
func make_prop_mat(base: Color, second: Color, rough := 0.7) -> ShaderMaterial:
	return _prop_mat(base, second, 0.0, false, rough, 0.05)


func make_ground_mat(shader: String) -> ShaderMaterial:
	var m := _make_mat(shader)
	m.set_shader_parameter("hf_size", Vector2(HFW, HFH))
	m.set_shader_parameter("cover", _cover_tex)
	return m


func load_mesh(name: String, fallback: Mesh) -> Mesh:
	return _mesh(name, fallback)
