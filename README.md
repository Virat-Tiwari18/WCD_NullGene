# Null Gene

Null Gene is a 3D creature game made in Godot 4.8 for the Digis brief, where the theme is The Missing Piece. You shape a clay species out of limited points, send a herd of fourteen across a blank seeded island, and find out which part is getting them killed so you can pull it off.

![A green clay species called Borro with eyes and four legs standing on a pale dish in the creator](docs/captures/03_creator_starter.png)

## How to play

The game opens on its title with one letter missing, drawn as a dashed outline. Click the gap (or press Enter or Space) to put the letter in and begin.

On each island you shape a single species at the nest using a fixed lump of clay. Every part you wear and every step you stretch or widen the body costs clay, and taking a part off gives its clay back. With no clay left you can still mould: what you pull out is taken from the rest of the body. Bumps, horns and tails, and longer or thicker parts, are free and change only the look. When you press Release, fourteen animals hatch and find their own way to the missing piece on the far side of the island. As they move and look around, unworked pale clay rises into terrain and colour.

Seven of the fourteen must arrive to carry the piece home. An animal that falls melts into a low drop of its own clay. After a run, two short lines say how many made it home, what killed the others, and, after a win, how many you saved by leaving a part off. Winning sets the island piece into a five-piece table and brings home a new part plus extra clay for the next island. After a loss, press Reshape and the clay of the fallen rolls back to the nest and into your creature. The shape you give it stays with it from island to island, onto the table and into the ending.

No two of the fourteen look quite alike: each hatches with its own colour, proportions and bumps. After a run, click "Choose who carries on" to go up to the ones that got home, and click one. The next herd takes after it, so your species drifts, generation by generation, toward the ones you pick. If you choose nobody, your own design carries on unchanged.

![A family of clay creatures gathered round the dashed outline of the missing piece, a dashed ring under the chosen one](docs/captures/28_who_carries_on.png)

![Six clay species moulded into different shapes: long neck, hump, big belly, thin waist, horns with a snout, and a small tail](docs/captures/26_shaped_six.png)

Each of the five islands also hides a fossil away from the main route, marked by a dashed ring on the ground. To dig it up, put on a part that hurts you there and whistle the herd over (press Whistle, then click the ring). The herd that does it will probably not get home, but you keep what it finds: a new shape for that part. Shapes only change how a part looks. A win brings the whole island to life, so you can see where a fossil is still buried and go back for it.

Winning an island also brings up something else: an old skin, a flat piece of clay with a marking pressed into it. It lies off the way home too, but a herd that wins there can reach it if you whistle. You have one whistle per run, so it takes a trip of its own. Each of the five skins is a marking your species can wear: ringed, cracked, dipped, zigzag or swirled.

![A herd of green creatures digs up an old skin with a ringed marking, now in their own green](docs/captures/30_old_skin.png)

![Two green creatures on a teal hill watch a clay frog leg rise out of a dashed ring in the ground](docs/captures/22_dig_up.png)

When all five pieces are set into the table, a round gap remains in the middle with no island to fill it. You pick any species you made, pull off its parts one by one, and watch the bare clay ball it started as roll into place.

After the ending, a dashed outline lies beside the table for loose seeds. Click it (or press Enter), type any word up to 16 characters or accept the suggested one, and that word becomes a fair island. Islands you win stay beside the table as clay pebbles with the species that won them on top (up to 12, replacing the oldest), and clicking a pebble lets you play that island again with that species.

## Controls

| Where | Input | Action |
| --- | --- | --- |
| Title | Click the dashed "e", Enter, or Space | Put the letter in and start |
| Creator | Click a body part, or keys 1 to 6 | Pull a part off or press it on |
| Creator | Drag a body part over the skin | Slide it to a new position (mirrored pair) |
| Creator | Drag a body part away from the body | Stretch its clay neck until it snaps off |
| Creator | Click a dashed ghost outline or bead | Put a removed part back on |
| Creator | Scroll over a part, or Up / Down | Resize the part (small, normal, large) |
| Creator | Right-click a part or its bead, or C with a bead selected | Change the part's shape, once its fossil is found |
| Creator | Right-click the body, or Shift+C | Change its skin, once an old skin is found |
| Creator | Drag the body | Mould the clay shape |
| Creator | Shift and drag the body | Pull out a bump, horn or tail (up to six); push it back in to remove it |
| Creator | Shift and scroll over a bump | Make it fatter or thinner |
| Creator | Shift and drag a part, or Shift and arrow keys | Make it longer, shorter, thicker or thinner (free) |
| Creator | Ctrl+Z | Undo |
| Creator | Scroll over the body, or W / S | Fatten or thin the body ball |
| Creator | Q / E, A / D, R / F | Step through the four body balls, move along spine, move up or down |
| Creator | Left / Right | Move keyboard selection across owned beads |
| Creator | Shift+N | Start a new species (colours, shapes, name) after the first run; its ancestors start again too |
| Creator | Space, Enter, or click Release | Hatch and release the herd |
| Run | Click Whistle, or W | Get ready to whistle (once per run); Esc or a click off the island cancels and keeps the whistle |
| Run | Then click the island | Call the herd to that spot, marked with a dashed ring |
| Run | Or click To the piece, or W again | Call the herd to the missing piece |
| Run | Space, or click Speed | Switch between 1x and 4x (kept until you change it) |
| Run | Enter, or click Skip to the end | Go to the result, once seven are home or fewer than seven are left |
| Result | Space, Enter, or click the button | Reshape after a loss, or Take it home after a win |
| Result | Click Choose who carries on, or an animal that got home | Go up to them; Whole island or Esc goes back |
| Result | Then click one, or Left / Right | Choose the one the next herd takes after (click it again to take that back) |
| Table | Click the next dashed gap, or Enter | Open the next island (or replay a set piece by clicking it) |
| Ending | Click a species, or Left / Right and Enter | Choose which species enters the round gap |
| Ending | Click a part, or drag it away | Pull parts off until only the bare body remains |
| Ending | Click the ball, drag it, or Enter | Let the bare ball roll into the gap |
| Table (after ending) | Click the dashed outline beside the table, or Enter | Open the seed line and type a word (Esc or click elsewhere to close) |
| Table (after ending) | Click a clay pebble | Replay that won loose island with its winning species |
| Island camera | Right or middle mouse drag, scroll wheel | Orbit and zoom (stops auto-follow during a run) |
| Anywhere | Esc | Open or close settings (pauses playback during a run). Controls lists these keys; Back to the table leaves an island, and the body on its nest waits there |
| Anywhere | F11 | Toggle full screen |
| Anywhere | M | Toggle less motion (when settings are closed) |

## The Missing Piece

The theme is not only the puzzle piece at the end of each island. It is the rule of the game:

- **One visual word for missing.** Dashed outlines mark the missing letter in the title, removed body parts, empty beads, buried fossils, missing table pieces, and the round gap at the centre.
- **The same clay all the way.** What falls melts back into clay, rolls home, and becomes the next try. The bare ball at the end is that clay too.
- **Clay as a zero-sum budget.** Adding a part or stretching the body spends clay that cannot be spent elsewhere.
- **Each gift is the next trap.** Carrying a piece home rewards a new part that the next island punishes: legs catch wind on island 1, the shell sinks in bog on island 2, eyes draw the stalker on island 3.
- **Progress by taking away.** Surviving means removing what hurts you, and the ending finishes the idea when a bare ball turns out to be the final missing piece.

## Open and export

1. Install Godot 4.8 (the project uses the Forward Plus renderer with OpenGL 3 fallback).
2. Open `project.godot` in Godot and run the main scene (`res://scenes/main.tscn`), or press F5.
3. To export the Windows executable headless (output goes to `build/NullGene.exe`, using the `Windows` preset in `export_presets.cfg`):

```text
godot --headless --path . --export-release "Windows" build/NullGene.exe
```

Save data is written to `user://save.json` and settings to `user://settings.cfg`.

## Run tests headless

The 13 test scripts cover all core logic, balance checks, shaders, save handling, fossils, and a full campaign play-through, and run without a GPU:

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

`tests/balance.gd -- --clay` runs the moulded-build search and takes a few minutes. The other scripts finish quickly.

## How assets were made and credits

Creature bodies, limbs, shells, islands, table pieces, and all animations are built by code at run time. Small sculpted end pieces (feet, lids, fins, spikes, antenna tips) and island props are `.glb` meshes made with Blender 5.3. Clay textures, sound effects, and music were made with local AI models.

From `assets/credits.txt`:

- Made with Godot 4.8 and Blender 5.3
- Clay textures: Qwen-Image 2.1, run locally in ComfyUI
- Sounds: Stable Audio 3 Small. Music: ACE-Step 1.5
- Type: DM Mono and Bagel Fat One, SIL Open Font License
- Inspired by Spore (Maxis, 2008)

For how the game is designed, balanced, and built, see [docs/DESIGN.md](docs/DESIGN.md).
