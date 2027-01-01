# Null Gene

A game by Virat Tiwari for the Winter Capstone Project, Digis and IITGN.

You lead a small pack of clay animals across the islands of a small clay planet. Each island has a barrier you can only get past with a body part you don't have yet. You find out by failing. Two parts would help, they play differently, and your next generation can grow one of them.

The theme of the brief was The Missing Piece. In this game the missing piece is always a part of your own species.

![The title: Null Gene with one letter missing, a ball of clay and the Start button](docs/book/img/start.jpg)

## Play it

Windows 10 or 11, 64-bit. Unzip the folder and start `NullGene.exe`. Nothing needs to be installed. If Windows shows a blue "Windows protected your PC" window, choose More info, then Run anyway. It appears because the file is not signed.

The first time you start it, the game asks whether you have played games like this before.

- **No, this is new to me.** Every step is shown with a picture of the keys to press and an arrow, in the tutorial and on every island after it. Words come only if you are stuck. The camera turns towards the next place by itself, easy mode is on, and the journey has three islands. It takes 10 to 20 minutes.
- **Yes.** A short tutorial, which you can skip, then a journey of five islands. It takes 20 to 30 minutes.

You can change this later under Settings, New player help. Both ways keep their own saved game. "Start over" appears on the first screen once you have a saved journey. The first journey is the same for everyone, and every one after that is generated new.

![The first island for a new player: the card at the top shows which keys to press, the arrow shows where](docs/book/img/guide.jpg)

## New in version 1.1

- Every part is useful in more than one way, and six pairs of parts do something together.
- In a new journey every island asks for a part you do not have yet.
- The danger rises to a first peak on the third island, rests on the fourth and is highest on the fifth. In easy mode hunters come later and bite softer.
- Holes and snappers no longer kill an animal that has the right part, and a pond no longer drowns a whole pack.
- The screens say more plainly what happened and why, and there are more settings: look speed, inverted look and no red flash.

## How it works

After the tutorial you make your first animal. It starts as a bare body without legs, eyes or a mouth. You drag parts from the tray onto it, as many legs as you like, and choose colours and a pattern.

![Making an animal: the bare body, eyes and a mouth, legs, colours and stripes](docs/book/img/birth.jpg)

1. **Try.** Walk your pack from the nest to the egg on the far side. Something blocks the way: a hedge, a lake, a storm, a canyon.
2. **Fail.** The two parts that would help appear as dashed outlines on your animal. Jaws chew a gap in the hedge for everybody, a shell pushes through the thorns alone.
3. **Eat.** Berries, nuts, mussels or meat. A fed pack makes hearts.
4. **Build and lay eggs.** Three hearts pay for a nest closer to the barrier, four for eggs. Berry canes give more hearts, a ring of stones is safe, warm ground makes the young grow fast.
5. **Shape.** At the table you put on the missing part and reshape the body as much as you like. A new part costs clay. Shape, colours and more legs are free. Then lay two strong eggs or five weak ones.
6. **Guard.** The young carry the new part. They grow up in about a minute, sooner if they eat.
7. **Cross.** Switch to a grown young one, get past the barrier and bring three of you to the egg. Nobody gets through without one of the two parts.

Hunters live on the same islands. They follow you, bite and take the young first. A full pack can beat a single hunter, an animal on its own usually cannot.

Two strong parts on one animal can do something together that neither can do alone. Wings and fins skim over the water, a shell and a tail roll up into a ball, ears and jaws throw a false call that sends hunters to the wrong place.

![Six pairs of parts and what they do together: skim, ball, dig, thorn throw, eel and false call](docs/book/img/pairs.jpg)

After an island you choose a mutation: three living animals show you what each one does.

Your species also has one family of parts it can never grow, its null gene. The last nest of a journey is empty, and your species is what was missing there.

![A red animal at the canyon. Thin dashed outlines show wings and longer legs, a thought bubble shows the same two parts](docs/book/img/missing.jpg)

![The studio table: jaws are being dragged onto the animal. Two circled parts would get it past the next barrier](docs/book/img/table.jpg)

![Three living mutations to choose from: fat, hollow bones and quick](docs/book/img/odd.jpg)

## Controls

| Input | What it does |
| --- | --- |
| WASD, mouse | Walk and look around |
| Shift | Run |
| Space | Jump. With wings, hold it to glide |
| Click | Attack |
| E | Eat, build a nest, lay eggs, dig, pick things up |
| F or right-click | Use your special part. R switches to the next one |
| Q | Call your pack |
| C or Ctrl | Crouch |
| Tab | Switch to the grown young one |
| Scroll wheel | Zoom |
| Esc | Pause, settings, easy mode, new player help, all controls |
| F11 | Fullscreen |

At the studio table:

| Input | What it does |
| --- | --- |
| Drag a picture | Put that part on the body |
| Click a picture | Grow a part you already have |
| Drag a part | Move it. Away from the body takes it off |
| Drag a foot | Set where the leg stands |
| Drag the body | Reshape it. Hold Alt to pull out a new lump |
| Scroll on a part | Length. With Shift thickness, with Ctrl bend |
| M, V, X | Mirror, change shape, remove |
| Z | Undo |
| Enter | Lay eggs |

Gamepads work too. B eats and builds, X attacks. The game saves at the start of every island.

## What is generated

- **Bodies.** A species is a list of numbers: a spine of three to nine soft balls and up to sixteen parts. They are melted into one skin (metaballs, as in Spore), with the bones inside.
- **Movement.** No animation was recorded. Feet plant themselves on the ground and step as the body moves, with two-bone inverse kinematics.
- **Voices.** Each species gets its sounds from its body. A big one sounds deep, a small one squeaks.
- **Islands.** One word decides the ground, the barrier, the food, the homes of the hunters and who lives there.
- **The planet.** The rules run on flat ground. When the camera pulls out, a shader bends the island into a ball.

![Eight first generations grown from eight different words](docs/book/img/cast.jpg)

## Documents

| File | What is in it |
| --- | --- |
| [Design document (PDF)](docs/Null%20Gene%20design%20document.pdf) | The idea, the rules, how it was made. Start here. |
| [docs/DESIGN.md](docs/DESIGN.md) | The same in more detail, with all numbers |
| [docs/DECISIONS.md](docs/DECISIONS.md) | What was decided, when and why |
| [docs/CODE.md](docs/CODE.md) | Which script does what, and how to run the tests |
| [docs/DESIGN_HERD.md](docs/DESIGN_HERD.md) | The first version of the game, from 29 December (branch `first-version`) |

## Source code

The source code is at https://github.com/Virat-Tiwari18/WCD_NullGene, and the finished game is under Releases there.

## Open and export

1. Install Godot 4.8 with its Windows export templates.
2. Open `project.godot` and press F5. The main scene is `res://scenes/wild.tscn`.
3. Export from the command line:

```text
godot --headless --path . --export-release "Windows" build/NullGene.exe
```

To check that an exported file runs, start it like this. It saves pictures of the splash screen, the title and the tutorial island next to the given path, then quits. It does not touch a saved game.

```text
NullGene.exe -- --shot C:\path\to\proof.png
```

The run is saved in `user://wild_run.json`, the run of a new player in `user://wild_run_first.json`, and the settings in `user://settings.cfg`. The tests are described in [docs/CODE.md](docs/CODE.md).

## Credits

Made with Godot 4.8 and Blender 5.3

AI models: Qwen-Image 2.1 for textures, Stable Audio 3 Small for sound, ACE-Step 1.5 for music

Code written with AI

Fonts: DM Mono and Bagel Fat One, SIL Open Font License

Inspired by Spore (Maxis, 2008). No assets from it are used.
