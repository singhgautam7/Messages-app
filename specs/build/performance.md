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
| Import of a backup file with 482 texts, same emulator, 21,000 already there | About 12 s, 31 s before texts went in batches |
| Cold start to the first frame, 5 runs, same emulator, other builds running | 904, 941, 914, 840, 848 ms (653 to 1,568 before the features) |
| Money: 8,000 transactions, JVM on the Mac | 95 ms |
| Parcels: 2,000 texts, JVM on the Mac | 167 ms |

## Seen on emulators, build e40f087, 24 Dec 2026
Release APK `msg-rc1.apk` (arm64, debug-signed, 11.7 MB). The Mac was busy (load about 2 to 12), so these only catch regressions.

| Emulator | Cold start, `am start -W` TotalTime after force-stop, 5 runs | Total PSS after Home loaded |
|---|---|---|
| Android 16, 20,035 messages, first set just after boot and install | 1663, 948, 1326, 1078, 900 ms | 185 MB |
| Android 16, same, 20 minutes later | 1452, 1049, 1063, 939, 970 ms | 280 MB |
| Android 11 (2 GB), under 20 messages | 1178, 933, 743, 843, 754 ms | 93 MB |

## Size, build after the review fixes, 24 Dec 2026
| What | Value |
|---|---|
| Release APK, arm64 | 11.7 MB (limit 15) |
| Search by bank or tracking ID, 20,000 rows, Robolectric | 4 to 6 ms (target 150) |
| Release APK with the motion work, arm64 | 11.8 MB |
