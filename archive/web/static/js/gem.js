// The Ember: the reward currency's mark (Revision 5).
// A cut flame-crystal. Two versions, as game currency icons do:
//   small (under 28px): silhouette, two facet tones, a dark rim, one highlight.
//   large: five facets, a bright core, facet lines, a gold claw setting, and a glint.
// Colors are fixed, not themed, so the currency reads the same in every season.
// Light comes from the top left everywhere, like the rest of the app's art.

let defsReady = false;

// Shared gradients and the flame clip, added to the page once.
export function ensureGemDefs() {
  if (defsReady || typeof document === "undefined") return;
  defsReady = true;
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("width", "0");
  svg.setAttribute("height", "0");
  svg.setAttribute("aria-hidden", "true");
  svg.style.position = "absolute";
  svg.innerHTML = `<defs>
    <clipPath id="gem-clip" clipPathUnits="userSpaceOnUse"><path d="${FLAME}"/></clipPath>
    <linearGradient id="gem-deep" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#e2541a"/><stop offset="1" stop-color="#8f2108"/></linearGradient>
    <linearGradient id="gem-warm" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ffb02e"/><stop offset="1" stop-color="#f0620f"/></linearGradient>
    <linearGradient id="gem-top-l" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ffd166"/><stop offset="1" stop-color="#f28a12"/></linearGradient>
    <linearGradient id="gem-top-r" x1="1" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe9a8"/><stop offset="1" stop-color="#ffb627"/></linearGradient>
    <radialGradient id="gem-core" cx=".5" cy=".62" r=".55"><stop offset="0" stop-color="#fffbea"/><stop offset=".45" stop-color="#ffe17a"/><stop offset="1" stop-color="#ffb02e" stop-opacity="0"/></radialGradient>
    <linearGradient id="gem-gold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fbe7a1"/><stop offset=".45" stop-color="#d9a441"/><stop offset="1" stop-color="#7d5216"/></linearGradient>
    <linearGradient id="gem-glint" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset=".5" stop-color="#fff" stop-opacity=".85"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
    <radialGradient id="gem-halo" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#ffb02e" stop-opacity=".55"/><stop offset="1" stop-color="#ff5a1f" stop-opacity="0"/></radialGradient>
  </defs>`;
  document.body.prepend(svg);
}

// A flame with a second tongue on the left; tip leans right. 64 x 64 box.
const FLAME = "M33.5 3 C35.5 11 42.5 15.5 46.5 23.5 C50.5 31.5 50 41.5 45 49 C41 55.5 36.5 58.5 32 58.5 C27 58.5 21.5 55.5 18.5 50 C14.5 43 14.5 34 18.5 27 C20.5 31 23 33 26 34 C24 26 26.5 16 33.5 3 Z";
const CORE = "M32 30 C35 36 39.5 40 39.5 46 C39.5 51.5 36 54.5 32 54.5 C28 54.5 24.5 51.5 24.5 46 C24.5 41 28.5 37 32 30 Z";

function smallGem() {
  return `<g clip-path="url(#gem-clip)">
      <rect x="0" y="0" width="64" height="64" fill="url(#gem-warm)"/>
      <path d="M0 0 H32 V64 H0 Z" fill="url(#gem-deep)" opacity=".85"/>
      <path d="${CORE}" fill="url(#gem-core)"/>
    </g>
    <path d="${FLAME}" fill="none" stroke="#7a1f0a" stroke-width="3" stroke-linejoin="round"/>
    <path d="M27.5 17 C25.5 22 24.5 26 25.5 30" fill="none" stroke="#fff8e1" stroke-width="3.2" stroke-linecap="round" opacity=".9"/>`;
}

function largeGem(glint) {
  return `<g clip-path="url(#gem-clip)">
      <path d="M33.5 0 L13 22 L32 37 Z" fill="url(#gem-top-l)"/>
      <path d="M33.5 0 L53 22 L32 37 Z" fill="url(#gem-top-r)"/>
      <path d="M13 22 L13 62 L32 62 L32 37 Z" fill="url(#gem-deep)"/>
      <path d="M53 22 L53 62 L32 62 L32 37 Z" fill="url(#gem-warm)"/>
      <path d="${CORE}" fill="url(#gem-core)"/>
      <path d="M32 37 L33.5 0 M32 37 L13 22 M32 37 L53 22 M32 37 V62" stroke="#fff3cf" stroke-width=".7" opacity=".45"/>
      <path d="M20 46 L26 52 M44 44 L39 51" stroke="#ffe7a3" stroke-width=".6" opacity=".35"/>
      ${glint ? `<rect class="egem-glint" x="-30" y="-6" width="18" height="76" fill="url(#gem-glint)" transform="rotate(22 32 32)"/>` : ""}
    </g>
    <path d="${FLAME}" fill="none" stroke="#6e1c08" stroke-width="1.8" stroke-linejoin="round"/>
    <path d="${FLAME}" fill="none" stroke="#ffcf7a" stroke-width=".6" stroke-linejoin="round" opacity=".55" transform="translate(32 31) scale(.94) translate(-32 -31)"/>
    <path d="M29 12.5 C25.2 18.5 23.6 25 24.6 31.5 C25.6 25.5 26.9 19.5 29 12.5 Z" fill="#fffdf3" opacity=".95"/>
    <path d="M37.5 41 C38.6 44 38.4 47 37 49.5" fill="none" stroke="#fff6d8" stroke-width=".9" stroke-linecap="round" opacity=".55"/>`;
}

// The gold claw that holds the large gem: a cup and two prongs.
const SETTING = `<g class="egem-setting">
    <path d="M19.8 47.2 C21.5 57.5 42.5 57.5 44.2 47.2 L41 50.6 C37 54.8 27 54.8 23 50.6 Z" fill="url(#gem-gold)" stroke="#5c3a0c" stroke-width=".9" stroke-linejoin="round"/>
    <path d="M21.6 50 C17.6 46 16.4 40.5 17.8 35.6 C19.4 40 21.2 43.6 24 46.6 Z" fill="url(#gem-gold)" stroke="#5c3a0c" stroke-width=".8" stroke-linejoin="round"/>
    <path d="M42.4 50 C46.4 46 47.6 40.5 46.2 35.6 C44.6 40 42.8 43.6 40 46.6 Z" fill="url(#gem-gold)" stroke="#5c3a0c" stroke-width=".8" stroke-linejoin="round"/>
    <path d="M24.5 53.6 C29 55.6 35 55.6 39.5 53.6" fill="none" stroke="#fff3c4" stroke-width=".7" opacity=".7"/>
    <circle cx="32" cy="57.8" r="1.7" fill="#fff1c4" stroke="#7d5216" stroke-width=".6"/>
  </g>`;

/**
 * The Ember gem as an inline SVG string.
 * size: pixels. detail: "auto" picks small under 28px. setting: gold claw (large only).
 * glint: a light sweep that plays now and then (large only). halo: soft glow behind.
 */
const STAR = (x, y, r) => `<path d="M${x} ${y - r} C${x + r * .18} ${y - r * .18} ${x + r * .18} ${y - r * .18} ${x + r} ${y} C${x + r * .18} ${y + r * .18} ${x + r * .18} ${y + r * .18} ${x} ${y + r} C${x - r * .18} ${y + r * .18} ${x - r * .18} ${y + r * .18} ${x - r} ${y} C${x - r * .18} ${y - r * .18} ${x - r * .18} ${y - r * .18} ${x} ${y - r} Z" fill="#fffbe8"/>`;

export function emberGem(size = 16, { detail = "auto", setting = false, glint = false, halo = false, sparkle = false, cls = "", label = "" } = {}) {
  ensureGemDefs();
  const large = detail === "large" || (detail === "auto" && size >= 28);
  const body = large ? largeGem(glint) : smallGem();
  const flameBox = large && setting ? `<g transform="translate(32 3) scale(.86) translate(-32 -3)">${body}</g>${SETTING}` : body;
  const glow = halo ? `<circle cx="32" cy="36" r="31" fill="url(#gem-halo)"/>` : "";
  const stars = large && sparkle ? `<g class="egem-stars"><g class="gs1">${STAR(47, 13, 4.2)}</g><g class="gs2">${STAR(14, 30, 2.6)}</g></g>` : "";
  const a11y = label ? `role="img" aria-label="${label}"` : `aria-hidden="true"`;
  return `<svg class="egem ${large ? "egem-lg" : "egem-sm"} ${cls}" width="${size}" height="${size}" viewBox="0 0 64 64" ${a11y}>${glow}${flameBox}${stars}</svg>`;
}
