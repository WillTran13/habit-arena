// Run by tests/test_theme.py: the match screen's magic color and stage logic
// (static/js/art.js). Prints a JSON list of problems; [] means all good.
import { magicPalette, stageStates } from "./art.mjs";  // a copy of static/js/art.js, made by the test

const problems = [];
const VOID = "#010A13";
const COLORS = ["#3987E5", "#D95926", "#199E70", "#C98500", "#D55181", "#0CA30C", "#9085E9", "#E66767"];

function lum(hex) {
  const v = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255).map((c) => (c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4));
  return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2];
}
const contrast = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p); return (x + 0.05) / (y + 0.05); };
function hue(hex) {
  const [r, g, b] = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);
  const mx = Math.max(r, g, b), mn = Math.min(r, g, b), d = mx - mn;
  if (!d) return 0;
  const h = mx === r ? ((g - b) / d) % 6 : mx === g ? (b - r) / d + 2 : (r - g) / d + 4;
  return (h * 60 + 360) % 360;
}
const hueGap = (a, b) => { const d = Math.abs(hue(a) - hue(b)) % 360; return Math.min(d, 360 - d); };
const isHex = (s) => /^#[0-9A-F]{6}$/i.test(s);

for (const c of COLORS) {
  const p = magicPalette(c);
  for (const k of ["deep", "mid", "bright", "pale"]) if (!isHex(p[k])) problems.push(`${c}: ${k} is not a hex color (${p[k]})`);
  if (!(lum(p.deep) < lum(p.mid) && lum(p.mid) < lum(p.bright) && lum(p.bright) < lum(p.pale))) problems.push(`${c}: steps not dark to light`);
  if (contrast(p.bright, VOID) < 4.5) problems.push(`${c}: bright on void ${contrast(p.bright, VOID).toFixed(2)} < 4.5`);
  if (contrast(p.pale, VOID) < 10) problems.push(`${c}: pale on void ${contrast(p.pale, VOID).toFixed(2)} < 10`);
  if (hueGap(p.bright, c) > 25) problems.push(`${c}: bright drifted ${hueGap(p.bright, c).toFixed(0)} degrees from the Champion color`);
  if (!/^\d+, \d+, \d+$/.test(p.rgb)) problems.push(`${c}: rgb triplet is "${p.rgb}"`);
}
// The old default gold (never picked) and a missing color fall back to Hextech blue.
for (const c of ["#C8AA6E", "#c8aa6e", null, "", "nope"]) {
  if (magicPalette(c).bright !== "#0AC8B9") problems.push(`${c}: should fall back to Hextech blue`);
}

// Four stages, one per quarter. Done = filled, charge = the one filling now, lock = later.
const shape = (p) => stageStates(p).map((s) => s.state + (s.state === "charge" ? `:${s.fill.toFixed(2)}` : "")).join(" ");
const cases = [
  [0, "charge:0.00 lock lock lock"],
  [0.1, "charge:0.40 lock lock lock"],
  [0.3, "done charge:0.20 lock lock"],
  [0.5, "done done charge:0.00 lock"],
  [0.75, "done done done charge:0.00"],
  [0.99, "done done done charge:0.96"],
  [1, "done done done done"],
  [1.4, "done done done done"],
  [-1, "charge:0.00 lock lock lock"],
];
for (const [p, want] of cases) if (shape(p) !== want) problems.push(`stageStates(${p}) = "${shape(p)}", want "${want}"`);

console.log(JSON.stringify(problems));
