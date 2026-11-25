// World project art (Revision 5, E2): one line drawing per project, in a frame
// whose shape tells the size (round = small, arched = medium, pointed arch = large).
// While you fund a project, warm light rises through the drawing from the bottom.
// When it is built, the frame turns gold and the Ember sits at its crown.
// Drawings are 48 x 48, strokes only, so the "plan" state can use dashed lines.
import { emberGem } from "./gem.js";

const c = (x, y, r) => `M${x - r} ${y}a${r} ${r} 0 1 0 ${2 * r} 0a${r} ${r} 0 1 0 ${-2 * r} 0`;
const waves = (y, x0 = 4, x1 = 44, w = 8) => {
  let d = `M${x0} ${y}`;
  for (let x = x0; x < x1; x += w) d += `q${w / 4} -2 ${w / 2} 0t${w / 2} 0`;
  return d;
};

export const MOTIFS = {
  lamp: ["M8 30Q8 40 22 40Q36 40 38 30Z", "M38 30L44 27", "M8 32Q2 32 4 26Q6 22 10 26", "M44 24C41 20 42 15 45 11C47 16 48 20 44 24Z", "M16 40L18 44H28L30 40"],
  anvil: ["M8 22H34Q40 22 42 18V24Q38 28 32 28H27L29 34H34V38H14V34H19L21 28H14Q8 28 8 22Z", "M30 12l2 4M36 9v5M42 12l-2 4", "M4 42H44"],
  bell: ["M24 11V6M20 6H28", "M12 34C14 30 15 26 15 21C15 15 19 11 24 11C29 11 33 15 33 21C33 26 34 30 36 34Z", "M10 34H38", c(24, 38, 2.5), "M18 22H30"],
  cairn: ["M6 42H42", "M12 37a12 4 0 1 0 24 0a12 4 0 1 0 -24 0", "M15 29.5a9 3.5 0 1 0 18 0a9 3.5 0 1 0 -18 0", "M17.5 22.5a6.5 3 0 1 0 13 0a6.5 3 0 1 0 -13 0", "M20 16.5a4 2.5 0 1 0 8 0a4 2.5 0 1 0 -8 0", "M24 14V8M24 8l3 2"],
  well: ["M12 26V38Q24 43 36 38V26", "M12 26a12 4 0 1 0 24 0a12 4 0 1 0 -24 0", "M14 26V12M34 26V12", "M10 13L24 6L38 13", "M24 12V19", "M21 19H27V24H21Z"],
  arcade: ["M4 18L24 10L44 18", "M4 18H44", "M8 18V40M18 18V40M30 18V40M40 18V40", "M4 40H44", "M8 26Q13 22 18 26M30 26Q35 22 40 26", c(40, 5, 2.5)],
  lantern: ["M17 16H31Q35 25 31 34H17Q13 25 17 16Z", "M20 12H28L31 16M17 16L20 12", "M20 34V37H28V34", "M24 16V34", "M24 22C22 25 23 28 24 29C25 28 26 25 24 22Z", waves(42)],
  boat: ["M6 30H42L36 38H12Z", "M24 30V8", "M24 10L37 26H24", "M24 13L14 26H24", waves(43)],
  bridge: ["M4 22Q24 14 44 22", "M10 34Q24 18 38 34", "M4 22V40M44 22V40", "M12 15Q24 8 36 15", "M12 19V15M24 16V12M36 19V15", waves(42)],
  beacon: ["M4 42L14 26L22 30L28 22H40L44 42", "M29 16H39L37 21H31Z", "M34 14C31 10 32 6 34 3C36 6 37 10 34 14Z", "M42 8L45 6M26 8L23 6"],
  loom: ["M8 8V40M40 8V40", "M6 8H42M6 40H42", "M14 10V34M20 10V34M26 10V34M32 10V34", "M8 34H40", "M14 22H34", "M18 28L24 24L30 28"],
  pier: ["M4 24H44M4 28H44", "M10 28V42M20 28V42M30 28V42M40 28V42", "M8 24V18M8 18H12V24", c(38, 14, 3), waves(42, 4, 44, 10)],
  drum: ["M11 14a13 4 0 1 0 26 0a13 4 0 1 0 -26 0", "M11 14V34M37 14V34", "M11 34Q24 40 37 34", "M11 18L17 32L23 18L29 32L35 18", "M36 8L44 2M12 8L4 2"],
  coral: ["M24 42V26", "M24 30L16 20V12M16 20L10 16", "M24 26L32 16V8M32 16L38 12", "M24 34L30 30", "M12 42Q24 36 36 42", "M38 26q3 -2 6 0q-3 2 -6 0z"],
  stilthouse: ["M12 22L24 12L36 22", "M14 21V30H34V21", "M22 30V24H26V30", "M15 30V42M21 30V42M27 30V42M33 30V42", waves(38, 4, 44, 10)],
  stall: ["M6 16L12 8H36L42 16Z", "M6 16Q9 19 12 16Q15 19 18 16Q21 19 24 16Q27 19 30 16Q33 19 36 16Q39 19 42 16", "M10 16V30M38 16V30", "M8 30H40V40H8Z", "M20 26C18 24 22 22 20 20M28 26C26 24 30 22 28 20"],
  sign: ["M24 30V44", "M12 8H36Q38 8 38 10V28Q38 30 36 30H12Q10 30 10 28V10Q10 8 12 8Z", "M24 12L29 19L24 26L19 19Z", "M6 12L3 10M42 12L45 10M6 26L3 28M42 26L45 28", "M18 44H30"],
  stairs: ["M4 42H12V35H20V28H28V21H36V14H44", "M8 30L36 6", "M12 34V27M20 27V20M28 20V13", "M40 14V8M38 8H42"],
  logs: [c(14, 36, 6), c(26, 36, 6), c(38, 36, 6), c(20, 25.5, 6), c(32, 25.5, 6), c(26, 15, 6), c(14, 36, 1.5), c(26, 36, 1.5), c(38, 36, 1.5), c(20, 25.5, 1.5), c(32, 25.5, 1.5), c(26, 15, 1.5)],
  sled: ["M4 36H38Q44 36 44 30", "M10 28H36", "M12 28V36M24 28V36M34 28V36", "M36 28V18H40", "M6 42h2M14 44h2M30 43h2"],
  hall: ["M6 24L24 8L42 24", "M10 22V40H38V22", "M21 40V31Q24 28 27 31V40", "M20 6L28 14M28 6L20 14", "M13 28h4v4h-4zM31 28h4v4h-4z", "M4 42H44"],
  trough: ["M8 26H40L36 38H12Z", "M10 30H38", "M14 38V42M34 38V42", "M24 11C22 14 22 17 24 18C26 17 26 14 24 11Z", "M4 42H44"],
  tower: ["M18 42V16H30V42", "M16 16H32L24 5Z", "M22 28V23Q24 20 26 23V28", c(24, 26, 1.2), "M12 42H36", "M20 34H28"],
  table: ["M4 28H44", "M8 28V40M40 28V40", "M6 35H18M30 35H42", "M24 4C14 4 11 11 15 15C12 20 20 22 24 19C28 22 36 20 33 15C37 11 34 4 24 4Z", "M24 19V24", c(14, 26, 1.5), c(24, 26, 1.5), c(34, 26, 1.5)],
  oven: ["M8 40Q8 14 24 14Q40 14 40 40Z", "M18 40V33Q24 27 30 33V40", "M31 17V9H35V21", "M33 7C31 5 35 3 33 1", "M4 40H44", "M14 24Q24 18 34 24"],
  windmill: ["M18 42L20 18H28L30 42Z", "M18 18L24 12L30 18", c(24, 15, 2), "M24 15L11 4M24 15L37 4M24 15L11 26M24 15L37 26", "M13 6l3 3M35 6l-3 3", "M22 42V36H26V42", "M2 44Q14 38 24 44T46 44"],
  book: ["M24 14C18 10 10 10 6 12V38C10 36 18 36 24 40C30 36 38 36 42 38V12C38 10 30 10 24 14Z", "M24 14V40", "M10 19H20M10 24H20M10 29H18M28 19H38M28 24H38M28 29H36", c(40, 5, 1.5), c(44, 2, 1)],
  dome: ["M6 38Q6 12 24 12Q42 12 42 38Z", "M12 31H36M15 24H33", "M18 31V24M30 31V24", "M2 38H46", c(41, 8, 1.6), c(44, 3, 1), "M4 8q3 -2 6 0q-3 2 -6 0zM10 8l2 -1.5v3z"],
  bench: ["M6 30H42", "M8 22H40M8 18H40", "M10 18V40M38 18V40", "M10 30V40", "M34 8q-4 -4 -6 0q2 3 6 0q4 -4 6 0q-2 3 -6 0z", "M4 42q2 -4 5 -2q-1 3 -5 2z"],
  house: ["M8 22L24 8L40 22", "M12 20V40H36V20", "M21 40V30H27V40", "M15 25h4v4h-4zM29 25h4v4h-4z", "M31 13V7H35V17", "M4 40H44"],
  kite: ["M24 4L36 16L24 32L12 16Z", "M24 4V32M12 16H36", "M24 32Q20 36 24 39T24 46", "M21 37l3 1l-3 1zM27 42l-3 1l3 1z"],
  tent: ["M8 40V28H40V40", "M8 28Q24 10 40 28", "M21 40V31H27V40", "M21 15H27", "M24 15V8L30 10L24 12", "M8 34L12 30L16 34M32 34L36 30L40 34"],
  starmap: ["M6 6H42V42H6Z", "M8 8L40 40M40 8L8 40", "M24 6V42M6 24H42", c(24, 24, 2.5), c(14, 14, 2), c(34, 34, 2), c(34, 14, 2), c(14, 34, 2)],
  lighthouse: ["M18 42L21 14H27L30 42Z", "M19.5 32H28.5M20.5 23H27.5", "M20 14V9H28V14", "M19 9L24 5L29 9", "M28 11L44 6M28 12L44 16", "M4 44H44", "M10 44Q16 39 22 44"],
  wall: ["M4 22H44V40H4Z", "M4 28H44M4 34H44", "M14 22V28M28 22V28M40 22V28M8 28V34M22 28V34M36 28V34M14 34V40M30 34V40", "M6 16Q10 8 16 14Q20 6 26 12", "M30 14q2 -3 4 0M36 10q2 -3 4 0"],
  mask: ["M8 14Q24 6 40 14Q40 30 24 38Q8 30 8 14Z", "M14 20Q17 17 20 20Q17 23 14 20Z", "M28 20Q31 17 34 20Q31 23 28 20Z", "M10 12Q6 6 2 8M38 12Q42 6 46 8", "M20 30Q24 32 28 30", "M36 32L44 44"],
  cup: ["M8 22H36Q36 38 22 38Q8 38 8 22Z", "M6 41.5a16 2.5 0 1 0 32 0a16 2.5 0 1 0 -32 0", "M36 26Q44 26 42 32Q40 35 35 33", "M16 16C14 13 18 11 16 8M24 16C22 13 26 11 24 8", "M14 28Q22 31 30 28"],
  pavilion: ["M4 18Q14 16 24 8Q34 16 44 18", "M8 20H40", "M10 20V36M38 20V36", "M4 36H44", "M12 40H36", "M41 3a4 4 0 1 0 2 7a3 3 0 1 1 -2 -7z", "M20 26H28V36H20Z"],
  fountain: ["M6 34a18 4 0 1 0 36 0a18 4 0 1 0 -36 0", "M6 34V40Q24 46 42 40V34", "M22 34V18M26 34V18", "M14 18Q24 24 34 18Z", "M24 18C24 10 18 8 16 14M24 18C24 10 30 8 32 14", "M24 36l1.5 2l-1.5 2l-1.5 -2z"],
  tree: ["M24 42V28", "M24 32L18 26M24 30L30 24", "M24 6C14 6 8 14 12 22C8 28 16 32 24 28C32 32 40 28 36 22C40 14 34 6 24 6Z", c(18, 16, 2), c(30, 14, 2), c(26, 22, 2), "M14 42H34"],
  gate: ["M4 40V24H14M34 24H44V40", "M14 40V22Q24 8 34 22V40", "M24 40V32", c(24, 28, 4), "M2 40H46", "M6 24V20M10 24V20M38 24V20M42 24V20"],
  charm: ["M4 8Q24 16 44 8", "M14 11V14M24 12V16M34 11V14", "M11 14H17V28H11Z", "M21 16H27V34H21Z", "M31 14H37V28H31Z", "M13 18H15M13 22H15M23 21H25M23 26H25M33 18H35M33 22H35"],
  shrine: ["M4 18Q24 12 44 18L40 22H8Z", "M12 12Q24 6 36 12", "M18 12V15M30 12V15", "M12 22V40M36 22V40", "M18 40V28H30V40", "M8 40H40", "M6 44H42", "M40 30q2 -2 4 0q-2 2 -4 0z"],
};

// Frames by size, in a 160 x 120 box centered on (80, 62).
const FRAMES = {
  small: { outer: "M80 14a48 48 0 1 0 0.01 0Z", inner: "M80 20a42 42 0 1 0 0.01 0Z", top: 14,
    ticks: "M80 8l3 4l-3 4l-3 -4zM80 108l3 4l-3 4l-3 -4zM26 62l4 -3l4 3l-4 3zM126 62l4 -3l4 3l-4 3z" },
  medium: { outer: "M42 112V50A38 38 0 0 1 118 50V112Z", inner: "M48 106V50A32 32 0 0 1 112 50V106Z", top: 12,
    ticks: "M36 112H124M80 6l3 4l-3 4l-3 -4z" },
  large: { outer: "M38 114V54Q38 22 80 6Q122 22 122 54V114Z", inner: "M44 108V54Q44 28 80 13Q116 28 116 54V108Z", top: 6,
    ticks: "M30 114H130M32 114V58M128 114V58M30 58H34M126 58H130" },
};

/**
 * The art for one project. p: {id, art, size, pct, done}. from: the pct shown last time (for the rise).
 */
export function projectArt(p, { from = null } = {}) {
  const f = FRAMES[p.size] || FRAMES.small;
  const lines = (MOTIFS[p.art] || MOTIFS.lamp).map((d) => `<path d="${d}"/>`).join("");
  // Bigger frames hold a bigger drawing, standing on the frame's floor.
  const k = { small: 1.6, medium: 1.56, large: 1.62 }[p.size] || 1.6;
  const top = p.size === "small" ? 26 : 104 - 48 * k;
  const motif = `<g transform="translate(${80 - 24 * k} ${top}) scale(${k})">${lines}</g>`;
  const pct = Math.max(0, Math.min(100, p.pct || 0));
  const rising = from !== null && from !== pct;
  const id = `pjc-${p.id}`;
  // Light fills from the bottom of the box (120) up to the drawing's top at 100%.
  const bottom = top + 48 * k, span = bottom - top;
  const scale = (n) => (n <= 0 ? 0 : (120 - bottom + span * Math.min(100, n) / 100) / 96);
  const edgeY = (n) => `${bottom - span * Math.min(100, n) / 100}px`;
  const prev = from ?? pct;
  const fill = `<clipPath id="${id}"><rect class="pj-fill${rising ? " rising" : ""}" x="0" y="24" width="160" height="96"
      style="--from:${scale(prev)};--to:${scale(pct)}"/></clipPath>`;
  const crown = p.done ? `<svg x="68" y="${f.top - 16}" width="24" height="24" viewBox="0 0 64 64">${emberGem(24, { detail: "large" }).replace(/^<svg[^>]*>|<\/svg>$/g, "")}</svg>` : "";
  const edge = !p.done && pct > 0 ? `<line class="pj-edge${rising ? " rising" : ""}" x1="36" x2="124" y1="0" y2="0" style="--ey-from:${edgeY(prev)};--ey-to:${edgeY(pct)}"/>` : "";
  return `<svg class="pj-art pj-${p.size}${p.done ? " done" : ""}" viewBox="0 0 160 120" aria-hidden="true">
    <defs>${fill}<clipPath id="pjf-${p.id}"><path d="${f.inner}"/></clipPath>
      <linearGradient id="pjw-${p.id}" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#ffb02e" stop-opacity=".34"/><stop offset="1" stop-color="#ffb02e" stop-opacity="0"/></linearGradient></defs>
    <path class="pj-back" d="${f.inner}"/>
    <path class="pj-ticks" d="${f.ticks}"/>
    <path class="pj-frame" d="${f.outer}"/>
    <path class="pj-frame-in" d="${f.inner}"/>
    <g class="pj-plan">${motif}</g>
    ${pct > 0 && !p.done ? `<g clip-path="url(#pjf-${p.id})"><rect class="pj-wash" x="0" y="0" width="160" height="120" fill="url(#pjw-${p.id})" clip-path="url(#${id})"/>${edge}</g>` : ""}
    <g class="pj-lit" clip-path="url(#${id})">${motif}</g>
    ${p.done ? `<g class="pj-twinkle"><path d="M120 30l1.2 3.8 3.8 1.2-3.8 1.2-1.2 3.8-1.2-3.8-3.8-1.2 3.8-1.2z"/><path d="M42 84l.9 2.6 2.6.9-2.6.9-.9 2.6-.9-2.6-2.6-.9 2.6-.9z"/></g>` : ""}
    ${crown}
  </svg>`;
}

export const ART_KEYS = Object.keys(MOTIFS);
