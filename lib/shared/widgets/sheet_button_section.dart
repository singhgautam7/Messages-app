import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'app_button.dart';
import 'msg_bottom_sheet.dart' show sheetReflow;

/// One button of a [SheetButtonSection].
class SheetAction {
  const SheetAction({
    required this.label,
    this.icon,
    this.onPressed,
    this.destructive = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  /// The error container instead of the plain look.
  final bool destructive;
}

/// The buttons of a sheet, one above the other, all full width. The main button
/// is the lowest one (HANDOFF 2.8, unlike Kuber's): [actions] stack above it in
/// the order given, so list the least important first.
///
/// The main button is 56 and filled; the others are 48, plain text, or tonal
/// when destructive.
class SheetButtonSection extends StatelessWidget {
  const SheetButtonSection({
    super.key,
    required this.primary,
    this.actions = const [],
    this.padding,
  });

  final SheetAction primary;
  final List<SheetAction> actions;

  /// Pass [EdgeInsets.zero] when this is the `actions` of a `MsgBottomSheet`,
  /// which pads them itself. Defaults to 24 above and below the system bar.
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final pad = padding ??
        EdgeInsets.only(top: MsgSpace.xl, bottom: MsgSpace.xl + MediaQuery.viewPaddingOf(context).bottom);
    Widget button(SheetAction a, {required bool main}) => AppButton(
          label: a.label,
          icon: a.icon,
          type: a.destructive
              ? AppButtonType.danger
              : (main ? AppButtonType.primary : AppButtonType.text),
          height: main ? 56 : 48,
          fullWidth: true,
          onPressed: a.onPressed,
        );
    return Padding(
      padding: pad,
      child: sheetReflow(
        context,
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MsgSpace.sm,
          children: [
            for (final a in actions) button(a, main: false),
            button(primary, main: true),
          ],
        ),
      ),
    );
  }
}

/// Buttons side by side and equally wide (boards TxDetails, ScamWhy, AddTx).
/// Once the text is too large for that, one above the other.
class SheetButtonRow extends StatelessWidget {
  const SheetButtonRow({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => MediaQuery.textScalerOf(context).scale(14) >= 21
      ? Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MsgSpace.sm,
          children: children,
        )
      : Row(spacing: MsgSpace.sm, children: [for (final c in children) Expanded(child: c)]);
}
