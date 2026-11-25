# Break themes: ten scenes, ten sounds, a free break

Built overnight on November 24, 2026, at Will's request. The evidence is in `docs/BREAK_RESEARCH.md`
(what makes music calm) and `docs/BREAK_MUSIC_RESEARCH.md` (what makes it good, and nostalgic); each
piece's intention page, written before its score, is in `docs/BREAK_SCORES.md`; the rules are in
SPEC 4v.

## How it works

- **A break draws a theme** when it starts (`BreakThemes.next`, `apple/HabitArena/Overlays/BreakThemes.swift`).
  The theme is saved with the running break, so hiding and showing the screen keeps it.
- **The shuffle** (`ThemeShuffle`, `ArenaSound/Ambience/Themes.swift`) works like a deck of cards: every
  theme in play comes up once before any comes up again, and a new round never starts with the theme
  just shown. A theme turned off is skipped; one turned back on joins the next round. The deck is
  saved in the app's settings on this Mac, never in the event log.
- **The scene** is drawn in a Canvas at 30 frames a second. Since break-scenes-v2 (November 24) it is
  Will's painted art, cut into layers and moved (`PaintedScenes.swift`, `docs/BREAK_PAINT.md`); the
  drawn scenes (`BreakScenes.swift`; the petals in `BreakScene.swift`) show if a theme's art is
  missing. Reduce Motion and snapshots get one still frame.
- **The sound** is made while it plays (`ArenaSound/Ambience/`): a score decides which notes play when,
  each note is rendered whole and added at its time, a nature layer runs beneath, and a feedback-delay
  reverb gives the room. Nothing is looped, so a 20-minute break has no seam and no repeat. A
  background queue renders one second at a time and keeps three seconds queued on an
  `AVAudioPlayerNode` (normal audio, Will's choice; AirPods may switch to the Mac during a break).
  It comes in over 4 seconds (its melodies over the first 1.2: see "How a break begins" below) and
  fades out over 3 (6 at the end of a break, so its bell rings out). The end
  is marked by the piece's own bell, in its key: a singing bowl on its home chord's root, then its
  fifth (the app's bell, A then E, rubbed against the petals', shore's and deep's home chords). With
  the break sound off (the speaker button, or the app's sound), the break is silent, its end too:
  the screen says "Break over". When the screen comes
  back after Esc, or the sound is turned off and on, the music picks up where the break is: the
  piece runs to that moment in silence and goes on exactly as it would have, every layer in its
  place, the long notes still sounding (`AmbienceStream(from:)`, `Composer.begin(at:)`).
- **Sound and picture move together** (fourth pass). The scene counts seconds since the start of
  the UTC day (`SceneClock`), and the break's sound is told that clock when it starts
  (`AmbienceStream(sceneClock:)`), so what moves on the screen and what you hear keep time, after
  Esc, across midnight and after the output changes (AirPods in or out: the music begins again
  where the break is, `BreakMusic.realign`): the bed of every piece breathes with the scene's 10-second light;
  the shore's waves break as the water starts up the sand; a campfire log pops with a puff of
  sparks (`FirePops`); the night rain falls beyond the glass as hard as it sounds (`RainShower`);
  in the first snow, a near pine sheds the snow from a branch as you hear it slide (`BranchSnow`);
  the petals' wind chimes ring more while the gusts blow the petals (`PetalWind`); the deep's
  bubbles rise from their vents as you hear them (`DeepBubbles`). The music answers the screen
  too (fifth pass): the shore's high piano notes ring like foam just as a wave you see breaks; the
  petals' violin comes a little nearer while a gust carries the petals; the night rain's melodies
  grow softer while the shower you see is heavy; in the first snow a celesta now and then answers
  a branch's slide with two falling notes from the same side; in the desert a soft glass glint
  rings as each shooting star crosses the sky (`ShootingStars`, now shared by the picture and the
  sound; `Composer.sceneClock`). Each of these repeats every
  day (the rain's swells and the wind's gusts turn a whole number of times a day): a break
  picked up past midnight UTC counts its sound from the day it began and its new screen from
  today, and the two still agree.
- **Free break**: menu bar panel ("Take a break" with 5, 10, 15, 20), its right-click menu, and the
  Match menu. No points, nothing in the event log. Not during a match; an earned break waiting to
  start starts instead. A free break that is over ends by itself once its screen is hidden (an
  earned one waits for its Done, which gives the care points).
- **Settings > Break screen**: Shuffle or keep one scene, and a switch for each scene, with a still
  preview. At least one stays on.

## The ten themes

Every piece is original. The composers named below inspired techniques, not notes.

| Theme | Scene | Music | Nature |
|---|---|---|---|
| Petals at dusk | Pink petals on a slow wind, dusk glows (since November 23) | "Dusk garden": a slow build like a film-score crescendo (Zimmer's "Time" technique): pad, then a soft piano figure over a 4-chord cycle in D-flat (B-flat minor, G-flat, D-flat, A-flat), then low and high strings. The piano's theme rises a fifth and falls by steps; the violin, the voice remembered, enters near 1:40 and sings a lullaby in B | Far birds, glass wind chimes that ring more while the gusts carry the petals and less in the calm (`PetalWind`, on the scene's clock) |
| Shore at sunset | A low sun, long clouds, the sun's path glittering on the sea, a wave sliding up the sand every 10 s, now and then three gulls gliding far off | "Tide": wide chords in E Lydian (E major 9, C-sharp minor 9, A major 7 sharp 11, B 6/9), 12 beats each; a low swell; high piano notes that ring like foam on the waves you see; a piano theme that opens with a rising sixth; the violin's long horizon line in B; a far glass bell | A wave every 10 s, the one on the screen: it breaks as the water starts up the sand, and its foam fizzes while the water runs up and drains back (6 a minute) |
| Night rain | City lights out of focus behind a wet window with a slim dark frame; drops that cling and drops that slide; rain falling beyond the glass, soft, more of it as the shower grows | "Night rain": late-night electric piano in D, slowed and in a longer room ("slowed + reverb"), rolled ninth chords, a soft bass; a short electric piano hook; a muted violin far off, and in B the borrowed G minor chord | Rain: thousands of tiny drops, a soft sheet of water, heavier drops on the sill; the shower grows and eases over minutes with the rain you see (`RainShower`, on the scene's clock) |
| Aurora | Green curtains with a violet edge over a still lake, stars, dark mountains and a spruce shore, the lights, the mountains and the trees mirrored | "Aurora": a pipe organ (Interstellar's idea of a low note as a foundation): sustained chords in A minor over a pedal note, a hummed voice that hums the theme from 1:10, later a slow high figure; in B the violin, each phrase lifting with a slow slide up a sixth; glass glints | Lake ice that sings now and then, echoing |
| Fireflies | A moonlit meadow at the edge of a wood (round crowns, their tops rimmed by the moon; far wooded hills behind them, paler), tall grass swaying, fireflies drifting and glowing, a few of them close to the eye and out of focus; the moon with a halo and faint seas | "Summer night": a slow waltz, the only one of the ten: a harp rolling through G (G, E minor 7, C major 9, D sus 4) in threes, an ocarina singing the theme (Göransson's approach: one instrument you do not expect); in B the violin, over C minor's one dark note | Crickets at several pitches and distances |
| Deep blue | Under the sea: light shafts, jellyfish pulsing (bells lit from within, oral arms; the smaller, farther ones fainter), a school of fish, kelp, bubbles, a far reef nearly the water's blue behind the near rocks | "Deep blue": slow dark chords in B-flat minor, 12 beats each, a low swell, calls that slide like far whales, a glass bell high above; a cello calls low and a muted violin answers high, sliding; in B they sing together, and when B returns the violin leads, higher | The deep's slow swell; clusters of bubbles, each heard as it leaves its vent in the floor and seen rising (`DeepBubbles`, on the scene's clock) |
| Desert stars | The sky turning slowly around the pole, the Milky Way, three fields of dunes (sharp brinks, the faces turned to the moon lit, the slip faces in shadow, the far ones paler in the haze), sand blowing off the near brinks in gusts, a rare slow shooting star | "Desert stars": generative, after Eno's loops of unequal length: six bell figures repeating every 17.3 to 37.7 s, so they meet in new combinations; a string drone on D; now and then the violin half sings a long folk song in the bells' notes; a glint as each shooting star crosses | Soft desert insects |
| Koi pond | A pond from above: koi in slow curves at two depths (the deep ones smaller, soft and tinted by the water; each shadow falls farther the nearer its fish swims to the surface), lily pads, lotus flowers, fallen petals carried by a slow current, rings spreading on the water | "Water garden": a koto in the yo scale (D, E, G, A, B): four written phrases in turn like a ritual, improvising between them; a breathy bamboo flute, a singing bowl, a faint drone; the violin played like an erhu, with slides | A small stream: bubbles over moving water |
| Campfire | A fire under the stars: flames rising from behind the logs over a bed of embers, rising embers, a faint column of smoke lit from below, warm light on the ground, pines at the edges and a paler tree line far behind them; it sits above the break screen's line | "Hearth": a guitar fingerpicking in G (G, E minor 7, C add 9, D sus 4), a cello singing the old song, a warm pad; the violin as a fiddle, the song two octaves up, then a slow air of its own in B | A wood fire: a low roar, a faint hiss, crackles in clusters; now and then a log pops, a flurry of crackles with a puff of sparks on the screen at the same moment (`FirePops`, on the scene's clock) |
| First snow | Snow at three depths over pine forests at dusk (and a few flakes close to the eye, soft and quicker past), a far cabin with a warm window and smoke from its chimney | "First snow": radical minimalism (Shapiro on Severance: a couple of notes left to ring): a felt piano in F Lydian, two notes at a time, a low note now and then, soft strings later, a celesta like a flake (the first one opens the piece); once in each opening the violin, very high and soft | Far owl calls; snow sliding off a branch, heard from the side of the screen where a near pine sheds it, at the moment it falls (`BranchSnow`, on the scene's clock) |

## The form (second pass, the same night)

Will asked for more melody, structure and layers. Every piece is now a rondo, A B A C B A, so a
short break hears a small journey and a long one the whole round (`Composer.part`, `form`):

| From | Part | What changes |
|---|---|---|
| 0:00 | A, the opening | The layers enter one by one in the first minute or so; the lead states the A theme and answers it; near 1:40, in most pieces, the violin's first entrance. |
| 2:30 | B, the second part | A second progression (most start on the key's fourth chord) with its own theme, in most pieces the violin's. |
| 4:20 (the first breath) | A again | The opening progression and its motif come back. A 5-minute break ends here. |
| 9:20 (the second breath) | C, the interlude | A held bass note under two chords; the melody rests; the texture thins. |
| 14:20 (the third breath) | B again | Its motif returns. |
| 19:20 (the fourth breath) | A, home | A 20-minute break ends at home. |
| the break's last moments | The close | Over the last half minute the busy layers let go, and the home chord (D-flat for the petals, the first chord of A for the others) comes 4 to 13 seconds before the end and rings on through it; half a second before the end the piece rings its own bell on that chord. No gesture leads into a part that will not come. |

| Theme | B (from 2:30) | C, the interlude | Themes (fifth pass) |
|---|---|---|---|
| Petals at dusk | G-flat major 9, E-flat minor 9, A-flat sus 4 add 9, D-flat add 9 (falling by fifths to home); a cello line walks beneath | D-flat add 9 and G-flat over D-flat; the cello, a thinner piano figure, the violin humming twice | Piano from 0:33 (its rising fifth opens the piece); the violin from 1:40 and in B (the lullaby) |
| Shore at sunset | A major 7 sharp 11, E over G-sharp, F-sharp minor 11, B sus 4 add 9 | E major 9 and A 6/9 over E; the low strings rest; the violin's two long phrases | Piano from 0:50; the violin from 1:40 and in B |
| Night rain | G major 9, G minor 6 (the borrowed minor fourth), F-sharp minor 11, B minor 11 | D major 9 and G major 9 over D; the chords, the violin twice, far | Electric piano from 0:01 (its hook) and 0:31; the muted violin from 1:35 and in B |
| Aurora | F major 9, C over E, D minor 11, G 6/9 | A sus 2 and A minor 7; the organ alone, the violin once | The hummed voice from 1:10; the violin in B |
| Fireflies | C major 9, C minor 6 (the borrowed minor fourth), B minor 7, D 9 sus 4 | G add 9 and C add 9 over G; the ocarina rests, small bells and plucked violin notes blink | The ocarina from 0:00 (its motto) and 0:40; the violin in B |
| Deep blue | G-flat major 7, D-flat over F, E-flat minor 9, F sus 4 | B-flat minor 9 and G-flat over B-flat; the violin now and then | The cello calls and the violin answers from 0:55; together in B |
| Desert stars | The drone moves to A (the same bells now sound like A major); new bell figures | A drone on B minor; new figures | The bell figures; the violin's song from about 0:50, a minute at a time; in B a fourth lower; a glint with each shooting star |
| Koi pond | The drone moves to G | The drone on A | The koto's four phrases and its improvising, from 0:00; the violin from 1:10 |
| Campfire | C major 7, B minor 7, A minor 9, D add 9 | G add 9 and C major 7 over G; the guitar alone | Cello from 0:33; the violin (a fiddle) from 1:40 and in B; the guitar's bass walks root, fifth, octave, fifth |
| First snow | D minor 9, G 6/9, A minor 7, F major 7 sharp 11 | F major 7 sharp 11 and G over F (the Lydian rocking), a small piano phrase now and then | Piano from 0:00 (its motto) and 0:34, each note with a third or a sixth beneath; the violin from 1:45 and in B |

## Shared musical rules

- Tempo slows by 4 to 6 beats a minute over the first six minutes, as Weightless does: most
  pieces from 56 to 60 down to 50 to 54; the night rain from 62 to 56 (it was 66 to 60: slower since
  the fifth pass), the deep from 52 to 46, the fireflies' waltz from 72 to 66 (three beats a bar,
  so the bar, the pulse you feel, is about 23 a minute).
- The busy layers enter one by one over the first minutes, and every five minutes (from minute four)
  they rest for about 40 seconds, a breath, then return. The parts change in the middle of a breath.
- **Written themes** (fifth pass; `Phrase`, `Composer.sing`): each piece's melodies are written,
  not made from the seed: a statement that ends open and an answer that comes home, for A and for
  B, composed from the piece's intention page (`docs/BREAK_SCORES.md`) against its chords, with
  the leaning notes, rising leaps and falling fifths the research links to the strongest moments
  (`docs/BREAK_MUSIC_RESEARCH.md`). A plan says which cycle of the progression begins which phrase,
  played by the piece's lead voice, by the violin, by both (the deep's call and answer), or by the
  lead over long notes from the violin; between them the melody rests (ma), as Breath of the Wild's
  does. A short break hears the opening's theme and its answer, the violin's entrance, and B; the
  long returns orchestrate the themes anew each time. Only the koi's koto still improvises between
  its written phrases (`Tune`, on its own motif). `tools/break_themes.py` checks every phrase
  against its chords.
- **The violin** (`Voice.violin`) is the new voice in every piece: a bowed string through a
  violin's body, played over the fingerboard, soft; a vibrato that grows into the long notes; slides
  into notes where a phrase marks them (an erhu's slide in the koi and the desert); a quick bow
  within a phrase, a slow one to begin it; a mute in the night rain and the deep. A plucked violin
  (`Voice.pizz`) blinks with the fireflies' bells. The cello, which now carries themes (the deep's
  call, the campfire's old song, the petals' walking line), bows the same way with a cello's body
  (`Voices.Bowed.cello`), at the old cello's level.
- Each phrase is shaped as a player shapes it: the higher notes fuller, the last let go (about
  1.5 dB either way, `Phrase.lift`), and its last note comes a moment late (70 ms for the lead, 50
  for the violin), as a player breathes before a cadence; the lead's other notes spread by up to
  12 ms. The accompaniment plays lighter under a theme, as an accompanist does
  (`Composer.sings`): the petals' piano figure, the night rain's second chord touch, the aurora's
  high figure. In the petals' and the night rain's interludes the opening's first notes return
  once, alone, softer and farther into the room: a memory of it (the research's memory sound).
- **A soft surprise** (`Composer.surprise`; Cheung et al. 2019: pleasure from a clear pattern and
  one well-placed surprise; Sloboda 1991: shivers at an unprepared harmony): in each return of the
  opening, never its first hearing, the first cycle with no theme borrows one chord at one place,
  once, and comes home. Most borrow the minor fourth, nostalgia's chord: G-flat minor for the
  petals (its third falling a semitone to home), A minor for the shore, G minor for the night rain,
  C minor for the fireflies and the campfire, B-flat minor for the first snow (falling home to F);
  the aurora borrows E major (A minor's raised seventh), the deep F major (light from above). The
  notes before it know it is coming (`Composer.upcoming`), so nothing rubs; the petals' wind
  chimes, which play outside the score, ring only notes that sit well with it (`Composer.fits`).
  The koi pond and the desert borrow nothing: they keep to their one scale (the koto's ritual,
  the desert's drone). The borrowed minor chords are plain minor sixths (the night rain's keeps
  its added 9th): an added 9th sits a semitone under the minor third, and the voicings, which keep
  semitones apart, dropped the third, the very note that makes the chord sad (measured in the
  renders: the shore's, fireflies' and campfire's minor third at 2 to 5% of the loudest note).
  The fireflies' and the campfire's pads now start at E-flat 3, so their C minor chords (in B, and
  the surprise) hold the third too.
- The bed breathes with the light (fourth pass): the pads, strings and organ swell and settle every
  10 seconds, six times a minute, in step with each scene's breathing light (both follow the scene's
  clock), 1.3 dB up and 1.5 dB down (`AmbienceStream.breath`). In the whole mix the swell measures
  0.8 to 1.6 dB either way, at the light's phase (b456). The melodies, bells and nature play as
  written. Music phrased at a 10-second period drew heart rhythms into step with it (Bernardi et
  al. 2009; docs/BREAK_RESEARCH.md, section 2).
- A small gesture leads into each new part, so the form is heard (`Composer.herald`): a piano
  sweep (petals), glass bells (shore, deep), electric piano notes (rain), glass glints (aurora), a
  harp glissando (fireflies), a singing bowl on the new drone note (dunes), a falling koto
  glissando (koi), a slow guitar strum (campfire), celesta notes (snow). Inside a breath it is
  softer still.
- Nothing rubs: a melody note a semitone from a chord tone moves to the chord tone; on strong beats
  most notes are chord tones. Held chords never put two neighbours a semitone apart (`voiced`). A
  note never rings on into a chord it would rub against (`Composer.hold`); a plucked string or a
  bowl, which rings freely however long its note, is stopped at the change instead, as a harpist
  or a guitarist damps a string (`Composer.damp`, `NoteEvent.damp`): the fireflies' harp, bells
  and plucked violin, the campfire's guitar, the desert's bell figures (a note of a figure that
  would begin over a new drone and rub is left out), the koi pond's bowl. Bells and glints only
  use notes that sit well with the chord (`Composer.consonant`). Inner lines (the petals' cello)
  walk by small steps (`Line`).
- Layers on a grid are locked to the chord changes however the tempo moves (`Composer.grid`).
- How a break begins (`AmbienceStream.entrance`): the app's start bowl rings; the bed and the
  nature come in over 4 seconds and the lines (melodies, plucks, bells) over the first 1.2, so each
  piece's first notes are heard as written (`docs/BREAK_MUSIC_RESEARCH.md`, rule 9: a first sound
  worth hearing, not a slow fade out of nothing). A break picked up later (after Esc, a new
  output) fades in as a whole over 4 seconds, since it begins in the middle of the music.
- Levels: the themes sound equally loud. They are levelled by the A-weighted level (the ear's
  weighting at a break's quiet level), not plain RMS, which counts the low swell as loud although
  the ear hears little below 100 Hz there and a laptop's speakers play almost none of it. b381, a
  steady minute of each (5:30 to 6:30): every theme within 0.8 dB of the others A-weighted (before:
  -2.6 to +4.6 dB); the low swells of the shore, deep and dunes are softer (energy below 100 Hz 22,
  17 and 25%, was 38, 29 and 47%). In plain RMS they now run from about -23 dB (shore, deep, dunes)
  to -30 dB (snow, all in the middle of the range), steady minute by minute over 20 minutes; the
  fireflies and campfire interludes about 3 dB softer, by design. The first minute is gentler
  still; the snow's strings and the campfire's pad come in by 0:30. Peaks stay at -5.3 dBFS or
  below, and a soft limiter guards the rest.
- Fifth pass: with written themes, one minute alone depends on which phrases fall in it (the
  desert's steady minute is its violin's song, the snow's a rest), so the themes are levelled over
  1:00 to 3:00 and 5:30 to 6:30 together: the opening with its violin, the second part's start,
  the opening's return. All ten sit within 0.5 dB of the mean (-28.3 dB A-weighted); peaks -4.9
  dBFS or below; plain RMS per minute over 20 minutes still runs from about -22 to -30 dB, as
  before. The violin's sustained tone outweighs the plucked and struck leads: its first entrances
  measured 4 to 6 dB over the themes before them (about 10 dB in the koi pond, where it should be a
  girl humming), so every violin came down 1.5 to 4 dB.
- The nature under the music, A-weighted (the steady minute's parts apart;
  `tools/ambience_loudness.py` prints it; b445): the steady ones sit 8 to 15 dB under it (rain 8,
  birds and chimes 10, stream 12, waves 12, crickets 15, desert insects 15). The rain was 4, so
  close it could cover the electric piano: 4 dB softer since b439, its music a little louder.
  The sparse ones come and go: lake ice and the owl about 10 dB under at their loudest. The
  campfire's fire and the deep's sea were 31 to 33 dB under, inaudible: their energy is a rumble
  under 100 Hz. Their crackles and bubbles are louder now (b429): crackle peaks reach -24 dBFS and
  bubble peaks -28, against music at about -31 dB A-weighted, soft but there.
- A correction (b443): the steady minute is rendered as a pick-up at 5:30, and until d9ded38 a
  pick-up restarted each layer's entrance, so the koi's drone and flute and the desert's bells
  were missing from it. The A-weighted levelling above was done on those thin minutes, so the
  desert and the koi pond really played 2.1 and 2.8 dB over the others. Both are down that much
  now, and all ten sit within 0.5 dB of the mean (b498, after the fourth pass).
- The same minutes in LUFS (ITU-R BS.1770-4, the measure streaming services level songs by; the
  tool prints it): -23.8 on average (b498), about 8 LU under Apple Music's -16 and 10 under
  Spotify's -14. LUFS counts 100 to 250 Hz nearly fully, where A-weighting takes off 9 to 16 dB,
  so it reads the deep (44% of its energy there) 2.8 LU over the mean and the snow (2% there) 2.9
  under. Zwicker's loudness model (ISO 532-1, stationary, at 40 and 50 dB(A)) ranks them a third
  way, all within 2 phon of the mean. The measures disagree by about as much as the themes differ;
  the ear decides.

## How to check it

- `./build.sh ambience`: each theme's first minute as WAV in `build-output/ambience/` (listen there),
  measured whole, music only and nature only. With `build-output/ambience-long` present, also 20
  minutes of each, measured minute by minute.
- The same job writes a steady minute of each theme (5:30 to 6:30) as `steady-<theme>.wav`;
  `python3 tools/ambience_loudness.py apple/build-output/ambience` compares how loud they sound
  (A-weighted, and in LUFS) and where their energy lies, and says how far each is from the others.
- The same job writes the close of a 5-minute break for each theme (from 4:15 to the end, with the
  app's 6-second fade) as `build-output/ambience/ending-<theme>.wav`, measured every 5 seconds. b377:
  the closing bell lifts the level 3.5 to 6.3 dB over the held chord in every theme, peaks -6.6 to
  -10.5 dBFS.
- The same job writes each theme's score for 20 minutes (seed 7: every note and chord change) as
  `build-output/ambience/score-<theme>.tsv`. `python3 tools/ambience_scores.py apple/build-output/ambience --png`
  draws each as a piano roll (the whole 20 minutes and the first five) and counts, per voice, notes
  that start or ring on against the harmony, and how much the melodies repeat (b341: no note starts
  against the harmony; only plucked strings ring on past a change, as real ones do).
- `./build.sh breakshots`: each scene at three moments as PNG in `build-output/breakshots/`, and
  what each costs to draw. The same run checks what "Take a break" does in each state of a break
  (`AppModel.freeBreakStep`), that a free break that is over ends once it is off the screen, that
  the sound button is dimmed with a note while the app's sound is off, that a free break's Done
  works in shadow mode, and that the music begins again where the break is after an output change.
- `python3 tools/scene_light.py apple/build-output/breakshots`: each scene's brightest area (averaged
  over 20-point squares, so stars do not count) against the 85% limit, and its mean light. November
  24: all pass; the shore's sun is the brightest at 83.5% (it was 89.8%), then the koi's lotus.
- `python3 tools/scene_fractal.py`: the fractal dimension of each skyline (land, trees and water as
  the scenes draw them, box-counted). About 1.3 is the aim (docs/BREAK_RESEARCH.md, section 7).
  It ports the ridge and tree code from BreakScenes.swift, so a change there belongs in its SCENES
  table too.
- `python3 tools/break_preview.py apple/build-output`, after the ambience and breakshots jobs:
  writes `apple/build-output/break-preview.html`, one page with each scene's still and three of its
  recordings (the opening, a steady minute, the close and its bell). Nothing plays until you press
  play.
- `./build.sh soundtest`: the shuffle and sound tests (AmbienceTests): every theme renders clean,
  the same seed gives the same samples, pieces join with no seam, fades work, and what you hear
  matches what you see (the bed's breath, waves, fire pops, rain, snow slides, chimes, bubbles,
  the shore's foam notes, the snow's celesta); every written theme sits on its chords; the violin
  sings in every piece and renders clean and soft; the soft surprise comes once in each return of
  the opening, and the petals' chimes keep out of its way; no plucked note rings on unstopped into
  a chord it rubs against; a fresh break's first notes come in by 1.2 seconds, and a late or
  picked-up start still comes in from silence.
- `python3 tools/break_themes.py`: every written phrase in `Compositions.swift` fills whole cycles
  of its progression and no held note rubs against a chord it sounds over; every plan names
  phrases that exist.
