AOSP's MMS PDU classes, from `platform/frameworks/base`, folder `telephony/common/com/google/android/mms`, tag `android-17.0.0_r2`. Apache License 2.0, headers kept.

Changed here:
- Package renamed. Android has the same classes inside, and the system's copy would be loaded instead of ours.
- `@UnsupportedAppUsage` and `Build` imports removed.
- `Log.java` is ours and does nothing.
- `PduHeaders`: `@SuppressWarnings("unchecked")` on its two casts to a list of addresses.
- `PduPersister` is left out. `MmsStore` writes to Android's store.

Don't call `PduParser` directly: `PduReader` catches everything a broken message can throw.
