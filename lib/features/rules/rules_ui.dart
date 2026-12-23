import 'package:flutter/material.dart';

import '../../app/feature_ui.dart';
import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/channel/rules.g.dart';
import '../../core/data/apis.dart';
import 'check_page.dart';
import 'full_screen_page.dart';
import 'rule_editor.dart';
import 'rules_page.dart';

/// The editor, above the list. It takes a [RulesRule] as `extra`.
const ruleEditorPath = '/rules/edit';
const fullScreenPath = '/rules/fullscreen';

/// Notification rules, the full screen alert, checking notifications.
final rulesUi = FeatureUi(
  routes: [
    featurePage(Routes.rules, (_) => const RulesPage()),
    featurePage(ruleEditorPath, (s) => RuleEditorPage(s.extra as RulesRule?)),
    // `?asked=1` opens on the page that says Android has not allowed it.
    featurePage(fullScreenPath, (s) => FullScreenPage(refused: s.uri.queryParameters.containsKey('asked'))),
    featurePage(Routes.checkNotifications, (_) => const CheckNotificationsPage()),
  ],
  settingScreens: const {'notify.rules': Routes.rules, 'notify.check': Routes.checkNotifications},
  settingActions: {
    'notify.sound': (BuildContext context, ref) => ref.read(systemApiProvider).openPage(SystemPage.notifications, null),
  },
);
