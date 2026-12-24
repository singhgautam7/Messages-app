import 'package:flutter/material.dart' hide Chip;

import '../../../core/channel/api.g.dart';
import '../../../shared/widgets/person_avatar.dart';

/// A business sender's icon, by what it sends (boards HomeAll, ChatOtp).
const _senderIcons = {
  Chip.otp: Icons.password_rounded,
  Chip.transactions: Icons.account_balance_wallet_rounded,
  Chip.bills: Icons.receipt_long_rounded,
  Chip.delivery: Icons.local_shipping_rounded,
  Chip.promotional: Icons.local_offer_rounded,
  Chip.government: Icons.account_balance_rounded,
};

/// A chat's sender in the list and in the chat's header. A sender that looks like a scam is a shield.
Widget senderAvatar({
  required String title,
  required SenderKind kind,
  required int colorSeed,
  required bool isContact,
  required double size,
  Chip? chip,
  IconData? businessIcon,
  bool scam = false,
  ImageProvider? photo,
}) => scam && !isContact && kind != SenderKind.group
    // The first avatar pair is the pink one.
    ? PersonAvatar(senderKey: '', name: '', colorIndex: 0, size: size, icon: Icons.gpp_maybe_rounded)
    : PersonAvatar.sender(
        title: title,
        kind: kind,
        colorSeed: colorSeed,
        isContact: isContact,
        size: size,
        businessIcon: businessIcon ?? _senderIcons[chip],
        photo: photo,
      );
