# Decisions

Newest first. This file wins over every other spec. "User" means decided in chat. "Plan" means a recommendation in `plan.md` the user accepted on 23 Dec 2026.

| # | Decision | By | Notes |
|---|---|---|---|
| D72 | A collapsed OTP notification has a copy icon beside the digits, unless Copy is off. It asks for no unlock: whoever can tap it sees the code already | **Owner, 29 Dec 2026** | Codes of up to 8 digits. Android draws it when the notification stands alone or pops up, not inside a bundle |
| D71 | Notification buttons follow one order for all kinds, set in Settings, and each notification takes the first three that fit. Delete is on every kind: it moves the message to the recycle bin, with Undo in the same place for 10 s. With the bin off the message is held 60 s for Undo, then gone. Delete asks for an unlock only with the app lock on or the bin off | **Owner, 29 Dec 2026** | Replaces D20 |
| D70 | Every update writes `CHANGELOG.md`, which the app shows as What's new: version as heading 1, then New features, Improvements, Bug fixes with bullets | **Owner, 29 Dec 2026** | A test compares its version with `pubspec.yaml` |
| D69 | A SIM without a number takes the one the user types in the "Send from" sheet. `READ_PHONE_NUMBERS` is not asked for | Claude, **owner to confirm** | It might find more numbers by itself, at the price of one more permission |
| D68 | "Contact" in the attach sheet picks a contact, then offers Add as text (name and the ticked numbers) or the card as MMS | Claude, after the owner asked for a suggestion | One entry instead of two that look alike |
| D67 | Analytics also has filters by category and SIM, sent, average, unread, the busiest hours and days, and a comparison with the same days before | **Owner, 29 Dec 2026** (chosen by Claude) | Messages only, still no money (D2) |
| D66 | Pages opened from the profile sheet lie over it, so Back returns to it. Its rows are those of Settings | **Owner, 29 Dec 2026** | |
| D65 | Unread count on the top left of the sender's picture, SIM 1 and SIM 2 spelled out | **Owner, 29 Dec 2026** | Replaces the row of the boards |
| D64 | Back on Home goes to All first, then leaves the app | **Owner, 29 Dec 2026** | As in Kuber |
| D63 | Transactions lists one row for each account or card ("bank, last digits"), not one for each bank | **Owner, 29 Dec 2026** | |
| D62 | Setup asks for contacts, phone and notifications before the SMS role, and a no is kept: what the user did not allow is not used, although Android grants it with the role | **Owner, 29 Dec 2026** | Replaces D27. `system/Consent.kt` |
| D61 | Recycle bin is the last category on Home. Archived, Drafts, Scheduled and Starred can be switched on. No swipe actions in any of them | **Owner, 29 Dec 2026** | |
| D60 | Picking a category glides its row to it (230 ms, 150 ms at Subtle, at once at Off). "0 unread out of 5 total" is not shown: with every chat read the line keeps only Unread only | **Owner, 24 Dec 2026** | At normal text sizes the line keeps its height, so the list does not move between categories |
| D59 | Floating header opens Kuber's sheet: a switch, and a card each for Always, When scrolling up and When scrolling stops with a small page that scrolls by itself under the real header. It stays open while choosing | **Owner, 24 Dec 2026** | Still pictures when the phone's Remove animations is on |
| D58 | A swipe on a chat acts past 40% of its width, or past 25% with a quick flick. Flicking back cancels it | **Owner, 24 Dec 2026** (it went off too easily) | Any quick flick counted before, however short |
| D57 | The header is Normal by default. Tall is One UI's: 0.39 of the screen with the status bar (0.25 from 960 dp, none below 480), the app icon and the name in the middle of the empty part, shrinking to the normal header and then the pill. It never rests half way, its empty part can be dragged, and a selection keeps the height | **Owner, 24 Dec 2026** | Replaces the 184 dp header and "tall by default" of HANDOFF 2.3. 0.39 is the default in Samsung's `AppBarLayout` and what Google Messages measures on a Galaxy. The setting "Category on opening" is now "Category on app open" |
| D56 | The app icon is the open bubble with a new-message dot, in place of the folded bubble: launcher, themed icon, splash, notifications, the app mark, About, app lock, Rate the app, the welcome tour and the Play pictures | **Owner, 24 Dec 2026** | `app-icon/icon.md`. The welcome's first page now shows the launcher icon itself, as `Welcome` does |
| D55 | "Your icon" offers a grid of 36 icons in place of a field for an emoji, as Kuber's picker does: circles, the chosen one a filled rounded square. No search, as all fit at once. An emoji saved before stays until something else is chosen | **Owner, 24 Dec 2026** | The board `ProfileIcon` has an emoji button and no board for what it opens |
| D54 | Every page with something to scroll has the floating header, a chat too: there it is a pill wherever messages run on behind it, so also at the newest one, and at rest (64 dp) at the oldest or when the chat fits the screen. The setting "Floating header" governs it. Not: the welcome tour, setup, the picture viewer, and a selection | **Owner, 24 Dec 2026** | Replaces "a chat's header is fixed" of the handoff |
| D53 | The round buttons of a chat's menu (Pin, Mute, Archive, Move to) leave the menu open and change in place. A row opens something else, so it closes the menu | **Owner, 24 Dec 2026** | Android's Back or a tap beside it closes it |
| D52 | Every sender is a circle: a person with initials or a photo, a business with the icon of its category | Claude, after the owner asked | The boards draw a named bank as a square with a letter. The app never knows a bank's name, and any sender id with a small letter (`JZ-AbcPay-S`) was taken for one |
| D51 | A photo of a contact is read through the engine (`contactPhoto`), as Flutter cannot open Android's `content://` addresses | Claude | Contact photos never showed before, only initials |
| D50 | Rate the app is only behind the profile icon. It never opens by itself, and a rating is neither asked nor stored in the app | Claude, from the board's note | The stars and the button both open Google Play |
| D49 | Report a problem from a chat can add its newest received message, masked: only words on a fixed list of plain words stay, digits become `#`, links, addresses and every other word are hidden. Never for a contact or a group. The user sees all of it, can edit it and sends the email themselves | **Owner, 24 Dec 2026** (from the new boards) | Replaces "no message is added". The list is `engine/report/Mask.kt`. The privacy policy says so |
| D48 | The new design of 24 Dec 2026 is built: `specs/build/design-update.md` lists every change. A chat with a draft sits in the list at the time of its draft. The welcome tour also opens from the profile sheet and from Settings | **Owner, 24 Dec 2026** | D43, D45 and D46 stay where the boards differ |
| D47 | A menu grows out of its button on the fast spring and only fades when it closes. It lets go of the keyboard first, so closing it never opens the keyboard | **Owner, 24 Dec 2026** | Replaces a fade with an 8 dp drop. All menus are one widget |
| D46 | Ninth chip, **Bills**: a company writing about a service the reader pays for (bill, due, payment received, recharge, plan ending, data used up). Hidden until its first message, own notification channel and switch, after Transactions. A bank's or wallet's own alert about paying a bill stays in Transactions, `-G` stays Government, offers to recharge stay Promotional, outages stay Others. Billers no longer show as banks. First scores on two sets by a writer who had not seen the rules: found 54 of 80 and 58 of 65, wrong 2 of 56 and 1 of 59 | **Owner, 24 Dec 2026** | The sealed set keeps its older labels and counts Bills as Others. Without a SIM, India is known from the network or the time zone, so `-G` works |
| D45 | The chips fade out over 16 dp beside the category button, into the background and without a blur | **Owner, 24 Dec 2026** | Replaces the board's blurred fade, whose straight edge looked like a fault |
| D44 | Every change in the UI is animated with Kuber's motion kit. `MsgReveal` is the widget for a part that comes, goes or turns into something else. The welcome plays once: category tiles fly into the icon (replaced by the tour of D48) | **Owner, 24 Dec 2026** | Off and Subtle are obeyed everywhere |
| D43 | The composer has one round button, as Google Messages: a microphone while there is nothing to send, Send as soon as there is. The plus is a plain icon, the hint is "Message" | **Owner, 24 Dec 2026** | Replaces the board's microphone inside the field |
| D42 | "Sender only" cannot be forced on Android's lock screen: Android's own switch decides. The app says so and opens that switch. Hiding the text in the notification itself while locked was not done: from Android 14 a sleeping app isn't told about the unlock, so texts would stay hidden in the shade afterwards | Claude, **owner to confirm** | Seen on Android 16 with a PIN |
| D41 | Parcels, second round, on a new sealed set (74 scenarios, 183 texts), scored once on 24 Dec 2026: kept apart 56 of 56, no junk cards 16 of 16, linked 97.4%, "Same parcel?" 5 of 5. **Status 92.8%, the gate is 95%** (86.4% before). The third round on one half did not move the other, unread half (92.7%), so tuning on more examples has stopped paying: expect about 93 of 100 statuses right on wordings nobody has seen. Every safety gate holds | Claude, **owner to accept 93% or ask for another method** | Replaces the numbers of D36. The user can set a card's status by hand |
| D40 | Money, second and third round, on a new sealed set (120 texts), scored once on 24 Dec 2026, target in brackets: counted 95% (97), amount 94.9% (99), direction 93.3% (99), ending 96.4% (95), name 81.8% (75), reference 92.9% (92), date 91.5% (92), due day 100%, no false entries 14 of 14. **In texts that count towards a total: amount 53 of 53, direction 52 of 53.** What is missed is mostly texts not read at all, which show without an amount | Claude | Third round, the half nobody had read (60 texts): counted 95%, amount 95.9%, direction 93.3%, date 92.5%, name 76.7%. More rounds bring little on unseen wordings. A text the reader is unsure of stays without an amount and is left out of totals. **Owner to accept, below the 97 to 99 targets** |
| D39 | The Amount filter in search covers every text: a transaction by its own amount (or the user's correction), any other text by every amount written with a currency. Amounts are stored when a message is saved, in `message_amount` | **Owner, 24 Dec 2026** | The owner chose all texts over bank transactions only |
| D38 | Money on the sealed set (120 texts by somebody who had not seen the rules), 24 Dec 2026, old reader on its first unseen set in brackets: counted 92.5% (90), amount 93.4% (88), direction 87.5% (89), ending 93.4% (94), name 59.5% (47), reference 100% (67), date 94.6% (86), due day 95.5% (33), no false entries 8 of 8. **Below the study's held-out targets** (97, 99, 99, 95, 75, 92, 92). The set is spent now | Claude | Another round is needed. Every row can be corrected by the user |
| D37 | A shop's text that only names the courier no longer links by itself, it asks "Same parcel?". Stricter than row 4 of `delivery.md`, because linking there merged different parcels in tests | Claude, owner to confirm | A courier's text that names the shop still links |
| D36 | Parcel gates on the sealed set, 24 Dec 2026: links 91.9% and no junk cards pass. **Kept apart 85 of 86 (must be all) and status 86.4% (must be 95%) fail.** Another round is needed before release | Claude | First score of the rewrite on batch C: status 91.1%, links 96.7%, 2 wrong merges, since fixed |
| D35 | The remaining features are built before the phone speed gate, because the owner asked on 24 Dec 2026 for everything left in one pass. The emulator numbers are checked at each step, and the gate on the owner's phone still decides the release | User | Kickoff §10 wanted the gate first |
| D34 | Each remaining feature plugs in through `Feature` (Kotlin), `FeatureUi` (Dart) and its own file in `pigeons/`. `Deriver` feeds money and parcels from messages, `Alarms` owns the one alarm | Claude | Features never edit each other's files |
| D33 | Sorting meets its targets on the sealed set (153 messages): Transactions 97%, Delivery 96%, OTP 100%, 10 of 10 scams, no false warning. First scores on two unseen batches from other writers were lower for Delivery (86% and 80%), so expect some parcels under Others at first. An order that is cancelled is Delivery; a booking that has not moved is Others; a code from a government sender is OTP | Claude | Follows the order of the 12 rules and prompt 7.1 |
| D32 | Sorting stays ordered rules, without a trained model, as the study chose. After two passes that scored 100% on known messages and about 52% to 75% recall for Delivery, Transactions, OTP and Promotional on new ones, the rules are redesigned to weigh facts (amount, account, code shape, sender kind) instead of matching phrases. Each new batch is scored once before anybody reads it | Claude | Phrase lists memorise |
| D31 | The first held-back sorting set is spent: it showed 69% recall for Transactions and 54% for Delivery, so it joined the design set. A new author writes the next one, and only that one decides the gate | Claude | A set used for tuning measures nothing |
| D30 | Pure logic is a separate JVM Gradle module, `android/engine`, not packages inside the app | Claude | Same package names. The compiler enforces "no Android imports" and its tests take seconds |
| D29 | Channel code is made by `tool/pigeon.sh`, which blanks every generated `toString` | Claude | Pigeon prints all fields, and those hold message text |
| D28 | A chat page reads text from the search table, and asks Android only for MMS parts | Claude | One read instead of two stores. Sync keeps it equal |
| D27 | The setup page shows permissions as already allowed, because the SMS role grants them | Claude | Seen on Android 10, 11 and 16. Affects shot 3 of the permission video |
| D26 | Toolchain and libraries as in `plan.md` §4. Room 2.8.5, FTS4, no Coil, biometric, DataStore, serialization, flutter_svg or flutter_native_splash | Plan | A new package needs approval |
| D25 | Refund texts stay in Transactions. If the order ID matches a return card, that card also shows Refunded | Plan | |
| D24 | "Move to Delivery" on a mobile number moves the message and never makes a card | Plan | |
| D23 | SIM setting "Ask each time" asks before the first send of a new chat. After that the pill always shows a real SIM | Plan | |
| D22 | Search shows senders and messages only, no totals | Plan | Handoff §2.17 over study `03` §16.3 |
| D21 | Theme page has all of Kuber's families plus Airmail, the default. Wallpaper colours are off by default | User | The board leaves out three of Kuber's |
| D20 | Notification buttons are fixed per kind, as handoff §10 | Plan | Replaced by D71 |
| D19 | Lock screen default is "Sender only" | Plan | From the board. The study said sender and text |
| D18 | Full screen alerts ship, off until the user allows them, with a pop-up fallback | User | Over the advice in study `04b` |
| D17 | Header default is Tall | Plan | Handoff §2.3 |
| D16 | The main button is always the lowest one | Plan | Handoff §2.8, unlike Kuber |
| D15 | Motion setting as in Kuber: Auto, Expressive, Subtle, Off | User | Over polish prompt B2 |
| D14 | `specs/design` is never committed | User | Listed as read-only. It is in `.gitignore` |
| D13 | Build and test as a whole, without stopping after each phase | User | Stops: a failed speed gate, a decision only the user can make, anything needing the phone |
| D12 | Blocked words and saved searches are gone. Search history keeps the last 20 | User | |
| D11 | Out of v1: bubbles, widgets, two panes, custom bill reminders, automatic backups, blocking by number pattern, card-to-account links | Plan | As the study tags them |
| D10 | "Did this arrive?" gets one silent standard notification under the Delivery switch, plus the card | Plan | |
| D9 | Scheduling is for text only in v1. With a picture attached, Schedule is disabled and says so | Plan | |
| D8 | Repo `github.com/singhgautam7/Messages-app`, made by the owner on 24 Dec 2026, public. Support email singhgautam.dev@gmail.com. Privacy link: `PRIVACY_POLICY.md` in the repo | User | Was planned as Sorted-SMS |
| D7 | Android 10, 14 and 17 emulator images may be downloaded. One new emulator runs at a time | Plan | 18 GB was free on 23 Dec 2026 |
| D6 | Add to Kuber uses its existing link with type, amount and name, and the sheet shows only those. The rest goes in `kuber-link.md` | Plan | Hidden for foreign currencies |
| D5 | The user creates the release key before the speed gate | Plan | A later key change would mean uninstalling |
| D4 | MMS receiving moves to Phase 2. Sending MMS stays in Phase 6 | Plan | Otherwise a picture message could be lost at the phone gate |
| D3 | Screens with no board are built from existing components with the study's wording. Each is listed below | Plan | |
| D2 | No numbers button per chip. One line above the list. Analytics counts messages only | Plan | Handoff §2.1 and §2.11 |
| D1 | One on/off switch per notification kind. No levels, no quiet hours: anything finer is a rule | Plan | Handoff §2.18. Order: blocked sender, first matching rule, muted chat, the kind's switch |

## Screens built without a board
- Timings page: hold the title on Home.
- Blocked senders page: Spam and blocked, or Settings, Blocked and clean-up.
- Add a sender sheet (block): Blocked senders.
- Moved messages page: Settings, Sorting.
- Hidden and excluded page: Transactions home, or Settings, Transactions.
- What is new page: About.
- Privacy policy page: About, and the last setup step.
- Licences page: About.
- Backup progress page, failed and nothing-running states: Backup progress.
- Setting choice sheets other than Header, Motion, SIM for new chats and the swipes: their Settings rows.
- Setting slider and text sheets: their Settings rows.
- Link or number actions sheet: tap or hold a link, number or email in a chat.
- Send again sheet: Retry or Send again on a message that may have gone.
- Dictation consent sheet: the microphone in the composer, the first time.
- Starred in this chat view: chat menu.
- Edit text sheet: a scheduled message's menu.
- Sender sheet: Search, Sender.
- Date sheet: Search, Date.
- Category sheet: Search, Category.
- Bank sheet: Search, Bank.
- Tracking ID sheet: Search, Tracking ID.
- Month sheet: the month card on Transactions home.
- Account menu: the account page.
- Rename account sheet: account menu.
- Change type and Merge into sheets: account menu.
- Ticking several transactions (Fix wrong items): account menu.
- Move to account sheet: Fix wrong items.
- New account sheet: Move to account.
- Account and Status pickers: Add or Edit transaction.
- Edit upcoming item sheet: Edit on an upcoming item.
- Money without an SMS sheet: the gap line on an account page.
- Separate these texts sheet: Separate on a delivery card.
- Condition value sheets (sender, chip, text, amount, SIM, time): Add a condition in the rule editor.
