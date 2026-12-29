# Messages

Android-only SMS and MMS app that sorts messages on the phone. Flutter UI, Kotlin engine. Installed name **Messages**, package `com.grs.sms`, Play title **Sorted SMS**. Min SDK 29, target 36.

## Read first
- `specs/decisions.md` wins over everything else in `specs/`.
- `specs/plan.md`, then `specs/build/status.md` for where the work stands.
- Looks and motion: `specs/design/Messages-design/HANDOFF.md` and its boards. Behaviour: `../messages-study/specs/01` to `10`.

## Hard rules
1. **Never lose a message.** Every received text is stored and shown under All, whatever a rule, card or sort says. Only a blocked sender's messages go elsewhere, and they stay readable.
2. **Never go unannounced because our code failed.** Any failure, or 300 ms, posts the plain notification.
3. **Never send twice.** Nothing is resent by itself if it might have gone.
4. **No INTERNET permission**, and no account, ads, analytics, crash SDK or billing. `android/app/permissions-release.txt` is checked by the release build.
   `READ_CELL_BROADCASTS` never goes in `src/main` or in that file: Google Play may refuse it, and the app works without it (receiving with the app dead, storing and notifying seen on Android 10 and 16, sending on 16). Only an emulator test that needs it may add it, in `android/app/src/debug/AndroidManifest.xml`, and it is taken out again before committing. Use `isRoleHeld`, not `getDefaultSmsPackage()`, which returns null about ourselves without it.
5. **Never log message text, numbers, codes or amounts.** Classes that hold them have no readable `toString()`.
6. **Never read real messages.** Tests, screenshots and videos use invented messages on emulators. Every `adb` command names an `emulator-NNNN` serial. Installing on the owner's phone needs their OK each time. Never send an SMS or change the default app there.
7. **Receiving never starts Flutter.** Notifications, their buttons, the full screen alert, call replies and shares work without it.
8. Android's store is the only home of message content. Room holds the index and what the user decided. Flutter keeps no copy.
9. **Notification rules change notifications only.** They never touch a category, block, move, hide or delete.
10. No foreground service and no WorkManager. One `AlarmManager` alarm.
11. **Read-only folders, never edited or committed:** `../Kuber - Expense Manager`, `../Mull`, `../Trawl`, `../messages-study`, `../_app-icons`, `specs/design`.
12. New packages need the owner's approval. `pubspec.yaml`, Gradle files, the manifest, `pigeons/api.dart`, `assets/settings.json` and the Room schema are edited only if your brief says so.

## Conventions
- Look in `lib/shared/widgets` and `lib/core` before writing a widget. Kuber is the reference for components and motion.
- No hardcoded colours, sizes, radii or durations: `MsgSpace`, `MsgShape`, `MsgMotion`, the colour scheme and `MsgTokens`.
- Touch targets are at least 48 dp. Every icon button has a label. Numbers use tabular figures.
- The main button is always the lowest one, full width. Snackbars appear at the top, with Undo.
- Colour never carries meaning alone. Money also has an arrow and a sign.
- Never tween from `Colors.transparent`: use the target colour at alpha 0.
- `enableSuggestions: false` only on password fields. Undo must work for longer than its message shows.
- Words: plain, short, sentence case, no em dashes. Error words come only from the study's `07`.
- Totals say "From bank SMS". Never "spending", "budget" or "expenses". Never call a message safe.
- Visible words say "category", never "chip". The code keeps `Chip`.
- Pages open through `msgPage` or `msgRoute`, which keep them below the status bar. Sheets, menus and what they dim cover it.
- Settings come from `assets/settings.json`. Never repeat a default in code.
- Pump widget tests with a status bar and a gesture bar. Look at every changed golden.
- Bug fix means root cause. Non-trivial logic gets a test that fails without it.

## Every update
- `CHANGELOG.md` is updated in the same change as the feature or fix it describes, never later. It is bundled and shown as What's new, and a test fails when its newest version is not the one in `pubspec.yaml`.
- Raise `version` in `pubspec.yaml` once per update: the last number for fixes only, the middle one when there is something new, and the build number after `+` every time.
- Its format, newest first:
  ```markdown
  # 1.1.0
  29 December 2026

  ## New features
  - What the user can do now, in one plain line.

  ## Improvements
  ## Bug fixes
  ```
  A heading with nothing under it is left out. Written for users: no file names, no internal words.
- `PRIVACY_POLICY.md` and `assets/legal/privacy.md` stay identical, and change when what the app keeps or asks for changes.
- A Room schema change needs a real `Migration`. The database holds what the user decided, so it is never dropped.
- What a parser reads differently needs a higher `Deriver.VERSION`, or old messages keep the old result.

## Kotlin
Pure logic (`sorting`, `money`, `delivery`, `rules`, `sim`) is the plain JVM module `android/engine`, where an Android import cannot compile.
Everything else is in `android/app/src/main/kotlin/com/grs/sms`:

| Package | Owns |
|---|---|
| `store` | Android's SMS and MMS store |
| `receive`, `send`, `mms` | Broadcasts, parts, results, PDUs, transfers |
| `data` | Room, import, sync, search |
| `notify` | Channels, layouts, buttons, full screen alert |
| `system` | Role, SIMs, alarm, boot, settings, backup, app lock |
| `channel` | Pigeon output and its implementations |

## Commands
```bash
flutter analyze
flutter test
cd android && ./gradlew :engine:test
cd android && ./gradlew :app:testDebugUnitTest
tool/pigeon.sh   # the only way to regenerate the channel: it removes toString from the output
cd android && ./gradlew :app:checkReleasePermissions
flutter build apk --release --target-platform android-arm64
```
Test tools for emulators are in `tool/sms` (seeder, live sending) with the corpus in `tool/corpus`.

**Held-back files** (`tool/corpus/heldout_sorting.json`, `delivery_heldout.json`): whoever writes the rules never opens them. Scorers print totals only.
