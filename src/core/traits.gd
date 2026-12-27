class_name Traits
extends RefCounted
## The five attributes and the one line about a change. Both are read straight off the Species the sim uses.

const NAMES: Array[String] = ["speed", "grip", "float", "toughness", "senses"]

## stat, words when it goes up, words when it goes down, how much change is worth a word (as a share), is up good
const WORDS: Array = [
	["speed", "faster", "slower", 0.015, true],
	["wind", "catches more wind", "catches less wind", 0.03, false],
	["sink", "sinks faster", "floats better", 0.05, false],
	["wade", "faster in bog", "slower in bog", 0.12, true],
	["climb", "climbs steeper", "climbs less", 0.05, true],
	["vuln", "easier to hurt", "harder to hurt", 0.05, false],
	["sight", "sees further", "sees less", 0.05, true],
	["wary", "feels gusts coming", "feels no gusts", 0.10, true],
	["shine", "easier for the stalker to spot", "harder for the stalker to spot", 0.05, false],
	["last", "lasts longer on a meal", "hungrier", 0.03, true],
]


static func stats(s: Species, t: Tuning) -> Dictionary:
	return {
		"speed": s.speed,
		"wind": t.wind_k * s.sail / s.hold,
		"sink": 0.05 + s.sink_rate,
		"wade": s.bog_speed,
		"climb": s.climb,
		"vuln": s.vuln,
		"sight": s.sight,
		"wary": 1.0 + s.part[5],
		"shine": 1.0 + 2.0 * s.part[0] + s.part[5],
		"last": s.energy / s.upkeep,
	}


## The stats this island has nothing to say about (a Campaign row, loose rows too): no stalker, no bog, no wind.
static func absent(row: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if not bool(row.get("watcher", false)): out.append("shine")
	if float(row.get("water", 0.0)) <= 0.0: out.append_array(["sink", "wade"])
	if float(row.get("wind", 0.0)) <= 0.0: out.append_array(["wind", "wary"])
	return out


## 0 to 5 for each of NAMES, in whole pips.
static func pips(s: Species, t: Tuning) -> PackedInt32Array:
	var q := stats(s, t)
	var out := PackedInt32Array()
	for v: float in [
		remap(q.speed, 0.85, 1.85, 0.5, 5.0),
		remap(q.wind, 1.6, 0.35, 0.5, 5.0),
		remap(q.sink, 0.70, 0.05, 0.0, 4.0) + (1.0 if q.wade > 1.0 else 0.0),
		remap(q.vuln, 1.0, 0.25, 1.0, 5.0),
		s.part[0] * 2.4 + s.part[5] * 2.0 + (s.sight / t.see_food - 1.0 if s.part[0] > 0.0 else 0.0),
	]: out.append(clampi(roundi(v), 0, 5))
	return out


## What changes from a to b: the biggest gain, the biggest loss, then what else matters. "faster, catches more wind".
## Empty when nothing is worth a word. Stats whose key is in `skip` are not said.
static func change(a: Species, b: Species, t: Tuning, most := 3, skip: Array[String] = []) -> String:
	var p := stats(a, t)
	var q := stats(b, t)
	var gains := []
	var losses := []
	for w in WORDS:
		if skip.has(w[0]): continue
		var up: bool = q[w[0]] > p[w[0]]
		var share: float = maxf(q[w[0]] / p[w[0]], p[w[0]] / q[w[0]]) - 1.0
		if share < float(w[3]): continue
		(gains if up == w[4] else losses).append([share / float(w[3]), w[1] if up else w[2]])
	for l in [gains, losses]: l.sort_custom(func(x, y): return x[0] > y[0])
	var out := PackedStringArray()
	if gains: out.append(gains.pop_front()[1])
	if losses: out.append(losses.pop_front()[1])
	var rest := gains + losses
	rest.sort_custom(func(x, y): return x[0] > y[0])
	while out.size() < most and rest and rest[0][0] > 2.0: out.append(rest.pop_front()[1])
	return ", ".join(out)
