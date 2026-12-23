# Requirements

The full list is [kickoff-prompt.md](kickoff-prompt.md), as the owner wrote it. [decisions.md](decisions.md) wins where the two differ. Behaviour comes from the study (`../messages-study/specs`), looks from `design/`.

In one paragraph: Messages is an Android SMS and MMS app that must be the phone's default SMS app. It sorts messages into eight chips on the phone, shows bank messages by account, shows parcels as cards, and lets the user write rules for notifications. It has no internet permission, no account, no ads and no analytics. Every received message is stored and can be read under All, unless its sender is blocked, and then it can be read in Spam and blocked.

## Gates
| Gate | When | Limit |
|---|---|---|
| Speed, owner's phone, 20,000 messages | End of phase 2 | List usable within 1 s, or stop |
| Sorting and money | Phase 3 | Targets in the study's `05` §10.1, design set and held-back |
| Deliveries, held-back | Phase 4 | No two different parcels merged. No card from a mobile number or an offer. Status 95%. Linking 90% |
| Rules change notifications only | Phase 5 | A test proves it |
| Backup round trip | Phase 7 | Same counts, with deliveries, rules and corrections kept |
| Release permissions | Every release build | Equal to `android/app/permissions-release.txt` |
