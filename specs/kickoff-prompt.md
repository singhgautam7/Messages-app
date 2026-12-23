# Messages: Claude Code Kickoff Prompt

> **How to use:** create an empty folder `/Users/gautam/Desktop/Projects/Personal/Messages`. Put the Claude Design `HANDOFF.md`, `messages-tokens.css`, the exported boards and the `app-icon/` folder into `Messages/specs/design/`. Open Claude Code **on this Mac** in `Messages/`, and paste this whole file as the first message.
> Nothing needs attaching. Claude Code reads the local paths below directly. Don't run this in the cloud.

---

## 0. Ground rules for this session

- **Plan before code.** Read §1, write `specs/plan.md` (phases, packages with versions and licences, architecture, data model, channel API, risks, who does what) and **stop for my approval** before writing app code.
- **List the design folder first:** screens, components, animations, icon files, tokens. Flag every gap or contradiction. **Don't invent** a missing screen or state. Ask. If `app-icon/` is missing, ask for it before anything else.
- **After I approve the plan, build and test it as a whole.** Don't stop after each phase. Stop only for: a failed speed gate (§10), a decision only I can make, or anything that needs my phone. Keep `specs/build/status.md` current so any session can pick the work up.
- **Subagents:** read the global `~/.claude/CLAUDE.md` first and follow it. Use subagents as much as it allows. Each owns a named list of files, shared code has one owner, and only one agent drives an emulator at a time. A **separate read-only reviewer** that wrote none of the code checks each phase.
- **Never guess** at Kuber's patterns. Open the files and copy or adapt the real thing.
- **Read-only folders:** Kuber, Mull, Trawl, `messages-study`, `_app-icons`, `specs/design`. Never edit, move, delete or commit anything in them.
- If this prompt conflicts with the design, the study or how Kuber works, tell me. Don't silently pick one.

**Privacy and safety, always:**
- **Never read, copy, log or screenshot real messages.** Development, tests, screenshots and videos use invented messages on emulators.
- Test runs name an emulator serial explicitly, so a connected phone is never picked by accident.
- On my phone: ask before each install, never change the default SMS app yourself, **never send an SMS or MMS**, never seed or clear anything. I do those steps and report back.
- The app itself never logs message text, numbers, codes or amounts.

## 1. Read these first

| Path | Why |
|---|---|
| `/Users/gautam/Desktop/Projects/Personal/Trawl` | **The closest template: Flutter UI + Kotlin engine.** Its `CLAUDE.md`, `specs/decisions.md`, `specs/kuber-patterns.md`, `specs/channel-api.md`, `specs/build/status.md` (faults already met), and its ported Kuber widgets, theme, Pigeon setup, settings table and splash. |
| `/Users/gautam/Desktop/Projects/Personal/Kuber - Expense Manager/kuber` | The reference for UI, motion and structure: `CLAUDE.md`, `lib/core/theme/`, `lib/core/motion/`, `lib/shared/widgets/` (including `kuber_extended_fab.dart`), `lib/features/advanced_history/`, `lib/features/sms_import/` and its tests, feedback, app lock, Permissions, About, settings and its search index. |
| `/Users/gautam/Desktop/Projects/Personal/Mull/specs/app-polish/app-polish-prompt-v2.md` | Family motion and polish rules. Apply app-wide. Read Part N before writing UI. |
| `/Users/gautam/Desktop/Projects/Personal/messages-study/specs/` | Behaviour: `01` scope, `02` settings, `03` menus and flows, `04` platform, `04b` Play policy, `05` sorting and money, `06` grouping, `07` errors, `08` performance and data, `09` tests, `10` libraries, `corpus/`, `tools/`, `notes/`. |
| `Messages/specs/design/` | The Claude Design handoff: the visual and motion source of truth. |

**Order when they disagree:** this prompt, then `specs/design/` for looks and motion, then the study for behaviour, then Kuber for component code. Record every choice in `specs/decisions.md`, which wins from then on.

**The study assumed an all-Kotlin Compose app.** Keep its behaviour, and translate its UI and library choices to §4. These parts of the study are replaced:

| Study | Now |
|---|---|
| Compose, Navigation 3, Coil, minSdk 26 | Flutter UI, minSdk 29. Drop everything that exists only for Android 8 and 9 |
| APK 10 MB or less | Report the size each phase. Aim for an arm64 APK of 15 MB or less, and ask before a package adds more than 0.5 MB |
| Seven chips; package cards skipped | Eight chips with Delivery (§7) |
| KPI figures only in Analytics | Also behind a small button per chip, as designed |
| P4 notification settings | §8 |
| Blocked words move messages to Spam | Removed. A word can silence a notification through a rule. Blocking a sender stays |
| Saved searches | Removed. Search history (last 20, removable, can be turned off) |
| "Nothing in v1" for feature gates | An entitlement layer (§2) |
| Government chip always shown | Hidden until its first message |
| Permission list in `04` §1.1 | Add `READ_CELL_BROADCASTS` (the emulator findings at the end of `04` show the role check fails without it) and `RECORD_AUDIO` |

## 2. App identity

- **Installed name:** Messages · **Package:** `com.grs.sms` · **Play title:** Sorted SMS
- **Platform:** Android only, minSdk **29**. Target the API level Google Play requires today (check).
- **Ethos:** SMS and MMS only. **No INTERNET permission**, no account, no ads, no analytics, no crash SDK. Everything is sorted on the phone.
- **Business:** free. An entitlement layer (`Entitlements.isEnabled(Feature.x)`, all true today). **No billing library.**
- **The first rule of the product:** it is an SMS app. Every received message is stored and shown under All, whatever a rule, card or sort says. The only exception is a sender the user blocked, and those stay readable in Spam and blocked.
- **Support email and privacy policy:** the same setup as Trawl (`specs/decisions.md` D17 and D23 there). Confirm the GitHub repo name with me.

## 3. Files to create

`CLAUDE.md` · `specs/requirements.md` · `specs/plan.md` · `specs/decisions.md` · `specs/kuber-patterns.md` · `specs/channel-api.md` · `specs/engine.md` · `specs/delivery.md` (§7) · `specs/notifications.md` (§8) · `specs/build/status.md` · `specs/playstore.md` and `specs/play-console-steps.md` (§13) · `PRIVACY_POLICY.md` · `LICENSES.md` and the in-app licences screen.

## 4. Architecture

- **Flutter UI** on Trawl's and Kuber's stack and versions (Riverpod, go_router, hand-written models, no freezed, no json_serializable, no flutter_launcher_icons). Fonts bundled. The splash is native.
- **Kotlin engine**, running without Flutter: receive, store, sort, notify, send, MMS, schedule, deliveries, rules, search index, backup. **Receiving a message must never start Flutter.** Notifications, their buttons, inline reply, the full-screen alert, "reply with message" from a call, and share targets work with Flutter not running.
- **Source of truth:** Android's message store for message content. Our Room database holds the index, categories, transactions, deliveries, rules and user state, as in `08` §4 to §6. Flutter never keeps its own copy: it reads pages through the channel.
- **Settings** the engine needs live natively; UI-only settings follow Kuber's provider and are read before the first frame.
- **MMS:** the AOSP PDU classes copied into our source as `10` §2.5 says, with transfers through `SmsManager`.
- **No foreground service and no WorkManager.** One `AlarmManager` alarm for the earliest of: scheduled send, bill reminder, travel reminder, "Did this arrive?", food-card expiry, OTP clean-up, recycle-bin clean-up. If you find a foreground service is truly needed, stop and ask me: it means a Play declaration and a second video.
- **No INTERNET:** a build check compares the permissions of the merged **release** build with a committed list and fails on any difference. Debug and profile builds get INTERNET from Flutter's tooling, so check release.

## 5. Flutter ↔ Kotlin channel

Pigeon (typed) for commands and queries, and one event channel that says **what changed**, never the content. Lists are keyset-paged. Every command is idempotent and returns a typed result or an error with its `07` row. Write `specs/channel-api.md` before building it. No message text goes into logs, crash output or `toString()`.

## 6. Engine rules

Build `04` to `08` in full. The parts most likely to go wrong:

- **Receive:** store, sort, read only what this notification needs (code, money fields, or which parcel it belongs to), then notify, all straight from the receiver. Pairing, totals and indexing follow. If any step fails or takes longer than 300 ms, notify at once with the plain template and update it when the details are ready: **a message must never go unannounced because our code failed.**
- **Send:** row first, then the radio. One result per part. Never resend by itself when the message might have gone.
- **SIM:** the pill always resolves to a real SIM: chat lock, else the SIM of the last received message, else the setting. Never switch silently.
- **Role lost:** stop all SMS access at once, cancel the alarm, keep drafts, show the "Set as default" screen.
- **Restore and import:** map unknown SIM ids to a present one and count rows afterwards. Android 16 drops such rows silently.
- **Sync:** message ids can be reused, so identity is id plus fingerprint (`08` §6).
- **Sender identity:** `VM-HDFCBK-S` and `VMHDFCBKS` are the same chat; `AD-HDFCBK-T` is another.

**Money after 1 January 2027.** RBI lets banks skip SMS alerts for payments of ₹500 or less, so totals are incomplete by design.
- Every total is labelled "From bank SMS". Never say spending, budget or expenses.
- **Balance gap:** per account, take two consecutive messages that both state a *balance* (never an available limit). `gap = first balance + credits − debits − second balance`, using every counted message, own transfer and card bill between them. Show it only when it is at least ₹1, both messages belong to the same account, and nothing between them is in "Not understood". A positive gap reads "left this account without an SMS"; a negative one "arrived without an SMS". It is never a transaction and never in a total.

**Also in v1:**
- **Speech-to-text:** Android's on-device recogniser where the phone has one. Otherwise the system one, after telling the user that their speech service may use the internet even though this app can't.
- **Add to Kuber:** check whether Kuber (`com.grs.kuber`) already accepts an intent or link that opens a prefilled transaction. If it does, use it. If not, hide the button and write the smallest Kuber change needed in `specs/kuber-link.md`. Don't edit Kuber.
- **Travel reminders:** from booking texts with a clear date and time (train, flight, bus). One reminder the evening before by default, with Off in settings. No date, no reminder.

## 7. Deliveries

Write `specs/delivery.md` from these rules, then the tests, then the code. It is pure Kotlin with no Android imports.

### 7.1 Which messages count
A new category, **Delivery**, tested after the Transaction rule and before the offer rule in `05` §2. A message qualifies when it comes from a **letter sender or short code**, has a delivery status phrase (7.3) and has no offer wording, unless it also carries an ID and a status.
- **An ordinary mobile number never creates or updates a card**, whatever it says. Riders texting from a mobile stay in Personal, and fake couriers go through the scam check.
- Suffix `-P` never qualifies. Travel and hotel bookings stay in Others.
- A message with the is-OTP flag stays in **OTP**. If it is a delivery code and matches an open card by ID, or by shop with only one candidate, the card also shows the code until the parcel is closed.
- User corrections and "Move to" work for Delivery as for any category.

### 7.2 Which parcel a message belongs to
Pull out every key: **tracking ID** (after AWB, tracking, shipment, consignment, waybill, or inside a tracking link), **order ID** (after order, order ID, order no), item name, shop and courier. Links are read as text and **never opened**. IDs are compared in upper case without spaces and hyphens.

First match wins:
1. **Same tracking ID** as a parcel that is open or had a message in the last 45 days: same parcel, **from any sender**.
2. **Same order ID and same shop:** same order. If each side has a different tracking ID, they are two parcels of one order.
3. **One message holds both an order ID and a tracking ID:** it joins the two, and any cards that already held one of them become one.
4. **No shared ID, but the courier's text names the shop** (or the shop's text names the courier), exactly one open parcel of that shop has no tracking ID, and it is within 10 days: link it, marked "Linked automatically", with **Separate**.
5. **No ID at all:** same sender, exactly one open parcel fits (item name agrees or is missing, status could follow): attach it.
6. **More than one parcel could fit:** never pick. Make a new card and offer "Same parcel?".
7. Otherwise, a new card.

Safety rules:
- **Two different tracking IDs are never merged**, by rule or by suggestion. Only the user can do it.
- An ID of digits only and under 10 characters is matched only within the same shop or courier: short numbers repeat.
- An ID seen again after 45 quiet days is a new parcel, because shops reuse numbers. A **return** may point to an order from the last 120 days and makes a linked return card.
- A user's Separate or merge is remembered and never undone by a later message or by sorting again.
- The same message linked twice, or the same status from two senders, adds one step, with both messages listed.

### 7.3 Status
Ordered, Packed, Shipped, In transit, Out for delivery, Ready for pickup, Delivered · Delayed, Delivery failed, Held · Cancelled, Returning, Returned · and for returns: Pickup scheduled, Picked up, Refunded.
- The **newest message by sent time** decides, not the order of arrival. Within 30 minutes of each other, the further step wins.
- Delivery failed can go back to Out for delivery. After Delivered, only a return changes the status.
- Read negatives properly: "could not be delivered", "will be delivered", "delivered by 8 PM" and "not delivered?" are not Delivered.
- Expected dates: "today", "tomorrow", weekday names and written dates, worked out from the message's sent time.
- Always store and show the time of the message the status came from.

### 7.4 Closing
- Delivered, Cancelled and Returned close the card by themselves (at once, or at the end of the day, as set), with Undo.
- **The user can mark a card Delivered or Closed at any time.** Later texts are added to its history quietly. Only Delivery failed, Held or a return reopens it, saying why.
- **"Did this arrive?"** appears 2 days after the expected date, or after 7 quiet days when there was none. Yes, Not yet (asks again after 3 days), Close. After 21 quiet days it moves to history as "No final SMS".
- **Food and quick orders** close 4 hours after their last text and are never asked about.
- **First import:** build cards only from the last 30 days. Older parcels go straight to history, with no questions and no notifications.

### 7.5 Tests
The study's corpus has only 20 genuine delivery messages and **none where two senders share a parcel**, so its rules are unproven here. Before writing the matcher:
- **A test-writing subagent that sees only 7.1 to 7.4 by their outcomes** writes at least 150 invented delivery messages in English, Hinglish and Hindi, covering at least 40 parcels: shop and courier on one parcel, three senders on one parcel, one order in several parcels, two open parcels from one shop, reused IDs, late and out-of-order texts, returns, cash on delivery, delivery codes, food, quiet parcels, lookalike scams, and offers that say "free delivery".
- Hold back 30% and don't tune on it. **Gates on the held-back part:** no two different parcels merged, no card from a mobile number or an offer, status right for at least 95% of messages, and linking right for at least 90% of messages that belong together.
- Also write a **held-back set for `05`** (sorting and money, at least 20% per category), by a subagent that hasn't read the rules. The current rules were tuned on the corpus they are measured with.

## 8. Notifications

Write `specs/notifications.md` first. Everything is native, and built from the design's layouts.

- **Level per chip:** Custom, Simple, Silent, Off, with the design's defaults. **Nothing is Off by default**, and only Promotional is Silent.
- **Custom layouts:** decorated custom views with a collapsed and an expanded layout for OTP, Transactions and Delivery. The expanded view always holds the **complete original message**. Check Android's current height limits and test at the largest font, in dark mode, and on Android 10 to the newest. If building a custom layout fails, post the standard template.
- **Personal chats** use Android's conversation style with inline reply, not a custom layout.
- **Copy code** and **Mark as delivered** work from the notification. On a locked phone they ask for an unlock. A copied code is marked sensitive.
- **Lock screen:** a public version without code, amount, tracking ID or delivery code, unless the user turned it on. This follows the is-OTP flag, not the chip.
- **Deliveries:** one notification per parcel that updates in place. Don't use Live Updates: Google's guidance says they don't suit package tracking.
- Reading a message anywhere removes its notification.

**Rules**
- When: sender is, chip is, text contains, amount above, SIM, time between. All conditions must match. Then: Loud, Normal, Silent, Don't notify, Full screen, plus sound, vibration and a note.
- **Rules change notifications only.** Nothing in this code path can write a category, block, move, hide or delete. Add a test that proves it.
- Order: blocked sender (never notifies), then the **first matching rule**, then a muted chat, then the chip's level, then quiet hours. A rule set to Loud or Full screen passes through a muted chat and quiet hours. The editor says so.
- Rules are checked before the notification is posted. If an amount can't be read, an amount condition doesn't match.
- Android fixes a channel's sound once it is made. So each rule with its own sound gets its own channel, removed with the rule.
- Warn in the editor when a rule would silence OTPs or bank texts. The test button uses an invented message.

**Full screen**
- Play grants `USE_FULL_SCREEN_INTENT` by itself only to calling and alarm apps. Check with `canUseFullScreenIntent()`, send the user to Android's setting when they first choose it, and fall back to a pop-up when it is refused.
- It is a small native screen, not Flutter: note, sender, a preview that respects the lock-screen setting, Open, Mark as read, Dismiss. Android normally shows it only when the phone is locked or its screen is off; otherwise it is a pop-up. Say so in the explainer.
- At most one at a time. Several matching messages update the same screen.

## 9. UI

- Build `core/widgets/` first (Trawl's ported Kuber widgets renamed, plus the handoff's new ones), with a golden test in light and dark for each. Then build screens from them only.
- One token source (`messages-tokens.css` to Dart, with a test that compares them). No hardcoded colours, sizes, radii or durations.
- **Theme page and motion setting exactly as in Kuber.** Airmail is added first and is the default; wallpaper colours are off by default.
- **Settings:** every v1 row of `02`, changed by §1 and the design, from one table that also feeds the search index. Each setting is on one page. A test fails when a shown setting is read nowhere, or a row is missing from search. Settings search opens in the header.
- **New Kuber variants:** a FAB that collapses to its icon and sits left, centre or right, and a tall header that collapses. Collapse is per screen, not one global flag as in Kuber.
- **Text selection:** *Select text* is character by character inside one message. *Select* is whole messages. Both are in the menu.
- The composer stays above the keyboard with three-button and gesture navigation and at the largest font. A draft survives rotation, folding and the app being killed.
- Words: plain, short, sentence case, no em dashes. Error messages and buttons come exactly from `07`.

**Faults Trawl already met:** `enableSuggestions: false` makes some phones open a secure keyboard, so use it only for passwords. An action must stay undoable for longer than its Undo message shows. Permission pages must refresh when the user returns from Android's settings.

## 10. Performance

It has to feel instant. That is the main complaint about the app we replace.

- Targets are in `08` §2. On a mid-range phone with 20,000 messages: first frame within 400 ms, chat list usable within 600 ms, a chat opens within 150 ms, a chip switches within 80 ms, search answers a keystroke within 150 ms, and a notification appears within 600 ms of receipt with the app not running.
- **Speed gate, at the end of phase 2, before other screens are built:** a release build with the real engine, chat list and chat screen, on an emulator with 20,000 messages from the seeder, then on my phone, where **I** switch the default app and read out only the timings the app shows. If the list isn't usable within 1 second on my phone, stop and show me what costs the time.
- First import shows the newest chats at once and never blocks. It resumes after a kill.
- Never read Android's message store on the main thread or to draw a list. Rows rebuild only when they change. Heavy work stays off both main threads.
- Record cold start, memory and APK size at each phase in `specs/build/performance.md`. Emulator numbers only show regressions.

## 11. Testing

- **Kotlin (JVM):** sorting, money, pairing, balance gap, deliveries, rules, masking, PDU parsing with broken input, SIM choice, alarm choice, every error code. Run the full corpus with sender hyphens and without.
- **Emulator:** everything `09_test_matrix.md` marks I, on Android 10, 11, 14, 16 and 17, plus a 2 GB device. Drop its Android 8 rows. Use `tools/seeder` and `tools/send_live.sh`; copy them into the repo first, since the study folder is read-only. Note their limits: one SIM only, and Android 16 drops emoji.
- **Notifications:** screenshots of each kind, collapsed, expanded and locked, light and dark. Look at each one.
- **Dart:** widget tests for the chat row, composer, delivery stack, rule editor and settings search, and goldens for every component. Open every changed golden and say what changed.
- **Backup round trip:** export, wipe, restore, identical counts, with deliveries, rules and corrections kept.
- **My phone:** write `specs/build/phone-test.md`, with at most 40 numbered steps in the style of the study's manual script, marking the ones that cost money: both SIMs, MMS and audio on each, group MMS, scheduled sends (idle, restarted, switched off), notification reply, full screen, and force stop. I run it and report back. Fix what fails and give me only the steps to repeat.

## 12. Phases

1. **Foundation:** project, theme, tokens, motion, copied widgets with goldens, settings table and search, entitlements, `CLAUDE.md`, specs, permission check, icon and splash.
2. **SMS core:** role, receive, send, multipart, two SIMs, index, import, sync, the sorting rules of `05` §1 and §2, chat list, chips, chat, composer, basic notifications, errors. **Speed gate.**
3. **Money:** the rest of `05`, all of `06`, corrections, scam warning, Transactions, Group by bank, balance gap, reminders.
4. **Deliveries:** §7 with its tests first.
5. **Notifications:** §8.
6. **MMS and extras:** pictures, video, files, contact cards, audio, groups, scheduling, speech-to-text, starred, archive, recycle bin, search, Analytics, share targets, Add to Kuber.
7. **Safety and data:** backup, restore, import, app lock, Permissions, FAQ, About, Report a problem, first run.
8. **Polish:** the polish prompt's audit and device walkthrough, accessibility (TalkBack, contrast, largest font on 360 dp), size and startup.
9. **Test, fix, repeat:** the full suite, the reviewer's findings and my phone results, until nothing is open except what I accept as a known limit.
10. **Release material:** §13. **The video comes last, from the final release build.**

## 13. Play Store material

I have published ten apps, so keep the console steps short: only what is different for an SMS app. Check the **current** Google Play pages while writing, and link them.

**`specs/playstore.md`**
- **Title:** `Sorted SMS`.
- **Short description (80 or fewer):** e.g. "Every SMS sorted: OTPs, bank alerts, deliveries. Private, no ads, no internet." (78).
- **Full description:** the first lines say it is a **default SMS and MMS app** and that it appears as **Messages** on the phone. Then sorting, deliveries, notifications and rules, two SIMs, scheduling, privacy. True to the app: totals come from bank SMS, deliveries come from SMS, no RCS. No other app's name.
- Category, tags, data safety answers (checked against the merged release build), content rating.

**`specs/play-console-steps.md`**
- The **SMS permissions declaration**: core function "Default SMS handler", text ready to paste, and the video link.
- `USE_FULL_SCREEN_INTENT`: declare it, and answer that the app is **not** a calling or alarm app, so users grant it themselves. If the form asks for a video, use the second one below.
- `SCHEDULE_EXACT_ALARM` and `READ_CONTACTS`: why, and what the console asks today. Why `USE_EXACT_ALARM`, `INTERNET` and call-log permissions are **not** used.

### 13.1 The permission video (last step, required)

Make it only after phase 9 is finished and nothing is left to fix. The work isn't done until this file exists and has been watched.

**File:** `specs/playstore/sms-permission-demo.mp4`. 60 to 100 seconds, portrait, 1080 px wide, H.264, short captions, no sound.
**Recorded on:** a clean emulator with the **final release build** and invented messages only. Demo mode on for the status bar, no debug banner, no real names or numbers.

**Shots, in this order:**
1. Open Messages for the first time. The welcome screen says what it is.
2. The "Make Messages your SMS app" screen, then **Android's own default SMS dialog**, accepted.
3. **Only then** the permission requests. This order is what Google checks.
4. Existing messages appear, sorted into chips.
5. A message arrives while the app is closed: the notification, then the chat.
6. Reply and send. The bubble shows Sent.
7. An OTP arrives: the notification with Copy code.
8. Transactions and Delivery, with the caption "Sorted on the phone. No internet permission."
9. Schedule a message.
10. Make another app the default in Android's settings. Messages stops and shows "Set as default".

**How:** script the run so it can be repeated. Record with `adb shell screenrecord` in parts under 3 minutes and join them with `ffmpeg`. Inject messages through the emulator tools. The emulator can't prove real sending, so don't caption it as proof of that.

**Then check it:** pull a frame every 2 seconds and look at all of them. Every caption is readable and matches its picture, the role dialog clearly comes before the permissions, nothing real is visible, and no shot is blank, stuck or garbled. Fix and record again until it is clean. Say how long it is and what each part shows.

**Second video, only if a form asks:** `specs/playstore/full-screen-demo.mp4`, 20 to 30 seconds: make a rule, allow full screen in Android's settings, lock the phone, a matching message arrives, the alert shows, open it. **A foreground service video is needed only if one was added with my approval** (§4). In that case make it the same way.

Write the YouTube title and description for each video in `play-console-steps.md`. I upload them as **Unlisted** and paste the links.

## 14. Done means

- Every test is green, the reviewer has no open finding, and my phone script has passed or its failures are accepted as known limits.
- The merged release build has no INTERNET permission and matches the permission list.
- The §7.5 gates and the targets in `05` §10.1 are met on held-back messages.
- The speed targets are measured on a real phone, and the numbers are written down.
- The privacy policy, licences, store text, console steps and **the permission video** are in the repo.
- A final summary: what was built, what differs from this prompt and why, **what was seen on a real phone and what wasn't**, and what needs me (signing key, video upload, store images from prompt 3).
