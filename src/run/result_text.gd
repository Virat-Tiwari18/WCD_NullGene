class_name ResultText
extends RefCounted
## The two short lines after a run. Everything said here is read off the record and the Explain numbers.

const WORDS: Array[String] = ["none", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen"]
const THEIR: Array[String] = ["Their eyes", "Their legs", "Their shell", "Their fins", "Their spikes", "Their antennae"]
const NEEDED: Array[String] = ["eyes", "legs", "a shell", "fins", "spikes", "antennae"]
const SAVED: Array[String] = ["the eyes", "the legs", "the shell", "the fins", "the spikes", "the antennae"]


static func word(n: int) -> String:
	return WORDS[clampi(n, 0, 14)]


static func cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


static func gene_index(bit: int) -> int:
	for g in 6:
		if bit == 1 << g:
			return g
	return -1


## [line 1, line 2]. `dug` has a bit for each thing dug up in this run (see Fossils).
## A win says how many made it home and what went wrong for the rest; a loss says what went wrong, then the count and what is needed.
static func lines(rec: RunRecord, why: Explain, dug := 0) -> Array[String]:
	var out: Array[String] = []
	var c := rec.main_cause()
	var n := rec.deaths[c] if c > 0 else 0
	var win := rec.home >= Campaign.HEAVY
	var count := home_sentence(rec.home)
	var first := ""
	var second := ""
	if c > 0:
		var g := gene_index(int(why.culprit.get(c, 0)))
		var part := THEIR[g] if g >= 0 else ""
		var lack := gene_index(why.lacking)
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
					second = "%s weighed them down." % part
				else:
					first = "%s sank in the bog." % cap(word(n))
					second = need
			RunRecord.Cause.GAZE:
				first = "The stalker saw %s." % word(n)
				second = "%s gave them away." % part if have else need
			RunRecord.Cause.HUNGER:
				first = "%s starved." % cap(word(n))
				second = "%s burned more food than they found." % part if have else need
	if c > 0 and by_beat(rec):
		match c:
			RunRecord.Cause.GAZE: first = "The glare caught %s on the move." % word(n)
			RunRecord.Cause.BOG: first = "The swell took %s on the move." % word(n)
			_: first = "The great gust caught %s on the move." % word(n)
		second = "Hold still when it comes."
	if win:
		out.append((count + " " + first).strip_edges())
		var sb := gene_index(why.saved_by)
		var saved := rec.home - why.saved_home
		if dug != 0:
			out.append(Fossils.lines_of(dug))
		elif sb >= 0 and saved > 0:
			out.append("Leaving off %s saved %s." % [SAVED[sb], word(saved)])
		else:
			out.append("%s can carry the piece." % cap(word(Campaign.HEAVY)))
		return out
	var tally := "%s of %s made it home." % [cap(word(rec.home)), word(Tuning.HERD)] if rec.home > 0 else "None made it home."
	var needs := "The piece needs %s." % word(Campaign.HEAVY)
	if rec.rest > 0:
		# they were called to a place and wait there: that is not "none of them made it"
		out.append("%s %s waiting where you called them." % [cap(word(rec.rest)), "is" if rec.rest == 1 else "are"])
	elif c == 0:
		out.append(tally)
	else:
		out.append((first + " " + second).strip_edges())
	if dug != 0:
		out.append(Fossils.lines_of(dug))
	elif out[0] == tally:
		out.append(needs)
	else:
		out.append(tally + " " + needs)
	return out


## Did most of them die because they moved while the island drew breath? Then no part is to blame.
static func by_beat(rec: RunRecord) -> bool:
	var c := rec.main_cause()
	return c > 0 and rec.beat_deaths * 2 >= rec.deaths[c] and rec.beat_deaths > 0


## "Nine made it home." "All fourteen made it home." "None made it home."
static func home_sentence(home: int) -> String:
	if home >= Tuning.HERD:
		return "All %s made it home." % word(Tuning.HERD)
	if home <= 0:
		return "None made it home."
	return "%s made it home." % cap(word(home))
