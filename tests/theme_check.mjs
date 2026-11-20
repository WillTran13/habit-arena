// Run by tests/test_theme.py: every season theme, after static/js/theme.js
// derives the app's colors, must stay readable. Prints JSON problems.
import { themeVars, contrast } from "./theme.mjs";  // a copy of static/js/theme.js, made by the test
import fs from "fs";
const themes = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const problems = [];
for (const [k, th] of Object.entries(themes)) {
  const v = themeVars(th);
  const checks = [
    ["gold-ink on gold", v["--gold-ink"], v["--gold"], 4.5],
    ["gold on page", v["--gold"], v["--abyss"], 3],
    ["gold-hi on page", v["--gold-hi"], v["--abyss"], 3],
    ["season accent on page", v["--accent-2"], v["--abyss"], 3],
    ["text on modal", v["--ivory"], v["--modal-bg"], 7],
    ["muted on surface", v["--slate"], v["--lacquer"], 4.5],
    ["faint on page", v["--faint"], v["--abyss"], 3],
    ["sage on page", v["--sage"], v["--abyss"], 3],
    ["amber on page", v["--amber"], v["--abyss"], 3],
  ];
  for (const [name, a, b, need] of checks) {
    const r = contrast(a, b);
    if (r < need) problems.push(`${k}: ${name} ${r.toFixed(2)} < ${need}`);
  }
}
console.log(JSON.stringify(problems));
