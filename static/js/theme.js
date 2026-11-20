// Season themes (Revision 4, chunk V1).
// A season's theme.json becomes CSS variables on <html>, plus data attributes
// for its border, texture, and light, and classes for the tower elements it keeps.
// With no campaign season, the app keeps its own look (data-season = Dawn, Zenith, Dusk).

const VARS = [
  "--abyss", "--rail", "--lacquer", "--raised", "--well", "--modal-bg", "--toast-bg", "--track", "--placeholder",
  "--gold", "--gold-hi", "--gold-lo", "--gold-ink", "--gold-rgb", "--gold-hi-rgb", "--ivory", "--ink-rgb", "--slate", "--faint",
  "--hex", "--hex-rgb", "--sage", "--sage-rgb", "--amber", "--amber-rgb", "--line", "--line-strong", "--line-soft",
  "--accent-2", "--accent-3", "--accent-raw", "--page-glow", "--scheme",
];
const ELEMENTS = ["stepped_border", "light_slits", "carved_relief", "iron_frame", "gold_rule"];

// ── Color math ──────────────────────────────────────────────────────────
function rgb(hex) {
  const h = hex.replace("#", "");
  return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16));
}
function hex([r, g, b]) {
  return "#" + [r, g, b].map((v) => Math.round(Math.max(0, Math.min(255, v))).toString(16).padStart(2, "0")).join("").toUpperCase();
}
export function mix(a, b, t) {
  const x = rgb(a), y = rgb(b);
  return hex(x.map((v, i) => v + (y[i] - v) * t));
}
function lum(c) {
  const [r, g, b] = rgb(c).map((v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
export function contrast(a, b) {
  const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p);
  return (x + 0.05) / (y + 0.05);
}
// Move a color toward the text color until it reads on the background.
function readable(color, bg, toward, need = 3) {
  let c = color;
  for (let i = 0; i < 12 && contrast(c, bg) < need; i++) c = mix(c, toward, 0.15);
  return c;
}
const trip = (c) => rgb(c).join(", ");

// ── Build the variables for one theme ───────────────────────────────────
export function themeVars(theme) {
  const c = theme.colors;
  const light = theme.mode === "light";
  const black = "#000000", white = "#FFFFFF";
  const deep = light ? mix(c.bg, c.text, 0.04) : mix(c.bg, black, 0.35);
  const primary = readable(c.primary, c.bg, c.text, 3);
  const goldHi = light ? readable(mix(primary, black, 0.2), c.bg, c.text, 4.5) : mix(primary, white, 0.4);
  const inkOnGold = contrast(mix(primary, black, 0.85), primary) >= contrast(white, primary) ? mix(primary, black, 0.85) : white;
  const hexC = light ? "#13798C" : "#74D7EA";
  const sage = light ? "#3D7650" : "#8FB89A";
  const amber = light ? "#9A5B12" : "#D9A35B";
  return {
    "--abyss": c.bg, "--rail": deep, "--lacquer": c.surface, "--raised": c.raised,
    "--well": light ? mix(c.surface, c.bg, 0.6) : mix(c.bg, c.surface, 0.3),
    "--modal-bg": light ? c.surface : mix(c.surface, c.raised, 0.3),
    "--toast-bg": c.raised, "--track": mix(c.raised, c.text, light ? 0.1 : 0.07), "--placeholder": mix(c.muted, c.bg, 0.4),
    "--gold": primary, "--gold-hi": goldHi, "--gold-lo": mix(primary, light ? white : black, 0.35), "--gold-ink": inkOnGold,
    "--gold-rgb": trip(primary), "--gold-hi-rgb": trip(goldHi),
    "--ivory": c.text, "--ink-rgb": trip(c.text), "--slate": c.muted, "--faint": mix(c.muted, c.bg, 0.22),
    "--hex": hexC, "--hex-rgb": trip(hexC), "--sage": sage, "--sage-rgb": trip(sage), "--amber": amber, "--amber-rgb": trip(amber),
    "--line": c.line, "--line-strong": `rgba(${trip(primary)}, ${light ? 0.5 : 0.4})`, "--line-soft": `rgba(${trip(c.text)}, ${light ? 0.1 : 0.07})`,
    "--accent-2": readable(c.accent, c.bg, c.text, 3), "--accent-3": readable(c.accent2, c.bg, c.text, 3), "--accent-raw": c.accent,
    "--page-glow": `rgba(${trip(c.accent2)}, ${light ? 0.16 : 0.2})`, "--scheme": light ? "light" : "dark",
  };
}

// ── Apply ───────────────────────────────────────────────────────────────
let appliedKey = null;
export function applySeasonTheme(season) {
  const root = document.documentElement;
  const key = season ? season.key : null;
  if (key === appliedKey) return;
  appliedKey = key;
  if (!season || !season.theme) {
    VARS.forEach((v) => root.style.removeProperty(v));
    ["border", "texture", "light", "mode", "campaign", "kind", "display"].forEach((a) => delete root.dataset[a]);
    ELEMENTS.forEach((e) => root.classList.remove(`tw-${e}`));
    return;
  }
  const th = season.theme;
  Object.entries(themeVars(th)).forEach(([k, v]) => root.style.setProperty(k, v));
  root.dataset.campaign = season.key;
  root.dataset.kind = season.kind || "";
  root.dataset.mode = th.mode;
  root.dataset.border = th.border;
  root.dataset.texture = th.texture;
  root.dataset.light = th.light;
  root.dataset.display = (th.type && th.type.display) || "classical-serif";
  ELEMENTS.forEach((e) => root.classList.toggle(`tw-${e}`, (th.tower_elements || []).includes(e)));
  const meta = document.querySelector('meta[name="theme-color"]');
  if (meta) meta.setAttribute("content", th.colors.bg);
}
