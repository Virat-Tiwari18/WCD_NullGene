class_name Species
extends RefCounted
## Build -> physical stats. Pure data. The same numbers feed the sim, the five attributes and the change line.

const EYES := 1
const LEGS := 2
const SHELL := 4
const FINS := 8
const SPIKES := 16
const ANTENNAE := 32
const ALL := 63
const NAMES: Array[String] = ["eyes", "legs", "shell", "fins", "spikes", "antennae"]

var mask := 0
var shape := Vector3.ZERO                            # body form in whole steps, -2..2: x long, y tall, z wide
var size := PackedInt32Array([0, 0, 0, 0, 0, 0])     # per gene: -1 small, 0 normal, 1 large
var part := PackedFloat32Array([0, 0, 0, 0, 0, 0]) # how much of each gene it carries: 0, .8, 1 or 1.2

var vol := 1.0
var mass := 1.0
var density := 1.0
var tall := 0.6       # height the stalker and the wind see, metres
var speed := 1.0
var climb := 0.5
var sail := 0.5
var hold := 0.5
var bog_speed := 0.4  # multiplier on speed
var sink_rate := 0.0  # sink meter per second in deep bog
var vuln := 1.0
var upkeep := 1.0
var energy := 100.0
var sight := 1.4      # how far it notices food, metres
var duck := 1.0       # sail left when it gets down before a gust
var hum := 0.0        # how strongly it draws the sweep


static func make(p_mask: int, p_shape: Vector3, t: Tuning, p_size := PackedInt32Array()) -> Species:
	var s := Species.new()
	s.mask = p_mask
	s.shape = p_shape.clampf(-2.0, 2.0).round()
	if p_size.size() == 6: s.size = p_size.duplicate()
	for g in 6: s.part[g] = [t.part_small, 1.0, t.part_large][s.size[g] + 1] if p_mask & (1 << g) else 0.0
	var eyes := s.part[0]
	var legs := s.part[1]
	var shell := s.part[2]
	var fins := s.part[3]
	var spikes := s.part[4]
	var ant := s.part[5]
	var l := 1.0 + t.f_long * s.shape.x
	var h := 1.0 + t.f_tall * s.shape.y
	var w := 1.0 + t.f_wide * s.shape.z
	s.vol = l * h * w
	var skin := pow(s.vol, 0.667)
	s.mass = s.vol + t.m_shell * skin * shell + t.m_legs * legs + t.m_fins * fins + t.m_spikes * spikes + t.m_ant * ant
	s.density = s.mass / (s.vol * t.lift_body * (1.0 + t.f_wide_lift * s.shape.z) + t.lift_fins * fins)
	s.tall = 0.62 * h + 0.75 * legs
	s.sail = t.sail_body * h * l + t.sail_legs * legs + t.sail_fins * fins + t.sail_ant * ant
	s.hold = t.hold_mass * s.mass / (h * h) * (1.0 + t.f_wide_hold * s.shape.z) + t.hold_spikes * spikes
	s.speed = (t.v_base + t.v_legs * legs + t.v_fins * fins) * pow(s.mass, t.v_mass_pow)
	s.speed *= 1.0 + t.f_long_speed * s.shape.x + t.f_wide_speed * s.shape.z
	s.climb = t.climb_base * (1.0 + t.f_wide_climb * s.shape.z) + t.climb_legs * legs + t.climb_spikes * spikes
	s.bog_speed = (t.bog_v + (t.bog_v_fins - t.bog_v) * fins) * pow(t.bog_v_spikes, spikes)
	s.sink_rate = maxf(0.0, s.density - t.sink_rho) * t.sink_k
	s.vuln = 1.0 - (1.0 - t.vuln_shell) * shell
	s.upkeep = t.up_base * pow(s.vol, 0.6) + t.up_eyes * eyes + t.up_legs * legs + t.up_shell * shell + t.up_fins * fins + t.up_spikes * spikes + t.up_ant * ant
	s.energy = Tuning.E0 * pow(s.vol, t.f_store)
	s.sight = t.smell_food if eyes == 0.0 else t.see_food * eyes * (1.0 + t.f_tall_sight * s.shape.y)
	s.duck = 1.0 if ant == 0.0 else 1.0 - (1.0 - t.duck_sail) * ant
	s.hum = minf(1.0, t.hum_pull * ant)
	return s


static func count(p_mask: int) -> int:
	var n := 0
	for i in 6:
		if p_mask & (1 << i): n += 1
	return n


static func label(p_mask: int) -> String:
	if p_mask == 0: return "bare"
	var out := PackedStringArray()
	for i in 6:
		if p_mask & (1 << i): out.append(NAMES[i])
	return "+".join(out)


static func gait(p_mask: int) -> String:
	if p_mask & LEGS: return "stride"
	if p_mask & FINS: return "glide"
	if p_mask & (SPIKES | ANTENNAE): return "hop"
	return "roll"
