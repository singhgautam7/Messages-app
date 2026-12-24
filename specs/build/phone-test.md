# Phone test (your phone)

Reply with the step number and what happened, for example `12: arrived, showed SIM 2`. "Skip" is a fine answer. About 90 minutes, plus waiting.

**Privacy:** send words only. Do not paste or screenshot real messages, numbers, names, amounts or codes.

**(costs a text)** means SMS or MMS charges may apply. Use only your own numbers or a friend who agrees.

**You need:** this phone with both SIMs (SIM 1 and SIM 2), a second phone, a third number for the group step, mobile data on. Turn RCS chats off in your current SMS app first.

**A phone without a SIM or texts:** do steps 1 to 9, 28 and 31. In step 5, after setting the default app, open Settings, Backup, Import and pick `test-messages.xml` from Downloads (made by `tool/sms/make_import.py`). All of it is invented. Skip every step that costs a text.

## Set up and speed

1. Make the release key, once, and keep it and its password somewhere safe outside the project: `keytool -genkeypair -v -keystore ~/messages-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias messages`. Then create `android/key.properties` with `storeFile=` (the full path, not `~`), `storePassword=`, `keyAlias=messages`, `keyPassword=`. **Should:** git does not list either file.
2. Build: `flutter build apk --release --target-platform android-arm64`. Check the signer: `apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk`. **Should:** your name, not "Android Debug".
3. Install it on the phone yourself. **Should:** an app called Messages appears.
4. Open it and follow the setup up to "Make Messages your SMS app". **Should:** nothing is read before you choose.
5. Tap Set as default and accept Android's dialog. Allow what is asked, agree to the terms. **Should:** your chats appear, newest first, while the rest is still being read.
6. Settings, Permissions (from the profile icon): allow Alarms and reminders and Notifications. **Should:** both say Allowed.
7. Wait 2 minutes for the import. Then five times: force stop Messages in Android settings, open it, wait for the list. **Should:** the list is usable within 1 second each time.
8. Timings: on Home, **press and hold the title "Messages"**. Open one chat and switch one category first if a row is missing. Read out Last ms, Median ms and Count for `start`, `start 1, list asked`, `start 2, list read`, `chat` and `chip`. **Should:** `start` median 1000 or less (aim 600), `chat` about 150, `chip` about 80. **If `start` is over 1000, stop here and report.**
9. Scroll the list and open a long chat. Look through the categories. **Should:** smooth, and bank, code and delivery texts are mostly in the right category. Say only what looks wrong.

## Two SIMs and long texts

10. (costs a text) Text SIM 1 from the second phone. **Should:** notification within a second or two, the chat shows SIM 1.
11. (costs a text) Text SIM 2. **Should:** the same with SIM 2.
12. (costs a text) Reply in that chat. **Should:** the line above the text field named SIM 2 before sending, the second phone receives from SIM 2, the bubble shows Sent.
13. (costs a text) Tap the SIM line above the text field, turn on Always use this SIM here, pick SIM 1 and send. **Should:** it arrives from SIM 1, and the chat still says SIM 1 after reopening.
14. (costs a text) Send a text of about 400 characters each way, with an emoji and some Hindi. **Should:** one bubble each, nothing missing or out of order.

## Picture, audio and group

15. (costs a text) Send a photo from SIM 1. **Should:** Sent, and it opens on the second phone.
16. (costs a text) Send a photo from SIM 2. **Should:** the same.
17. (costs a text) Hold the microphone, record 20 seconds, send from SIM 1. **Should:** it arrives and plays.
18. (costs a text) The same from SIM 2.
19. (costs a text) Send a photo to SIM 1 and one to SIM 2. **Should:** both download by themselves and open. Say if the SIM without mobile data fails.
20. (costs a text) Start a group with two numbers, send a text, have one of them reply to all. **Should:** one group chat, with names on the replies.

## Scheduled texts

Hold Send to pick a time. Send to your second phone.

21. (costs a text) Schedule 30 minutes ahead, lock the phone, unplug it, leave it. **Should:** it arrives at the time, within a minute or two.
22. (costs a text) Schedule 10 minutes ahead, restart, unlock. **Should:** sent on time, once.
23. (costs a text) Schedule 10 minutes ahead, switch the phone off, switch it on and unlock about 5 minutes after the time. **Should:** sent once, soon after unlocking.
24. Schedule 10 minutes ahead, switch off for more than 70 minutes past the time, switch on. **Should:** not sent. It asks you. (Skip if too long.)

## Notifications

25. (costs a text) Swipe Messages away from recent apps. Text this phone, then answer from the notification. **Should:** one reply arrives, from the SIM that was texted, without the app opening.
26. Lock the phone. Ask any website you use to text you a login code. **Should:** the notification shows no code. After unlocking, it has Copy code.
27. From the lock screen, press Copy code on that notification. **Should:** it asks for an unlock, then the code can be pasted. Do not send us the code.
28. Settings, Notifications, Rules: make a rule for your second phone's number, set to Full screen, and allow full screen alerts when asked. **Should:** Android's setting opens, and the app shows it as allowed when you return.
29. (costs a text) Lock the phone and text it from that number. **Should:** the full screen alert appears. Open, Mark as read and Dismiss work.
30. (costs a text) Unlock, stay on the home screen, text again. **Should:** a pop-up, not a full screen.
31. Settings, Notifications, Check notifications, then Send a test. **Should:** everything Fine, or a clear thing to fix.

## Force stop, lock and backup

32. (costs a text) Force stop Messages, then text the phone. **Should:** the text arrives and is notified.
33. (costs a text) Schedule 5 minutes ahead, force stop at once, wait 10 minutes, open the app. **Should:** it is sent once on opening, not before. Say what you saw.
34. Settings, Privacy and security: turn on App lock, leave the app for 2 minutes, return. **Should:** it asks for fingerprint, face or screen lock. Notifications still arrive.
35. Profile icon, Backup, Export with a password, save to Downloads. **Should:** "Backup saved" with a message count.
36. Delete the chat with your second phone, then Restore that file. **Should:** only those messages come back, nothing is doubled.

## Switching back

37. Delete one test message and leave it in the recycle bin. Schedule one text a day ahead. In Android settings make your old app the default. **Should:** Messages says it is no longer your SMS app, and that the scheduled text will not be sent.
38. Open the old app. **Should:** the texts received and sent while Messages was the default are there. The binned one is not (it is inside Messages).
39. (costs a text) Text this phone once. **Should:** it arrives in the old app only.
40. Make Messages the default again, if you want to keep it. Delete the scheduled text. **Should:** the text from step 39 is there, and the binned one can be restored.

## Fill in

| Item | Result |
|---|---|
| Phone model and Android version | |
| `start` median ms (step 8) | |
| `chat` / `chip` median ms | |
| Steps that failed | |
| Steps skipped | |
| Anything odd | |
