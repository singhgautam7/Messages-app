# Status

Updated 23 Dec 2026. Pick the work up from here.

## Now
Phase 1 and the engine half of phase 2, side by side.

| Piece | State |
|---|---|
| Git, Gradle, manifest, icon, splash, permission check | Done. The check was proven to fail on a changed list |
| Early tests on Android 10, 11, 16 | Done, results in `engine.md`. Android 14 and 17 wait for disk space |
| Specs | All but `kuber-link.md` and the release papers |
| Theme, tokens, widgets, goldens | Done |
| Settings table, pages, search | Done. Placeholder pages wait for their phases |
| Index, import, sync, chat and thread pages | Done, 52 app unit tests pass. Not yet run on an emulator |
| Role, SIMs, settings, events, wiring (`Graph`, `system/Engine`) | Done, same |
| **Sorting** | **Below target on new messages** (D31, D32). Being redesigned |
| Home and first run; chat and composer | Two agents |
| Receiving, MMS receiving, basic notifications; sending | Two agents |
| Parcel matcher (phase 4, started early because it is pure logic) | An agent. My scorer waits in the scratchpad until it compiles |

## Waiting for the owner
- **Release key**, before the speed gate (D5).
- **The phone**, for the speed gate at the end of phase 2.

## Watch
- **Disk:** about 10 GB free. Two more emulator images need 3 to 5 GB each.
- Emulators: `msg_low` (Android 11, port 5570), `msg_play` (Android 16, port 5572, holds about 17,600 seeded messages), `msg_29` (Android 10, port 5574). `emulator-5560` belongs to other work: leave it alone.
