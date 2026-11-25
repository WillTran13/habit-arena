# Season textures

One grey tile per campaign season texture (the 18 words a season's `theme.texture` can hold).
SeasonLook.swift turns the grey into light and shade and lays it behind the pages.

- Made on November 25, 2026 with ComfyUI on this Mac (Juggernaut XL v9, 768 px, a top-down
  photo of each material in even light). The raw photos stay in `Art/SeasonTextures/raw/`
  (not in Git).
- Then `python3 tools/season_art.py tiles`: a high-pass (no slow light changes), the same
  strength for every texture, and a half-shift blend so the edges meet. 512 px, JPEG.
- Seeds: iron 1302, gold-leaf 1311, glass 1309; the other fifteen 1101 to 1118.
