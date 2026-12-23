import 'package:flutter/material.dart' hide Chip;

import '../../app/feature_ui.dart';
import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import 'closed_page.dart';
import 'delivery_stack.dart';
import 'details_page.dart';
import 'message_status.dart';

/// Delivery cards.
final parcelsUi = FeatureUi(
  routes: [
    featurePage(Routes.closedDeliveries, (_) => const ClosedDeliveriesPage()),
    featurePage('/deliveries/parcel/:id', (s) => ParcelDetailsPage(int.tryParse(s.pathParameters['id'] ?? '') ?? 0)),
  ],
  settingScreens: const {'delivery.closed': Routes.closedDeliveries},
  chips: {Chip.delivery: ChipUi(above: (_, _) => const [SliverToBoxAdapter(child: DeliveryStack())])},
  messages: {Chip.delivery: (m) => ParcelMessageStatus(m.id)},
);
