import 'package:flutter/material.dart';

import '../../core/channel/api.g.dart' show SenderKind;
import '../../core/theme/app_theme.dart';

/// Which of the five av pairs a sender gets. Stable across runs and devices
/// ([String.hashCode] is not promised to be).
int avatarIndex(String senderKey) {
  var h = 0;
  for (final c in senderKey.codeUnits) {
    h = (h * 31 + c) & 0x3fffffff;
  }
  return h % MsgTokens.avatarCount;
}

/// First letters of the first and last words; empty for a number or a sender ID
/// with no words ("+91 98…", "" ), which shows a person instead.
String avatarInitials(String name) {
  final words = [
    for (final w in name.trim().split(RegExp(r'\s+')))
      if (w.startsWith(RegExp(r'\p{L}', unicode: true))) w,
  ];
  if (words.isEmpty) return '';
  String first(String w) => w.characters.first.toUpperCase();
  return words.length == 1 ? first(words.first) : first(words.first) + first(words.last);
}

/// A sender's round avatar (board RowStates): 48, initials on an av pair.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.senderKey,
    required this.name,
    this.size = 48,
    this.icon,
    this.photo,
    this.colorIndex,
    this.square = false,
  });

  /// A chat's sender, drawn the same everywhere: the engine's colour seed; a
  /// bank is a square with one letter, another business an icon.
  factory PersonAvatar.sender({
    Key? key,
    required String title,
    required SenderKind kind,
    required int colorSeed,
    required bool isContact,
    double size = 48,
    IconData? businessIcon,
    ImageProvider? photo,
  }) {
    final business = kind == SenderKind.letters || kind == SenderKind.shortCode;
    // Only banks get a name in place of their sender id.
    final bank = business && !isContact && title != title.toUpperCase();
    return PersonAvatar(
      key: key,
      senderKey: '$colorSeed',
      colorIndex: colorSeed,
      name: bank ? title.split(' ').first : title,
      size: size,
      square: bank,
      photo: photo,
      icon: kind == SenderKind.group
          ? Icons.group_rounded
          : (business && !bank && !isContact ? businessIcon ?? Icons.storefront_rounded : null),
    );
  }

  /// The engine's colour seed, used instead of [senderKey].
  final int? colorIndex;

  /// A rounded square (a bank).
  final bool square;

  /// What the colour is chosen by (address or sender ID), so a renamed contact
  /// keeps it.
  final String senderKey;
  final String name;
  final double size;

  /// Shown instead of initials (a business sender).
  final IconData? icon;

  /// The contact photo, over the initials.
  final ImageProvider? photo;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = context.msg.avatar(colorIndex == null ? avatarIndex(senderKey) : colorIndex!.abs() % MsgTokens.avatarCount);
    final initials = avatarInitials(name);
    return ExcludeSemantics(
      // The name is read from the row.
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          shape: square ? BoxShape.rectangle : BoxShape.circle,
          borderRadius: square ? MsgShape.mediumR : null,
        ),
        foregroundDecoration: photo == null
            ? null
            : BoxDecoration(shape: BoxShape.circle, image: DecorationImage(image: photo!, fit: BoxFit.cover, onError: (_, _) {})),
        child: icon != null || initials.isEmpty
            ? Icon(icon ?? Icons.person_rounded, size: size / 2, color: fg)
            : Text(
                initials,
                // The circle does not grow, so neither do its letters.
                textScaler: TextScaler.noScaling,
                style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontSize: size * 17 / 48, height: 1, fontWeight: FontWeight.w600, color: fg),
              ),
      ),
    );
  }
}
