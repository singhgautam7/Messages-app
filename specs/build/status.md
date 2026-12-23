# Status

Updated 24 Dec 2026. Pick the work up from here.

## Done and committed
Phases 1 and 2: foundation, theme, widgets, settings, index, import, sync, sorting (targets met on the sealed set), receiving, sending, MMS receiving, Home, chat. Seen working on Android 10, 11 and 16 emulators. Seams for the rest (D34).

## Being built, 24 Dec 2026, one agent each
| Piece | Where |
|---|---|
| Parcel matcher rewrite (`android/engine` delivery) | Git branch `matcher`, own worktree |
| Money parser and pairing (`android/engine` money) | Git branch `money`, own worktree |
| Library: delete, bin, block, move, search, analytics, profile sheet | main |
| Compose: MMS sending, attachments, audio, groups, scheduling, the rest of the chat | main |
| Rules: notification layouts, rules, full screen alert | main |
| Safety: backup, app lock, information pages, first run, privacy policy, licences | main |

## Next
1. Merge `matcher` and `money`. Score the sealed parcel set once (`HeldoutDeliveryTest`).
2. App and screens for Transactions (`money`) and Delivery (`parcels`), then connect both in `notify/Details.kt`.
3. Read-only review, fixes, emulator run on Android 10, 11 and 16, sizes and timings.
4. Store papers, phone test script, permission video last.

## Waiting for the owner
- Release key (D5), before the app is first installed on the phone.
- The phone: speed gate, then `phone-test.md`.
- Disk space: about 5 GB free on 24 Dec 2026. Android 14 and 17 images need 3 to 5 GB each.

## Watch
- Emulators: `msg_low` (Android 11, port 5570), `msg_play` (Android 16, port 5572, about 20,000 invented messages), `msg_29` (Android 10, port 5574). `emulator-5560` is other work.

## To fix when the features are in (24 Dec 2026)
- [ ] **Deleting a chat must delete its `scheduled` rows**, or a deleted chat's text still sends. Undo brings them back.
- [ ] Parcel card at the largest font: "Out for delivery" breaks inside a word. Status and time go under each other.
- [ ] `ChatRow.scheduledMs` from `scheduled`. Take `send.late` and `mms.pictureSize` off `pending` in `every_setting_test.dart`.
- [ ] `ReceiverTest.rowThrows` failed once in a full run and passed alone: find the race.
- [ ] `Sender`: post `Notifier.failed` on a failed send and `Notifier.late` on a late one.
- [ ] Profile sheet must reach Backup, Permissions, FAQ and About.
- [ ] Settings, Backup: show the real last export time. App lock without a screen lock switches back off: say why.
- [ ] Full screen "not allowed" page: "Rules using it" and "Test it" are missing.
- [ ] Role lost: number of scheduled messages is missing.
- [ ] Fonts: Inter's licence file is missing; the Instrument Serif file names the Instrument Sans authors.
- [ ] Parcels: one wrong merge and status 86.4% on the sealed set (D36).
- [ ] Money: score `money_sealed.json` once after the redesign.
- [ ] Emulator only: notification heights, buttons with the app killed, full screen alert, app lock, backup restore with pictures.
- [ ] Reviewer that wrote none of the code. List every screen without a board in `decisions.md`.
- [ ] Parcels: a muted parcel still posts its plain notification. No time of day ("before 8 PM"). Goldens for the remaining card states. "Show all" is a slide and fade: compare with the motion board.
- [ ] Chat: the parcel line belongs above the text (board ChatDelivery).
- [ ] The same person has different avatar colours in the chat and on the Scheduled page: one colour seed everywhere.

Checked by the main session on 24 Dec 2026: receive path, rules, safety crypto, scheduled claim, and the screens of rules, setup, safety, parcels, compose. Still being built: library, money screens, money reader redesign (branch `money`, worktree in the scratchpad).
- [ ] Home: `above` comes before the count line, and the count line hides when a chip shows its own list (boards T1, T2).
- [ ] `SettingsApiImpl`: plan the alarm again after a `money.*` reminder, `delivery.*`, `send.late` or `cleanup.*` change.
- [ ] Money: "Fix wrong items" for several rows, "Link again" on both sides. Label at the top of the bubble (board ChatBank).
- [ ] `setting_rows.dart`: setting `cleanup.binDays` to 0 asks first (`confirmBinOff` in `lib/features/library/actions.dart`).
- [ ] `LibraryKeep` overlaps `safety/CoreKeep`: keep one. `Db` version before release: real migrations from 1.0 on.
- [ ] Search by amount alone took 378 ms on 20,000 rows (target 150): use the parsed amounts in `txn` or a column.
- [ ] Search filters Bank and Tracking ID; Analytics "parcel late".
