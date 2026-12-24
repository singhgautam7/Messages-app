import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/motion/motion.dart';

void main() {
  testWidgets('a button that leaves a row stays level with its neighbour', (t) async {
    Widget row(bool shown) => MaterialApp(
      home: Row(
        children: [
          const SizedBox.square(key: ValueKey('stays'), dimension: 36),
          MsgReveal(
            axis: Axis.horizontal,
            alignment: Alignment.centerRight,
            child: shown ? const SizedBox.square(key: ValueKey('goes'), dimension: 36) : null,
          ),
        ],
      ),
    );
    await t.pumpWidget(row(true));
    await t.pumpAndSettle();
    await t.pumpWidget(row(false));
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 25));
      expect(t.getCenter(find.byKey(const ValueKey('goes'))).dy, moreOrLessEquals(t.getCenter(find.byKey(const ValueKey('stays'))).dy, epsilon: .1));
    }
  });
}
