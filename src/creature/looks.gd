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
var pattern := 0                        # 0 plain, 1 spots, 2 stripes, 3 pale belly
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
	l.pattern = r.randi() % 4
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
	return d


## Every place, bump and part shape exactly as it is now (for undo), and back again.
func keep() -> Dictionary:
	var d := {}
	for k in PLACE_KEYS:
		d[k] = get(k)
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
