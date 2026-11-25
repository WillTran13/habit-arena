// Checks static/js/campaign.js: which season-opening pages play, and when.
// Usage: node campaign_check.mjs <dir with campaign.mjs>
const store = {};
globalThis.localStorage = {
  getItem: (k) => (k in store ? store[k] : null),
  setItem: (k, v) => { store[k] = String(v); },
};
const { revealPages, revealDue, seen, emblem, roman } = await import(`${process.argv[2]}/campaign.mjs`);
const fails = [];
const ok = (cond, msg) => { if (!cond) fails.push(msg); };

const s1 = { key: "2027-S1", kind: "rite", saga: 1, epilogue: { title: "E", lines: ["a"] } };
const s2 = { key: "2027-S2", kind: "voyage", saga: 1 };
const before = { available: true, current: null, past: [] };
const first = { available: true, current: { ...s1 }, past: [] };
const second = { available: true, current: s2, past: [s1] };

ok(revealPages(before).length === 0, "nothing plays before the first season");
ok(!revealDue({ current: null, ended: null }), "not due before the first season");
ok(revealDue({ current: { key: "2027-S1" } }), "due on the first visit of a season");
let pages = revealPages(first);
ok(pages.length === 1 && pages[0].kind === "open", "first season: opening only");
seen.setReveal("2027-S1");
ok(!revealDue({ current: { key: "2027-S1" } }), "not due again once seen");
ok(revealPages(first).length === 0, "no pages once seen");
ok(revealPages(first, { replay: true }).length === 1, "replay always plays the opening");
pages = revealPages(second);
ok(pages.length === 2 && pages[0].kind === "epilogue" && pages[1].kind === "open", "new season: ending, then opening");
ok(revealPages(second, { replay: true }).length === 1, "replay skips the old ending");
seen.setEpilogue("2027-S1"); seen.setReveal("2027-S2");
ok(revealPages(second).length === 0, "both seen: nothing plays");
// A season that opened while its ending was skipped: the ending does not come back later.
ok(!revealDue({ current: { key: "2027-S2" }, ended: { key: "2027-S1" } }), "seen season is not due");
seen.markRead("2027-S1", 2);
ok(seen.isRead("2027-S1", 2) && !seen.isRead("2027-S1", 3), "chapter read marks");
ok(roman(4) === "IV" && roman(10) === "X", "roman numerals");
for (const kind of ["rite", "voyage", "bloom"]) {
  const svg = emblem(kind, { size: 60, tier: 3 });
  ok(svg.startsWith("<svg") && svg.includes(">III<"), `emblem ${kind} draws with its tier`);
}
console.log(JSON.stringify(fails));
