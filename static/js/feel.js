// The game feel (Revision 4, chunk V1): small, quick responses to every touch.
// Presses, a light burst on gold buttons, page entrances, and soft overlay exits.
// Everything here is decoration: it never changes what a click does.
import { reduceMotion } from "./core.js";

const PRESSABLE = ".btn, .icon-btn, .check, .seg button, .sd-types button, .choice, .champ-pick button, .nav a, .tabbar a, .tabbar button, .swatch, .toggle, .stepper button, .tl-node";

function restart(el, cls, ms) {
  el.classList.remove(cls);
  void el.offsetWidth; // let the animation play again
  el.classList.add(cls);
  clearTimeout(el[`_${cls}`]);
  el[`_${cls}`] = setTimeout(() => el.classList.remove(cls), ms);
}

export function initFeel() {
  document.addEventListener("pointerdown", (e) => {
    if (e.button !== 0 || reduceMotion()) return;
    const el = e.target.closest(PRESSABLE);
    if (!el || el.disabled) return;
    // The burst starts where you pressed.
    const r = el.getBoundingClientRect();
    el.style.setProperty("--px", `${e.clientX - r.left}px`);
    el.style.setProperty("--py", `${e.clientY - r.top}px`);
    restart(el, "tap", 420);
  }, { passive: true });
  // Keyboard presses get the same response.
  document.addEventListener("keydown", (e) => {
    if ((e.key !== "Enter" && e.key !== " ") || reduceMotion()) return;
    const el = document.activeElement?.closest?.(PRESSABLE);
    if (!el) return;
    el.style.setProperty("--px", "50%");
    el.style.setProperty("--py", "50%");
    restart(el, "tap", 420);
  });
  // A finished task or a chosen option glows once.
  document.addEventListener("click", (e) => {
    const el = e.target.closest('.check, .choice, .seg button, .sd-types button');
    if (el && !reduceMotion()) setTimeout(() => {
      const fresh = el.isConnected ? el : null;
      if (fresh) restart(fresh, "lit", 700);
    }, 0);
  });
}

// A page arrives: content rises a few pixels and a hairline of light crosses the title.
export function enterView(view) {
  if (!view || reduceMotion()) return;
  restart(view, "view-enter", 600);
}

// An overlay leaves: a copy fades out on top while the real one is already gone,
// so a new overlay can open at once.
export function ghostOut(root) {
  if (!root || !root.firstElementChild || reduceMotion()) return;
  const ghost = document.createElement("div");
  ghost.className = "overlay-ghost";
  ghost.setAttribute("aria-hidden", "true");
  ghost.innerHTML = root.innerHTML;
  ghost.querySelectorAll("[id]").forEach((n) => n.removeAttribute("id"));
  ghost.querySelectorAll("input, textarea, select, button, a").forEach((n) => n.setAttribute("tabindex", "-1"));
  document.body.appendChild(ghost);
  setTimeout(() => ghost.remove(), 220);
}

// An overlay arrives: play the entrance once, not on every re-render.
export function overlayIn(root) {
  if (!root || reduceMotion()) return;
  restart(root, "opening", 450);
}
