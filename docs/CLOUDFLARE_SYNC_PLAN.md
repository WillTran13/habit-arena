# Habit Arena: phone web app and Cloudflare sync (build plan)

Status: **plan, not built yet.** Written November 26, 2026.
Owner: Will. Builder: Claude.
Before the build starts, Will does the steps in `CLOUDFLARE_CHECKLIST.md`.

**Update, November 27, 2026:** the phone side is planned in `PHONE_WEB_APP_PLAN.md`. That plan runs the same engine on the phone and adds alerts. Its section 11 lists what it changes here (the summary upload becomes optional, new alert routes, a CSP change).

This plan follows the project rules in `CLAUDE.md`: numbers go in `config/rules.json`, words go in
`locales/en.json`, the event log is the source of truth, tests come first, and every working step
gets its own commit. When Will approves this plan, Claude adds it to `SPEC.md` as a new section
(4u) before writing code.

---

## 0. The plan in one minute

- The phone gets a real web app at **https://arena.willatran.com**. You add it to the Home Screen,
  and it opens like a normal app, with a live timer in the Mac's style.
- A small **Cloudflare Worker** (a program that runs on Cloudflare's servers) and a **D1 database**
  (Cloudflare's SQLite database) hold the shared copy. Both the Mac and the phone read and write it.
- **Everything is encrypted on your device before it leaves.** Cloudflare stores only scrambled data.
- The Mac keeps a full plain copy and still runs the scoring engine. iCloud Drive, the private
  Git repo and Time Machine keep backups.
- **Cost: $0.** The Cloudflare account has no payment method, so it cannot charge you.
  A typical day uses about 2–4% of the free limits.

---

## 1. Goals and non-goals

| Goals | Non-goals |
|---|---|
| G1. The phone app looks and works like an app, with a live timer. | Scores calculated on the phone. The engine stays on the Mac. |
| G2. One shared, up-to-date copy for the Mac and the phone. | Logging on the phone without internet (Will's choice). One exception: finishing a match that is already running. |
| G3. Cloudflare, or anyone else, cannot read your personal data. | Other users, Android, an App Store app. |
| G4. No data is lost when a device is offline, closed, or a request fails. | Live sync through iCloud (a web page cannot reach iCloud). |
| G5. $0, with a lot of room in the free limits. | |
| G6. Everything can be rebuilt from backups if Cloudflare goes away. | |

---

## 2. Decisions

### 2.1 Already decided

| Topic | Choice | Reason |
|---|---|---|
| Backend | Cloudflare Workers + D1, free plan | The research report's first pick: one main database, so every read gets the latest write. Roomy free limits. |
| Address | `arena.willatran.com` | Will's choice. A subdomain is a separate "origin" from the portfolio. (An origin is the part of the address the browser uses to keep sites apart.) |
| Shared copy | D1 holds the full event log, encrypted. The Mac holds the full plain log. | Both devices see the same data. The Mac can rebuild D1 at any time. |
| Scoring | Stays on the Mac | One engine, already tested against the Python answer key. |
| Phone with no internet | Read-only. It shows "Connect to log." Finishing a running match is saved and sent later. | Will's choice. A match's end time must not be lost. |
| Mac with no internet | Keeps working, shows a yellow warning, sends the actions later | Will's choice. |
| iCloud Drive | Backup only | iCloud has no web access. |
| KV storage | Not used | KV can return old values for up to 60 seconds. D1 does not. |
| Cloudflare Access | Not used at the start | The Zero Trust setup asks for payment details, even on the Free plan. The plan uses its own login instead (section 5.3). |

### 2.2 Open: Will answers. If he doesn't, Claude uses the default.

| # | Question | Default |
|---|---|---|
| O1 | How long do we keep Scriptable as a fallback after the switch? | 7 days |
| O2 | How much history does D1 keep? | All of it, encrypted. The oldest year moves out at 400 MB (section 15). |
| O3 | When does the phone ask for Face ID? | Once every 12 hours |
| O4 | Do we build end-of-match alerts (web push)? | Yes, in phase 6 |
| O5 | Do we add Cloudflare Access as an extra login layer? | No. It needs a card on file, even though the Free plan isn't charged. |
| O6 | Do we keep a recovery copy of the encryption key in the Passwords app? | Yes, in the Passwords app only |

---

## 3. How it fits together

```
 iPhone: Home Screen web app                 Mac: Habit Arena app (Swift)
  - live timer, logging, stats                - full event log (plain)
  - encrypts before sending                   - scoring engine + SQLite
  - key: stored in the phone, cannot          - key: in the Keychain
    be copied out                             - encrypts before sending
          |  HTTPS + phone token                     |  HTTPS + Mac token
          v                                          v
   arena.willatran.com  ->  Cloudflare Worker (API + the app's files)
                                   |
                                   v
                 D1 database "habit-arena": encrypted events,
                 encrypted summary, device list (token hashes only)

 Backups, made by the Mac only: iCloud Drive daily copy, private Git repo nightly, Time Machine
```

**What happens when you log something on the phone**
1. The phone fetches the latest state.
2. You tap an action. The phone builds the event line and encrypts it.
3. The phone sends it with its token. The Worker saves it and gives it the next number (`seq`).
4. The Mac fetches events after its last `seq`, decrypts them and writes them to `events/web.jsonl`.
5. The Mac calculates the new scores, encrypts the summary and uploads it, tagged with the `seq` it was built from.
6. The phone shows the new summary.

**What happens when you log something on the Mac**
1. The Mac writes the event to its own log first, the same as today.
2. It puts the encrypted event in its outbox and sends it.
3. The event leaves the outbox only after the Worker confirms it.

---

## 4. Where your data lives

| Place | What | Readable by | Purpose |
|---|---|---|---|
| Mac data folder | Full event log, plain | You (protected by FileVault and your Mac login) | The main copy and the scoring engine |
| Cloudflare D1 | All synced events and the summary, encrypted | Nobody without the key | The shared, up-to-date copy |
| Phone app storage | Token, key (cannot be copied out), last encrypted summary | The phone app only | Fast start, freshness label |
| iCloud Drive | Daily backup of the log | You. With Advanced Data Protection on, Apple cannot read it either. | Backup |
| Private Git repo | Nightly copy of the log | You | Backup |
| Time Machine | The whole Mac | You | Backup |

---

## 5. Security design

### 5.1 What we protect, and against whom

| # | Threat | Guard |
|---|---|---|
| T1 | Cloudflare staff, a court order or a breach reads the stored data | End-to-end encryption (5.2). The key never reaches Cloudflare. |
| T2 | A stranger finds the address and sends requests | Per-device tokens, a lockout after failed tries, a role check on each request (5.3, 5.4) |
| T3 | Your phone is stolen | iPhone passcode and Face ID, the app's Face ID unlock, remove the phone from the Mac, change the key (5.9) |
| T4 | Your Mac is stolen | FileVault, the token and key in the Keychain, remove the Mac's token from the dashboard (5.9) |
| T5 | A script gets injected into the page (XSS) and steals data | A strict Content Security Policy, no third-party code, all your text shown as plain text (5.5) |
| T6 | The deploy token leaks | A token with only the needed rights, kept in the Keychain, with an end date (5.6) |
| T7 | A secret gets committed to the public GitHub repo | Secrets live only in the Keychain or as Worker secrets. `.gitignore` rules and a secret scan in `./build.sh verify` (section 18). |
| T8 | Someone listens on the network | HTTPS only, HSTS, TLS 1.2 or newer |
| T9 | Someone hijacks the DNS or takes over a subdomain | 2FA on Cloudflare and the registrar, DNSSEC, no wildcard records, registrar lock (section 6) |
| T10 | Search engines index the app | `noindex` header, `robots.txt`, and no data without a login |
| T11 | Someone takes over the Cloudflare account | 2FA plus saved recovery codes. Even then, the data stays encrypted. If they delete it, D1 Time Travel or a rebuild from the Mac brings it back. |

### 5.2 Layer 1: encryption on the device (end to end)

- **The data key:** 32 random bytes, made on the Mac with CryptoKit.
  - Mac: kept in the Keychain as "this device only" (it doesn't sync through iCloud Keychain).
  - Phone: imported during pairing as a Web Crypto AES-GCM key marked "not extractable". The page can use it, but it can never read the raw key out.
  - Recovery copy (O6): one copy in the Passwords app, if Will keeps the default.
- **The cipher:** AES-256-GCM, with a new random 12-byte nonce for every message. (A nonce is a one-time number. GCM also detects any change to the data.)
- **The envelope** (what D1 stores in the `envelope` column):
  ```json
  {"v":1,"k":"k1","n":"<12-byte nonce, base64url>","c":"<ciphertext + tag, base64url>"}
  ```
- **Bound data (AAD):** `"ha1|" + event_id + "|" + device_label + "|" + kind`. With this, nobody can move an envelope to another row or another device without the check failing.
- **The plaintext:** the exact event line as it appears in `events/<device>.jsonl`. It starts with a 4-byte length and is padded with zero bytes up to the next size step: 512, 1,024, 2,048, 4,096 or 8,192 bytes. So the size doesn't give away the event type.
- **The summary** is encrypted the same way, with `kind = "summary"`.
- **Test vectors:** `contract/crypto/vectors.json` holds a fixed key, nonces and plaintexts with the expected envelopes. The Swift tests and the JavaScript tests must both pass them: each side encrypts, and each side decrypts the other's output.
- **Changing the key:** make a new key (`k2`), re-encrypt everything from the Mac's log (`relay-rebuild`), and pair the phone again. Old envelopes are deleted.

### 5.3 Layer 2: device login

**Tokens**
- Each device gets a random 256-bit token. The Worker stores only its SHA-256 hash, so the database alone doesn't reveal any token.
- The Mac's token: made on the Mac by `./build.sh relay-setup`. The token goes into the Keychain, and its hash goes into D1 through `wrangler d1 execute`. There is no open "sign up" route on the server.
- Roles: the Mac is the **owner**. It can pair a phone, remove devices, upload the summary and erase everything. The phone is a **member**. It can send and read events, read the summary and set alerts.

**Pairing the phone** (done once, inside the Home Screen app, never in a Safari tab)
1. Mac: Settings → Phone → **Pair a phone**. The Mac makes a one-time code (128 bits) and sends only its hash to the Worker. The code works for 120 seconds and allows 3 tries.
2. The Mac shows a QR code with the address, the one-time code and the data key. It appears only on the Mac screen, closes after 120 seconds, and never goes to the server.
3. Phone: the app scans the QR code with the camera, using a QR reader bundled with the app. Fallback: type the code and the key by hand.
4. The phone sends the one-time code. The Worker checks the hash, the time and the number of tries. It creates the phone's device record and returns the phone's token once.
5. The phone stores the token and the key. It then asks to set up Face ID (a passkey, which is WebAuthn).
6. The Mac shows "Phone paired" and adds the phone to its device list, with a **Remove** button.

**Face ID unlock on the phone (O3)**
- Opening the app asks for Face ID when the last unlock is older than 12 hours.
- The Worker checks the passkey and gives out a session token that lasts 12 hours. API calls from the phone use the session token. The device token is only used to start a session.
- Library: `@simplewebauthn/server` on the Worker and `@simplewebauthn/browser` in the app, bundled into the app's files (not loaded from a CDN). Phase 0 tests this.

### 5.4 Layer 3: the Worker's own guards

- Every `/api` route needs a valid token, except pairing finish and the passkey login steps.
- The Worker takes the device from the token, never from the request body.
- Input checks:
  - At most 100 events per request.
  - At most 256 KB per request.
  - At most 16 KB per envelope.
  - `event_id` must be a version-4 UUID.
  - Anything else gets `400`.
- Only prepared statements with bound values. No SQL is ever built from strings.
- `INSERT ... ON CONFLICT(event_id) DO NOTHING`, so a resent event never makes a duplicate.
- Each request's writes go in one `db.batch()`. A batch saves completely or not at all.
- Lockout: 10 failed logins from one network address in 15 minutes gives `429` for 15 minutes.
  - The address is stored only as a salted hash. The salt is a Worker secret.
  - The Mac and the phone have separate tokens, so a lockout on one doesn't block the other.
- The summary only moves forward: an upload with an older `built_from_seq` than the stored one gets `409`.
- No CORS headers. Pages on other sites cannot read the answers. The phone app runs on the same origin, so it doesn't need CORS.
- Every API answer has `Cache-Control: no-store`.
- Error answers say only an error code. They never include internal details.
- Logs: the Worker never logs request bodies, headers or tokens. Workers Logs stay off, or record only the status code and route.
- Unknown routes return `404`. Wrong methods return `405`.

### 5.5 Layer 4: hardening the web app

Headers on every answer (from the `_headers` file and the Worker):

```
Content-Security-Policy: default-src 'none'; script-src 'self'; style-src 'self';
  img-src 'self' data: blob:; font-src 'self'; connect-src 'self'; manifest-src 'self';
  worker-src 'self'; media-src 'self' blob:; frame-ancestors 'none'; base-uri 'none';
  form-action 'none'; upgrade-insecure-requests
Strict-Transport-Security: max-age=63072000
X-Content-Type-Options: nosniff
Referrer-Policy: no-referrer
Permissions-Policy: camera=(self), microphone=(), geolocation=(), payment=(), usb=()
Cross-Origin-Opener-Policy: same-origin
Cross-Origin-Resource-Policy: same-origin
X-Robots-Tag: noindex, nofollow
```

- No inline scripts and no third-party scripts: no analytics, no CDN, no Google Fonts. The fonts are the Mac app's OFL fonts, hosted on the same origin.
- Your own text (quest names, captures, Champion names) always goes in with `textContent`, never `innerHTML`. A test checks that no file uses `innerHTML`.
- HSTS goes on `arena.willatran.com` only. Not on the main domain, and no "preload".
- The service worker caches only the app's own files, marked with a version. It never caches `/api` answers.
- The app runs only as a Home Screen app. In a normal Safari tab, it shows "Add to Home Screen first" and stores nothing.
- Your data never goes in the address bar or a URL query.

### 5.6 Layer 5: accounts and secrets

| Secret | Where it lives | Never put it in |
|---|---|---|
| Cloudflare password and 2FA recovery codes | The Passwords app | Chat, email, notes, the repo |
| Cloudflare deploy token (limited rights, ends after 6 months) | Mac Keychain item `habit-arena-cloudflare` | The repo, shell history, chat |
| Mac device token | Mac Keychain | Anywhere else. The server has only its hash. |
| Phone device token and session token | The phone app's storage | URLs, logs, screenshots |
| Data key | Mac Keychain, the phone (cannot be copied out), the Passwords app (O6) | Cloudflare, plain iCloud files, the repo, chat |
| Lockout salt, alert (VAPID) private key | Worker secrets, sent from the Mac without printing them | The repo |

- The deploy token is read from the Keychain only while a `./build.sh relay-*` command runs. It is never written to a file.
- `wrangler.jsonc` has no account ID. The D1 database ID is not a secret, but the account ID still stays out of the public repo.
- Claude never sees any token or key. Will makes and stores them himself (checklist).

### 5.7 What Cloudflare can still see (being honest)

| Visible to Cloudflare | How we reduce it |
|---|---|
| That a device talks to `arena.willatran.com`, and when | Not avoidable. The Mac checks on a fixed timer, so request times say little. |
| How many events, and the size step of each | Padding to size steps |
| Two device labels: `mac`, `phone` | No names or models |
| The hour each event arrived | Stored rounded to the hour |
| The alert time of a match (phase 6 only) | Only the time. The alert text is plain "Match done", with no Champion names. |

Cloudflare cannot see: what you did, Champion names, quests, captures, mood, sleep, scores or notes.

### 5.8 What never leaves the Mac

- The Mac sends **only event types on an allow list** (`config/rules.json` → `sync.event_types`).
  Any new or unknown type stays on the Mac until it is added on purpose. A test fails if an event
  type is missing from both the allow list and the stay-local list.
- These always stay on the Mac:
  - Settings events that carry the Trello key or token, or any other key
  - Backup and Git settings
  - File paths
  - Writer-lock records
  - iCloud folder names
- The summary for the phone includes only what the phone shows.
- In Phase 1, Claude lists every real event type from `contract/` and the engine code. Will confirms the allow list before any real data moves.
- The public repo has no personal data: fixtures and screenshots use the demo case only. The same rule applies today.

### 5.9 What to do if something goes wrong

| Event | Steps |
|---|---|
| Phone lost or stolen | 1. On the Mac: Settings → Phone → Remove the phone. 2. Settings → Phone → **Change key**. This re-encrypts everything and pairs a new phone. 3. Optional: erase the phone with Find My. |
| Mac lost or stolen | 1. Delete the Mac's token in the Cloudflare dashboard (Claude gives the one-line command). 2. Set up the new Mac from backups. 3. Run `relay-setup` and change the key. |
| Deploy token may have leaked | 1. Delete the token in the dashboard (My Profile → API Tokens). 2. Make a new one and store it in the Keychain. |
| Strange activity (unknown device, many errors) | 1. On the Mac: Settings → Phone → **Stop syncing**. 2. Check the device list. 3. Change the key. 4. Change the Cloudflare password. |
| Locked out of the Cloudflare account | Use the 2FA recovery codes. The Mac keeps working offline in the meantime, and nothing is lost. |
| Data key lost | Make a new key. Re-upload from the Mac's log (`relay-rebuild`). Pair the phone again. |

---

## 6. Setting up arena.willatran.com

Goal: Cloudflare runs the DNS for `willatran.com`. The portfolio stays on GitHub Pages, unchanged.
`arena` is the Worker. (Will's steps are in the checklist, part E.)

| Record | Type | Value | Proxy |
|---|---|---|---|
| `willatran.com` | A ×4 | 185.199.108.153, .109.153, .110.153, .111.153 (GitHub Pages) | **DNS only** (grey cloud) |
| `www` | CNAME | `<github-user>.github.io` (copy it from the registrar) | **DNS only** |
| Email (MX, SPF TXT) | as before | Copy every record, or switch to Cloudflare Email Routing (free) | DNS only |
| GitHub verification TXT, if there is one | TXT | Copy it exactly | — |
| `arena` | Made by Cloudflare when the Worker's Custom Domain is added | Worker | Proxied (automatic) |

Settings:
- No wildcard (`*`) record.
- Remove records nobody uses.
- After the zone is active, turn DNSSEC on: in Cloudflare, then add the DS record at the registrar.
- SSL/TLS: Always Use HTTPS on, minimum TLS 1.2.
- **Bot Fight Mode and "Under Attack" mode stay off.** They would block the Mac app, which is not a browser. The Mac app sends a clear `User-Agent: HabitArena-Mac/<version>`.
- Worker config: `workers_dev = false` and `preview_urls = false` for production, so the app answers only on `arena.willatran.com`.
- Staging Worker: `habit-arena-staging` on `workers.dev`. Demo data only, and its own D1 database and secrets.

---

## 7. Data model (D1)

`relay/migrations/0001_init.sql`:

```sql
CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);   -- schema version, key id
CREATE TABLE devices (
  id TEXT PRIMARY KEY,               -- random, "dev_" + 16 hex
  label TEXT NOT NULL CHECK (label IN ('mac','phone')),
  role TEXT NOT NULL CHECK (role IN ('owner','member')),
  token_hash TEXT NOT NULL UNIQUE,   -- SHA-256 hex of the device token
  created_at INTEGER NOT NULL,
  last_seen_hour INTEGER,
  revoked_at INTEGER
);
CREATE TABLE events (
  seq INTEGER PRIMARY KEY AUTOINCREMENT,
  event_id TEXT NOT NULL UNIQUE,     -- random UUID; says nothing about the event
  device_id TEXT NOT NULL REFERENCES devices(id),
  envelope TEXT NOT NULL,            -- encrypted, padded
  received_hour INTEGER NOT NULL     -- server time, rounded to the hour
);
CREATE TABLE summary (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  built_from_seq INTEGER NOT NULL,
  envelope TEXT NOT NULL
);
CREATE TABLE pairings (code_hash TEXT PRIMARY KEY, expires_at INTEGER NOT NULL,
                       attempts INTEGER NOT NULL DEFAULT 0, used_at INTEGER);
CREATE TABLE passkeys (credential_id TEXT PRIMARY KEY, device_id TEXT NOT NULL,
                       public_key TEXT NOT NULL, sign_count INTEGER NOT NULL, created_at INTEGER NOT NULL);
CREATE TABLE sessions (token_hash TEXT PRIMARY KEY, device_id TEXT NOT NULL, expires_at INTEGER NOT NULL);
CREATE TABLE auth_failures (ip_hash TEXT NOT NULL, window_start INTEGER NOT NULL,
                            count INTEGER NOT NULL, PRIMARY KEY (ip_hash, window_start));
```

- One event costs about 2 rows written: the row, plus the `event_id` index.
- `event_id`: the event's own ID if the line has one. If not, a UUID made from a hash of the line (version 5, with a fixed namespace), so the same line always gets the same ID. Phase 1 checks what the real lines contain.
- The phone's events become `events/web.jsonl` on the Mac. The Mac app is the only program that writes that file.

---

## 8. API (base `https://arena.willatran.com/api/v1`)

| Route | Who | Request | Answer |
|---|---|---|---|
| `POST /events` | Mac, phone | `{events:[{event_id, envelope}]}` | `{accepted:[{event_id, seq}], duplicates:[event_id], latest_seq}` |
| `GET /events?after=N&limit=500` | Mac, phone | — | `{events:[{seq, event_id, device, envelope}], latest_seq, more}` |
| `GET /state` | Mac, phone | — | `{latest_seq, summary:{built_from_seq, envelope} or null, server_time, mac_last_seen_hour}` |
| `PUT /summary` | Mac (owner) | `{built_from_seq, envelope}` | `200`, or `409` if it is older than the stored summary |
| `POST /pair/start` | Mac (owner) | `{code_hash}` | `{expires_at}` |
| `POST /pair/finish` | New phone, no token | `{code}` | `{device_token}`, given once |
| `POST /passkey/register/options`, `/passkey/register`, `/passkey/login/options`, `/passkey/login` | Phone | WebAuthn data | `{session_token, expires_at}` |
| `GET /devices`, `DELETE /devices/:id` | Mac (owner) | — | List, or removed |
| `GET /health` | Mac (owner) | — | `{event_count, db_bytes, schema_version}` |
| `POST /alerts` (phase 6) | Phone, Mac | `{fire_at}` | `200` |
| `POST /erase` | Mac (owner) | `{confirm:"ERASE ALL"}` | Removes events and the summary |

Error codes:

| Code | Meaning |
|---|---|
| `400` | `bad_input` |
| `401` | `unauthorized` |
| `403` | `forbidden` (wrong role) |
| `404` | Unknown route |
| `409` | `conflict` |
| `413` | `too_large` |
| `429` | `too_many` (lockout) |

A Cloudflare error page (for example error 1027, the daily limit) is not JSON. The apps treat any non-JSON answer as "limit or outage: try again later".

---

## 9. Sync rules

All numbers go in `config/rules.json` → `sync`.

| Rule | Value |
|---|---|
| Mac checks for new events | Every 30 s while the app runs. Every 5 minutes when the Mac has been idle for 10 minutes. |
| Phone checks | When it opens, after every action, and every 15 s while it is on screen |
| Retry waits | 5 s, 15 s, 60 s, then every 5 minutes, with a little randomness added |
| Mac says "offline" | The last good sync is older than 60 s, or the network is down |
| Clock check | If the device clock differs from `server_time` by more than 120 s, warn and block logging |

1. **Outbox first.** The Mac writes to its log, then to the outbox, then sends. An event leaves the outbox only after the Worker answers with its `seq`. The outbox is a local file in Application Support, not in iCloud.
2. **Fetching.** Each device remembers the last `seq` it saw and asks for `after=N`. This reads only new rows.
3. **Freshness on screen.**
   - Every screen shows "Synced 14:32".
   - Mac, offline: a yellow bar saying "Offline: 3 actions not shared yet. Connect to Wi-Fi."
   - Phone, offline: grey numbers and "Not up to date (last sync 09:10). Connect to log."
4. **Summary freshness.** The phone shows a number as current only when `summary.built_from_seq` covers every event. Otherwise it shows "Score updating…" next to the numbers that will change.
5. **One running match.** Before starting a match, a device fetches the newest events. If a match is already running on the other device, it shows that match and doesn't start a second one. If both devices start within seconds, the engine's existing two-device rule decides.
6. **Phone exception.** Ending a running match with no internet saves the real end time in a small phone outbox. The phone shows "1 action waiting to send".
7. **Stop switch.** Mac: Settings → Phone → **Stop syncing**. This stops every request to Cloudflare at once, and the Mac works locally.
8. **Erase.** Mac: Settings → Phone → **Erase Cloudflare copy**. It asks you to type `ERASE ALL` and removes everything from D1. The Mac's copy stays.

---

## 10. The phone web app

- **Screens:**
  - Pair
  - Unlock (Face ID)
  - Today: start a match, quests, care, mood, capture
  - Match: a live ring timer in the Mac's style
  - Stats, from the summary
  - Settings: sync status, alerts, unpair
- **Look:** the Mac's design tokens (navy, gold, teal) and the same OFL fonts, hosted with the app. Reduce Motion is respected.
- **Timer:** calculated from the match's start time, so it needs no network while it runs. Optional: Screen Wake Lock keeps the screen on during a match.
- **Storage:** IndexedDB (the browser's built-in database). Home Screen web apps are exempt from Safari's 7-day storage deletion.
- **Updates:** a new version shows "Update ready — tap to reload". The app never reloads in the middle of a match.
- **Words and numbers:** `locales/en.json` (`web.*`) and `config/rules.json`. A build step copies only the parts the phone needs into the app's files, the same way `make_config.py` does for Scriptable today.
- **Code:** plain JavaScript modules, no framework. The only outside code: a QR reader and SimpleWebAuthn (browser), both bundled with the app and listed in `relay/THIRD_PARTY.md` with their licenses.
- **Alerts (phase 6):** web push for Home Screen web apps (iOS 16.4 or newer). You turn it on with one tap in Settings. A Durable Object alarm sends "Match done" at the end time. The message never includes Champion names.

---

## 11. Changes in the Mac app

- `ArenaCore/Sync/`:
  - `RelayClient`: URLSession with no cookies and no cache, and the host fixed to `arena.willatran.com`
  - `Outbox`
  - `Envelope`: CryptoKit AES-GCM
  - `KeychainItem`
  - `SyncService`: the timers, retries and status
- Settings → **Phone**:
  - Pair a phone
  - Devices, with Remove
  - Sync status and usage
  - Change key
  - Stop syncing
  - Erase Cloudflare copy
- The yellow offline bar and the red "Sync stopped: <reason>" bar.
- `events/web.jsonl` is read by the engine like any other device file. It goes into the contract tests and a new parity case.
- If the app runs in the App Sandbox: add the `network.client` entitlement. A free Personal Team allows it. Phase 3 checks this.
- New `./build.sh` modes:
  - `relay-test`: Worker tests, run on the Mac
  - `relay-deploy-staging`
  - `relay-deploy`: production, only after Will says yes
  - `relay-setup`
  - `relay-migrate`
  - `relay-verify`
  - `relay-rebuild`
  - `relay-erase`

---

## 12. Moving the existing data (migration)

Claude builds and tests the migration on the demo case and the staging Worker. **Will runs it on
his real data**, after a dry run.

1. **Before:** checklist part A (backups) is done. Production is deployed. `relay-setup` is done. The staging rehearsal passed.
2. **Freeze:** stop logging in Scriptable. Open the Mac app and let it read `iphone.jsonl`.
3. **Dry run:** `./build.sh relay-migrate --dry-run`. It shows, for each device, how many events will go up and how many stay local. Nothing is sent.
4. **Move:** `./build.sh relay-migrate`.
   - Sends encrypted batches of 100.
   - Can resume where it stopped.
   - Stops before 60,000 rows written in one day and goes on the next day. This only matters for a very large history.
   - The local files are opened read-only.
5. **Check:** `./build.sh relay-verify`.
   - Downloads everything and decrypts it.
   - Compares every event ID and the SHA-256 of every line with the local log.
   - Rebuilds a scratch database from the downloaded events and compares its numbers with the Mac's.
   - Prints PASS or FAIL.
6. **Phone:** pair the phone. Check that its numbers match the Mac's.
7. **If anything fails:** run `./build.sh relay-erase`. Nothing local changed. Fix the problem and run it again. Scriptable still works.

---

## 13. Backups, and if everything fails

| Problem | What you do | What you lose |
|---|---|---|
| Cloudflare is down for a while | Nothing. The Mac works offline, and the phone says "Connect to log". | Phone logging until it is back |
| Cloudflare free plan ends or the account is lost | Mac: Stop syncing. Go back to Scriptable (kept in `archive/` and in iCloud). | Nothing on the Mac |
| D1 wiped by mistake | D1 Time Travel restores it (7 days on the Free plan), or `relay-rebuild` from the Mac | Nothing |
| The Mac dies | Restore the log on a new Mac from the iCloud daily copy, the Git repo or Time Machine. With the recovery key (O6), also pull from D1 any events newer than the backup. Then `relay-setup` and pair the phone. | Nothing with O6. Without O6, events newer than the last backup. |
| Bad data from a bug | Events are only ever added. Undo is an event. D1 Time Travel and the Mac backups give earlier states. | Nothing |

- The existing nightly backup also includes `events/web.jsonl`.
- A monthly check on staging rebuilds the relay from the demo case and compares the numbers.

---

## 14. Edge cases

| Area | Case | What happens |
|---|---|---|
| Network | Mac closes while sending | The outbox keeps the event and sends it at the next start. The event ID prevents a duplicate. |
| Network | The answer is lost after the server saved the event | The retry sends it again. The server answers "duplicate". The outbox clears it. |
| Network | Phone has no signal | Read-only screen. Only "end match" is saved for later. |
| Network | Mac offline for days | The outbox grows and the yellow bar stays. Everything is sent later. |
| Network | Wi-Fi with a sign-in page (hotel, café) | The answer isn't valid JSON, so the app treats it as offline. Nothing is sent to the wrong place. |
| Devices | Match running on the Mac, phone opened | The phone shows the running match and its timer. It can end it. |
| Devices | Both devices start a match at the same moment | The engine's two-device rule decides. The other device shows the result. |
| Devices | Same action tapped twice | The button is disabled until the server confirms. The event ID blocks a duplicate. |
| Devices | App opened in a Safari tab instead of from the Home Screen | It shows "Add to Home Screen first". No pairing, no storage. |
| Devices | Home Screen app deleted | Its storage is gone. Pair again. Nothing is lost on the Mac or in D1. |
| Devices | iPhone storage is full | The app shows "Storage full" and stops logging rather than losing data. |
| Time | Phone or Mac clock is wrong | A difference over 120 s gives a warning and blocks logging. |
| Time | Day boundary (04:00) or a time-zone trip | Events carry UTC time. The engine applies the 04:00 rule, as today. Phase 1 confirms the line format. |
| Time | Summer time change | Same as today: the engine works in UTC and local rules. |
| Data | Summary uploads arrive out of order | The older one gets `409`, so only newer summaries win. |
| Data | An event type the phone doesn't know | The phone ignores it. The Mac still scores it. |
| Data | A new event type is added later | It stays on the Mac until it is added to the allow list on purpose. A test enforces this. |
| Data | Changing the app's data format later | `meta.schema_version` plus D1 migrations. The envelope has its own `v`. |
| Data | Old phone app version after an update | The API path has a version (`/api/v1`). An old app gets "Update ready". |
| Free plan | Daily limit reached | Requests fail until 00:00 UTC (4 pm in winter, 5 pm in summer in California). The outbox keeps everything. The bar says "Cloudflare daily limit; resets at 4 pm". |
| Free plan | Processor limit (10 ms per request) | Small batches. The alert step is measured in phase 6. |
| Free plan | Database reaches 400 MB (80% of the 500 MB limit) | Health check warning. The oldest year is removed from D1. It stays on the Mac and in backups. |
| Free plan | Cloudflare changes the free plan | A yearly check. Stop syncing and go back to Scriptable if needed. Nothing is lost. |
| Security | Wrong token many times | `429` for 15 minutes from that network address |
| Security | Someone replays an old request | The same event ID changes nothing. Read requests need a valid token or session. |
| Security | Text with HTML or script inside a capture | Shown as plain text. A test uses attack strings. |
| Security | A pairing QR photographed by someone | It works for only 120 s, once, and 3 tries. Don't let anyone photograph your screen while pairing. |
| Domain | DNSSEC on at the registrar during the move | Turn it off first (checklist). Otherwise the domain can stop working. |
| Domain | Email forwarding stops after the move | Copy the email records first, or use Cloudflare Email Routing (checklist). |
| Domain | The move goes wrong | Put the old nameservers back at the registrar (written down first, in checklist E). |

---

## 15. Free-plan budget

Free limits, from Cloudflare's docs:

| Item | Free limit |
|---|---|
| Worker requests | 100,000 per day |
| Processor time | 10 ms per request |
| D1 rows read | 5,000,000 per day |
| D1 rows written | 100,000 per day |
| D1 storage | 500 MB per database, 5 GB per account |
| D1 Time Travel | 7 days |
| Static files (the app itself) | Free and unlimited |

**Typical day:** 8 matches, 30 other actions, 15 phone opens, the Mac open 16 hours.

| Item | Estimate | Share of the free limit |
|---|---|---|
| Requests | About 2,300. The Mac's checks every 30 s are 1,920 of them. | About 2–3% |
| Rows written | About 650 | Under 1% |
| Rows read | About 10,000 | 0.2% |
| Storage | 55–100 MB per year | Room for several years in one database |

- **Heavy day** (Mac on 24 hours with checks every 10 s, plus the first migration): under 10%.
- **Monitoring:** Mac → Settings → Phone shows the event count and database size from `/health`, plus today's request count from its own counter. A warning appears at 50% of any limit.

---

## 16. Testing (none of it ever uses Will's real data)

- **Worker** (`relay/test`, Vitest with Cloudflare's Workers test pool and a local D1 database):
  - No token → `401`
  - Wrong role → `403`
  - Revoked device → `401`
  - Lockout after 10 failures
  - Too large → `413`
  - A bad UUID → `400`
  - SQL injection strings are stored as plain data
  - Duplicate events → `duplicates`
  - `seq` order is kept
  - The summary only moves forward (`409`)
  - Pairing: wrong code, expired code, fourth try, second use
  - The security headers are on every answer
  - No CORS header
  - `Cache-Control: no-store`
  - No route logs bodies
- **Crypto:** the same vectors pass in Swift and JavaScript. Encrypt in one, decrypt in the other. A changed byte, a changed AAD or a wrong key must fail.
- **Mac sync** (ArenaCore tests with a fake server):
  - The app is killed while sending
  - Network down
  - `500` errors
  - A non-JSON answer (error 1027)
  - The clock is off
  - Outbox restart
  - Allow-list filtering (a Trello key event never leaves the Mac)
- **Phone app** (Node harness for the logic):
  - Offline rules
  - Ending a match offline
  - Freshness labels
  - Standalone check
  - No `innerHTML`
  - Attack strings show as plain text
- **Phone app, on the real iPhone:** Will does a short manual list at the end of phases 0, 4 and 6.
- **End to end:** on staging with the demo case. Migration rehearsal plus `relay-verify` → PASS.
- **Existing checks keep passing:** `./build.sh verify`, parity, the Python suites and the self-test. A new parity case covers `events/web.jsonl`.
- `./build.sh verify` also runs a secret scan of the files that are about to be committed. It looks for token-like strings and `.dev.vars`.

---

## 17. Build phases

Each phase: tests first, one commit per working step, and the docs updated (SPEC 4u, STATUS, ERROR_PATTERNS).

| Phase | What gets built | Done when |
|---|---|---|
| 0. Test run | A hello-world Worker on `arena.willatran.com` with all the headers | On Will's iPhone: Add to Home Screen works, it opens on its own, the camera works, a test passkey works, storage survives a restart. Headers checked. |
| 1. Relay | Schema, API, login, checks, lockout, staging deploy, allow list confirmed by Will | Worker tests pass. Staging answers only with a token. |
| 2. Crypto and pairing | Envelope in Swift and JS, test vectors, pairing, passkey | Vectors pass on both sides. A demo phone pairs with staging. |
| 3. Mac sync | Outbox, sync timer, bars, Settings → Phone, Stop and Erase, `relay-*` modes | Fault tests pass, sandbox only. verify, parity and self-test pass. |
| 4. Phone app | Match screen first, then Today, Stats, offline rules, service worker | Harness tests pass. Will's iPhone check list passes on staging. |
| 5. Migration and switch | `relay-migrate` and `relay-verify` rehearsed on staging, then the production deploy (Will says yes), then Will runs the migration | `relay-verify` PASS on real data, run by Will. The phone matches the Mac. |
| 6. Alerts (optional, O4) | Web push with a Durable Object alarm | An alert arrives on the iPhone at the match end, with nothing personal in it |
| 7. Wrap-up | A security review pass, docs, Scriptable retired after O1 days | Will says the phone app replaces Scriptable |

Claude asks before **every deploy**, because a deploy puts code on the internet.

---

## 18. New files in the repo, and what stays out of git

```
relay/
  wrangler.jsonc          # no account ID; workers_dev false for production
  src/                    # the Worker (TypeScript, no framework)
  public/                 # the phone app: HTML, CSS, JS modules, fonts, manifest, _headers
  migrations/             # D1 SQL, numbered
  test/                   # Vitest
  THIRD_PARTY.md          # outside code and licenses
contract/crypto/vectors.json
apple/HabitArenaKit/Sources/ArenaCore/Sync/
docs/CLOUDFLARE_SYNC_PLAN.md     # this file
docs/CLOUDFLARE_CHECKLIST.md     # Will's steps
```

`.gitignore` adds:
- `relay/node_modules/`
- `relay/.wrangler/`
- `relay/.dev.vars`
- `relay/.env*`

The repo is public, so the Worker code is public too. That is fine: the security relies on tokens
and keys, not on hidden code.

Notes:
- `node_modules` is installed on the Mac only, by `relay-test`. The test tool includes a
  Mac-only binary, so the Linux workspace doesn't share it.
- Scriptable stays in `phone/` until phase 7. Then it moves to `archive/phone-scriptable`.

---

## 19. Sources (checked November 2026)

- Workers limits: https://developers.cloudflare.com/workers/platform/limits
- Workers pricing (static files free): https://developers.cloudflare.com/workers/platform/pricing/
- D1 pricing: https://developers.cloudflare.com/d1/platform/pricing/
- D1 limits (500 MB, 7-day Time Travel): https://developers.cloudflare.com/d1/platform/limits
- D1 Time Travel: https://developers.cloudflare.com/d1/reference/time-travel/
- D1 primary database without the Sessions API: https://developers.cloudflare.com/d1/best-practices/read-replication/
- KV is eventually consistent: https://developers.cloudflare.com/kv/reference/how-kv-works/
- Custom Domains need an active zone: https://developers.cloudflare.com/workers/configuration/routing/custom-domains/
- Zero Trust setup asks for payment details on Free: https://developers.cloudflare.com/cloudflare-one/setup
- Web push for Home Screen web apps: https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/
- Web push needs no Apple Developer Program: https://developer.apple.com/documentation/usernotifications/sending-web-push-notifications-in-web-apps-and-browsers
- Home Screen web apps and Safari's 7-day storage rule: https://webkit.org/tracking-prevention/
- The research report in this chat (November 26, 2026): Cloudflare Workers + D1 first, Firebase second, iCloud and Google Drive not suitable
