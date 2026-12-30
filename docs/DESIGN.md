# Null Gene: pack leader (design notes)

Null Gene is a 3D creature game built in Godot 4.8. You lead a small pack of clay animals in third person across five islands on a small clay planet. Each island places one barrier across the path. When you fail at it, the part you are missing appears as a dashed outline on your body. You feed the pack to earn hearts, pay for nests and eggs, and grow that part in your young.

The older herd version (29 December 2026), where you edited a species and watched fourteen animals walk an island on their own, is archived unchanged in [DESIGN_HERD.md](DESIGN_HERD.md). Its screenshots remain in `docs/captures/`.

**Status note (31 December 2026):** the simulation rules (`src/wild/kin.gd`, `src/wild/run_plan.gd`, `src/wild/wild_sim.gd`, `src/core/island.gd`) and the body baking/animation pipeline (`src/flesh/`) are implemented in the repository. The world view, HUD, input, camera, shaper table, curling planet, procedural voices/sound, and outer game loop (packages R, V, H, T, P, S, G in `.local/plan/PLAN.md`) are actively being built and are marked accordingly below.

## 1. The idea and core loop

After playing the 29 December build, the game felt more like a tech demo than a game you play with your own legs. On 31 December 2026 it pivoted to real-time pack leadership (see [DECISIONS.md](DECISIONS.md)):

1. **Try.** Walk your pack from the home nest (`x = -17`) toward the egg in the far nest (`x = +17`).
2. **Fail.** Every island runs a coast-to-coast barrier around `x = 3.5`. Without the right part, you get thrown back, burned, sunk, bitten, or blocked.
3. **Dashed outline.** Failing emits `Ev.MISSING` with the needed family. In the planned world view, that part appears as a dashed ink outline on your living body.
4. **Nest and hearts.** Eating berries, high berries, nuts, or meat fills the pack. A fed pack slowly earns hearts (`food > 0.55` and `fear < 0.3`). Hearts pay for new nests (`3` hearts) and broods of eggs (`4` hearts, or `3` on gentle).
5. **Young.** At a nest, you take **one genetic step** and freely mould the shape. The new part hatches in the young. They take about `75` seconds to grow up (`WildSim._body`), faster if they eat (`+0.16` age per portion). Guarding them is how you evolve. When a youngling grows up, you can become it (`WildSim.lead_young`).
6. **Cross.** Pass the barrier and stand round the goal egg with up to three pack members (`mini(3, pack.size())`) for `0.6` seconds to clear the island.

If the leader dies, control passes to the strongest living pack member (`_next_leader`, favouring higher generation, closeness, and adults). If everyone dies and no eggs remain, `again()` can re-hatch three animals at the last nest (first two times free, then `2` hearts).

One family of parts (among the first ten) is rolled at run start as your species' **null gene** (`Kin.null_gene`). You can never grow it. At the end of the five-island run, the last nest is empty: your species itself is the missing piece.

**Tone:** cute with dry, dark humour. Clay splats, never blood. Short sentences, plain words.

## 2. Visual language and materials

Concepts and verdicts are tracked in [DECISIONS.md](DECISIONS.md) and stored in `docs/concepts/`:

- **Materials:** flat strong plasticine colours, soft thumbprints and tool marks in the body shader (`src/flesh/shaders/flesh.gdshader`), big white eyes with black pupils under clay caps (`flesh_eye.gdshader`), and stubby pebble teeth.
- **Colour and ink:** warm pale studio paper background, ink `#2b2622` (never pure black). No boxes, panels, bars, or frames around UI text.
- **Typography:** `Bagel Fat One` for names and numbers, `DM Mono` for lines and labels.
- **One rule for dashed outlines:** only things that are **missing** are dashed (the missing letter in the title, the missing part on your body after failing a barrier, empty nest sites, the null gene icon, unreached islands on the planet model).
- **Spore rule:** Spore was referenced only for how free creature bodies can be. Nothing should look like it came from Spore (`c2_brute.jpg` was rejected for that reason).

![In-engine red clay creature walking with live IK](concepts/engine_walk_f0_1.jpg)

![Approved growth concept: a clay ball becomes somebody over four generations](concepts/c2_growth.jpg)

## 3. Thirteen families of parts

All values come from `src/wild/kin.gd`. Each family has three steps (`0..3`). At step 3, a species branches between the **hunter** form and the **grazer** form depending on what it ate (or rival role). Clay cost is `COST[gene] + step - 1` for steps 1 to 3 (so every further step costs one more clay than the previous step).

| Family | Step 1 | Step 2 | Step 3 (hunter / grazer) | Clay (1 / 2 / 3) | What it does | Barrier |
| --- | --- | --- | --- | --- | --- | --- |
| Eyes | Spots | Eyes | Hawk eyes / Wide eyes | 1 / 2 / 3 | See further; step 2 sees through mist; step 3 heat sight (`F`) or nothing comes from behind unseen | The mist |
| Mouth | Lips | Jaws | Fangs / Grinder | 1 / 2 / 3 | Bite and eat faster; step 2 chews thorns and cracks nuts; step 3 double bite harm or plants fill twice as much | The hedge |
| Legs | Stubs | Legs | Claws / Springs | 1 / 2 / 3 | Faster; step 2 climbs steep slopes; step 3 pounce twice as far or great leap (also clears the canyon) | The cliff |
| Arms | Stumps | Arms | Grip / Throwing arm | 2 / 3 / 4 | Reach high berries; step 2 drags stones away; step 3 holds prey or throws stones twice as far | The rockfall |
| Tail | Bud | Tail | Whip / Larder tail | 1 / 2 / 3 | Turn on the spot; step 2 balance on glazed clay; step 3 knockback lash (`F`) or 1.8x belly store | The glaze |
| Shell | Thick skin | Shell | Ram / Dome | 2 / 3 / 4 | Bites hurt less; step 2 cuts stare burn; step 3 charge (`F`, breaks stones) or pack huddle dome (`F`) | The stare |
| Fins | Webs | Fins | Dash / Dive | 1 / 2 / 3 | Sink slower; step 2 swim deep bog; step 3 speed burst (`F`) or hide underwater | The lake |
| Wings | Flaps | Wings | Swoop / Sails | 2 / 3 / 4 | Longer hops; step 2 hold jump to glide; step 3 lethal air pounce or lift in strong wind | The canyon |
| Spikes | Bristles | Spikes | Horns / Burrs | 2 / 3 / 4 | Hold on in gusts; step 2 steady in storm; step 3 knockback pounce or hurt attackers | The storm |
| Feelers | Whiskers | Feelers | Lure / Song | 1 / 2 / 3 | Earlier warnings; step 2 sense underground snappers; step 3 lure grazers (`F`) or 1.6x heart rate | The snappers |
| Ears | Ear holes | Ears | Bat ears / Fan ears | 1 / 2 / 3 | Hear danger sooner; step 2 hear creeping hunters; step 3 echo shriek (`F`) or island-wide call | None (sense) |
| Nose | Nostrils | Nose | Bloodhound / Trunk | 1 / 2 / 3 | Smell nearest berries; step 2 smell buried finds; step 3 track animals or blow others over (`F`) | None (sense) |
| Glands | Warts | Stink | Poison / Shock | 2 / 3 / 4 | Taste awful; step 2 stink cloud (`F`); step 3 poison bite or electric jolt (`F`, stuns) | None (defence) |

### Clay budget per island

From `src/wild/run_plan.gd` (`RunPlan.CLAY`):

| Island | 1 | 2 | 3 | 4 | 5 |
| --- | --- | --- | --- | --- | --- |
| Clay limit | 6 | 8 | 9 | 11 | 12 |
| Hunters | 1 | 1 | 2 | 2 | 3 |
| Grazers | 5 | 6 | 6 | 7 | 7 |
| Bird active | no | yes | yes | yes | yes |

Shaping, stretching, and thickening the body cost **no clay**, but they trade physical stats (`Kin.measure()` and `Kin.grow()`):

- **Bulk (`bulk`):** heavier bodies take less damage and stand firmer in wind, hold more food (`bulk^0.6`), but move slower (`bulk^-0.25`), tire slightly faster (`bulk^-0.15`), and eat more (`bulk^0.4`).
- **Leg length (`legs_long`):** longer legs move faster when legs are grown, but raise height and appetite.
- **Height (`height`):** taller bodies see further with eyes (`lerpf(1.0, height, 0.4)`), but lose wind grip (`height^-0.3`).

### Wits by generation

Wits unlock automatically with generation number (`Kin.WITS`), at no clay cost:

| Generation | Constant | Unlock |
| --- | --- | --- |
| 2 | `DUCK` | Pack members duck by themselves when a gust approaches |
| 3 | `TOOLS` | Notice that stones and sticks can be thrown (requires Arms step 1+) |
| 4 | `SHOUT` | Can shout/roar to scare nearby rivals (requires Mouth step 1+) |
| 5 | `FLANK` | Pack members approach prey from two sides |
| 6 | `WARMTH` | Heat sight works with Eyes step 1+ |
| 7 | `HOLES` | Avoid pits that others already fell into |
| 8 | `ASK` | "They have started asking what is missing." |

## 4. The ten barriers

Each run shuffles the nine gate families that are not your null gene (`RunPlan.make`), keeping the harshest (`shell`, `feelers`, `spikes`, `eyes`) out of island 1 and separating `eyes` and `feelers` so the two hiding barriers never run back to back. The first five form the campaign.

Each barrier runs coast to coast across `Island.band_x(z) = 3.5 + 1.3 * sin(z * 0.23 + _bend)`. Half-widths come from `Island.BAND_HALF`:

| # | Barrier | Family needed | Half-width | How it works in code |
| --- | --- | --- | --- | --- |
| 0 | The mist | Eyes 2 | 3.8 m | Flat foggy band hiding dark pits (`isl.pits`). Falling in deals damage and throws the leader back. |
| 1 | The hedge | Mouth 2 | 0.9 m | Coast-to-coast thorn wall (`isl.wall`). Mouth 2+ chews openings (`wall_hp`); without it, thorns hurt and knock back. |
| 2 | The cliff | Legs 2 | 1.6 m | Steep ridge rising toward `3.9` m on the approach side. Legs 2 raises climb from `1.0` to `2.9`. |
| 3 | The rockfall | Arms 2 | 1.0 m | Heavy stone line (`isl.wall`). Arms 2+ drags stones aside; Shell 3 hunter charge can also break them. |
| 4 | The glaze | Tail 2 | 3.0 m | Slippery clay slope (`hold` drops to `1.1` / `1.8`). Tail 2 keeps traction and balance. |
| 5 | The stare | Shell 2 | 4.2 m | Sweeping watcher beam behind the band burns exposed skin. Shell 2 cuts `burn` from `0.7` to `0.15`. |
| 6 | The lake | Fins 2 | 2.7 m | Deep bog coast to coast. Below Fins 2, drag slows you and sinking damages or kills. |
| 7 | The canyon | Wings 2 | 1.25 m | Deep crack dropping to `-1.3` m. Wings 2 glides across; Legs 3 grazer (Springs) can also leap it. |
| 8 | The storm | Spikes 2 | 3.2 m | Constant headwind angled back toward the nest (`wind_dir` `-0.88`). Spikes 2 raises `grip` to `2.05`. |
| 9 | The snappers | Feelers 2 | 3.8 m | Hidden jaws at `isl.pits` flush with the ground that snap up on contact. Feelers 2 exposes them. |

Note on `WildSim.can_pass(k)`: `MOUTH` and `ARMS` count as passable once a gap is opened in the physical wall, and `WINGS` also accepts `Legs 3` grazer (`Springs`).

## 5. Living world: larder, rivals, weather, night

- **Shared larder:** `Island.make_wild` places `18` food spots (`food_kind`: `0` low berries, `1` high berries needing arms/tall/wings/trunk, `2` nuts needing Mouth 2+). Eaten spots regrow one portion every `44` s (`34` s on gentle). Slain animals drop meat piles (`meats`).
- **Rivals:** one hunter species and one grazer species per run, optionally rolled from past species. When you breed, `WildSim.answer()` lets each rival grow a visible step that reacts to your parts or behaviour (for example, hunters respond to Shell 2+ with Mouth, or Legs 2+ with Legs; grazers respond to meat eating with Spikes).
- **Food-driven rival numbers:** grazers multiply when `_grazer_food > 5.0` (cap `10`); hunters multiply when `_hunter_food > 2.4` (cap `4`).
- **Day and night:** `dark` cycles over `190` s (`smoothstep` dusk/night/dawn). At night, hunters see further (`+35%`), grow bolder, and heart gain slows (`0.6x`).
- **Weather and bird:** gusts warn ahead by `1.2 + feel` s and blow for `3.4` s. Starting on island 2, a big bird circles, shadows a trailing or young animal, dives, and carries off unprotected prey (Spikes 2+ drives it away; Shell 2+ or leader status resists capture).
- **Oddities:** `src/core/odd.gd` holds 12 oddities (`BURST`, `STICKY`, `RUBBER`, `QUICK`, `HOLLOW`, `LOUD`, `DULL`, `SECOND`, `NOSE`, `FAT`, `BROOD`, `SLEEP`). `WildSim` reads `BURST`, `STICKY`, `QUICK`, `HOLLOW`, `LOUD`, `DULL`, and `FAT`.

## 6. How a body is made

Bodies use one procedural pipeline across all species and limb counts (`src/flesh/`):

1. **Design (`design.gd`):** a spine of 3 to 9 soft balls `(y, z, radius, width)` plus up to 16 parts across the 13 families, each placed at spine parameter `u` with direction `d`, side (`PAIR`, `RIGHT`, `LEFT`, `MIDDLE`), length `l`, thickness `t`, and bend `b`. Six body plans (`climber`, `stack`, `flyer`, `hunter`, `brute`, `blob`) start as a round infant ball and grow toward their target plan over generations until moulded by hand.
2. **Smooth clay field (`flesh_baker.gd`):** the spine and soft limb chains become tapered round cones merged via smooth minimum (`K_SPINE = 0.06` along the spine). Shells form an analytical cap over the back. Hard pieces (teeth, claws, horns, fans, lids, eyes, warts, chimneys, shock coils) are swept meshes.
3. **Dual surface net (`_net()`):** a flood-filled grid extracts a single closed skin mesh at `DRAFT` (`0.066` m), `HERD` (`0.046` m), or `FINE` (`0.031` m) cell size, exploiting bilateral symmetry (`_even()`) when left and right match. Vertex colours encode second colour/shell (`r`), pale clay/belly/teeth (`g`), mouth interior (`b`), and paws (`a`); `CUSTOM0.w` tags hard pieces (`1.0`) and glands (`2.0`).
4. **Live IK motion (`flesh_body.gd`):** zero recorded animation. Every bone rests unturned off the root. Each frame, feet plant on ground height and step by distance walked; two-bone analytical IK (`FleshBaker.knee_of`) places knees and elbows; spring chains trail tails, stalks, ears, and trunks; eyelids blink and jaws open to chew, pant, bite, or speak.

![In-engine growth of a yellow stalk-eyed species from ball to biped](concepts/engine_gen_f5_1.jpg)

![In-engine body baked with spots, feelers, wings, glands, teeth, and claws](concepts/engine_parts_glands.jpg)

## 7. Concepts and verdicts

First round (`c2`, decided 31 December 2026):

| Concept | Verdict |
| --- | --- |
| `c2_growth.jpg` | **Yes.** The whole game is built on a ball becoming somebody over four generations. |
| `c2_stack.jpg` | **Yes.** Kept for its weirdness; all its eyes blink together. |
| `c2_flyer.jpg` | **Yes.** Approved flyer silhouette and flat clay look. |
| `c2_blob.jpg`, `c2_parts.jpg` | **Yes.** Reference for material simplicity, eyes, and part shapes. |
| `c2_climber.jpg` | **Ref.** Used for how limbs join into the body. |
| `c2_hunter.jpg` | **Rework.** Good weirdness, but must speak our visual language (replaced by `c3_hunter_*`). |
| `c2_brute.jpg` | **No.** Straight out of Spore. |

Second round (`c3`, **waiting for owner approval**):

| Concept | What it is for |
| --- | --- |
| `c3_hunter_suitcase.jpg` | A hunter whose whole head opens like luggage. |
| `c3_hunter_many.jpg` | A long hunter with a row of eyes on its back that blink at once. |
| `c3_hunter_folded.jpg` | A hunter that walks like a bridge and looks at you upside down. |
| `c3_ears.jpg` | Big ears, large enough to be a handicap in the wind. |
| `c3_nose.jpg` | Big trunk nose, one of the five senses. |
| `c3_poison.jpg` | Special glands: chimneys that stink. |
| `c3_shock.jpg` | Special glands: coils that sting. |
| `c3_family.jpg` | The young that follow the grown one and carry the next step. |

## 8. What is still being built

Per `.local/plan/PLAN.md` (31 December 2026), these pieces are still in progress or not yet integrated into a playable loop:

- **Package R (rules tuning & `tests/wild_core.gd`):** balance checks for all 10 barriers, pace, larder scarcity, and `< 350 us` tick budget.
- **Package V (world view):** `WildView`, `BarrierView` visuals for all 10 barriers, dashed missing-part outline on the living leader, splats, weather/night/heat/echo rendering. (Early files such as `flesh_bank.gd`, `splats.gd`, `barrier_view.gd`, and `src/wild/shaders/` are present as work in progress.)
- **Package H (controls, camera, HUD):** third-person camera (`lead_camera.gd`), input map (`wild_input.gd`), HUD (`wild_hud.gd`), dry event lines (`wild_words.gd`).
- **Package T (studio shaper table):** interactive body moulding, part sliding/copying, one-step genetic picker, clay balls row (`shaper.gd`, `shaper_icons.gd`, `shaper_marks.gd`).
- **Package P (clay planet):** vertex-shader curling (`src/planet/planet.gdshaderinc`) and whole-planet overview model (`planet_model.gd`).
- **Package S (voices and sound):** procedural formant/additive species voices (`voice.gd`) and 3D world audio pool (`wild_sound.gd`).
- **Package G (game shell):** main game loop (`wild_game.gd`), save format (`wild_save.gd`), title, planet transitions, ending on the last nest (`wild_ending.gd`).

Screenshots of the finished pack-leader build will be added after those packages land.
