# Habit Arena sound design

Will's choices (November 23, 2026): calm stone for daily actions and epic peaks for big moments;
every action makes a sound; sound is on by default; a match is silent except for cues at the start,
in the last minute, and at the end.

## 1. What the research says, and what we do with it

| Finding | Source | Rule for Habit Arena |
| --- | --- | --- |
| Silence is part of the design. Limit decorative sound to key moments, or people tire of it. | Material Design, "Applying sound to UI" | Ordinary clicks are short and quiet. Only big moments are long and rich. |
| A small set of sounds that are easy to tell apart, used the same way every time, and that feel like one family. | Google, earcon guidelines; Brewster, Wright and Edwards, earcon guidelines | One palette (stone, bronze, wind, drum, choir) in one key (D). Each kind of event has its own material, so it is known without looking. |
| Sounds in a game share sonic traits, and each one tells you what happened. | Riot (League of Legends audio team) | A success always rises and ends bright; a setback always falls and stays soft. Never a harsh "fail" buzz. |
| Perceived urgency rises with pitch, speed, repetition and inharmonic partials. | Edworthy, Loxley and Dennis 1991; Hellier, Edworthy and Dennis 1993 | Calm sounds are low, slow, single, and harmonic. Only the end-of-match cue repeats (two strikes), so it is heard. |
| Percussive sounds (fast attack, natural decay) are less annoying than flat tones and easier to detect. Upper harmonics that die away sooner lower annoyance further. | Foley, Schlesinger and Schutz 2020 | Every sound is struck, not held, and its high partials fade first (frequency-dependent decay). |
| Annoyance follows loudness, sharpness (high-frequency energy) and roughness (fast beating). | McDermott 2011 (review); Fastl 1997 | Little energy above 6 kHz, no beating faster than about 6 Hz, loudness capped per kind. |
| Background sound lowers performance on complex tasks compared with silence. | Cassidy and MacDonald 2007; Furnham and Strbac 2002 | During a match: silence. Only the start, the last minute, and the end. |
| "Juicy" audio (rich, redundant feedback) raises presence and immersion. | Smets and van der Spek 2021; Hicks et al. 2024 | Big moments (win, rank up, new season) get layered, rich sound. |
| People expect app sounds to follow the system volume, and want to switch off nonessential sounds. | Apple Human Interface Guidelines, "Playing audio" | System volume always applies. Settings has a volume and a switch per kind. The quietest kind (interface) also follows macOS "Play user interface sound effects". |

## 2. The palette

- **Key:** D. The home sound is open fifths (D, A, E): calm and unresolved. Success resolves to
  D major (D, F#, A). Notes for melodies come from D pentatonic (D, E, F#, A, B).
- **Materials** (all made in code, original, nothing downloaded):
  - **Stone:** a short struck slab (a few inharmonic modes, 40 to 120 ms). Interface clicks.
  - **Bronze:** a temple bell with real bell partials (hum, prime, tierce, quint, nominal...), slow
    shimmer between near-equal partials. Actions and cues.
  - **Bowl:** a singing bowl (partials near 1 : 2.7 : 5.1 : 8.2), long and soft. Care, mood, rest.
  - **Crystal:** a small glass bar (partials 1 : 2.76 : 5.40 : 8.93). Points, marks, rewards.
  - **Drum:** a deep frame drum (membrane modes 1 : 1.59 : 2.14 : 2.30 : 2.65 ...) with a small pitch drop.
    Weight for big moments only.
  - **Choir:** a soft "ah" pad (voices through three vowel formants). Big moments only.
  - **Air:** wind and breath (filtered noise). Transitions, the break.
- **Space:** a "temple" reverb (about 2 s, dark) for bells and big moments; a small room for actions;
  interface clicks stay nearly dry.

## 3. Every sound

Each kind has one loudness target (its loudest 300 ms) and a peak ceiling, so sounds of a kind
match: Interface -38 dB (peak -26), Actions -30 (-16), Match cues -25 (-10), Big moments -22 (-6),
Break -30 (-14). Short sounds get a mix trim (`SoundBook.trim`), so a pip never peaks like a drum.

| Kind (switch) | Sound | When | Design | Length |
| --- | --- | --- | --- | --- |
| Interface | tap | any button | stone tap, 3 slight variants in turn | 0.08 s |
| | toggle on / off | switches, check boxes | two taps, rising / falling | 0.15 s |
| | select | segmented control, picker | one tiny higher tick | 0.05 s |
| | page | page change (sidebar, G then a key) | low tap with a short stone slide | 0.15 s |
| | sheet open / close | a sheet or panel opens / closes | breath up / down | 0.25 s |
| | undo | Undo, Redo | a reversed tap | 0.2 s |
| | error | refused action, error message | two dull low knocks, falling | 0.2 s |
| Actions | quest added | new quest, capture | small bronze ting (B5) | 0.5 s |
| | quest done | quest checked off | stone tap + bright bell (D6, A5) | 0.9 s |
| | main quest | Main Quest set | bowl (D4) | 1.2 s |
| | care | Vitality action | warm bowl (A4) with a breath | 1.0 s |
| | mood | evening mood face | bowl; the note rises with the mood (D, E, F#, A, B) | 0.9 s |
| | saved | schedule, settings, deadline edits | two light taps (D5, A5) | 0.25 s |
| | deadline added | new deadline | low tap + bell (A4) | 0.6 s |
| | steps | Split into steps | one quick rising tap per step (up to 5) | 0.5 s |
| | rest day | rest day chosen | low bowl (G3) with wind | 1.5 s |
| | shutdown | shutdown note | low soft bell (D3): the day closes | 2 s |
| | checkup | weekly Checkup sent | bowl + soft low drum | 1.6 s |
| | fund | a world project funded (not yet built) | crystal cascade, rising (the claim's sound until November 30, 2026) | 1.2 s |
| | unlock | season unlock | crystal + bowl | 1.5 s |
| Match cues | match found | the Match found moment | rising air into a soft drum and bowl | 1.5 s |
| | start | match starts | temple bell strike (D3, hum D2) + soft drum; then silence | 2.5 s |
| | last minute | one minute left | one soft high bell (A5) | 1.2 s |
| | time's up | planned time is over | two bell strikes (D4, then A4) | 2.5 s |
| | pause / resume | Pause, Resume (an action sound) | damped bell / short rising bowl | 0.5 s |
| | end early | match cancelled (an action sound) | soft falling breath | 0.4 s |
| | no points | a match that counted but earned 0 LP (daily limit, bedtime): it replaces the Victory fanfare and the LP pips (November 25, 2026) | two soft low bowl taps falling a fourth, no shine | 1.0 s |
| Big moments | win | Victory | low drum + choir swell (D, A, F#) + bell | 2.5 s |
| | points | LP counting up | tiny crystal pips (at most 12 a second) | 0.06 s |
| | mark | a mark fills | crystal note, higher for each mark | 0.6 s |
| | rank up | promotion | drum roll (3 hits) into choir in D major, bell cascade, shimmer | 4 s |
| | rank down | demotion | slow falling low bowl (A3 to D3), no buzz | 1.5 s |
| | streak | streak grows | flame whoosh (rising air) + small bell | 1.0 s |
| | shield | a shield saves the streak | soft metal ring | 1.0 s |
| | deadline done | deadline finished | bell cascade | 1.5 s |
| | clash | Clash starts | two low war-drum hits | 1.2 s |
| | story | a story card appears / a number lands | breath + tap / crystal pip | 0.3 s |
| | new season | season opening | deep gong + choir + drums | 5 s |
| | claim | an Ember reward claimed | the embers flare (rising air, a quick crystal run up the D chord), two drum pick-ups, then a full D major chord (deep drum, choir, bells D5 and A5) and scattered crystal sparks; grander than a win, shorter than a promotion. Made while the claim sheet is open (November 30, 2026) | 3.4 s |
| Break | break ready | a break is offered | soft petal bell (E6) | 1.0 s |
| | break start | the break screen opens | soft bowl; the theme's music fades in (its own switch; docs/BREAK_THEMES.md) | 1.0 s |
| | break end | the break is over | bell (A4, E5) | 2 s |

## 4. Rules

1. **On by default.** Settings > Sound: volume, and one switch per kind (Interface, Actions,
   Match cues, Big moments, Break), each with a preview.
2. **During a match:** interface sounds are off and action sounds play 6 dB lower. Only the cues play
   at full level.
3. **No pile-ups:** at most one interface sound every 60 ms; the same sound at most 12 times a second;
   a new big moment ends the one before it.
4. **Variety without surprise:** frequent sounds (tap) rotate through 3 micro-variants (tiny pitch and
   brightness changes), so they never sound mechanical.
5. **The system comes first:** system volume and mute apply; interface sounds also follow macOS "Play user
   interface sound effects". On the iPhone, sounds use the ambient audio category: the silent switch
   mutes them and they never stop your music. On the Mac, every sound plays as a system sound effect
   (System Sound Services, as Apple asks apps to play chimes): it goes to System Settings > Sound > "Play
   sound effects through", at the Alert volume, and the app opens no audio device of its own, so a sound
   does not pull AirPods over from the iPhone the way media playback does. The break music is the one
   exception (Will's choice, November 24, 2026): it plays as normal audio, for exact timing, so AirPods may
   switch to the Mac during a break (docs/BREAK_THEMES.md). The white-noise wind it replaced is gone.
6. **Made once, played fast:** the app makes every sound when it starts (in the background, well under a
   second), keeps them in memory, writes each one once as a small WAV at the level it plays at, and plays
   it with no delay. Snapshots and the self-test never play
   sound.
7. **Iterations:** each sound has 2 or 3 takes. `arena-sounds` renders every take to WAV with its
   measurements (peak, loudness, brightness, length). The app uses the chosen take; the others stay for
   listening and swapping.
