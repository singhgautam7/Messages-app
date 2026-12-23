# Status

Updated 23 Dec 2026. Pick the work up from here.

## Now
Phase 1 and the engine half of phase 2, side by side.

| Piece | State |
|---|---|
| Git, project, Gradle, manifest, icon, splash, permission check | Done. The check was proven to fail on a changed list |
| Early tests on Android 10, 11, 16 | Done, results in `engine.md`. Android 14 and 17 wait for disk space |
| Specs: decisions, requirements, engine, channel, Kuber patterns | Done. `delivery.md` and `notifications.md` come with their phases |
| Channel contract for phase 2, Room tables | Done |
| Theme, tokens, widgets, goldens | An agent is on it |
| Settings table, pages, search, router | An agent is on it |
| Sorting rules, held-back set | Two agents that don't see each other's work |
| Index, import, sync, chat and thread pages | An agent is on it |
| Receive, send, MMS receiving | Next, when the index exists |
| Chat list, chat, composer | After the widgets and the index |

## Waiting for the owner
- **Release key**, before the speed gate (D5).
- **The phone**, for the speed gate at the end of phase 2.

## Watch
- **Disk:** about 10 GB free. Two more emulator images need 3 to 5 GB each.
- Emulators: `msg_low` (Android 11, port 5570), `msg_play` (Android 16, port 5572, holds about 17,600 seeded messages), `msg_29` (Android 10, port 5574). `emulator-5560` belongs to other work: leave it alone.
