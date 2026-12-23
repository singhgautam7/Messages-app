import 'package:flutter/material.dart' hide Chip;
import 'package:go_router/go_router.dart';

import '../../app/feature_ui.dart';
import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import 'money_data.dart';
import 'money_edit.dart';
import 'money_home.dart';
import 'money_label.dart';
import 'money_pages.dart';

/// Transactions, accounts, upcoming bills and bookings.
final moneyUi = FeatureUi(
  routes: <RouteBase>[
    featurePage('/money/bank', (s) => MoneyBankPage(s.uri.queryParameters['name'] ?? '')),
    featurePage('/money/account', (s) => MoneyAccountPage(s.uri.queryParameters['bank'] ?? '', s.uri.queryParameters['ending'])),
    featurePage('/money/edit/:id', (s) => MoneyEditPage(int.tryParse(s.pathParameters['id'] ?? '') ?? 0)),
    featurePage('/money/upcoming', (_) => const MoneyUpcomingPage()),
    featurePage('/money/unread', (_) => const MoneyUnreadPage()),
    featurePage(Routes.hiddenMoney, (_) => const MoneyHiddenPage()),
  ],
  settingScreens: const {'money.hidden': Routes.hiddenMoney},
  chips: {
    Chip.transactions: ChipUi(
      above: (context, ref) => const [SliverToBoxAdapter(child: MoneyGroupSwitch())],
      instead: (context, ref) => ref.watch(moneyGroupProvider) ? const [MoneyHomeSliver()] : null,
    ),
  },
  messages: {Chip.transactions: (m) => MoneyChatLabel(m.id)},
);
