import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/channel/api.g.dart';
import '../features/compose/compose_ui.dart';
import '../features/library/library_ui.dart';
import '../features/money/money_ui.dart';
import '../features/parcels/parcels_ui.dart';
import '../features/rules/rules_ui.dart';
import '../features/safety/safety_ui.dart';
import 'transitions.dart';

/// What a feature adds to pages it does not own. Each feature has one, in its own folder.
class FeatureUi {
  const FeatureUi({
    this.routes = const [],
    this.settingScreens = const {},
    this.settingActions = const {},
    this.chips = const {},
    this.messages = const {},
  });
  final List<RouteBase> routes;

  /// Settings key of a `screen` row to the path it opens.
  final Map<String, String> settingScreens;

  /// Settings key of an `action` row to what a tap does.
  final Map<String, Future<void> Function(BuildContext, WidgetRef)> settingActions;
  final Map<Chip, ChipUi> chips;

  /// Drawn under the text of a received message of this category, in a chat.
  final Map<Chip, Widget Function(MessageRow message)> messages;
}

/// What a feature adds to one chip on Home.
class ChipUi {
  const ChipUi({this.above, this.instead});

  /// Slivers between the chips and the count line.
  final List<Widget> Function(BuildContext, WidgetRef)? above;

  /// Slivers that take the place of the count line and the chats, or null to keep them.
  final List<Widget>? Function(BuildContext, WidgetRef)? instead;
}

final allFeatures = <FeatureUi>[moneyUi, parcelsUi, rulesUi, composeUi, libraryUi, safetyUi];

/// A page with the app's own transition.
GoRoute featurePage(String path, Widget Function(GoRouterState) build) => GoRoute(
  path: path,
  pageBuilder: (context, state) => msgPage(state: state, child: build(state)),
);

T? _first<T>(T? Function(FeatureUi) of) {
  for (final f in allFeatures) {
    final v = of(f);
    if (v != null) return v;
  }
  return null;
}

String? settingScreen(String key) => _first((f) => f.settingScreens[key]);
Future<void> Function(BuildContext, WidgetRef)? settingAction(String key) => _first((f) => f.settingActions[key]);
ChipUi? chipUi(Chip chip) => _first((f) => f.chips[chip]);
Widget? messageExtra(MessageRow m) => _first((f) => f.messages[m.chip])?.call(m);
