# Notifications

From section 8 of the kickoff prompt, with the design where `decisions.md` says so (D1, D10, D18, D19, D71). Everything is native. Layouts: handoff section 10, boards N1 to N9. Rules and full screen: R1 to R12.

## Order
1. Blocked sender: nothing is posted.
2. The first rule whose conditions all match, in the user's order.
3. Muted chat: nothing.
4. The kind's switch. All are on by default. Promotional arrives without a sound.

A rule set to Loud or Full screen passes through a muted chat and a switch that is off. The editor says so. There are no levels and no quiet hours: "Time is between" does that job (D1).

## Never unannounced
- The 300 ms timer of `engine.md` stays the outer guard. A layout, rule or lookup that throws or is late ends in the plain template on the kind's channel, or on Personal when the kind isn't known.
- The only reasons for silence are the four above. Each is a decision the code reached, never a failure.
- A later, better version replaces the plain one under the same id, without a second sound (`setOnlyAlertOnce`).

## Channels
| Channel | Importance |
|---|---|
| Personal, OTP, Transactions, Bills, Delivery, Government, Others | High |
| Promotional | Low |
| Reminders, Sending problems | High |
| Full screen alerts | High |
| One per rule with its own sound, vibration or Loud and Silent | As the rule |

Android fixes a channel's sound once it is made, so changing a rule's sound makes a new channel and deletes the old one. Deleting the rule deletes its channel. The message kinds keep their ids for good.

## Ids and updating
| Kind | Tag | What updates it |
|---|---|---|
| Personal chat | `chat:<chatId>` | Each new message joins the conversation |
| OTP, Transactions, Bills, Government, Others | `msg:<messageId>` | Only the same message. Grouped by chat |
| Delivery | `parcel:<parcelId>` | Every message of that parcel |
| Promotional | `promo` | One grouped line with counts |
| Reminders, failures | `due:<id>`, `fail:<messageId>` | |

Setting up is quiet: no reminder is posted while the history is being read, nor after it for a bill or trip whose moment had already passed. A bill from before still reminds on its day, and one that arrives later reminds at once if it is due tomorrow.

Reading a message anywhere, also in another chip, removes it from its notification. Deleting does the same.

## Layouts
- `DecoratedCustomViewStyle`, a collapsed and an expanded view each for OTP, Transactions and Delivery. Text views and a few drawables only.
- The expanded view always holds the complete original message. Measured: 355 characters fit at the largest font on Android 10 and 16. Where it could be cut, extra parts of the layout (second lines) give way to the text first, and a tap opens the message.
- Codes of 7 or 8 digits use 22 dp cells. Codes with letters, or longer, use the fallback.
- Personal: `MessagingStyle` with inline reply. A reply that can't be sent now (no SIM, "ask each time") opens the chat with the text as its draft.
- Suspicious: "Looks like a scam", its link is plain text, Block is among its buttons.

## Buttons
One order for every kind, set in Settings under "Notification buttons" (`notify.buttons`, D71). Each notification gets the first three in that order that fit its message. They run in a receiver, without Flutter.

| Button | Fits |
|---|---|
| Copy | Codes and tracking IDs |
| Reply | Personal chats |
| Details | Bank messages |
| Mark as delivered | Deliveries |
| Mark as read | Every message |
| Delete | Every message |
| Block | Messages that look like a scam |

- A button can be switched off. At least one stays on.
- Delete moves the message to the recycle bin. Undo takes its place in the notification for 10 s. With the bin off the message is held 60 s for Undo, then it is gone. A new message in the same chat takes the place, and "Message deleted" goes beside it for another 10 s.
- Delete asks for an unlock only with the app lock on or the bin off. Android closes the shade for a button that asks, and Undo would go unseen.
- The Copy, Mark as delivered, Details and Block buttons ask for an unlock on a locked phone (`setAuthenticationRequired` from Android 12, an activity that asks before that).
- A collapsed OTP notification has a copy icon beside the digits (D72). It copies without an unlock.
- A copied code is marked sensitive (`EXTRA_IS_SENSITIVE`).
- Reply is allowed on a locked phone only if Android's own setting allows it.

## Locked phone
`VISIBILITY_PRIVATE` with a public version we build. "Sender only" is the default (D19). The public version never has a code, amount, tracking ID or delivery code unless "Show code on lock screen" is on, and that covers codes only. It follows `is_otp`, not the chip, because a contact can send a code.

Android shows the public version only when its own "Sensitive notifications" switch is off. No app can force it, and Android starts with it on. The app reads that switch, says so under "On the lock screen" and in Check notifications, and opens Android's page (D42).

## Rules
**When** (all must match): sender is, chip is, text contains, amount above, SIM, time between. Each once. "Except saved contacts" and "Leave codes and bank texts out" are switches on the rule.
**Then:** Loud, Normal, Silent, Don't notify, Full screen; with sound, vibration and a note.

- Pure code in `android/engine`, package `rules`: `RuleMatcher.first(rules, facts)`. Its result type holds a style, sound, vibration and note. It has no way to say anything about a category, block, move, hide or delete.
- **Proof:** a test runs every action on a full database and compares every table except the notification log before and after. A second test reads the imports of `rules` and fails if it reaches a DAO.
- An amount that can't be read doesn't match "Amount is above". Nor does another currency than the rule's.
- "Text contains" ignores case and accents and never uses a regular expression.
- "Time is between" may cross midnight, uses the phone's local time at arrival, and includes the first minute but not the last.
- A rule pointing at a SIM that is gone doesn't match, and the list says so.
- Saving a rule that could silence codes or bank texts shows the warning (R6). "Leave codes and bank texts out" is its main button.
- **Test** posts an invented message in the rule's style, marked "Messages, test" (R7).

## Full screen
- Asked for when a rule first chooses it (R8). `canUseFullScreenIntent()` decides on Android 14 and later. Refused: a pop-up, and the rule says so (R9).
- `AlertActivity`: a small native screen with the note, the sender and a preview that follows the lock screen setting. Buttons Open, Mark as read, Dismiss.
- Android normally shows it only when the phone is locked or its screen is off. Otherwise it is a pop-up, as the explainer says.
- One at a time. More matching messages update the same screen, with a count.
- It never shows over a call.

## Deliveries
One notification per parcel. A step that is not new, or that arrives late, updates it without a sound. A delivery code gets the OTP layout and joins the parcel's card. "Did this arrive?" is one silent notification under the Delivery switch (D10). No Live Updates: Google says they don't suit package tracking.

## Checked by
| What | How |
|---|---|
| Order of the four steps, and passing through | Table test in the engine, each pair of steps |
| Announced whatever breaks | A fault in each step in turn, on an emulator: message stored, notification there |
| Layouts | Screenshots collapsed, expanded and locked, light and dark, 1.0 and largest font, on each Android version we have |
| Locked version | A test reads the public version's texts and finds none of code, amount, tracking ID |
| Rules can't touch messages | The two tests above |
| Buttons | With the app's process killed first |
