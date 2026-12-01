# Sound revamp with ACE-Step 1.5: plan

Written November 30, 2026. Progress: the Sanctum's music and prayer play from recordings (Gemini, Lyria 3 Pro), and so do three break themes, the petals, the koi pond and Desert Stars (December 1, 2026). See section 11.

## 0. The short version

1. **Nothing new to install.** Your Mac's ComfyUI (0.46.0) already has ACE-Step 1.5 nodes and Stable Audio 3 nodes. Only the model files are missing: about 9 GB to start.
2. **Use AI for the music, keep code for the rest.** ACE-Step makes the long music beds (10 break themes, the Sanctum music, the prayer). Code keeps the things that must be exact: sounds timed to the picture, the crisp interface clicks, and the endings that land when a break ends.
3. **No loops.** Each piece is 6 to 8 segments in the same key and tempo. The app plays them in a shuffled order with crossfades, then a closing segment at the break's end.
4. **Your ears are the last test.** I check level, key, tempo, vocals and seams by measurement. You pick the takes.

## 1. Fact check of the pasted notes

| Claim in the notes | What the sources say | Effect on the plan |
|---|---|---|
| ACE-Step max length "~4 minutes" (table) | 10 seconds to 10 minutes per run (official README). The notes' second part also says 10 minutes. | Use segments of 1.5 to 2 minutes anyway (more control, smaller retakes). |
| "32 GB acts as VRAM, runs the highest-quality versions" | The XL (4B) models need about 20 GB without offload. macOS keeps part of memory for itself, and other apps use some too. | Start with the 2B turbo model. Try XL turbo after the pilot. |
| Speeds (10 s per song, 3 to 12 min base) | Measured on NVIDIA cards. A field report on an M1 Mac: two 100-second songs in 58 seconds. | Fast enough for offline work. Measure on your M4 in the pilot. |
| Loop a 2-minute track | A 20-minute break would hear it 10 times. The break music was designed with "nothing is looped". | Rejected. Use re-sequenced segments (section 5). |
| Stitch two 10-minute tracks | Works, but each theme would always sound the same, and the end would not land on the break's end. | Rejected for breaks. Segments plus a closing segment instead. |
| DiffRhythm 2 | A song model (with vocals). | Not needed: all app music is instrumental. |
| (not in the notes) ACE-Step's shortest output | 10 seconds. | It cannot make 0.1-second clicks. |

## 2. What the app has today

All sound is made by code (ArenaSound), at runtime, from a seed.

| Group | Count | Where |
|---|---|---|
| Short sounds (cues) | 66 | `Catalog.swift`: 13 interface, 27 actions, 4 match cues, 19 big moments, 3 break |
| Break themes | 10 | `Ambience/Compositions.swift` (music) + `Nature.swift` (nature layer) |
| Sanctum | music, waterfall, prayer | `Ambience/Sanctum.swift` |
| iPhone notification sound | 1 | a WAV from the same code |

What code gives us today, that audio files would lose:

| Feature | Example | Keep it by |
|---|---|---|
| Sound timed to the picture | the wave you see breaks as you hear it; fire pops with sparks; rain grows with the shower | keeping the nature layers in code, on top of the new music |
| An end on time | the break music closes on its home chord when the break ends, then a bell | a closing segment, started early enough to end on time |
| Never the same twice, never a loop | a seed picks the notes | many segments in shuffled order |
| Picked up where it was | after Esc, the music goes on from the same place | the same seed gives the same segment order; the player seeks |
| The "breath" | the bed swells every 10 seconds with the light | a gain curve in the player |
| Tiny size, tests on the music itself | 0 MB of audio | ~170 MB of audio in Git LFS; tests on the files instead |

## 3. What to make with what

| Sound | Tool | Why |
|---|---|---|
| Music of the 10 break themes | **ACE-Step 1.5** | The biggest gain: real-sounding instruments and real phrasing. |
| Sanctum music and the prayer | **ACE-Step 1.5** | Pilot: the newest music, and you already know what you want (fairy fountain). |
| Nature layers (waves, rain, fire, brook, crickets, chimes, bubbles, snow) | **Code** (keep) | Timed to the picture. A later option: AI-made steady beds (rain hiss), with the timed events still in code. |
| Waterfall | **Code** (keep) | A steady rush; code already does it well. |
| Interface clicks (13) | **Code** (keep) | Under 0.3 seconds, three variants, they follow the Mac's "interface sounds" switch. AI models make soft attacks and noise at this length. |
| Actions and big moments (~46, 0.3 to 10 s) | **A/B test**: code vs a sound-effects model, and ACE-Step for the longest fanfares | Some will gain (a lotus release, a rank up); some will not (a quest tick). Decide one by one, by listening. |

Sound-effects model candidates (phase 4):

| Model | Size | License | Notes |
|---|---|---|---|
| Stable Audio 3 Small-SFX | 2.3 GB + 1.2 GB text encoder | Stability community license (free for small users) | Already supported by your ComfyUI. Up to 2 minutes. |
| MOSS-SoundEffect v2.0 | 1.3B parameters | Apache 2.0 | Up to 30 s, 48 kHz mono, has an Apple Silicon (MLX) port. Needs its own install. |

## 4. Install (phase 0): needs your yes

Nothing is downloaded until you say yes. Downloads go into your ComfyUI folder, not the repo.

| Step | What | Size |
|---|---|---|
| 1 | Check free disk space on the Mac: at least 15 GB free | - |
| 2 | ACE-Step 1.5 turbo (2B): `split_files/diffusion_models/acestep_v1.5_turbo.safetensors` → `ComfyUI/models/diffusion_models/` | 4.8 GB |
| 3 | Its planner and text encoder: `split_files/text_encoders/qwen_1.7b_ace15.safetensors` → `ComfyUI/models/text_encoders/` | 3.7 GB |
| 4 | Its VAE: `split_files/vae/ace_1.5_vae.safetensors` → `ComfyUI/models/vae/` | 0.34 GB |
| 5 | Restart ComfyUI. Open Templates → Audio → "ACE-Step 1.5 Music Generation Workflow". Make one 30-second clip. | - |

All three files come from the Hugging Face repo `Comfy-Org/ace_step_1.5_ComfyUI_files`. Total: about 8.8 GB.

Later, only if the pilot asks for it: XL turbo (10 GB) for quality; the 4B planner (8.4 GB); Stable Audio 3 Small-SFX (3.5 GB) for phase 4.

If ComfyUI's nodes are not enough (it may not have ACE-Step's "repaint" and "complete" for smooth joins), the fallback is the official repo with its Apple Silicon (MLX) backend: `git clone`, `uv sync`, its local API on port 8001. That is a separate install, outside the repo, and needs your yes too.

## 5. How long music plays without a loop

Per piece (one break theme, or the Sanctum music):

| Part | Count | Length | Made with |
|---|---|---|---|
| Opening | 1 | 30 to 45 s | its own prompt: "soft intro" |
| Body | 6 to 8 | 90 to 120 s each | the same tags, key, tempo and instruments; a different seed each |
| Closing | 1 | 25 to 40 s | its own prompt: "ending, resolves to the home chord" |

The player (new: `SegmentPlayer`, in the app):

1. Plays the opening, then body segments from a shuffled deck: none twice before all have played, never the same one back to back.
2. Joins segments with a 6-second equal-power crossfade, at the segment's last phrase (each segment has its join point in `sounds.json`).
3. Starts the closing segment early enough that it ends exactly when the break ends.
4. Draws the deck from the break's seed, so a picked-up break plays the same order and seeks to the right place.
5. Applies the 10-second "breath" as a gain curve.
6. Runs under the same interface as today's music part, so the code nature layers keep playing on top.

A 20-minute break with 8 body segments plays each one about once and a half, never back to back.

Size: AAC at 128 kbps is about 1 MB a minute. About 14 minutes of unique music per theme → ~15 MB. Ten themes plus the Sanctum: about 170 MB, in Git LFS (the art is already 357 MB).

## 6. The pipeline (same shape as the art pipeline)

| File | Role |
|---|---|
| `apple/Sound/Source/manifest.json` | Every item: prompt tags, key, tempo, time signature, length, seeds, takes |
| `apple/tools/sound/generate.py` | Sends each item to ComfyUI's local API on the Mac and saves the raw WAVs |
| `apple/Sound/Source/raw/` (LFS) | The raw takes, kept as made |
| `apple/tools/sound/build.py` | Trims, fades, finds join points, sets loudness, runs the checks, encodes |
| `apple/Sound/*.caf` (LFS) + `sounds.json` | What the app plays |
| `./build.sh soundgen` | New build-agent mode: runs `generate.py` on the Mac (ComfyUI must be open) |

The build agent runs it on your Mac, the same way it runs the art tools. It talks only to `localhost`. No internet.

Prompt rules:

- Describe instruments, mood, room, key and tempo. Never name a game, a composer or a song. The goal is an original piece in a style, not a copy of a tune.
- Lyrics field: `[Instrumental]`.
- Example (Sanctum): `fairy fountain, harp arpeggios, celesta, soft hummed choir, felt piano, glass bells, cathedral reverb, calm, sacred, instrumental` · D Dorian · 72 BPM · 4/4.

## 7. Checks (I cannot hear, so I measure)

| Check | Pass |
|---|---|
| No vocals | the vocal band holds no voice-like energy; and ACE-Step's own audio reading reports none |
| Key and tempo | the measured key and BPM match the manifest |
| Loudness | each piece within 1 LU of its target; peak under the kind's ceiling; no clipping |
| No gaps | no silence over 1.5 s inside a segment |
| Joins | at each crossfade, the level and the spectrum stay within set limits |
| Length | each segment within 5% of its target |

Then **you** listen. Each item gets 3 to 4 takes; you pick in the Sound lab (Settings), as you did on November 23. Your picks go in the manifest.

## 8. Phases

| Phase | What | Done when | Your part |
|---|---|---|---|
| 0 | Download ~8.8 GB; one 30 s test clip | the clip plays | say yes; check disk space |
| 1 | `generate.py`, `build.py`, the `soundgen` mode; the Sanctum music as a pilot (opening, 6 bodies, closing) | WAVs pass the checks | listen to the takes |
| 2 | `SegmentPlayer` in the app; the Sanctum switches to it; a per-piece switch "code / files" for A/B and fallback | the pilot plays in the app; tests pass | listen in the app; approve |
| 3 | The 10 break themes, one at a time, each A/B against today's | each one approved or kept as code | listen and pick |
| 4 | Sound-effects model; A/B the ~46 action and moment sounds | each one decided | listen and pick |
| 5 | Remove what lost the A/B; docs; size check; the iPhone sound | all tests pass; docs updated | final listen |

The code versions stay until you approve each file version. Nothing gets worse while we work.

## 9. Risks

| Risk | What we do |
|---|---|
| Artifacts or a hidden voice in a take | the checks reject it; more takes |
| Joins you can hear | longer crossfades; join on a phrase end; if needed, ACE-Step "complete" (official repo) |
| The Mac runs out of memory while making music | 2B model first; close Xcode and image models while it runs |
| ComfyUI's API changes after an update | the workflow JSON is saved in the repo; `generate.py` checks node names first |
| App size grows by ~170 MB | AAC at 128 kbps; fewer, longer segments if needed |
| License | ACE-Step 1.5: MIT, the model card allows commercial use. Stable Audio 3: community license. MOSS: Apache 2.0. |

## 10. Decisions for you

1. **Scope:** the hybrid in section 3 (recommended), or replace everything with AI audio?
2. **Download:** may I go ahead with the ~8.8 GB in section 4? Do you run the downloads in Terminal, or should I add a one-time build-agent mode for it?
3. **Pilot:** the Sanctum music first (recommended), or one break theme first?

## Sources

- ACE-Step 1.5, official repo: https://github.com/ACE-Step/ACE-Step-1.5
- ACE-Step 1.5 install guide (macOS / MLX): https://raw.githubusercontent.com/ace-step/ACE-Step-1.5/HEAD/docs/en/INSTALL.md
- ACE-Step 1.5 model card (license, commercial use): https://huggingface.co/ACE-Step/Ace-Step1.5
- ACE-Step 1.5 technical report: https://arxiv.org/abs/2602.00744
- ComfyUI ACE-Step 1.5 guide: https://docs.comfy.org/tutorials/audio/ace-step/ace-step-v1-5
- ComfyUI model files: https://huggingface.co/Comfy-Org/ace_step_1.5_ComfyUI_files
- Field report, ACE-Step 1.5 on an M1 Mac: https://dev.to/bigkijimon/100-free-fully-local-ai-music-generation-on-an-m1-mac-ace-step-15-two-100-second-vocal-songs-3h1b
- Stable Audio 3 in ComfyUI: https://blog.comfy.org/p/stable-audio-3-day-0-support
- Stable Audio 3 files and license: https://huggingface.co/Comfy-Org/stable-audio-3
- MOSS-SoundEffect, MLX port: https://huggingface.co/mlx-community/MOSS-SoundEffect-MLX-4bit

## 11. Progress

| Piece | State | Notes |
|---|---|---|
| Sanctum music, prayer | recorded, playing | `apple/Sound/Sanctum`, `build_sanctum.py`, `FilePiece` (docs/SANCTUM_SOUND.md) |
| Break: petals at dusk | recorded, playing | 4 bodies + closing; `apple/Sound/Breaks/petals`, `build_break.py`, `RecordedBreakStream` |
| Break: koi pond | recorded, playing | 4 bodies + closing, centered on G (G minor with Japanese-mode colors); the closing shifted down 1 semitone |
| Break: Desert Stars (dunes) | recorded, playing | 4 bodies + closing, centered on A (A Phrygian: the notes of F major), no shifts; the end bell rings D, then A, the closing's last chord |
| Other 7 break themes | coded | prompts to come |

The tool that makes the takes changed: Will used **Gemini (Lyria 3 Pro)** instead of ACE-Step. Its limits on Google AI Pro: up to 3 minutes a track, 20 tracks a day, MP3 download. ACE-Step stays installed in ComfyUI as a second option.

How a recorded break theme is built:

1. Will makes 4 body takes (about 3 minutes each) and 1 closing take with the theme's prompts, and uploads them.
2. `apple/Sound/Source/raw/<theme>/takes.json` gives the home note, the chimes (petals only), the target level (the coded theme's music level, from `./build.sh ambience`) and, per take, a pitch shift (`shift`) and where a closing begins (`from`).
3. `python3 apple/tools/sound/build_break.py <theme> apple/Sound/Source/raw/<theme> apple/Sound/Breaks/<theme>` cuts, shifts, levels and checks the key; it warns if the takes' notes differ.
4. The app finds `apple/Sound/Breaks/<theme>/sounds.json` and plays the theme from the takes (`RecordedBreaks.source`); a theme without it plays its coded music.

Lessons from the first theme:

- **Lyria does not keep the key asked for.** The petals asked for D-flat major; the takes came back in F major (3), A major (1) and E major (the closing). The build shifts the odd ones to the common key (here -4 and +1 semitones) and the code's wind chimes move to that key (F major pentatonic). Expect to check every theme.
- **Lyria ignores lengths and "no fade".** The closing asked for 45 seconds came back at 2 minutes, with a louder middle; the build uses only its last 40 seconds (`from`). Bodies all fade out; the build cuts the fade.
- A recorded theme plays only its takes (Will, December 1, 2026): the coded nature layers (birds, chimes, stream ...) are left out. A theme's `sounds.json` can bring them back with `"nature": true`. The end bell (the home note, then its fifth) stays: it tells you the break is over.
- The koi pond asked for D, E, G, A, B (a Japanese pentatonic on D); the takes came back centered on G (G minor, with A-flat and E colors in two bodies) and the closing in E major. The closing was shifted down 1 semitone; body 2 (77% in G minor, its best match needed 5 semitones) was kept as recorded. The build's major/minor key guess is weak for modal music: check the notes against the common set instead (as done here).
- Desert Stars asked for A major; the takes came back centered on A with B-flat, C, F and G (A Phrygian, the notes of F major). All five takes match that note set (87 to 93%), so nothing was shifted, although the build's key guess says "A minor" for body 1 (it has the most A). The closing ends on an open D and A, so `home` is D (62).
