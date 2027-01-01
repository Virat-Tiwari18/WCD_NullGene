# itch.io page

Everything that goes into the form on itch.io, in the order of the form. Draft of 1 January 2027. The parts marked CHECK depend on the finished version.

**Do not set the page to Public before the new version is ready.** itch.io lists a game under "Most Recent" only the first time it is made public. Until then it stays a draft, which can be tried with friends through the secret link.

## Form

| Field | Value |
| --- | --- |
| Title | Null Gene |
| Project URL | null-gene |
| Short description | Lead a small pack of clay animals and grow the body part you are missing. |
| Classification | Games |
| Kind of project | Downloadable |
| Release status | In development, because the open world follows as a big update |
| Pricing | $0 or donate |
| Upload | `NullGene_Windows.zip`, Windows |
| Genre | Adventure |
| Tags | evolution, creature-creator, procedural, 3d, cute, clay, exploration, singleplayer, godot, survival |
| AI disclosure | Yes: graphics, sound, code. Not text and dialogue (CHECK with the owner) |
| Made with | Godot, Blender |
| Average session | About half an hour (CHECK) |
| Languages | English |
| Inputs | Keyboard, mouse, gamepad (CHECK: only tick gamepad when a real one was tried) |
| Accessibility | Tick only what the finished settings really offer (CHECK) |
| Community | Comments |
| Visibility | Draft |

## Text on the page

You lead a small pack of clay animals across a small clay planet. On every island something stands between you and the last nest: a hedge of thorns, a lake, a storm, a canyon. You cannot get past it, because your body lacks the right part.

So you change your body. Feed the pack, build a nest, and shape the next generation by hand. Your young hatch with the new part, grow up, and lead the way across.

**What you do**

- Make your own animal. Drag eyes, jaws, legs, wings or a shell onto a bare lump of clay, as many as you like, wherever you like.
- Walk into things you cannot pass, and see which part would have helped. There are always two, and they play differently.
- Eat, call your pack, build nests, lay eggs and guard the young.
- Watch out for hunters. They live on the same islands and they are after your young.

**Everything is generated.** The animals, the way they walk, their voices and the islands come from code. No animation was recorded. An animal with ten legs has to work out how to walk on ten legs.

**New to games?** The game asks you at the start. If you say yes, it shows you every key and every next step.

**Good to know**

- Windows 10 or 11, 64-bit, with a graphics card that supports Vulkan. It was made on a laptop with an RTX 3050. CHECK: weakest computer it was tried on.
- One journey takes about 20 to 30 minutes. It saves at the start of every island. CHECK
- Unzip it and start `NullGene.exe`. Windows may show a blue window that says it does not know the game. Choose More info, then Run anyway. It appears because the file is not signed.
- Mild cartoon danger: clay animals can be bitten and fall apart into lumps of clay. There is no blood.

**How it was made.** Null Gene began as the Winter Capstone Project of Digis and IITGN, with the theme "The Missing Piece". It is made with Godot and Blender. The textures were made with Qwen-Image, the sounds with Stable Audio and the music with ACE-Step. The code was written with AI. It is inspired by Spore, and no assets from it are used.

Found something broken? Write it in the comments below, with what you were doing when it happened.

## Pictures

| What | Size | State |
| --- | --- | --- |
| Cover | 630 x 500 | Done: `cover.png`, and `cover_large.png` at twice the size. The animals of the splash screen, and the missing letter in purple |
| Screenshots | 6, 1920 x 1080 | Done for 1.1, in `shots/`: the table, the pack, the two missing parts at the canyon, a hunter, the beach, the planet. All from the real game, played by the test player |
| Trailer | 30 to 45 seconds, on YouTube | From the finished version: bare lump, drag, walk, fail, dashed part, eggs, cross |
| Page theme | Background #E8E3DA, text #2B2624, links #8A35C8, buttons #F7BC26 with dark text | Colours of the title and the icon |

A cover is not shown on the page itself once there are screenshots, only in lists.

## Upload

By hand: Edit game, Uploads. With butler, the uploader of itch.io, later versions are only sent as the difference:

```text
butler login
bash tools/itch_push.sh ACCOUNT 1.1.0
```

## Before it goes public

- [ ] All tests pass on the commit the exe is built from
- [ ] Zip downloaded from the draft page on a different computer, unzipped and played to the end
- [ ] Two people who have never seen the game have played it, with somebody watching and saying nothing
- [ ] A real gamepad was tried
- [ ] Sound was listened to with headphones and with laptop speakers
- [ ] The version on the title, in the exe and on itch.io is the same
- [ ] Every CHECK on this page is settled
