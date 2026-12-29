# Status

Updated 29 Dec 2026. Pick the work up from here.

## State
Every phase of the plan is built and on main. 1.1.0 (the owner's list of 29 Dec 2026, D61 to D72) is built and on main, not yet on the phone. Tests: 1,015 Flutter, 250 app, 153 engine (2 of them skipped), none fail. Release APK 11.9 MB, permissions match `permissions-release.txt`, no INTERNET.
Reviewed twice by somebody who wrote none of the code. All 15 findings are fixed.

| Part | Result on texts nobody had seen | Target |
|---|---|---|
| Sorting (D33) | Met | Met |
| Parcels (D41) | No wrong merges, no junk cards, links 97%, **status 93%** | All, all, 90%, 95% |
| Money (D40) | Counted 95%, amount 96%, direction 93%, name 77%, date 92%. In the 53 texts that count in totals: amount 53, direction 52 | 97, 99, 99, 75, 92 |

More tuning on examples has stopped helping either. The two misses are the owner's to accept or not.

## Waiting for the owner
1. Accept D40 and D41, or ask for another method. Confirm D37 (a shop's text that only names the courier asks "Same parcel?") and D42 (Android, not the app, decides whether a locked phone shows whole texts).
2. The release key exists. A phone that has a build signed with the debug key refuses the new one: back up in the app, uninstall, install.
3. Speed gate and `phone-test.md` on the phone, 40 steps.
4. Record the permission video again, setup changed (`tool/emulator/permission_video.sh` is updated, not run). Upload it as Unlisted and paste its link: `play-console-steps.md`. If a screen in it changes after the phone test, run `tool/emulator/permission_video.sh` again.
5. A tap on a scheduled text opens its chat, and a long press opens its menu. The study says a tap edits it. Keep or change.

6. D68 (one Contact entry, then text or card) and D69 (no `READ_PHONE_NUMBERS`).

## Seen on Android 16, 29 Dec 2026, release build, 23,000 invented texts
- Updating 1.0.0 to 1.1.0: a pin is kept, a refund shows its own amount, the bill takes the new total, one row for each card.
- A fresh install: nothing is allowed before the tap, a no to Contacts and Phone holds after the role, the microphone is not shown as allowed, and a text still goes out.
- Home: Recycle bin last and without swipes, Back to All. The profile sheet and Back to it. Analytics and its filters. What's new.
- A contact shared as text, on a network without MMS.
- Notifications: Delete and Undo on every kind, also with the app killed, a new message while Undo shows, and the bin off (gone after a minute). A changed order and a hidden button. The copy icon on a collapsed code at 360 and 411 dp.
- Not seen: two SIMs, a contact card sent as MMS, the first frames of the tour on a phone.

## Limits of 1.1.0
- A refund with a total due is read in English wording only.
- A debit and a credit card of one bank with the same last digits share a row.
- Without the Phone permission a phone with two SIMs sends from its default SIM only.
- With the app lock on or the bin off, Delete on a notification closes the shade, so Undo is seen only after opening it again.

## Checked again, 29 Dec 2026, Android 10, 11 and 16
- Fixed: a paid card bill opened again by a total outstanding, a notification Delete that fails half way, a message that took Undo's place, dead buttons after a reply, contact names kept after Contacts was turned off, blocked senders in Analytics, the week over New Year in two bars, words and counts broken over two lines at large text.
- Speed against 1.0.0 on the same Android 16 image with `-gpu host`: the same. Median frame 16 ms, cold start 574 ms (was 686). Without `-gpu host` the emulator draws in software and its frame times say nothing.
- Never start a test emulator with `-read-only`: `msg_play` went back to an older disk after it.
- Fixed after the owner's first setup: reminders for bills already in the history (seen on Android 10: two before, none after), and a second copy on Undo when Android ends the app in the middle of a delete.
- Not tried: Delete with the app lock on, two SIMs, a contact card by MMS, a real phone.

## Seen on emulators, 24 Dec 2026
- Android 10, 11, 16: role, receiving with the app dead, code, bank, person and parcel notifications.
- Android 10 and 16: a reply from the shade with the app dead goes out exactly once, also with the send delay on. A scheduled text goes out with the app dead.
- Android 16: full screen alert locked and unlocked, search over 20,000 messages, dark mode, app lock, encrypted backup and restore.
- Android 16, frame by frame: the motion of the welcome, setup, chip changes, OTP, Delivery, opening the parcel stack, opening a chat, the microphone turning into Send, and sending. Two faults found and fixed. The emulator draws too few frames to judge smoothness: that is for the phone.
- Largest font, 360 dp: four faults found, two causes fixed (Android 14 and later scale large text less, so the large layouts never showed).

- Without `READ_CELL_BROADCASTS` (removed from the app): on Android 10 and 16 a text still arrives with the app dead, is stored and announced. On 16 one sent from the app goes out once.
- All 187 boards were drawn: 155 set beside the app's screens, 28 more checked in the code. The differences that mattered are fixed.
- Updating over the last version on Android 16 with 21,000 texts: they sort themselves again and Bills appears. Banks lists no biller. The menu, its keyboard and the emoji icon behave.
- Importing a file of 482 texts on Android 16, with 21,000 already there: about 12 s, was 31 s. Texts now go to Android in batches.

## The new design of 24 Dec 2026
All 35 changes are built and were set beside their boards, light and dark: `design-update.md` has the list, the differences kept and why, and what was fixed on the way.
Seen on Android 16 in the release build: the tour from the profile sheet, the sheet opening, growing and folding, drafts, New message with a contact photo, the chat menu, a masked report, feedback, rate, export with real numbers, pin and mute, deleting a draft and Undo, the largest text, and motion at Expressive, Subtle and Off.

## Different from the boards on purpose
- See `design-update.md`, and D43, D45 and D46 for what the owner asked to keep.
- Nothing to show it with: "They will try again tomorrow", food orders, a parcel's time of day, the logos of Kuber and Mull.
- Scam reasons are worded for any sender, not only couriers. The recording panel has no waveform. "Save without a password" is a link.

## Not seen anywhere yet
- Government on a phone without a SIM: tested in code only, the emulator has an American SIM.
- Sending or receiving a real picture message, two SIMs, Android 14 and 17 (images not downloaded), real speed. The phone test covers all but Android 14 and 17.

## To watch in the phone test
- Step 28 to 29, full screen alert: on one emulator run Android refused the first alert although it had told the app it was allowed. Not explained. The app shows "Not allowed" and a Fix button whenever Android says no.

## Known limits
- "Sender only" works on the lock screen only when Android's own "Sensitive notifications" is off, and Android starts with it on. Settings and Check notifications say so and open that page.
- No motion of ours: Android's own date and time pickers.
- A phone number longer than the line wraps inside the number in the rules list at the largest font. Long shop names in money rows can do the same.
- Scheduled texts can be a minute or two late when Android's exact alarm permission is off. The app says so.
- No time of day for a parcel ("before 8 PM"): it would need a new column and nothing shows it on the boards.
- Wording that follows the boards but not the word rules: "what you spend, earn and save" (Kuber sheet), "messages you can not miss" (full screen page), "Mark read" beside "Mark as read".
- Emulators: `msg_low` (Android 11, port 5570), `msg_play` (Android 16, 5572, 20,000 invented messages), `msg_29` (Android 10, 5574), `msg_video` (Android 16, 5576, for the video). `emulator-5560` is other work.

Brief for every subagent: `specs/build/agent-brief.md`. Emulator helpers: `tool/emulator/lib.sh`, `sheet.py`.
