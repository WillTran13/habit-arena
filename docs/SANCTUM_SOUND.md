# The Weeping Sanctum: sound

Added November 30, 2026. Three parts, each with its own switch in the cave:

1. **Music** (background). It rests while a break's music plays, so two pieces never play at once.
2. **Waterfall**: the falls from the Saint's hands.
3. **Effects**: a sound for every moment of the page, and the sound of a prayer, which lasts for as long as the Saint reads.

The waterfall and the effects play on while a break's music plays.

Balance (Will, November 30, 2026): with all three on, the effects are the loudest. The music plays at 50% of their level and the waterfall at 30%. During a prayer the music fades slowly to silence (over `sanctum_music_fade_seconds`, 3) and comes back when the prayer is done. Under a great moment (the answer, a lotus released) it steps back, then returns.

All of it is made in code (ArenaSound), as every other sound of the app is. No samples, no loops.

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

## 2a. The recorded music and prayer (November 30, 2026: what the app plays now)

Will made the takes with Gemini (Lyria 3 Pro) from the prompts in our chat of November 30, 2026, and picked them.

| Part | Takes | Order | Join |
|---|---|---|---|
| Music | `main-1` to `-3`, `variant-1` to `-3` (about 2:52 each after the cut) | shuffled: each once per round, never the same twice in a row (`PieceDeck`) | 6 s equal-power crossfade |
| Prayer | `prayer-1` (Will's favorite, first), `prayer-2` (about 0:53 each) | in turn: 1, 2, 1, 2 ... | 3 s equal-power crossfade |

- Raw takes: `apple/Sound/Source/raw/sanctum/` (Git LFS). Built: `apple/Sound/Sanctum/*.m4a` and `sounds.json` (Git LFS for the audio).
- `apple/tools/sound/build_sanctum.py` cuts the silence at the start and the fade-out at the end (the model adds one even when asked not to), sets the level (music -27 dB RMS, prayer -24 dB RMS, peaks under -3 dBFS), estimates the key, and writes AAC at 192 kbps.
- Keys measured: the music is A minor (the same notes as D Dorian, the mode of the page's bells and bowls); the prayer is B-flat major (the "Keeper prays" notes A, F, D are in it).
- The app (`SanctumRecorded.swift`, `FilePiece`) reads the files as it plays, joins them, and fades in at the start. If the files are missing, it plays the coded music and prayer below.
- To add or replace a take: put the MP3 in the raw folder, run `python3 apple/tools/sound/build_sanctum.py apple/Sound/Source/raw/sanctum apple/Sound/Sanctum`, rebuild the app.

## 2. The coded music (the fallback) (ArenaSound `SanctumStream(.music)`, `SanctumScore`)

Second design (November 30, 2026). Will asked for a fairy fountain in the spirit of Breath of the Wild, and for music that complements the page's other sounds and does not cover them. The first design (a held organ and choir on open fifths) filled the same space as the bells and the choir of the effects.

A harp is the fountain. Bars of 32 even steps (0.42 s each, 13.4 s a bar):

| Steps | The harp |
|---|---|
| 1 to 16 | The fall: groups of four notes going down the chord, each group starting one step lower |
| 17 to 24 | The rise: straight back up |
| 25 to 32 | Rest (one or two late notes at most) |

Around it, only light things:

| Layer | Voice | What it plays |
|---|---|---|
| Floor | harp, low | the chord's root, once a bar |
| Choir | hummed "oo" | the root and its fifth, soft, late in and early out |
| Glass | glass bell | answers the harp's highest note an octave up, with two fading echoes |
| Piano | felt piano | two or three notes in the rest at the bar's end, then silence |
| Bowl | singing bowl | once, each time the music comes home |

Chords, all in D Dorian: D minor 9 (home), A minor 7, F major 7, G add 9, C major 9, E minor 7. Every fourth bar is home. The bar before home is thin (half the notes): a breath.

Why it leaves room: plucked notes die away at once, so the level drops between notes and in each bar's rest. The bells, the choir and the prayer are heard through it. (Test: `testTheMusicLeavesRoom`.)

It never repeats: a seed (the time you came in) draws the chords and the notes. It is not the Great Fairy's Fountain tune: only the idea of a harp falling through chords is shared.

## 3. The effects

The waterfall (ArenaSound `SanctumStream(.water)`, its own switch): the falls from the Saint's hands, as one steady, soft rush. No bubbles and no drops: Will found them distracting (November 30, 2026).

The prayer (ArenaSound `SanctumStream(.prayer)`, under the effects switch): it plays from the moment the Keeper prays until the answer comes, however long the Saint reads. The Keeper's low hummed line circles D and never arrives (D E D C, D F E D, one note every 8 seconds) over a held fifth, with a high, even shimmer of glass above it and a bowl every second bar.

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
| While the Saint reads | The prayer (above), for as long as it takes | stream `.prayer` | - |
| The Saint answers | A low gong, three bells rising, a choir that opens, three lights as the lanterns rise | `sanctumAnswer` | moments |
| A past reading is shown again | Two soft bells | `sanctumRecall` | actions |
| A lotus is released as a quest | The grandest sound of the page. Glass dust and a run of nine notes that climbs. Then, 1.5 s in, as the beam from the sky flares: a gong and a drum, four bells opening through the fifth, a full choir from low D to high A, and sparks that fall after | `sanctumRelease` | moments |
| A fix or an idea's steps become quests | The bead on her halo rings once | `sanctumBless` | actions |
| You pray when it is not possible (the Saint rests or is silent) | A bowl touched and held still | `sanctumRest` | actions |
| The reading fails | The app's own error sound | `error` | interface |

## 4. Switches and levels

- Three small marks in the cave's lower left corner: a note (music), a drop (waterfall), a bell (effects). Lit: on. Dim with a stroke: off. Each Mac keeps its own (`sanctum.music`, `sanctum.water`, `sanctum.effects`).
- All are under the app's sound switch (Settings > Sound). The short sounds also follow their kind's switch there.
- While a break's music plays, the Sanctum's music rests; the waterfall and the effects go on.
- Each part's "100%" is the same loudness as composed (its loudest 300 ms is about -21 dB, the level of the great moments; test `testThePartsAreLevelAtFull`). The page plays each at its share of that, from `config/rules.json`: `insider.sanctum_music_volume` 0.5, `sanctum_water_volume` 0.3, `sanctum_prayer_volume` 0.7. During a prayer the music is silent. Under a great moment it plays at `sanctum_music_under` (0.45) of its own level.
- One limit: the short sounds are the Mac's sound effects, so they follow the Mac's alert volume. The music, the waterfall and the prayer follow the main volume. The balance above holds when the two are set alike.

## 5. How to hear and measure it

`./build.sh sanctum` writes the music, the water and every effect as WAV into `build-output/sanctum/`, with their levels (`sanctum.tsv`) and ten minutes of the score (`sanctum-score.tsv`). `./build.sh soundtest` runs the tests (`SanctumTests`).
