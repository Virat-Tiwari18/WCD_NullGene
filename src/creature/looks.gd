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


func places() -> Dictionary:
	var d := {}
	for k in PLACE_KEYS:
		var v: Vector3 = get(k)
		d[k] = [v.x, v.y, v.z]
	d["shape"] = Array(shape)
	return d


func apply_places(d: Dictionary) -> void:
	for k in PLACE_KEYS:
		if d.has(k) and d[k] is Array and (d[k] as Array).size() == 3:
			var a: Array = d[k]
			var v := Vector3(float(a[0]), float(a[1]), float(a[2]))
			if v.is_finite() and v.length() > 0.1:
				set(k, v.normalized())
	_apply_shape(d.get("shape", null))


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
