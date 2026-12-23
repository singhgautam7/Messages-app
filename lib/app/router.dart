import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/settings/settings_model.dart';
import '../features/settings/settings_pages.dart';
import '../features/settings/theme_page.dart';
import 'routes.dart';
import 'transitions.dart';

final routerProvider = Provider<GoRouter>((ref) {
  GoRoute page(String path, Widget Function(GoRouterState) build) => GoRoute(
    path: path,
    pageBuilder: (context, state) => msgPage(state: state, child: build(state)),
  );
  return GoRouter(
    routes: [
      GoRoute(path: Routes.home, builder: (context, state) => const _Home()),
      page(Routes.settings, (_) => const SettingsIndexPage()),
      page(Routes.settingsPagePattern, (s) {
        final name = s.pathParameters['page']!;
        final key = s.uri.queryParameters['key'];
        return switch (name) {
          themePage => ThemePage(highlight: key),
          chipsPage => ChipsPage(highlight: key),
          swipePage => SwipePage(highlight: key),
          _ => SettingsGenericPage(name, highlight: key),
        };
      }),
      page(Routes.settingsSoonPattern, (s) => SettingsSoonPage(s.pathParameters['key']!)),
    ],
  );
});

/// Stands in until Home is built.
class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(onPressed: () => context.push(Routes.settings), child: const Text('Settings')),
    ),
  );
}
