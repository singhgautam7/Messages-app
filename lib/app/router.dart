import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/safety/export_page.dart';
import '../features/setup/welcome_tour.dart';
import '../features/chat/chat_page.dart';
import '../features/chat/recipients_page.dart';
import '../features/home/home_page.dart';
import '../features/settings/settings_model.dart';
import '../features/settings/settings_pages.dart';
import '../features/home/timings_page.dart';
import '../features/settings/theme_page.dart';
import '../features/setup/setup_gate.dart';
import 'feature_ui.dart';
import 'routes.dart';
import 'transitions.dart';

final routerProvider = Provider<GoRouter>((ref) {
  GoRoute page(String path, Widget Function(GoRouterState) build, {bool Function(GoRouterState)? edge}) => GoRoute(
    path: path,
    pageBuilder: (context, state) => msgPage(state: state, edge: edge?.call(state) ?? false, child: build(state)),
  );
  return GoRouter(
    // Nothing should lead to a page we don't have, but if it does, Home is the answer.
    onException: (context, state, router) => router.go(Routes.home),
    routes: [
      GoRoute(path: Routes.home, builder: (context, state) => const SetupGate(child: BelowStatusBar(child: HomePage()))),
      page(Routes.timings, (_) => const TimingsPage()),
      page(
        Routes.chatPattern,
        (s) => ChatPage(
          chatId: int.tryParse(s.pathParameters['id']!) ?? 0,
          messageId: int.tryParse(s.uri.queryParameters['message'] ?? ''),
          text: s.extra as String?,
        ),
      ),
      page(Routes.newMessage, (s) => RecipientsPage(text: s.extra as String?)),
      page(Routes.settings, (_) => const SettingsIndexPage()),
      page(Routes.settingsPagePattern, (s) {
        final name = s.pathParameters['page']!;
        final key = s.uri.queryParameters['key'];
        return switch (name) {
          themePage => ThemePage(highlight: key),
          chipsPage => ChipsPage(highlight: key),
          buttonsPage => ButtonsPage(highlight: key),
          swipePage => SwipePage(highlight: key),
          exportPage => ExportPage(highlight: key),
          tourPage => const WelcomeTour.replay(),
          _ => SettingsGenericPage(name, highlight: key),
        };
      }, edge: (s) => s.pathParameters['page'] == tourPage),
      for (final f in allFeatures) ...f.routes,
    ],
  );
});
