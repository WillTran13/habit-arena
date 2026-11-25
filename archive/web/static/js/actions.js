// Every button (data-action), form (data-submit), and control change
// (data-change / data-input) in the app is handled here.
import { store, get, post, attempt, t, toast, chime, hooks, navigate, matchElapsed, $, $$, undoHooks, addDays } from "./core.js";
import { activeChampions, champById, actionLabel } from "./components.js";
import { openOverlay, closeOverlay, updateOverlay, currentOverlay, renderOverlay, finishVictory, storyStep, recallState, setRecall } from "./overlays.js";
import { loadSchedule, previewSchedule, setDraftDay, draftList } from "./views/schedule.js";
import { revealPages } from "./campaign.js";
import { findWish } from "./views/rewards.js";
import { emberGem } from "./gem.js";

const MIN = () => store.rules?.match?.min_win_minutes || 10;

function heroTarget() {
  const s = store.state;
  const q = s.main_quest || s.today_quests.find((x) => !x.is_main_quest) || null;
  const c = q ? champById(q.champion_id) : activeChampions()[0];
  return { champion: c?.id, task: q?.id || null };
}

function confirmBox({ title, body, confirm, onYes }) {
  openOverlay({ type: "confirm", title, body, confirm, onYes, returnFocus: document.activeElement });
}

// ── Match loop ───────────────────────────────────────────────────────────
async function startMatch(el, e, opts = {}) {
  const s = store.state;
  if (s.active_match) { openOverlay({ type: "arena" }); return; }
  if (!activeChampions().length) { openOverlay({ type: "champion-form" }); return; }
  let champion = opts.champion || el?.dataset.champion || null;
  let task = el?.dataset.task || null;
  const deadline = el?.dataset.deadline || null;
  if (!champion) ({ champion, task } = heroTarget());
  const c = champById(champion);
  if (!c || c.is_vitality) champion = activeChampions()[0].id;
  openOverlay({ type: "start", champion, task, deadline, energy: null, returnFocus: el || document.activeElement });
}

async function beginMatch({ warmup, energy }) {
  const o = currentOverlay();
  if (!o || o.type !== "start") return;
  setRecall(null);  // a new match ends any break
  const res = await post("/api/matches/start", {
    champion_id: o.champion, task_id: o.task, deadline_id: o.deadline, is_warmup: warmup, energy,
  });
  if (res) openOverlay({ type: "arena" });
}

// ── Undo and redo (today's actions) ─────────────────────────────────────
export async function undoAction(id = null) {
  const res = await post("/api/actions/undo", id ? { action_id: id } : {});
  const a = res.action;
  toast(t("undo.undone", { label: actionLabel(a) }), { undo: false, timeout: 7000,
    action: { label: t("common.redo"), run: () => attempt(() => redoAction(a.id)) } });
  await hooks.reload();
  return a;
}
export async function redoAction(id = null) {
  const res = await post("/api/actions/redo", id ? { action_id: id } : {});
  toast(t("undo.redone", { label: actionLabel(res.action) }), { undo: false });
  await hooks.reload();
  return res.action;
}
undoHooks.undo = (id) => attempt(() => undoAction(id));

export const actions = {
  "open-log": (el) => openOverlay({ type: "log", returnFocus: el }),
  "undo-last": () => undoAction(),
  "redo-last": () => redoAction(),
  "undo-action": (el) => undoAction(el.dataset.id),
  "redo-action": (el) => redoAction(el.dataset.id),
  "undo-match": async () => {
    const o = currentOverlay();
    const id = o && o.actionId;
    closeOverlay();
    if (id) await undoAction(id);
  },
  "start-match": startMatch,
  "start-pick": (el) => updateOverlay({ champion: el.dataset.champion, task: null, deadline: null }),
  // Picking an energy only selects it; the match starts from the Start button (or Enter).
  "start-energy": (el) => {
    updateOverlay({ energy: el.dataset.energy });
    requestAnimationFrame(() => document.querySelector("#overlay-root .btn-gold[data-action='start-go']")?.focus());
  },
  "start-go": (el) => beginMatch({ warmup: el.dataset.warmup === "1", energy: el.dataset.energy || "low" }),
  "open-arena": () => openOverlay({ type: "arena" }),
  "finish-now": () => openOverlay({ type: "outcome", outcome: "progress" }),
  "end-match": () => {
    const m = store.state.active_match;
    if (!m) return;
    if (matchElapsed(m) >= MIN() * 60) { openOverlay({ type: "outcome", outcome: "progress" }); return; }
    confirmBox({
      title: t("match.end"), body: t("match.end_confirm"), confirm: t("match.end"),
      onYes: async () => { await post("/api/matches/cancel"); closeOverlay(); toast(t("match.ended")); },
    });
  },
  "pick-outcome": (el) => updateOverlay({ outcome: el.dataset.outcome }),
  "toggle-complete": (el) => {
    const o = currentOverlay();
    o.complete = el.checked;
    if (el.checked) o.outcome = "shipped";
    renderOverlay(true);
  },
  "victory-skip": () => {
    const o = currentOverlay();
    if (o && !o.final && o.victory.is_win) { o.final = true; renderOverlay(true); }
  },
  "victory-continue": () => {
    const o = currentOverlay();
    if (!o) return;
    o.final = true;
    finishVictory();
  },
  "recall-start": (el) => {
    setRecall({ kind: el.dataset.kind || "recall", minutes: Number(el.dataset.min) || 5, started: Date.now() });
    renderOverlay(true);
    hooks.rail();
  },
  "recall-skip": () => { setRecall(null); closeOverlay(); hooks.rail(); },
  "open-recall": (el) => openOverlay({ type: "recall", kind: recallState()?.kind || "recall", returnFocus: el }),
  "recall-done": async () => {
    const res = await post("/api/care/log", { action_type: "recall_break_finished" });
    setRecall(null);
    closeOverlay();
    hooks.rail();
    const cp = res.care_action?.cp_awarded || 0;
    chime("care");
    toast(cp ? t("recall.finished", { cp }) : t("vitality.logged_zero"));
  },

  // ── Overlay basics ──────────────────────────────────────────────────
  "close-overlay": () => closeOverlay(),
  "scrim-close": (el, e) => { if (e.target === el) closeOverlay(); },
  "confirm-yes": async () => { const o = currentOverlay(); if (o?.onYes) await o.onYes(); },

  // ── Quests ───────────────────────────────────────────────────────────
  "open-more": (el) => openOverlay({ type: "more", returnFocus: el }),
  "open-capture": () => openOverlay({ type: "capture", text: "", preview: null, returnFocus: document.activeElement }),
  "add-quest": (el) => openOverlay({ type: "quest-form", champion: el?.dataset?.champion || null, returnFocus: el || document.activeElement }),
  "edit-quest": (el) => openOverlay({ type: "quest-form", id: el.dataset.id, returnFocus: el }),
  "complete-quest": async (el) => {
    const id = el.dataset.id;
    if (el.classList.contains("check")) el.setAttribute("aria-checked", "true");
    await post("/api/tasks/complete", { id });
    if (currentOverlay()?.type === "quest-form") closeOverlay();
    toast(t("quests.done"));
  },
  "make-main": async (el) => { await post("/api/tasks/main", { id: el.dataset.id }); toast(t("quests.main_set")); },
  "archive-quest": async (el) => {
    const id = el.dataset.id;
    await post("/api/tasks/archive", { id });
    closeOverlay();
    toast(t("quests.archived"));
  },
  "toggle-low-decision": async () => { await post("/api/settings", { low_decision_mode: !store.state.low_decision_mode }); },
  "toggle-all-quests": () => { store.ui.showAllQuests = !store.ui.showAllQuests; hooks.rerender(); },

  // ── Vitality ─────────────────────────────────────────────────────────
  "log-care": async (el) => {
    el.disabled = true;
    const res = await post("/api/care/log", { action_type: el.dataset.type });
    const cp = res.care_action?.cp_awarded || 0;
    chime("care");
    toast(cp ? t("vitality.logged", { cp, action: t(`care_actions.${el.dataset.type}`) }) : t("vitality.logged_zero"));
  },
  "accept-rest": async () => { await post("/api/care/rest-day"); toast(t("overload.done")); },
  "dismiss-overload": () => post("/api/overload/dismiss"),

  // ── Champions ────────────────────────────────────────────────────────
  "create-champion": (el) => openOverlay({ type: "champion-form", returnFocus: el }),
  "edit-champion": (el) => openOverlay({ type: "champion-form", id: el.dataset.id, returnFocus: el }),
  "pick-color": (el) => updateOverlay({ color: el.dataset.color }),
  "pick-icon": (el) => updateOverlay({ icon: el.dataset.icon }),
  "pick-mode": (el) => updateOverlay({ mode: el.dataset.mode }),
  "pick-size": (el) => updateOverlay({ size: el.dataset.size }),
  "bench-champion": async (el) => {
    const c = champById(el.dataset.id);
    await post("/api/champions/update", { id: c.id, is_benched: true });
    if (currentOverlay()) closeOverlay();
    toast(t("champions.benched", { name: c.name }));
  },
  "activate-champion": async (el) => {
    const c = champById(el.dataset.id) || { id: el.dataset.id, name: el.dataset.name };
    await post("/api/champions/update", { id: c.id, is_benched: false, is_retired: false });
    if (currentOverlay()) closeOverlay();
    toast(t("champions.activated", { name: c.name }));
  },
  "retire-champion": (el) => {
    const c = champById(el.dataset.id);
    confirmBox({
      title: t("champions.retire"), body: t("champions.retire_confirm", { name: c.name }), confirm: t("champions.retire"),
      onYes: async () => {
        await post("/api/champions/update", { id: c.id, is_retired: true });
        closeOverlay();
        if (store.route.name === "champion") navigate("#/champions");
        toast(t("champions.retired", { name: c.name }));
      },
    });
  },

  // ── Skill tree ───────────────────────────────────────────────────────
  "node-menu": (el) => {
    store.ui.nodeMenu = store.ui.nodeMenu === el.dataset.id ? null : el.dataset.id;
    hooks.rerender();
  },
  "node-state": async (el) => {
    store.ui.nodeMenu = null;
    const res = await post("/api/nodes/update", { id: el.dataset.id, state: el.dataset.state });
    if (el.dataset.state === "done") { chime("mark"); toast(t("tree.done_toast", { lp: res.lp_awarded ?? store.rules.tree?.node_done_lp ?? 40 })); }
    await hooks.reload();
  },
  "add-node": (el) => openOverlay({ type: "node-form", champion: el.dataset.champion, branch: el.dataset.branch || "", returnFocus: el }),

  // ── Deadlines, busy days, Clash ──────────────────────────────────────
  "add-deadline": (el) => openOverlay({ type: "deadline-form", size: "medium", returnFocus: el }),
  "complete-deadline": async (el) => { await post("/api/deadlines/complete", { id: el.dataset.id }); toast(t("deadlines.completed")); },
  "toggle-busy": async (el) => {
    const date = el.dataset.date;
    if (store.state.busy_days.includes(date)) {
      await post("/api/busy-days/toggle", { date });
      toast(t("deadlines.busy_removed"));
    } else {
      openOverlay({ type: "busy-form", date, returnFocus: el });
    }
  },
  "busy-reason": async (el) => {
    await post("/api/busy-days/toggle", { date: el.dataset.date, reason: el.dataset.reason });
    closeOverlay();
    toast(t("deadlines.busy_marked"));
  },
  "start-clash": (el) => {
    const d = store.state.deadlines.find((x) => x.id === el.dataset.id);
    const days = store.rules.clash?.max_days || 14;
    confirmBox({
      title: t("clash.confirm_title", { name: d.title }), body: t("clash.confirm_body", { days }), confirm: t("clash.start"),
      onYes: async () => {
        await post("/api/clash/start", { deadline_id: d.id, champion_id: d.champion_id });
        closeOverlay();
        chime("promo");
      },
    });
  },
  "finish-clash": async (el) => {
    const win = el.dataset.win === "1";
    const res = await post("/api/clash/finish", { clash_id: el.dataset.id, is_victorious: win });
    chime(win ? "promo" : "care");
    toast(win ? t("clash.victory_toast", { lp: res.bonus_lp ?? store.rules.clash?.victory_bonus_lp ?? 50 }) : t("clash.late_toast"));
  },

  // ── Weekly Checkup ───────────────────────────────────────────────────
  "open-checkup": async (el) => {
    const recap = await get("/api/checkup/recap");
    // The plan is for the week after the reviewed week; its shifts come from the Schedule.
    const week = addDays(recap.week_start, 7);
    const data = await get(`/api/schedule?week=${week}`).catch(() => null);
    openOverlay({ type: "checkup", step: "look", recap, answers: {}, plans: {}, hintDone: {}, capacity: store.state.settings.capacity,
      sched: { week, data, draft: {} }, returnFocus: el });
  },
  "checkup-step": async (el) => { collectCheckup(); await saveCheckupShifts(); updateOverlay({ step: el.dataset.step }); },
  "checkup-next": async () => {
    collectCheckup();
    await saveCheckupShifts();
    updateOverlay({ step: STEPS[Math.min(STEPS.length - 1, STEPS.indexOf(currentOverlay().step) + 1)] });
  },
  "checkup-shift": async (el) => {
    collectCheckup();
    const o = currentOverlay();
    const { date, type } = el.dataset;
    // The saved days, taken while there is no draft yet (then the data is the saved schedule).
    if (!o.sched.saved) o.sched.saved = Object.fromEntries(o.sched.data.days.map((d) => [d.date, d]));
    const saved = o.sched.saved[date];
    const same = saved && saved.is_set && saved.type === type && !saved.custom;
    if (same) delete o.sched.draft[date];
    else o.sched.draft[date] = { type };
    await previewCheckupShifts(o);
    renderOverlay(true);
  },
  "checkup-shifts-save": async () => { collectCheckup(); await saveCheckupShifts(); renderOverlay(true); },
  "checkup-apply": async (el) => {
    collectCheckup();
    const o = currentOverlay();
    const picked = (o.sched.data.health[0].suggestions || []).filter((x) => !el.dataset.id || x.id === el.dataset.id);
    if (!picked.length) return;
    await post("/api/schedule/apply", { items: picked.map((x) => ({ kind: x.kind, date: x.date })) });
    o.sched.data = await get(`/api/schedule?week=${o.sched.week}`);
    renderOverlay(true);
    toast(t("schedule.health.applied"));
  },
  "checkup-back": () => { collectCheckup(); updateOverlay({ step: STEPS[Math.max(0, STEPS.indexOf(currentOverlay().step) - 1)] }); },
  "checkup-skip": async () => {
    const o = currentOverlay();
    if (o.step === "commit") { closeOverlay(); return; }
    collectCheckup();
    if (o.step === "plan" && o.sched && Object.keys(o.sched.draft).length) {
      o.sched.draft = {};  // skipping the plan drops unsaved shifts
      await previewCheckupShifts(o);
    }
    updateOverlay({ step: STEPS[STEPS.indexOf(o.step) + 1] });
  },
  "checkup-prev": (el) => { collectCheckup(); const o = currentOverlay(); o.answers.prev_change_helped = el.dataset.value; renderOverlay(true); },
  "checkup-hint": (el) => {
    collectCheckup();
    const o = currentOverlay();
    const i = Number(el.dataset.i);
    const h = o.recap.hints[i];
    if (el.dataset.apply && h.kind === "lower_goal") o.plans[h.champion_id] = { ...(o.plans[h.champion_id] || {}), weekly_goal: h.value };
    o.hintDone[i] = true;
    renderOverlay(true);
  },
  "checkup-commit": async () => {
    await saveCheckupShifts();
    const o = currentOverlay();
    const champs = store.state.champions.filter((c) => !c.is_vitality);
    const plans = champs.map((c) => {
      const p = o.plans[c.id] || {};
      return { champion_id: c.id, weekly_goal: Number(p.weekly_goal ?? c.weekly_goal), mode: p.mode || (c.is_benched ? "bench" : c.mode) };
    });
    const mq = (store.state.open_tasks || []).find((q) => q.id === o.answers.main_quest_id);
    await post("/api/checkup/submit", {
      week_start: o.recap.week_start,
      worked_note: o.answers.worked_note || "", blocked_note: o.answers.blocked_note || "",
      change_note: o.answers.change_note || "", prev_change_helped: o.answers.prev_change_helped || "",
      main_quest_id: o.answers.main_quest_id || null, main_quest_title: mq ? mq.title : "",
      champion_plans: plans, capacity: Number(o.capacity) || store.state.settings.capacity,
    });
    closeOverlay();
    chime("care");
    toast(t("checkup.reward", { cp: store.rules.care_points.weekly_checkup }));
  },

  // ── Season stories ───────────────────────────────────────────────────
  "play-recap": async (el) => {
    const key = el.dataset.key || store.state.season.key;
    const data = await get(`/api/season/recap?key=${encodeURIComponent(key)}`);
    if (store.state.pending_recap) post("/api/season/recap-seen").catch(() => {});
    openOverlay({ type: "story", kind: "season", title: `${t("season.recap")} · ${key.replace("-S", " · S")}`, cards: data.cards || [], index: 0, returnFocus: el });
  },
  "play-wrapped": async (el) => {
    const year = el.dataset.year || store.state.season.year;
    const data = await get(`/api/year/wrapped?year=${encodeURIComponent(year)}`);
    openOverlay({ type: "story", kind: "year", title: t("season.play_wrapped", { year }), cards: data.cards || [], index: 0, returnFocus: el });
  },
  // ── Rewards (Revision 5, E1) ──────────────────────────────────────────
  "wish-edit": (el) => {
    const w = findWish(el.dataset.id);
    if (w) openOverlay({ type: "wish-form", wish: w, returnFocus: el });
  },
  "wish-remove": async (el) => {
    const w = findWish(el.dataset.id);
    if (!w) return;
    const res = await post("/api/shop/wish/remove", { id: w.id });
    store.ui.shop = res.shop;
    hooks.rerender();
    toast(t("rewards.removed_toast", { name: w.name }));
  },
  "wish-claim": (el) => {
    const w = findWish(el.dataset.id);
    if (w?.can_claim) openOverlay({ type: "claim", stage: "confirm", wish: w, returnFocus: el });
  },
  "project-fund": async (el) => {
    if (el.dataset.busy) return;
    el.dataset.busy = "1";
    flyGems(el, el.closest(".project")?.querySelector(".pj-art"));
    try {
      const res = await post("/api/shop/fund", { id: el.dataset.id, amount: Number(el.dataset.amount) });
      store.ui.shop = res.shop;
      if (res.built_now) {
        chime("win");
        const region = res.shop.projects.regions.find((r) => r.id === res.region.id) || res.region;
        openOverlay({ type: "built", project: res.project, region, actionId: res.action?.id });
      } else {
        toast(t("rewards.given_toast", { n: res.amount.toLocaleString("en-US"), name: res.project.name }));
      }
      hooks.rerender();
    } finally { delete el.dataset.busy; }
  },
  "undo-claim": async () => {
    const o = currentOverlay();
    const id = o && o.actionId;
    closeOverlay();
    if (id) await undoAction(id);
  },
  "wish-claim-confirm": async () => {
    const o = currentOverlay();
    if (o?.type !== "claim" || o.busy) return;
    o.busy = true;
    try {
      const res = await post("/api/shop/claim", { id: o.wish.id });
      store.ui.shop = res.shop;
      chime("win");
      updateOverlay({ stage: "won", before: res.balance_before, after: res.shop.embers.balance, final: false, actionId: res.action?.id });
      hooks.rerender();
    } finally { o.busy = false; }
  },
  // ── Campaign (Revision 4, V2) ─────────────────────────────────────────
  "open-chapter": async (el) => {
    if (!store.ui.campaign) store.ui.campaign = await get("/api/campaign");
    const o = { key: el.dataset.key, n: Number(el.dataset.n) };
    if (currentOverlay()?.type === "chapter") updateOverlay(o);
    else openOverlay({ type: "chapter", ...o, returnFocus: el });
  },
  "open-legend": async (el) => {
    if (!store.ui.campaign) store.ui.campaign = await get("/api/campaign");
    openOverlay({ type: "legend", id: el.dataset.id, returnFocus: el });
  },
  "campaign-reveal": async (el) => {
    store.ui.campaign = await get("/api/campaign");
    const pages = revealPages(store.ui.campaign, { replay: true });
    if (pages.length) openOverlay({ type: "reveal", pages, index: 0, returnFocus: el });
  },
  "reveal-next": () => {
    const o = currentOverlay();
    if (o?.type === "reveal" && o.index < o.pages.length - 1) updateOverlay({ index: o.index + 1 });
  },
  "story-next": (el, e) => { if (e && e.target.closest("input, textarea, select, form, a")) return; storyStep(1); },
  "story-prev": () => storyStep(-1),
  "roster-choice": async (el) => {
    const id = el.dataset.id, choice = el.dataset.choice;
    const body = choice === "retire" ? { id, is_retired: true } : { id, is_benched: choice === "bench" };
    await post("/api/champions/update", body);
    renderOverlay(true);
  },

  // ── Schedule ─────────────────────────────────────────────────────────
  "schedule-shift": (el) => {
    const week = store.ui.scheduleWeek || store.state.now.week_start;
    navigate(`#/schedule/${addDays(week, 7 * Number(el.dataset.weeks))}`);
  },
  "schedule-type": async (el) => {
    const { date, type } = el.dataset;
    const shown = store.ui.schedule.days.find((d) => d.date === date);
    if (shown && shown.is_set && shown.type === type) return;  // already this type
    setDraftDay(date, { type });
    if (store.ui.scheduleTimes === date && type === "off") store.ui.scheduleTimes = null;
    await previewSchedule();
    hooks.rerender();
  },
  "schedule-edit-times": (el) => {
    store.ui.scheduleTimes = el.dataset.date;
    hooks.rerender();
    $(`input[data-date="${el.dataset.date}"][data-edge="start"]`)?.focus();
  },
  "schedule-reset-times": async (el) => {
    setDraftDay(el.dataset.date, { type: el.dataset.type });
    store.ui.scheduleTimes = null;
    await previewSchedule();
    hooks.rerender();
  },
  "schedule-discard": async () => {
    store.ui.scheduleDraft = { days: {} };
    store.ui.scheduleTimes = null;
    await previewSchedule();
    hooks.rerender();
  },
  "schedule-copy": async () => {
    const days = store.ui.schedule.days;
    for (let i = 0; i < 7; i++) {
      const src = days[i];
      const dst = days[i + 7].date;
      if (!src.is_set) setDraftDay(dst, { type: "unset" });
      else if (src.custom) setDraftDay(dst, { type: src.type, start: src.start, end: src.end });
      else setDraftDay(dst, { type: src.type });
    }
    await previewSchedule();
    hooks.rerender();
    toast(t("schedule.copied"), { undo: false });
  },
  "schedule-apply": async (el) => {
    const h = store.ui.schedule.health[Number(el.dataset.week)];
    const picked = (h.suggestions || []).filter((x) => !el.dataset.id || x.id === el.dataset.id);
    if (!picked.length) return;
    await post("/api/schedule/apply", { items: picked.map((x) => ({ kind: x.kind, date: x.date })) });
    await loadSchedule({ id: store.ui.scheduleWeek });
    hooks.rerender();
    toast(t("schedule.health.applied"));
  },
  "schedule-save": async () => {
    const days = draftList();
    if (!days.length) { toast(t("schedule.nothing")); return; }
    await post("/api/schedule/week", { week_start: store.ui.scheduleWeek, days });
    store.ui.scheduleDraft = { days: {} };
    await loadSchedule({ id: store.ui.scheduleWeek });
    hooks.rerender();
    toast(t("schedule.saved"));
  },

  // ── Stats, Codex, Settings ───────────────────────────────────────────
  "set-period": (el) => { store.ui.statsPeriod = el.dataset.period; hooks.reload(); },
  "toggle-table": (el) => {
    const id = el.dataset.id;
    store.ui.tables = store.ui.tables || {};
    store.ui.tables[id] = !store.ui.tables[id];
    hooks.rerender();
  },
  "toggle-history": () => { store.ui.historyAll = !store.ui.historyAll; hooks.rerender(); },
  "codex-open": () => { store.ui.codexQuery = ""; },
  "propose": (el) => openOverlay({ type: "propose", chapter: el.dataset.chapter || "", returnFocus: el }),
  "toggle-setting": async (el) => {
    const key = el.dataset.key;
    const on = el.getAttribute("aria-checked") !== "true";
    el.setAttribute("aria-checked", String(on));
    await post("/api/settings", { [key]: on });
    toast(t("settings.saved"));
  },
  "backup-done": async () => {
    const res = await post("/api/backup/confirm");
    toast(res.reward ? t("backup.noted", { n: res.reward }) : t("backup.noted_plain"));
  },
  "backup-later": async () => {
    const res = await post("/api/backup/snooze");
    toast(t("backup.snoozed", { date: res.snoozed_until }), { undo: false });
  },
  "backup-off": async () => {
    await post("/api/settings", { tm_reminder: false });
    toast(t("backup.turned_off"), { undo: false });
  },
  "open-time-machine": async () => { await post("/api/backup/open-time-machine"); },
  "reveal-folder": async (el) => {
    const res = await post("/api/storage/reveal", { kind: el.dataset.kind });
    if (!res.opened) { try { await navigator.clipboard.writeText(res.path); toast(t("settings.copied")); } catch { /* no clipboard */ } }
  },
  "history-now": async () => {
    const res = await post("/api/history/run");
    store.ui.storage = res.storage;
    toast(res.history?.ok ? t("settings.history_done") : (res.history?.error || t("common.error")), { error: !res.history?.ok });
    hooks.rerender();
  },
  "backup-now": async () => { await post("/api/backups/create"); toast(t("settings.backup_done")); await hooks.reload(); },
  "restore-backup": (el) => {
    const name = el.dataset.name;
    confirmBox({
      title: t("settings.restore"), body: t("settings.restore_confirm", { name }), confirm: t("settings.restore"),
      onYes: async () => {
        const res = await post("/api/backups/restore", { file_name: name });
        closeOverlay();
        toast(t("settings.restored", { n: res.restored_events ?? 0 }));
        await hooks.reload();
      },
    });
  },
  "sync-now": async () => {
    const res = await post("/api/sync/pull");
    toast(t("settings.synced", { n: res.new_events_processed ?? 0 }));
    await hooks.reload();
  },
  "copy": async (el) => {
    const text = el.dataset.copy || $(el.dataset.target)?.textContent || "";
    try { await navigator.clipboard.writeText(text); toast(t("settings.copied")); } catch { toast(t("common.error"), { error: true }); }
  },
  "trello-import": async () => {
    const res = await post("/api/trello/import", {});
    const n = res.imported_count ?? 0;
    toast(n ? t("settings.trello_imported", { n }) : t("settings.trello_none"));
  },
};

// ── Checkup helpers ─────────────────────────────────────────────────────
const STEPS = ["look", "reflect", "plan", "commit"];

// Weekly Checkup shifts: a draft in the overlay, previewed by the server, saved as one action.
async function previewCheckupShifts(o) {
  const days = Object.entries(o.sched.draft).map(([date, d]) => ({ date, ...d }));
  o.sched.data = days.length
    ? await post("/api/schedule/preview", { week_start: o.sched.week, days })
    : await get(`/api/schedule?week=${o.sched.week}`);
}
async function saveCheckupShifts() {
  const o = currentOverlay();
  if (!o || o.type !== "checkup" || !o.sched) return;
  const days = Object.entries(o.sched.draft).map(([date, d]) => ({ date, ...d }));
  if (!days.length) return;
  await post("/api/schedule/week", { week_start: o.sched.week, days });
  o.sched.draft = {};
  o.sched.saved = null;
  o.sched.data = await get(`/api/schedule?week=${o.sched.week}`);
  toast(t("checkup.shifts_saved"));
}
function collectCheckup() {
  const o = currentOverlay();
  if (!o || o.type !== "checkup") return;
  const reflect = $("#checkup-reflect");
  if (reflect) {
    for (const k of ["worked_note", "blocked_note", "change_note"]) {
      const el = reflect.querySelector(`[name="${k}"]`);
      if (el) o.answers[k] = el.value;
    }
  }
  const plan = $("#checkup-plan");
  if (plan) {
    for (const c of store.state.champions.filter((x) => !x.is_vitality)) {
      const g = plan.querySelector(`[name="goal_${c.id}"]`);
      const m = plan.querySelector(`[name="mode_${c.id}"]`);
      o.plans[c.id] = { ...(o.plans[c.id] || {}), weekly_goal: g ? Number(g.value) : c.weekly_goal, mode: m ? m.value : c.mode };
    }
    const cap = plan.querySelector('[name="capacity"]');
    if (cap) o.capacity = cap.value;
    const mq = plan.querySelector('[name="main_quest_id"]');
    if (mq) o.answers.main_quest_id = mq.value;
  }
}

// ── Forms ────────────────────────────────────────────────────────────────
const clean = (obj) => Object.fromEntries(Object.entries(obj).filter(([, v]) => v !== undefined && !(typeof v === "number" && Number.isNaN(v))));

export const submits = {
  wish: async (form, data) => {
    const res = await post("/api/shop/wish", { name: data.name || "", price: Number(data.price), note: data.note || "" });
    store.ui.shop = res.shop;
    // The view was drawn again with the typed values; empty the live form before the next draw.
    document.querySelectorAll('form[data-submit="wish"] input').forEach((i) => { i.value = ""; });
    hooks.rerender();
    toast(t("rewards.added_toast", { name: res.wish.name }));
    document.getElementById("wa-n")?.focus();
  },
  "wish-edit": async (form, data) => {
    const o = currentOverlay();
    const res = await post("/api/shop/wish/update", { id: o.wish.id, name: data.name || "", price: Number(data.price), note: data.note || "" });
    store.ui.shop = res.shop;
    closeOverlay();
    hooks.rerender();
  },
  outcome: async (form, data) => {
    const o = currentOverlay();
    const res = await post("/api/matches/finish", {
      outcome: o.outcome, note: data.note || "", blocker_note: data.blocker_note || "", complete_task: data.complete_task === "1",
    });
    if (res && res.victory) openOverlay({ type: "victory", victory: res.victory, final: false, actionId: res.action?.id });
    else closeOverlay();
  },
  capture: async (form, data) => {
    const text = (data.text || "").trim();
    if (!text) return;
    const res = await post("/api/quick-capture", { text });
    const c = champById(res.task?.champion_id);
    closeOverlay();
    toast(t("capture.added", { name: c ? c.name : "" }));
  },
  champion: async (form, data) => {
    const o = currentOverlay();
    const body = clean({
      name: data.name?.trim(), role: data.role, banked_section: data.banked_section,
      weekly_goal: data.weekly_goal !== undefined ? Number(data.weekly_goal) : undefined,
      default_duration: data.default_duration !== undefined ? Number(data.default_duration) : undefined,
      color: data.color, icon: data.icon,
    });
    if (!body.name) { toast(t("errors.name_required"), { error: true }); return; }
    if (o.id) {
      const c = champById(o.id);
      if (!c.is_vitality && data.mode) body.mode = data.mode;
      await post("/api/champions/update", { id: o.id, ...body });
      closeOverlay();
      toast(t("champion_form.saved"));
      await hooks.reload();
    } else {
      const res = await post("/api/champions", body);
      closeOverlay();
      toast(res.auto_benched ? t("champions.auto_benched", { name: body.name }) : t("champion_form.created", { name: body.name }));
    }
  },
  quest: async (form, data) => {
    const body = clean({
      title: data.title?.trim(), champion_id: data.champion_id, due_date: data.due_date || null,
      size: data.size, physical_action: data.physical_action || "",
    });
    if (!body.title) { toast(t("errors.title_required"), { error: true }); return; }
    if (data.id) {
      await post("/api/tasks/update", { id: data.id, ...body });
      toast(t("common.saved"));
    } else {
      await post("/api/tasks", { ...body, is_main_quest: data.is_main_quest === "1" });
      toast(t("quests.added"));
    }
    closeOverlay();
    await hooks.reload();
  },
  deadline: async (form, data) => {
    if (!data.title?.trim() || !data.due_date) { toast(t("errors.fields_required"), { error: true }); return; }
    await post("/api/deadlines", {
      title: data.title.trim(), champion_id: data.champion_id, due_date: data.due_date, size: data.size,
      estimate_matches: Number(data.estimate_matches) || undefined, next_action: data.next_action || "",
    });
    closeOverlay();
    toast(t("deadlines.added"));
  },
  node: async (form, data) => {
    await post("/api/nodes/create", { champion_id: data.champion_id, branch_name: data.branch_name, title: data.title });
    closeOverlay();
    await hooks.reload();
  },
  propose: async (form, data) => {
    await post("/api/codex/propose", { what: data.what, why: data.why, chapter_title: data.chapter_title });
    closeOverlay();
    toast(t("codex.proposed"));
    await hooks.reload();
  },
  shutdown: async (form, data) => {
    await post("/api/shutdown", { note: data.note || "" });
    form.reset();
    chime("care");
    toast(t("home.shutdown_done"));
  },
  "year-goal": async (form, data) => {
    await post("/api/settings", { year_goal: (data.year_goal || "").trim() });
    toast(t("season.goal_saved"));
  },
  "trello": async (form, data) => {
    await post("/api/settings", clean({ trello_api_key: data.trello_api_key, trello_token: data.trello_token, trello_list_id: data.trello_list_id, trello_champion_id: data.trello_champion_id }));
    toast(t("settings.saved"));
  },
};

// Select and text controls that save on change.
export const changes = {
  "checkup-plan": () => { collectCheckup(); renderOverlay(true); },
  "stats-champion": (el) => { store.ui.statsChampion = el.value || null; hooks.reload(); },
  setting: async (el) => {
    const key = el.name;
    let value = el.value;
    if (el.type === "number") value = String(Math.max(Number(el.min || 1), Math.min(Number(el.max || 999), Number(value) || 0)));
    await post("/api/settings", { [key]: value });
    toast(t("settings.saved"));
  },
};
changes["schedule-time"] = async (el) => {
  const date = el.dataset.date;
  const shown = store.ui.schedule.days.find((d) => d.date === date);
  const box = el.closest(".sd-times");
  const start = box.querySelector('[data-edge="start"]').value;
  const end = box.querySelector('[data-edge="end"]').value;
  if (!shown || !start || !end) return;
  setDraftDay(date, { type: shown.type, start, end });
  await previewSchedule();
  hooks.rerender();
};
export const inputs = {
  "checkup-plan": () => { collectCheckup(); renderOverlay(true); },
  "codex-search": (el) => { store.ui.codexQuery = el.value; hooks.rerender(); },
};

// A few Embers fly from the button into the project's drawing (Rewards, E2).
function flyGems(from, to) {
  if (!from || !to || document.documentElement.classList.contains("reduce-motion") || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  const a = from.getBoundingClientRect(), b = to.getBoundingClientRect();
  const x0 = a.left + 18, y0 = a.top + a.height / 2, x1 = b.left + b.width / 2, y1 = b.top + b.height * 0.62;
  for (let i = 0; i < 5; i++) {
    const g = document.createElement("span");
    g.className = "gem-fly";
    g.innerHTML = emberGem(16);
    g.style.left = `${x0 - 8}px`;
    g.style.top = `${y0 - 8}px`;
    document.body.appendChild(g);
    const lift = 40 + i * 14, dx = x1 - x0, dy = y1 - y0;
    g.animate([
      { transform: "translate(0, 0) scale(.6)", opacity: 0 },
      { transform: `translate(${dx * 0.45 + (i - 2) * 10}px, ${dy * 0.45 - lift}px) scale(1.1)`, opacity: 1, offset: 0.45 },
      { transform: `translate(${dx}px, ${dy}px) scale(.4)`, opacity: 0.2 },
    ], { duration: 620 + i * 60, delay: i * 55, easing: "cubic-bezier(.3, .7, .4, 1)", fill: "forwards" }).onfinish = () => g.remove();
  }
}

