# Break timer: research for the scenes and the sounds

November 24, 2026 (overnight session). This is the evidence behind the 10 break themes in
`docs/BREAK_THEMES.md`. Each finding ends with what it means for the code.

## 1. What a calming moving scene needs

| Finding | Source | What we do |
|---|---|---|
| Slow, gently moving nature (water, leaves, clouds, light) holds attention without effort ("soft fascination"), which lets tired directed attention rest. | Kaplan 1995, attention restoration theory (already the basis of the petals scene) | Every scene moves slowly and keeps moving. Nothing asks to be followed. |
| Watching an aquarium lowered heart rate and blood pressure, and more fish held attention longer and lifted mood. Most of the gain came in the first five minutes. | Cracknell et al. 2016, *Environment and Behavior* (National Marine Aquarium study) | An underwater scene and a koi pond, both with several slow swimmers. |
| Natural sounds shifted attention outward and raised high-frequency heart-rate variability (rest-and-digest activity) compared with artificial sounds. | Gould van Praag et al. 2017, *Scientific Reports* | Every sound has a quiet nature layer that matches its scene. |
| People prefer, and recover from stress faster with, fractal patterns of mid-range complexity (dimension about 1.3 to 1.5): clouds, coastlines, trees, waves. | Taylor 2006, *Leonardo*; Taylor & Spehar, fractal fluency | Silhouettes (dunes, pines, mountains, shores) are built from 3 to 5 octaves of smooth noise, not straight lines or busy detail. |
| Breathing near 6 breaths a minute lowers stress. | Zaccaro et al. 2018 | Each scene has one element on a 10-second cycle (a wave, a glow, a swell). |
| Brief breaks (10 minutes or less) raise vigor and lower fatigue. | Albulescu et al. 2022 | Breaks stay short; a free break offers 5 to 20 minutes. |

Rules that follow for every scene:
- Low contrast, soft edges, no flashes, no sudden events. A rare event (a shooting star, a ripple) fades in and out over seconds.
- Dark enough for a dim room. The brightest area stays below about 85% white.
- Depth from 3 layers (far, middle, near) that move at different speeds (parallax).
- A fixed seed, so a scene never jumps between visits; Reduce Motion gets one still frame.

## 2. What calming music needs

| Finding | Source | What we do |
|---|---|---|
| Across 104 randomized trials, music lowered physiological stress (d = 0.38) and psychological stress. | de Witte et al. 2020, *Health Psychology Review* meta-analysis | Music is the main layer of each sound. |
| "Weightless" (Marconi Union with the British Academy of Sound Therapy) starts at 60 beats a minute and slows to about 50, uses sustained low tones, and has no repeating melody, so the brain cannot predict it. Its designers say the body needs about 5 minutes to settle into a rhythm. | Lyz Cooper, quoted in reports on the Mindlab study (a marketing study, not peer reviewed) | Tempo slows by 4 to 6 beats over the first six minutes: most themes from 56 to 60 down to 50 to 54 (the night rain 66 to 60, the deep 52 to 46). Low sustained tones underneath. (The first night's melodies were walked fresh from the scale; the second pass gives them motifs that return: section 4.) |
| Zimmer's "Time" (Inception) is a simple repeating piano idea over a repeating chord cycle, with layers (strings, guitar, brass) added one by one in a slow build. "Romantic minimalism": ostinato plus long crescendo. Around 62 beats a minute. | Ikhsan & Midyanti 2023; Golding's video essay; Zimmer interviews | One theme builds in layers over a repeating 4-chord cycle. Layers enter one at a time, every 30 to 60 seconds, and later leave the same way. |
| Interstellar puts a pipe organ at the center: a low sustained note as "a foundation" to reach up from; organ arpeggios over slow harmony. | Zimmer interviews (Slate, Den of Geek) | The aurora theme is organ-like: sustained additive tones, a low pedal note, slow arpeggios. |
| Göransson limits his palette and starts from one unusual solo instrument (a bass recorder for The Mandalorian, a solo violin for Oppenheimer). | Sound on Sound interview; TheWrap | Some themes have one solo voice: a breathy low flute, a solo cello. |
| Shapiro on Severance: "radical minimalism"; sometimes a couple of piano notes left to ring did all the work. Piano and strings gave an intimate chamber sound. | IndieWire and Variety interviews | The snow theme is a few piano notes with long rings and space between them. |
| Music's swells and settles move the body with them: in 24 listeners (singers and non-musicians alike), crescendos raised blood pressure and heart rate and settling passages lowered them, and phrases repeating every 10 seconds (Verdi) drew the heart's own 10-second rhythm into step with the music. | Bernardi et al. 2009, *Circulation* 119(25): 3171-3180 | The bed of every theme (pads, strings, organ) swells and settles every 10 seconds, in step with the scene's breathing light, about 1.5 dB either way (third pass). |
| Eno's Music for Airports layers loops of different lengths (for example 63 and 68 seconds in Discreet Music), so the parts meet in new combinations and never quite repeat. | Eno's own accounts; reverbmachine.com analysis | The generative themes (dunes, koi) run several note loops of unequal lengths. 20 minutes never sounds the same twice. |

Rules that follow for every sound:
- No sudden loud events. Every note has a soft attack; the loudest moment is no more than about 10 dB above the average.
- Little energy in the harsh band (2 to 5 kHz) and above 8 kHz; warm low-mid weight.
- Reverb sized to each place: 1.8 to 1.9 seconds for the campfire (outdoors) and the room by the rain window, 2.6 to 4.5 for most, 5 to 6.5 for the desert, the aurora's valley and the deep; always with a dry enough core that the music stays clear.
- Harmony moves slowly: a chord every 8 to 16 seconds in most themes (measured on the 20-minute scores, November 24: the night rain opens at 7.3 s and settles at 8; the desert's drone moves every 17 to 19 s). Keys and modes that rest (major, Lydian, Dorian, pentatonic), with suspended chords and added 9ths.
- Original music. The composers above inspired the techniques; no melody or progression is copied from their works.
- Generated, not looped: each break renders new notes from a seed, so 20 minutes can run with no seam and no repeat.

## 3. Sound output

Will chose normal audio for the break sounds (November 24, 2026): exact timing for music. The
cost: AirPods may switch to the Mac during a break. The app's short chimes stay Mac sound
effects.

## 4. Form and melody (second pass, November 24)

Will asked for more melody, structure and creativity, with layers. What the research says about
repetition and form, and what the pieces now do:

| Finding | Source | What we do |
|---|---|---|
| When repetition was added to contemporary pieces that avoid it, everyday listeners found them more enjoyable and more interesting. Familiarity, built by repetition, is a key part of feeling music. | Margulis 2013, *Frontiers in Psychology*; Margulis, *On Repeat* (2014) | Each melody is built on a motif that comes back: stated, answered, varied, stated again. |
| A review of 57 studies of music preference found that 50 fit an inverted U: listeners like middle levels of complexity and familiarity best, and the extremes fail. | Chmiel and Schubert 2017, *Psychology of Music* (after Berlyne 1971) | Neither a fixed loop nor a random walk: a motif with variations (moved along the scale, slowed, turned upside down, a new ending), rests between phrases, a long silence now and then. |
| Pieces rated most relaxing had no accents, legato playing, soft dynamics (very soft to medium soft) and felt familiar; instrumental music with low rhythmic, harmonic and melodic complexity reads as calming. | Rui et al. 2023, 16 compositional elements of relaxation (medRxiv); Tan et al., relaxation music and listener profiles (University of Jyväskylä) | Melodies move mostly by step, hold long notes and play soft. No note rubs a semitone against the harmony, and the tool checks it. |
| Max Richter built SLEEP (8 hours) as a large set of variations, because variation forms play with identity, memory and repetition: a few simple themes return in slightly different forms, which gives a soothing, vaguely familiar feeling. | Richter's sleeve notes (Drowned in Sound, 2015); ambientblog.net review | The form is a rondo, A B A C B A: the opening returns twice and the second part once, each with its motif. A 5-minute break hears A, B and the return of A. |

## 5. What the checks found (second pass)

| Finding | Source | What we do |
|---|---|---|
| At quiet listening levels the ear needs far more energy below about 200 Hz to hear a sound as loud as one at 1 kHz (about 30 dB more at 50 Hz); small speakers play little of it at all. Plain RMS counts it fully, so a theme built on a low swell measures loud and sounds quiet. | ISO 226 equal-loudness contours; the A-weighting curve (IEC 61672) | The themes are levelled by their A-weighted level (`tools/ambience_loudness.py`), and the low swells of the shore, deep and dunes are softer. |
| In the ITU-R's formal tests of loudness meters on programme material, a simple K-weighted energy sum, Leq(RLB), predicted loudness best; it became BS.1770, the measure streaming services level songs by. Listening tests have also found A-weighting misleading for music on loudspeakers. | Soulodre 2004, AES 116th Convention, paper 6161; Soulodre and Lavoie 2005, AES 119th Convention, paper 6618; Aarts 1990, AES paper 2928 | The tool prints LUFS too (third pass). It disagrees with the A-weighted level where a theme's energy sits between 100 and 250 Hz: the deep reads 2.8 LU over the mean, the snow 2.8 under; Zwicker's model ranks them a third way, within 2 phon. The themes stay levelled A-weighted until an ear says otherwise. |
| Text needs contrast with what is behind it (WCAG asks 4.5 to 1 for normal text). On a light part of a scene, white words and ghost buttons nearly vanish. | W3C, WCAG 2.1, success criterion 1.4.3 | A soft shade lies under the break screen's line, timer and buttons; the campfire and the snow cabin stand clear of them. |
| Natural sounds help when they are heard. In a randomized online experiment (295 people, 6 minutes, asked to set their volume to 80%), birdsong lowered anxiety and paranoia (medium effects), while traffic noise raised depression. | Stobbe et al. 2022, *Scientific Reports* 12: 16414 | Every theme's nature is audible under its music. Weighed as the ear hears them, the campfire's fire and the deep's sea sat 31 to 33 dB under the music, inaudible (a rumble under 100 Hz); their crackles and bubbles are now louder. The rain sat only 4 dB under the electric piano and could cover it; it is now 8 dB under. `tools/ambience_loudness.py` prints the balance. |
| In a review of 36 studies (18 pooled), natural sounds lowered stress and improved signs of health (blood pressure, heart rate, cortisol, pain). Water sounds did the most for health and positive mood; birdsong did the most against stress and annoyance. | Buxton et al. 2021, *PNAS* 118(14): e2013097118 | Four themes carry water (the shore, the rain, the koi pond's stream, the deep) and one birdsong (the petals). The steady natures sit 8 to 15 dB under their music, where they are heard. |
| A minor second held against the harmony sounds like a mistake, most of all in slow music where every note rings. | (the pieces' own rule, section 2: "keys and modes that rest") | `tools/ambience_scores.py` counts notes that rub at their start or ring on into a chord; the nature layers that are tuned (the petals' chimes) and the end bell are checked against every chord in the tests. |


## 6. Depth in the scenes (third pass, November 24, before dawn)

Will asked what would add depth or calm to each scene. A flat picture shows depth through a
handful of cues that painters and the visual system both use. The third pass gave the flattest
scenes more of them.

| Finding | Source | What we do |
|---|---|---|
| The eye reads layout from several sources at once: occlusion (what covers what), relative size, height in the picture, aerial perspective (far things paler and bluer), and motion (far things move slower). Several weak cues together give a firm sense of depth. | Cutting and Vishton 1995, "Perceiving layout and knowing distances" (in Epstein and Rogers, *Perception of Space and Motion*); Bruno and Cutting 1988 | Koi: the deep fish are smaller and take on the water's color, and the lily pads cover the fish. Dunes: three fields overlap, the far one paler in the haze with a veil of mist between. Fireflies: a few near ones are much larger. |
| Pictures also show depth with cast shadows, shading, and shadows that move as an object moves. | Heeger, NYU perception lecture notes, "Depth, size, and shape" | Each koi's shadow lies on the bottom and falls farther from its fish the nearer the fish swims to the surface. Each dune is lit on the face turned to the moon and dark on its slip face. |
| A camera, like the eye, shows only one distance sharp: what is much nearer or farther looks soft. | (photography and film practice; no study cited) | The deep koi and the near fireflies are softly out of focus; the scene's middle stays sharp. |
| Silhouettes of natural landforms against the sky have a mid-range fractal complexity (dimension about 1.3 to 1.5). People prefer it, and in Taylor's lab viewing it went with less physiological stress. | Taylor 2006, *Leonardo* 39(3); Taylor 2021, *Sustainability* 13(2): 823; Hägerhäll and Taylor's skyline studies | The ridges and tree lines are built from several octaves of noise, coarse to fine, never a smooth wave or a jagged random line. Measured in section 7: a bare ridge is close to a smooth line on screen; the tree lines give the fine edge. |


## 7. The skylines' fractal dimension, measured (third pass, November 24, before dawn)

Section 6 said the ridges are built to be fractal, but nobody had measured them.
`tools/scene_fractal.py` does it now. It draws each scene's land, trees and water as the app draws
them, one flat shade per layer, and box-counts the edges that stay in sight, with boxes 2 to 128
points wide on a 1440 by 900 screen. A smooth line measures 1.0; a Koch curve (1.26) measures about
1.24.

| Finding | Source | What we do |
|---|---|---|
| Silhouettes of fractal dimension 1.3 drew the highest alpha in the frontal lobes (a sign of wakeful rest), more than smoother or rougher ones. They also drew the highest beta over the parietal area, so the response is not simple. People's preference for landscape silhouettes follows the same measure. | Hägerhäll et al. 2008, *Perception* 37(10): 1488-1494; Hägerhäll, Purcell and Taylor 2004, *Journal of Environmental Psychology* 24(2): 247-255 | Each skyline is measured, and about 1.3 is the aim. |
| Natural (random) fractals raised alpha; exact, repeating ones did not do so in the same way. | Hägerhäll et al. 2015, *Nonlinear Dynamics, Psychology, and Life Sciences* 19(1): 1-12 | The ridges and the trees are random (seeded), never a repeated shape. |

What the first measurement showed, and what changed:

| Scene | Dimension | What makes its skyline |
|---|---|---|
| snow | 1.27 | hills, and two pine lines (the far one has many small trees) |
| aurora | 1.16, now 1.30 | mountains over a bare shore; now a spruce line stands on the near shore, as in most photographs of the northern lights, and the lake mirrors it |
| fireflies | 1.09, now 1.14 | two lines of round crowns; now far wooded hills (small crowns along a low ridge) stand behind them, paler and bluer |
| hearth | 1.09, now 1.17 | one line of large pines; now a paler line of small pines stands far behind them (depth, as in section 6) |
| deep | 1.03, now 1.08 | a smooth sea floor; now a far reef, nearly the water's own blue, stands behind it (depth: water fades what is far, as haze does) |

A bare ridge line measures about 1.0 on screen. Its smallest bumps are only a few points tall, so
at the screen's scale it is a smooth line. (`Ink.ridge` said its 0.62 step put it in the restful
range; that holds for the noise's own proportions, not for a ridge drawn 60 to 135 points tall.)
The fine edge comes from trees: the snow's far pines, small and many, bring its skyline to 1.27.
The desert's dunes are smooth by nature and are not measured; the petals, the shore, the rain
window and the koi pond have no skyline.

Tried and dropped (November 24): more octaves on a ridge (about +0.01: the new bumps are smaller
than a point); leaf clumps on the fireflies' crowns (+0.015); round coral heads on the deep's
floor (1.14) or along its far reef (1.12), which read as a pile of balls and as bushes on a hill,
so the deep keeps its bare rock. Small crowns work where they read as trees far away: the
fireflies' far wooded hills.
