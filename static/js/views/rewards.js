// Rewards (Revision 5, chunk E1): Embers and the Wishlist.
// Embers come with every LP and CP point. You spend them on real things you buy;
// LP and rank never go down.
import { html, t, store, get, shortDate, longDate, hooks } from "../core.js";
import { ic } from "../components.js";

export async function loadRewards() {
  store.ui.shop = await get("/api/shop");
}

let refreshing = false;
const fmt = (n) => Number(n || 0).toLocaleString("en-US");

export function renderRewards(params = {}) {
  const shop = store.ui.shop;
  const tab = params.id === "world" ? "world" : "wishlist";
  if (!shop) return html`<div class="page"><p class="muted">${t("common.loading")}…</p></div>`;
  // An Undo elsewhere (Cmd+Z, Today's log) changes the balance: fetch the list again.
  if (store.state.embers && store.state.embers.balance !== shop.embers.balance && !refreshing) {
    refreshing = true;
    loadRewards().then(() => hooks.rerender()).finally(() => { refreshing = false; });
  }
  const e = shop.embers;
  return html`
  <div class="page rewards-page">
    <header class="page-head"><div><h1 class="page-title">${t("rewards.title")}</h1><p class="page-sub">${t("rewards.sub")}</p></div></header>
    <section class="ember-hero frame"><div class="frame-in">
      <div class="ember-seal" aria-hidden="true">${ic("ember", "lg")}</div>
      <div class="ember-count">
        <span class="ember-n num" data-tip="${t("rewards.embers_help")}">${fmt(e.balance)}</span>
        <span class="ember-word">${t("rewards.embers")}</span>
      </div>
      <dl class="ember-facts">
        <div><dt>${t("rewards.earned", { n: "" }).trim()}</dt><dd class="num">${fmt(e.earned)}</dd></div>
        <div><dt>${t("rewards.spent", { n: "" }).trim()}</dt><dd class="num">${fmt(e.spent)}</dd></div>
        ${e.per_hour ? html`<p class="hint">${t("rewards.per_hour", { n: e.per_hour })}</p>` : ""}
      </dl>
    </div></section>

    <nav class="camp-tabs" aria-label="${t("rewards.title")}">${["wishlist", "world"].map((k) => html`<a href="#/rewards${k === "world" ? "/world" : ""}" aria-current="${k === tab ? "page" : "false"}">${t(`rewards.tabs.${k}`)}${k === "world" && shop.projects?.built.length ? html` <span class="faint">${shop.projects.built.length}</span>` : ""}</a>`)}</nav>
    ${tab === "world" ? worldTab(shop) : wishTab(shop)}
  </div>`;
}

function wishTab(shop) {
  const e = shop.embers;
  return html`
    <div class="rewards-grid">
      <section class="section wish-col">
        <div class="section-head"><h2 class="section-title">${t("rewards.list")}</h2><span class="section-note">${t("rewards.claim_help")}</span></div>
        ${shop.wishes.length ? html`<div class="wishes">${shop.wishes.map(wishCard)}</div>` : html`<p class="muted wish-empty">${t("rewards.empty")}</p>`}
      </section>
      <aside class="section add-col">
        <form class="wish-add frame quiet" data-submit="wish" autocomplete="off"><div class="frame-in">
          <h2 class="section-title" style="margin-bottom:12px">${t("rewards.add_title")}</h2>
          <div class="field"><label for="wa-n">${t("rewards.name")}</label><input id="wa-n" class="input" name="name" maxlength="${store.rules?.shop?.name_max || 80}" placeholder="${t("rewards.name_ph")}" required></div>
          <div class="field" style="margin-top:12px"><label for="wa-p">${t("rewards.price")}</label>
            <div class="price-input">${ic("ember", "sm")}<input id="wa-p" class="input num" name="price" type="number" inputmode="numeric" min="${store.rules?.shop?.price_min || 1}" max="${store.rules?.shop?.price_max || 100000}" required></div>
            ${e.per_hour ? html`<span class="hint">${t("rewards.per_hour", { n: e.per_hour })}</span>` : ""}</div>
          <div class="field" style="margin-top:12px"><label for="wa-o">${t("rewards.note")}</label><input id="wa-o" class="input" name="note" maxlength="${store.rules?.shop?.note_max || 200}" placeholder="${t("rewards.note_ph")}"></div>
          <button type="submit" class="btn btn-gold" style="margin-top:16px;width:100%">${ic("plus", "sm")}${t("rewards.add")}</button>
        </div></form>
      </aside>
    </div>

    <section class="section">
      <div class="section-head"><h2 class="section-title">${t("rewards.claimed")}</h2></div>
      ${shop.claimed.length ? html`<ol class="claimed-shelf">${shop.claimed.map((w) => html`<li class="claimed-item">
        <span class="mini-stamp" aria-hidden="true">${ic("check", "sm")}</span>
        <span class="grow"><span class="ci-name">${w.name}</span><span class="ci-meta">${t("rewards.claimed_on", { date: shortDate(w.claimed_day) })}${w.hours ? html` · ${t("rewards.hours_of_work", { h: w.hours })}` : ""}</span></span>
        <span class="ci-price num">${ic("ember", "sm")}${fmt(w.price)}</span>
      </li>`)}</ol>` : html`<p class="muted">${t("rewards.claimed_empty")}</p>`}
    </section>`;
}

// ── World projects (E2) ─────────────────────────────────────────────────
function worldTab(shop) {
  const pr = shop.projects || { regions: [], built: [] };
  if (!shop.projects_open || !pr.regions.length) {
    return html`<section class="world-locked frame quiet"><div class="frame-in">${ic("lock")}<p>${t("rewards.world_locked", { date: shop.climb_starts ? longDate(shop.climb_starts) : "" })}</p></div></section>`;
  }
  const bal = shop.embers.balance;
  return html`<p class="page-sub" style="margin:-6px 0 18px">${t("rewards.world_sub")}</p>
    ${[...pr.regions].reverse().map((r) => html`<section class="section project-region">
      <div class="section-head"><h2 class="section-title">${r.name}</h2><span class="section-note">${r.feeling}</span></div>
      <div class="projects">${r.projects.map((p) => projectCard(p, bal))}</div>
    </section>`)}`;
}

function projectCard(p, bal) {
  if (p.done) {
    return html`<article class="project built">
      <div class="pj-top"><span class="pj-size">${t(`rewards.sizes.${p.size}`)}</span><span class="pj-stamp">${ic("check", "sm")}${t("rewards.built_on", { date: shortDate(p.built_day) })}</span></div>
      <h3 class="pj-name">${p.name}</h3>
      <p class="pj-built">${p.built}</p>
    </article>`;
  }
  const steps = (store.rules?.shop?.fund_steps || [100, 500]).filter((n) => n < p.left && n <= bal);
  const rest = p.left <= bal ? p.left : 0;
  const all = !rest && bal > 0 && !steps.includes(bal) ? bal : 0;
  return html`<article class="project">
    <div class="pj-top"><span class="pj-size">${t(`rewards.sizes.${p.size}`)}</span><span class="pj-cost num">${ic("ember", "sm")}${fmt(p.cost)}</span></div>
    <h3 class="pj-name">${p.name}</h3>
    <p class="pj-about">${p.about}</p>
    <div class="wish-meter"><i style="width:${p.pct}%"></i></div>
    <div class="pj-foot">
      <span class="wish-status">${t("rewards.left", { n: fmt(p.left) })}</span>
      <span class="pj-give">
        ${steps.map((n) => html`<button class="btn sm" data-action="project-fund" data-id="${p.id}" data-amount="${n}">${t("rewards.give", { n: fmt(n) })}</button>`)}
        ${rest ? html`<button class="btn sm btn-gold" data-action="project-fund" data-id="${p.id}" data-amount="${rest}">${ic("ember", "sm")}${t("rewards.give_rest", { n: fmt(rest) })}</button>` : ""}
        ${all ? html`<button class="btn sm" data-action="project-fund" data-id="${p.id}" data-amount="${all}">${t("rewards.give_all", { n: fmt(all) })}</button>` : ""}
      </span>
    </div>
  </article>`;
}

function wishCard(w) {
  return html`<article class="wish${w.can_claim ? " ready" : ""}">
    <div class="wish-top">
      <div class="grow"><h3 class="wish-name">${w.name}</h3>${w.note ? html`<p class="wish-note">${w.note}</p>` : ""}</div>
      <div class="wish-price num">${ic("ember", "sm")}${fmt(w.price)}</div>
    </div>
    <div class="wish-meter" role="img" aria-label="${w.progress_pct}%"><i style="width:${w.progress_pct}%"></i></div>
    <div class="wish-foot">
      <span class="wish-status">${w.can_claim ? html`<b>${t("rewards.ready")}</b>` : t("rewards.missing", { n: fmt(w.missing) })}${w.hours ? html`<span class="faint"> · ${t("rewards.price_hours", { h: w.hours })}</span>` : ""}</span>
      <span class="row" style="gap:6px">
        <button class="icon-btn" data-action="wish-edit" data-id="${w.id}" aria-label="${t("rewards.edit")}: ${w.name}">${ic("edit", "sm")}</button>
        <button class="icon-btn" data-action="wish-remove" data-id="${w.id}" aria-label="${t("rewards.remove")}: ${w.name}">${ic("close", "sm")}</button>
        <button class="btn sm ${w.can_claim ? "btn-gold" : ""}" data-action="wish-claim" data-id="${w.id}" ${w.can_claim ? "" : "disabled"}>${ic("ember", "sm")}${t("rewards.claim")}</button>
      </span>
    </div>
  </article>`;
}

export function findWish(id) {
  return store.ui.shop?.wishes.find((w) => w.id === id) || null;
}
