class_name Kin
extends RefCounted
## One species of a run: yours, the hunter or the grazers. Its genome: how far each of thirteen families has grown (0..3), which way the
## third steps branched, and the shape it was moulded into. One family it can never grow: the null gene.

const EYES := 0
const MOUTH := 1
const LEGS := 2
const ARMS := 3
const TAIL := 4
const SHELL := 5
const FINS := 6
const WINGS := 7
const SPIKES := 8
const FEELERS := 9
const EARS := 10
const NOSE := 11
const GLANDS := 12
const COUNT := 13
const GATES := 10                 # the first ten families answer a barrier

const FAMILIES: Array[String] = ["eyes", "mouth", "legs", "arms", "tail", "shell", "fins", "wings", "spikes", "feelers", "ears", "nose", "glands"]
const BARRIERS: Array[String] = ["the mist", "the hedge", "the cliff", "the rockfall", "the glaze", "the stare", "the lake", "the canyon", "the storm", "the snappers"]
## names of the steps: first, second, third for those who hunt, third for those who graze
const STEPS: Array = [
	["Spots", "Eyes", "Hawk eyes", "Wide eyes"], ["Lips", "Jaws", "Fangs", "Grinder"], ["Stubs", "Legs", "Claws", "Springs"], ["Stumps", "Arms", "Grip", "Throwing arm"],
	["Bud", "Tail", "Whip", "Larder tail"], ["Thick skin", "Shell", "Ram", "Dome"], ["Webs", "Fins", "Dash", "Dive"], ["Flaps", "Wings", "Swoop", "Sails"],
	["Bristles", "Spikes", "Horns", "Burrs"], ["Whiskers", "Feelers", "Lure", "Song"],
	["Ear holes", "Ears", "Bat ears", "Fan ears"], ["Nostrils", "Nose", "Bloodhound", "Trunk"], ["Warts", "Stink", "Poison", "Shock"],
]
const DOES: Array = [
	["You see a little further.", "You see through mist.", "F: warmth shows, even behind hills.", "Nothing comes from behind unseen."],
	["You bite, and eat a little faster.", "You chew through thorns and crack nuts.", "Your bite does twice the harm.", "Plants fill you twice as much."],
	["A bit faster.", "Faster, and you can climb.", "You pounce twice as far.", "Your jump becomes a great leap."],
	["You reach the high berries.", "You drag stones away.", "What you catch cannot run.", "Stones fly twice as far, and hurt."],
	["You turn on the spot.", "You keep your balance on glazed clay.", "F: a lash that throws them back.", "You carry food for a long way."],
	["Bites hurt less.", "The stare hardly burns.", "F: a charge. Stones break too.", "F: the pack huddles. Nothing gets in."],
	["You sink more slowly.", "You swim.", "F: a burst of speed.", "Water hides you completely."],
	["Your hops carry further.", "Hold jump in the air: you glide.", "From the air your pounce kills.", "The wind lifts you instead of throwing you."],
	["You hold on in a gust.", "A storm cannot move you.", "Your pounce knocks them over.", "Whoever bites you regrets it."],
	["Warnings come earlier.", "You feel what is under the ground.", "F: grazers come to you.", "Hearts come faster."],
	["You hear danger a little sooner.", "You hear hunters creep up on you.", "F: a shriek. The echo shows what hides.", "Your call reaches the whole island."],
	["You smell the nearest berries.", "You smell what is buried.", "You smell where animals went.", "You reach high berries. F: you blow others over."],
	["You taste awful. Hunters let go.", "F: a cloud nobody wants to stand in.", "Whoever you bite stays poisoned.", "F: a jolt. Biting you hurts, too."],
]
const COST: Array[int] = [1, 1, 1, 2, 1, 2, 1, 2, 2, 1, 1, 1, 2]        # clay for the first step; every further step is one more

var seed_text := ""
var name := ""
var looks: Looks
var steps := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
var branch := 0                  # bit per family: 1 = the third step is the hunter's
var null_gene := 0
var design: Design               # its shape
var odd := 0                     # oddities (see Odd)
var generation := 1


static func roll(text: String, start: Array[int] = []) -> Kin:
	var k := Kin.new()
	k.seed_text = text
	k.looks = Looks.roll(text)
	k.name = k.looks.name
	k.null_gene = Island.stream(text, "null").randi_range(0, GATES - 1)
	k.design = Design.roll(text)
	for f in COUNT: k.design.sprout(f, text)
	for g in start: k.steps[g] = 1
	k.grow()
	return k


func step(gene: int) -> int:
	return steps[gene]


func set_step(gene: int, s: int) -> void:
	steps[gene] = clampi(s, 0, 3)


func hunter_branch(gene: int) -> bool:
	return branch & (1 << gene) != 0


## It has the third step of this family, the hunter's one or the grazer's.
func has(gene: int, hunter: bool) -> bool:
	return steps[gene] == 3 and hunter_branch(gene) == hunter


static func step_name(gene: int, s: int, hunter := false) -> String:
	if s <= 0: return "No " + FAMILIES[gene]
	return STEPS[gene][s - 1] if s < 3 else STEPS[gene][2 if hunter else 3]


static func does(gene: int, s: int, hunter := false) -> String:
	return DOES[gene][s - 1] if s < 3 else DOES[gene][2 if hunter else 3]


## The clay a family takes at this step.
static func clay_of(gene: int, s: int) -> int:
	return 0 if s <= 0 else COST[gene] + s - 1


func clay() -> int:
	var n := 0
	for g in COUNT: n += clay_of(g, steps[g])
	return n


func copy() -> Kin:
	var k := Kin.new()
	for f in ["seed_text", "name", "looks", "null_gene", "branch", "odd", "generation"]: k.set(f, get(f))
	k.steps = steps.duplicate()
	k.design = design.copy()
	k.grow()
	return k


func to_dict() -> Dictionary:
	return {"seed": seed_text, "steps": Array(steps), "branch": branch, "null": null_gene, "design": design.to_dict(), "odd": odd, "gen": generation}


static func from_dict(d: Dictionary) -> Kin:
	var k := Kin.roll(str(d.get("seed", "x")))
	var s: Variant = d.get("steps", [])
	if s is Array:
		for g in mini((s as Array).size(), COUNT): k.set_step(g, int(s[g]))
	k.branch = int(d.get("branch", 0)) & 8191
	k.null_gene = clampi(int(d.get("null", k.null_gene)), -1, COUNT - 1)
	if k.null_gene >= 0: k.steps[k.null_gene] = 0
	if d.get("design", null) is Dictionary:
		var g := Design.from_dict(d.design)
		if g: k.design = g
	k.odd = int(d.get("odd", 0)) & 4095
	k.generation = maxi(int(d.get("gen", 1)), 1)
	k.grow()
	return k


# ------------------------------------------------------------------ what the genome does in the world. Island metres, seconds.

var speed := 1.5
var run := 2.4
var climb := 0.7
var grip := 0.55                 # how much wind it stands
var tough := 1.0                 # how much of every harm gets through
var sight := 4.5
var feel := 2.0                  # seconds between a warning and what comes
var bite := 0.3
var hunger := 0.012              # food a second
var tall := 0.42
var turn := 8.0                  # how fast it comes round
var hop := 2.1
var store := 1.0                 # how much it can carry in its belly
var lungs := 1.0                 # how long it can run
var burn := 1.0                  # how much of the stare gets through

## What the shape trades, each around 1: long legs, a tall body, a heavy body. Free to mould, and none of it is only good.
var legs_long := 1.0
var bulk := 1.0
var height := 1.0


## Work the numbers out again after the genome or the shape has changed.
func grow() -> void:
	var s := steps
	measure()
	var total := 0
	for g in COUNT: total += s[g]
	speed = 1.42 + [0.0, 0.26, 0.55, 0.65][s[LEGS]] - 0.06 * s[SHELL] - 0.03 * s[SPIKES]
	if s[LEGS] > 0: speed *= lerpf(1.0, legs_long, 0.35)
	speed *= pow(bulk, -0.25)
	run = speed * 1.65
	climb = [0.80, 1.0, 2.9, 3.4][s[LEGS]]
	grip = ([0.55, 1.0, 2.05, 2.2][s[SPIKES]] + 0.12 * s[SHELL]) * pow(bulk, 0.35) * pow(height, -0.3)
	tough = [1.0, 0.72, 0.48, 0.38][s[SHELL]] * pow(bulk, -0.25)
	sight = [4.5, 7.0, 10.0, 13.0][s[EYES]] * lerpf(1.0, height, 0.4)
	feel = [2.0, 2.8, 4.0, 4.6][s[FEELERS]] + 0.6 * s[EARS]
	bite = [0.22, 0.32, 0.45, 0.5][s[MOUTH]] * (2.0 if has(MOUTH, true) else 1.0)
	hunger = (0.0105 + 0.0006 * total) * pow(bulk, 0.4) * lerpf(1.0, legs_long, 0.15)
	tall = (0.38 + 0.05 * s[LEGS]) * height
	turn = [7.0, 11.0, 13.0, 14.0][s[TAIL]]
	hop = 2.1 + [0.0, 0.7, 1.1, 1.3][s[WINGS]]
	lungs = [0.8, 1.0, 1.25, 1.5][s[LEGS]] * pow(bulk, -0.15)
	burn = [1.0, 0.7, 0.15, 0.08][s[SHELL]]
	store = pow(bulk, 0.6) * (1.8 if has(TAIL, false) else 1.0)
	if Odd.has(odd, Odd.QUICK):
		speed *= 1.2
		run *= 1.2
		hunger *= 1.35
	if Odd.has(odd, Odd.FAT):
		hunger *= 0.65
		speed *= 0.93
		run *= 0.93
	if Odd.has(odd, Odd.HOLLOW): grip *= 0.8


## What the moulded shape is worth: everything is 1 for the body it would have by itself.
func measure() -> void:
	if design == null: return
	bulk = clampf(design.bulk(), 0.45, 2.2)
	var n := 0.0
	var l := 0.0
	for p in design.parts:
		if int(p.f) != LEGS: continue
		l += p.l
		n += 1.0
	legs_long = clampf(l / n, 0.5, 1.9) if n > 0.0 else 1.0
	var top := 0.0
	for q in design.spine: top = maxf(top, q.x + q.z)
	height = clampf(0.62 + 0.5 * top + 0.35 * (legs_long - 1.0), 0.6, 1.7)


# ------------------------------------------------------------------ wits: every generation notices one thing more, for nothing

const DUCK := 2
const TOOLS := 3
const SHOUT := 4
const FLANK := 5
const WARMTH := 6
const HOLES := 7
const ASK := 8
const WITS := {
	DUCK: "They duck by themselves when the wind comes.", TOOLS: "They have noticed that stones can be thrown.", SHOUT: "They have learnt to shout.",
	FLANK: "They hunt from two sides now.", WARMTH: "They see warmth in the dark.", HOLES: "They step round holes that others fell into.", ASK: "They have started asking what is missing.",
}


func knows(what: int) -> bool: return generation >= what
func furry() -> bool: return looks.fur > 0.5
func can_tool() -> bool: return steps[ARMS] >= 1 and knows(TOOLS)
func can_heat() -> bool: return has(EYES, true) or (steps[EYES] >= 1 and knows(WARMTH))
func can_roar() -> bool: return steps[MOUTH] >= 1 and knows(SHOUT)
