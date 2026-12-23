import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// A kind's tile: radius 12, the glyph in the strong tone on its container.
/// Pass a pair from [MsgTokens] (or the scheme). It always sits beside a word.
class CategoryIcon extends StatelessWidget {
  const CategoryIcon({
    super.key,
    required this.icon,
    required this.color,
    required this.container,
    this.size = 40,
  });

  final IconData icon;
  final Color color;
  final Color container;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: container, borderRadius: MsgShape.mediumR),
        child: Icon(icon, color: color, size: size * 0.55),
      );
}
