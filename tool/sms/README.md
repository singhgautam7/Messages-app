# SMS test tools (emulator only, except make_import.py)

Throwaway test tooling, not the app. Needs the Android SDK (build-tools 36.1.0, platform 36), JDK 17, python3.
Both scripts take `-s emulator-NNNN` (or `ANDROID_SERIAL`) and refuse anything that is not an emulator.
`CORPUS=file.json` overrides `specs/corpus/messages.json`. Run one tool at a time per emulator.

## seeder/seed.sh

    seeder/seed.sh -s emulator-5556                    # add the corpus
    seeder/seed.sh -s emulator-5556 --clear            # only empty the SMS store
    seeder/seed.sh -s emulator-5556 --clear --seed     # empty, then add the corpus
    seeder/seed.sh -s emulator-5556 --clear --count 20000

Builds and installs `dev.study.seeder`, takes the default SMS role, bulk-inserts, gives the role back.
`--count N` repeats the corpus: older timestamps per copy (all within about 3 years) and sender variants
(other header prefix, other last digits; other senders get a number appended). No contacts are added.
Running without `--clear` appends, so running it twice duplicates rows. It reports `ERROR` if the rows added
differ from the rows expected.

## send_live.sh

    ./send_live.sh -s emulator-5556 [--limit N] [--category otp] [--delay SEC]
    ./send_live.sh --selftest

Sends inbox corpus messages as SMS-DELIVER PDUs (`adb emu sms pdu`), so apps receive them live.
Arrival time is "now", not the corpus time. `sim` is ignored.

## make_import.py

    tool/sms/make_import.py build/test-messages.xml

Writes 482 invented messages, dated up to now, as an SMS Backup & Restore file. For a phone without texts or a SIM:
copy it to the phone, then Settings, Backup, Import. It touches no device itself.

## Limits

Android 11 (emulator-5556, 2 GB, 4 cores, Google Messages as default SMS app):

- [Observed] Corpus of 438 rows: exact row count, about 5 s. `--count 20000`: 106 s wall (105 s inserting),
  336 threads. Clearing 20,000 rows: 20 s. 100,000 was not run.
- [Observed] The emulator has one subscription (id 1). `sim`=2 rows are stored with `sub_id` 1
  (`sim_remapped=` in the output), so SIM 2 cannot be tested from seeded data here.
- [Observed] All 386 inbox messages sent live arrived with matching bodies, multipart ones joined.
- [Observed] Google Messages stores `VM-HDFCBK-S` as `VMHDFCBKS`. The SMS_DELIVER broadcast itself carries the
  hyphens (checked with a logging receiver), so a default SMS app under test gets the full sender ID.
- [Observed] Google Messages stores live messages slower than they can be sent (roughly 1 per second); with
  `--delay 0.2`, 146 of 386 were still pending 30 s after the script ended. Wait, or use `--delay 1`.
- [Observed] Console `adb emu sms send` accepts hyphenated sender IDs and auto-splits long UCS-2 text, but
  rejects a sender of 14 characters, drops emoji, turns `\n` into a newline and cuts the text at a real newline.
  That is why `send_live.sh` uses PDUs.
- An alphanumeric sender in a PDU is limited to 11 characters (3GPP TS 23.040 address field); longer ones are
  skipped with a message. [Observed] None in the current corpus.

Android 16 (emulator-5554), [Observed] by the coordinating session, not re-run here after the fixes:

- Without `READ_CELL_BROADCASTS` in the manifest, the role holder gets `null` from `getDefaultSmsPackage()`.
- Rows with a `sub_id` that has no subscription are dropped silently (82 of 438), hence the remapping above.
- `dumpsys role` prints `fallback_enabled=` between `name=` and `holders=`; `seed.sh` scans the whole role block.
- [Observed] Android 16 (emulator-5554): `sms pdu` replies OK but nothing arrives, so `send_live` uses plain
  `sms send` on API 36+. Hyphenated senders, Hindi and long texts arrive; emoji are dropped.
