# Null Gene: design notes

**Status: finished.** This describes the game as it is handed in on 31 December 2026. The illustrated version is the [design document (PDF)](Null%20Gene%20design%20document.pdf). The reasons behind it are in [DECISIONS.md](DECISIONS.md), the scripts in [CODE.md](CODE.md).

You lead a small pack of clay animals in third person across five islands on a small clay planet, or three if you are new to games. Each island has one barrier across the way. When you fail at it, the part you are missing appears as a dashed outline on your body. You feed the pack to get hearts, pay for nests and eggs with them, and grow that part in your young.

The first version (29 December), where you shaped a species and watched fourteen of them walk an island alone, is described in [DESIGN_HERD.md](DESIGN_HERD.md). Its pictures are in `docs/captures/`.

## 1. The idea and the core loop

The first version felt more like a demo than a game, because the player only watched. So the player became one of the animals.

1. **Try.** Walk the pack from the nest at one end of the island towards the egg at the other end.
2. **Fail.** A barrier runs from coast to coast. Without the right part you are thrown back, burned, bitten or stopped.
3. **See what is missing.** Two parts would help, and they work differently. Both appear as dashed outlines on your animal and as pictures in a thought bubble.
4. **Eat.** Berries, high berries, nuts, mussels or meat. A fed and calm pack makes hearts.
5. **Nest and eggs.** Three hearts build a nest closer to the barrier, on one of three kinds of ground. Four hearts pay for eggs, three in easy mode.
6. **Shape.** At the table you drag the missing part onto the body, reshape it as much as you like, and lay two strong eggs or five weak ones. One brood with the right part is enough.
7. **Guard.** The young carry the new part. They are grown after 85 seconds, sooner if they eat. Then you can become one of them.
8. **Cross.** Get past the barrier and bring three of your pack to the egg. Nobody gets through without one of the two answers.

If the leader dies, the next one in the pack takes over. If everybody dies, three more hatch at the last nest. That is free once, twice in easy mode. After that it costs three hearts, two in easy mode.

One of the first ten families of parts can never grow in your species. This is its **null gene**. The nest at the end of the fifth island is empty, and your species is the missing piece.

### Making an animal

A journey starts at the table with a bare body: no legs, no eyes, no mouth, and five balls of clay. The parts are put on by hand.

- **Drag a part from the tray** to where it should be. Drag it again to move it, or away from the body to take it off.
- **As many legs as fit.** The first pair costs clay, more of the same part are free. Each leg stands where it was put, and its foot can be dragged to where it should stand. Legs that are close together get thinner, and four or more rows step one after another.
- **Looks.** Twelve body colours, twelve pattern colours, nine patterns and fur. They are free.

![The bare body, eyes and a mouth, legs, colours and stripes](book/img/birth.jpg)

**Tone:** cute, with some dark humour in what happens rather than in the text. Clay splats, never blood. The text says what happened and what to do.

### The first journey

The first journey is the same for everybody (`RunPlan.FIRST`): a Zewump that can never grow arms, and the hedge, the lake, the storm, the wet slope and the canyon, one per season. It stays until somebody wins it or loses three times. After that every journey comes from a new word.

### The tutorial

A small island with one cliff (`RunPlan.LESSON`, `src/wild/lesson.gd`). Twelve tasks, one at a time. Each one is a picture of the keys and an arrow that shows where. The card and the sentence come only if somebody is stuck. Every step has its own patience, from 5 to 12 seconds, and progress takes the hint away again. It covers walking, jumping, calling the pack, eating, hearts, building a nest, fighting a hunter, failing at a barrier, growing a part, switching to the young one and reaching the egg. It takes about three minutes, cannot be lost and can be played again from the title. It is the first thing that starts on a computer where the game has not been played. People who have played games before can skip it.

### For people who have never played a game

The rules stay the same. What changes is how much a player has to know, remember and do at the same time.

- **One question at the start.** "Have you played games like this before?" Whoever answers "No, this is new to me" gets everything below. It can be changed under Settings, New player help.
- **One thing at a time.** The tutorial has fifteen tasks instead of twelve, and each one asks for a single action. After each one a short "Well done" shows that it worked.
- **The keys are drawn.** The card at the top shows a small keyboard and a mouse, with the keys that are needed now marked dark.
- **The next step on every island.** The same card stays after the tutorial (`src/wild/guide.gd`) with the keys and one arrow. Words come only after about ten seconds. The steps are: see what is in the way, eat, build a nest, lay eggs, wait for the young, become one of them, cross, call the others. Everything else that is normally written on the screen is hidden.
- **The camera helps.** Holding W is enough to get to the arrow, because the camera turns towards it. The mouse is slower and the scroll wheel does nothing.
- **At the table** arrows point at the two parts that help and then at the two nests of eggs. There is always enough clay for either part.
- **A shorter journey.** Three islands with the hedge, the lake and the wet slope, then the same ending. Easy mode is on.
- **Its own saved game**, so two people can use the same computer.

To check this, a test plays the real game and does only what the card shows: it presses only the keys that are drawn and never moves the mouse to look around. It reaches the ending.

### The choices

Each choice has two or three answers that are all good for something. The player sees them before reading about them.

| Choice | Answers |
| --- | --- |
| Which part gets you across | Two per barrier, see the table in section 4 |
| Where the nest goes | **Berry canes:** hearts come one and a half times as fast. **A ring of stones:** no hunter and no bird takes anybody there. **Warm ground:** the young grow up in about half the time, but hunters smell it and come sooner |
| Which eggs | **Two strong ones:** bigger, almost twice the health, a harder bite, grown in half the time, and one heart is left over. **Five weak ones:** more lives, but small, with two thirds of the health, and all of them are hungry |
| Which mutation, after an island | Three living animals that already have it. A quick one is narrow and runs, a fat one is wide and eats, one with hollow bones bobs on water. Each has a price: sticky is easier to bite, loud is found by hunters, dull skin sees less far |

## 2. How it looks and reads

- **Painted clay.** Three soft steps of light, painted edges, a thin dark outline, thumbprints and paper grain. Strong flat colours, big white eyes under caps of clay.
- **A dashed line means missing.** The lines are thin and half transparent, so they stay part of the clay world. The outline on the body is clear for six seconds after a failure and at a nest, and faint the rest of the time. They mark the letter in the title, the part on your body, the free nest sites, the null gene on the table, the islands you have not reached.
- **Unexplored land is white clay.** Ground and plants stand there from the start. Their colour spreads as the pack walks through.
- **Text.** `Bagel Fat One` for names and `DM Mono` for lines. Every word is dark ink on its own piece of paper, never below 20 px at 1080p, with a contrast of at least 4.5 to 1. In play a picture comes first: the keys, a thought bubble, the sign over a nest place.
- **The splash screen and the icon.** The name with its missing letter, "A game by Virat Tiwari", and five animals that look up from the bottom edge, blink and duck away. The name stands exactly where the title shows it, so one becomes the other. The icon is one of the five, purple on yellow.
- **Few signs.** The number of hearts and one dot per animal. Hungry animals droop, tired ones pant.
- **Spore** was the reference for how free a body can be. Nothing should look as if it came from there.

![The painted look on the island at dusk](book/img/dusk.jpg)

![Approved growth concept: a clay ball becomes somebody over four generations](concepts/c2_growth.jpg)

## 3. Thirteen families of parts

The numbers are in `src/wild/kin.gd`. Each family has three steps. The third one depends on what the pack has been eating: mostly meat gives the hunter version, mostly plants the grazer version. Each step costs one ball of clay more than the one before.

| Family | Step 1 | Step 2 | Step 3 (hunter / grazer) | Clay (1 / 2 / 3) | What it does | Barrier |
| --- | --- | --- | --- | --- | --- | --- |
| Eyes | Spots | Eyes | Hawk eyes / Wide eyes | 1 / 2 / 3 | See further. Step 2 sees the holes in the mist. Step 3 sees body heat (`F`), or softens a bite from behind, at a slightly shorter view | The mist |
| Mouth | Lips | Jaws | Fangs / Grinder | 1 / 2 / 3 | Bite and eat faster. Step 2 chews thorns and cracks nuts. Step 3 bites twice as hard, or plants fill twice as much | The hedge |
| Legs | Short legs | Legs | Claws / Springs | 1 / 2 / 3 | Faster. Step 2 climbs. Step 3 pounces much further, or leaps (also over the canyon) | The cliff |
| Arms | Stumps | Arms | Grip / Throwing arm | 2 / 3 / 4 | Reach high berries. Step 2 drags stones away. Step 3 holds what it bites, or throws stones twice as far | The rockfall |
| Tail | Bud | Tail | Whip / Larder tail | 1 / 2 / 3 | Turn faster. Step 2 keeps its balance on wet slopes. Step 3 lashes out (`F`), or gets hungry much more slowly | The wet slope |
| Shell | Thick skin | Shell | Ram / Dome | 2 / 3 / 4 | Bites hurt less: thick skin a little, the shell a lot. Step 2 stands the stare. Step 3 charges (`F`, breaks stones), or covers the pack (`F`) | The stare |
| Fins | Webs | Fins | Dash / Dive | 1 / 2 / 3 | Sink more slowly. Step 2 swims. Step 3 has a burst of speed (`F`), or dives: crouch while swimming and neither hunters nor the big fish find it, at the cost of more breath | The lake |
| Wings | Flaps | Wings | Swoop / Sails | 2 / 3 / 4 | Jump further. Step 2 glides. Step 3 bites twice as hard from the air, or rises in any strong wind, also in the storm | The canyon |
| Spikes | Bristles | Spikes | Horns / Burrs | 2 / 3 / 4 | Hold on in gusts. Step 2 stands a storm and hurts whoever bites. Step 3 knocks others over, or hurts whoever bites much more | The storm |
| Feelers | Whiskers | Feelers | Lure / Song | 1 / 2 / 3 | Earlier warnings. Step 2 notices snappers. Step 3 draws grazers near (`F`), or makes hearts faster | The snappers |
| Ears | Ear holes | Ears | Bat ears / Fan ears | 1 / 2 / 3 | Hear danger sooner. Step 2 hears hunters sneaking. Step 3 shows what is hidden (`F`), or calls across the island | None |
| Nose | Nostrils | Nose | Bloodhound / Trunk | 1 / 2 / 3 | Smell berries. Step 2 smells buried things, and the snappers. Step 3 follows animals, or reaches high and blows others over (`F`) | The snappers (second answer) |
| Glands | Warts | Stink | Poison / Shock | 2 / 3 / 4 | Taste awful: a hunter may let go. Step 2 makes a stink cloud (`F`). Step 3 has a poisonous bite, or an electric jolt (`F`) | None |

**What the third steps cost.** Count the hunter's third steps less the grazer's, from -2 to 2. Meat fills 20 % more for each step towards the hunter and plants 20 % less, and the other way round for the grazer. A hunter is run from 20 % earlier by the grazers. A grazer is let walk among them, and hunters see it inside a herd only 0.8 as far. A mixed body stays at 0. At the table a bone or a bush beside the third dot grows with it, and the bits that fall while it eats are larger or smaller.

**A use for every family.** Eyes: ripe bushes, nests and finds glint up to 14 m. Fins (step 1): a mussel fills 1.5 times as much. Glands (step 1): grazers leave the bush the leader ate from last. Wings: high berries are taken while gliding past. Legs: a kick brings down a berry that hangs too high. Ears: crouching still for a second marks everybody within 10 m for 3 s. Feelers: ripe food is felt at night, 8 m. Nose: the way back to the newest nest hangs in the air. Arms: at the bottom of the canyon it catches the edge and is put back unhurt. Shell: hunters leave a crouched meal alone. Spikes: a grazer that bumps in leaves a portion. Mouth: E carries a piece of meat, and at a nest it is put by and does not spoil.

With more than one special the key for it (`F`) picks what fits: against a hunter close by the one that keeps it off, in water the dash or the jolt, near grazers in peace the lure, at the mist the shriek. `R` goes to the next one, and that choice then stands for 20 seconds.

### Two parts make a third thing

Both parts at step 2 or higher. It costs no extra clay, and it never opens a barrier. At the table a thin dashed thread hangs between the two pictures while one half is on and the other can still be paid, and a clay rope when both are on.

| Pair | Parts | What it does |
| --- | --- | --- |
| Skim | Wings + Fins | Jump while swimming: out of the water and into a glide. The big fish starts counting again |
| Ball | Shell + Tail | Crouch and run: rolls for 1.4 s, fast, nothing bites, knocks down whoever it hits |
| Dig | Nose + Arms | Five larders under dark mounds, off the way. Food for the leader and the pack, once each |
| Thorn | Arms + Spikes | With nobody in reach of a bite, the attack throws one of its own spikes, 6 m |
| Eel | Fins + Shock | In water the jolt reaches 3 m and sends the big fish away for 25 s |
| False call | Ears + Mouth | Crouch and call: hunters within 14 m go to look 8 m ahead. Each falls for it twice on an island |

### Clay, hunters and grazers per island

| Island | 1 | 2 | 3 | 4 | 5 |
| --- | --- | --- | --- | --- | --- |
| Clay | 7 | 9 | 11 | 12 | 14 |
| Hunters at the start | 2 | 2 | 4 | 2 | 4 |
| Bite of the hunters, times | 0.85 | 0.9 | 1.35 | 0.9 | 1.3 |
| Seconds before their first hunt | 50 | 42 | 28 | 45 | 26 |
| Grazers at the start | 5 | 6 | 6 | 7 | 7 |
| Bird | no | yes | yes | yes | yes |

The third island is the first peak, the fourth a rest and the fifth the finale. A hunter bites 1.3 times its species' bite, times the number above. In easy mode harm is three quarters, the first hunt comes 8 seconds later, and from the second island on a lost hunter is replaced until there is one more than at the start, never more than four. A journey begins with three hearts, two in easy mode, on the first journey and on the practice island.

### Shape is free, but it changes how you play

- **A heavy body** takes less harm, stands firmer in wind and carries more food. It is slower and gets hungry sooner.
- **Long legs** are faster. They make the body taller and a little hungrier.
- **A tall body** sees further and reaches high berries. The wind catches it more easily.

### What a generation learns

These come by themselves and cost nothing (`Kin.WITS`).

| Generation | What is new |
| --- | --- |
| 2 | The pack crouches by itself in strong wind |
| 3 | Throwing stones, if the species has arms |
| 4 | Roaring, if it has a mouth |
| 5 | The pack attacks from two sides |
| 6 | Seeing body heat, if it has eyes |
| 7 | The pack walks around holes |

## 4. The ten barriers

A journey uses five of the nine barriers that your null gene leaves over. The stare, the snappers, the storm and the mist never come first, and the mist and the snappers never follow each other, because both hide something.

Two parts get you past each one. They differ in what they cost, how fast they are and what else they are good for.

Without either of them nobody gets through, from any angle, running or jumping. The leader is thrown back in the middle of the barrier, loses some health and sees the missing part. Followers without it wait in front. At the hedge the branches lean away and shake when somebody comes close, and break into pieces only for somebody who can do it.

| Barrier | What it does | First answer | Second answer |
| --- | --- | --- | --- |
| The mist | Fog over a field of holes | **Eyes** see every hole from far away | **Ears:** call, and the echo shows the holes for a few seconds |
| The hedge | Thorns from coast to coast | **Jaws** chew a gap that everybody can use | **A shell** pushes slowly through. Only those who have one get across |
| The cliff | A steep ridge. You slide back | **Legs** walk up | **Arms** climb slowly, hand over hand |
| The rockfall | A line of heavy stones | **Arms** drag one out of the way | **Jaws** crack one with many bites, which makes you hungry |
| The wet slope | You slide back down | **A tail** keeps the balance | **Claws** (legs, step 3) dig in and walk straight up |
| The stare | A watcher on a hill burns whatever its beam finds | **A shell** hardly burns | **Stink glands:** a cloud hides everybody for a few seconds |
| The lake | Clay sinks in deep water | **Fins** swim across, and out into the sea | **Long legs** wade through slowly |
| The canyon | Too wide to jump | **Wings** glide over it | **Spring legs** (step 3) leap it |
| The storm | Wind from the front throws you back | **Spikes** hold on and walk through | **A shell:** crouch, and each gust goes over you |
| The snappers | Mouths hidden under the grass | **Feelers** notice them, and you walk around | **Nose:** you smell where they are buried and walk around them |

Fins open a second way past every barrier: through the sea. It costs breath, and the young cannot follow.

| | | | | |
| --- | --- | --- | --- | --- |
| <img src="book/img/b0.jpg" width="190" alt="The mist"> | <img src="book/img/b1.jpg" width="190" alt="The hedge"> | <img src="book/img/b2.jpg" width="190" alt="The cliff"> | <img src="book/img/b3.jpg" width="190" alt="The rockfall"> | <img src="book/img/b4.jpg" width="190" alt="The wet slope"> |
| The mist | The hedge | The cliff | The rockfall | The wet slope |
| <img src="book/img/b5.jpg" width="190" alt="The stare"> | <img src="book/img/b6.jpg" width="190" alt="The lake"> | <img src="book/img/b7.jpg" width="190" alt="The canyon"> | <img src="book/img/b8.jpg" width="190" alt="The storm"> | <img src="book/img/b9.jpg" width="190" alt="The snappers"> |
| The stare | The lake | The canyon | The storm | The snappers |

## 5. Who else lives there

- **One larder.** Eighteen feeding places for everybody. A portion grows back in about 46 seconds, 36 in easy mode, faster in spring and in the rain.
- **Rivals.** One species of hunters and one of grazers per journey, sometimes one you played before. Whenever you lay eggs, both answer with a part you can see. If you grow a shell, the hunters get a bigger mouth.
- **Numbers follow food.** Grazers and hunters that eat well have young.
- **Hunters have homes**, marked with stacked stones, where the best bushes grow. They growl before they attack, and a low pulse warns you when one is stalking you. They go for the young first. With the part for the holes or the snappers, the one you steer sways on the rim first and followers keep away, so danger comes from hunters and choices. A pond washes an animal back to dry ground and costs a third of its health. A healthy pack of five beats a single hunter in about eight of ten fights, so the danger is being alone or being few.
- **Eating and attacking** are two different buttons, `E` and the left mouse button. A bite is a visible sweep in front of the mouth, the game stops for a moment on a hit, whoever is hit flashes and flinches, and the edge of the screen turns red on the side the bite came from.
- **The bird** circles from the second island on, then dives at somebody at the edge of the pack.
- **The fish** is the border of the map. First its shadow, then its fin, then its mouth.
- **Night.** A day lasts 190 seconds. In the dark hunters are bolder and hearts come more slowly.
- **Weather and seasons.** One season per island, from spring to the first frost. Rain makes slopes slippery.
- **Mutations.** After an island you pick one of up to three small changes, such as "Much faster, but hungry sooner". Three living animals show them (`src/wild/changed.gd`).

## 6. How a body is made

Bodies use one procedural pipeline across all species and limb counts (`src/flesh/`):

1. **Design (`design.gd`):** a spine of 3 to 9 soft balls `(y, z, radius, width)` plus up to 16 parts across the 13 families, each placed at spine parameter `u` with direction `d`, side (`PAIR`, `RIGHT`, `LEFT`, `MIDDLE`), length `l`, thickness `t`, and bend `b`. Six body plans (`climber`, `stack`, `flyer`, `hunter`, `brute`, `blob`) start as a round infant ball and grow toward their target plan over generations until moulded by hand.
2. **Smooth clay field (`flesh_baker.gd`):** the spine and soft limb chains become tapered round cones merged via smooth minimum (`K_SPINE = 0.06` along the spine). Shells form an analytical cap over the back. Hard pieces (teeth, claws, horns, fans, lids, eyes, warts, chimneys, shock coils) are swept meshes.
3. **Dual surface net (`_net()`):** a flood-filled grid extracts a single closed skin mesh at `DRAFT` (`0.066` m), `HERD` (`0.046` m), or `FINE` (`0.031` m) cell size, exploiting bilateral symmetry (`_even()`) when left and right match. Vertex colours encode second colour/shell (`r`), pale clay/belly/teeth (`g`), mouth interior (`b`), and paws (`a`); `CUSTOM0.w` tags hard pieces (`1.0`) and glands (`2.0`).
4. **Live IK motion (`flesh_body.gd`):** zero recorded animation. Every bone rests unturned off the root. Each frame, feet plant on ground height and step by distance walked; two-bone analytical IK (`FleshBaker.knee_of`) places knees and elbows; spring chains trail tails, stalks, ears, and trunks; eyelids blink and jaws open to chew, pant, bite, or speak.

![In-engine growth of a yellow stalk-eyed species from ball to biped](concepts/engine_gen_f5_1.jpg)

![In-engine body baked with spots, feelers, wings, glands, teeth, and claws](concepts/engine_parts_glands.jpg)

## 7. Concepts and verdicts

First round (`docs/concepts/c2_*`):

| Concept | Verdict |
| --- | --- |
| `c2_growth` | Yes. The game is built on a ball that becomes somebody over the generations. |
| `c2_stack` | Yes, for its weirdness. All its eyes blink at once. |
| `c2_flyer` | Yes. |
| `c2_blob`, `c2_parts` | Yes. The reference for material and simple shapes. |
| `c2_climber` | Used for how limbs join the body. |
| `c2_hunter` | Reworked into the `c3_hunter_*` pictures. |
| `c2_brute` | No. It looked like Spore. |

Second round (`docs/concepts/c3_*`): hunters whose head opens like a suitcase, with a row of eyes on the back, or folded like a bridge, big ears and noses, glands that stink or sting, and the young following the grown one. They were the reference for the body plans and parts in the game.

`engine_*` in the same folder and everything in `docs/progress/` are pictures from the running game while it was built.

## 8. How it was checked

- **Bots** play whole journeys without a window. With the numbers of 1 January 2027 a bot that plays like a person won 15 of 16 journeys at the normal setting, 8 of 8 in easy mode and 8 of 8 as a new player, about 12 minutes each. At the normal setting it lost 2.1, 2.9, 4.1, 1.5 and 4.6 animals on the five islands. A person who looks around takes longer.
- **Barriers.** A test walks, runs, jumps, zigzags, crouches and goes round by the beach at each of the ten barriers without the right part. Nobody gets over.
- **The table.** A test does about 3000 random clicks, drags and key presses on it and finishes about a hundred animals without an error.
- **Tests** cover the rules, the bodies, the table, the controls, saving, the tutorial and the contrast of all text. [CODE.md](CODE.md) lists them.
- **Speed.** On a laptop with an RTX 3050 (6 GB) at 1920 by 1080, a frame takes the graphics card 6 to 11 ms on an island and about 4 ms at the table.

Not tested: long sessions by people who have never seen the game, and gamepads other than through simulated input.
