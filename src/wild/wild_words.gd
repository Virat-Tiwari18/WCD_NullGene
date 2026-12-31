class_name WildWords
extends RefCounted
## Every sentence of the leader version, in one place. line() picks a variant and never says the same one twice running.
## Short and dry: no exclamation marks, and nothing that the picture already shows.

## by key; a key with a family in it is "<key>:<family name>"
const LINES := {
	# ---- what the island asks for
	"missing:eyes": ["You are going to need eyes.", "Something to look with would help.", "Walking blind has a low success rate."],
	"missing:mouth": ["You are going to need teeth.", "The hedge does not move for gums.", "A better mouth would settle this."],
	"missing:legs": ["You are going to need legs.", "The cliff is not impressed by what you have.", "Something that climbs would be nice."],
	"missing:arms": ["You are going to need arms.", "Stones respect hands.", "Pushing with the face is not working."],
	"missing:tail": ["You are going to need a tail.", "Balance usually lives at the back.", "A tail would stop this sliding."],
	"missing:shell": ["You are going to need thicker skin.", "Being looked at calls for a shell.", "Something hard on top, perhaps."],
	"missing:fins": ["You are going to need fins.", "The lake was built for someone who swims.", "Sinking is a skill you have. Swimming is another."],
	"missing:wings": ["You are going to need wings.", "Jumping harder will not be enough.", "The gap has not heard of trying."],
	"missing:spikes": ["You are going to need spikes.", "Something to hold the ground with.", "The wind wins against smooth animals."],
	"missing:feelers": ["You are going to need feelers.", "The ground has opinions. Feel for them.", "Something that tastes the floor first."],
	# ---- the barrier, failed
	"failed:eyes": ["There was a hole. There still is.", "The mist kept it to itself.", "You found it with your whole body."],
	"failed:mouth": ["Thorns.", "The hedge bites back.", "That is not how one eats a hedge."],
	"failed:legs": ["Too steep.", "Halfway up is also halfway down.", "Gravity has a strong opinion."],
	"failed:arms": ["They will not budge.", "The stone was not listening.", "It is heavier than it looks, and it looks heavy."],
	"failed:tail": ["It is glazed.", "Down you go, gracefully.", "The slope returns you."],
	"failed:shell": ["It does not like being looked at.", "The eye noticed you. Warmly.", "Something up there disapproves."],
	"failed:fins": ["It is deeper than it looks.", "The lake would like to keep you.", "Clay is not a great swimmer."],
	"failed:wings": ["Further than it looks.", "Nearly. From a certain angle.", "The canyon accepts all applicants."],
	"failed:spikes": ["The wind has other plans.", "That was a short visit.", "The storm moved you without asking."],
	"failed:feelers": ["The ground bit it.", "Something under there was hungry.", "The floor is not as friendly as it looks."],
	# ---- the dead, by cause
	"died:bite": ["One of you was delicious.", "The hunters thank you for your contribution.", "That one went to a good stomach."],
	"died:hunger": ["One forgot to eat. Permanently.", "Empty stomach, short story.", "Hunger is a slow and thorough animal."],
	"died:thorns": ["The hedge keeps what it takes.", "Too many thorns, one body.", "It was mostly holes at the end."],
	"died:snapper": ["The ground was hungrier.", "Swallowed by the floor.", "One step was one too many."],
	"died:stare": ["It was looked at too long.", "Stared down to a puddle.", "Warm, then very warm."],
	"died:sunk": ["It stayed in the lake.", "The water kept one.", "Bubbles, then nothing much."],
	"died:fell": ["The bottom was further.", "One of you took the short way.", "It flew, briefly, downward."],
	"died:bird": ["The wind had a use for it.", "Something with wings was hungry.", "It has a view now."],
	"died:spikes": ["It bit something that bites back.", "Spikes. It should have asked first.", "A poor choice of dinner."],
	"died:shock": ["A short, bright lesson.", "It found the wrong button.", "That one is fully charged and finished."],
	"died:poison": ["It ate something it should not have.", "Poison works slowly. It worked.", "Green in the end."],
	"died:fish": ["The sea has an appetite.", "Swallowed whole. Quick, at least.", "It never even chewed."],
	"died:other": ["One of you is a splat now.", "The pack is one shorter.", "It returned to being clay."],
	# ---- who leads
	"leader:died": ["You are someone else now.", "The job passes to the next one.", "Promoted, under difficult circumstances."],
	"leader:grew": ["The young one leads. The old ones noticed.", "You are the new model.", "New body. Old opinions."],
	"leader:born": ["Born straight into management.", "First day, and in charge.", "Nobody else was available. You are it."],
	"leader:again": ["Back from the nest. Try not to mention it.", "A second go. They are rationed.", "Hatched again. Nobody saw anything."],
	"old": ["The old ones stay. They have done enough walking.", "Some cannot follow. They sit and watch.", "They stay behind. Somebody has to remember this place."],
	# ---- the nest and the young
	"nest": ["A nest. Now there is somewhere to come back to.", "A home, for a while.", "Walls up. Nothing is safe, but it is round."],
	"eggs": ["Eggs. Try not to sit on them.", "The next attempt is in there.", "Something better is on its way. Possibly."],
	"born": ["Small and already hungry.", "New. Untested. Very soft.", "It looks like you. Poor thing."],
	"grew": ["All grown up and nobody cried.", "A full size problem now.", "Old enough to be disappointed."],
	"short_hearts": ["Love costs {need} hearts. You have {have}.", "That is {need} hearts. You have {have}.", "Not enough love. {need} hearts, {have} held."],
	# ---- the land
	"gap": ["A hole in the hedge.", "The hedge lost a tooth.", "That will do for a door."],
	"find": ["Somebody left this here. A heart for the trouble.", "Something old, something yours now.", "Dug up. Nobody will miss it."],
	"blocked:high": ["Out of reach. For now.", "Too high for this neck.", "They are up there and you are not."],
	"blocked:nut": ["Too hard for this mouth.", "The nut is winning.", "Needs a better bite."],
	"blocked:tool": ["Hands, yes. Ideas, not yet.", "You do not know what it is for.", "It is a stick. That is all you know."],
	"tired": ["Out of breath.", "The lungs have resigned.", "Sit down a moment."],
	"gasp": ["You ran out of breath and into a lesson.", "Panting is not a strategy.", "Breath is not infinite. Noted."],
	# ---- the sea
	"deep": ["These feet do not swim.", "That is as far as legs go.", "Webbed feet would have an opinion on this."],
	"ashore": ["The sea gave you back. Slightly used.", "Out of breath, out of the water.", "You swam well. Not far, but well."],
	"fish": ["Something under there is longer than you.", "The water got darker. On its own.", "You are not alone out here. You are lunch out here."],
	"fish_fin": ["That is a fin. There is more of it below.", "It is going round you. That is rarely a compliment.", "Now would be a good time to be on land."],
	"blocked:shell": ["Shut. They have heard about you.", "A mussel is mostly door. You have no key.", "It takes a mouth to open one."],
	# ---- somebody's home
	"growl": ["You are standing in somebody's home.", "That growl was the polite version.", "It lives here. You do not."],
	"home_free": ["Nobody lives here now. The bushes do not mind.", "The home is empty. So is its owner.", "A nice place. Recently vacant."],
	# ---- rain and the time of the year
	"rain": ["Rain. Clay is not fond of rain.", "Everything gets slippery now. Including you.", "Wet clay remembers every step."],
	"season:0": ["Spring. Everything is soft, including the enemies.", "Spring. The bushes are generous. Do not get used to it.", "Spring. Everybody is hungry and in a good mood about it."],
	"season:1": ["High summer. Dry, bright, and full of teeth.", "High summer. Long days. Long for whom is still open.", "High summer. The shade is taken."],
	"season:2": ["Late summer. The wind has started to practise.", "Late summer. The sky is getting ideas.", "Late summer. The grass has given up on being green."],
	"season:3": ["Autumn. It rains, and the evenings come early.", "Autumn. The hill is a slide now.", "Autumn. Even the leaves are leaving."],
	"season:4": ["The first frost. Hunger walks faster.", "The first frost. Those with fur are smug about it.", "The first frost. The berries are optional this year."],
	# ---- night, sky and others
	"night": ["Night. The hunters feel bolder.", "It gets dark. Some of them like that.", "The sun has left. So should you, probably."],
	"day": ["Morning. Most of you are still here.", "Light again. Count yourselves.", "The night is over. It was not personal."],
	"bird": ["Something large is looking for lunch.", "A shadow with intentions.", "Do not look up. Well, do."],
	"bird_dive": ["It has chosen.", "Coming down.", "Here it comes."],
	"bird_kept": ["It thought better of it.", "Dropped. Too spiky, or too much.", "The bird has standards."],
	"gust": ["The wind is about to have opinions.", "Hold on to something. Or each other.", "Weather incoming."],
	"gone:hunter": ["There are no more hunters. The grazers will not thank you.", "That was the last hunter. The bushes will feel it.", "The hunters are finished. Lunch has no predators now."],
	"gone:grazer": ["There are no more grazers. The hunters have only you now.", "The grazers are gone. Guess who is on the menu.", "Nobody else to eat. Think about that."],
	"win": ["So this is where the {x} were.", "An egg full of {x}. You had to bring your own.", "{X}. Exactly what you were missing, slightly late."],
	"win_last": ["The nest is empty. It is about your size.", "No egg. Only a place, kept free.", "Nothing is in it. Climb in."],
	"at_nest": ["The nest wants three of you. Call them.", "Nearly. Some of you are still on the way.", "It does not open for one."],
	"over": ["Nobody left to disappoint.", "The line ends here. It was a good line.", "That was all of you."],
	# ---- the flight over a new island: the egg, what lies before it, and you
	"arrive:egg": ["That egg has the part you are missing."],
	"arrive:barrier": ["Naturally, you need that part to get there."],
	"arrive:you": ["You are the {name} in the middle. Eat, lay eggs, and grow some teeth."],
	"arrive:last": ["The last nest. There is nothing in it."],
	"ahead:eyes": ["Mist, and holes in it. The holes are not marked.", "Mist. The ground has gaps and keeps them to itself.", "You could see the way across, with the right eyes."],
	"ahead:mouth": ["A hedge. It is all thorns and no gate.", "A hedge, shore to shore. It has never been bitten properly.", "Thorns. Somebody could eat their way through."],
	"ahead:legs": ["A cliff. The far side is up.", "A cliff. Everything you want is on top of it.", "Up is the only way on."],
	"ahead:arms": ["A rockfall. Somebody has to move it.", "Rocks in the way. They will not move themselves.", "A wall of boulders. It needs a hand."],
	"ahead:tail": ["A slope of wet glaze. Dignity is optional.", "Glaze, still wet. Nothing here stays standing long.", "A slippery hill. Balance would be a start."],
	"ahead:shell": ["An eye on a hill. It burns what it sees.", "Something on the hill is staring. It does not blink.", "An eye that burns. A thick skin would help."],
	"ahead:fins": ["A lake. Clay sinks.", "Water from shore to shore. You are made of clay.", "A lake. It is deeper than you are tall."],
	"ahead:wings": ["A canyon. The other side is not coming closer.", "A canyon. The bottom is a long way off, and quick to reach.", "A gap in the island. Legs will not do."],
	"ahead:spikes": ["A storm that never stops. Smooth things leave with it.", "Wind. It takes whatever does not hold on.", "The storm has been here longer than the island."],
	"ahead:feelers": ["A meadow with mouths under it.", "A quiet meadow. The quiet is the problem.", "Something under the grass is waiting to be stepped on."],
	# ---- first times
	"first_berry": ["Berries. The whole economy.", "Food. It keeps the lot of you alive.", "Eating is the start of everything."],
	"first_nut": ["A nut. Hard work, good pay.", "Crunch. Worth it.", "Nuts fill you up properly."],
	"first_meat": ["Meat. You did not ask who it was.", "That was someone. It is lunch now.", "A new diet. Nobody comment."],
	"first_jump": ["Briefly airborne.", "Look at you go. Briefly.", "Off the ground. Back again."],
	"first_hunter": ["Something is watching you eat.", "You have been noticed.", "That one has teeth and a plan."],
	"first_heart": ["A heart. They add up.", "The pack is content. Love is being saved.", "One heart. Frugal romance."],
	"first_wade": ["Wet feet. It gets deeper.", "The sea. It is mostly for looking at.", "Cold, salty and full of plans."],
	"first_swim": ["Webs. The coast just got longer.", "You float. Your breath does not.", "The long way round is open. Bring air."],
	"first_mussel": ["Mussels. The sea's packed lunch.", "Salty, chewy, free.", "Something soft that hides in a door."],
	"first_home": ["Stones on stones. Somebody marks its ground.", "Little towers, claw marks. That is a front door.", "The best bushes stand in the worst company."],
	"first_snap": ["The floor just tried to bite somebody.", "There are mouths in the ground.", "Watch your feet. Something else is."],
}

## what the rivals grew, per family, as the object of "have grown"
const GROWN: Array[String] = ["better eyes", "bigger mouths", "longer legs", "arms", "a tail", "thicker skin", "fins", "wings", "spikes", "feelers", "ears", "noses", "glands"]
const ANSWER_HUNTER: Array[String] = ["The hunters have grown {x}. You have been noticed.", "The hunters have grown {x}. It is about you.", "The hunters now have {x}. Congratulations."]
const ANSWER_GRAZER: Array[String] = ["The grazers have grown {x}. They would like to be left alone.", "The grazers have grown {x}. Lunch has read the news.", "The grazers now have {x}. Nobody asked them to."]

## the five times of a run, and what every barrier is called on the card between the islands
const SEASONS: Array[String] = ["Spring", "High summer", "Late summer", "Autumn", "First frost"]
const NUMBER: Array[String] = ["One", "Two", "Three", "Four", "Five"]
const PLACE: Array[String] = ["The mist", "The hedge", "The cliff", "The rockfall", "The glaze", "The stare", "The lake", "The canyon", "The storm", "The snappers"]
## what comes out of the egg, as a plural
const PART: Array[String] = ["eyes", "teeth", "legs", "arms", "tails", "shells", "fins", "wings", "spikes", "feelers"]

const POWERS := {
	"heat": "warm sight", "roar": "roar", "lash": "lash", "charge": "charge", "dome": "huddle", "dash": "dash", "lure": "lure", "echo": "shriek", "blow": "blow", "stink": "stink", "shock": "jolt",
}

## the first things to learn, one at a time, by device
const HINTS := {
	"walk": {"keys": "WASD  walk.   Mouse  look.", "pad": "Left stick  walk.   Right stick  look."},
	"eat": {"keys": "Click beside a bush to eat.", "pad": "X beside a bush to eat."},
	"call": {"keys": "Q  call the others.", "pad": "LB  call the others."},
	"nest": {"keys": "E on a ringed dish builds a nest.", "pad": "B on a ringed dish builds a nest."},
	"breed": {"keys": "Go home. E at the nest lays eggs.", "pad": "Go home. B at the nest lays eggs."},
	"cross": {"keys": "Follow the dashed egg. At least three of you have to get there.", "pad": "Follow the dashed egg. At least three of you have to get there."},
	"gather": {"keys": "Q  call the others to the nest.", "pad": "LB  call the others to the nest."},
}

const PROMPTS := {
	"breed": "lay eggs, {n} hearts", "nest": "build a nest, {n} hearts", "find": "dig it up", "grab": "pick it up", "drag": "drag the stone", "drop": "let go",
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
