# Season content (no spoilers here)

This folder holds the campaign: ten years of seasons, 2027 to 2036, three per year.

- `manifest.json`: the list of seasons and their files. Keys and file names only.
- `sealed/`: one file per season, plus `world.seal` (regions, Legends, how they connect).
  Each file is gzip + base64, so opening it in an editor or on GitHub shows no text.
- The app shows a season in steps: a locked card, then a teaser 14 days before it starts,
  then the full season on its first day. Story chapters unlock on season weeks 1, 3, 6, 9, 12, and 15,
  one whisper shows each week, and the epilogue and tier gift open when the season ends.
  The numbers live in `config/rules.json` under `campaign`.

## Editing

```
python3 tools/content.py check          # validate everything, prints no content
python3 tools/content.py list           # keys and start dates only
python3 tools/content.py open 2027-S1   # unseal one file into content/_open/ (spoilers)
python3 tools/content.py seal 2027-S1   # seal it back; runs the checks
```

`content/_open/` is ignored by git.

## Rules every file must pass (`check`)

1. Each year has one Rite, one Voyage, and one Bloom season.
2. Places and stories are inspired by real cultures and works but never name them.
3. Text, muted text, and highlight colors pass contrast checks on the theme background.
4. Rite seasons keep every element of the tower look. Bloom seasons mix: some break out, some keep parts.
5. Season rules change LP or CP by at most 25%. Mechanics come from a fixed list the engine knows.
6. Each season introduces one new Legend. Every Legend, region, and cameo exists in the world file.
   One Legend belongs to no season: Ennoia, the statue in the Sanctum (added December 1, 2026). She appears only as a guest.
7. Every season is fully written: an invocation and an epilogue (4+ lines each), 6 chapters of 60+ words,
   17 whispers, lore for the mechanic, event, and finale, reward flavor, and a tier gift.
8. Every region has lore and a saying; every Legend has a bio, quotes, and a verse.
