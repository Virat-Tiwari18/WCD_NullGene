# Null Gene design notes

Null Gene is a 3D creature game built around subtraction. You shape a clay species out of a tight clay budget, release a herd of fourteen on an open seeded island, and watch what survives. The interface stays quiet so the creature and the island carry the meaning.

## 1. The idea and the core loop

Each island starts as blank, pale clay. You sit at the nest with one creature wearing the starter set of parts for that island. You pull parts off, press owned parts on, resize them, or mould the body itself. When you press Release, fourteen animals hatch and walk toward the missing piece on their own.

As the herd moves and looks around, the island takes its real shape and colour around them. Sight radius is 7.0 m with eyes and 1.8 m without. Antennae also reveal small patches (1.5 m radius) up to 6.0 m away where the wind is strong. The reveal is purely visual and never changes the simulation.

When animals die, the part that doomed them shines warm for a moment and a small icon rises over them. Each one melts into a low drop of its own clay that stays where it fell (nothing stays when it was blown off the edge). After a loss, two lines tell you what killed most of them and how many of fourteen made it home. After a win, they tell you how many made it home, what happened to the rest, and how many you saved by leaving a part off.

Half the herd (7 of 14) must arrive to lift and carry the missing piece home. Winning places that piece into the five-piece studio table, introduces a new part, and increases the clay budget for the next island.

**One clay from start to end.** After a loss, Reshape brings that clay home: a small ball rolls from every drop to the nest and is taken in by the creature there, and a thin stain stays behind to remember where it went wrong (`RunView.start_gather`). It runs while the camera moves and never holds up the player. The moulded body also travels: on a new island the species keeps its shape, fitted to that island's starter form so its clay and attributes are exactly the starter's (`Creator.fit_form`, `Game.latest_balls`).

![Small balls of green clay roll across the island towards the creature in its dish](captures/27_clay_comes_home.png)

![Fourteen legless creatures gathered round the yellow puzzle piece as it lifts off the sand on island 1](captures/18_win_lift.png)

## 2. The six parts

Every part has a benefit, a cost, a clay price at normal size, and an upkeep cost in energy per second. Food is limited (11 spots, 3 portions each, 22.0 energy per portion), and each creature starts from a base pool of 100.0 energy scaled by body volume (`vol^0.6`). A creature with all six parts carries too much upkeep and cost to finish the campaign.

All values below come from `src/core/tuning.gd` and `src/core/species.gd`.

| Part | Key | Clay (small / normal / large) | Gives | Costs | Upkeep per second |
| --- | --- | --- | --- | --- | --- |
| Eyes | 1 | 1 / 2 / 3 | Sees food up to 8.0 m (instead of smelling at 1.4 m), routes around slopes and bog, reveals 7.0 m | Draws stalker lock and extra heat (`heat_eyes` 0.75, `heat_lock` 1.10 vs `heat_plain` 0.17) | 0.55 |
| Legs | 2 | 2 / 3 / 4 | Faster stride (`+0.50` speed) and climbs steeper slopes (`+0.70` climb) | Tall (`+0.75` height) and catches wind (`+1.00` sail); adds `0.18` mass | 0.65 |
| Shell | 3 | 2 / 3 / 4 | Cuts damage taken (`vuln_shell` 0.30, so 70 percent less damage at normal size) | Heavy (`0.95 * skin` mass), so it sinks faster in bog | 0.60 |
| Fins | 4 | 1 / 2 / 3 | Swims through bog (`bog_v_fins` 1.30 vs `0.42`) and adds buoyancy (`0.75` lift) | Slower on dry ground (`-0.22` speed), acts as a sail in wind (`+0.65` sail), adds `0.10` mass | 0.55 |
| Spikes | 5 | 2 / 3 / 4 | Anchors against wind (`+1.05` hold) and adds grip on slopes (`+0.25` climb) | Slows movement in bog (`* 0.50` bog speed), adds `0.28` mass, highest upkeep | 0.75 |
| Antennae | 6 | 1 / 2 / 3 | Senses gusts early and ducks (`duck_sail` 0.38 of sail); routes around wind and gaze | Hums and pulls the stalker's sweep toward the closest creature (`hum_pull` 0.95); adds `0.06` sail and `0.04` mass | 0.55 |

Part size (small, normal, large) multiplies a part's gene strength in the simulation by `0.9`, `1.0`, or `1.1`, affecting both benefit and cost alike.

The worn parts also pick the creature's gait in `Species.gait()`: legs use `stride`, fins without legs use `glide`, spikes or antennae without either use `hop`, and a bare body uses `roll`.

## 3. The five islands

All island parameters are defined in `src/core/campaign.gd`. Each island has two native species living on it (four animals total, two of each) that are built with genomes proven to win on that ground. They are view-only hints: the simulation does not know they exist.

| Island | Seed | Wind / water / slope | Stalker | Clay | Parts owned | Starter | What dooms the starter | Natives | Brings home |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 53 | 0.85 / 0.00 / 0.70 | no | 5 | eyes, legs | eyes, legs | legs (knocks) | shell, bare | shell |
| 2 | 148 | 0.00 / 0.85 / 0.25 | no | 8 | eyes, legs, shell | eyes, legs, shell | shell (bog) | fins, legs+fins | fins |
| 3 | 81 | 0.00 / 0.00 / 0.70 | yes | 10 | eyes, legs, shell, fins | eyes, legs, shell, fins | eyes (stalker) | legs+antennae, bare | antennae |
| 4 | 178 | 0.85 / 0.55 / 0.55 | no | 12 | eyes, legs, shell, fins, antennae | eyes, legs, shell, fins, antennae | antennae (hunger) | fins, legs+fins | spikes |
| 5 | 72 | 1.00 / 0.65 / 0.70 | yes | 13 | all six | eyes, legs, shell, spikes, antennae (fins taken) | shell (hunger; needs shell and spikes off to clear easily) | eyes+antennae, eyes | the last piece |

On island 5, fins are owned but marked as taken by the island. Their bead and ghost outlines appear in crimson with a cross and cannot be put back on.

## 4. Clay as points

Every island gives a fixed lump of clay, shown as small pale clay balls resting beside the nest dish and as a short count above Release.

- Parts cost `Tuning.CLAY[g] + size[g]`, where size is `-1` (small), `0` (normal), or `+1` (large).
- Moulding the body uses `abs(form.x) + abs(form.y) + abs(form.z)` clay, where `form` measures length (`x`), height (`y`), and width (`z`) in whole steps from `-2` to `+2`.
- Each starter wears a combination that uses up its island's entire clay budget, so the first move is always to take something away or shrink it.

When you drag or scroll the body, `Creator` moves four clay balls along the spine (tail to head). `BodyField.measure()` compares the bounding span and weighted width against the resting lump in log steps of `1.22` (with a hysteresis band of `0.62` so steps do not flicker while dragging).

Each step changes the simulation inputs (`src/core/tuning.gd`):

- **Length (`x`):** `+0.08` volume factor and `+0.035` speed per step.
- **Height (`y`):** `+0.08` volume factor and `+0.15` sight with eyes per step, while making the body taller (more wind sail and stalker visibility) and lowering wind hold (`mass / h^2`).
- **Width (`z`):** `+0.08` volume factor, `+0.05` buoyancy lift, `+0.03` wind hold, `-0.04` speed, and `-0.05` slope climb per step.
- **Volume (`length * height * width`):** scales mass, energy capacity (`vol^0.6`), and base upkeep (`1.40 * vol^0.6`).

**Moulding with no clay left.** A pull that would need more clay than there is does not stop. The pulled part keeps its change and the rest of the body gives way until the form is back in a step the player can pay for. Only changes inside the budget ever reach the simulation.

**Free shaping.** Two tools change only the look, so they cost no clay and the simulation never reads them. Shift and drag on the body pulls out one of up to six mirrored bumps (horns, humps, snouts, tails). Shift and drag on a part changes its length and thickness between `0.6` and `1.6`. Both are saved with the species. `Ctrl+Z` undoes up to 40 steps.

All creator text stands in one place, under the creature and above its name.

Under the species name in the creator, five rows of pips summarise these stats in plain words: **speed**, **grip**, **float**, **toughness**, and **senses** (`src/core/traits.gd`). Hovering a part says what changes with or without it, such as "Without legs: catches less wind, slower, climbs less", and how much clay it costs or gives back. A hint only mentions dangers the island has: nothing about the stalker, bog or wind where there is none.

## 5. Parts that melt together

The visual heart of Null Gene is how creatures are built and edited. We were inspired by Spore, whose developer Chris Hecker describes a "metaball skin system" in [My Liner Notes for Spore](https://www.chrishecker.com/My_Liner_Notes_for_Spore), paired with pre-made deformable parts called Rigblocks documented in the [SIGGRAPH 2007 Maxis sketches](https://www.cs.cmu.edu/~ajw/s2007/). We took the feeling of clay parts melting smoothly into one body and wrote our own method. We do not use Spore's algorithm.

The body is a smooth-union signed distance field (a function that returns how far any point in 3D space is from the nearest surface, negative inside and positive outside) made from four clay balls connected along a spine, tail to head, plus up to twelve optional collar balls (`joint[12]`) where limbs and stalks meet the body and up to six tapered capsules (`bump_a`, `bump_b`) for the bumps the player pulls out, joined with the same `smin` (`K_BUMP = 0.18`) and mirrored left and right.

Instead of running marching cubes or rebuilding geometry when the player drags clay, every creature renders **one fixed unit sphere mesh** (an icosphere generated once at startup: subdivision level 4 for the herd and level 5 in the creator). On every frame, the vertex shader in `src/creature/shaders/clay_body.gdshader` and `clay_lib.gdshaderinc` maps each vertex to a home point on the spine and an outward direction, then slides it along that ray for 24 steps until it meets the merged surface, plus a gentle hand-made unevenness. Normals come from the gradient of the same field.

The exact smoothing function in `src/creature/shaders/clay_lib.gdshaderinc` (mirrored line for line in `src/creature/body_field.gd` so ray picking and part sockets agree with what is drawn) is:

```glsl
float smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}
```

The four spine links blend with `K_LINK = 0.26`, and limb collars blend into the body with `K_JOINT = 0.17`. When two spine balls are pulled far apart, the link between them automatically thins into a neck.

```mermaid
flowchart LR
    A["Four spine balls + 12 collar balls"] --> B["Smooth-union distance field (smin)"]
    C["Fixed unit icosphere (never rebuilt)"] --> D["Vertex shader marches 24 steps"]
    B --> D
    D --> E["Displaced clay skin + field-gradient normals"]
    B --> F["CPU mirror (BodyField) for picking and sockets"]
```

Pulling and pressing parts is handled by `src/creature/clay_join.gd`, which updates numbers only (no rebuilt meshes):

- **Pulling:** as a part root moves away from its anchor, a tube shader (`clay_tube.gdshader`) stretches a taffy-like neck between the body and the part, flaring and matching the body's normal where it touches the surface. The collar ball leans toward the pull and thins.
- **Snapping:** past `0.55` m (`ClayJoin.SNAP`), the neck breaks. Both cut ends curl back into the clay over `0.22` s, and the collar heals flat on a damped spring.
- **Pressing:** bringing a detached part within `0.26` m (`ClayJoin.REACH`) raises a collar ball out of the skin to meet it. Below `0.06` m (after `0.25` s), it fuses back into the body with a small swell.

With Less motion enabled, `ClayJoin.mode` switches to `COLLAR`, skipping the stretching neck and reaching collar.

![Borro with its four legs pulled outward, showing thin stretching clay necks connecting the legs to the body](captures/04_pull_neck.png)

![Five creatures moulded from the same four-ball system into different silhouettes: long, swan neck, tail, flat pancake, and humped back](captures/05_moulded_five.png)

![Six species shaped with balls and bumps: long neck, hump, big belly, thin waist, horns with a snout, and a small tail](captures/26_shaped_six.png)

A body without eyes shows two shut lids pressed into its front, drawn by the same shader. It gives a bare ball a face, and it is honest: that species cannot see.

## 6. How a run works

The core simulation (`src/core/sim.gd`, `flow.gd`, `island.gd`, `species.gd`) uses no Godot scene nodes, no global state, and a fixed time step of `0.1` s up to `1500` ticks. Given the same island seed, species build, and tuning values, it always produces the same `RunRecord`.

Because the run is deterministic and fast, `Explain` (`src/core/explain.gd`) can figure out why a herd died by re-running the same herd on a worker thread with each single gene flipped (one run per gene, plus the original). A worn part is only blamed for a death cause if taking it off actually gets more animals home.

Steering runs on a **flow field**: for every grid cell on the `45 x 33` island map (1 m spacing), `Flow` computes the cheapest travel distance to the goal using Dial's bucket queue (an integer-cost shortest-path pass with no heap). Each cell's cost depends on what the species can sense:

- Every species pays extra near the coastline (`coast < 1.4` m).
- **Eyes** add cost for steep slopes (avoiding cliffs above `sp.climb`) and for bog depth and sink risk. Without eyes, a species cannot see bog ahead and walks straight into it, and it wavers more while walking (`0.62` rad vs `0.10` rad).
- **Antennae** add cost for wind exposure (accounting for lee shelter behind ridges and boulders) and for the stalker's gaze zone. When a gust approaches, a species with antennae ducks to shrink its sail.

Two species on the same island therefore take visibly different routes from one simple system.

## 7. How balance was tested

Balance is checked by `tests/balance.gd`, which runs all 64 plain genomes across the 5 campaign seeds (14 animals each) and checks deterministic replay, fossil reachability, route separation, and native honesty. With `-- --clay`, it also tests moulded builds and part sizes within each island's clay budget.

Key measured results:

- **Best plain genome:** `eyes` alone clears 3 of 5 islands (3 of 64 genomes reach 3).
- **All six parts on:** clears 0 of 5 islands (home counts: 2, 0, 1, 0, 0).
- **Bare ball (no parts):** clears 2 of 5 islands.
- **Per-island winners (all 64 genomes):** 19, 10, 15, 5, and 5.
- **Starters fail, small fixes work:** starters get home 1, 1, 1, 1, and 2 of 14.
- **Moulded builds keeping the doomed part (rule 11):**
  - Island 1: 0 of 131 builds win (full search; best near miss 3 of 14).
  - Island 2: 0 of 1,344 builds win (full search; best near miss 5 of 14).
  - Island 3: 0 of 6,000 sampled builds win (best near miss 6 of 14).
- **No build clears all five islands (rule 12):** 0 of 6,000 sampled builds up to 13 clay across all six parts.
- **Moulding matters (rule 13):** two body steps move survival by 3 or more for 11 of 33 tested species.
- **Route separation (rule 10):** at least 3 distinct routes per island at 2.5 m apart (at 4 m apart, the counts are 3, 2, 4, 10, and 4).
- **Winning share of in-budget moulded builds:** 69 percent (island 1), 28 percent (island 2), 25 percent (island 3), 11 percent (island 4), and 12 percent (island 5).

| Island | Starter home | Main cause, part blamed | Winning builds with owned parts (home count) |
| --- | --- | --- | --- |
| 1 | 1 | knocks, legs | eyes (14), bare (12) |
| 2 | 1 | bog, shell | eyes+legs (13), eyes (9) |
| 3 | 1 | stalker, eyes | bare (11), legs (11), shell (11), legs+fins (11), legs+shell (10) |
| 4 | 1 | hunger, antennae | eyes+legs+fins (14), fins (13), legs+fins (12), eyes+legs (10), eyes+fins (8) |
| 5 | 2 | hunger, shell | eyes+antennae (14), eyes+legs+antennae (14), eyes (12) |

**Known soft spot:** every genome that wins one island and puts the newly brought gift on loses the next island, so the gift-as-trap lesson holds. However, without putting the gift on, one winning species from the previous island still passes unchanged on two transitions: on island 2, `eyes` alone still wins (9 of 14), and on island 4, `legs+fins` still wins (12 of 14). On islands 3 and 5, all previous winners fail unchanged.

Also note that rules 11 (island 3) and 12 are random samples of 6,000 builds rather than exhaustive searches, so a rare exception could exist.

## 8. The ending and the whistle

During a run, the player gets **one whistle**. It takes two steps, so a stray click cannot waste it: press Whistle (or W), then click where to call the herd. A dashed ring follows the cursor and stays on the spot. While choosing, the word Whistle becomes "To the piece", which calls them to the missing piece instead, and Esc cancels. The call asks a worker thread to re-run `Sim.run()` from a tick just ahead of current playback (`tick + 3 * speed_mult`). Up to that tick, the new record is identical to the old one. `RunView.swap_record()` switches seamlessly to the new record, the animals look up toward the camera, two high chirps play, and the Whistle button disappears for the rest of the run.

Once the outcome cannot change (the piece is lifted, or fewer than seven are left), **Skip to the end** appears under the speed. `RunView.skip()` plays the rest of the same record at 16 times the speed instead of jumping, so a fossil dug up or a death on the way still counts. The chosen speed stays from island to island. Leaving an island for the table or the title keeps the unreleased body in `Game.last` (`keep_draft()`); it only joins the species on the table when it is released.

After island 5 is placed into the studio table, there are no dashed piece gaps left except the round hole in the centre (`GAP = 0.60` in `src/table/table_shape.gd`):

1. The camera sinks toward the round gap: "One gap left, and no island fits it."
2. Up to twelve species you made walk out in a ring (those that carried pieces first, then the newest). You pick one.
3. It hops forward to the front of the table and you pull off its parts one by one, with no clay counter, no beads, and no putting parts back. Each removed part flies aside to rest on the table in a row.
4. Once bare, the body eases over `1.6` s into a smooth sphere (`radius 0.46`, `lump 0.008`, pale unworked clay `#E9DFCF`) small enough to fit inside the `0.60` gap.
5. You click it, drag it, or press Enter. It rolls around the hole and drops in, a soft ripple runs across the five table pieces while the other species hop, and the last dashed line fades away.
6. The line "It was the missing piece." appears, followed by the credits. Afterwards, the ball remains seated in the gap on the table and hovering it shows its species name.

![Fourteen green creatures leave the nest while a dashed ring marks where the whistle will call them](captures/25_whistle.png)

## 9. Loose seeds

After the ending, a dashed outline lies beside the table (`TableView.LOOSE`). Clicking it or pressing Enter opens a single borderless seed line where the caption sits, filled with a suggested word selected and ready to replace (one of 30 nature and clay words paired with a three-digit number, such as `fern 412`). Pressing Esc or clicking elsewhere closes the line without opening settings, and game shortcuts (including M, N, W, Space, and Enter) pause while it is open.

`Loose.clean()` (`src/core/loose.gd`) strips outer spaces, lower-cases the text, keeps letters of any script, digits, spaces, and hyphens, collapses repeated spaces, and cuts the result to 16 characters (`MAX_CHARS`).

From the word and attempt number, `Loose.dials()` picks one of the seven non-empty combinations of wind, bog, and stalker, then snaps wind (`0.70` to `1.00`), water (`0.50` to `0.85`), and slope (`0.25` to `0.75`) to steps of `0.05`. Wind and water stay at `0.0` when switched off.

`Loose.Search` checks fairness in the background so the screen keeps moving:

1. A worker task builds the island and runs the bare ball (mask `0`). If the bare ball carries the piece (7 or more of 14 home), the attempt is skipped right away.
2. Otherwise, a worker group task runs the other 63 plain builds.
3. An attempt is **fair** when at least 2 winning builds fit in 13 clay (`Loose.CLAY`), at most 20 of the 64 builds win overall, and the bare ball does not win.
4. If it is not fair, the search tries the next set of dials. From the fourth try on (`Loose.LATE`) it only draws bog, wind with bog, or bog with stalker, the sets that turn out fair most often. After 20 tries (`Loose.TRIES`), it picks the nearest attempt that still has at least 1 winner within 13 clay, ranked by a miss score (`+100` if bare wins, `+10` per missing makeable winner below 2, and `+1` per winner over 20). If nothing makeable turns up, it keeps trying up to 30 attempts (`Loose.MAX_TRIES`).

The same word always produces the same island. In a run of 150 words, from single letters to other scripts, every word ended on a fair island: about half on the first set of dials, all within six. On the development laptop half of them took under 2 seconds and the slowest took about 6.

Each loose island gives all six parts (`owned` 63, none taken, no gift), 13 clay, the two highest-scoring winners as view-only natives, and a seeded starter of at least three parts within 13 clay that brings at most 2 home and sits one or two part changes from a makeable winner (relaxed step by step if no candidate matches).

Winning a loose island sets a small irregular clay pebble (`0.34` m radius, `0.17` m high) around the rim beside the table, coloured by its pressures (turquoise for wind, amber for bog, crimson for stalker, swirled when two or more are on), with one or two tiny props and the winning species standing on top at `0.22` scale. Up to 12 pebbles fit in an arc leaving the front 110 degrees clear for captions (`src/table/table_view.gd`). When a new word is won past 12, the oldest pebble is replaced and the dashed outline rests around the oldest slot that will be replaced next. Winning the same word again replaces its pebble in place only if the build uses equal or less clay. Clicking any pebble replays that island right away from its saved row and winning build, with no search.

![Completed five-piece table surrounded by five clay pebbles with small species standing on them and a dashed outline for the next slot](captures/19_loose_pebbles.png)

Saves keep the loose word, attempt, starter, and natives instead of trusting stored dials. On load, `Save` recomputes the dials through `Loose.dials()` and drops any pebble whose build exceeds 13 clay. Old saves without loose fields still load unchanged.

## 10. Fossils and old skins

Winning teaches you to take off the part that hurts. Fossils give you a reason to put it back on. The part that dooms you is the one that finds something.

Each campaign island hides one fossil away from the main route, marked by a dashed ring on the ground. In the balance check, no plain species that wins an island also reaches its fossil. A species wearing the matching part can get there when you whistle the herd to the spot, and one creature is enough to dig it up. Some herds stumble on it without a whistle on islands 1, 2 and 4.

| Island | Part to wear | Shape it gives |
| --- | --- | --- |
| 1 | Legs | Frog legs |
| 2 | Shell | Plated shell |
| 3 | Eyes | Sleepy eyes |
| 4 | Antennae | Leaf antennae |
| 5 | Spikes | Flat spikes |

Finding all five also gives the fins a wing shape. Loose islands have nothing buried.

![Two green creatures on a teal hill watch a clay frog leg rise out of a dashed ring in the ground](captures/22_dig_up.png)

**Looks only.** A shape costs no clay and changes no attribute, and the simulation never reads it. In the creator, a right click on the part or its bead (or `C` with a bead selected) steps through its three shapes, and small dots under the bead show which one is on. A species keeps its body, bumps, and the places and shapes of its parts from island to island and on the table.

![The creator with the new frog legs on the green species](captures/23_frog_legs.png)

**Knowing where to look.** A win now reveals the whole island, including a fossil that is still buried. On the table, a small dashed outline stays on a set piece until its fossil is found, then the part itself lies there. Hovering such a piece says "Something is still buried there."

![The five-piece table with small dashed outlines on its pieces and a clay eye lying on the red one](captures/24_still_buried.png)

A herd that waits where you called it is reported that way after the run, instead of as "None of them made it." A fossil is saved the moment it is found, so losing the run does not lose the find.

**Old skins.** Each island hides a second thing, and it asks the opposite question. The fossil needs the part that dooms you. The old skin can be reached by a species that wins the island, but only if you call it off its way, and there is one whistle in a run. `tests/fossils.gd` checks on all five islands that a winning species gets there.

| Island | Old skin |
| --- | --- |
| 1 | Ringed |
| 2 | Cracked |
| 3 | Dipped |
| 4 | Zigzag |
| 5 | Swirled |

An old skin only surfaces once its island is won. In the first version it lay there from the start, and the very first herd of the game walked over it by chance: the find took the place of the line that says why they died. Now the first runs teach one thing at a time, and a win gives a reason to come back.

The skin is a flat piece of clay with the marking pressed in. When it is dug up it tips its face to the camera and takes the colours of the species. From then on a right click on the body (or `Shift+C`) steps through the species' own skin and every one that was found. The whole herd, the residents of the table and the ancestors in the ending wear it. The markings are drawn in the body shader from the position on the clay (`pattern_at()` in `src/creature/shaders/clay_surface.gdshaderinc`), so they follow any moulded shape without a texture. When the two colours of a species are too close for a marking to show, it is drawn in a pale cream of the first (`Looks.mark()`). Like shapes, skins are looks only.

![A herd of green creatures digs up an old skin with a ringed marking, now in their own green](captures/30_old_skin.png)

![A pink creature in a zigzag skin on the table, two dashed outlines beside it for what is still buried](captures/31_zigzag_skin.png)

## 11. Generations

A species is one design, but the herd that hatches from it is fourteen individuals. The first is the design exactly. The other thirteen differ a little in colour, in the length and thickness of their parts, in their bumps and in the clay of the body (`Looks.vary()` and `Looks.vary_balls()` in `src/creature/looks.gd`). The same species, generation and number always give the same individual.

**Looks only.** The simulation never sees the differences. Each varied body is squeezed until it measures the same form steps as the design, so its clay, attributes and chances stay the same. Survival depends on the parts and the shape you built. What you select is the look of the family.

| What varies | Most it changes per generation |
| --- | --- |
| Hue, saturation, value | 0.05, 0.07, 0.06 |
| Length and thickness of each part worn | 18 % |
| Radius and place of each body ball | 11 % and 0.08, before the fit |
| Bumps | One in three grows a new one, one in three changes one, one in eight loses its smallest |

Limits on every value keep a long line healthy: a test follows fifty generations of random choices and checks that colours never turn grey or black and that every body still measures its form.

**Choosing.** The result shows the whole island, where the survivors are too small to tell apart. "Choose who carries on" brings the camera to them, and there a click chooses one. They turn round to look at you, and the piece they carry rises out of the way. The chosen one hops and chirps, and a dashed ring lies under it. Its look becomes the species' own, in the creator, on the next island and on the table. Choosing is optional: if you choose nobody, your own design carries on.

![A family of clay creatures gathered round the dashed outline of the missing piece, a dashed ring under the chosen one](captures/28_who_carries_on.png)

**Seeing it add up.** From the second generation the creator shows the number beside the name, and the table caption names it. The game keeps up to twelve ancestors. In the ending, once the ball is in the gap, they walk past in a row from oldest to newest before the credits. A new species seed starts a new line.

![The ancestors of the species walk past the finished table in a row](captures/29_ancestors.png)

## 12. Sound and performance

- **Looping beds:** `src/game/sfx.gd` cross-fades the music (`music_table`) and room sound (`amb_table`) into their own beginnings using equal-power (`sin`/`cos`) overlaps of `4.0` s and `2.5` s, since neither track ends on a beat. After measuring loudness, the beds were raised by `7.0` dB (`music_table`) and `10.0` dB (`amb_table`) to sit just under the effects.
- **Table shadows:** On the table and ending screens, `Studio.small_things()` (`src/studio/studio.gd`) switches the key light from a widening shadow (`light_angular_distance` `1.6`, `shadow_blur` `1.6`) to a plain soft-edge shadow (`light_angular_distance` `0.0`, `shadow_blur` `3.0`) because small casters speckled under the widening filter.
- **Creator shadows:** The creature stands close to the camera there, and its eye stalks, lids and horns shade each other. `Studio.close_up()` uses a narrow even edge (`shadow_blur` `1.2`), because light leaked through a wide one as speckles.
- **Measured performance:** On an RTX 3050 6 GB laptop at 1080p with no frame cap, island 5 runs at 100 fps, the ending at 226 fps, and the finished table with 17 species at 201 fps. Video memory is 231 MB by Godot's count.

## 13. Known limits

A few planned ideas were cut or left rough to keep the game finished and reliable:

- **Dropped features:** placing a pre-release heading flag, and the clay roll-in animation on arrival.
- **Audio review:** all sound effects and music were generated with local AI models and wired in (including the cross-fades and level trims above), but have not yet been audited by ear.
- **Extreme shapes:** a sharply folded neck or six long bumps can still show a few flat or creased spots in the skin.
- **Platform:** Windows Forward Plus build only (no web export).
