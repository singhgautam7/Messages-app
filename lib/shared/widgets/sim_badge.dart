import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// The small SIM mark beside a time: "SIM 1" on that SIM's colour.
class SimBadge extends StatelessWidget {
  const SimBadge(this.slot, {this.large = false, super.key});
  final int slot;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = context.msg;
    final (bg, fg) = slot == 2 ? (t.sim2Container, t.onSim2Container) : (t.sim1Container, t.onSim1Container);
    return Semantics(
      label: 'SIM $slot',
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: large ? 20 : 16),
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.all(Radius.circular(3)).copyWith(topRight: const Radius.circular(5)),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            'SIM $slot',
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              fontSize: 11,
              height: 14 / 11,
              color: fg,
              fontWeight: FontWeight.w700,
              fontVariations: const [FontVariation('wght', 700)],
            ),
          ),
        ),
      ),
    );
  }
}
