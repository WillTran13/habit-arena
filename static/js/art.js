// Original game art drawn as SVG: rank crests, marks, the streak flame,
// shields, the match dial, and the art deco rays. No Riot assets.

let uid = 0;
const nextId = () => `g${++uid}`;

export const TIER_ORDER = ["Iron", "Bronze", "Silver", "Gold", "Platinum", "Emerald", "Diamond", "Master", "Grandmaster", "Challenger"];
export const TIER_METAL = {
  Iron: { hi: "#D3D6DB", mid: "#80868E", lo: "#3C4047", gem: ["#C7CDD4", "#5D646C"] },
  Bronze: { hi: "#EDC59A", mid: "#A9713F", lo: "#56341B", gem: ["#F6D2A9", "#8F552A"] },
  Silver: { hi: "#F6F8FA", mid: "#AAB5C2", lo: "#56606E", gem: ["#E6EEF7", "#7F8FA5"] },
  Gold: { hi: "#FDEFC6", mid: "#D3AF63", lo: "#7A5B26", gem: ["#FFF4CF", "#C38C2E"] },
  Platinum: { hi: "#DDF6F0", mid: "#7CC0B5", lo: "#2C6862", gem: ["#D2FFF6", "#3DA595"] },
  Emerald: { hi: "#BDF3D4", mid: "#42AF7D", lo: "#134F36", gem: ["#A6F8CB", "#118657"] },
  Diamond: { hi: "#E6F0FF", mid: "#88AAE6", lo: "#2C4886", gem: ["#F3F8FF", "#5B8DE6"] },
  Master: { hi: "#EEDDFF", mid: "#A67DDB", lo: "#472A74", gem: ["#F5EAFF", "#9C62E8"] },
  Grandmaster: { hi: "#FFDCD2", mid: "#C8716B", lo: "#5B242F", gem: ["#FFE4DA", "#D2574E"] },
  Challenger: { hi: "#FFF7DA", mid: "#E3C06B", lo: "#76561A", gem: ["#EBFDFF", "#56CBE4"] },
};

const SHAPES = {
  hex: "M60 18 L104 43 L104 97 L60 122 L16 97 L16 43 Z",
  shield: "M60 16 L100 28 L98 72 C96 97 82 112 60 124 C38 112 24 97 22 72 L20 28 Z",
  oct: "M40 22 L80 22 L106 48 L106 92 L80 118 L40 118 L14 92 L14 48 Z",
  emerald: "M44 14 L76 14 L94 32 L94 108 L76 126 L44 126 L26 108 L26 32 Z",
  diamond: "M60 10 L106 70 L60 130 L14 70 Z",
};
const TIER_SHAPE = { Iron: "hex", Bronze: "hex", Silver: "shield", Gold: "shield", Platinum: "oct", Emerald: "emerald", Diamond: "diamond", Master: "shield", Grandmaster: "shield", Challenger: "shield" };

function wings(fill, big = false) {
  const l = big
    ? '<path d="M18 46 L0 40 L6 50 L18 52 Z"/><path d="M18 58 L-2 56 L5 66 L18 66 Z"/><path d="M19 70 L4 72 L10 80 L21 79 Z"/>'
    : '<path d="M19 50 L4 47 L9 55 L19 56 Z"/><path d="M19 62 L2 62 L8 70 L20 69 Z"/>';
  return `<g fill="${fill}">${l}<g transform="translate(120 0) scale(-1 1)">${l}</g></g>`;
}
function crown(fill, stroke, points = 3) {
  const d = points === 3
    ? "M38 26 L40 6 L50 16 L60 0 L70 16 L80 6 L82 26 Z"
    : "M32 27 L30 8 L41 18 L46 3 L54 15 L60 -2 L66 15 L74 3 L79 18 L90 8 L88 27 Z";
  return `<path d="${d}" fill="${fill}" stroke="${stroke}" stroke-width="1.2" stroke-linejoin="round"/>`;
}
function crestRays(fill, count = 16) {
  let out = "";
  for (let i = 0; i < count; i++) {
    const a = (i / count) * Math.PI * 2;
    const w = i % 2 ? 0.07 : 0.11;
    const r1 = 44, r2 = i % 2 ? 64 : 72;
    const p = (ang, r) => `${(60 + Math.sin(ang) * r).toFixed(1)} ${(70 - Math.cos(ang) * r).toFixed(1)}`;
    out += `<path d="M${p(a - w, r1)} L${p(a, r2)} L${p(a + w, r1)} Z"/>`;
  }
  return `<g fill="${fill}" opacity=".9">${out}</g>`;
}

// A rank crest. tier: one of TIER_ORDER. size in px. simple: fewer details for small sizes.
export function crest(tier, size = 72, { simple = null, className = "", title = "" } = {}) {
  const t = TIER_METAL[tier] ? tier : "Iron";
  const m = TIER_METAL[t];
  const id = nextId();
  const small = simple === null ? size < 46 : simple;
  const shape = SHAPES[TIER_SHAPE[t]];
  const idx = TIER_ORDER.indexOf(t);
  const metal = `url(#${id}m)`;
  const parts = [];

  if (t === "Challenger" && !small) parts.push(crestRays(metal, 20));
  if (idx >= 3 && !small) parts.push(wings(metal, idx >= 6));
  if (t === "Diamond" && !small) parts.push(`<path d="M60 0 L66 12 L54 12 Z M60 140 L66 128 L54 128 Z" fill="${metal}"/>`);
  if (t === "Emerald" && !small) parts.push(`<path d="M60 2 L70 14 L50 14 Z" fill="${metal}"/>`);
  if (t === "Bronze" && !small) parts.push(`<path d="M50 14 L60 6 L70 14 Z" fill="${metal}"/>`);
  if (t === "Grandmaster" && !small) parts.push(`<g fill="${metal}"><path d="M23 44 L-4 26 L18 60 Z"/><path d="M97 44 L124 26 L102 60 Z"/></g>`);

  // Plate, rim, inner panel
  parts.push(`<path d="${shape}" fill="${metal}" stroke="${m.lo}" stroke-width="1.2"/>`);
  parts.push(`<path d="${shape}" fill="none" stroke="${m.hi}" stroke-width="1" opacity=".7" transform="translate(60 70) scale(.92) translate(-60 -70)"/>`);
  parts.push(`<path d="${shape}" fill="url(#${id}p)" stroke="${m.lo}" stroke-width="1.6" transform="translate(60 70) scale(.74) translate(-60 -70)"/>`);
  if (!small && idx >= 2) {
    // Deco fluting inside the panel
    parts.push(`<g stroke="${m.mid}" stroke-width="1" opacity=".35"><path d="M60 34 V54 M60 86 V106"/><path d="M48 40 L56 52 M72 40 L64 52 M48 100 L56 88 M72 100 L64 88"/></g>`);
  }
  if (t === "Platinum" && !small) {
    parts.push(`<path d="M60 38 L65 60 L88 54 L68 70 L88 86 L65 80 L60 102 L55 80 L32 86 L52 70 L32 54 L55 60 Z" fill="none" stroke="${m.hi}" stroke-width="1" opacity=".55"/>`);
  }
  if (idx >= 7) parts.push(crown(metal, m.lo, t === "Master" ? 3 : 5));

  // Gem
  const gem = t === "Emerald" ? "M52 52 L68 52 L74 58 L74 82 L68 88 L52 88 L46 82 L46 58 Z" : "M60 48 L75 70 L60 92 L45 70 Z";
  parts.push(`<path d="${gem}" fill="url(#${id}g)" stroke="${m.hi}" stroke-width="1"/>`);
  if (!small) {
    parts.push(t === "Emerald"
      ? `<path d="M52 58 L68 58 M52 82 L68 82 M46 70 L74 70" stroke="#fff" stroke-width=".8" opacity=".35"/>`
      : `<path d="M45 70 L75 70 M60 48 L54 70 L60 92 L66 70 Z" stroke="#fff" stroke-width=".8" fill="none" opacity=".38"/>`);
  }
  if (t === "Challenger") parts.push(`<circle cx="60" cy="70" r="7" fill="url(#${id}c)"/>`);

  const label = title ? `<title>${title}</title>` : "";
  return `<svg class="crest ${className}" width="${size}" height="${Math.round(size * 140 / 120)}" viewBox="-6 -6 132 152" role="img" aria-label="${title || tier}">${label}
<defs>
  <linearGradient id="${id}m" x1="0" y1="0" x2="0.35" y2="1"><stop offset="0" stop-color="${m.hi}"/><stop offset=".45" stop-color="${m.mid}"/><stop offset="1" stop-color="${m.lo}"/></linearGradient>
  <linearGradient id="${id}p" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1D2944"/><stop offset="1" stop-color="#0B111F"/></linearGradient>
  <radialGradient id="${id}g" cx=".38" cy=".3" r=".9"><stop offset="0" stop-color="#fff" stop-opacity=".95"/><stop offset=".25" stop-color="${m.gem[0]}"/><stop offset="1" stop-color="${m.gem[1]}"/></radialGradient>
  <radialGradient id="${id}c"><stop offset="0" stop-color="#F2FEFF"/><stop offset=".5" stop-color="#74D7EA"/><stop offset="1" stop-color="#74D7EA" stop-opacity="0"/></radialGradient>
</defs>${parts.join("")}</svg>`;
}

// CSS mask of a crest silhouette, for the light sweep on the Victory screen.
export function crestMask(tier) {
  const shape = SHAPES[TIER_SHAPE[TIER_METAL[tier] ? tier : "Iron"]];
  const svg = `<svg xmlns='http://www.w3.org/2000/svg' viewBox='-6 -6 132 152'><path d='${shape}' fill='black'/></svg>`;
  return `url("data:image/svg+xml;utf8,${encodeURIComponent(svg)}")`;
}

// Four diamond pips under a crest. on: filled count. pop: index to animate.
export function marks(on, total = 4, { large = false, pop = -1 } = {}) {
  if (!total) return "";
  let out = "";
  for (let i = 0; i < total; i++) out += `<i class="mark${i < on ? " on" : ""}${i === pop ? " pop" : ""}"></i>`;
  return `<span class="marks${large ? " lg" : ""}" role="img" aria-label="${on} of ${total} marks">${out}</span>`;
}

// The weekly streak flame. It grows with the streak; 0 = unlit outline.
export function flame(weeks = 0, base = 22) {
  const id = nextId();
  const scale = weeks <= 0 ? 0.85 : weeks < 3 ? 0.9 : weeks < 6 ? 1.05 : weeks < 12 ? 1.2 : 1.35;
  const w = Math.round(base * scale), h = Math.round(base * scale * 1.25);
  const outer = "M16 2 C20 10 28 14 28 25 C28 33 22.5 38 16 38 C9.5 38 4 33 4 25 C4 18 9 15 10 9 C12 13 13 15 14.5 16 C15 11 14 6 16 2 Z";
  const inner = "M16 18 C18.5 22 22 24 22 28.5 C22 32 19.4 34.5 16 34.5 C12.6 34.5 10 32 10 28.5 C10 25 12.5 23.5 13.5 20.5 C14.5 22.5 15.2 23 15.6 23.5 C16 21.5 15.6 20 16 18 Z";
  if (weeks <= 0) {
    return `<svg class="flame" width="${w}" height="${h}" viewBox="0 0 32 40" aria-hidden="true"><path d="${outer}" fill="none" stroke="#5E667B" stroke-width="1.5"/></svg>`;
  }
  const blaze = weeks >= 12 ? `<path d="M24 6 C26 11 30 13 29.5 18 C29 21 27 22 25.5 21.5 C27 17 24 12 24 6 Z" fill="url(#${id}o)" opacity=".85"/>` : "";
  return `<svg class="flame lit" width="${w}" height="${h}" viewBox="0 0 32 40" aria-hidden="true">
<defs><linearGradient id="${id}o" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFE9AE"/><stop offset=".55" stop-color="#E2A04C"/><stop offset="1" stop-color="#A9502A"/></linearGradient>
<linearGradient id="${id}i" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFF8E2"/><stop offset="1" stop-color="#F0C46E"/></linearGradient></defs>
${blaze}<path d="${outer}" fill="url(#${id}o)"/><path d="${inner}" fill="url(#${id}i)"/></svg>`;
}

export function shieldPips(available, max = 3) {
  let out = "";
  for (let i = 0; i < max; i++) {
    out += `<svg class="shield-pip${i < available ? " on" : ""}" viewBox="0 0 14 16" aria-hidden="true"><path d="M7 1 L13 3 V8 C13 11.5 10.5 14 7 15 C3.5 14 1 11.5 1 8 V3 Z" fill="currentColor"/></svg>`;
  }
  return `<span class="shields" role="img" aria-label="${available} of ${max} shields">${out}</span>`;
}

// Faint art deco sunburst for full-screen moments.
export function rays(count = 48) {
  let lines = "";
  for (let i = 0; i < count; i++) {
    const a = (i / count) * Math.PI * 2;
    const x2 = 500 + Math.cos(a) * 900, y2 = 500 + Math.sin(a) * 900;
    lines += `<line x1="500" y1="500" x2="${x2.toFixed(0)}" y2="${y2.toFixed(0)}"/>`;
  }
  return `<svg class="arena-rays" viewBox="0 0 1000 1000" preserveAspectRatio="xMidYMid slice" aria-hidden="true">
<g stroke="rgba(200,170,110,.07)" stroke-width="1">${lines}</g>
<g fill="none" stroke="rgba(200,170,110,.08)"><circle cx="500" cy="500" r="250"/><circle cx="500" cy="500" r="330"/><circle cx="500" cy="500" r="420"/></g></svg>`;
}


// ── The match screen (UI pass U3, November 22, 2026) ─────────────────────
// League's rule: gold metal frames the information, magic IS the information.
// The frame stays gold for every Champion; the magic takes the Champion's color.

const HEXTECH = { deep: "#005A82", mid: "#0397AB", bright: "#0AC8B9", pale: "#CDFAFA" };
const OLD_DEFAULT = "#C8AA6E";   // the gold every Champion had before colors could be picked

// sRGB hex <-> OKLab (perceptual), so every Champion's magic is equally bright.
const toLin = (c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
const toSrgb = (c) => (c <= 0.0031308 ? 12.92 * c : 1.055 * c ** (1 / 2.4) - 0.055);
function hexToOklch(hex) {
  const [r, g, b] = [1, 3, 5].map((i) => toLin(parseInt(hex.slice(i, i + 2), 16) / 255));
  const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  const L = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s;
  const A = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s;
  const B = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s;
  return { L, C: Math.hypot(A, B), h: Math.atan2(B, A) };
}
function oklchToRgb(L, C, h) {
  const A = C * Math.cos(h), B = C * Math.sin(h);
  const l = (L + 0.3963377774 * A + 0.2158037573 * B) ** 3;
  const m = (L - 0.1055613458 * A - 0.0638541728 * B) ** 3;
  const s = (L - 0.0894841775 * A - 1.291485548 * B) ** 3;
  return [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s];
}
const inGamut = (rgb) => rgb.every((v) => v >= -0.0005 && v <= 1.0005);
// Lower the chroma until the color fits on screen; keeps lightness and hue.
function fit(L, C, h) {
  let lo = 0, hi = C;
  if (inGamut(oklchToRgb(L, C, h))) lo = C;
  else for (let k = 0; k < 24; k++) { const mid = (lo + hi) / 2; if (inGamut(oklchToRgb(L, mid, h))) lo = mid; else hi = mid; }
  return "#" + oklchToRgb(L, lo, h).map((v) => Math.round(Math.max(0, Math.min(1, toSrgb(Math.max(0, v)))) * 255).toString(16).padStart(2, "0")).join("").toUpperCase();
}
const triplet = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16)).join(", ");

// Four steps of one Champion's magic: deep (the channel and the room), mid (the flow),
// bright (glows, the head), pale (the hottest light). A missing color, or the old
// default gold, gets Hextech blue.
export function magicPalette(hex) {
  let p = HEXTECH;
  if (typeof hex === "string" && /^#[0-9a-f]{6}$/i.test(hex) && hex.toUpperCase() !== OLD_DEFAULT) {
    const { C, h } = hexToOklch(hex);
    const c = Math.max(C, 0.1);
    p = { deep: fit(0.36, Math.min(c, 0.11), h), mid: fit(0.58, c, h), bright: fit(0.74, Math.max(c, 0.13), h), pale: fit(0.94, 0.05, h) };
  }
  return { ...p, rgb: triplet(p.bright), deepRgb: triplet(p.deep), midRgb: triplet(p.mid), paleRgb: triplet(p.pale) };
}

// The 4 stages of a match, one per quarter. done: filled. charge: filling now (fill 0..1).
// lock: not reached yet. The 4th stage is the big one and is done only when the full match is.
export function stageStates(progress) {
  const p = Math.max(0, Math.min(1, Number(progress) || 0));
  return [0, 1, 2, 3].map((i) => {
    const f = p * 4 - i;
    if (p >= 1 || f >= 1) return { state: "done", fill: 1 };
    if (f >= 0) return { state: "charge", fill: f };
    return { state: "lock", fill: 0 };
  });
}

// The 4 stage icons: one Hextech crystal grows into a crowned cluster (UI pass U3b).
// Quartz points stand on a ground line; two-tone facets catch the light. Classes:
// rn-f1 light facet, rn-f2 shade facet, rn-f3 base, rn-line edges, rn-spark twinkles.
function shard(cx, top, base, w, lean = 0) {
  const sh = top + w * 1.15, p = (x, y) => `${x.toFixed(1)} ${y.toFixed(1)}`;
  const g = `<path class="rn-f1" d="M${p(cx, top)} L${p(cx - w, sh)} L${p(cx - w, base)} L${p(cx, base)} Z"/>`
    + `<path class="rn-f2" d="M${p(cx, top)} L${p(cx + w, sh)} L${p(cx + w, base)} L${p(cx, base)} Z"/>`
    + `<path class="rn-line" d="M${p(cx - w, base)} L${p(cx - w, sh)} L${p(cx, top)} L${p(cx + w, sh)} L${p(cx + w, base)} M${p(cx, top)} L${p(cx, base)} M${p(cx - w, sh)} L${p(cx, sh + w * 0.5)} L${p(cx + w, sh)}"/>`;
  return lean ? `<g transform="rotate(${lean} ${cx} ${base})">${g}</g>` : g;
}
function spark(x, y, r, i = 0) {
  const d = `M${x} ${y - r} L${x + r * 0.3} ${y - r * 0.3} L${x + r} ${y} L${x + r * 0.3} ${y + r * 0.3} L${x} ${y + r} L${x - r * 0.3} ${y + r * 0.3} L${x - r} ${y} L${x - r * 0.3} ${y - r * 0.3} Z`;
  return `<path class="rn-f1 rn-spark" style="--i:${i}" d="${d}"/>`;
}
const ground = (x1, x2) => `<path class="rn-line" d="M${x1} 34 L${x2} 34"/>`;
export function stageIcon(i) {
  const art = [
    shard(20, 10, 33, 5.6) + ground(12, 28),
    shard(13.5, 19, 33, 3.6, -16) + shard(21, 7, 33, 5.2) + ground(8, 30),
    shard(11, 18, 33, 3.6, -20) + shard(29, 18, 33, 3.6, 20) + shard(20, 4, 33, 5.6) + ground(5, 35) + spark(32, 8, 2.2),
    '<path class="rn-line rn-halo" d="M3 22 A17 17 0 0 1 37 22" stroke-dasharray="1.5 3"/>'
      + shard(6, 24, 33, 2.4, -34) + shard(34, 24, 33, 2.4, 34) + shard(11.5, 15, 33, 3.6, -16) + shard(28.5, 15, 33, 3.6, 16) + shard(20, 1, 33, 5.8)
      + '<path class="rn-f3" d="M4 33 L36 33 L33 38 L7 38 Z"/><path class="rn-line" d="M4 33 L36 33 L33 38 L7 38 Z"/>'
      + spark(20, -5, 3.4, 0) + spark(5, 9, 2.2, 1) + spark(35, 9, 2.2, 2),
  ][i] || "";
  return `<svg class="rune" viewBox="0 0 40 40" aria-hidden="true">${art}</svg>`;
}

// The match dial: a gold frame with a dark channel; the Champion's magic flows clockwise
// through it with a bright head and a smoky trail. The win diamond sits on the frame
// where the match starts to count; 4 gems light up as the magic passes them.
// overlays.js moves the arc, the head and the trail every frame from the clock.
export const DIAL = { c: 270, channel: 208, frame: 246, trail: 72 };
export function dial(progress, { ring = "deco", winAt = null } = {}) {
  const { c: C, channel: R, frame: F, trail: T } = DIAL;
  const p = Math.max(0, Math.min(1, progress));
  const end = p * 360;
  const pt = (a, r) => [C + Math.sin((a * Math.PI) / 180) * r, C - Math.cos((a * Math.PI) / 180) * r];
  const f1 = (n) => n.toFixed(1);
  const lit = Math.floor(p * 60);
  let ticks = "";
  for (let i = 0; i < 60; i++) {
    if (i % 15 === 0) continue;   // the 4 gems sit there
    const big = i % 5 === 0;
    const [x1, y1] = pt(i * 6, 238), [x2, y2] = pt(i * 6, big ? 227 : 232);
    ticks += `<line class="tk${big ? " big" : ""}${i < lit ? " on" : ""}" data-i="${i}" x1="${f1(x1)}" y1="${f1(y1)}" x2="${f1(x2)}" y2="${f1(y2)}"/>`;
  }
  let gems = "";
  for (const a of [0, 90, 180, 270]) {
    const [x, y] = pt(a, F);
    gems += `<g class="gem${a === 0 || a / 360 < p ? " on" : ""}" data-at="${a / 360}" transform="translate(${f1(x)} ${f1(y)}) rotate(${a})"><path class="gem-set" d="M0 -11 L8 0 L0 11 L-8 0 Z"/><path class="gem-stone" d="M0 -4.5 L3.2 0 L0 4.5 L-3.2 0 Z"/></g>`;
  }
  let win = "";
  if (winAt != null && winAt > 0 && winAt < 1) {
    const [x, y] = pt(winAt * 360, F);
    let spokes = "";
    for (let i = 0; i < 12; i++) {
      const a = (i * 30 * Math.PI) / 180, r2 = i % 2 ? 46 : 68;
      spokes += `<line x1="${f1(Math.cos(a) * 20)}" y1="${f1(Math.sin(a) * 20)}" x2="${f1(Math.cos(a) * r2)}" y2="${f1(Math.sin(a) * r2)}"/>`;
    }
    win = `<g transform="translate(${f1(x)} ${f1(y)})"><g class="win-burst"><circle r="84" fill="url(#mgBurst)"/><g class="spokes">${spokes}</g></g></g>
<g class="win-mark${p >= winAt ? " won" : ""}" transform="translate(${f1(x)} ${f1(y)}) rotate(${(winAt * 360).toFixed(2)})"><circle class="wm-bloom" r="16" fill="url(#mgBloom)"/><path d="M0 -12 L8 0 L0 12 L-8 0 Z"/></g>`;
  }
  let fullSpokes = "";
  for (let i = 0; i < 16; i++) {
    const a = (i * 22.5 * Math.PI) / 180, r2 = i % 2 ? 60 : 96;
    fullSpokes += `<line x1="${f1(Math.cos(a) * 24)}" y1="${f1(Math.sin(a) * 24)}" x2="${f1(Math.cos(a) * r2)}" y2="${f1(Math.sin(a) * r2)}"/>`;
  }
  const [hx, hy] = pt(0, R), [tx, ty] = pt(-T, R);
  const back = (r) => { const [a, b] = pt(0, r), [x, y] = pt(-T, r); return `M${f1(a)} ${f1(b)} A${r} ${r} 0 0 0 ${f1(x)} ${f1(y)}`; };
  const tf = Math.min(1, end / T).toFixed(4);
  const sun = ring === "sunburst" ? rays(24).replace('class="arena-rays"', 'class="dial-sun"') : "";
  return `<svg viewBox="0 0 540 540" aria-hidden="true">
<defs>
  <linearGradient id="mgMetal" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#F0E6D2"/><stop offset=".35" stop-color="#C8AA6E"/><stop offset=".7" stop-color="#785A28"/><stop offset="1" stop-color="#C8AA6E"/></linearGradient>
  <radialGradient id="mgCore"><stop offset="0" class="s-bright" stop-opacity=".16"/><stop offset=".55" class="s-deep" stop-opacity=".12"/><stop offset="1" class="s-deep" stop-opacity="0"/></radialGradient>
  <radialGradient id="mgBloom"><stop offset="0" stop-color="#FFFFFF"/><stop offset=".25" class="s-pale" stop-opacity=".9"/><stop offset=".6" class="s-bright" stop-opacity=".35"/><stop offset="1" class="s-bright" stop-opacity="0"/></radialGradient>
  <radialGradient id="mgBurst"><stop offset="0" stop-color="#FFFFFF" stop-opacity=".95"/><stop offset=".2" class="s-pale" stop-opacity=".8"/><stop offset=".5" class="s-bright" stop-opacity=".35"/><stop offset="1" class="s-bright" stop-opacity="0"/></radialGradient>
  <linearGradient id="mgTrail" gradientUnits="userSpaceOnUse" x1="${f1(hx)}" y1="${f1(hy)}" x2="${f1(tx)}" y2="${f1(ty)}"><stop offset="0" class="s-pale"/><stop offset=".3" class="s-bright" stop-opacity=".85"/><stop offset="1" class="s-mid" stop-opacity="0"/></linearGradient>
</defs>
${sun}
<circle class="dial-core" cx="${C}" cy="${C}" r="196" fill="url(#mgCore)"/>
<circle cx="${C}" cy="${C}" r="${F}" fill="none" stroke="url(#mgMetal)" stroke-width="2"/>
<circle cx="${C}" cy="${C}" r="238" fill="none" stroke="#785A28" stroke-width="1"/>
<g class="dial-ticks">${ticks}</g>
<circle class="ring-flare" cx="${C}" cy="${C}" r="252" fill="none" stroke-width="5"/>
<circle cx="${C}" cy="${C}" r="${R}" fill="none" stroke="#020D18" stroke-width="26"/>
<circle cx="${C}" cy="${C}" r="221" fill="none" stroke="rgba(200,170,110,.45)" stroke-width="1"/>
<circle cx="${C}" cy="${C}" r="195" fill="none" stroke="rgba(200,170,110,.3)" stroke-width="1"/>
<circle class="dial-arc-glow" id="dialGlow" cx="${C}" cy="${C}" r="${R}" fill="none" stroke-width="18" pathLength="1"
  stroke-dasharray="1 1" stroke-dashoffset="${(1 - p).toFixed(4)}" transform="rotate(-90 ${C} ${C})"/>
<circle class="dial-arc" id="dialArc" cx="${C}" cy="${C}" r="${R}" fill="none" stroke-width="9" pathLength="1"
  stroke-dasharray="1 1" stroke-dashoffset="${(1 - p).toFixed(4)}" transform="rotate(-90 ${C} ${C})"/>
<circle class="dial-arc-core" id="dialCoreLine" cx="${C}" cy="${C}" r="${R}" fill="none" stroke-width="1.5" pathLength="1"
  stroke-dasharray="1 1" stroke-dashoffset="${(1 - p).toFixed(4)}" transform="rotate(-90 ${C} ${C})"/>
${gems}
${win}
<g transform="translate(${C} ${C - F})"><g class="full-burst"><circle r="120" fill="url(#mgBurst)"/><g class="spokes">${fullSpokes}</g></g></g>
<g class="dial-head" id="dialHead" transform="rotate(${end.toFixed(2)} ${C} ${C})"${p <= 0 ? ' opacity="0"' : ""}>
  <path class="trail wisp" d="${back(199)}" pathLength="1" stroke-dasharray="${tf} 2" stroke-width="3"/>
  <path class="trail wisp" d="${back(217)}" pathLength="1" stroke-dasharray="${tf} 2" stroke-width="2.5"/>
  <path class="trail main" d="${back(R)}" pathLength="1" stroke-dasharray="${tf} 2" stroke-width="9"/>
  <circle class="head-bloom" cx="${C}" cy="${C - R}" r="32" fill="url(#mgBloom)"/>
  <path class="head-gem" d="M${C} ${C - R - 13} L${C + 7} ${C - R} L${C} ${C - R + 13} L${C - 7} ${C - R} Z"/>
</g>
<circle cx="${C}" cy="${C}" r="178" fill="none" stroke="rgba(200,170,110,.16)" stroke-width="1"/>
</svg>`;
}
