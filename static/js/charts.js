// Charts: thin bars, 2px lines, a sequential gold heatmap.
// Each chart renders as a placeholder first; mountCharts() draws it at the
// real container width, so text stays 11px at any size.
import { esc, $$, t, raw } from "./core.js";

const SPECS = new Map();
let seq = 0;
// Colors come from the season theme (CSS variables), so charts follow every look.
const GOLD = "var(--gold)";
const GILT = "var(--gold-hi)";
const INK = "var(--slate)";     // axis text
const GRID = "rgba(236, 230, 216, .07)";
// Sequential ramp for magnitude on a dark surface: more = lighter gold.
export const HEAT_RAMP = ["var(--track)", "color-mix(in srgb, var(--gold) 28%, var(--track))", "color-mix(in srgb, var(--gold) 52%, var(--track))", "color-mix(in srgb, var(--gold) 78%, var(--track))", "var(--gold-hi)"];

function placeholder(kind, spec, height) {
  const id = `ch${++seq}`;
  SPECS.set(id, { kind, spec, height });
  return raw(`<div class="chart" data-chart="${id}" style="height:${height}px"></div>`);
}

// morph.js asks this before it replaces a chart box: when the new render asks for
// the same chart, the drawn one stays (no flash) and the new placeholder is dropped.
export function keepChart(el, newId) {
  const next = SPECS.get(newId);
  if (!el._chart || !next) return false;
  if (JSON.stringify(el._chart) !== JSON.stringify(next)) return false;
  SPECS.delete(newId);
  el.dataset.chart = newId;
  return true;
}

export function mountCharts(root = document) {
  $$(".chart[data-chart]", root).forEach((el) => {
    const id = el.dataset.chart;
    const entry = el._chart || SPECS.get(id);
    if (!entry) return;
    el._chart = entry;
    SPECS.delete(id);
    const width = Math.max(240, Math.floor(el.clientWidth || 600));
    if (el._w === width && el.firstChild) return;
    el._w = width;
    el.innerHTML = DRAW[entry.kind](entry.spec, width, entry.height);
  });
}

let resizeTimer = null;
window.addEventListener("resize", () => {
  clearTimeout(resizeTimer);
  resizeTimer = setTimeout(() => mountCharts(), 120);
});

// ── Scales ───────────────────────────────────────────────────────────────
// Round axis steps (1, 2, 2.5, 5 × 10^k) with at most 4 gridlines above zero.
function niceScale(dataMax, maxTicks = 4) {
  const v = Math.max(dataMax, 1e-9);
  const raw = v / maxTicks;
  const exp = Math.pow(10, Math.floor(Math.log10(raw)));
  const step = [1, 2, 2.5, 5, 10].map((f) => f * exp).find((st) => st >= raw) || 10 * exp;
  const max = Math.max(step, Math.ceil(v / step - 1e-9) * step);
  const ticks = [];
  for (let x = 0; x <= max + step / 2; x += step) ticks.push(+x.toFixed(6));
  return { max, ticks };
}
function niceMax(v) { return niceScale(v).max; }
function ticks(max) { return niceScale(max).ticks; }
// Label every step-th x position, never crowding the last label.
function labelIndexes(n, step) {
  const out = new Set([n - 1]);
  for (let i = 0; i < n - 1; i += step) if (n - 1 - i >= Math.max(1, step * 0.75)) out.add(i);
  return out;
}
function fmtNum(v) {
  if (Math.abs(v) >= 1000) return `${+(v / 1000).toFixed(1)}k`;
  return Number.isInteger(v) ? String(v) : v.toFixed(1);
}
// A bar with a 4px rounded data end, anchored square on the baseline.
function barPath(x, y, w, h, r = 4) {
  if (h <= 0) return "";
  const rr = Math.min(r, w / 2, h);
  return `M${x},${y + h}V${y + rr}Q${x},${y} ${x + rr},${y}H${x + w - rr}Q${x + w},${y} ${x + w},${y + rr}V${y + h}Z`;
}

// ── Bars ────────────────────────────────────────────────────────────────
// data: [{ label, value, highlight, tip }]
export function bars(data, opts = {}) {
  return placeholder("bars", { data, ...opts }, opts.height || 170);
}
function drawBars(spec, W, H) {
  const { data, unit = "", reference = null } = spec;
  const m = { l: 36, r: 10, t: 12, b: 24 };
  const iw = W - m.l - m.r, ih = H - m.t - m.b;
  const maxV = niceMax(Math.max(reference ? reference.value : 0, ...data.map((d) => d.value || 0)));
  const ys = (v) => m.t + ih - (v / maxV) * ih;
  const band = iw / Math.max(1, data.length);
  const bw = Math.max(3, Math.min(24, band * 0.62));
  const step = Math.max(1, Math.ceil(data.length / Math.max(2, Math.floor(iw / 48))));
  const shown = data.some((d) => d.label === "") ? null : labelIndexes(data.length, step);
  let out = `<svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(spec.label || "")}">`;
  for (const tv of ticks(maxV)) {
    const y = ys(tv);
    out += `<line class="grid" x1="${m.l}" x2="${W - m.r}" y1="${y}" y2="${y}"/>`;
    out += `<text x="${m.l - 8}" y="${y + 3.5}" text-anchor="end">${fmtNum(tv)}</text>`;
  }
  out += `<line class="axis" x1="${m.l}" x2="${W - m.r}" y1="${m.t + ih}" y2="${m.t + ih}"/>`;
  if (reference) {
    const y = ys(reference.value);
    out += `<line x1="${m.l}" x2="${W - m.r}" y1="${y}" y2="${y}" style="stroke:${INK}" stroke-dasharray="3 4" stroke-width="1"/>`;
    out += `<text x="${W - m.r}" y="${y - 6}" text-anchor="end">${esc(reference.label)}</text>`;
  }
  data.forEach((d, i) => {
    const cx = m.l + band * i + band / 2;
    const v = d.value || 0;
    const y = ys(v);
    const fill = d.highlight ? GILT : spec.color || GOLD;
    out += `<path d="${barPath(cx - bw / 2, y, bw, m.t + ih - y)}" style="fill:${fill}" opacity="${d.highlight || !spec.dimOthers ? 1 : 0.62}"/>`;
    if (d.label && (shown ? shown.has(i) || d.highlight : true)) {
      out += `<text x="${cx}" y="${H - 7}" text-anchor="middle"${d.highlight ? ' style="fill:var(--ivory);font-weight:600"' : ""}>${esc(d.label)}</text>`;
    }
    const tip = d.tip || `${esc(d.label)}: <b>${fmtNum(v)} ${esc(unit)}</b>`;
    out += `<rect x="${m.l + band * i}" y="${m.t}" width="${band}" height="${ih}" fill="transparent" data-tip="${esc(tip)}"/>`;
  });
  return out + "</svg>";
}

// ── Lines ───────────────────────────────────────────────────────────────
// series: [{ name, color, values: [number] }], labels: [x label per index]
export function lines(series, labels, opts = {}) {
  return placeholder("lines", { series, labels, ...opts }, opts.height || 200);
}
function drawLines(spec, W, H) {
  const { series, labels, unit = "", reference = null, surface = "var(--abyss)", directLabels = series.length <= 4, maxY = null } = spec;
  const longest = Math.max(...series.map((s) => s.name.length), 4);
  const m = { l: 40, r: directLabels && series.length > 1 ? Math.min(150, 14 + longest * 6.6) : reference ? 46 : 14, t: 14, b: 24 };
  const iw = W - m.l - m.r, ih = H - m.t - m.b;
  const n = labels.length;
  const all = series.flatMap((s) => s.values);
  const maxV = maxY || niceMax(Math.max(reference ? reference.value : 0, ...all, 1));
  const xs = (i) => m.l + (n <= 1 ? iw / 2 : (i / (n - 1)) * iw);
  const ys = (v) => m.t + ih - (Math.min(v, maxV) / maxV) * ih;
  let out = `<svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(spec.label || "")}">`;
  for (const tv of ticks(maxV)) {
    const y = ys(tv);
    out += `<line class="grid" x1="${m.l}" x2="${m.l + iw}" y1="${y}" y2="${y}"/>`;
    out += `<text x="${m.l - 8}" y="${y + 3.5}" text-anchor="end">${fmtNum(tv)}${unit === "%" ? "%" : ""}</text>`;
  }
  out += `<line class="axis" x1="${m.l}" x2="${m.l + iw}" y1="${m.t + ih}" y2="${m.t + ih}"/>`;
  const step = Math.max(1, Math.ceil(n / Math.max(2, Math.floor(iw / 70))));
  const shown = labelIndexes(n, step);
  labels.forEach((lb, i) => {
    if (shown.has(i)) out += `<text x="${xs(i)}" y="${H - 7}" text-anchor="${i === 0 ? "start" : i === n - 1 ? "end" : "middle"}">${esc(lb)}</text>`;
  });
  if (reference) {
    const y = ys(reference.value);
    out += `<line x1="${m.l}" x2="${m.l + iw}" y1="${y}" y2="${y}" style="stroke:${INK}" stroke-dasharray="3 4" stroke-width="1"/>`;
    out += `<text x="${m.l + iw + 8}" y="${y + 3.5}" data-tip="${esc(reference.label)}">${esc(reference.short || reference.label)}</text>`;
  }
  // Lines, then end markers with a surface ring.
  series.forEach((s) => {
    const pts = s.values.map((v, i) => `${xs(i).toFixed(1)},${ys(v).toFixed(1)}`).join(" ");
    out += `<polyline points="${pts}" fill="none" style="stroke:${s.color}" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>`;
  });
  const ends = series.map((s) => ({ s, y: ys(s.values[s.values.length - 1] || 0) }));
  ends.forEach(({ s, y }) => {
    out += `<circle cx="${xs(n - 1)}" cy="${y}" r="4.5" style="fill:${s.color};stroke:${surface}" stroke-width="2"/>`;
  });
  if (directLabels && series.length > 1) {
    const sorted = [...ends].sort((a, b) => a.y - b.y);
    for (let i = 1; i < sorted.length; i++) if (sorted[i].y - sorted[i - 1].y < 13) sorted[i].y = sorted[i - 1].y + 13;
    sorted.forEach(({ s, y }) => { out += `<text x="${m.l + iw + 10}" y="${y + 3.5}" style="fill:var(--ivory)">${esc(s.name)}</text>`; });
  }
  // Crosshair bands: hover shows every series at that x.
  const band = n <= 1 ? iw : iw / (n - 1);
  labels.forEach((lb, i) => {
    const rows = series.map((s) => `<span style="display:inline-block;width:8px;height:8px;border-radius:50%;background:${s.color};margin-right:6px"></span>${esc(s.name)}: <b>${fmtNum(s.values[i] || 0)}${unit === "%" ? "%" : ` ${esc(unit)}`}</b>`).join("<br>");
    const tip = `${esc(lb)}<br>${rows}`;
    const x0 = Math.max(m.l, xs(i) - band / 2);
    const x1 = Math.min(m.l + iw, xs(i) + band / 2);
    out += `<g class="xband"><line x1="${xs(i)}" x2="${xs(i)}" y1="${m.t}" y2="${m.t + ih}"/><rect x="${x0}" y="${m.t}" width="${Math.max(1, x1 - x0)}" height="${ih}" fill="transparent" data-tip="${esc(tip)}"/></g>`;
  });
  return out + "</svg>";
}

// ── Heatmap (HTML grid: weeks as columns, Monday on top) ───────────────
export function heatmap(cells, { label = "" } = {}) {
  if (!cells || !cells.length) return "";
  const max = Math.max(1, ...cells.map((c) => c.minutes));
  const level = (m) => (m <= 0 ? 0 : m < max * 0.25 ? 1 : m < max * 0.5 ? 2 : m < max * 0.75 ? 3 : 4);
  // Pad to start on a Monday.
  const first = new Date(cells[0].date + "T12:00:00");
  const pad = (first.getDay() + 6) % 7;
  let out = `<div class="heat-scroll"><div class="heat" role="img" aria-label="${esc(label)}">`;
  for (let i = 0; i < pad; i++) out += `<i style="visibility:hidden"></i>`;
  for (const c of cells) {
    const tip = `${esc(c.date)}: <b>${c.minutes} ${esc(t("common.min"))}</b>`;
    out += `<i style="background:${HEAT_RAMP[level(c.minutes)]}" data-tip="${esc(tip)}"></i>`;
  }
  out += `</div></div><div class="heat-legend"><span>${esc(t("stats.less"))}</span>${HEAT_RAMP.map((c) => `<i style="background:${c}"></i>`).join("")}<span>${esc(t("stats.more"))}</span></div>`;
  return raw(out);
}

// ── Split bar (shares of a whole) ─────────────────────────────────────────
// parts: [{ label, value, color }]
export function split(parts) {
  const total = parts.reduce((s, p) => s + p.value, 0) || 1;
  const segs = parts.filter((p) => p.value > 0).map((p) => `<i style="width:${((p.value / total) * 100).toFixed(2)}%;background:${p.color}" data-tip="${esc(`${esc(p.label)}: <b>${p.value}</b> (${Math.round((p.value / total) * 100)}%)`)}"></i>`).join("");
  const legend = parts.map((p) => `<span><i style="--c:${p.color};width:10px;height:10px;border-radius:2px"></i>${esc(p.label)} <b class="num" style="color:var(--ivory);font-weight:600">${p.value}</b></span>`).join("");
  return raw(`<div class="split" role="img">${segs}</div><div class="legend">${legend}</div>`);
}

export function legend(series) {
  if (series.length < 2) return "";
  return raw(`<div class="legend">${series.map((s) => `<span><i style="--c:${s.color}"></i>${esc(s.name)}</span>`).join("")}</div>`);
}

// A plain table view of the same data, for screen readers and exact values.
export function table(headers, rows) {
  return raw(`<table class="table-view"><thead><tr>${headers.map((h, i) => `<th${i ? ' class="n"' : ""}>${esc(h)}</th>`).join("")}</tr></thead><tbody>${rows.map((r) => `<tr>${r.map((c, i) => `<td${i ? ' class="n"' : ""}>${esc(c)}</td>`).join("")}</tr>`).join("")}</tbody></table>`);
}

const DRAW = { bars: drawBars, lines: drawLines };
