# Play Console steps for the owner (SMS app only)

Only what differs from your other apps. Google's pages were read on 24 December 2026. The order matters: the SMS declaration can take weeks, and test tracks need it too.

Upload nothing until the release build is signed with your own key (`specs/build/phone-test.md`, step 1).

## At a glance: the permissions in the release build

From `android/app/permissions-release.txt`.

| Permission | Why | In Play Console |
|---|---|---|
| `READ_SMS`, `RECEIVE_SMS`, `SEND_SMS`, `RECEIVE_MMS`, `RECEIVE_WAP_PUSH` | Being the SMS app | **SMS declaration and video** (step 1) |
| `USE_FULL_SCREEN_INTENT` | Rules set to full screen | **Declaration** (step 2) |
| `SCHEDULE_EXACT_ALARM` | Scheduled texts and reminders on time | No form found (step 3) |
| `READ_CONTACTS` | Names and photos | No form at target 36 (step 4) |
| `READ_CELL_BROADCASTS` | Android 16 does not treat the app as the SMS app without it (seen in testing) | No form found. Explain in review notes |
| `READ_PHONE_STATE` | Telling two SIMs apart | No form found |
| `RECORD_AUDIO` | Voice messages and dictation, only on a tap | No form found |
| `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `VIBRATE`, `USE_BIOMETRIC` | Notifications, alarms after restart, app lock | Nothing |

`com.grs.sms.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` is private to the app. If the console shows a form not listed here, stop and check before answering.

## 1. SMS permissions declaration

Pages: [SMS and Call Log policy](https://support.google.com/googleplay/android-developer/answer/10208820?hl=en), [Permissions Declaration Form](https://support.google.com/googleplay/android-developer/answer/9214102?hl=en).

What Google asks today: the app must be the registered default SMS handler **before** it asks for any SMS permission, must stop using it when it is no longer the default, and the store description must say so plainly. Eligible for a default SMS handler: `READ_SMS`, `RECEIVE_SMS`, `RECEIVE_MMS`, `RECEIVE_WAP_PUSH`, `SEND_SMS`, `WRITE_SMS`. Review can take several weeks.

In the form:

- Core functionality: **Default SMS handler**. Tick nothing else.
- Video: `<YouTube link of the permission video>`
- App access: all functionality is available without special access (there is no sign-in).

Text to paste:

```text
Sorted SMS (shown on the phone as "Messages") is a default SMS and MMS app. Its core function is sending, receiving, storing and showing the user's text and picture messages, and sorting them into categories on the device.

READ_SMS: show the user's conversations. RECEIVE_SMS: receive and announce incoming texts. SEND_SMS: send texts and replies. RECEIVE_MMS and RECEIVE_WAP_PUSH: receive picture and group messages.

The app asks to become the default SMS app first and uses SMS permissions only after it holds that role. If another app becomes the default, it stops reading and sending and says so.

The app has no internet permission. No message data leaves the device through the app. Messages travel only through the carrier, as SMS and MMS.
```

Review instructions to paste:

```text
No account or sign-in. Install, open, follow the setup, and choose Messages as the default SMS app in Android's dialog. Send the test device an SMS to see it sorted and notified. A device with a SIM, or an emulator with injected SMS, is enough.
```

`READ_CELL_BROADCASTS` is not on the eligible list above, and the page says nothing about it. If review questions it, answer: "Android does not report the app as the default SMS app without it. The app does not read cell broadcast data."

## 2. Full screen intent

[Foreground service and full-screen intent requirements](https://support.google.com/googleplay/android-developer/answer/13392821?hl=en), [Permissions policy](https://support.google.com/googleplay/android-developer/answer/9888170?hl=en).

A declaration is asked from apps that target Android 14 or newer. Only calling and alarm apps get the permission granted by themselves. Answer that the app is **not** a calling or alarm app, so **users grant it themselves**.

```text
Sorted SMS is an SMS app, not a calling or alarm app, and does not ask to be pre-granted. A user can make a notification rule that shows a full screen alert for messages they cannot miss. The first time, the app explains this and opens Android's setting, where the user turns it on. If they do not, the alert arrives as a normal pop-up.
```

If the form asks for a video, paste `<YouTube link of the full screen video>`.

## 3. Exact alarms

[Permissions policy](https://support.google.com/googleplay/android-developer/answer/9888170?hl=en). `SCHEDULE_EXACT_ALARM` is granted by the user in settings and the page asks for no declaration for it. It sends a scheduled text at the chosen time. Without it the text may be late.

`USE_EXACT_ALARM` is **not used**: it needs a declaration and is only for apps whose core function is alarms or calendars.

## 4. Contacts

[Permissions policy](https://support.google.com/googleplay/android-developer/answer/9888170?hl=en), [preview of the contacts rule](https://support.google.com/googleplay/android-developer/answer/16909972?hl=en).

Nothing to declare today. From 27 January 2027 broad contacts access is restricted: apps that target Android 17 (API 37) or newer may keep `READ_CONTACTS` only if the contact picker is not enough, with a declaration. This app targets 36. Before moving to 37, prepare: "An SMS app shows the names of saved contacts beside every conversation, including messages that arrive while it is closed. A picker cannot do this."

## 5. Not used, if anyone asks

- `INTERNET`: the app works with the phone's SMS store and radio only. The release build fails if it appears. MMS is transferred by Android's `SmsManager`, which needs no internet permission.
- Call log permissions: the app has no calling features. Calling a number opens the phone app.
- Foreground services: none, so no foreground service declaration or video.

## 6. Target API level

[Target API requirement](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en). New apps must target API 36 from 31 August 2026. The app targets 36. Nothing to do.

## 7. Developer verification

[Developer verification](https://developer.android.com/developer-verification). From 30 September 2026 it applies to installs in Brazil, Indonesia, Singapore and Thailand, with other countries in 2027. Play registers most apps by itself. After the first upload, check that `com.grs.sms` shows as registered. If you also share the APK outside Play, register that signing key too. No India date was found on the page.

## 8. Testing before production

[New personal accounts](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en): personal accounts created after 13 November 2023 need a closed test with 12 testers for 14 days in a row. Skip if yours is older or an organisation account.

## 9. Videos

Upload both to YouTube as **Unlisted**. Record them last, from the final release build, with invented messages only.

### Permission video (required), `specs/playstore/sms-permission-demo.mp4`

Title:

```text
Sorted SMS: default SMS app permission demo
```

Description:

```text
Sorted SMS (shown as "Messages" on the phone) is a default SMS and MMS app. This video shows: the welcome screen; the app asking to be the default SMS app and Android's dialog; only after that, the permissions screen, where Android shows them as already allowed with the SMS role; the terms and privacy policy; existing messages sorted; a message arriving while the app is closed, opened from its notification; replying; a one-time code with Copy code; Transactions and Delivery, sorted on the phone with no internet permission; scheduling a text; and another app being made the default, after which Messages stops. Recorded on an emulator with invented messages. Core functionality: Default SMS handler.
```

Android grants some permissions with the SMS role, so the setup screen shows them as already allowed (decision D27), and the caption says so. Recorded by `tool/emulator/permission_video.sh APK`.

### Full screen video (only if a form asks), `specs/playstore/full-screen-demo.mp4`

Title:

```text
Sorted SMS: full screen alert demo
```

Description:

```text
A user makes a notification rule, turns on full screen alerts for the app in Android's settings, and locks the phone. A matching message arrives, the alert shows, and the user opens it. Sorted SMS is an SMS app, not a calling or alarm app. Invented messages on an emulator.
```

## Not confirmed

- Any Play form for `READ_PHONE_STATE`, `RECORD_AUDIO` or `READ_CELL_BROADCASTS`: none of the pages read names one.
- The exact fields of the full screen declaration: the page does not list them.
- How long a permission video may be: the form page gives no limit.
