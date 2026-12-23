# Channel API

The contract is `pigeons/api.dart`; this file says how it behaves. Generated code is never edited. Each phase adds its commands here first, then in the contract.

## Rules
1. **Commands are safe to repeat.** Pinning a pinned chat returns `ok`. `send` carries a `clientId`, and the same one never sends twice.
2. **Commands return when the change is saved,** not when the work finishes. Results arrive as events.
3. **Expected problems are values:** `ok = false` with an `errorId` and its `args`. An exception means a bug.
4. **Words live in Dart** (`lib/core/errors/error_table.dart`), copied from the study's `07`. Notifications use the same words from `ErrorWords.kt`; a test compares them.
5. **Times** are epoch milliseconds. **0** means not known and is shown as "not known". **Money** is in minor units.
6. **Lists are keyset pages.** `cursor` is opaque: pass back what the last page gave. Null means the start, or no more.
7. Rows arrive ready to draw. Flutter keeps the pages on screen and nothing else.
8. Generated classes that carry text are never printed. A test fails on a `toString` that shows a field, and on `print` or `debugPrint` in `lib/`.

## Events
One stream. Events say **what changed**, never the content.

| Event | When | What the UI does |
|---|---|---|
| `ChatsEvent(chatIds, chips)` | Rows added, changed or gone. Gathered for 100 ms. Empty ids: everything | Reads the visible page again |
| `ThreadEvent(chatId, messageIds)` | Messages of one chat changed | An open chat reads those rows |
| `ImportEvent(done, total)` | At most twice a second while sorting older messages. `done == total` ends it | Thin line on Home |
| `StatusEvent` | Role, permission, SIM or storage changed | Reads `SystemApi.status` |
| `LaunchEvent` | A notification, `sms:` link or share arrived with the app open | Reads `SystemApi.takeLaunch` |

After subscribing, Kotlin sends one `StatusEvent`.

## Error ids
`E-01` to `E-62` in the order of the study's `07`.

| Ids | Rows |
|---|---|
| E-01 to E-11 | A: not default, role lost, SMS permission, contacts, notifications, microphone, camera, no camera app, exact alarms, all notifications blocked, one channel off |
| E-12 to E-22 | B: no SIM, SIM PIN, airplane mode, no signal, SIM not in the phone, locked SIM missing, which SIM, sending limit, network refused (daily cap), paid number declined, paid number blocked |
| E-23 to E-36 | C: radio off, no service, phone busy, network refused, bad number, bad content, fixed dialling, SIM problem, not allowed, cancelled, other, partly sent, not confirmed, not delivered |
| E-37 to E-47 | D: mobile data off, no data network, transfer failed, MMS not allowed, not ready, SIM invalid, too big, refused, expired, unreadable, no space |
| E-48 to E-62 | E: storage full, write failed, index rebuilt, Android's store, rows dropped, bad file, newer backup, wrong password, file not opened, some skipped, late schedule, battery limits, force stop, updated mid-send, locked after restart |

## Settings
`getAll` returns engine settings only. `set` checks type and limits and returns false when they don't fit. Rows with `"store": "ui"` use SharedPreferences in Flutter and cross the channel only inside a backup.

## Timings
`SystemApi.timings()` returns the last measured milliseconds for start, first list, chat open, chip switch and receive to notification. Numbers only. This is what the owner reads out at the speed gate.
