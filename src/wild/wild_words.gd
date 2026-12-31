class_name WildWords
extends RefCounted
## Every sentence of the leader version, in one place. line() picks a variant and never says the same one twice running.
## Plain words: what happened, and what to do about it. No jokes that hide the news, no exclamation marks.

## by key; a key with a family in it is "<key>:<family name>"
const LINES := {
	# ---- what the island asks for
	"missing:eyes": ["You need Eyes to see the holes in the mist. Grow them at a nest."],
	"missing:mouth": ["You need Jaws to chew through the hedge. Grow them at a nest."],
	"missing:legs": ["You need Legs to climb this. Grow them at a nest."],
	"missing:arms": ["You need Arms to drag the stones away. Grow them at a nest."],
	"missing:tail": ["You need a Tail to keep your balance here. Grow one at a nest."],
	"missing:shell": ["You need a Shell against that stare. Grow one at a nest."],
	"missing:fins": ["You need Fins to swim across. Grow them at a nest."],
	"missing:wings": ["You need Wings to glide across. Grow them at a nest."],
	"missing:spikes": ["You need Spikes to hold on in this storm. Grow them at a nest."],
	"missing:feelers": ["You need Feelers to notice the snappers. Grow them at a nest."],
	# ---- the barrier, failed
	"failed:eyes": ["You fell into a hole you couldn't see."],
	"failed:mouth": ["You can't get through the thorns yet."],
	"failed:legs": ["Too steep. You slid back down."],
	"failed:arms": ["The stones are too heavy to push."],
	"failed:tail": ["You slipped on the wet slope."],
	"failed:shell": ["The stare is burning you. Get out of its sight."],
	"failed:fins": ["The water is too deep for you."],
	"failed:wings": ["The canyon is too wide to jump."],
	"failed:spikes": ["The wind blew you back."],
	"failed:feelers": ["A snapper bit you."],
	# ---- the dead, by cause
	"died:bite": ["A hunter got one of you.", "You lost one to a hunter."],
	"died:hunger": ["One of you starved. Eat before the dots run empty."],
	"died:thorns": ["The thorns killed one of you."],
	"died:snapper": ["A snapper swallowed one of you."],
	"died:stare": ["The stare melted one of you."],
	"died:sunk": ["One of you drowned."],
	"died:fell": ["One of you fell to its death."],
	"died:bird": ["The bird took one of you."],
	"died:spikes": ["One of you bit something with spikes and died."],
	"died:shock": ["A jolt killed one of you."],
	"died:poison": ["One of you died of poison."],
	"died:fish": ["The big fish swallowed one of you."],
	"died:other": ["You lost one of the pack."],
	# ---- who leads
	"leader:died": ["You died. You carry on as the next one in the pack."],
	"leader:grew": ["You're the young one now."],
	"leader:born": ["You hatched just in time. You lead the pack now."],
	"leader:again": ["Everyone died. You start again from your last nest."],
	"old": ["The old ones can't get across. They stay on this side."],
	# ---- the nest and the young
	"nest": ["New nest. If everyone dies, you start again here."],
	"eggs": ["The eggs hatch in a few seconds."],
	"born": ["They hatched. Protect them until they're grown."],
	"grew": ["One of the young is fully grown."],
	"short_hearts": ["You need {need} hearts. You have {have}."],
	# ---- the land
	"gap": ["There's a gap in the hedge now."],
	"find": ["You dug up a heart."],
	"stuck": ["You need {x} to get past this. Your young can have that. Lay eggs at a nest."],
	"blocked:high": ["Those berries are too high to reach. Arms would help."],
	"blocked:nut": ["You can't crack nuts yet. Jaws would help."],
	"blocked:tool": ["Your species doesn't know how to use that yet."],
	"tired": ["You're out of breath. Wait a moment."],
	"gasp": ["You're out of breath. Walk for a bit."],
	# ---- the sea
	"deep": ["You can't swim any further out. Fins would help."],
	"ashore": ["You ran out of breath and washed ashore."],
	"fish": ["There's a big fish out here. Stay close to the shore."],
	"fish_fin": ["The big fish is circling you. Get out of the water."],
	"blocked:shell": ["You can't open mussels yet. A better mouth would help."],
	# ---- somebody's home
	"growl": ["You're in a hunter's home. Leave before it attacks."],
	# ---- rain and the time of the year
	"rain": ["It's raining. Slopes get slippery."],
	"season:0": ["Spring. Bushes grow back quickly."],
	"season:1": ["High summer. The days are long and dry."],
	"season:2": ["Late summer. Strong winds come more often."],
	"season:3": ["Autumn. It rains a lot and gets dark early."],
	"season:4": ["First frost. Bushes grow slowly, and animals without fur get hungry faster."],
	# ---- night, sky and others
	"night": ["It's getting dark. Hunters are bolder at night."],
	"day": ["Morning. The hunters calm down."],
	"bird": ["A big bird is circling above you. Keep the pack close."],
	"bird_dive": ["The bird is diving."],
	"bird_kept": ["The bird let go."],
	"gust": ["A strong gust is coming. Crouch, or get behind a rock."],
	"gone:hunter": ["There are no hunters left on this island."],
	"gone:grazer": ["There are no grazers left. The hunters only have you to hunt now."],
	"win": ["You found the missing {x}."],
	"win_last": ["The last nest is empty. It's yours."],
	"at_nest": ["At least three of you have to be at the nest."],
	"over": ["Your species has died out."],
	# ---- the flight over a new island: the egg, what lies before it, and you
	"arrive:egg": ["The part you're missing is in that egg."],
	"arrive:barrier": ["This is what stands in the way."],
	"arrive:you": ["You're the {name} in the middle. Feed your pack, lay eggs and grow Jaws."],
	"arrive:last": ["This is the last nest, and it's empty."],
	"ahead:eyes": ["There are holes in the mist, and you can't see them."],
	"ahead:mouth": ["Thorns from shore to shore, too thick to walk through."],
	"ahead:legs": ["A steep ridge from shore to shore. You slide back down."],
	"ahead:arms": ["Big stones block the way from shore to shore."],
	"ahead:tail": ["It's so slippery that you slide straight back down."],
	"ahead:shell": ["Something on the hill burns whatever it sees."],
	"ahead:fins": ["Water from shore to shore, and clay sinks."],
	"ahead:wings": ["It's too wide to jump."],
	"ahead:spikes": ["The wind throws back whoever walks into it."],
	"ahead:feelers": ["There are mouths hidden under the grass."],
	# ---- first times
	"first_berry": ["The dots at the top left show how full each of you is."],
	"first_nut": ["Nuts fill you up more than berries."],
	"first_meat": ["You can eat what you catch."],
	"first_hunter": ["A hunter is after your pack."],
	"first_heart": ["A fed pack makes hearts. They pay for nests and eggs."],
	"first_swim": ["You can swim. Keep an eye on your breath."],
	"first_mussel": ["Mussels only grow along the shore."],
	"first_home": ["Those stacked stones mark a hunter's home."],
	"first_snap": ["There are snappers under this meadow."],
}

## what the rivals grew, per family, as the object of "have grown"
const GROWN: Array[String] = ["better eyes", "bigger mouths", "longer legs", "arms", "a tail", "thicker skin", "fins", "wings", "spikes", "feelers", "ears", "noses", "glands"]
const ANSWER_HUNTER: Array[String] = ["The hunters have adapted to you. They grew {x}."]
const ANSWER_GRAZER: Array[String] = ["The grazers have adapted to you. They grew {x}."]

## what the two answers to a barrier are like, in the order of Kin.answers: the part of that name, the other one
const WAYS: Array = [
	["You see every hole from far away.", "Call, and you hear where the holes are for a few seconds."],
	["Chews a gap that everybody can use.", "Pushes slowly through the thorns. Only those with a shell get across."],
	["Walks up the cliff.", "Climbs the cliff slowly, hand over hand."],
	["Drags the stones out of the way.", "Cracks the stones with many bites. It makes you hungry."],
	["Keeps its balance on the wet slope.", "Digs into the wet slope and walks straight up."],
	["The stare hardly burns you.", "A stink cloud hides all of you, but only for a few seconds."],
	["Swims across, and out into the sea.", "Wades through slowly."],
	["Glides across the canyon.", "Jumps across the canyon in one leap."],
	["Walks straight through the storm.", "Crouch under your shell, and the storm goes over you."],
	["You notice the snappers and walk around them.", "You smell where the snappers are buried and walk around them."],
]
const BROODS: Array[String] = ["Two strong ones. They grow up fast, bite harder and cost one heart less.", "Five small ones. More lives, but weaker, and more mouths to feed."]

## the parts, as the object of "you need"
const NEED: Array[String] = ["eyes", "jaws", "longer legs", "arms", "a tail", "a shell", "fins", "wings", "spikes", "feelers", "ears", "a nose", "stink glands"]

## the five times of a run, and what every barrier is called on the card between the islands
const SEASONS: Array[String] = ["Spring", "High summer", "Late summer", "Autumn", "First frost"]
const NUMBER: Array[String] = ["One", "Two", "Three", "Four", "Five"]
const PLACE: Array[String] = ["The mist", "The hedge", "The cliff", "The rockfall", "The wet slope", "The stare", "The lake", "The canyon", "The storm", "The snappers"]
## what comes out of the egg
const PART: Array[String] = ["eyes", "jaws", "legs", "arms", "tail", "shell", "fins", "wings", "spikes", "feelers"]

## what two parts do together, in the order of Kin.Pair: said once, when the chance is there
const PAIR_HINTS: Array = [
	{"keys": "Wings and fins together: press [Space] while you swim to jump out of the water and glide.", "pad": "Wings and fins together: press [A] while you swim to jump out of the water and glide."},
	{"keys": "Shell and tail together: hold [C] and [Shift] and move to roll. Nothing bites you while you roll.", "pad": "Shell and tail together: hold [RB] and run to roll. Nothing bites you while you roll."},
	{"keys": "Nose and arms together: press [E] on a dark mound to dig up food.", "pad": "Nose and arms together: press [B] on a dark mound to dig up food."},
	{"keys": "Arms and spikes together: [Click] with nobody close to throw a spike.", "pad": "Arms and spikes together: press [X] with nobody close to throw a spike."},
	{"keys": "Fins and jolt together: a jolt in the water reaches far and sends the big fish away.", "pad": "Fins and jolt together: a jolt in the water reaches far and sends the big fish away."},
	{"keys": "Ears and jaws together: crouch and press [Q]. The hunters go and look somewhere else.", "pad": "Ears and jaws together: crouch and press [LB]. The hunters go and look somewhere else."},
]

const POWERS := {
	"heat": "heat sight", "roar": "roar", "lash": "lash", "charge": "charge", "dome": "huddle", "dash": "dash", "lure": "lure", "echo": "shriek", "blow": "blow", "stink": "stink", "shock": "jolt",
}

## the first things to learn, one at a time, by device
const HINTS := {
	"walk": {"keys": "WASD  to walk.   Mouse  to look around.", "pad": "Left stick  to walk.   Right stick  to look around."},
	"eat": {"keys": "E  next to a bush to eat.", "pad": "B  next to a bush to eat."},
	"call": {"keys": "Q  to call your pack.", "pad": "LB  to call your pack."},
	"nest": {"keys": "E  on a dashed ring to build a nest.", "pad": "B  on a dashed ring to build a nest."},
	"breed": {"keys": "E  at a nest to lay eggs.", "pad": "B  at a nest to lay eggs."},
	"cross": {"keys": "Follow the egg marker. At least three of you have to get there.", "pad": "Follow the egg marker. At least three of you have to get there."},
	"gather": {"keys": "Q  to call the others to the nest.", "pad": "LB  to call the others to the nest."},
}

const PROMPTS := {
	"breed": "lay eggs, {n} hearts", "nest": "build a nest, {n} hearts", "find": "dig it up", "grab": "pick it up", "drag": "drag the stone", "drop": "let go", "kick": "kick the bush", "carry": "carry the meat",
}
const KEYS := {"keys": {"hand": "E", "special": "F"}, "pad": {"hand": "B", "special": "Y"}}
const NUMBERS: Array[String] = ["none", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

var _last := {}
var _r := RandomNumberGenerator.new()


func _init(seed_value := 0) -> void:
	if seed_value == 0: _r.randomize()
	else: _r.seed = seed_value


## One variant of `key`, never the one said last time for it. Empty when the key is unknown. {name} parts are filled from `vars`.
func line(key: String, vars := {}) -> String:
	if not LINES.has(key): return ""
	return _pick(key, LINES[key]).format(vars)


## "jaws or a shell": what gets this species past barrier `bar`.
static func either(k: Kin, bar: int) -> String:
	var all := PackedStringArray()
	for g in k.answers(bar): all.append("claws" if g == Kin.LEGS and bar == Kin.TAIL else "legs like springs" if g == Kin.LEGS and bar == Kin.WINGS else NEED[g])
	return " or ".join(all)


## What a rival has grown in answer to you.
func answer(family: int, hunts: bool) -> String:
	if family < 0 or family >= GROWN.size(): return ""
	return _pick("answer:%d" % int(hunts), ANSWER_HUNTER if hunts else ANSWER_GRAZER).format({"x": GROWN[family]})


## A number of hearts as a word, so the sentence reads like one.
static func number(n: int) -> String:
	return NUMBERS[n] if n >= 0 and n < NUMBERS.size() else str(n)


## The line under the screen for what the hand would do here: "E  build a nest, 3 hearts".
static func prompt(offer: String, device: String, price := 0) -> String:
	if not PROMPTS.has(offer): return ""
	var what: String = PROMPTS[offer]
	return "%s  %s" % [KEYS[device].hand, what.format({"n": price})]


func _pick(key: String, list: Array) -> String:
	var i := 0
	if list.size() > 1:
		var was: int = _last.get(key, -1)
		i = _r.randi_range(0, list.size() - 1 if was < 0 else list.size() - 2)
		if was >= 0 and i >= was: i += 1
	_last[key] = i
	return list[i]
