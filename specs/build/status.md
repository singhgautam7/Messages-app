# Status

Updated 24 Dec 2026. Pick the work up from here.

## Done and committed
Phases 1 and 2: foundation, theme, widgets, settings, index, import, sync, sorting (targets met on the sealed set), receiving, sending, MMS receiving, Home, chat. Seen working on Android 10, 11 and 16 emulators. Seams for the rest (D34).

## State, 24 Dec 2026
Every feature is built and on main. The parcel matcher and money reader rewrites are merged (D36, D38: gates not all met). The Kotlin fix list is done and pushed (4f2afb0, 188 app and 121 engine tests pass). One agent still works through the Flutter half of "To fix" in `lib/` and `test/`.

## Next
1. Take in the Flutter fix agent: look at its goldens, run analyze and both suites side by side, commit, push.
2. Emulator checks still to do on Android 16: picture message, a scheduled text going out, full screen alert, notification buttons and heights, backup with pictures, share sheet, rules, largest font. Then the main ones on 11 and 10. Done on 16: see the last section.
3. Read-only reviewer that wrote none of the code. Fix what it finds.
4. Second round for parcels (one wrong merge, status 86%) and money (direction, amount, names), Opus, each with a new sealed set.
5. `playstore.md`, `play-console-steps.md`, `phone-test.md` (40 steps at most), list of screens without a board in `decisions.md`.
6. Owner: release key, phone speed gate, phone test.
7. Permission video, last, from the final build.

## Waiting for the owner
- Release key (D5), before the app is first installed on the phone.
- The phone: speed gate, then `phone-test.md`.
- Disk space: about 5 GB free on 24 Dec 2026. Android 14 and 17 images need 3 to 5 GB each.

## Watch
- Emulators: `msg_low` (Android 11, port 5570), `msg_play` (Android 16, port 5572, about 20,000 invented messages), `msg_29` (Android 10, port 5574). `emulator-5560` is other work.

## To fix when the features are in (24 Dec 2026)
- [x] **Deleting a chat must delete its `scheduled` rows**, or a deleted chat's text still sends. Undo brings them back.
- [x] Parcel card at the largest font: "Out for delivery" breaks inside a word. Status and time go under each other.
- [x] `ChatRow.scheduledMs` from `scheduled`. Take `send.late` and `mms.pictureSize` off `pending` in `every_setting_test.dart`.
- [x] `ReceiverTest.rowThrows` failed once in a full run and passed alone: find the race.
- [x] `Sender`: post `Notifier.failed` on a failed send and `Notifier.late` on a late one.
- [x] Profile sheet must reach Backup, Permissions, FAQ and About.
- [x] Settings, Backup: show the real last export time. App lock without a screen lock switches back off: say why.
- [x] Full screen "not allowed" page: "Rules using it" and "Test it" are missing.
- [x] Role lost: number of scheduled messages is missing.
- [ ] Fonts: Inter's licence file is missing; the Instrument Serif file names the Instrument Sans authors.
- [ ] Parcels: one wrong merge and status 86.4% on the sealed set (D36).
- [x] Money: score `money_sealed.json` once after the redesign.
- [ ] Emulator only: notification heights, buttons with the app killed, full screen alert, app lock, backup restore with pictures.
- [ ] Reviewer that wrote none of the code. List every screen without a board in `decisions.md`.
- [ ] Parcels: a muted parcel still posts its plain notification. No time of day ("before 8 PM"). Goldens for the remaining card states. "Show all" is a slide and fade: compare with the motion board.
- [x] Chat: the parcel line belongs above the text (board ChatDelivery).
- [x] The same person has different avatar colours in the chat and on the Scheduled page: one colour seed everywhere.

Checked by the main session on 24 Dec 2026: receive path, rules, safety crypto, scheduled claim, and the screens of rules, setup, safety, parcels, compose. Still being built: library, money screens, money reader redesign (branch `money`, worktree in the scratchpad).
- [x] Home: `above` comes before the count line, and the count line hides when a chip shows its own list (boards T1, T2).
- [x] `SettingsApiImpl`: plan the alarm again after a `money.*` reminder, `delivery.*`, `send.late` or `cleanup.*` change.
- [ ] Money: "Fix wrong items" for several rows, "Link again" on both sides. Label at the top of the bubble (board ChatBank).
- [x] `setting_rows.dart`: setting `cleanup.binDays` to 0 asks first (`confirmBinOff` in `lib/features/library/actions.dart`).
- [x] `LibraryKeep` overlaps `safety/CoreKeep`: keep one. `Db` version before release: real migrations from 1.0 on.
- [x] Search by amount alone took 378 ms on 20,000 rows (target 150): use the parsed amounts in `txn` or a column.
- [ ] Search filters Bank and Tracking ID; Analytics "parcel late".

## Seen on the Android 16 emulator, build 1ce123e
Install, role, import, Home, Transactions chip, category sheet, one live text of each kind notified on its own channel with no crash. **Not yet:** the app killed (the kill did not take, the process was alive), screens beyond Home, sending a picture, scheduling, the alert, app lock, backup.
- [x] A failed send also notifies while its chat is open: nothing tracks the open chat yet.
- [ ] Emulator: the rowThrows fix is a likely cause, not a reproduced one. Watch for it in full runs.
- [x] Four settings do nothing yet: `sorting.scamWarnings`, `otp.autoCopy`, `otp.codeSize`, `privacy.shareTargets`.
- [x] Scheduled, bin and starred lists don't animate insert and remove. App lock's refusal has no test.
- [ ] Parcels, seen on the emulator: "Your BlueKart parcel SW… (Desk lamp) is out for delivery … Pay Rs.349" shows neither the item nor the cash. A case for the next round.

## Seen on the Android 16 emulator, build d987a9f
Works: a text with the app dead (notified in 336 ms, Flutter not started), opening and answering a chat, bank groups, parcel cards, search over 20,030 messages, scheduling, app lock (no screen lock, turning on, reopening). Found and fixed: a sent text came back as a draft, Backup in the profile sheet was a dead end, Indian banks lost their names with a foreign SIM.
Build edf0a14: a sent text no longer comes back as a draft; encrypted export of 18,614 messages under 6 s (830 KB); a wrong password is refused; restore after deleting a chat added back exactly the 2 missing messages.

## Review findings, 24 Dec 2026 (reviewer wrote none of the code)
- [x] 1 **Blocker** `send/Sender.kt`: with a send delay, a scheduled text or a reply from a notification waits on a timer that dies with the process, and no alarm covers it. No delay where there is no Undo to see, and `Sender` becomes a `Due`.
- [x] 2 `compose/ComposeFeature.kt`: a restored backup can send a scheduled text by itself, also a second time. Restore as MISSED.
- [x] 3 `mms/Downloader.kt`: a download with no result spins for ever, without a button.
- [x] 4 `notify/AlertActivity.kt`: the full screen alert ignores the lock screen masking.
- [x] 5 `safety/Backup.kt`: a backup without pictures duplicates picture messages on restore.
- [x] 6 `notify/Actions.kt`: a reply can remove a newer message's notification.
- [x] 7 `safety/AppLock.kt`: the alert and copy screens restart the lock timer.
- [x] 8 `mms/Downloader.kt:110`: an unreadable picture notice is announced but not stored.
- [x] 9 `library/Library.kt:163`: two restores at once could write two copies.
- [x] 10 `safety/Backup.kt`: a picture not yet downloaded restores as an empty message.

Also seen working on the emulator (0c4208d): code, bank and person notifications, a reply from the shade with the app dead (one text sent, no Flutter), four chats in the share sheet, none with app lock on. The emulated network has picture messages switched off, so sending one is still untested.
All ten fixed the same day (205 app tests pass). Only 1 to 4 are worth repeating on an emulator: send delay on, reply from the shade, kill the app.
