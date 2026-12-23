// The contract between Flutter and the Kotlin engine. How it behaves is in specs/channel-api.md.
// Regenerate: dart run pigeon --input pigeons/api.dart
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/channel/api.g.dart',
    dartPackageName: 'messages',
    kotlinOut: 'android/app/src/main/kotlin/com/grs/sms/channel/Api.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.grs.sms.channel'),
  ),
)
/// Settings the engine owns (`"store": "engine"` in assets/settings.json).
@HostApi()
abstract class SettingsApi {
  /// Every engine setting by key, with defaults filled in.
  @async
  Map<String, Object?> getAll();

  /// False when the value is not allowed. Saved when it returns.
  @async
  bool set(String key, Object? value);

  @async
  void resetAll();
}
