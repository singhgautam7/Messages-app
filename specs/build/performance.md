# Performance

Targets are in the study's `08` §2. Emulator numbers only catch regressions. Only the owner's phone decides the gate.

## Size, arm64 release
| Phase | APK | Note |
|---|---|---|
| Base, 23 Dec 2026 | 8.2 MB | Empty app, release rules, no feature code. Limit 15 MB |

## Receive to notification, app not running, emulator, 23 Dec 2026
Debug build, plain notification, from the start of `onReceive`. Five texts each.

| Android | Inside the app | Note |
|---|---|---|
| 10 | 14 to 54 ms | |
| 11 (2 GB) | 23 to 44 ms | |
| 16 | 48 to 267 ms | The first one after booting took 2,551 ms, inside Android's store |

## First full build (1ce123e), 24 Dec 2026, release, arm64
| What | Value |
|---|---|
| APK | 11.1 MB (limit 15) |
| Import of 20,022 messages, Android 16 emulator | Newest chats at once, done within 18 s |
| Cold start to the first frame, 5 runs, same emulator, other builds running | 904, 941, 914, 840, 848 ms (653 to 1,568 before the features) |
| Money: 8,000 transactions, JVM on the Mac | 95 ms |
| Parcels: 2,000 texts, JVM on the Mac | 167 ms |
