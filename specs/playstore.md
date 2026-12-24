# Play Store listing

Counts were checked with a script on 24 December 2026.

## Title (10 of 30)

Sorted SMS

## Short description (78 of 80)

Every SMS sorted: OTPs, bank alerts, deliveries. Private, no ads, no internet.

## Full description (2336 of 4000)

```text
Sorted SMS is a default SMS and MMS app. On your phone it appears as "Messages". It sends and receives your texts, and sorts them as they arrive.

The app has no internet permission. Your messages are read and sorted on your phone. No account, no ads, no analytics.

SORTED INTO CHIPS
- All, Personal, Transactions, Bills, OTP, Delivery, Promotional, Government and Others
- Every message you receive stays under All. Only senders you block go elsewhere, and you can still read them
- Wrong category? Move one message, or everything from a sender
- Sorting is built around Indian senders and bank texts, and it can be wrong. You can always correct it

CODES AT A TAP
- Copy a code from the notification, or from the chat list
- Locked phones hide codes unless you choose to show them

BANK ALERTS
- Totals and accounts worked out from bank SMS only, so they can be incomplete
- Group by bank, correct a wrong amount, exclude a message
- Reminders for bills, debits and trips that your texts mention

DELIVERIES FROM YOUR TEXTS
- One card per parcel, built from the SMS texts of shops and couriers
- Status, expected date, tracking ID and delivery code where the text has them
- A card is only as fresh as the last text

NOTIFICATIONS YOU DECIDE
- A switch for each kind of message
- Rules by sender, words, amount, SIM or time: loud, normal, silent, none or full screen
- Rules change notifications only. They never move or delete a message
- Full screen alerts are off until you allow them

EVERYDAY TEXTING
- Two SIMs: see which SIM will send, and lock one for a chat
- Schedule a text, or give yourself a few seconds to cancel after pressing Send
- Pictures, video, files, contact cards, voice messages and group MMS (your carrier may charge)
- Search messages by sender, date, amount and more
- Starred, pinned, archived and muted chats, and a recycle bin
- Warnings on messages that look like a scam. No warning does not mean a message is genuine

PRIVATE BY DESIGN
- App lock with fingerprint, face or screen lock
- Encrypted backup to a file you choose, and restore
- Light, dark and pure black themes, and adjustable text size

GOOD TO KNOW
- SMS and MMS only. There is no RCS, so turn RCS chats off before you switch
- Dictation uses your phone's own speech service
- You can switch back to another SMS app at any time in Android settings
```

## What's new in 1.0 (246 of 500)

```text
First release. An SMS and MMS app that sorts your texts on your phone: codes, bank alerts, deliveries, offers and personal chats. Two SIMs, scheduled texts, notification rules, search, encrypted backup. No ads, no account, no internet permission.
```

## Category and tags

- App category: Communication. Free, no in-app purchases, no ads.
- Tags (pick up to five that Play offers): Messaging, SMS, Communication, Productivity, Utilities.
- Contact email: singhgautam.dev@gmail.com. Privacy policy URL: `PRIVACY_POLICY.md` in the public repo (decision D8).

## Screenshots

At least 2 phone screenshots, plus icon 512 x 512 and feature graphic 1024 x 500. Use invented messages only.
Ready in `specs/playstore/pictures`, drawn from the store boards with invented messages, PNG without transparency:
- `Store1` to `Store8`, 1080 x 1920, each `Light` and `Dark`. Play takes up to 8 phone screenshots, so upload one set in this order.
- `StoreFeature.png`, 1024 x 500. `StoreIcon.png`, 512 x 512.
- `Store7` ("Right SIM, right time") still shows the old message box, with the microphone inside the field beside Send. Leave it out, or change its board and export it again.

## Data safety answers

Checked on 24 December 2026 against [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en) and `android/app/permissions-release.txt` (no `INTERNET`, so the app itself cannot send anything off the phone). "Collect" means sent off the device. Processing on the device is not declared.

| Question | Answer |
|---|---|
| Does the app collect or share any of the required user data types? | No |
| Data types (messages, contacts, financial info, audio and the rest) | None collected, none shared |
| Encrypted in transit, data deletion requests | Not asked when nothing is collected |
| Does the app let people create an account? | No |
| Privacy policy | Required. Link `PRIVACY_POLICY.md` |

Why "No" holds for each place where data can leave the app:

- **SMS and MMS** go through the carrier because the person sends them. A user-initiated transfer is not "sharing". The developer receives nothing.
- **Links, share, call, Add to Kuber, Report a problem, Feedback, Rate the app, More apps:** another app opens with what the person chose, after a tap. Report a problem and Feedback only draft an email. A report from a chat with a business or an unknown number can hold its last message with names, numbers and links hidden: the person sees it, can edit it or switch it off, and sends the email themselves.
- **Backup:** a file written where the person chooses.
- **Dictation:** open point. The phone's speech service may process audio off the device. The help page does not say how data sent by a system service is treated. The app starts it only on a tap and never receives the audio. Answered "No"; recheck if Play asks.

## Content rating answers

[Content rating help](https://support.google.com/googleplay/android-developer/answer/9859655?hl=en) (checked 24 December 2026). The page does not print the questions, so match these to what the form asks.

| Topic | Answer |
|---|---|
| Category | Communication, or the utility option if messaging apps are listed there |
| Violence, fear, sexual content, language, drugs, gambling | None from the app |
| Can people talk to or exchange content with others? | Yes, by SMS and MMS with their own contacts and numbers. No public feed, no finding strangers |
| Moderation | Blocking a sender. The developer sees no messages, except a masked one a person mails in a report |
| Shares the user's location | No |
| Digital purchases | No |
| Unrestricted web access | No. Links open in the phone's browser |

Ads: none. Target audience: 18 and over. News app: no. Government app: no. App access: all features work without a login.
