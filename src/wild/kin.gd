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
	["Spots", "Eyes", "Hawk eyes", "Wide eyes"], ["Lips", "Jaws", "Fangs", "Grinder"], ["Short legs", "Legs", "Claws", "Springs"], ["Stumps", "Arms", "Grip", "Throwing arm"],
	["Bud", "Tail", "Whip", "Larder tail"], ["Thick skin", "Shell", "Ram", "Dome"], ["Webs", "Fins", "Dash", "Dive"], ["Flaps", "Wings", "Swoop", "Sails"],
	["Bristles", "Spikes", "Horns", "Burrs"], ["Whiskers", "Feelers", "Lure", "Song"],
	["Ear holes", "Ears", "Bat ears", "Fan ears"], ["Nostrils", "Nose", "Bloodhound", "Trunk"], ["Warts", "Stink", "Poison", "Shock"],
]
const DOES: Array = [
	["You see a little further.", "You see the holes in the mist.", "F: you see body heat, even behind hills.", "Nothing can sneak up behind you."],
	["You bite and eat a little faster.", "You can chew through thorns and crack nuts.", "Your bite does twice the damage.", "Plants fill you twice as much."],
	["You run a bit faster.", "You run faster and can climb.", "You pounce much further.", "You jump much higher and further."],
	["You can reach high berries.", "You can drag stones away.", "Animals you bite can't run away.", "You throw stones twice as far, and they hurt more."],
	["You turn faster.", "You keep your balance on wet slopes.", "F: a tail lash that throws attackers back.", "You get hungry much more slowly."],
	["Bites hurt less.", "The stare hardly burns you.", "F: a charge that also breaks stones.", "F: nobody can bite your pack for a few seconds."],
	["You sink more slowly.", "You can swim.", "F: a burst of speed.", "Crouch while you swim to dive. Then nothing finds you."],
	["You jump further.", "Hold jump in the air to glide.", "A pounce from the air does twice the damage.", "Strong wind lifts you up."],
	["You hold on better in the wind.", "A storm can't push you back.", "Your pounce knocks others over.", "Whoever bites you gets hurt."],
	["Warnings come earlier.", "You notice snappers under the ground.", "F: grazers come to you.", "Your pack makes hearts faster."],
	["You hear danger a little sooner.", "You hear hunters sneaking up on you.", "F: a shriek that shows what is hidden.", "The whole island hears your call."],
	["You smell the nearest berries.", "You smell what is buried.", "You smell where animals went.", "You reach high berries. F: blow others over."],
	["You taste awful. Hunters let go of you.", "F: a stink cloud that keeps others away.", "Your bite poisons.", "F: an electric jolt. Biting you hurts, too."],
]
## The second answer to every barrier: [family, the step it takes, which third step: 1 the hunter's, 0 the grazer's]. It gets you there in another way,
## and has another price. Ears: call, and the echo shows the holes for a while. Shell: straight through the thorns, but only for those who wear one.
## Nose: smell where the snappers lie and go round them.
## Arms: up the cliff hand over hand, slowly. Jaws: crack the stones, bite by bite. Claws hold on the glaze. A cloud of stink hides you from the stare. Long legs wade. Springs jump the canyon. Under a shell the storm goes over you, as long as you crouch.
const OTHER: Array = [[EARS, 2, 0], [SHELL, 2, 0], [ARMS, 2, 0], [MOUTH, 2, 0], [LEGS, 3, 1], [GLANDS, 2, 0], [LEGS, 2, 0], [LEGS, 3, 0], [SHELL, 2, 0], [NOSE, 2, 0]]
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
var dyed := false                # its colours were chosen by hand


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


## How it gets past barrier `bar`: 0 not at all, 1 with the part of that name, 2 with the other one.
func passes(bar: int) -> int:
	if bar < 0 or steps[bar] >= 2: return 1
	var o: Array = OTHER[bar]
	if steps[o[0]] < int(o[1]): return 0
	return 2 if int(o[1]) < 3 or hunter_branch(o[0]) == (int(o[2]) == 1) else 0


## The families that get a species past this barrier: one or two, never the one it cannot grow.
func answers(bar: int) -> Array[int]:
	var out: Array[int] = []
	if bar < 0: return out
	if bar != null_gene: out.append(bar)
	var o: Array = OTHER[bar]
	# a third step that went the other way cannot go back
	if o[0] != null_gene and not (int(o[1]) == 3 and steps[o[0]] == 3 and passes(bar) != 2): out.append(o[0])
	return out


## The step of family g that answers barrier `bar`.
static func need(bar: int, g: int) -> int:
	return 2 if g == bar else int(OTHER[bar][1])


## The clay a family takes at this step.
static func clay_of(gene: int, s: int) -> int:
	return 0 if s <= 0 else COST[gene] + s - 1


func clay() -> int:
	var n := 0
	for g in COUNT: n += clay_of(g, steps[g])
	return n


## What it has been living on, -2..2: third steps of the hunter's kind less those of the grazer's. Meat fills it more or less by that, and
## plants the other way round; a mixed body stays at 0.
func diet() -> int:
	var d := 0
	for g in COUNT:
		if steps[g] == 3: d += 1 if hunter_branch(g) else -1
	return clampi(d, -2, 2)


## How much a mouthful of meat or of plants is worth to it.
func worth(meat: bool) -> float: return 1.0 + 0.2 * diet() * (1.0 if meat else -1.0)


# ---- two parts at the second step make a third thing. It costs no clay, and it never opens a barrier.
enum Pair { SKIM, BALL, DIG, THORN, EEL, CALL }
const PAIRS: Array = [[WINGS, FINS], [SHELL, TAIL], [NOSE, ARMS], [ARMS, SPIKES], [FINS, GLANDS], [EARS, MOUTH]]


func pair(p: int) -> bool:
	for g: int in PAIRS[p]:
		if steps[g] < 2: return false
	return p != Pair.EEL or has(GLANDS, false)           # the eel needs the jolt


func copy() -> Kin:
	var k := Kin.new()
	for f in ["seed_text", "name", "looks", "null_gene", "branch", "odd", "generation", "dyed"]: k.set(f, get(f))
	k.steps = steps.duplicate()
	k.design = design.copy()
	k.grow()
	return k


func to_dict() -> Dictionary:
	var d := {"seed": seed_text, "steps": Array(steps), "branch": branch, "null": null_gene, "design": design.to_dict(), "odd": odd, "gen": generation}
	if dyed: d["dye"] = [looks.base.to_html(false), looks.second.to_html(false), looks.pattern, 1 if furry() else 0]
	return d


## Other colours, another pattern, fur or none. The generations before it keep theirs.
func dye(base: Color, second: Color, pattern: int, fur: bool) -> void:
	var l := looks.copy()
	l.root_base = base
	l.root_second = second
	l.base = base
	l.second = second
	l.pattern = clampi(pattern, 0, Looks.PATTERNS - 1)
	l.fur = 1.0 if fur else 0.0
	looks = l
	dyed = true


## What a mutation does to the outline: wide when it is fat, narrow when it is quick, thin with hollow bones.
func figure() -> Vector3:
	var v := Vector3.ONE
	if Odd.has(odd, Odd.FAT): v *= Vector3(1.32, 1.12, 1.05)
	if Odd.has(odd, Odd.QUICK): v *= Vector3(0.86, 0.96, 1.08)
	if Odd.has(odd, Odd.HOLLOW): v *= Vector3(0.84, 1.06, 0.96)
	return v


## And to its colour: a dull skin is grey, a hollow one pale.
func tint() -> Color:
	var c := Color.WHITE
	if Odd.has(odd, Odd.DULL): c = c * Color(0.66, 0.68, 0.76)
	if Odd.has(odd, Odd.HOLLOW): c = c * Color(1.12, 1.12, 1.12)
	if Odd.has(odd, Odd.STICKY): c = c * Color(1.08, 1.02, 0.86)
	return c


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
	var dy: Variant = d.get("dye", null)
	if dy is Array and (dy as Array).size() == 4 and Color.html_is_valid(str(dy[0])) and Color.html_is_valid(str(dy[1])):
		k.dye(Color.html(str(dy[0])), Color.html(str(dy[1])), int(dy[2]), int(dy[3]) != 0)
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
var more_legs := 0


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
	climb = maxf([0.80, 1.0, 2.9, 3.4][s[LEGS]], 2.9 if s[ARMS] >= 2 else 0.0)
	grip = ([0.55, 1.0, 2.05, 2.2][s[SPIKES]] + 0.12 * s[SHELL]) * pow(bulk, 0.35) * pow(height, -0.3)
	tough = [1.0, 0.88, 0.58, 0.46][s[SHELL]] * pow(bulk, -0.25)
	sight = [4.5, 7.0, 10.0, 13.0][s[EYES]] * lerpf(1.0, height, 0.4) * (0.9 if has(EYES, false) else 1.0)      # wide eyes look round, not far
	feel = [2.0, 2.8, 4.0, 4.6][s[FEELERS]] + 0.6 * s[EARS]
	bite = [0.22, 0.32, 0.45, 0.5][s[MOUTH]] * (2.0 if has(MOUTH, true) else 1.0)
	hunger = (0.0105 + 0.0006 * total) * pow(bulk, 0.4) * lerpf(1.0, legs_long, 0.15)
	if s[LEGS] > 0:                                     # every pair of legs put on by hand stands firmer, and eats
		grip *= 1.0 + 0.07 * more_legs
		hunger *= 1.0 + 0.03 * more_legs
	tall = (0.38 + 0.05 * s[LEGS]) * height
	turn = [7.0, 11.0, 13.0, 14.0][s[TAIL]]
	hop = 2.1 + [0.0, 0.7, 1.1, 1.3][s[WINGS]]
	lungs = [0.8, 1.0, 1.25, 1.5][s[LEGS]] * pow(bulk, -0.15)
	burn = [1.0, 0.7, 0.15, 0.08][s[SHELL]]
	store = pow(bulk, 0.6)
	if has(TAIL, false): hunger /= 1.8                  # the larder in the tail: it lasts longer, and filling up takes no more
	if Odd.has(odd, Odd.QUICK):
		speed *= 1.2
		run *= 1.2
		hunger *= 1.35
	if Odd.has(odd, Odd.FAT):
		hunger *= 0.65
		speed *= 0.93
		run *= 0.93
	if Odd.has(odd, Odd.HOLLOW): grip *= 0.8
	if Odd.has(odd, Odd.DULL): sight *= 0.8             # the price of the dull skin


## What the moulded shape is worth: everything is 1 for the body it would have by itself.
func measure() -> void:
	if design == null: return
	bulk = clampf(design.bulk(), 0.45, 2.2)
	var n := 0.0
	var l := 0.0
	more_legs = 0
	for p in design.parts:
		if int(p.f) != LEGS: continue
		l += p.l
		n += 1.0
		if p.has("x"): more_legs += 1
	more_legs = mini(more_legs, 5)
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
	DUCK: "Your pack now crouches by itself in strong wind.", TOOLS: "Your species can throw stones now, if it has arms.", SHOUT: "Your species can roar now. Press {special}.",
	FLANK: "Your pack now attacks from two sides.", WARMTH: "Your species can see body heat now. Press {special}.", HOLES: "Your pack now walks around holes.",
}


func knows(what: int) -> bool: return generation >= what
func furry() -> bool: return looks.fur > 0.5
func can_tool() -> bool: return steps[ARMS] >= 1 and knows(TOOLS)
func can_heat() -> bool: return has(EYES, true) or (steps[EYES] >= 1 and knows(WARMTH))
func can_roar() -> bool: return steps[MOUTH] >= 1 and knows(SHOUT)
