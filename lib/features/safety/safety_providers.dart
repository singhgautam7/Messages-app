import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/api.g.dart';
import '../../core/channel/safety.g.dart';
import '../../core/data/events.dart';
import '../../core/settings/setting_def.dart';
import '../../core/settings/settings_store.dart';

final safetyApiProvider = Provider<SafetyApi>((ref) => SafetyApi());

/// Version, model and Android version, for About and reports.
final appInfoProvider = FutureProvider<SafetyAppInfo>((ref) => ref.watch(safetyApiProvider).appInfo());

/// What an export would hold, read each time its page opens.
final exportInfoProvider = FutureProvider.autoDispose<SafetyExportInfo>((ref) => ref.watch(safetyApiProvider).exportInfo());

/// The masked message of a chat for a report, null when there is none.
final maskedProvider = FutureProvider.autoDispose.family<String?, int>((ref, chat) => ref.watch(safetyApiProvider).maskedMessage(chat));

/// The running backup job. Read again whenever the engine says it moved.
final backupProvider = AsyncNotifierProvider<BackupNotifier, SafetyBackupStatus>(BackupNotifier.new);

class BackupNotifier extends AsyncNotifier<SafetyBackupStatus> {
  String? _applied;

  @override
  Future<SafetyBackupStatus> build() {
    final sub = ref.watch(engineEventsProvider).listen((e) {
      if (e is DataEvent && e.what == 'backup') refresh();
    });
    ref.onDispose(sub.cancel);
    return _read();
  }

  Future<SafetyBackupStatus> _read() async {
    final status = await ref.read(safetyApiProvider).backupStatus();
    if (status.phase == SafetyPhase.restored) await _apply(status.uiSettings);
    return status;
  }

  Future<void> refresh() async => state = await AsyncValue.guard(_read);

  /// The screen settings out of a restored backup, then the engine's own again.
  Future<void> _apply(String? json) async {
    if (json == _applied) return;
    _applied = json;
    final settings = ref.read(settingsProvider.notifier);
    if (json != null) {
      final catalog = ref.read(catalogProvider);
      for (final MapEntry(:key, value: Object? v) in (jsonDecode(json) as Map<String, dynamic>).entries) {
        final def = catalog.byKey[key];
        if (def?.store != SettingStore.ui) continue;
        await settings.setSetting(key, def!.upgraded(v is List ? v.cast<String>() : v));
      }
    }
    await settings.loadEngine();
  }
}

/// Every value the screens keep, for a backup.
String uiSettingsJson(WidgetRef ref) {
  final catalog = ref.read(catalogProvider);
  return jsonEncode({
    for (final e in ref.read(settingsProvider).entries)
      if (catalog.byKey[e.key]?.store == SettingStore.ui) e.key: e.value,
  });
}
