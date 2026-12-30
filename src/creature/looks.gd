class_name Looks
extends RefCounted
## What a species looks like, rolled from its seed. Nothing here touches the sim.
## Places on the body are unit directions for BodyField.skin(), given for the right side; the left is mirrored.

const COLOURS: Array[Color] = [Color("2ba39b"), Color("f2664b"), Color("f5b921"), Color("a77be8"), Color("8db283"), Color("5a9bd8"), Color("ee8094"), Color("e08a2e")]
const SHAPES := {
	"eyes": ["ball", "stalk", "sleepy"], "legs": ["bell", "toes", "frog"], "shell": ["dome", "bands", "plates", "snail"],
	"fins": ["fan", "paddle", "wing"], "spikes": ["thorn", "knob", "plate"], "antennae": ["bob", "curl", "leaf"],
}
const STARTS := ["bo", "mu", "pi", "lo", "ga", "tu", "wo", "ze", "da", "mo", "hu", "ro"]
const ENDS := ["bble", "dlo", "ffin", "lbo", "moo", "nkle", "rro", "ttle", "wump", "lly", "mbo", "zzle"]

var seed_text := ""
var name := ""
var base := COLOURS[0]
var second := COLOURS[1]
var pattern := 0                        # 0 plain, 1 spots, 2 stripes, 3 pale belly; the old skins: 4 rings, 5 cracks, 6 dipped, 7 zigzag, 8 swirls
var own_pattern := 0                    # the one the seed rolled
var phase := Vector3.ZERO
var shape := PackedInt32Array([0, 0, 0, 0, 0, 0]) # index into SHAPES per gene
var eye := Vector3(0.36, 0.56, -0.75)
var eye_size := 1.0
var lid := 0.2                          # 0 wide awake, .7 sleepy, 2.3 shut
var frown := 0.0
var hip_front := Vector3(0.62, -0.62, -0.48)
var hip_back := Vector3(0.62, -0.62, 0.50)
var leg_long := 1.0
var leg_thick := 1.0
var knee_out := 0.12
var fin := Vector3(1.0, 0.02, 0.05)
var fin_droop := -0.5
var antenna := Vector3(0.42, 0.88, -0.22)
var shell_axis := Vector3(0.0, 0.85, 0.52)
var shell_reach := 1.25
var bumps: Array[Dictionary] = []       # pulled-out pieces of clay, looks only: {n: unit direction on the right side, out: metres, r: radius, lean: Vector2}
var part_long := PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0, 1.0])   # per gene: longer or shorter by hand
var part_wide := PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0, 1.0])   # per gene: thicker or thinner by hand
var root_base := COLOURS[0]             # the colours the seed rolled, before any tone
var root_second := COLOURS[1]
var tone := Vector3.ZERO                # inherited shift of both colours from the seed's: hue, saturation, value (see TONE_MAX)
var fur := 0.0                          # 1 for the one species in three that has its clay combed into fur


static func roll(text: String, unlocked: Dictionary = {}) -> Looks:
	var r := RandomNumberGenerator.new()
	r.seed = (text + ":looks").hash()
	var l := Looks.new()
	l.seed_text = text
	l.name = (STARTS[r.randi() % STARTS.size()] + ENDS[r.randi() % ENDS.size()]).capitalize()
	var c := r.randi() % COLOURS.size()
	l.base = COLOURS[c]
	l.base.h = fposmod(l.base.h + r.randf_range(-0.015, 0.015), 1.0)
	l.second = l.base.lightened(0.28) if r.randf() < 0.5 else l.base.lerp(COLOURS[(c + r.randi_range(1, 7)) % COLOURS.size()], 0.75)
	l.root_base = l.base
	l.root_second = l.second
	l.pattern = r.randi() % 4
	l.own_pattern = l.pattern
	l.phase = Vector3(r.randf(), r.randf(), r.randf()) * TAU
	var keys := SHAPES.keys()
	for g in 6:
		var have: Array = unlocked.get(keys[g], [0, 1])
		l.shape[g] = have[r.randi() % have.size()]
	l.eye = Vector3(r.randf_range(0.30, 0.46), r.randf_range(0.38, 0.68), -0.75).normalized()
	l.eye_size = r.randf_range(0.80, 1.12)
	l.lid = r.randf_range(0.05, 0.6)
	l.frown = r.randf_range(-0.3, 0.12)
	l.hip_front = Vector3(0.62, -0.62, r.randf_range(-0.55, -0.40)).normalized()
	l.hip_back = Vector3(0.62, -0.62, r.randf_range(0.40, 0.58)).normalized()
	l.leg_long = r.randf_range(0.75, 1.35)
	l.leg_thick = r.randf_range(0.85, 1.20)
	l.knee_out = r.randf_range(0.0, 0.28)
	l.fin = Vector3(1.0, r.randf_range(-0.15, 0.25), r.randf_range(-0.05, 0.2)).normalized()
	l.fin_droop = r.randf_range(-1.0, 0.3)
	l.antenna = Vector3(r.randf_range(0.28, 0.46), 0.88, r.randf_range(-0.45, -0.05)).normalized()
	l.shell_axis = Vector3(0.0, r.randf_range(0.6, 1.0), r.randf_range(0.2, 0.8)).normalized()
	l.shell_reach = r.randf_range(1.10, 1.35)
	l.fur = 1.0 if absi((text + ":fur").hash()) % 3 == 0 else 0.0          # its own roll, so older seeds keep their looks
	return l


## The file in assets/models/parts/ for a gene, or "" when it is made in the shader (shell) or has no end piece.
func part_file(gene: int) -> String:
	var s: String = SHAPES.values()[gene][shape[gene]]
	match gene:
		0: return "" if s == "stalk" else "lid_plain"
		1: return "foot_" + s
		3: return "fin_" + s
		4: return "spike_" + s
		5: return "tip_" + s
	return ""


## Where the player put the parts: the only looks they can change by hand. Plain arrays, so a save can hold it.
const PLACE_KEYS := ["eye", "hip_front", "hip_back", "fin", "antenna", "shell_axis"]


## Pulled-out clay (see `bumps`) and the hand-shaped parts. Looks only: no clay, no attribute.
const PATTERNS := 9
const MAX_BUMPS := 6
const BUMP_OUT_MAX := 0.50              # metres the tip stands off the skin
const BUMP_OUT_MIN := 0.03              # below this a bump is pushed back in and gone
const BUMP_R_MIN := 0.09
const BUMP_R_MAX := 0.30
const LEAN_MAX := 0.58                  # tan of 30 degrees
const PART_MIN := 0.6
const PART_MAX := 1.6


func places() -> Dictionary:
	var d := {}
	for k in PLACE_KEYS:
		var v: Vector3 = get(k)
		d[k] = [v.x, v.y, v.z]
	d["shape"] = Array(shape)
	var bl: Array = []
	for b in bumps:
		var n: Vector3 = b.n
		var l: Vector2 = b.lean
		bl.append([n.x, n.y, n.z, float(b.out), float(b.r), l.x, l.y])
	d["bumps"] = bl
	d["long"] = Array(part_long)
	d["wide"] = Array(part_wide)
	d["tone"] = [tone.x, tone.y, tone.z]
	d["skin"] = pattern
	return d


## Every place, bump and part shape exactly as it is now (for undo), and back again.
func keep() -> Dictionary:
	var d := {}
	for k in PLACE_KEYS:
		d[k] = get(k)
	d["tone"] = tone
	d["skin"] = pattern
	d["shape"] = shape.duplicate()
	d["bumps"] = bumps.duplicate(true)
	d["long"] = part_long.duplicate()
	d["wide"] = part_wide.duplicate()
	return d


func put_back(d: Dictionary) -> void:
	for k in PLACE_KEYS:
		set(k, d[k])
	shape = (d.shape as PackedInt32Array).duplicate()
	bumps.assign((d.bumps as Array).duplicate(true))
	part_long = (d.long as PackedFloat32Array).duplicate()
	part_wide = (d.wide as PackedFloat32Array).duplicate()
	set_tone(d.get("tone", Vector3.ZERO))
	pattern = int(d.get("skin", own_pattern))


func apply_places(d: Dictionary) -> void:
	for k in PLACE_KEYS:
		if d.has(k) and d[k] is Array and (d[k] as Array).size() == 3:
			var a: Array = d[k]
			var v := Vector3(float(a[0]), float(a[1]), float(a[2]))
			if v.is_finite() and v.length() > 0.1:
				set(k, v.normalized())
	_apply_shape(d.get("shape", null))
	_apply_bumps(d.get("bumps", null))
	part_long = _apply_scales(d.get("long", null))
	part_wide = _apply_scales(d.get("wide", null))
	var k: Variant = d.get("skin", null)
	if (k is int or k is float) and is_finite(float(k)) and int(k) >= 0 and int(k) < PATTERNS:
		pattern = int(k)
	var t: Variant = d.get("tone", null)
	if t is Array and (t as Array).size() == 3:
		var ok := true
		for x in t:
			if not (x is int or x is float) or not is_finite(float(x)):
				ok = false
		if ok:
			set_tone(Vector3(float(t[0]), float(t[1]), float(t[2])))


## One bump made safe: a direction on the right side (snapped to the middle line when it is close), out, radius and lean inside their limits.
## An empty dictionary when it is no use.
static func clean_bump(n: Vector3, out: float, r: float, lean: Vector2) -> Dictionary:
	if not n.is_finite() or n.length() < 0.1 or not is_finite(out) or not is_finite(r) or not lean.is_finite():
		return {}
	var q := n.normalized()
	q.x = absf(q.x)
	if q.x < 0.10:
		q.x = 0.0
	q = q.normalized()
	if lean.length() > LEAN_MAX:
		lean = lean.normalized() * LEAN_MAX
	return {"n": q, "out": clampf(out, 0.0, BUMP_OUT_MAX), "r": clampf(r, BUMP_R_MIN, BUMP_R_MAX), "lean": lean}


func _apply_bumps(v: Variant) -> void:
	bumps = []
	if not (v is Array) or (v as Array).size() > MAX_BUMPS:
		return
	for e in v:
		if not (e is Array) or (e as Array).size() != 7:
			continue
		var ok := true
		for x in e:
			if not (x is int or x is float) or not is_finite(float(x)):
				ok = false
		if not ok:
			continue
		var b := clean_bump(Vector3(float(e[0]), float(e[1]), float(e[2])), float(e[3]), float(e[4]), Vector2(float(e[5]), float(e[6])))
		if not b.is_empty():
			bumps.append(b)


## Six numbers (longer, thicker) or the defaults.
static func _apply_scales(v: Variant) -> PackedFloat32Array:
	var out := PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
	if not (v is Array) or (v as Array).size() != 6:
		return out
	for x in v:
		if not (x is int or x is float) or not is_finite(float(x)):
			return out
	for g in 6:
		out[g] = clampf(float(v[g]), PART_MIN, PART_MAX)
	return out


## The shape of each part as chosen in the creator (a fossil gives the third). Anything but six numbers is ignored.
func _apply_shape(v: Variant) -> void:
	if not (v is Array) or (v as Array).size() != 6:
		return
	for x in v:
		if not (x is int or x is float) or not is_finite(float(x)):
			return
	var sizes := SHAPES.values()
	for g in 6:
		shape[g] = clampi(int(v[g]), 0, mini(Fossils.SHAPE, (sizes[g] as Array).size() - 1))

# ----------------------------------------------------------------------------------------------- generations
# The herd varies a little, looks only: nothing here touches the Sim, the Build, the clay or the form step.

const TONE_MAX := Vector3(0.25, 0.20, 0.16)    # most a colour may drift from the seed's, hue / saturation / value
const TONE_STEP := Vector3(0.05, 0.07, 0.06)   # most one hatchling differs from its parent
const TONE_FLOOR_S := 0.20                     # never greyer than this (or than the seed's own, when that was paler)
const TONE_FLOOR_V := 0.40                     # never darker than this (or than the seed's own)
const PART_STEP := 0.18
const BALL_R_STEP := 0.11
const BALL_POS_STEP := 0.08
const BUMP_NEW_OUT := Vector2(0.10, 0.26)
const BUMP_NEW_R := Vector2(0.09, 0.16)


## The colour `c` moved by tone `t` (hue, saturation, value), kept clear of grey and black.
static func toned(c: Color, t: Vector3) -> Color:
	if t == Vector3.ZERO:
		return c
	var s := clampf(c.s + t.y, minf(c.s, TONE_FLOOR_S), 1.0)
	var v := clampf(c.v + t.z, minf(c.v, TONE_FLOOR_V), 1.0)
	return Color.from_hsv(fposmod(c.h + t.x, 1.0), s, v, c.a)


## The colour an old skin is drawn in: the second one, or a pale cream of the first when the two are too close for a marking to show.
static func mark(first: Color, other: Color) -> Color:
	var d := Vector3(first.r - other.r, first.g - other.g, first.b - other.b).length()
	return other if d > 0.27 else first.lerp(Color("fff6e6"), 0.62)


## Both colours at the seed's, moved by `t` (clamped to TONE_MAX).
func set_tone(t: Vector3) -> void:
	if not t.is_finite():
		t = Vector3.ZERO
	tone = Vector3(clampf(t.x, -TONE_MAX.x, TONE_MAX.x), clampf(t.y, -TONE_MAX.y, TONE_MAX.y), clampf(t.z, -TONE_MAX.z, TONE_MAX.z))
	base = toned(root_base, tone)
	second = toned(root_second, tone)


## An exact copy: the same seed, every place, bump, part shape and tone.
func copy() -> Looks:
	var l := Looks.roll(seed_text)
	l.put_back(keep())
	return l


## 0.35..1 of a step, either way: a hatchling is never "a little different by nothing".
static func _spread(r: RandomNumberGenerator) -> float:
	var m := 0.35 + 0.65 * r.randf()
	return m if r.randf() < 0.5 else -m


## Hatchling i of the herd of generation `text` (the species seed and the generation): a copy of this one, changed a little. Hatchling 0 is this one exactly.
## `mask` is what the species wears; only those parts get another length or thickness. Same text and i always give the same look.
func vary(text: String, i: int, mask := 63) -> Looks:
	var l := copy()
	if i <= 0:
		return l
	var r := RandomNumberGenerator.new()
	r.seed = ("%s:vary:%d" % [text, i]).hash()
	l.set_tone(tone + Vector3(_spread(r) * TONE_STEP.x, _spread(r) * TONE_STEP.y, _spread(r) * TONE_STEP.z))
	for g in 6:
		var dl := _spread(r)
		var dw := _spread(r)
		if mask & (1 << g) != 0:
			l.part_long[g] = clampf(l.part_long[g] * (1.0 + PART_STEP * dl), PART_MIN, PART_MAX)
			l.part_wide[g] = clampf(l.part_wide[g] * (1.0 + PART_STEP * dw), PART_MIN, PART_MAX)
	var lose := r.randf() < 0.125
	var change := r.randf() < 0.34
	var grow := r.randf() < 0.34
	var which := r.randi()
	var d_out := _spread(r)
	var d_r := _spread(r)
	if lose and not l.bumps.is_empty():
		var smallest := 0
		for k in l.bumps.size():
			if float(l.bumps[k].out) < float(l.bumps[smallest].out):
				smallest = k
		l.bumps.remove_at(smallest)
	if change and not l.bumps.is_empty():
		var b: Dictionary = l.bumps[which % l.bumps.size()]
		var nb := clean_bump(b.n, maxf(float(b.out) * (1.0 + 0.3 * d_out), 0.05), float(b.r) * (1.0 + 0.3 * d_r), b.lean)
		if not nb.is_empty():
			l.bumps[which % l.bumps.size()] = nb
	if grow and l.bumps.size() < MAX_BUMPS:
		var nb := l._new_bump(r, mask)
		if not nb.is_empty():
			l.bumps.append(nb)
	return l


## A small new bump somewhere on the right side that is clear of the eyes, the hips, the other parts, the other bumps and the belly. {} if no place was found.
func _new_bump(r: RandomNumberGenerator, mask: int) -> Dictionary:
	var out := r.randf_range(BUMP_NEW_OUT.x, BUMP_NEW_OUT.y)
	var rad := r.randf_range(BUMP_NEW_R.x, BUMP_NEW_R.y)
	var lean := Vector2(r.randf_range(-0.2, 0.2), r.randf_range(-0.2, 0.2))
	var avoid: Array[Vector3] = [eye, hip_front, hip_back]
	if mask & Species.FINS != 0:
		avoid.append(fin)
	if mask & Species.ANTENNAE != 0:
		avoid.append(antenna)
	for _try in 24:
		var v := Vector3(r.randf(), r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0))
		if v.length() < 0.3:
			continue
		var n := v.normalized()
		if n.y < -0.5:
			continue
		var clear := true
		for a in avoid:
			if n.angle_to(a) < 0.5:
				clear = false
		for b in bumps:
			if n.angle_to(b.n) < 0.45:
				clear = false
		if mask & Species.SHELL != 0 and n.dot(shell_axis) > cos(shell_reach):
			clear = false
		if clear:
			return clean_bump(n, out, rad, lean)
	return {}


## The 16 floats of hatchling i's body: the parent's moulded balls changed a little (radius by BALL_R_STEP, places by BALL_POS_STEP), then squeezed until the body measures
## exactly `form`, so its clay, cost and attributes stay what they are. Hatchling 0, and any that cannot be fitted, get the parent's balls as they are.
static func vary_balls(text: String, i: int, balls: Array, form: Vector3i) -> Array:
	if i <= 0:
		return balls
	var work: Array = []
	if balls.size() == 16:
		for k in 4:
			work.append(Vector4(balls[k * 4], balls[k * 4 + 1], balls[k * 4 + 2], balls[k * 4 + 3]))
	else:
		for b in BodyField.REST:
			work.append(b)
		var f := BodyField.new()
		if f.measure(form) != form:
			return balls                 # the resting lump is not what this form means: leave the body alone
	var r := RandomNumberGenerator.new()
	r.seed = ("%s:balls:%d" % [text, i]).hash()
	for k in 4:
		var b: Vector4 = work[k]
		var dr := _spread(r)
		var dx := _spread(r)
		var dy := _spread(r)
		b.z *= 1.0 + BALL_R_STEP * dr
		b.x += BALL_POS_STEP * dx
		b.y += BALL_POS_STEP * dy
		work[k] = b
	var fitted := Creator.fit_form(work, form)
	if fitted.size() != 4:
		return balls
	var out: Array = []
	for v: Vector4 in fitted:
		out.append_array([v.x, v.y, v.z, v.w])
	return out
