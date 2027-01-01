# Null Gene: code guide

Which script does what, how a frame runs, and how to test it. Godot 4.8, GDScript, Forward+. The main scene is `scenes/wild.tscn` (`src/wild/wild_game.gd`).

For the design see [DESIGN.md](DESIGN.md), for the reasons [DECISIONS.md](DECISIONS.md). The first version of the game (29 December) is on branch `first-version` and described in [DESIGN_HERD.md](DESIGN_HERD.md). Its files are also here, because the new game grew out of them.

## 1. Directory and file map

The rule for the whole project: **the rules know nothing about pictures.** `WildSim` has no nodes and can run a whole island without a window. The view, the sound and the HUD read it and its list of events, and change nothing in it.

### Rules (`src/wild/`, `src/core/`)

| File | Role |
| --- | --- |
| `src/wild/kin.gd` | `Kin`: one species. Its genome (`steps[13]`, `branch`, `null_gene`), shape, looks and generation, what a part costs (`COST`), what the numbers do (`measure`, `grow`), and what a generation knows (`WITS`). |
| `src/wild/run_plan.gd` | `RunPlan`: a whole journey from one word: five barriers in order, islands, clay limits, rivals. `FIRST` is the first journey everybody gets, `LESSON` the tutorial island. With `short` a journey has three islands with the plainest barriers. |
| `src/wild/wild_sim.gd` | `WildSim`: the rules of one island. Fixed tick `DT = 1/60`. Walking, pack, hunters, grazers, barriers, weather, sea, fish, bird, eggs and hearts. |
| `src/wild/wild_save.gd` | `WildSave`: `user://wild_run.json` (new players: `user://wild_run_first.json`) with the journey in progress, earlier species and whether the tutorial is done. Only usable values are read back. |
| `src/core/island.gd` | `Island`: the ground of one island on a 45 x 33 grid, barrier, food, nests, boulders. Made by `make_wild()`. |
| `src/core/sea.gd` | `Sea`: shore, depth and rocks round an island. Rules and picture both read it, so nobody swims through a rock you can see. |
| `src/core/odd.gd` | `Odd`: the mutations to choose from after an island. |

### The game round the rules (`src/wild/`)

| File | Role |
| --- | --- |
| `src/wild/wild_game.gd` | `WildGame`: from the opening card to the ending. Which island, when the table opens, who takes over, what is saved. |
| `src/wild/task_card.gd` | `TaskCard`: the card at the top with the picture of the keys and the arrow in the world. Card and sentence come after the patience of the step (`PATIENCE_OF` in `lesson.gd` and `guide.gd`). |
| `src/wild/signs.gd` | `Signs`: the small pictures that stand where sentences would stand, such as berries, hearts, eggs and what a nest place is good for. |
| `src/wild/changed.gd` | `Changed`: the three living animals to choose a mutation from. |
| `src/wild/lesson.gd` | `Lesson`, a `TaskCard`: the tutorial island, twelve tasks one after another, fifteen smaller ones for new players, and what is made easy for it. |
| `src/wild/guide.gd` | `Guide`, a `TaskCard`: the next step on every island for new players. `pick()` reads the rules and decides which one. |
| `src/wild/wild_input.gd` | `WildInput`: keyboard, mouse and gamepad become one `Wish`. |
| `src/wild/lead_camera.gd` | `LeadCamera`: the camera behind the leader. Looks over followers and round rocks, flies over a new island. With `helps` it turns towards the arrow while W is held. |
| `src/wild/wild_view.gd` | `WildView`: draws the island, the animals, food, nests, weather and time of day. |
| `src/wild/barrier_view.gd` | One look for each of the ten barriers. |
| `src/wild/big_fish.gd`, `big_bird.gd`, `sea_life.gd`, `home_marks.gd`, `splats.gd` | The fish at the edge of the map, the bird, the mussels, the stones round a hunter's home, the clay drops of the dead. |
| `src/wild/flesh_bank.gd` | Bakes bodies on worker threads and keeps one per shape. |
| `src/wild/shaper.gd` | `Shaper`: the studio table. Putting parts on, moving them and pulling them off, feet, moulding, colours and patterns, one genetic step, undo. `shaper_marks.gd` draws over it, `shaper_icons.gd` makes the pictures of the parts. |
| `src/wild/wild_hud.gd`, `wild_words.gd` | Everything written over the island, and every sentence of the game in one file. |
| `src/wild/chapter.gd` | The card under the planet between islands. |
| `src/wild/voice.gd`, `wild_sound.gd` | Voices computed from the body, and all other sound of an island. |
| `src/wild/wild_ending.gd` | The last nest, the ancestors and the credits. |

### Text and menus (`src/ui/`)

| File | Role |
| --- | --- |
| `src/ui/ink.gd` | `Ink`: the only place that writes text. Dark ink on its own piece of paper, nothing below 20 px at 1080p. Use `Ink.write()`, `Ink.keyed()` for keys such as `[E]`, or `Ink.dress()` for a `Label`. |
| `src/ui/opening.gd` | The splash screen: the name, "A game by Virat Tiwari" and the five animals. `assets/boot.png` is its first frame, which the engine shows while it loads. |
| `src/ui/first_time.gd` | `FirstTime`: the question whether somebody has played before. |
| `src/ui/title.gd` | The title and its buttons. |
| `src/ui/settings.gd` | Pause, settings and the list of controls. |

### Look (`src/look/`, `src/planet/`)

| File | Role |
| --- | --- |
| `src/look/look.gd` | `Look`: light, sky, air, weather and quality in one place. Nobody else writes to the environment or the `look_*` shader globals. |
| `src/look/sea_view.gd`, `prints.gd` | The water with its mirror, and footprints in the clay. |
| `src/planet/planet.gd`, `planet.gdshaderinc` | Bends the flat island into a ball in the vertex shader. |
| `src/planet/planet_model.gd` | The whole planet between islands, on the title and in the ending. |

### Bodies (`src/flesh/`)

| File | Role |
| --- | --- |
| `src/flesh/design.gd` | `Design`: spine of 3–9 balls (`Vector4(y, z, radius, width)`), up to 16 parts (`{f, k, u, d, s, l, t, b}`), six body plans (`PLAN_NAMES`), `FORMS` table, Catmull-Rom spine evaluation (`at`, `frame`), `sprout()`, `bulk()`, and `to_dict`/`from_dict`. |
| `src/flesh/flesh_baker.gd` | `FleshBaker`: thread-safe SDF metaball-style baker. Converts spine and limb chains to tapered round cones blended by smooth minimum, builds analytical shell caps, extracts a dual surface net (`_net`), computes vertex bone weights and colours, sweeps hard pieces, and provides `knee_of()` two-bone IK math. |
| `src/flesh/flesh.gd` | `Flesh`: mesh/bone/skin container returned by `FleshBaker.bake()`. `pack()` packs vertex attributes (`CUSTOM0` rest position + hard/gland tag, `CUSTOM1` rest normal); `finish()` creates the `ArrayMesh` and `Skin` on the main thread. |
| `src/flesh/flesh_body.gd` | `FleshBody`: `Node3D` that owns a `Skeleton3D` and `MeshInstance3D` for one animal. Steps feet with ground-aware IK, hands, spring chains (tails, stalks, ears, trunk), blinks, eyelids, jaw, breath, squash/stretch, fins, and wings. |
| `src/flesh/shaders/flesh.gdshader` | Clay material with rest-space thumbprints, tool strokes, markings (`pattern_at`), belly/mouth/paw/gland colours, hurt tint, dark/sleep dimming, and emission glow. |
| `src/flesh/shaders/flesh_eye.gdshader` | Eye sphere shader driven by `CUSTOM0` rest direction: white, iris ring, round or hunter slit pupil, `wide` dilation, night glow. |

### Shared with the first version

| File | Role |
| --- | --- |
| `src/core/tuning.gd` | Shared tuning numbers, passed to `Island.make_wild` and `WildSim`. |
| `src/creature/looks.gd` | Colours, patterns and names of species. |
| `src/creature/shaders/clay_surface.gdshaderinc` | Clay noise, thumbprints and markings, used by all clay shaders. |
| `src/island/island_view.gd`, `goal_view.gd` | Ground, water in the bog, boulders, the colour that spreads as you walk, and the egg. |
| `src/run/bird_view.gd` | How the bird circles, dives and carries. |
| `src/studio/studio.gd`, `camera_rig.gd` | Lamp, backdrop and camera of the table. |
| `src/game/sfx.gd`, `save.gd` | Sound helpers and safe writing of files. |

### First version only

`src/core/{build,campaign,explain,flow,fossils,live,loose,run_record,sim,species,traits}.gd`, `src/creator/creator.gd`, `src/creature/{body_field,clay_join,creature_view,gait,species_kit}.gd`, `src/game/{aim_ring,game,main,natives,whistle}.gd`, `src/run/{result_text,run_view}.gd`, `src/table/*.gd`. The scene is `scenes/main.tscn`. These are only used by the game of 29 December, documented in [DESIGN_HERD.md](DESIGN_HERD.md).

## 2. How a frame runs

`wild_game.gd` does this every frame:

```gdscript
wish = input.read(camera)
while clock >= WildSim.DT:
	sim.tick(wish)
events = sim.events.duplicate()
sim.events.clear()
view.take(events)
view.step(dt)
camera.step(dt)
hud.take(events)
hud.step(dt)
sound.take(events)
sound.step(dt)
```

`WildSim.tick(wish)` runs in this order. If `over` is set it returns at once.

1. `_index()` sorts the living by role.
2. `_day()`, `_rain()`, `_weather()`: time of day (190 s a day), rain, gusts and the bird.
3. `_larder()`: food grows back. With enough food, more grazers and hunters appear.
4. `_lead(w)`: the player's wish moves the leader.
5. `_follow(b)`, `_hunt(b)` or `_graze(b)` for everybody else.
6. `_crowd()`: bodies push each other apart. The leader is never pushed.
7. `_body(b)` for every living animal: hunger, breath, growing up, wind, slopes, bog, sea, flight, walls and pits.
   Whoever is past the middle of a barrier without the right part is thrown back (`_kept_out`).
8. `_way()`: helps a pack that waits at the far nest, so that nobody gets stuck.
9. `_fish()`, `_stare()`, `_carried()`, `_eggs()`: the fish, the watcher's beam, things carried and thrown, hatching.
10. `_love()`: fed and calm animals make hearts.
11. `_mark_trail()`: the path the pack follows.
12. `_ends()`: is the pack gone, is the barrier crossed, is the island won.

Whatever happens is added to `events` as `[Ev.SOMETHING, ...]`. That list is the only way pictures, words and sound learn about it.

## 3. How a body is baked and animated

Every species goes through four stages:

1. **Copy and setup (`FleshBaker.bake`):** takes `(design, steps, branch, cell, draft)` and makes a copy so it is safe to run on `WorkerThreadPool`. No scene nodes or GPU calls happen inside `bake()`.
2. **Build field primitives:**
   - `_make_spine()`: samples `design.at(u)` along `2 * (spine.size() - 1)` short round cones.
   - `_shell_on()`: records analytical shell cap parameters when `SHELL >= 2`.
   - `_limbs()`, `_head()`, `_eyes()`, `_tails()`: places limb roots on the spine skin (`skin_at`), solves rest knees/elbows with `knee_of()`, creates bones in `o.rest`, and appends tapered cone chains (`_chain`). Jaws are baked open (`JAW_OPEN = 0.42`) so upper and lower lips do not melt shut.
3. **Extract skin (`_net`):**
   - Evaluates `_sdf(p)`: smooth-union of spine cones (`K_SPINE = 0.06`), smooth-union of limb/head/tail chains (skipped via bounding radius culling), plus `_shell_sdf`.
   - Seeds a flood-fill stack from cone centres outward to the zero crossing.
   - Builds a dual surface net across sign-changing grid cells at `DRAFT` (`0.066` m), `HERD` (`0.046` m), or `FINE` (`0.031` m). When `_even()` is true (no single left/right parts), negative X values mirror positive X values.
   - `_weigh()` assigns up to 4 bone influences per vertex and vertex colour channels: `r` second colour/shell, `g` pale belly/jaw/claws/studs, `b` mouth interior, `a` paws.
4. **Hard pieces and GPU finish:**
   - `_hard_parts()` sweeps claws, teeth, tongue, smile/shut lids, eye spheres (separate surface), eyelid caps, feelers, ears, nose/trunk, glands (`hard = 2.0`), fins, wings, and spikes.
   - `Flesh.pack()` flips triangle winding and packs `CUSTOM0` (rest position + `hard` flag) and `CUSTOM1` (rest normal) so thumbprints and markings stay stuck to the clay as bones bend.
   - On the main thread, `Flesh.finish()` builds the `ArrayMesh` and `Skin` bind poses (once per shared `Flesh`).
5. **Per-frame animation (`FleshBody.step`):**
   - Sets root transform from `at`, `air`, `yaw`, and `size`.
   - Estimates ground pitch/roll from four height probes.
   - Advances gait phase by speed (`v / cyc`), hopping when there are no feet.
   - Computes squash/stretch (`_squash`), breathing/panting, crouch, sleep, limp, and spine sway/look bending.
   - Plants feet on `ground.call(x, z)` and swings them by stride phase using `FleshBaker.knee_of()`.
   - Updates hands, trailing spring chains (tails, feelers, ears, eye stalks, trunk), fins, wings, blinking lids, eye look direction, and jaw opening.

## 4. How to run tests

One command runs everything, each test in its own headless Godot with its own time limit:

```text
python tests/run_all.py                    all of them
python tests/run_all.py --quick            the short ones
python tests/run_all.py hazards ways       only these
python tests/run_all.py balance --balance 16,8,8    journeys: normal, easy, new player
```

A suite passes when Godot ends with code 0, no line starts with `FAIL` and nothing says `SCRIPT ERROR`. A suite that runs too long is killed and called `HANG`. Output goes to `.local/out/tests/`, and `user://` is moved there for the run, so the player's saves are never touched. A single test also runs by itself:

```text
godot --headless --path . --script res://tests/NAME.gd
```

| Suite | What it checks |
| --- | --- |
| `core_a`, `core_b` | `wild_core` in two halves: every barrier stops who lacks the part and lets pass who has it, food, hearts, saving, speed of a tick (read against a fixed loop timed in between, so a busy machine does not fail it) |
| `barrier0` to `barrier9` | `barrier_probe`: walks, runs, jumps, zigzags, crouches and goes round by the beach at one barrier without the right part. Nobody may get over |
| `ways` | The second answer to every barrier: it gets you across, and without it you stay behind |
| `cliff` | The same for the cliff, from many angles |
| `hazards` | Nobody with the part dies in holes or snappers, ponds drown nobody's pack, a stone stays where it lies, the three that hatch again are left alone |
| `moments` | The real game at awkward moments: another window in front, a broken save, leaving in the middle of the travel, window sizes |
| `words` | Sixty random words: every island has an answer, clay, a nest place, food and no hunter at the nest |
| `fuzz` | Random keys never break a rule, and a bot can still finish from there |
| `parts` | The deeper parts and the pairs |
| `fights` | One hunter against a small pack, for each part and pair, within bounds |
| `guide`, `lesson` | The help for new players and the tutorial |
| `first_journey`, `soak_game` | A bot plays the first journey, and the real game without a window from the bare body to the ending |
| `shaper`, `lap`, `fuzz_hands` | The studio table, the lap on it, random clicks and keys there |
| `wild_flow`, `help_switch`, `wild_input`, `ink` | Start again, pad and keys, new player help, and all text |
| `sea`, `voice`, `pulse`, `motion`, `shaders`, `moves` | The sea, voices, the warning pulse, feet, shaders and the movement of bodies |
| `long` | One island for twenty minutes: nodes, memory and orphans stay |
| `balance` | Journeys of the late, clumsy player: who wins, and how many are lost on each island (runs three Godots of its own, after the others) |

The tests of the first version (29 December) are in `tests/old/`. They are not run.

### Bots

They play through the rules without a window and print time, pack, hearts and deaths for each island.

```text
godot --headless --path . --script res://tests/first_journey.gd
godot --headless --path . --script res://tests/wild_bot.gd -- [runs] [first_seed] [1 for easy mode]
godot --headless --path . --script res://tests/lesson_bot.gd
```

### Pictures from the running game

The `look_*.tscn` scenes start the real game, play a scene and save pictures. They need a graphics card. `tools/gpu_run.py` makes sure only one of them runs at a time.

```text
python tools/gpu_run.py --timeout 300 -- res://tests/look_journey.tscn -- ending
python tools/gpu_run.py --timeout 300 -- res://tests/look_lesson.tscn
python tools/gpu_run.py --timeout 580 -- res://tests/look_newcomer.tscn -- journey
python tools/gpu_run.py --timeout 400 -- res://tests/look_choices.tscn -- sites body table odd across
python tools/gpu_run.py --timeout 100 -- res://tests/look_opening.tscn
python tools/gpu_run.py --timeout 300 -- res://tests/look_hands.tscn
python tools/gpu_run.py --timeout 200 -- res://tests/look_feel.tscn
python tools/gpu_run.py --timeout 300 -- res://tests/look_places.tscn -- title table hud
```

### Design document

```text
python docs/book/pictures.py
bash docs/book/make.sh
```

The first command takes the pictures the scenes above have saved, the second prints `docs/Null Gene design document.pdf`.

### First version

`tests/old/` holds the tests of the game of 29 December. Run them on branch `first-version`, from `tests/`. On `main` its rules were changed by an experiment with live herding, so some of them fail there. The game that is handed in does not use those rules.
