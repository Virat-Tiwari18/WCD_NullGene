class_name Gait
extends RefCounted
## Four ways of getting about, as plain functions of distance walked. No nodes, no state but the phase.
## Forward is -Z. `phase` counts whole cycles; add speed * dt / cycle() to it every frame.

const DUTY := 0.62 # share of a step with the foot on the ground


## Metres travelled per cycle. Feet never slide because the stance foot moves back exactly this fast.
static func cycle(kind: String, reach: float) -> float:
	match kind:
		"stride": return reach / DUTY
		"hop": return 0.80
		"glide": return 0.95
	return 1.0


## How far a foot swings, from how high the hips are and how far apart front and back feet stand.
static func reach_of(hip_height: float, gap: float) -> float:
	return clampf(0.55 * hip_height + 0.12, 0.22, minf(0.80, maxf(0.30, gap * 0.9)))


## Which part of the cycle each foot is in. Feet come as (x, z) rest places; diagonal pairs go together,
## and it still works for two legs, or for legs dragged anywhere.
static func offsets(feet: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for f in feet:
		var ahead := 0
		for g in feet: if signf(g.x) == signf(f.x) and g.y < f.y - 0.01: ahead += 1
		out.append(fposmod((0.0 if f.x < 0.0 else 0.5) + 0.5 * ahead + 0.06 * ahead, 1.0))
	return out


## Where one foot is, relative to its rest place: xyz offset, w = pitch of the foot.
static func foot(phase: float, offset: float, reach: float, lift: float) -> Vector4:
	var u := fposmod(phase + offset, 1.0)
	if u < DUTY: return Vector4(0.0, 0.0, lerpf(-0.5, 0.5, u / DUTY) * reach, 0.0)
	var w := (u - DUTY) / (1.0 - DUTY)
	var e := w * w * (3.0 - 2.0 * w)
	return Vector4(0.0, sin(PI * w) * lift, lerpf(0.5, -0.5, e) * reach, -0.55 * sin(TAU * w))


## How the body rides: offset, turn (pitch, yaw, roll) and scale. `size` is the body's height, `on` fades it in, 0..1.
static func body(kind: String, phase: float, size: float, on: float) -> Array[Vector3]:
	var move := Vector3.ZERO
	var turn := Vector3.ZERO
	var scale := Vector3.ONE
	match kind:
		"stride":
			move = Vector3(0.0, 0.035 * cos(phase * TAU * 2.0) * size, 0.0)
			turn = Vector3(0.03 * sin(phase * TAU * 2.0), 0.07 * sin(phase * TAU), 0.06 * sin(phase * TAU))
			scale.y = 1.0 + 0.025 * cos(phase * TAU * 2.0 + 0.6)
		"hop":
			var w := fposmod(phase, 1.0)
			if w < 0.28:
				var s := sin(PI * w / 0.28)
				scale = Vector3(1.0 + 0.12 * s, 1.0 - 0.24 * s, 1.0 + 0.12 * s)
				move.z = w * 0.80 # stays put while it gathers itself
			else:
				var a := (w - 0.28) / 0.72
				move = Vector3(0.0, 0.34 * 4.0 * a * (1.0 - a) * size, (w - a) * 0.80)
				scale = Vector3(1.0 - 0.05 * sin(PI * a), 1.0 + 0.12 * sin(PI * a), 1.0 - 0.05 * sin(PI * a))
				turn.x = 0.22 * cos(PI * a)
		"glide":
			move.y = 0.03 * sin(phase * TAU)
			turn = Vector3(0.05 * sin(phase * TAU + 1.0), 0.05 * sin(phase * TAU), 0.10 * sin(phase * TAU))
			scale = Vector3(1.0 + 0.03 * sin(phase * TAU * 2.0), 1.0, 1.0 - 0.03 * sin(phase * TAU * 2.0))
	return [move * on, turn * on, Vector3.ONE.lerp(scale, on)]


## Fin beat in radians for the fin on `side` (-1 or 1). Rows in turn when gliding, trembles in wind otherwise.
static func fin(kind: String, phase: float, side: float, time: float, wind: float) -> float:
	var idle := 0.05 * sin(time * 1.7 + side) + 0.22 * wind * sin(time * 17.0 + side * 2.0)
	return idle + (0.55 * sin(phase * TAU + (0.4 if side > 0.0 else 0.0)) if kind == "glide" else 0.10 * sin(phase * TAU * 2.0))
