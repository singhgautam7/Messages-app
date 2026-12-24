import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:messages/core/channel/safety.g.dart';
import 'package:messages/features/safety/safety_providers.dart';
import 'package:mocktail/mocktail.dart';

import '../home/support.dart';

class MockSafetyApi extends Mock implements SafetyApi {}

class FakeSafety {
  FakeSafety() {
    when(api.lockState).thenAnswer((_) async => lock);
    when(api.unlock).thenAnswer((_) async => pass);
    when(api.confirmLock).thenAnswer((_) async => pass);
    when(api.lockOff).thenAnswer((_) async {});
    when(api.coverDone).thenAnswer((_) async {});
    when(api.backupStatus).thenAnswer((_) async => status);
    when(() => api.export(any(), any())).thenAnswer((_) async => true);
    when(api.pickBackup).thenAnswer((_) async => true);
    when(() => api.openBackup(any())).thenAnswer((_) async {});
    when(api.confirmRestore).thenAnswer((_) async {});
    when(api.cancelBackup).thenAnswer((_) async {});
    when(api.appInfo).thenAnswer((_) async => SafetyAppInfo(version: '1.0.0', model: 'Google Pixel 8', android: '16'));
    when(() => api.sendMail(any(), any())).thenAnswer((_) async => true);
    when(api.exportInfo).thenAnswer((_) async => info ?? (throw PlatformException(code: 'no')));
    when(() => api.maskedMessage(any())).thenAnswer((_) async => masked);
  }

  final api = MockSafetyApi();
  bool pass = false;
  String? masked = 'Sender: VM-NRWYBK-S\nRs.#,###.## debited from A/c XX#### on ##/##/## to [name] by UPI. Ref ############.';

  /// Null: the engine fails to say.
  SafetyExportInfo? info = SafetyExportInfo(
    messages: 9640,
    oldestMs: DateTime(2024, 3, 2).millisecondsSinceEpoch,
    newestMs: DateTime(2027, 1, 8).millisecondsSinceEpoch,
    otp: 360,
    mediaBytes: 48 * 1024 * 1024,
  );
  SafetyLock lock = SafetyLock(enabled: false, locked: false, deviceSecure: true);
  SafetyBackupStatus status = backupStatus(SafetyPhase.idle);

  List<Override> get overrides => [safetyApiProvider.overrideWithValue(api)];
}

SafetyBackupStatus backupStatus(
  SafetyPhase phase, {
  int done = 0,
  int total = 0,
  SafetyError error = SafetyError.none,
  SafetyPreview? preview,
  int added = 0,
  int failed = 0,
}) => SafetyBackupStatus(
  phase: phase, done: done, total: total, error: error, preview: preview, added: added, failed: failed, lastExportMs: 0,
);

final preview = SafetyPreview(
  fromXml: false,
  messages: 10000,
  oldestMs: DateTime(2024, 3, 2).millisecondsSinceEpoch,
  newestMs: DateTime(2027, 1, 8).millisecondsSinceEpoch,
  already: 212,
  files: 86,
  unknownSim: 40,
  asSlot: 1,
);

Future<void> goTo(WidgetTester t, String path) async {
  GoRouter.of(t.element(find.byType(Scaffold).first)).push(path);
  await settle(t);
}
