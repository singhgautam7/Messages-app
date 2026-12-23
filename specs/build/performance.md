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
