// Backup, app lock and reports. Regenerate with tool/pigeon.sh.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/channel/safety.g.dart',
    dartPackageName: 'messages',
    kotlinOut: 'android/app/src/main/kotlin/com/grs/sms/channel/safety/SafetyChannel.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.grs.sms.channel.safety', errorClassName: 'SafetyChannelError'),
  ),
)
class SafetyLock {
  SafetyLock({required this.enabled, required this.locked, required this.deviceSecure, this.reason});
  bool enabled;
  bool locked;

  /// False without a screen lock: the app can't be locked then.
  bool deviceSecure;

  /// Why the app lock can't be turned on, in words to show. Null when it can.
  String? reason;
}

enum SafetyPhase { idle, writing, needPassword, reading, preview, restoring, saved, restored, failed }

enum SafetyError { none, cantRead, newerVersion, wrongPassword, cantOpen, notSaved, noRole, storageFull }

class SafetyPreview {
  SafetyPreview({
    required this.fromXml,
    required this.messages,
    required this.oldestMs,
    required this.newestMs,
    required this.already,
    required this.files,
    required this.unknownSim,
    required this.asSlot,
  });
  bool fromXml;
  int messages;
  int oldestMs;
  int newestMs;

  /// Already on this phone, so skipped.
  int already;
  int files;
  int unknownSim;

  /// Where those go. 0 without a SIM.
  int asSlot;
}

class SafetyBackupStatus {
  SafetyBackupStatus({
    required this.phase,
    required this.done,
    required this.total,
    required this.error,
    this.preview,
    required this.added,
    required this.failed,
    required this.lastExportMs,
    this.uiSettings,
  });
  SafetyPhase phase;
  int done;
  int total;
  SafetyError error;
  SafetyPreview? preview;

  /// After a restore: rows that are there now, and rows Android did not take.
  int added;
  int failed;
  int lastExportMs;

  /// The UI's own settings out of a restored backup, as JSON.
  String? uiSettings;
}

class SafetyAppInfo {
  SafetyAppInfo({required this.version, required this.model, required this.android});
  String version;
  String model;
  String android;
}

/// What an export would hold.
class SafetyExportInfo {
  SafetyExportInfo({required this.messages, required this.oldestMs, required this.newestMs, required this.otp, required this.mediaBytes});

  /// Without the OTP messages.
  int messages;
  int oldestMs;
  int newestMs;
  int otp;
  int mediaBytes;
}

@HostApi()
abstract class SafetyApi {
  SafetyLock lockState();

  /// Shows Android's prompt. True when it was passed, or when there is no screen lock.
  @async
  bool unlock();

  /// Asks once when the app lock is switched on. False: leave it off.
  @async
  bool confirmLock();
  void lockOff();

  /// The first frame after coming back is drawn, so the native cover can go.
  void coverDone();

  SafetyBackupStatus backupStatus();

  @async
  SafetyExportInfo exportInfo();

  /// Opens the file picker, then writes. False when the user backed out. An empty password leaves the file open.
  @async
  bool export(String password, String uiSettings);

  /// Opens the file picker, then reads. False when the user backed out.
  @async
  bool pickBackup();
  void openBackup(String password);
  void confirmRestore();
  void cancelBackup();

  SafetyAppInfo appInfo();

  /// The newest received text of this chat for a report, with every name, number, code and link hidden. Null when
  /// there is none, and always for a contact or a group.
  @async
  String? maskedMessage(int chatId);

  /// Opens the mail app with this text. False without one.
  bool sendMail(String subject, String body);
}
