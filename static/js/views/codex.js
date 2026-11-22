// Codex: every rule with live numbers from config/rules.json (section 4q).
import { html, raw, t, store, esc, get, shortDate } from "../core.js";
import { ic } from "../components.js";

export async function loadCodex() {
  store.ui.codex = await get("/api/codex");
}

function chapterText(c) {
  return [c.title, c.one_line, ...(c.how_it_works || []), ...(c.numbers || []).map((n) => `${n.item} ${n.value}`), c.example || ""].join(" \n ");
}

function highlight(text, q) {
  const safe = esc(text);
  if (!q) return raw(safe);
  const re = new RegExp(`(${q.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")})`, "ig");
  return raw(safe.replace(re, "<mark>$1</mark>"));
}

export function renderCodex(params) {
  const data = store.ui.codex;
  const head = html`<header class="page-head"><div><h1 class="page-title">${t("codex.title")}</h1><p class="page-sub">${t("codex.subtitle")}</p></div></header>`;
  if (!data) return html`<div class="page">${head}<p class="muted">${t("common.loading")}…</p></div>`;
  const chapters = data.chapters.filter((c) => c.id !== "changelog");
  const q = (store.ui.codexQuery || "").trim();
  const current = chapters.find((c) => c.id === params.id) || (params.id === "changelog" ? null : chapters[0]);
  const results = q ? chapters.filter((c) => chapterText(c).toLowerCase().includes(q.toLowerCase())) : null;
  return html`
  <div class="page">
    ${head}
    <div class="codex">
      <nav class="codex-nav" aria-label="${t("codex.title")}">
        <label class="search" style="margin-bottom:10px">${ic("search", "sm")}
          <input id="codex-search" class="input" type="search" placeholder="${t("codex.search")}" value="${store.ui.codexQuery || ""}" data-input="codex-search" aria-label="${t("codex.search")}" autocomplete="off"></label>
        ${chapters.map((c, i) => html`<a href="#/codex/${c.id}" aria-current="${!q && current && current.id === c.id}"><span>${i + 1}</span><span>${c.title}</span></a>`)}
        <a href="#/codex/changelog" aria-current="${!q && params.id === "changelog"}"><span>${ic("note", "sm")}</span><span>${t("codex.changelog")}</span></a>
      </nav>
      <div>
        ${results ? searchResults(results, q)
          : params.id === "changelog" ? changelog(data.changelog)
          : current ? chapter(current, chapters) : ""}
      </div>
    </div>
  </div>`;
}

function searchResults(results, q) {
  if (!results.length) return html`<p class="muted">${t("codex.no_results", { q })}</p>`;
  return html`<div class="ledger">${results.map((c) => {
    const line = [c.one_line, ...(c.how_it_works || [])].find((x) => x.toLowerCase().includes(q.toLowerCase())) || c.one_line;
    return html`<a class="ledger-row" href="#/codex/${c.id}" style="text-decoration:none;color:inherit" data-action="codex-open">
      <div class="grow"><div class="l-title">${highlight(c.title, q)}</div><div class="l-meta" style="font-size:13.5px">${highlight(line, q)}</div></div>${ic("right", "sm")}</a>`;
  })}</div>`;
}

function chapter(c, all) {
  const byId = Object.fromEntries(all.map((x) => [x.id, x]));
  const i = all.findIndex((x) => x.id === c.id);
  const prev = all[i - 1], next = all[i + 1];
  return html`<article class="chapter codex-page">
    <div class="codex-kicker">${t("codex.chapter_of", { n: i + 1, total: all.length })}</div>
    <h2>${c.title}</h2>
    <p class="lead">${c.one_line}</p>
    ${c.how_it_works && c.how_it_works.length ? html`<h3>${t("codex.how")}</h3><ol>${c.how_it_works.map((x) => html`<li>${x}</li>`)}</ol>` : ""}
    ${c.numbers && c.numbers.length ? html`<h3>${t("codex.numbers")}</h3><table>${c.numbers.map((n) => html`<tr><td>${n.item}</td><td>${n.value}</td></tr>`)}</table>` : ""}
    ${c.example ? html`<h3>${t("codex.example")}</h3><blockquote>${c.example}</blockquote>` : ""}
    ${c.related && c.related.length ? html`<h3>${t("codex.related")}</h3><div class="chips">${c.related.filter((r) => byId[r]).map((r) => html`<a class="chip gold" href="#/codex/${r}">${byId[r].title}</a>`)}</div>` : ""}
    <nav class="codex-turn" aria-label="${t("codex.title")}">
      ${prev ? html`<a class="turn prev" href="#/codex/${prev.id}"><span class="turn-dir">${ic("left", "sm")}${t("codex.prev")}</span><span class="turn-title">${prev.title}</span></a>` : html`<span></span>`}
      ${next ? html`<a class="turn next" href="#/codex/${next.id}"><span class="turn-dir">${t("codex.next")}${ic("right", "sm")}</span><span class="turn-title">${next.title}</span></a>` : html`<span></span>`}
    </nav>
    <div class="row" style="margin-top:22px;gap:10px"><button class="btn btn-ghost sm" data-action="propose" data-chapter="${c.title}">${ic("edit", "sm")}${t("codex.propose")}</button></div>
  </article>`;
}

function changelog(entries) {
  return html`<article class="chapter">
    <h2>${t("codex.changelog")}</h2>
    <p class="lead">${t("codex.changelog_lead")}</p>
    ${entries && entries.length ? html`<div class="ledger" style="margin-top:16px">${entries.map((e) => html`<div class="hist-row" style="grid-template-columns:92px 1fr">
      <span class="when">${e.date ? shortDate(e.date) : ""}</span><span><b>${e.rule_name}</b>${e.reason ? html`<br><span class="muted">${e.reason}</span>` : ""}</span></div>`)}</div>`
      : html`<p class="muted" style="margin-top:16px">${t("codex.changelog_empty")}</p>`}
    <div class="row" style="margin-top:30px"><button class="btn sm" data-action="propose" data-chapter="Codex">${ic("edit", "sm")}${t("codex.propose")}</button></div>
  </article>`;
}
