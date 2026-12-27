class_name Build
extends RefCounted
## What the player moulded: which parts, how big each is, and the form of the body in whole steps.
## The view keeps the free clay form; the sim and the save only ever see this.

const STEPS := 2 # form runs from -STEPS to STEPS

var mask := 0
var size := PackedInt32Array([0, 0, 0, 0, 0, 0]) # -1 small, 0 normal, 1 large, per gene
var form := Vector3i.ZERO                         # x long, y tall, z wide


static func of(p_mask: int, p_form := Vector3i.ZERO, p_size := PackedInt32Array()) -> Build:
	var b := Build.new()
	b.mask = p_mask
	b.form = p_form.clampi(-STEPS, STEPS)
	if p_size.size() == 6: b.size = p_size.duplicate()
	for g in 6:
		if p_mask & (1 << g) == 0: b.size[g] = 0
	return b


func copy() -> Build:
	return Build.of(mask, form, size)


func species(t: Tuning) -> Species:
	return Species.make(mask, Vector3(form), t, size)


## Clay used. Parts by size, and one for every step the body is away from the plain ball.
func clay() -> int:
	var n := absi(form.x) + absi(form.y) + absi(form.z)
	for g in 6:
		if mask & (1 << g): n += Tuning.CLAY[g] + size[g]
	return n


## Text form for saves and digests, like "35 0+0-00 1,0,-2".
func key() -> String:
	var s := ""
	for g in 6: s += "-0+"[size[g] + 1]
	return "%d %s %d,%d,%d" % [mask, s, form.x, form.y, form.z]


static func from_key(text: String) -> Build:
	var p := text.split(" ")
	if p.size() != 3 or p[1].length() != 6: return Build.new()
	var sz := PackedInt32Array()
	for g in 6: sz.append(maxi("-0+".find(p[1][g]), 0) - 1)
	var f := p[2].split_floats(",")
	if f.size() != 3: return Build.new()
	return Build.of(int(p[0]) & 63, Vector3i(int(f[0]), int(f[1]), int(f[2])), sz)
