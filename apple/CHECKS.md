# Mac app: checks on your Mac (plan P11)

The tests can't reach these, because they need your screen, your iCloud, or another app.
Tick each one once. In read-only mode, the checks marked *(writer)* show the read-only tip
instead; do those in the demo copy (`./build.sh demo`, marked DEMO) or after the switch.

## Every day
- [ ] The menu bar shows the flame and your daily streak; during a match, the time left.
- [ ] Option+Cmd+K opens Capture over any app; Escape closes it.
- [ ] Closing the window keeps the app in the menu bar; Cmd+Q quits it.
- [ ] During a match the Dock icon has a thin ring; right-click the icon for its menu.
- [ ] During a break, hide its screen (Esc): the music plays on. The pill at the bottom of the window
      and the menu bar each mute it and change its volume; Skip stops it.
- [ ] `habitarena://start?champion=<id>` (paste it in Safari) opens the app and starts a match. *(writer)*

## Champions (November 30, 2026)
- [ ] Create a Champion with a Target End Date: the form shows the days, start to end, and its rank uses a ladder sized to those days. *(writer)*
- [ ] Edit it and clear the date: it goes back to the season ladder. *(writer)*
- [ ] Retire a Champion: it moves under Retired with the same rank; its profile has no Start or Edit. *(writer)*
- [ ] When an end date has passed, Today shows a card with Retire and New end date. *(writer)*

## The Still Pool (November 30, 2026)
- [ ] The Still Pool (sidebar, Cmd+9): the cave fills the window; the water moves a little, koi pass under it, dust rises in the moonbeam.
- [ ] Click the Well Keeper (or press Space): her stone falls, rings spread, and after about 10 seconds golden lanterns rise, storms gather and lotus lanterns drift onto the stream. *(writer)*
- [ ] Click a lantern, a storm, a lotus: a card of stone and gold opens on the right with the facts it cites; Esc or a click on empty rock closes it.
- [ ] A storm's card: "Act on it" makes its fix a quest, and the storm starts to break; Undo on the toast brings it back. *(writer)*
- [ ] A lotus's card: "Release it as a Quest" adds the quest, and the lotus floats away down the stream. *(writer)*
- [ ] The altar (B): add a Big Idea, Ask the Keeper for steps, untick one, pick a Champion, Make quests: paper boats float down the stream and the quests show on Today. *(writer)*
- [ ] The tablet (T): the heat grid, the count and past readings; a click on a past reading shows it in the pool.
- [ ] The arrow keys walk the things in the cave, Return opens one; G then T still goes to Today.
- [ ] Turn Apple Intelligence off in System Settings: the cave goes dim, the Keeper's card says how to turn it on, and the tablet still shows the count.
- [ ] A narrow window: the card comes up from the bottom and the pool stays in view.
- [ ] Reduce Motion (System Settings > Accessibility): the cave is still, and everything still works.
- [ ] The Weekly Checkup's Reflect step shows the last reading's storms.
- [ ] Cmd+9 opens the Still Pool and Cmd+0 opens Settings.

## Shortcuts and system
- [ ] The Shortcuts app lists 5 Habit Arena actions: Start Match, Finish Match, Log Care,
      Quick Capture, Get Status (open the app once first). Get Status says your streak.
- [ ] Start Match from Shortcuts starts a match on the Champion you pick. *(writer)*
- [ ] Settings window → Notifications: turn one on; macOS asks once; it arrives at its time.
- [ ] Settings window → Mac → Open at login: the switch shows the real state after a restart.
- [ ] Deep Work Focus turns on during a match (only if Focus is on in Settings).

## Your data
- [ ] Settings → Data → Back up now adds a file to the backups folder. *(writer)*
- [ ] Restore from a backup brings the older numbers back, after a safety backup. *(writer, dev folder)*
- [ ] Daily history copy → Copy now updates the status line (needs `tools/history.py install`).
- [ ] Sync now shows "Devices: iphone, mac" once the iPhone has logged something. *(writer)*
- [ ] A Shortcut on the iPhone that logs care shows up on the Mac within a minute. *(writer)*
- [ ] summary.json in iCloud Drive/HabitArena changes after each action. *(writer)*
- [ ] Trello → Import cards adds your In Progress cards as quests (only if you use Trello). *(writer)*
