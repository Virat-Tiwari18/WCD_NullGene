class_name ResultText
extends RefCounted
## The two short lines after a run. Everything said here is read off the record and the Explain numbers.

const WORDS: Array[String] = ["none", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen"]
const THEIR: Array[String] = ["Their eyes", "Their legs", "Their shell", "Their fins", "Their spikes", "Their antennae"]
const NEEDED: Array[String] = ["eyes", "legs", "a shell", "fins", "spikes", "antennae"]
const WITHOUT: Array[String] = ["eyes", "legs", "a shell", "fins", "spikes", "antennae"]


static func word(n: int) -> String:
	return WORDS[clampi(n, 0, 14)]


static func cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


static func gene_index(bit: int) -> int:
	for g in 6:
		if bit == 1 << g:
			return g
	return -1


## [line 1, line 2]. `dug` is the island whose fossil was dug up in this run, or -1.
static func lines(rec: RunRecord, why: Explain, dug := -1) -> Array[String]:
	var out: Array[String] = []
	var c := rec.main_cause()
	var n := rec.deaths[c] if c > 0 else 0
	var win := rec.home >= Campaign.HEAVY
	if rec.rest > 0 and not win:
		# they were called to a place and wait there: that is not "none of them made it"
		out.append("%s %s waiting where you called them." % [cap(word(rec.rest)), "is" if rec.rest == 1 else "are"])
	elif rec.deaths[1] + rec.deaths[2] + rec.deaths[3] + rec.deaths[4] + rec.deaths[5] == 0 and rec.home >= Tuning.HERD:
		out.append("All fourteen made it.")
	elif c == 0:
		out.append("%s of %s made it." % [cap(word(rec.home)), word(Tuning.HERD)] if rec.home > 0 else "None of them made it.")
	else:
		var g := gene_index(int(why.culprit.get(c, 0)))
		var part := THEIR[g] if g >= 0 else ""
		var lack := gene_index(why.lacking)
		var first := ""
		var second := ""
		var have := part != ""
		var need := ""
		if not have and lack >= 0:
			need = "They needed %s." % NEEDED[lack]
		match c:
			RunRecord.Cause.EDGE:
				first = "The wind took %s." % word(n)
				second = "%s caught it." % part if have else need
			RunRecord.Cause.KNOCKS:
				first = "%s %s knocked about until %s broke." % [cap(word(n)), "was" if n == 1 else "were", "it" if n == 1 else "they"]
				second = "%s caught the wind." % part if have else need
			RunRecord.Cause.BOG:
				if have and g != 0 and g != 3 and g != 5:
					first = "%s sank." % cap(word(n))
					second = "%s %s them down." % [part, "weighed"]
				else:
					first = "%s sank in the bog." % cap(word(n))
					second = need
			RunRecord.Cause.GAZE:
				first = "The stalker saw %s." % word(n)
				second = "%s gave them away." % part if have else need
			RunRecord.Cause.HUNGER:
				first = "%s starved." % cap(word(n))
				second = "%s cost more than they found." % part if have else need
		out.append((first + " " + second).strip_edges())
	var sb := gene_index(why.saved_by)
	if dug >= 0 and not win:
		out.append(Fossils.line(dug))
	elif sb >= 0:
		out.append("Without %s, %s more got home than would have." % [WITHOUT[sb], word(rec.home - why.saved_home)])
	elif rec.home >= Campaign.HEAVY:
		out.append("%d arrived. Seven can carry the piece." % rec.home)
	else:
		out.append("%d of %d arrived. The piece needs seven." % [rec.home, Tuning.HERD])
	return out
