# The Weeping Sanctum: sound

Added November 30, 2026. Will asked for two parts, each with its own switch:

1. **Music** (background). It rests while a break's music plays, so two pieces never play at once.
2. **Effects**: the water, and a short sound for every moment of the page. These play on while a break's music plays.

Both are made in code (ArenaSound), as every other sound of the app is. No samples, no loops.

## 1. What makes a place sound holy (research)

The same few things come back in sacred sound across cultures:

| Ingredient | Where it comes from | How the Sanctum uses it |
|---|---|---|
| A drone that never moves | The ison of Byzantine chant, the tanpura in Indian music, an organ's pedal note | A low D under every bar |
| Open fifths and octaves, no third | Plainchant's organum (parallel fifths), temple bells' strong fifth | The organ and the choir only play a root and its fifth |
| A church mode | Gregorian chant (Dorian). Breath of the Wild's Temple of Time keeps its melody in Dorian over fifths that lead nowhere | D Dorian; chords that only rest, never "resolve" |
| Struck metal with a long ring | Singing bowls and standing bells (Buddhist practice: the bell is "invited" to begin something), Japanese temple bells, church bells, gongs that mark a cycle | A bowl each time the piece comes home; bells and a gong for the answer |
| The human voice on a vowel | Chant in most traditions | A hummed choir; the Keeper's low prayer |
| A long tail | A Gothic cathedral rings for 6 to 10 seconds; chant was written for that | A stone room of about 8 seconds for the music |
| Silence between sounds | A bell is left to ring out before the next | A few glass notes, then a long rest |

Breath of the Wild's shrine music mixes electronic tones with old instruments, is centered on one key, and stays ambient. The Sanctum takes the idea, not the tune: sparse glass notes with echoes over a still bed.

Calm: the bed swells and settles every 10 seconds (6 breaths a minute), as the break music does.

## 2. The music (ArenaSound `SanctumStream(.music)`, `SanctumScore`)

Bars of 16 seconds. Each bar rests on one open fifth of D Dorian (D-A, C-G, G-D, A-E, F-C). Every fourth bar comes home to D, with a bowl.

| Layer | Voice | What it plays |
|---|---|---|
| Drone | low sine | D, always |
| Bed | pipe organ | the bar's root and fifth, held; each bar rings into the next |
| Choir | hummed "oo" | the fifth and octave above, late in and early out; sometimes the ninth |
| Lights | glass bell and celesta | 2 to 4 notes, each with two fading echoes, then a long rest (8 bars in 10) |
| Harp | plucked | a slow rise through the fifth, now and then |
| Bowl | singing bowl | once, as the piece comes home |

It never repeats: a seed (the time you came in) draws the places and the notes.

## 3. The effects

Continuous (ArenaSound `SanctumStream(.water)`): the falls from the Saint's hands, as one steady, soft rush. No bubbles and no drops: Will found them distracting (November 30, 2026).

Short sounds (`Cue.sanctum...`, played by `SanctumSound.play`):

| Moment | Sound | Cue | Kind |
|---|---|---|---|
| You open the Sanctum tab | A low bowl, the cave's air, two glass notes rising a fifth | `sanctumEnter` | moments |
| You leave | The same fifth, falling; the bowl far away | `sanctumLeave` | actions |
| You point at a thing (or walk to it with the arrows) | One small glass note (three in turn) | `sanctumHover` | interface |
| The card opens | Stone slides, a small bell | `sanctumOpen` | interface |
| The card closes | Stone | `sanctumClose` | interface |
| Another part of the reading (a chip, another thing) | A glass tick | `sanctumTurn` | interface |
| You open a koi | A drop into the pool | `sanctumKoi` | actions |
| The Keeper prays | The bell is invited (two bowls); three glass notes fall as the lanterns come down | `sanctumPray` | actions |
| While the Saint reads | The Keeper's low prayer: a hummed line with the pulse of murmured words. It stops when the answer comes | `sanctumChant` | actions |
| The Saint answers | A low gong, three bells rising, a choir that opens, three lights as the lanterns rise | `sanctumAnswer` | moments |
| A past reading is shown again | Two soft bells | `sanctumRecall` | actions |
| A lotus is released as a quest | Glass dust rising and thinning, then a bell and a short choir as the light comes down | `sanctumRelease` | moments |
| A fix or an idea's steps become quests | The bead on her halo rings once | `sanctumBless` | actions |
| You pray when it is not possible (the Saint rests or is silent) | A bowl touched and held still | `sanctumRest` | actions |
| The reading fails | The app's own error sound | `error` | interface |

## 4. Switches and levels

- Two small marks in the cave's lower left corner: a note (music) and a drop (effects). Lit: on. Dim with a stroke: off. Each Mac keeps its own (`sanctum.music`, `sanctum.effects`).
- Both are under the app's sound switch (Settings > Sound). The short sounds also follow their kind's switch there.
- While a break's music plays, the Sanctum's music rests; the water and the short sounds go on.
- Levels: `config/rules.json`, `insider.sanctum_music_volume` and `insider.sanctum_water_volume`.
- The music sits at a break theme's level (measured: -27.9 dB RMS; the Dusk Garden's music -27.5). The water sits about 12 dB under it.

## 5. How to hear and measure it

`./build.sh sanctum` writes the music, the water and every effect as WAV into `build-output/sanctum/`, with their levels (`sanctum.tsv`) and ten minutes of the score (`sanctum-score.tsv`). `./build.sh soundtest` runs the tests (`SanctumTests`).
