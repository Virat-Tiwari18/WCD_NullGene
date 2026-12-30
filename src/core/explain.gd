class_name Explain
extends RefCounted
## Why they died and what an absence saved them from, measured by running the same herd again with one part changed.
## Seven runs, about 0.15 s on a worker thread. Nothing here is guessed from the genome.

## Parts that feed each cause, biggest share of the stat first (sail, weight, upkeep in Tuning).
## Used to choose between equals, and when no single change would have helped.
const USUAL := {
	RunRecord.Cause.EDGE: [Species.LEGS, Species.FINS],
	RunRecord.Cause.KNOCKS: [Species.LEGS, Species.FINS],
	RunRecord.Cause.BOG: [Species.SHELL, Species.SPIKES, Species.LEGS],
	RunRecord.Cause.GAZE: [Species.EYES, Species.ANTENNAE],
	RunRecord.Cause.HUNGER: [Species.SPIKES, Species.LEGS, Species.SHELL, Species.EYES, Species.FINS, Species.ANTENNAE],
}

var home := 0
var cause := 0                 # what killed most
var culprit := {}              # Cause -> gene bit that doomed them, 0 = nothing they wore
var culprit_home := {}         # Cause -> how many get home without it
var lacking := 0               # gene bit whose absence doomed them, when no part did
var lacking_home := 0
var saved_by := 0              # absent gene that would have cost the most
var saved_home := 0            # how many get home if it is put on
var saved_from := 0            # what would have killed them


## among: parts worth naming as "saved by". Pass the island's starter mask, so it is always a part the player took off.
static func make(isl: Island, rec: RunRecord, t: Tuning, among := 63) -> Explain:
	var x := Explain.new()
	x.home = rec.home
	x.cause = rec.main_cause()
	var mask := rec.mask
	var alt: Array[RunRecord] = []
	for g in 6:
		alt.append(_again(isl, rec, g, t))
	for c in range(1, 6):
		if rec.deaths[c] == 0: continue
		var best := 0
		var score := 0.0
		for g in 6:
			var bit := 1 << g
			if mask & bit == 0: continue
			var usual: Array = USUAL[c]
			var fewer := float(rec.deaths[c] - alt[g].deaths[c])
			var s := fewer + 1.5 * maxf(0.0, alt[g].home - rec.home)
			if fewer <= 0.0 or alt[g].home <= rec.home: continue # dying of something else instead does not count
			if usual.has(bit): s += 2.0 - 0.2 * usual.find(bit)
			if s > score:
				score = s
				best = bit
		if best == 0 or score < 3.0:
			# no single part decides it: name the worn part that adds most to it
			best = 0
			for bit in USUAL[c]:
				if mask & int(bit):
					best = bit
					break
		x.culprit[c] = best
		x.culprit_home[c] = alt[_index(best)].home if best else 0
	if x.cause and x.culprit.get(x.cause, 0) == 0:
		for g in 6:
			if mask & (1 << g) == 0 and alt[g].home > maxi(x.lacking_home, rec.home + 1):
				x.lacking = 1 << g
				x.lacking_home = alt[g].home
	var worst := 1
	for g in 6:
		if mask & (1 << g) or among & (1 << g) == 0: continue
		var lost := rec.home - alt[g].home
		if lost > worst:
			worst = lost
			x.saved_by = 1 << g
			x.saved_home = alt[g].home
			var more := 0
			for c in range(1, 6):
				if alt[g].deaths[c] - rec.deaths[c] > more:
					more = alt[g].deaths[c] - rec.deaths[c]
					x.saved_from = c
	return x


## The same herd, the same beats and the same orders, with one gene put on (normal size) or taken off.
static func _again(isl: Island, rec: RunRecord, gene: int, t: Tuning) -> RunRecord:
	var size := rec.size.duplicate()
	size[gene] = 0
	return Sim.run(isl, Species.make(rec.mask ^ (1 << gene), rec.shape, t, size), t, false, rec.target, rec.whistle_tick, rec.whistle_to,
		rec.live.same_for_other() if rec.live else null)


static func _index(bit: int) -> int:
	for g in 6:
		if bit == 1 << g: return g
	return -1
