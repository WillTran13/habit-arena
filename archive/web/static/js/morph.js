// Smooth re-renders (November 21, 2026).
// The app draws each page as one HTML string. Replacing the whole page on every
// update made the screen flash: a pressed button vanished mid-press, bars jumped
// instead of sliding, and open details closed. morph() changes only what is
// different, so elements stay in place and CSS transitions can play.
//
// Rules:
// - Elements match by tag, then by id or data-key when they have one.
// - Classes the app adds for motion (tap, lit, ...) survive an update.
// - A field you are typing in keeps its value; <details> you opened stay open.
// - Charts are drawn after render, so a chart box is always replaced.
// - New elements fade in, removed ones leave at once (keeps layout honest).

import { keepChart } from "./charts.js";
import { reduceMotion } from "./core.js";

const KEEP_CLASSES = ["tap", "lit", "m-in", "flare", "burst", "ripple", "fullmatch", "announcing"];
const FIELDS = new Set(["INPUT", "TEXTAREA", "SELECT"]);

function keyOf(n) {
  return n.nodeType === 1 ? n.id || n.getAttribute("data-key") || "" : "";
}

function same(a, b) {
  return a.nodeType === b.nodeType && a.nodeName === b.nodeName && keyOf(a) === keyOf(b);
}

function replaceOnly(el) {
  return el.classList?.contains("chart") || el.hasAttribute?.("data-morph-replace");
}

function patchAttributes(a, b) {
  for (const { name } of [...a.attributes]) {
    if (!b.hasAttribute(name)) {
      if (name === "open" && a.nodeName === "DETAILS") continue;   // you opened it: leave it open
      if (name === "style" && a.classList.contains("tap")) continue;
      a.removeAttribute(name);
    }
  }
  for (const { name, value } of [...b.attributes]) {
    if (name === "class") {
      const keep = KEEP_CLASSES.filter((c) => a.classList.contains(c));
      const next = keep.length ? `${value} ${keep.join(" ")}` : value;
      if (a.getAttribute("class") !== next) a.setAttribute("class", next);
      continue;
    }
    if (name === "style" && a.classList.contains("tap")) {
      // Keep the press point while the burst plays.
      const px = a.style.getPropertyValue("--px"), py = a.style.getPropertyValue("--py");
      if (a.getAttribute("style") !== value) a.setAttribute("style", value);
      if (px) { a.style.setProperty("--px", px); a.style.setProperty("--py", py); }
      continue;
    }
    if (a.getAttribute(name) !== value) a.setAttribute(name, value);
  }
}

function patchField(a, b) {
  if (document.activeElement === a) return;         // typing: never touch
  if (a.nodeName === "INPUT") {
    if (a.type === "checkbox" || a.type === "radio") a.checked = b.hasAttribute("checked");
    else if (a.value !== (b.getAttribute("value") ?? "")) a.value = b.getAttribute("value") ?? "";
  } else if (a.nodeName === "TEXTAREA") {
    if (a.value !== b.textContent) a.value = b.textContent;
  } else if (a.nodeName === "SELECT") {
    const sel = b.querySelector("option[selected]");
    if (sel && a.value !== sel.value) a.value = sel.value;
  }
}

// A number inside .num counts to its new value instead of jumping.
const PLAIN_NUMBER = /^([+\-−]?)(\d[\d,]*)$/;
function tweenText(node, from, to) {
  const a = PLAIN_NUMBER.exec(from.trim()), b = PLAIN_NUMBER.exec(to.trim());
  const host = node.parentElement;
  if (!a || !b || !host?.closest(".num, [data-tween]") || reduceMotion()) return false;
  const start = Number(a[2].replace(/,/g, "")) * (a[1] ? -1 : 1);
  const end = Number(b[2].replace(/,/g, "")) * (b[1] ? -1 : 1);
  if (start === end || Math.abs(end - start) > 100000) return false;
  const comma = b[2].includes(",");
  const sign = b[1];
  const fmt = (v) => `${sign}${comma ? Math.abs(v).toLocaleString("en-US") : Math.abs(v)}`;
  cancelAnimationFrame(node._tween);
  const t0 = performance.now(), dur = Math.min(700, 260 + Math.abs(end - start) * 12);
  const step = (now) => {
    const p = Math.min(1, (now - t0) / dur);
    const e = 1 - Math.pow(1 - p, 3);  // ease-out
    node.nodeValue = p < 1 ? fmt(Math.round(start + (end - start) * e)) : to;
    if (p < 1) node._tween = requestAnimationFrame(step);
  };
  node._tween = requestAnimationFrame(step);
  return true;
}

function patchNode(a, b) {
  if (a.nodeType !== 1) {
    if (a.nodeValue !== b.nodeValue && !(a.nodeType === 3 && tweenText(a, a.nodeValue, b.nodeValue))) a.nodeValue = b.nodeValue;
    return a;
  }
  if (replaceOnly(a)) {
    if (a.classList.contains("chart") && keepChart(a, b.getAttribute("data-chart"))) return a;
    if (a.outerHTML !== b.outerHTML) { a.replaceWith(b); return b; }
    return a;
  }
  patchAttributes(a, b);
  if (a.nodeName !== "TEXTAREA") patchChildren(a, b);
  if (FIELDS.has(a.nodeName)) patchField(a, b);
  return a;
}

function arrive(n, animate) {
  if (animate && n.nodeType === 1 && !n.closest?.(".no-arrive")) {
    n.classList.add("m-in");
    setTimeout(() => n.classList.remove("m-in"), 400);
  }
}

function patchChildren(from, to, animate = true) {
  const keyed = new Map();
  for (const n of from.childNodes) { const k = keyOf(n); if (k) keyed.set(k, n); }
  const incoming = [...to.childNodes];
  let cursor = from.firstChild;
  for (const nb of incoming) {
    const k = keyOf(nb);
    let match = null;
    if (k && keyed.has(k)) {
      match = keyed.get(k);
      keyed.delete(k);
      if (match.nodeName !== nb.nodeName) match = null;
    } else if (cursor && !keyOf(cursor) && same(cursor, nb)) {
      match = cursor;
    }
    if (match) {
      if (match !== cursor) from.insertBefore(match, cursor);
      else cursor = cursor.nextSibling;
      patchNode(match, nb);
    } else {
      from.insertBefore(nb, cursor);
      arrive(nb, animate);
    }
  }
  // Whatever was not matched is gone.
  while (cursor) { const next = cursor.nextSibling; cursor.remove(); cursor = next; }
  for (const n of keyed.values()) if (n.isConnected && n.parentNode === from) n.remove();
}

/** Update root's children to match html, changing only what differs. */
export function morph(root, html, { animate = true } = {}) {
  const tpl = document.createElement("template");
  tpl.innerHTML = html;
  patchChildren(root, tpl.content, animate);
}
