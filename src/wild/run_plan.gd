class_name RunPlan
extends RefCounted
## A whole run from one seed: which five barriers in which order, the islands, who starts with what, and who else lives there.

const CLAY: Array[int] = [7, 9, 11, 12, 14]      # how much a body carries on island 1..5
const START_CLAY := 5                              # and how much there is to make the first one from
## How dangerous island 1..5 is: a gentle start, a first peak on the third, a rest on the fourth, the worst at the end.
const HUNTERS: Array[int] = [2, 2, 4, 2, 4]
const FIERCE: Array[float] = [0.85, 0.9, 1.35, 0.9, 1.3]   # times the bite of the hunters
const HUNT: Array[float] = [50.0, 42.0, 28.0, 45.0, 26.0]  # seconds before they first hunt
## the first journey is the same for everybody: a Zewump, who will never have arms, and five islands that follow the year.
## Teeth for the hedge in spring, fins for the summer lake, spikes before the storms, a tail for the wet autumn slope, wings over the frozen canyon.
const FIRST := "star281"
const FIRST_ORDER: Array[int] = [Kin.MOUTH, Kin.FINS, Kin.SPIKES, Kin.TAIL, Kin.WINGS]
## the short journey of somebody who has never played: three islands that ask for nothing but walking once the part is there. The first step
## of each part is there from the start, so one brood an island is enough.
const SHORT := 3
const SHORT_ORDER: Array[int] = [Kin.MOUTH, Kin.FINS, Kin.TAIL, Kin.SPIKES, Kin.WINGS]
const PLAIN: Array[int] = [Kin.MOUTH, Kin.FINS, Kin.TAIL, Kin.LEGS]

## the practice island: a purple Rowump with short legs, and one cliff. Nothing of it is saved.
const LESSON := "next0"

var seed_text := ""
var you: Kin
var hunter: Kin
var grazer: Kin
var order: Array[int] = []       # the family each island asks for
var islands: Array[Dictionary] = []
var length := 5                  # how many of the five are played


## past: species played before ({seed, key, ...}, see Kin.to_dict): one of them may come back as a rival.
static func make(text: String, past: Array = [], short := false) -> RunPlan:
	var p := RunPlan.new()
	p.seed_text = text
	if text == FIRST or text == LESSON: past = []
	var r := Island.stream(text, "run")
	p.you = Kin.roll(text + ":you")
	for g in Kin.GATES:
		if g != p.you.null_gene: p.order.append(g)
	_shuffle(p.order, r)
	# the harshest never come first, and the two that hide things not one after the other
	while p.order[0] in [Kin.SHELL, Kin.FEELERS, Kin.SPIKES, Kin.EYES] or absi(p.order.find(Kin.EYES) - p.order.find(Kin.FEELERS)) == 1: _shuffle(p.order, r)
	p.order.resize(5)
	if text == FIRST: p.order.assign(FIRST_ORDER)
	if text == LESSON: p.order.assign([Kin.LEGS, Kin.MOUTH, Kin.TAIL, Kin.FINS, Kin.WINGS])
	if short and text != LESSON:
		p.length = SHORT
		if text == FIRST: p.order.assign(SHORT_ORDER)
		else:
			var plain: Array[int] = []
			for g in PLAIN: if g != p.you.null_gene: plain.append(g)
			_shuffle(plain, r)
			plain.resize(SHORT)
			for g in p.order: if not plain.has(g): plain.append(g)
			p.order.assign(plain.slice(0, 5))
	# it starts with the first step of two families, neither of them the one the first island asks for
	var start: Array[int] = []
	for g: int in [Kin.EYES, Kin.LEGS, Kin.MOUTH, Kin.TAIL]:
		if start.size() < 2 and g != p.you.null_gene: start.append(g)
	if text == LESSON: start.assign([Kin.EYES, Kin.MOUTH])          # it hops: legs are what the practice island asks for
	for g in start: p.you.set_step(g, 1)
	if p.length == SHORT:
		for i in SHORT:
			p.you.set_step(p.order[i], 1)
			if p.you.design.of_family(p.order[i]).is_empty(): p.you.design.sprout(p.order[i], text)
	p.hunter = _rival(text + ":hunter", past, r, [Kin.EYES, Kin.LEGS, Kin.LEGS, Kin.MOUTH, Kin.MOUTH, Kin.TAIL])
	p.grazer = _rival(text + ":grazer", past, r, [Kin.EYES, Kin.LEGS, Kin.MOUTH])
	for i in 5:
		var b := p.order[i]
		var kinds := r.randi_range(0, 2)              # 0 wind, 1 wet, 2 both
		var slope := r.randf_range(0.3, 0.75)
		var water := r.randf_range(0.4, 0.7) if (kinds != 0 or b == Kin.FINS) else -1.0
		p.islands.append(p._island(i, b, kinds, slope, water))
	p.fit(p.you)
	if text == LESSON: p.islands[0].merge({"wind": 0.0, "water": 0.0, "slope": 0.3, "clay": 9, "bird": false, "hunters": 0, "grazers": 3}, true)
	for k: Kin in [p.you, p.hunter, p.grazer]: k.grow()
	return p


## Island i of this journey, from what was rolled for it: a change of barrier keeps the rest as it was.
func _island(i: int, b: int, kinds: int, slope: float, water: float) -> Dictionary:
	var wet := kinds != 0 or b == Kin.FINS
	if wet and water < 0.0: water = Island.stream(seed_text, "swap%d" % i).randf_range(0.4, 0.7)
	return {
		"seed": "%s:%d" % [seed_text, i], "index": i, "barrier": b, "clay": CLAY[i], "slope": slope, "kinds": kinds, "rolled_water": water,
		"wind": 0.85 if (kinds != 1 or b == Kin.SPIKES) else 0.0, "water": water if wet else 0.0,
		"bird": i >= 1, "hunters": HUNTERS[i], "fierce": FIERCE[i], "hunt": HUNT[i], "grazers": [5, 6, 6, 7, 7][i]}


## The five barriers in a new order (a swap, or the one from the save), the islands rebuilt to match.
func set_order(to: Array[int]) -> void:
	for i in 5:
		if to[i] == order[i]: continue
		var d := islands[i]
		order[i] = to[i]
		islands[i] = _island(i, to[i], d.kinds, d.slope, d.rolled_water)


## Every island asks for something new: when the newest generation already gets past the barrier of island i, that island takes the place of the
## next later one it does not get past, or else gets a barrier that is not in this journey. True when the order changed. The journeys that are
## the same for everybody keep theirs.
func keep_asking(i: int, k: Kin) -> bool:
	if seed_text in [FIRST, LESSON] or length == SHORT or k.passes(order[i]) == 0: return false
	var tries: Array = []                                # [the barrier for island i, where its own goes, or -1]
	for j in range(i + 1, length): tries.append([order[j], j])
	for g in Kin.GATES:
		if not order.has(g) and g != k.null_gene: tries.append([g, -1])
	for c: Array in tries:
		var g: int = c[0]
		if k.passes(g) > 0 or k.answers(g).is_empty(): continue
		var to: Array[int] = []
		to.assign(order)
		if int(c[1]) >= 0: to[int(c[1])] = order[i]
		to[i] = g
		var e := to.find(Kin.EYES)
		var f := to.find(Kin.FEELERS)
		if e >= 0 and f >= 0 and absi(e - f) == 1: continue          # the two that hide things never one after the other
		set_order(to)
		return true
	return false


## There is always clay enough for either part an island asks for, whatever `first`, the first of the line, was made of.
func fit(first: Kin) -> void:
	if seed_text == LESSON: return
	for i in length: islands[i].clay = maxi(CLAY[i], first.clay() + _next_steps(first, i))


func _next_steps(first: Kin, i: int) -> int:
	var n := 0
	for k in i + 1:
		var dear := 0                                       # whichever of the two answers is taken
		for f in first.answers(order[k]): dear = maxi(dear, Kin.clay_of(f, Kin.need(order[k], f)) - Kin.clay_of(f, first.step(f)))
		n += dear
	return n


## Your species before anybody has given it a part: a body and nothing on it.
func bare() -> Kin:
	var k := you.copy()
	for g in Kin.COUNT:
		k.set_step(g, 0)
		k.design.drop_family(g)
	k.design.grow_up(0.6)
	k.grow()
	return k


## The word of the next run: the first journey until somebody has got to the end of it (or lost three times), then always a new one.
static func next_word(past: Array) -> String:
	if past.size() < 3 and not past.any(func(d: Dictionary) -> bool: return bool(d.get("won", false))): return FIRST
	return str(Time.get_unix_time_from_system()).sha1_text().left(8)


static func _shuffle(a: Array[int], r: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var q := a[i]
		a[i] = a[j]
		a[j] = q


static func _rival(text: String, past: Array, r: RandomNumberGenerator, start: Array[int]) -> Kin:
	var k: Kin
	if not past.is_empty() and r.randf() < 0.45:
		k = Kin.from_dict(past[r.randi_range(0, past.size() - 1)])
		k.odd = 0
		k.generation = 1
	else:
		k = Kin.roll(text)
	k.steps = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	k.null_gene = -1 if k.null_gene in start else k.null_gene
	for g in start: k.set_step(g, k.step(g) + 1)
	k.design.grow_up(0.7)
	return k


func island(i: int, t: Tuning) -> Island:
	var d := islands[i]
	return Island.make_wild(d.seed, d.wind, d.water, d.slope, d.barrier, t)
