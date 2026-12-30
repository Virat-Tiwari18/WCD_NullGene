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

Second round, made after those verdicts (31 December, waiting for a yes or no):

| Concept | What it is for |
|---|---|
| `c3_hunter_suitcase` | A hunter whose whole head opens like luggage. |
| `c3_hunter_many` | A long hunter with a row of eyes on its back that blink at once. |
| `c3_hunter_folded` | A hunter that walks like a bridge and looks at you upside down. |
| `c3_ears`, `c3_nose` | Two of the five senses, big enough to be a handicap in the wind. |
| `c3_poison`, `c3_shock` | The special glands: chimneys that stink, coils that sting. |
| `c3_family` | The young that follow the grown one and carry the next step. |

`engine_*.jpg` are pictures from the running game, made the same night: bodies grown from a seed by one melted field of clay (metaballs) with bones inside.
