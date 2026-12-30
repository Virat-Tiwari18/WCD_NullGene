# Null Gene: code guide

Architecture and file map for branch `pack-leader` (Godot 4.8, GDScript, Forward+). For the older herd version archived under `src/core/sim.gd`, see [DESIGN_HERD.md](DESIGN_HERD.md). For game design and decisions, see [DESIGN.md](DESIGN.md) and [DECISIONS.md](DECISIONS.md).

**Important:** several packages from `.local/plan/PLAN.md` are actively being written in parallel right now. This document distinguishes clearly between the **committed base** (`HEAD` `e256e67`) and **files still being built / not yet complete**.

## 1. Directory and file map

### Pack-leader simulation (`src/wild/` — committed base)

| File | Role |
| --- | --- |
| `src/wild/kin.gd` | `Kin`: species genome (`steps[13]`, `branch`, `null_gene`, `design`, `looks`, `odd`, `generation`), clay cost (`clay_of`, `clay`), stat computation (`measure`, `grow`), step/effect text (`STEPS`, `DOES`), and generation-based intelligence (`WITS`, `knows`, `can_tool`, `can_heat`, `can_roar`). |
| `src/wild/run_plan.gd` | `RunPlan`: generates a 5-island run from a seed text (`order`, `CLAY`, `islands`, `you`, `hunter`, `grazer`). Can reuse past species as rivals. |
| `src/wild/wild_sim.gd` | `WildSim`: pure rules with no scene nodes. Fixed tick `DT = 1/60`. Holds `Beast`, `Wish`, `Ev` enums, pack following, hunter/grazer AI, barriers, weather, bird, watcher stare, carried stones/sticks, eggs, hearts, `powers()`, `scent()`, `shown()`, `offers()`, `breed()`, `again()`, `lead_young()`, and `answer()`. |

### Procedural body pipeline (`src/flesh/` — committed base)

| File | Role |
| --- | --- |
| `src/flesh/design.gd` | `Design`: spine of 3–9 balls (`Vector4(y, z, radius, width)`), up to 16 parts (`{f, k, u, d, s, l, t, b}`), six body plans (`PLAN_NAMES`), `FORMS` table, Catmull-Rom spine evaluation (`at`, `frame`), `sprout()`, `bulk()`, and `to_dict`/`from_dict`. |
| `src/flesh/flesh_baker.gd` | `FleshBaker`: thread-safe SDF metaball-style baker. Converts spine and limb chains to tapered round cones blended by smooth minimum, builds analytical shell caps, extracts a dual surface net (`_net`), computes vertex bone weights and colours, sweeps hard pieces, and provides `knee_of()` two-bone IK math. |
| `src/flesh/flesh.gd` | `Flesh`: mesh/bone/skin container returned by `FleshBaker.bake()`. `pack()` packs vertex attributes (`CUSTOM0` rest position + hard/gland tag, `CUSTOM1` rest normal); `finish()` creates the `ArrayMesh` and `Skin` on the main thread. |
| `src/flesh/flesh_body.gd` | `FleshBody`: `Node3D` that owns a `Skeleton3D` and `MeshInstance3D` for one animal. Steps feet with ground-aware IK, hands, spring chains (tails, stalks, ears, trunk), blinks, eyelids, jaw, breath, squash/stretch, fins, and wings. |
| `src/flesh/shaders/flesh.gdshader` | Clay material with rest-space thumbprints, tool strokes, markings (`pattern_at`), belly/mouth/paw/gland colours, hurt tint, dark/sleep dimming, and emission glow. |
| `src/flesh/shaders/flesh_eye.gdshader` | Eye sphere shader driven by `CUSTOM0` rest direction: white, iris ring, round or hunter slit pupil, `wide` dilation, night glow. |

### Shared world, studio, and UI modules

| File | Role |
| --- | --- |
| `src/core/island.gd` | `Island`: `45 x 33` grid (`1 m` spacing, `x` `-22..22`, `z` `-16..16`). `make_wild()` builds barrier bands (`BAND_X`, `BAND_HALF`, `band_x`, `band`, `side_of`), 18 food spots (`food_kind`), 3 nest sites (`sites`), hidden pits (`pits`), physical walls (`wall`), and throwable sticks/stones (`things`). `make()` remains for the older herd mode. |
| `src/core/odd.gd` | `Odd`: 12 oddities bitmask, descriptions, and `offer()` selection. |
| `src/core/tuning.gd` | Shared tuning parameters (passed to `Island.make_wild` and `WildSim`). |
| `src/creature/looks.gd` | Species colour palettes, patterns, names, and variation helpers. |
| `src/creature/shaders/clay_surface.gdshaderinc` | Shared clay noise, thumbprint height, `dented()` normal perturbation, and procedural `pattern_at()`. |
| `src/island/island_view.gd` | Renders terrain, bog, gaze beam, boulders, food spots, reveal fog, and ground height queries. |
| `src/island/goal_view.gd`, `find_view.gd` | Goal nest/egg (with hatch progress) and buried finds. |
| `src/run/bird_view.gd` | Big bird mesh, shadow, dive, and claw positioning. |
| `src/studio/studio.gd` | Studio light, backdrop, table, and camera rig. |
| `src/ui/settings.gd`, `src/game/sfx.gd`, `src/game/save.gd` | Reused settings (`less_motion`), audio helpers, and save utilities. |

### Work in progress (packages being built)

At the time of writing, these files have been started in the working tree as untracked/modified work for `.local/plan/PLAN.md` packages R, V, H, T, P, S, and G, or are not yet finished. Do not treat them as stable or verified until their package tests pass:

- **Package R (rules & tests):** active updates to `src/wild/wild_sim.gd`, `src/wild/run_plan.gd`, `src/core/island.gd`; planned `tests/wild_core.gd`.
- **Package V (world view):** `src/wild/flesh_bank.gd`, `src/wild/barrier_view.gd`, `src/wild/splats.gd`, `src/wild/shaders/*.gdshader`; `wild_view.gd` still pending/in progress.
- **Package H (controls, camera, HUD):** `src/wild/wild_input.gd`, `src/wild/lead_camera.gd`, `src/wild/wild_hud.gd`, `src/wild/wild_words.gd`.
- **Package T (studio shaper table):** `src/wild/shaper_icons.gd`, `src/wild/shaper_marks.gd`; `shaper.gd` still pending/in progress.
- **Package P (clay planet):** `src/planet/planet.gdshaderinc`, `project.godot` shader globals, `tests/look_planet.gd/.tscn`; `planet_model.gd` still pending/in progress.
- **Package S (voice & sound):** `src/wild/voice.gd`, `src/wild/wild_sound.gd`, `assets/audio/wild/`, `tools/audio/`.
- **Package G (game shell):** `src/wild/wild_game.gd`, `src/wild/wild_save.gd`, `src/wild/wild_ending.gd`.

### Legacy herd-version modules (still in repo)

`src/core/{build,campaign,explain,flow,fossils,live,loose,run_record,sim,species,traits}.gd`, `src/creator/creator.gd`, `src/creature/{body_field,clay_join,creature_view,gait,species_kit}.gd`, `src/game/{aim_ring,game,main,natives,whistle}.gd`, `src/run/{result_text,run_view}.gd`, `src/table/*.gd`. These implement the older 29 December game documented in [DESIGN_HERD.md](DESIGN_HERD.md).

## 2. How a tick runs

`WildSim.tick(wish)` runs at a fixed step `WildSim.DT = 1.0 / 60.0` with no scene nodes. If `over != ""`, the tick returns immediately. In order:

1. `time += DT`
2. `_day()`: advances the `190` s day/night curve (`dark`), emits `Ev.NIGHT` on transitions, cools down `heat`, `lure`, `echo`, and fades stink `clouds`.
3. `_weather()`: schedules and runs gusts (`gust`) and the diving bird (`bird`), emitting `Ev.WARN`, `Ev.GUST`, `Ev.BIRD`, and `Ev.TOOK`.
4. `_larder()`: regrows eaten food spots (up to 4 portions), expires old meat piles, and spawns new grazers (cap 10) or hunters (cap 4) once enough food is eaten.
5. `_lead(w)`: applies player `Wish` to `leader` (call, held/tumble/pounce recovery, hand actions, special powers, eating, crouch, bite/throw/pounce, jump/glide, sprint breath, steering).
6. For every other living beast:
   - `Role.PACK`: `_follow(b, w)` (follows the leader's trail or forms a loose bunch, ducks in gusts if `DUCK` known, flanks prey if `FLANK` known, defends against hunters, forages nearby, avoids known pits if `HOLES` known).
   - `Role.HUNTER`: `_hunt(b)` (roam, stalk from behind, rush, bite, flee when outnumbered or wounded, eat meat).
   - `Role.GRAZER`: `_graze(b)` (eat bushes, obey lure, flee from hunters or meat-eating packs).
7. `_crowd()`: soft pairwise separation between living non-held beasts (leader stays unpushed).
8. `_body(b)` for every living beast: hurt/hidden/poison timers, stink cloud evasion, age-based `size` (`0.45..1.0`), breath recovery/winded check, pack hunger and young growth (`75` s passive), wind push, slope resistance and glaze sliding, bog drag/sinking, air/glide integration, wall/boulder/coast collision (`_walls`), pit/snapper hazards (`_hazards`), and canyon fall check.
9. `_stare()`: sweeps the watcher beam on `SHELL` islands, burning visible non-hunter beasts and emitting `Ev.BURN` / `Ev.FAILED` / `Ev.MISSING`.
10. `_carried()`: updates held and thrown sticks/stones and dragged wall boulders.
11. `_eggs()`: hatches ready eggs into young pack members (`age = 0.0`, `Ev.BORN`).
12. `_love()`: increments `hearts` based on fed, calm pack members (`food > 0.55`, `fear < 0.3`), emitting `Ev.HEART` on each whole heart.
13. `_mark_trail()`: records leader trail waypoints every `TRAIL = 0.22` m (trimmed past 900 entries).
14. Prunes `Do.DEAD` beasts whose death timer `t > 4.0`.
15. `_ends()`: checks total wipe (`over = "gone"`, `Ev.OVER`), barrier crossing (`crossed = true`, puts un-equipped stragglers to `Do.OLD` after 7 s), and win condition (`leader` near `isl.goal` with `mini(3, pack.size())` pack members for `0.6` s -> `over = "won"`, `Ev.WIN`).

Planned outer frame loop (from `.local/plan/PLAN.md`, implemented in `wild_game.gd` when Package G lands):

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

No Godot or GPU runs were executed during this documentation pass.

### Pack-leader headless bot

Runs full 5-island campaigns with `WildSim` and prints per-island time, pack size, hearts, generation, deaths, food eaten, and microseconds per tick:

```text
godot --headless --path . --script res://tests/wild_bot.gd -- [runs] [first_seed] [gentle]
```

Example: `3` normal runs starting at `bot0`:

```text
godot --headless --path . --script res://tests/wild_bot.gd -- 3 0 0
```

Passing `1` as the third argument enables gentle mode.

### Windowed look/render tests (GPU)

The repository includes `tools/gpu_run.py` to serialize GPU jobs safely on one machine:

```text
python tools/gpu_run.py --timeout 120 -- res://tests/look_flesh.tscn
python tools/gpu_run.py --timeout 120 -- res://tests/look_lead.tscn
```

### Legacy herd-version headless tests

These still live in `tests/` and exercise the older 29 December simulation and creator pipeline:

```text
godot --headless --path . -s tests/balance.gd
godot --headless --path . -s tests/balance.gd -- --clay
godot --headless --path . -s tests/body.gd
godot --headless --path . -s tests/motion.gd
godot --headless --path . -s tests/shaders.gd
godot --headless --path . -s tests/creature.gd
godot --headless --path . -s tests/flow.gd
godot --headless --path . -s tests/run_core.gd
godot --headless --path . -s tests/save.gd
godot --headless --path . -s tests/stage2.gd
godot --headless --path . -s tests/table.gd
godot --headless --path . -s tests/loose.gd
godot --headless --path . -s tests/fossils.gd
godot --headless --path . -s tests/play_through.gd
```

Planned new test suites from `.local/plan/PLAN.md` (not yet verified as complete): `tests/wild_core.gd`, `tests/look_wild.tscn`, `tests/look_hud.tscn`, `tests/wild_input_test.gd`, `tests/look_shaper.tscn`, `tests/shaper_test.gd`, `tests/look_planet.tscn`, `tests/voice_test.gd`.
