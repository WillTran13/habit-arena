// Campaign helpers (Revision 4, chunk V2): season emblems, tier numerals,
// and what this browser has already seen (chapters read, reveals played).
// "Seen" marks are light per-viewer conveniences, so they live in localStorage.

const ROMAN = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"];
export const roman = (n) => ROMAN[n] || String(n);

// ── Seen marks ──────────────────────────────────────────────────────────
function read(key, fallback) {
  try { const v = localStorage.getItem(`ha.${key}`); return v === null ? fallback : JSON.parse(v); } catch { return fallback; }
}
function write(key, value) {
  try { localStorage.setItem(`ha.${key}`, JSON.stringify(value)); } catch { /* storage off: nothing to remember */ }
}
export const seen = {
  reveal: () => read("reveal", null),
  setReveal: (k) => write("reveal", k),
  epilogue: () => read("epilogue", null),
  setEpilogue: (k) => write("epilogue", k),
  chapters: () => read("chapters", {}),
  isRead: (key, n) => !!read("chapters", {})[`${key}:${n}`],
  markRead(key, n) { const all = read("chapters", {}); all[`${key}:${n}`] = 1; write("chapters", all); },
};

// ── Emblems ─────────────────────────────────────────────────────────────
// Original marks drawn from the season's kind: a stepped tower for a Rite,
// a horizon for a Voyage, a blossom of petals for a Bloom. Colors come from
// the theme (CSS variables) unless explicit colors are passed (teasers).
export function emblem(kind, { size = 120, tier = 0, colors = null, draw = false } = {}) {
  const gold = colors ? colors.primary : "var(--gold)";
  const hi = colors ? colors.text : "var(--gold-hi)";
  const accent = colors ? colors.accent2 : "var(--accent-3)";
  const line = `stroke="${gold}" style="stroke:${gold}"`;
  const cls = draw ? "emblem draw" : "emblem";
  let art = "";
  if (kind === "rite") {
    art = `<path class="e-line" d="M60 18 L66 24 L60 30 L54 24 Z" fill="none" ${line} stroke-width="1.5"/>
      <path class="e-line" d="M38 96 V80 H44 V66 H50 V52 H70 V66 H76 V80 H82 V96" fill="none" ${line} stroke-width="1.6"/>
      <path class="e-line" d="M28 96 H92" fill="none" ${line} stroke-width="1.6"/>
      <path class="e-fill" d="M58.5 58 H61.5 V74 H58.5 Z" style="fill:${hi}"/>
      <path class="e-line" d="M60 30 V44" fill="none" ${line} stroke-width="1.2" stroke-dasharray="2 3"/>`;
  } else if (kind === "voyage") {
    art = `<circle class="e-line" cx="60" cy="62" r="20" fill="none" ${line} stroke-width="1.6"/>
      <path class="e-line" d="M24 74 H96" fill="none" ${line} stroke-width="1.6"/>
      <path class="e-line" d="M30 84 Q45 78 60 84 T90 84" fill="none" stroke="${accent}" style="stroke:${accent}" stroke-width="1.4"/>
      <path class="e-line" d="M36 93 Q48 88 60 93 T84 93" fill="none" stroke="${accent}" style="stroke:${accent}" stroke-width="1.2"/>
      <path class="e-fill" d="M60 46 L63 50 L60 54 L57 50 Z" style="fill:${hi}"/>`;
  } else {
    const petals = [0, 72, 144, 216, 288].map((a) => `<path class="e-line" d="M60 60 C52 48 54 36 60 30 C66 36 68 48 60 60 Z" fill="none" ${line} stroke-width="1.5" transform="rotate(${a} 60 60)"/>`).join("");
    art = `${petals}<circle class="e-fill" cx="60" cy="60" r="4" style="fill:${hi}"/>
      <circle class="e-line" cx="60" cy="60" r="40" fill="none" stroke="${accent}" style="stroke:${accent}" stroke-width="1" stroke-dasharray="1 5"/>`;
  }
  const frame = `<path class="e-line" d="M60 4 L116 60 L60 116 L4 60 Z" fill="none" ${line} stroke-width="1" opacity=".45"/>`;
  // The tier numeral sits under the mark, outside the frame.
  const num = tier ? `<text x="60" y="134" text-anchor="middle" class="e-num" style="fill:${gold}">${roman(tier)}</text>` : "";
  const h = tier ? 138 : 120;
  return `<svg class="${cls}" width="${size}" height="${Math.round(size * h / 120)}" viewBox="0 0 120 ${h}" aria-hidden="true">${frame}${art}${num}</svg>`;
}

// A small monogram for a Legend: their initial inside a diamond.
export function monogram(name, size = 46) {
  const letter = (name || "?").replace(/^(The|Archivist|Regent|Duchess|Storm-Bishop|Mother|Grandmother|Captain)\s+/, "").trim()[0] || "?";
  return `<svg class="monogram" width="${size}" height="${size}" viewBox="0 0 48 48" aria-hidden="true">
    <path d="M24 2 L46 24 L24 46 L2 24 Z" style="fill:var(--raised);stroke:var(--gold)" stroke-width="1.2"/>
    <path d="M24 7 L41 24 L24 41 L7 24 Z" fill="none" style="stroke:rgba(var(--gold-rgb), .35)" stroke-width="1"/>
    <text x="24" y="30.5" text-anchor="middle" style="fill:var(--gold-hi);font-family:var(--title-font);font-size:17px;font-weight:600">${letter}</text></svg>`;
}

// ── Season opening ──────────────────────────────────────────────────────
// Pages for the reveal overlay. Without replay, only what this browser has not seen yet:
// the ending of the season that just closed, then the opening of the new one.
export function revealPages(c, { replay = false } = {}) {
  if (!c?.available) return [];
  const pages = [];
  const ended = (c.past || [])[c.past.length - 1];
  const cur = c.current;
  // The last ending belongs with the opening that follows it; on replay, show only the opening.
  if (!replay && ended?.epilogue && seen.epilogue() !== ended.key && (!cur || seen.reveal() !== cur.key)) {
    pages.push({ kind: "epilogue", season: ended });
  }
  if (cur && (replay || seen.reveal() !== cur.key)) pages.push({ kind: "open", season: cur, saga: c.saga });
  return pages;
}

// Should the opening play on its own? Only when there is something unseen.
export function revealDue(brief) {
  if (!brief) return false;
  if (brief.current && seen.reveal() !== brief.current.key) return true;
  return !!(brief.ended && !brief.current && seen.epilogue() !== brief.ended.key);
}
