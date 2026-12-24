import 'dart:async';

import 'package:flutter/material.dart' hide Chip;

import '../../core/channel/api.g.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_skeleton.dart';
import 'chip_bar.dart';

/// Words from board EmptyStates.
const _empty = {
  Chip.all: ('No messages yet', 'Everything you send and receive shows here.'),
  Chip.personal: ('No personal chats yet', 'Messages from people and saved contacts land here.'),
  Chip.transactions: ('No bank messages yet', 'Alerts from banks, cards and wallets land here.'),
  Chip.bills: ('No bills', 'Bills, recharges and plans about to end land here. This category appears with the first one.'),
  Chip.otp: ('No codes yet', 'One-time codes land here, ready to copy.'),
  Chip.delivery: ('Nothing on its way', 'Parcel and food order updates land here.'),
  Chip.promotional: ('No offers', 'Offers and sales land here without a sound.'),
  Chip.government: ('No notices', 'Notices from official senders land here. This category appears with the first one.'),
  Chip.others: ('Nothing else', 'Travel, bookings and anything not sorted elsewhere land here.'),
};

class HomeEmpty extends StatelessWidget {
  const HomeEmpty({super.key, required this.chip, required this.unreadOnly});
  final Chip chip;
  final bool unreadOnly;

  @override
  Widget build(BuildContext context) {
    final (title, body) = unreadOnly
        ? ('Nothing unread', 'Turn off Unread only to see every chat.')
        : _empty[chip]!;
    return MsgEmptyState(icon: chipIcons[chip]!, title: title, description: body);
  }
}

/// Placeholder rows (board HomeLoading), shown only if the wait passes 150 ms.
class HomeSkeleton extends StatefulWidget {
  const HomeSkeleton({super.key});

  static const delay = Duration(milliseconds: 150);

  @override
  State<HomeSkeleton> createState() => _HomeSkeletonState();
}

class _HomeSkeletonState extends State<HomeSkeleton> {
  Timer? _timer;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(HomeSkeleton.delay, () => setState(() => _show = true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static const _widths = [(0.4, 0.8), (0.55, 0.7), (0.35, 0.88), (0.5, 0.6), (0.45, 0.75), (0.3, 0.82)];

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    Widget bar(double share, double height) => FractionallySizedBox(
      widthFactor: share,
      child: MsgSkeleton(height: height, borderRadius: height / 2),
    );
    return Semantics(
      label: 'Loading chats',
      child: Column(
        children: [
          for (final (a, b) in _widths)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin, vertical: 10),
              child: Row(
                children: [
                  const MsgSkeleton(width: 48, height: 48, borderRadius: MsgShape.full),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: MsgSpace.sm,
                      children: [bar(a, 14), bar(b, 12)],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
