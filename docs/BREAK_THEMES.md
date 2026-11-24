# Break themes: ten scenes, ten sounds, a free break

Built overnight on November 24, 2026, at Will's request. The evidence is in `docs/BREAK_RESEARCH.md`;
the rules are in SPEC 4v.

## How it works

- **A break draws a theme** when it starts (`BreakThemes.next`, `apple/HabitArena/Overlays/BreakThemes.swift`).
  The theme is saved with the running break, so hiding and showing the screen keeps it.
- **The shuffle** (`ThemeShuffle`, `ArenaSound/Ambience/Themes.swift`) works like a deck of cards: every
  theme in play comes up once before any comes up again, and a new round never starts with the theme
  just shown. A theme turned off is skipped; one turned back on joins the next round. The deck is
  saved in the app's settings on this Mac, never in the event log.
- **The scene** is drawn in a Canvas at 30 frames a second (`BreakScenes.swift`; the petals stay in
  `BreakScene.swift`). Reduce Motion and snapshots get one still frame.
- **The sound** is made while it plays (`ArenaSound/Ambience/`): a score decides which notes play when,
  each note is rendered whole and added at its time, a nature layer runs beneath, and a feedback-delay
  reverb gives the room. Nothing is looped, so a 20-minute break has no seam and no repeat. A
  background queue renders one second at a time and keeps three seconds queued on an
  `AVAudioPlayerNode` (normal audio, Will's choice; AirPods may switch to the Mac during a break).
  It fades in over 4 seconds and out over 3; the bell still marks the end.
- **Free break**: menu bar panel ("Take a break" with 5, 10, 15, 20), its right-click menu, and the
  Match menu. No points, nothing in the event log. Not during a match; an earned break waiting to
  start starts instead.
- **Settings > Break screen**: Shuffle or keep one scene, and a switch for each scene, with a still
  preview. At least one stays on.

## The ten themes

Every piece is original. The composers named below inspired techniques, not notes.

| Theme | Scene | Music | Nature |
|---|---|---|---|
| Petals at dusk | Pink petals on a slow wind, dusk glows (since November 23) | "Dusk garden": a slow build like a film-score crescendo (Zimmer's "Time" technique): pad, then a soft piano figure over a 4-chord cycle in D-flat (B-flat minor, G-flat, D-flat, A-flat), then low and high strings, then a melody walked from the pentatonic scale | Far birds, glass wind chimes |
| Shore at sunset | A low sun, long clouds, the sun's path glittering on the sea, a wave sliding up the sand every 10 s | "Tide": wide chords in E Lydian (E major 9, C-sharp minor 9, A major 7 sharp 11, B 6/9), 12 beats each; a low swell; high piano notes left to ring; a far glass bell | Waves every 8.5 to 11.5 s (close to 6 breaths a minute), foam |
| Night rain | City lights out of focus behind a wet window; drops that cling and drops that slide | "Night rain": late-night electric piano in D, rolled ninth chords, a soft bass, a few melody notes | Rain: thousands of tiny drops, a soft sheet of water, heavier drops on the sill |
| Aurora | Green curtains with a violet edge over a still lake, stars, dark mountains, the lights mirrored | "Aurora": a pipe organ (Interstellar's idea of a low note as a foundation): sustained chords in A minor over a pedal note, a hummed voice, later a slow high figure; glass glints | Lake ice that sings now and then, echoing |
| Fireflies | A moonlit meadow at the edge of a wood, tall grass swaying, fireflies drifting and glowing | "Summer night": a harp rolling through G (G, E minor 7, C major 9, D sus 4) and one unusual solo voice above it, a breathy low recorder (Göransson's approach: one instrument you do not expect) | Crickets at several pitches and distances |
| Deep blue | Under the sea: light shafts, jellyfish pulsing, a school of fish, kelp, bubbles | "Deep blue": slow dark chords in B-flat minor, 12 beats each, a low swell, calls that slide like far whales, a glass bell high above | The deep's slow swell, clusters of rising bubbles |
| Desert stars | The sky turning slowly around the pole, the Milky Way, dunes with moonlit edges, a rare slow shooting star | "Desert stars": generative, after Eno's loops of unequal length: six bell figures repeating every 17.3 to 37.7 s, so they meet in new combinations; a string drone on D and A | Soft desert insects |
| Koi pond | A pond from above: koi in slow curves, lily pads, lotus flowers, rings spreading on the water | "Water garden": a koto in the yo scale (D, E, G, A, B) in short phrases with rests, a breathy bamboo flute, a singing bowl, a faint drone | A small stream: bubbles over moving water |
| Campfire | A fire under the stars: flames, rising embers, warm light on the ground, trees at the edges | "Hearth": a guitar fingerpicking in G (G, E minor 7, C add 9, D sus 4), a cello singing long notes, a warm pad | A wood fire: a low roar, a faint hiss, crackles in clusters |
| First snow | Snow at three depths over pine forests at dusk, a far cabin with a warm window | "First snow": radical minimalism (Shapiro on Severance: a couple of notes left to ring): a felt piano in F Lydian, two notes at a time, a low note now and then, soft strings later, a celesta like a flake | Far owl calls, snow sliding off a branch |

## Shared musical rules

- Tempo starts near 60 beats a minute and slows over the first six minutes (to 50 to 54), as
  Weightless does.
- The busy layers enter one by one over the first minutes, and every five minutes (from minute four)
  they rest for about 40 seconds, a breath, then return.
- Melodies are walked from the scale (`Melody`): mostly steps, chord tones on strong beats, phrases of
  a few notes with rests; never a fixed tune.
- Layers on a grid are locked to the chord changes however the tempo moves (`Composer.grid`).
- Levels (b329, 20 minutes of each, minute by minute): every piece settles near -25 dB RMS once it
  has built up; the nature sits 7 to 15 dB under the music; peaks stay below -6 dBFS, and a soft
  limiter guards the rest.

## How to check it

- `./build.sh ambience`: each theme's first minute as WAV in `build-output/ambience/` (listen there),
  measured whole, music only and nature only. With `build-output/ambience-long` present, also 20
  minutes of each, measured minute by minute.
- `./build.sh breakshots`: each scene at three moments as PNG in `build-output/breakshots/`.
- `./build.sh soundtest`: the shuffle and sound tests (AmbienceTests): every theme renders clean,
  the same seed gives the same samples, pieces join with no seam, fades work.
