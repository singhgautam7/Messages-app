// Notification rules, the full screen alert and Check notifications. Regenerate with tool/pigeon.sh.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/channel/rules.g.dart',
    dartPackageName: 'messages',
    kotlinOut: 'android/app/src/main/kotlin/com/grs/sms/channel/rules/RulesChannel.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.grs.sms.channel.rules', errorClassName: 'RulesError'),
  ),
)
/// The order is that of `Style` in the engine.
enum RulesStyle { loud, normal, silent, none, fullScreen }

class RulesRule {
  RulesRule({
    required this.id,
    required this.on,
    this.sender,
    this.senderName,
    this.chip,
    this.words,
    this.amountAbove,
    required this.currency,
    this.sim,
    this.fromMinute,
    this.toMinute,
    required this.exceptContacts,
    required this.keepCodes,
    required this.style,
    this.sound,
    this.soundName,
    required this.vibrate,
    this.note,
  });

  /// 0 is a new one.
  int id;
  bool on;
  String? sender;
  String? senderName;

  /// `Category.id`.
  int? chip;

  /// "Text contains".
  String? words;

  /// In paise or cents.
  int? amountAbove;
  String currency;
  int? sim;
  int? fromMinute;
  int? toMinute;
  bool exceptContacts;
  bool keepCodes;
  RulesStyle style;

  /// Null is the phone's default, empty is silent.
  String? sound;
  String? soundName;
  bool vibrate;
  String? note;
}

class RulesSim {
  RulesSim({required this.subId, required this.slot, required this.label});
  int subId;
  int slot;
  String label;
}

class RulesData {
  RulesData({required this.rules, required this.sims, required this.fullScreenAllowed});
  List<RulesRule> rules;
  List<RulesSim> sims;
  bool fullScreenAllowed;
}

class RulesSound {
  RulesSound({this.uri, this.name});
  String? uri;
  String? name;
}

class RulesCheck {
  RulesCheck({
    required this.notificationsAllowed,
    required this.defaultApp,
    required this.kindsOff,
    required this.channelsOff,
    required this.exactAlarms,
    required this.fullScreenAllowed,
  });
  bool notificationsAllowed;
  bool defaultApp;

  /// Kinds whose switch is off, as `otp`.
  List<String> kindsOff;

  /// Kinds Android's own channel setting has silenced.
  List<String> channelsOff;
  bool exactAlarms;
  bool fullScreenAllowed;
}

/// Who a "Sender is" condition means, as a rule stores it.
class RulesSender {
  RulesSender({required this.key, required this.name});
  String key;
  String name;
}

@HostApi()
abstract class RulesApi {
  @async
  RulesData load();

  /// [position] puts a deleted rule back where it was.
  @async
  RulesRule save(RulesRule rule, int? position);

  @async
  void reorder(List<int> ids);

  @async
  void delete(int id);

  /// Whether saving it could keep a code or a bank text from being heard.
  @async
  bool silencesCodes(RulesRule rule);

  /// Posts an invented message in the rule's style.
  @async
  void test(RulesRule rule);

  /// Android's ringtone picker. Null when the user backed out.
  @async
  RulesSound? pickSound(String? current);

  @async
  RulesCheck check();

  @async
  RulesSender? sender(int chatId);
}
