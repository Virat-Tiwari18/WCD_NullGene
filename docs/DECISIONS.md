# Decisions

What was decided, when, and why. Newest day first. The pictures named here are in `docs/concepts/`.

## 31 December 2026: from a tech demo to a game you play with your own legs

**Why the change.** After playing the build of 29 December the verdict was: it lacks fun and challenge, it is more of a tech demo. You watched a herd run a course. Now you *are* the leader of a small pack.

| Question | Decision |
|---|---|
| What do you control? | The pack leader, third person, real time. The pack follows. If the leader dies you become the next one. |
| What does "the missing piece" mean? | Every island has a barrier. You fail at it, and the part you are missing appears as a dashed outline on your body. You must evolve it. Your species also has one family of parts it can never grow: its null gene. At the end the species itself is the missing piece of the last, empty nest. |
| How do you evolve? | Food first, then love. Eating fills the pack, a fed pack gives hearts, hearts pay for nests, eggs and one genetic step per generation. |
| Where do the new parts live? | In the young. When a youngling grows up (about a minute, faster if it eats) you become it. So guarding the young is how you evolve. |
| What costs clay? | Only adding a new part. Shaping, stretching and thickening is free, but every shape trades something: long legs are fast but easy to blow over, a big body is strong but hungry. |
| Who else lives there? | One hunter species and one grazing species per run. Everybody eats from the same larder. Whenever you breed, they breed too and answer your last trick with a part you can see. |
| Prey or predator? | Never asked. It follows from what you eat and what you grow. |
| Intelligence | Grows by itself with every generation and unlocks sticks, stones, roars and heat sight. No separate part, no cost. |
| Stamina | Shown by the animal (it pants, its tongue hangs out) and by one thin line under the leader. |
| Families of parts | Thirteen. Five senses: eyes, ears, nose, mouth, feelers. Limbs: legs, arms, tail, fins, wings. Defence: shell, spikes, glands (poison, stink, electric shock). |
| Bodies | Anything goes: any number of limbs, also uneven. Walking is worked out from the body (inverse kinematics), nothing is a recorded animation. |
| Hazards | Random, but every island tells you which to expect and every one is announced. |
| Day and night | Every few minutes it gets dark and the hunters get bolder. |
| The planet | The islands lie on one small clay planet: flat underfoot, a ball when the camera pulls out. Seen between islands, in the ending, and whenever you zoom out. |
| Tone | Cute with dry, dark humour. Clay splats, never blood. |
| After the deadline | A mode where players make their own worlds and stories. |

### Look of the animals
References from Spore were used only for how free the bodies are. Nothing may look as if it came from Spore. Our own language: flat strong plasticine colours, soft thumbprints, big white eyes with black pupils under caps of clay, stubby pebble teeth.

| Concept | Verdict |
|---|---|
| `c2_growth` a ball that becomes somebody over four generations | Yes. The whole game is built on this idea. |
| `c2_stack` | Yes, for its weirdness. All its eyes should blink at once. |
| `c2_flyer` | Yes. |
| `c2_blob`, `c2_parts` | Yes, the reference for material and simplicity. |
| `c2_climber` | Used for how limbs join the body. |
| `c2_hunter` | Good weirdness, but must speak our visual language. New hunters: `c3_hunter_*`. |
| `c2_brute` | No. Straight out of Spore. |

Second round, made after those verdicts (31 December) and used as the reference for hunters, senses and glands:

| Concept | What it is for |
|---|---|
| `c3_hunter_suitcase` | A hunter whose whole head opens like luggage. |
| `c3_hunter_many` | A long hunter with a row of eyes on its back that blink at once. |
| `c3_hunter_folded` | A hunter that walks like a bridge and looks at you upside down. |
| `c3_ears`, `c3_nose` | Two of the five senses, big enough to be a handicap in the wind. |
| `c3_poison`, `c3_shock` | The special glands: chimneys that stink, coils that sting. |
| `c3_family` | The young that follow the grown one and carry the next step. |

`engine_*.jpg` are pictures from the running game, made the same night: bodies grown from a seed by one melted field of clay (metaballs) with bones inside.

## 31 December 2026, early morning: the look, the sea, and what else goes in

Shown first as pictures and a clip from a look study made of the real game (`tests/look_next/`), then chosen.

| Question | Decision |
|---|---|
| Which look? | C, "painted clay": three soft steps of light, painted edges, a thin dark outline, thumbprints, paper grain. A (stop-motion set) and B (storybook) stay in the study. |
| Fur? | Combed into the clay, with a light short fringe on the outline. One species in three has it. Everybody else stays smooth clay. |
| Water | Every island lies in a real sea with a shelf, foam, sunken rocks and other islands on the horizon. The planet between the islands is mostly ocean. |
| What is the sea for? | Everybody can wade at the edge. Webbed feet swim round a barrier: a second way past it that costs breath, and the young cannot follow. |
| What ends the world? | Nothing invisible. A really big fish lives further out and eats whoever swims too far. First a shadow, then a fin, then the mouth. |
| Animation | Flinch when hit, ear flicks and tail swishes, splash rings, wings whose tips lag. |
| Behaviour | A hunter keeps a home: rich bushes, little cairns round it, a growl before it comes. Go round it, sneak, or wait until it is out hunting. |
| Sound | A low pulse you feel before you see the hunter that stalks you. |
| Weather | A sun that moves, rain that wets the clay, one season per island from spring to the first frost. |
| Table | After a genetic step the animal trots a lap on the table and shows what it is good for. |
| Left out, on purpose | Collision of tails and tentacles, three random upgrades to pick from, full natural selection, scored decisions of every animal, a radar of numbers, flat stand-ins for far animals. |
| Controls | Space jumps and glides. F or the right mouse button uses the special part. Tab makes you a grown young one. The old generation stays with the pack and walks past at the end. |
| What comes out of the last nest of an island? | The part that was missing there, modelled in clay as on the table, with its dashed drawing on the egg. The pack turns to it and hops. |
| Next (06:18) | One curated experience from the first start to the ending, then a zip with the Windows build and its documents, ready to upload. |

### One journey from start to end (07:00 to 08:00)

| Question | Decision |
|---|---|
| What does somebody see who starts the game for the first time? | A chosen first journey: the word `star281`, a yellow Zewump that can never grow arms, and the hedge, the lake, the storm, the glaze and the canyon. It stays until a journey is won or three are lost. After that every word is a new one. |
| How is an island introduced? | A card under the planet with its name, season and one dry line. Then one flight from the egg back over the barrier to the pack. Any key hurries it. |
| How gentle is the start? | The first island of the first journey is always a gentle one. Lessons are given once per journey. |
| What happens when an egg opens? | The pack walks into a ring round the nest, the part that was missing rises out of the shell, and the line says so. |
| Nests | Braided from three rolls of clay that go over and under each other. |
| How does it end? | The ancestors walk past, the last one climbs into the empty nest, and the missing letter of the title comes home in the colour of your clay. |
| What may not happen? | Being stuck with a full pack. Followers close up at the far nest, lakes have low shores, one slides round the watcher, and after 25 seconds of waiting the nest opens for those who are there. |
| Documents in the zip | A read me, a design document as PDF (`docs/book/`, printed by `docs/book/make.sh`), and the licences of the engine and the type. |

### Tutorial, text and copy (31 December, 08:00 to 09:00)

| Question | Decision |
|---|---|
| Which version is handed in? | The leader version. The old build stays untouched as a fallback. |
| What is the first thing on the screen? | A plain card that says "A game by Virat Tiwari" and nothing else. Then the title. |
| How does somebody know how to start? | One dark Start button under the clay (Continue with a saved run). Tutorial, Start over, Settings and Quit are smaller. |
| How is the game explained? | A tutorial island (`RunPlan.LESSON`, `src/wild/lesson.gd`): twelve tasks, one at a time, with a marker. It opens the first time and can be skipped or replayed. Nothing of it is saved. |
| Things popped in and out of the ground | Land and plants stand from the start in white clay. Only their colour spreads. Plants in front of the camera lean aside. |
| The pack looked odd behind the leader | Feet follow the real movement of a body, places follow a soft heading, followers match speed. The camera looks over whoever stands right in front of it. |
| Text was hard to read | One writer for all text (`src/ui/ink.gd`): dark ink on its own paper, at least 20 px at 1080p, contrast at least 4.5 to 1. `tests/ink_test.gd` checks it. |
| Tone of the text | Plain sentences: what happened and what to do. The dry one-liners are gone. |
| Ending | "You were the missing piece", then the credits. No count of islands, generations and losses. |
| Credits | Virat Tiwari, Winter Capstone Project, Digis and IITGN. Godot and Blender first, then the AI models, then "Code written with AI", then Spore as inspiration. |
| What the parts promise | The one line per part at the table is written plainly and checked against the rules. The throwing arm promised longer throws and did not have them. Now it throws twice as far. |
| Which version is the main one on GitHub | The one that is handed in. `main` was moved forward to it on 31 December. The first version stays on branch `first-version`. |

### For somebody who has never played (31 December, 11:00 to 14:00)

| Question | Decision |
|---|---|
| Who should be able to play it? | Also somebody who has never played a game. This is about how confusing it is and has nothing to do with how hard it is. |
| Which controls? | WASD and the mouse stay. They are explained better, and the camera helps more. |
| Who gets the simple version? | The game asks once at the start: "Have you played games like this before?" It can be changed in the settings. |
| What does the game do for a new player? | It always shows the next step, with one line and one arrow on every island. The pack, jumping, running and the switch to the young one stay in the player's hands. |
| How long is it for a new player? | Tutorial, three islands, then the ending. |
| What if a new player loses? | Easy mode as it is. |
| Whose run is it? | New players have their own saved game, so the run of whoever owns the computer is not touched. |
| Icon | A: the purple animal, smiling, on yellow. |
| Splash screen | 1: five animals looking up from the bottom edge, with the name of the game and "A game by Virat Tiwari" in the look of the title. |

### Teach through play, and make every choice interesting (31 December, 14:00 to 17:00)

| Question | Decision |
|---|---|
| How does the game explain itself? | Pictures first, words if somebody is stuck. The card shows the keys and an arrow. The sentence comes after about ten seconds without progress. A thought bubble shows the missing parts. |
| For whom? | For everybody, also for people who play a lot. |
| What makes the choice of a part interesting? | Every barrier has two answers that play differently. Both appear as dashed outlines on the body, and both are marked at the table. |
| Which are the second answers? | Mist: ears. Hedge: a shell. Cliff: arms. Rockfall: jaws. Wet slope: claws. Stare: stink glands. Lake: long legs. Canyon: spring legs. Storm: a shell. Snappers: stink glands. |
| What makes a place for a nest interesting? | Three kinds. Berry canes make more hearts, a ring of stones keeps hunters and the bird away, warm ground makes the young grow faster but attracts hunters. |
| What makes laying eggs interesting? | Two strong young or five weak ones. |
| How are mutations chosen? | Three living animals stand on small pieces of land and show what the change does to them. The sentence appears when one is chosen. |
| Dashed lines were too strong | All of them are thinner and more transparent, on the animals, the ground, the egg, the planet and the table. The outline on the body is clear for six seconds after a failure and at a nest, then faint. |
| Running through the lake in easy mode | Not possible any more. The lake needs fins, long legs or hollow bones. |

### Hands on: after the owner played it (31 December, 20:00 to 22:00)

| Question | Decision |
|---|---|
| The cliff could be climbed slantwise | Nobody gets up without the right part, from any angle, running or jumping. They slide back down (`WildSim._wall`, checked by `tests/cliff_probe.gd`). |
| How is an animal made? | It starts with a bare body and no parts, also no legs, eyes or mouth. Parts are dragged from the tray to where they should be, moved by dragging, and pulled off by dragging them away. |
| How many legs? | As many as you like, each where you put it. A foot can be dragged to where it should stand. Legs that stand close together get thinner and step one after another. |
| Colours and patterns | Twelve body colours, twelve pattern colours, nine patterns and fur, chosen at the table. |
| When does the tutorial speak? | Only when somebody is stuck. Every step has its own patience, and progress takes the hint away again. |
| Eating and attacking on one button | Two buttons. E eats, the left mouse button attacks. On a gamepad B eats and X attacks. |
| Hurt, eating and attacking were hard to feel | A bite is drawn as a sweep in front of the mouth, the game stops for a moment on a hit, whoever is hit flashes red and flinches, the edge of the screen turns red, eating has crumbs, chewing and a sound. |
| Bushes on the second island fell without a reason anyone could see | They lean away and shake when somebody without the part comes close, and a bubble shows the parts that help, with a tick for the one you have. They break into pieces only for somebody who can do it. |
| Clouds moved with the camera | They belong to the planet and turn with it. |
| Dashed lines | Thinner and fainter again, everywhere. |
| How many broods for the part an island asks for? | One. Before, the first brood only had the small version of the part, which did not help yet. |
| What goes into the zip? | The game, the licences of the fonts and the engine, and the read me, which links to the repository. The documentation is in the repository and in Figma. |
| Some islands could be passed without the right part | Whoever has neither of the two answers is thrown back in the middle of the barrier, loses some health and sees the part that is missing. Followers without it step back out and wait in front (`WildSim._kept_out`, checked for all ten barriers by `tests/barrier_probe.gd`). |
| Hunters were not dangerous enough | There are two to four on an island instead of one to three, they come closer faster, chase longer and give up later. In easy mode they also set out sooner, bite harder and rest less. The easy mode part of this is replaced on 1 January 2027, see below. |
| What comes first when the game is started for the first time? | The tutorial. "Start over" is only there when something has been played. This version keeps saves of its own (`wild_run.json`), so it starts like that on every computer, also where an older version was played. |
| Which version is the main one? | This one. The owner said yes on 31 December at 22:44, and `hands-on` was merged into `main`. |
| Later, after the deadline | A mode where players make their own worlds. |

### After the hand-in: the way to itch.io (1 January 2027)

| Question | Decision |
|---|---|
| Which cover? | The animals of the splash screen, with the missing "e" of the title filled in and in colour. |
| What does it cost? | Nothing. Donations are optional. |
| One launch or two steps? | Two. First version 1.1 with fixes, tuned difficulty and deeper parts. The open world follows as a big update. |
| When does the page go up? | The game is built first. The page is filled in and uploaded after that. |
| How much depth in the parts goes into 1.1? | Steps that did nothing are repaired, weak and strong parts are evened out, every family gets a use in crossing, eating, fighting and moving about, the third steps get a price, and six pairs of parts make a third thing (Skim, Ball, Dig, Thorn throw, Eel, False call). A pair never opens a barrier. |
| Some islands could already be passed on arrival (48 % of random journeys had one) | A random journey changes its order so that every island asks for something new. The first journey stays as it is. |
| The nose opened nothing | It is the second way past the snappers. The stink cloud keeps the stare. |
| Which open world? | One sea with the islands in any order round the last nest, built in stages: first life beside the way on the islands of today, then wider islands. After that the owner plays it and decides whether the islands are joined. A small round planet was turned down: nearly a new game, and the pacing would be lost. |
| What made journeys hard, measured with a bot that is late and clumsy | Holes, ponds and starting again beside the hunter, more than hunters. With the part for them, holes and snappers no longer kill: the one you steer sways on the rim first, followers keep away. A pond washes an animal back and costs a third of its health. After everybody died, a hunter at the nest is put away from it. |
| How hard is each island? | A gentle start, a first peak on the third, a rest on the fourth, the finale on the fifth. Island 1 to 5 have 2, 2, 4, 2, 4 hunters, and their bite and the time before their first hunt follow the same shape (`RunPlan.HUNTERS`, `FIERCE`, `HUNT`). A journey starts with three hearts, two in easy mode, on the first journey and on the practice island. |
| Easy mode and hunters (the owner's decision, 1 January 2027) | Hunters are gentler in easy mode than in normal. Easy mode hunts eight seconds later and bites softer than normal: harm is three quarters. There is one hunter more to replace the fallen (never more than four), but not on the first island. Before, easy mode hunted sooner. |
| Which mutations had no price? | Sticky is easier to bite, Loud is found from further off by hunters, Dull skin sees less far. |
| Which parts were too weak or too strong? | Thick skin, warts, spikes, burrs, the whip and the trunk are stronger, the shell and the chance that warts scare a hunter off are smaller. Wide eyes soften a bite from behind and see a little less far. |
| Five changes on the screen, seen as pictures | Yes to all: a card for the first animal, a dark mouse with arrows in the first task, a ring for the leader's health, words on the egg buttons, and "Island 3 of 5" with the colour of the animal at Continue. |
