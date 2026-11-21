// Rewards (Revision 5, chunk E1): Embers and the Wishlist.
// Embers come with every LP and CP point. You spend them on real things you buy;
// LP and rank never go down.
import { html, t, store, get, shortDate, hooks } from "../core.js";
import { ic } from "../components.js";

export async function loadRewards() {
  store.ui.shop = await get("/api/shop");
}

let refreshing = false;
const fmt = (n) => Number(n || 0).toLocaleString("en-US");

export function renderRewards() {
  const shop = store.ui.shop;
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
    </section>
  </div>`;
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
