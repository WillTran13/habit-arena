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

// The match dial (polished November 21, 2026): 60 ticks that light up as time passes,
// a gold arc that sweeps smoothly (drawn every frame in overlays.js, so it is right
// even after the Mac sleeps), a glowing head with a short trail, the win mark where
// the match starts to count, and a hextech core that breathes.
export function dial(progress, { ring = "deco", winAt = null } = {}) {
  const r = 168;
  const p = Math.max(0, Math.min(1, progress));
  const lit = Math.floor(p * 60);
  let ticks = "";
  for (let i = 0; i < 60; i++) {
    const a = (i / 60) * Math.PI * 2;
    const big = i % 5 === 0;
    const r1 = big ? 182 : 187, r2 = 194;
    const x1 = 200 + Math.sin(a) * r1, y1 = 200 - Math.cos(a) * r1, x2 = 200 + Math.sin(a) * r2, y2 = 200 - Math.cos(a) * r2;
    ticks += `<line class="tk${big ? " big" : ""}${i < lit ? " on" : ""}" x1="${x1.toFixed(1)}" y1="${y1.toFixed(1)}" x2="${x2.toFixed(1)}" y2="${y2.toFixed(1)}"/>`;
  }
  let win = "";
  if (winAt != null && winAt > 0 && winAt < 1) {
    const a = winAt * 360;
    win = `<g class="win-mark${p >= winAt ? " won" : ""}" transform="rotate(${a.toFixed(2)} 200 200)"><path d="M200 22 L206 32 L200 42 L194 32 Z"/></g>`;
  }
  const sun = ring === "sunburst" ? rays(24).replace('class="arena-rays"', 'class="dial-sun"') : "";
  return `<svg viewBox="0 0 400 400" aria-hidden="true">
<defs>
  <linearGradient id="dialGold" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#F3E1B0"/><stop offset=".5" stop-color="#C8AA6E"/><stop offset="1" stop-color="#9C7A42"/></linearGradient>
  <linearGradient id="dialTrail" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#F3E1B0" stop-opacity="0"/><stop offset="1" stop-color="#FFF4D6" stop-opacity=".95"/></linearGradient>
  <radialGradient id="dialCore"><stop offset="0" stop-color="rgba(116,215,234,.18)"/><stop offset=".6" stop-color="rgba(116,215,234,.05)"/><stop offset="1" stop-color="rgba(116,215,234,0)"/></radialGradient>
  <radialGradient id="dialHeadGlow"><stop offset="0" stop-color="#FFF4D6" stop-opacity=".9"/><stop offset=".35" stop-color="#F0D9A0" stop-opacity=".45"/><stop offset="1" stop-color="#C8AA6E" stop-opacity="0"/></radialGradient>
</defs>
${sun}
<circle class="dial-core" cx="200" cy="200" r="150" fill="url(#dialCore)"/>
<g class="dial-ticks">${ticks}</g>
<circle cx="200" cy="200" r="${r}" fill="none" stroke="rgba(236,230,216,.07)" stroke-width="6"/>
<circle class="dial-arc-glow" id="dialGlow" cx="200" cy="200" r="${r}" fill="none" stroke="#C8AA6E" stroke-width="10" pathLength="1"
  stroke-dasharray="1" stroke-dashoffset="${(1 - p).toFixed(4)}" transform="rotate(-90 200 200)"/>
<circle id="dialArc" cx="200" cy="200" r="${r}" fill="none" stroke="url(#dialGold)" stroke-width="6" stroke-linecap="round" pathLength="1"
  stroke-dasharray="1" stroke-dashoffset="${(1 - p).toFixed(4)}" transform="rotate(-90 200 200)"/>
${win}
<g class="dial-head" id="dialHead" transform="rotate(${(p * 360).toFixed(2)} 200 200)"${p <= 0 ? ' opacity="0"' : ""}>
  <path d="M152 39 A168 168 0 0 1 200 32" fill="none" stroke="url(#dialTrail)" stroke-width="6" stroke-linecap="round"/>
  <circle cx="200" cy="32" r="16" fill="url(#dialHeadGlow)"/>
  <circle cx="200" cy="32" r="4.2" fill="#FFF8E6"/>
</g>
<circle cx="200" cy="200" r="148" fill="none" stroke="rgba(200,170,110,.18)" stroke-width="1"/>
<path d="M200 44 L206 54 L200 64 L194 54 Z" fill="#C8AA6E"/>
</svg>`;
}
export function dialCircumference() { return 2 * Math.PI * 168; }
