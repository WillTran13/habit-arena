# Will's checklist before the Cloudflare build

Do parts A to F before Claude starts building. Tell Claude when each part is done. Claude can't
see your accounts. Parts H and I come later, when Claude says the build is ready.

Time needed: about 2 hours, spread over 1–2 days. The DNS move (part E) can take up to 24 hours to finish.

**Three rules for every step**
1. Never paste a password, token, key, recovery code or pairing QR code into the chat, email, notes, GitHub or a screenshot.
2. Save every new password and recovery code in the **Passwords** app on your Mac or iPhone.
3. If a screen asks for a credit card, **stop** and tell Claude. The plan needs no card.

---

## A. Back up first (in case everything fails)

- [ ] 1. Connect your Time Machine drive. Choose **Back Up Now** from the Time Machine menu, and wait until it finishes.
- [ ] 2. In the Mac app, open the Settings window → **Data** → **Show**. This opens your data folder.
- [ ] 3. In Finder, make a folder in iCloud Drive: `iCloud Drive/HabitArena Backups/2026-11-26 before Cloudflare`.
- [ ] 4. Copy (don't move) the whole data folder from step 2 into the folder from step 3. Hold **Option** while you drag, so Finder copies.
- [ ] 5. Check that the copy has the `events` folder with your `.jsonl` files.
- [ ] 6. Check that your private Git data repo (`habit-arena-data`) got last night's copy. Open it on github.com and look at the date of the last commit.
- [ ] 7. Don't delete or edit anything in the data folder from now on. The migration tool only reads it.

## B. Lock down your devices

- [ ] 8. Mac: System Settings → Privacy & Security → **FileVault** → turn it on, if it is off. Save the recovery key in the Passwords app.
- [ ] 9. iPhone: Settings → Face ID & Passcode. Check that a passcode is on, and use 6 digits or more.
- [ ] 10. Update both devices to the newest macOS and iOS.
- [ ] 11. Strongly recommended: turn on iCloud **Advanced Data Protection** (iPhone: Settings → your name → iCloud → Advanced Data Protection). It encrypts your iCloud Drive backups, so Apple can't read them either.
  - It asks you to set up a recovery contact or a recovery key. Keep the recovery key in a safe place.
  - Without it, you can lose iCloud data if you lose all your devices.

## C. Create the Cloudflare account

- [ ] 12. Go to `dash.cloudflare.com/sign-up`. Use your personal email (not `me@willatran.com`, because that address depends on the DNS move).
- [ ] 13. Use a new, strong password made by the Passwords app.
- [ ] 14. Verify your email.
- [ ] 15. Turn on two-factor login: profile icon → **My Profile** → **Authentication** → **Two-Factor Authentication**.
  - Use a passkey, a security key, or the codes in the Passwords app.
  - Save the **backup codes** in the Passwords app.
- [ ] 16. Don't add a payment method. Don't start any paid trial.
- [ ] 17. Don't invite other people to the account.

## D. Tools on the Mac

- [ ] 18. Open Terminal. Run `node -v`.
  - If it says "command not found", run `brew install node`, then `node -v` again.
- [ ] 19. Make a deploy token with only the rights the build needs:
  1. Dashboard → profile icon → **My Profile** → **API Tokens** → **Create Token**.
  2. Pick the template **Edit Cloudflare Workers**.
  3. In **Permissions**: remove the rows for KV, R2, Pages and Tail, if you see them. Add **Account → D1 → Edit**.
  4. **Account Resources**: your account only.
  5. **Zone Resources**: **Specific zone** → `willatran.com`. If the zone isn't there yet, do part E first, then come back.
  6. **TTL**: set an end date 6 months from today.
  7. Click **Continue** → **Create Token**. The token is shown only once. Don't close the page yet.
- [ ] 20. Save the token in your Mac Keychain. In Terminal, run:
  ```
  security add-generic-password -a "$USER" -s habit-arena-cloudflare -w
  ```
  It asks for the "password data" twice. Paste the token each time and press Return. The text stays hidden. Then close the token page.
- [ ] 21. Check that it was saved: run `security find-generic-password -s habit-arena-cloudflare`. It should print the item, but not the token.
- [ ] 22. The first time a build step reads the token, macOS asks "security wants to use … habit-arena-cloudflare". Click **Always Allow** only if Claude has just started a `relay` step.

## E. Move willatran.com's DNS to Cloudflare (for arena.willatran.com)

You keep your domain at the same registrar. You only change **who runs its DNS**. The portfolio stays on GitHub Pages.

**Before you change anything**
- [ ] 23. Tell Claude the name of your registrar (the company where you bought willatran.com).
- [ ] 24. At the registrar, open the DNS page for willatran.com. Take screenshots of **every** record.
  - Keep them in the Passwords app (as a note) or another private place. Don't put them on GitHub.
  - Write down the **current nameservers**. You need them if you have to undo the move.
- [ ] 25. Find out how `me@willatran.com` works today:
  - Forwarding at the registrar
  - ImprovMX
  - Something else
  - Not set up
  
  If it is **forwarding at the registrar**, it will stop working after the move. Step 31 replaces it.
- [ ] 26. At the registrar, check **DNSSEC**. If it is on, turn it off. Then wait 24 hours before step 30. Skipping this can make the whole domain stop working.
- [ ] 27. Check the domain's lock: "registrar lock" or "transfer lock" should stay on. (A nameserver change is not a transfer.)

**Add the domain to Cloudflare**
- [ ] 28. Cloudflare dashboard → **Add a domain** → `willatran.com` → choose the **Free** plan.
- [ ] 29. Cloudflare shows the records it found. Compare them line by line with your screenshots. Add any that are missing, especially email (MX and TXT) and any GitHub verification TXT. Then:
  - Set the GitHub Pages records (the four `185.199.x.153` A records and the `www` CNAME) to **DNS only** (grey cloud).
  - Don't create a `*` (wildcard) record.
  - Don't create an `arena` record. Cloudflare makes that one later.
- [ ] 30. Cloudflare shows two nameservers. At the registrar, replace the old nameservers with these two. Save.
- [ ] 31. Email: if step 25 was registrar forwarding, set up Cloudflare's free forwarding:
  1. Dashboard → **Email** → **Email Routing** → **Get started**.
  2. Forward `me@willatran.com` to your personal inbox.
  3. Accept the records it adds.
- [ ] 32. Wait for the email from Cloudflare that says the domain is **Active**. It usually takes minutes, and at most 24 hours.

**Check that nothing broke**
- [ ] 33. On your phone, with mobile data (not Wi-Fi), open `https://willatran.com` and `https://www.willatran.com`. Both must show your portfolio, with the lock icon.
- [ ] 34. Send an email to `me@willatran.com` from a different account. Check that it arrives, and look in the spam folder too.
- [ ] 35. Turn DNSSEC back on:
  1. Cloudflare → **DNS** → **Settings** → **Enable DNSSEC**.
  2. Copy the DS record it shows into the registrar's DNSSEC page.
- [ ] 36. Cloudflare → **SSL/TLS** → **Edge Certificates**:
  - Turn on **Always Use HTTPS**.
  - Set **Minimum TLS Version** to 1.2.
- [ ] 37. Cloudflare → **Security**: leave **Bot Fight Mode** and **Under Attack** mode off. They would block the Mac app.

**If something goes wrong in part E:** at the registrar, put back the old nameservers from step 24.
Your old setup comes back, usually within an hour. Then tell Claude what you saw.

## F. Send Claude your answers

Reply in the chat with your choice for each. If you skip one, Claude uses the default.

- [ ] O1. Scriptable as a fallback after the switch: for how many days? (default **7**)
- [ ] O2. History in Cloudflare (encrypted): **all of it** (default) or **only 90 days**?
- [ ] O3. Face ID on the phone: **every 12 hours** (default), **every open**, or **off**?
- [ ] O4. End-of-match alerts on the phone: **yes** (default) or **no**?
- [ ] O5. Cloudflare Access as an extra login layer (it needs a card on file, even though the free plan isn't charged): **no** (default) or **yes**?
- [ ] O6. A recovery copy of the encryption key in the Passwords app: **yes** (default) or **no**?
- [ ] Also tell Claude: "Parts A to E are done", and your registrar's name.

---

## G. Things never to do

- Never share a token, key, recovery code or the pairing QR code with anyone, including Claude.
- Never let someone see or photograph your Mac screen while the pairing QR code is open.
- Never add `.dev.vars`, Keychain exports or anything from `~/Library` to the repo.
- Never turn the orange-cloud proxy on for the GitHub Pages records.
- Never transfer the domain to another registrar during this project.
- Never delete the old backups from part A until the new setup has run well for one month.

---

## H. Migration day (later: Claude tells you when)

- [ ] 1. Make a fresh backup (repeat part A, steps 1–6, with today's date).
- [ ] 2. Stop logging in Scriptable on the phone.
- [ ] 3. Open the Mac app and wait one minute, so it reads your last phone actions.
- [ ] 4. Claude gives you one command for the dry run. Read the counts it prints and send them to Claude. They are only numbers, nothing personal.
- [ ] 5. If they look right, run the move command Claude gives you.
- [ ] 6. Run the check command. It must print **PASS**.
- [ ] 7. On the iPhone, open `https://arena.willatran.com` in Safari → **Share** → **Add to Home Screen**. Open it from the Home Screen icon.
- [ ] 8. On the Mac: Settings → **Phone** → **Pair a phone**. Scan the QR code with the Habit Arena app (not the Camera app). Set up Face ID when it asks.
- [ ] 9. Check that the phone shows the same numbers as the Mac.
- [ ] 10. If anything fails, tell Claude. Your Mac data is unchanged, and Scriptable still works.

## I. The first days after the switch

- [ ] Each day for the fallback days (O1): compare one number (for example this week's LP) on the phone and the Mac.
- [ ] Try once: start a match on the phone with Wi-Fi off, end it, then turn Wi-Fi on. It should send by itself.
- [ ] Try once: log something on the Mac with Wi-Fi off. The yellow bar should show. Turn Wi-Fi on, and the bar should clear.
- [ ] When all of this looks right, tell Claude "retire Scriptable".
- [ ] One month later: you may delete the part A backup folder, if the nightly backups look fine.
- [ ] Every 6 months: the deploy token ends. Make a new one (part D, steps 19–21). Claude reminds you.
