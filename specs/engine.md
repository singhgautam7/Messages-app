# Engine

How the Kotlin side works. Rules for sorting and money are in the study's `05` and `06`, errors in `07`, data in `08`; this file says where they live and what must always hold. Deliveries: `delivery.md`. Notifications: `notifications.md`.

## Modules
- `android/engine`: a plain JVM Gradle module with `sorting`, `money`, `delivery`, `rules`. No Android on its classpath, so an Android import fails to compile. Tests: `./gradlew :engine:test`, a few seconds.
- `android/app`: everything that needs Android.
- One `Graph` object holds the lazily made singletons. `App.onCreate` creates nothing.

## Receive
`SmsReceiver` → `Receiver.handle(message)` on its own thread, inside `goAsync()`.

1. **Start a 300 ms timer** on another thread before anything else. When it fires, or any step throws, `Notifier.plain(message)` posts at once. Later steps then update that same notification instead of adding one.
2. Write to Android's store. A null result is retried once without `sub_id`, then E-49: the notification still shows the text.
3. Sort (`Sorter`). Needs the sender rule, block, message correction and contact match: four indexed reads.
4. Blocked: stop here, nothing is posted.
5. Read only what this notification needs, then notify.
6. After notifying: index row, `chat_summary`, search text, pairing, deliveries. A failure here is repaired by the next sync, never by losing the message.

Measured with a cold process on 23 Dec 2026, plain notification, emulators: 14 to 54 ms on Android 10, 23 to 44 ms on Android 11, 48 to 267 ms on Android 16. The very first message after an Android 16 boot took 2.5 s inside the store, which is why the timer can't wait for step 2.

`finish()` is called on every path. A process kill between 2 and 6 is repaired by sync.

## Send
1. `send(clientId, ...)` first looks for a message with that `clientId`. Found: return it. This makes a repeated call harmless.
2. Insert in Android's outbox, then the index row as `QUEUED`, with `send_at` when a send delay is on.
3. **Claim:** `UPDATE message SET status=SENDING WHERE id=? AND status=QUEUED`. Zero rows changed means somebody else has it: stop.
4. Call `SmsManager` for that SIM with one sent and one delivered `PendingIntent` per part. Each has its own request code and is immutable except where Android must fill in the PDU.
5. Every result updates `send_part`. All parts OK: `SENT`. Any failed with others sent: E-34. All failed: the row's `07` error.
6. A `SENDING` row with no result after 2 minutes, a restart or an update becomes `NOT_CONFIRMED`. **Nothing ever moves a row from SENDING back to QUEUED.** Only the user can send again, and is told it may arrive twice.

**SIM choice** is a pure function: `pickSim(active, chatLock, lastReceived, setting, systemDefault)`. It returns a present SIM, "ask", or "the locked SIM is missing". It never swaps silently.

## MMS receiving
WAP push → parse the PDU → keep a notification row in Android's store → notify "Picture message" → `downloadMultimediaMessage` into a cache file through our FileProvider → parse → store parts → acknowledge → update the notification. A failed download keeps the row with **Download**. Every parser takes hostile bytes: length checks, no exception may escape `PduReader.parse`.

## Role
`Role.held()` is checked before every read, write, send and download, and in `onResume`. Lost: stop, cancel the alarm, keep drafts and scheduled rows, send `StatusEvent`. Back: full sync.

The role itself grants every runtime permission we declare: SMS, contacts, phone, microphone and, on Android 13 and later, notifications. Seen on Android 10, 11 and 16. So setup asks before the role, and `system/Consent.kt` keeps every no (D62): code asks `Consent.allowed`, never `checkSelfPermission` alone. The microphone counts as allowed at the first recording or dictation. Without the phone permission `Sims.active()` gives only the SIM Android sends from.

## Import and sync
As `08` §5 and §6.
- First pass: the newest message of every thread becomes a chat row, unsorted ones under All, and Home is usable. Then batches of 500 backwards from the newest, each in one transaction with its checkpoint.
- Live messages have their own path, and an import never overwrites a newer row or a user correction.
- Runs on one low-priority thread. A screen's read goes first: WAL lets readers through, and a batch commits in under 100 ms.
- Quick check on start, resume, boot, store changes. Full reconcile on a mismatch, on getting the role back, and at most once a day.
- Identity is `(kind, provider_id)` **and** the fingerprint, because Android reuses ids.
- Unknown `sub_id` on write: map to a present SIM, then count the rows (Android 16 drops such rows without an error).

## Data
Tables in `data/Entities.kt`; the schema is exported to `android/app/schemas`. Notes that aren't obvious there:
- `chat` holds what the user set for a chat (pin, archive, mute, SIM lock, draft) beside its key. Messages point to `chat.id`, which keeps the indexes small.
- `chat_summary` has a row per chat and category, plus category 0 for All. It changes in the same transaction as `message`.
- Chat pages take the text from `message_fts` and only ask Android for MMS parts. The list never touches Android's store.
- `user_state` is keyed by the fingerprint, not the id, so stars and corrections survive a restore.
- Pinned chats are read once, with the first page. The rest pages on `(last_date, chat_id)`.

## Settings
`assets/settings.json` is read by both sides. `Settings` gives typed access with the default from the table, and rejects a value outside the row's limits. Storage: one private SharedPreferences file.

## Logs
Release builds log nothing. Debug builds log counts, ids and milliseconds. Classes that carry text override `toString()` with their class name only, and a test checks every one.

## Early tests, 23 Dec 2026
| Test | Android 10 | Android 11 | Android 16 |
|---|---|---|---|
| Role grants the permissions | Yes | Yes | Yes, notifications too |
| Broadcast to notification, app not running | 5 of 5 | 5 of 5 | 5 of 5 |
| Search: Hindi words, `4821`, `1250` | SQLite 3.22, pass | 3.28, pass | 3.44, pass |
| 355 characters at the largest font | Fits (1.3) | Cut near 300 at 2.0, which that version doesn't offer | Fits (2.0) |

Android's own expanded template cut the same text on 10 and on 16. So the custom layout is the better one for a full message, and the template is only the fallback. Android 14 and 17 are still to run.

## Sorting order
First match wins. The number is stored with the message and shown in Message info.

| # | Test | Result |
|---|---|---|
| 1 | Blocked sender | Category as the rest of the table gives; the chat is in Spam and blocked |
| 2 | Message correction | That category |
| 3 | Sender rule | That category |
| 4 | Saved contact | Personal |
| 5 | OTP (`05` §2.1) | OTP |
| 6 | Government sender (§2.2) | Government |
| 7 | Ordinary number | Scam check hit: Others. Miss: Personal |
| 8 | Suffix `P`, or six-digit header on an Indian SIM | Promotional |
| 13 | Bill or recharge (D46). Tried here, before 9; the number is newer. Recharges and plans also in Kannada, Tamil, Telugu, Malayalam, Bengali, Gujarati, Marathi and Punjabi. A plan or subscription switched on for the reader's own number is never an offer | Bills |
| 9 | Transaction (§2.3) | Transactions |
| 10 | Delivery (kickoff prompt §7.1) | Delivery |
| 11 | Offer wording (§2.4) | Promotional |
| 12 | Anything else | Others |
