# Messages build plan

Status: **approved 23 Dec 2026**, with every recommendation in section 1. Progress is in `build/status.md`.
Paths like `05` §2 mean `messages-study/specs/05_...`. "Prompt" is the kickoff prompt. "Handoff" is `specs/design/Messages-design/HANDOFF.md`.

## 1. Decisions needed

"Go with your recommendations" settles all of them. 5 and 7 also need something from you when we get there.

| # | Question | Recommendation | Needed by |
|---|---|---|---|
| 1 | **Notification levels.** Prompt §8 asks for Custom, Simple, Silent and Off per chip, plus quiet hours. Handoff §2.18 says your later review removed both: one on/off switch per kind, and anything finer is a rule | Follow the design. Custom layouts are always used for OTP, Transactions and Delivery, with the plain fallback. Promotional is silent. "Quiet hours" becomes a rule using "Time is between" | Phase 1 (settings table) |
| 2 | **Numbers per chip.** Prompt §1 says figures sit behind a small button per chip "as designed". The design removed that button, shows "2 unread out of 5 total" instead, and keeps money out of Analytics | Follow the design. Month totals stay in Transactions, Group by bank | Phase 1 |
| 3 | **Screens with no board** (list in §2.3). The prompt says ask, don't invent | Build them only from components already on a board, with the study's wording. Nothing gets a new visual style. I list each one in `decisions.md` with a screenshot | Phase 2 |
| 4 | **Receiving MMS in Phase 2, not Phase 6.** At the speed gate you make this your real SMS app. With MMS receiving missing, a picture message arriving that day would be lost | Move MMS download, storage and a basic picture bubble to Phase 2. Sending MMS stays in Phase 6 | Phase 2 |
| 5 | **Release key before the speed gate.** Android can't update an app signed with a different key. If the gate build uses a debug key, moving to the real one means uninstalling, which loses rules, stars and corrections (not your messages) | You create the key before the gate. I give you the one command, and never see the password | End of Phase 2 |
| 6 | **Add to Kuber.** Kuber already accepts a link with type, amount and name (§6.4). The board also promises date and account, which Kuber ignores | Ship with the three that work, and show only those on the sheet. Put date, account and reference in `kuber-link.md` as a small Kuber change for you | Phase 6 |
| 7 | **Emulator images.** Your test list needs Android 10, 14 and 17. None is on this Mac, and only **18 GB is free** | Allow three downloads from Google's SDK manager. I run one new emulator at a time. Freeing about 20 GB first would be safer | Phase 2 |
| 8 | **GitHub repo name.** The privacy policy link depends on it | `singhgautam7/Sorted-SMS`, public before submission. Support email as in Trawl: singhgautam.dev@gmail.com | Phase 7 |
| 9 | **Scheduling a picture message.** The board's Attach sheet has Schedule, and the study moved scheduled MMS to v1.1 | Text only in v1. With a picture attached, Schedule is disabled and says so | Phase 6 |
| 10 | **"Did this arrive?"** The prompt gives it an alarm, but no board shows a notification for it | One silent standard notification under the Delivery switch, plus the card as drawn | Phase 4 |

## 2. The design folder

### 2.1 What is there
- 368 boards: 181 screens in light and dark, plus 6 single boards (Pure black x2, icon x2, colours, motion). Every board the handoff names is on disk.
- **Icon set complete**: foreground, background, monochrome, preview, splash light and dark, notification icon, Play image.
- Tokens: 64 colour roles in light, dark and Pure black. The handoff's table and the CSS agree.
- 10 new animations, each with Expressive, Subtle and Off. Everything else is Kuber's motion.
- 24 new components, 17 reused from Kuber.

### 2.2 Contradictions and how I'll settle them
Beyond decisions 1, 2, 6, 9 and 10. Tell me if you disagree with any.

| Subject | Conflict | Ruling |
|---|---|---|
| Motion setting | The polish prompt bans one. Your prompt and Kuber have one | Keep it, exactly as Kuber |
| Main button position | Kuber puts it on top of the stack. Handoff §2.8 puts it lowest | Handoff |
| Header default | Study: Normal. Handoff: Tall | Tall |
| Full screen alerts | `04b` advises against them. You and the design want them | Keep. Off until the user allows it, with a pop-up fallback |
| Lock screen default | Study: sender and text. Board: Sender only | Sender only |
| Buttons on notifications | Study has a setting. The design fixes them per kind | Design |
| Theme list | The board shows 18 families. Kuber has 20, including Azure, Meadow and Coral | All of Kuber's plus Airmail, since you asked for Kuber's page exactly |
| Search | Study shows money totals. Handoff §2.17: senders and messages only | Handoff |
| SIM setting "Ask each time" | The prompt says the pill always shows a real SIM | A new chat with this setting asks before its first send. After that the pill always shows a SIM |
| "Move to Delivery" on a mobile number | The board offers it. Prompt §7.1: a mobile never makes a card | It moves the message to the chip and never makes a card |
| Refund texts | One can pass both the Transaction and the delivery test | It stays in Transactions. If its order ID matches a return card, that card also shows Refunded |
| Setup permissions board | Shows Allow buttons. Per `04` §1.1, the SMS role itself grants contacts, phone, microphone and notifications | See risk R3 |

### 2.3 Screens and states with no board
- **Deliveries:** card reopened after failing, "Separate" confirmation, muted updates, history entry "No final SMS".
- **Rules:** sound picker, sender picker, time picker, reorder (the first match wins, so order matters), delete.
- **Chats:** mute lengths, block confirmation, attachment viewer, video, file and contact card bubbles, group details, long press on a link, number or UPI ID.
- **Transactions:** merge, hide, rename and change the type of an account, unlink a pair, the Hidden and excluded list.
- **Behind the profile icon:** licences, What is new, backup password on restore, app lock setup, "why it was sorted here".
- **System:** picking a chat for something shared from another app, asking for exact alarms, telling the user their speech service may use the internet.
- **Layouts:** landscape and wide screens. v1 resizes cleanly in one pane; two panes are v1.1 in the study.

### 2.4 Out of v1
As the study tags them: bubbles, home screen widgets, two-pane tablets, scheduled MMS, custom bill reminders, automatic backups, blocking by number pattern, linking a debit card to its account. Removed by you: blocked words, saved searches.

## 3. Architecture

```
Flutter UI (Riverpod, go_router)
   |  commands, queries (Pigeon)        ^  one event stream: what changed, never content
   v                                    |
channel/ ───────────────────────────────┘
   v
Engine (Kotlin, one process, no Flutter)
   ├── receive, send, mms, schedule     Android's message store = the content
   ├── sorting, money, delivery, rules  pure Kotlin, no Android imports
   ├── notify, alert                    native layouts and one native activity
   ├── index, search, sync, backup      Room = index and user state
   └── alarm                            one AlarmManager alarm
   ^
Android: SMS and MMS broadcasts, boot, alarm, notification buttons, call reply, share
```

- **The receiver never touches Flutter.** `Application.onCreate` opens nothing heavy. A Flutter engine exists only while its activity does.
- **Receive path:** write to Android's store, sort, read what the notification needs, notify. A 300 ms timer runs from the start. If it fires first, or anything throws, the plain notification goes out and is updated later. Pairing, totals and indexing follow.
- **Send path:** the row is written and claimed before the radio is called. One result per part. A row claimed as sending is never sent again by itself.
- **Lists:** Flutter asks for keyset pages of ready-made rows. `chat_summary` is kept up to date in the same transaction as each message, so a list never scans messages.
- **Fast start:** Kotlin reads the first page of the opening chip while Flutter starts, so the first query is already answered.
- **One alarm**, set for the earliest thing due. It is exact only for a scheduled send. Reminders and clean-ups use an inexact one and also run at app start.
- **App lock** uses Android's own prompt. **Pickers, camera, sharing and links** go through small native calls. None of them needs a plugin.
- **Pictures:** Kotlin makes downsized thumbnails with Android's decoders and keeps them in a cache folder. Flutter draws the file.
- **Entitlements:** `Entitlements.isEnabled(Feature.x)`, always true. One small file, as in Trawl.

### Kotlin packages (`com.grs.sms`)

| Package | Owns |
|---|---|
| `store` | Android's SMS and MMS store: read, write, observe |
| `receive`, `send`, `mms` | Broadcasts, parts, results, PDU classes, transfers |
| `sorting`, `money`, `delivery`, `rules` | Pure logic and its word lists |
| `data` | Room, import, sync, search |
| `notify` | Channels, layouts, buttons, full screen alert |
| `system` | Role, SIMs, alarm, boot, settings, backup, app lock |
| `channel` | Pigeon output and its implementations |

Flutter follows Trawl: `lib/core`, `lib/features/<name>`, `lib/shared/widgets`.

## 4. Packages

Same toolchain as Trawl, already working on this Mac: Flutter 3.47.6, AGP 9.1.0, Gradle 9.3.1, Kotlin 2.4.0, KSP 2.3.16, Java 17. Min SDK 29, **target 36**, compile 37.
Google Play has required API 36 for new apps [since 31 August 2026](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en).

| In the app | Version | Licence | For |
|---|---|---|---|
| flutter_riverpod | 2.6.1 | MIT | State, as Kuber |
| go_router | 14.8.1 | BSD-3 | Routes, as Kuber |
| shared_preferences | 2.5.6 | BSD-3 | UI-only settings |
| dynamic_color | 1.9.0 | Apache-2.0 | Wallpaper colours |
| material_color_utilities | 0.13.0 | Apache-2.0 | Theme maths |
| fl_chart | 1.3.2 | MIT | Analytics, with Trawl's bar chart |
| intl | 0.20.3 | BSD-3 | Lakh grouping, dates |
| Room runtime, ktx | 2.8.5 | Apache-2.0 | Index and user state |
| kotlinx-coroutines-android | 1.11.0 | Apache-2.0 | Engine |
| androidx.core | 1.20.0 | Apache-2.0 | Notifications, share shortcuts, FileProvider |
| AOSP PDU classes | commit pinned when copied | Apache-2.0 | MMS encoding, copied into our source |
| Inter, JetBrains Mono, Instrument Serif | as Trawl | OFL | Fonts |

**Build and test only:** pigeon 31.1.0 (BSD-3), mocktail 1.0.5 (MIT), flutter_lints 6.0.0 (BSD-3), JUnit 4.13.2 (EPL-1.0), Robolectric 4.18.1 (MIT), coroutines-test, androidx.test (Apache-2.0).
Versions come from Trawl's lockfiles and the study. I confirm each licence from its own files when writing `LICENSES.md`.

**Different from the study**
- Room 2.8.5, not 3.0: Trawl's setup works today and nothing here needs 3.0. Search uses FTS4 either way.
- No Coil, `biometric`, DataStore or serialization library: Android covers each of them from API 29.
- No `flutter_svg` or `flutter_native_splash`: icons are vectors or font glyphs, and the splash is a few resource files.

**Size:** Trawl's arm64 build was 12.1 MB with a download engine and media libraries. This app has neither, so I expect 12 MB or less. Measured at every phase.

### Permissions in the release build
The build fails if the merged release manifest differs from a committed copy of this list. Trawl has no such check, so this is new.

| Permission | Why |
|---|---|
| `SEND_SMS`, `RECEIVE_SMS`, `READ_SMS`, `RECEIVE_MMS`, `RECEIVE_WAP_PUSH` | Being the SMS app |
| `READ_CELL_BROADCASTS` | Without it Android 16 returned no default SMS app, seen in the study |
| `READ_PHONE_STATE`, `READ_CONTACTS` | SIMs, names |
| `RECORD_AUDIO` | Voice messages, dictation |
| `POST_NOTIFICATIONS`, `USE_FULL_SCREEN_INTENT`, `VIBRATE` | Notifications |
| `SCHEDULE_EXACT_ALARM`, `RECEIVE_BOOT_COMPLETED` | Scheduled sending |
| `USE_BIOMETRIC` | App lock |
| `com.grs.sms.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | Added by androidx.core, private to the app |

Not requested: `INTERNET`, `ACCESS_NETWORK_STATE`, `CAMERA`, media or storage, call log, `USE_EXACT_ALARM`, any foreground service.

## 5. Data model

`08` §4.2 as written, without `saved_search`. Money is in integer minor units. Lists page on `(date, id)`.

| Table | Holds |
|---|---|
| `message` | One row per Android message: ids, sender key, date, box, SIM, read, category, deciding rule, is-OTP flag, fingerprint |
| `message_fts` | Search text plus extra terms (digits cut from `XX4821`, amounts without commas) |
| `chat_summary`, `chat_state` | List rows per chat and chip; pin, archive, mute, SIM lock, draft |
| `txn`, `account`, `txn_link` | Transactions, accounts, pairs. Edits are stored beside the parsed value |
| `upcoming`, `trip` | Bills and announced debits; bookings with a clear date and time |
| `parcel` | Item, shop, courier, status, status time, expected date, state, closing reason, return of |
| `parcel_key` | Tracking and order IDs, with the shop or courier they belong to |
| `parcel_message` | Which message added which step, and how it was linked |
| `parcel_override` | The user's merges and separations. Never undone by re-sorting |
| `rule` | Conditions, action, sound, note, order |
| `user_state`, `sender_rule`, `block` | Stars, corrections, sender rules, blocked senders |
| `scheduled` | Text, SIM, UTC time and zone, claim state |
| `recycle_bin`, `sync_state`, `search_history` | Full copies of deleted messages; checkpoints; last 20 searches |

- User state is keyed by sender, time and a hash of the text, so it survives a restore and reused message ids.
- A small snapshot file holds user state, so a damaged database can be rebuilt.
- The database is left out of Android's cloud backup, so no message text leaves that way.

### Settings
One `settings.json`, as in Trawl: key, page, type, default, limits, choices, search words, and which side owns it. It feeds the pages, the search and Kotlin's defaults. Two tests: every shown setting is read somewhere, and every row is found by search. Rows are `02`'s v1 rows, minus blocked words, notification buttons and per-category links, plus the rows the handoff adds.

## 6. Channel API and engine notes

`channel-api.md` is written in full before the code. Outline:

| API | Commands |
|---|---|
| `ChatsApi` | page of chats per chip, counts, pin, archive, mute, mark read, delete, undo, move to, block |
| `ThreadApi` | page of messages before, after or around one; info; star; draft; media and links |
| `SendApi` | send, cancel during the delay, retry, schedule, edit, delete, SIM choices, size limits |
| `MoneyApi` | months, banks, accounts, details, edit, exclude, unlink, upcoming, not understood |
| `DeliveryApi` | stack, details, mark, close, separate, same as, mute, history |
| `RulesApi` | list, save, reorder, delete, test, warnings |
| `SearchApi` | query with filters, history, index progress |
| `SettingsApi`, `SystemApi` | read, write; role, permissions, checks, app lock, pickers, links |
| `BackupApi` | export, preview, restore, import, progress |

- Every command can be repeated safely and returns a typed result or an error with its `07` row. The study gives those rows no ids, so I number them E-01 onwards in its order. One table in Flutter holds the words, and a test compares the notifications' copy with it.
- Events carry ids and kinds only. Generated classes that hold text get no readable `toString()`, and a test checks it.

### 6.1 Sorting order
1 blocked sender, 2 message correction, 3 sender rule, 4 saved contact, 5 OTP, 6 government, 7 mobile number (scam check, else Personal), 8 `-P` or six-digit header, 9 Transaction, **10 Delivery**, 11 offer wording, 12 Others.
This is `05` §2 with blocked words gone and Delivery added. The corpus files its 20 delivery messages under Others; our copy relabels them.

### 6.2 Deliveries
`delivery.md`, then the tests, then the code, all following prompt §7. Three agents that don't see each other's work: one writes the messages from the outcomes, one writes the rules, one scores the held-back 30%. Proposed gate for the chip itself on held-back messages: recall 90%, precision 95%.

### 6.3 Notifications
Collapsed content gets [as little as 48 dp, and expanded 252 dp](https://developer.android.com/develop/ui/views/notifications/custom-notification) on some versions. The design's collapsed views are drawn for 48 dp. A long message at the largest font may not fit the expanded view under its header, and Android's own template has a limit too. Early test 4 measures both. If the full text doesn't fit, the decorated header goes first, then the fallback template. If neither can show it all, I bring you the measurements.

### 6.4 Kuber link, read from its code
`kuber://app/add-transaction?type=expense&amount=2450&name=Blue%20Lotus%20Cafe`. The activity is open to other apps, and the form reads `type`, `amount` and `name`. I'll prove it on an emulator with Kuber installed. The amount carries no currency, so the button is hidden for foreign currencies.

## 7. Phases

After approval I build straight through and stop only at a failed gate, a decision only you can make, or something that needs your phone.

| Phase | Builds | Done when |
|---|---|---|
| **1. Foundation** | Git, project, theme, tokens, motion, copied widgets, settings table and search, entitlements, permission check, icon, splash, spec files | Goldens pass in light and dark. The release manifest matches the list. Early tests answered |
| **2. SMS core** | Role, receive, send, multipart, two SIMs, **MMS receiving** (decision 4), index, import, sync, sorting including Delivery, chat list, chips, chat, composer, basic notifications, errors | **Speed gate:** 20,000 messages on an emulator, then your phone. You switch the app and read me the timings. Over 1 second to a usable list: stop |
| **3. Money** | Extraction, pairing, Group by bank, corrections, balance gap, reminders, scam warning | Corpus and held-back targets in `05` §10.1 |
| **4. Deliveries** | Prompt §7, tests first | The §7.5 gates on held-back messages |
| **5. Notifications** | Layouts, rules, full screen, lock screen | Every kind seen collapsed, expanded and locked, light and dark, on each Android version. The "rules can't change messages" test passes |
| **6. MMS and extras** | Sending MMS, audio, groups, scheduling, dictation, starred, archive, bin, search, Analytics, share targets, Kuber | Rows of `09` that can run on an emulator pass |
| **7. Safety and data** | Backup, restore, import, app lock, Permissions, FAQ, About, report, first run | Round trip gives identical counts, with deliveries, rules and corrections kept |
| **8. Polish** | Walkthrough of every screen, TalkBack, contrast, largest font on 360 dp, size, startup | Audit list empty |
| **9. Test and fix** | Full suite, reviewer, your phone script (40 steps at most) | Nothing open except limits you accept |
| **10. Release** | Store text, console steps, then **the permission video from the final build** | I have watched the video frame by frame |

### Early tests in Phase 1
Each could change the plan, so they come first.
1. **What the role grants**, on Android 11 and 16, then 10, 14 and 17 as the images arrive (R3).
2. **A receiver with Flutter not running:** how long from broadcast to notification.
3. **Search** on Android 10's older SQLite with Hindi words and `XX4821`.
4. **Custom notification heights** at the largest font.

### Who does the work
I plan, brief, integrate and verify. Sonnet writes code and tests, Haiku does read-only checks, and Opus is used only where Sonnet has failed once. Each agent owns a list of files. `pubspec.yaml`, Gradle files, the manifest, `pigeons/api.dart`, `settings.json` and the Room schema stay with me. One agent drives an emulator at a time, always by serial. A reviewer that wrote none of the code checks each phase.

| Phase | Can run side by side |
|---|---|
| 1 | Theme and motion; widgets and goldens; settings table and search |
| 2 | Receive and send; import and sync; sorting; then list and chat screens |
| 3, 4 | Money logic and its screens; delivery messages, matcher and screens |
| 5 to 7 | Layouts, rules, full screen; MMS, search, scheduling; backup, first run |

## 8. Risks

| # | Risk | What I do |
|---|---|---|
| R1 | **A message is lost or not announced.** The worst thing this app could do | Store first. The 300 ms fallback. A test that breaks each step in turn and expects a notification and a stored message every time |
| R2 | **Sent twice, or sent from the wrong SIM** | Rows claimed before sending, no automatic resend, "Not confirmed" when unsure. SIM choice is a pure function with its own tests |
| R3 | **The role may grant the permissions by itself.** Then no permission dialogs appear, and the video's shot 3 has nothing to show | Early test 1. If so, the setup page shows what Android allowed and why, and the video captions that. The order Google checks still holds |
| R4 | **Speed.** Flutter's start is outside our control, and your targets are tight | First page read natively while Flutter starts, summary table, the gate before other screens are built |
| R5 | **Emulators can't prove much here:** no real radio, one SIM, no MMS network, and Android 16 drops emoji | Results are fed to our own receivers in tests. Real sending, MMS and two SIMs are proven only by your phone script. In the study's reading your phone had **no SIM**, so it will need both |
| R6 | **Sorting and delivery accuracy is unproven.** The rules were tuned on the corpus that measures them | Held-back sets written by agents that haven't seen the rules. Wrong guesses are easy to correct in the app |
| R7 | **Play review.** The SMS form takes weeks, and even test tracks need it. `READ_CELL_BROADCASTS` isn't on the default handler's list of permitted SMS permissions. Full screen alerts [need a declaration](https://support.google.com/googleplay/android-developer/answer/13392821) | The form explains each one. If full screen is refused, it can be taken out without touching rules |
| R8 | **Phone makers stop alarms**, so a scheduled message can be late | Exact alarm, re-armed at every start and boot. Late messages ask first. Your phone script covers idle, restart and off |
| R9 | **Disk space:** 18 GB free on this Mac | Decision 7. Builds are cleaned between phases |
| R10 | **A real phone is attached to this Mac at times** | Every command names an emulator serial, and the test script refuses anything else. I ask before each phone install |

## 9. Next, once you approve
1. Write `decisions.md` from §1 and §2.2, then `requirements.md`, `kuber-patterns.md`, `channel-api.md`, `engine.md` and `CLAUDE.md`.
2. Create the Git repo and project, and run the four early tests.
3. Build through to the speed gate, then ask for your phone.
