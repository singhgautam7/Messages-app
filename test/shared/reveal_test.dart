import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/motion/motion.dart';

void main() {
  testWidgets('a part grows in, swaps and shrinks away, and is gone at the end', (t) async {
    Widget? child;
    late StateSetter set;
    await t.pumpWidget(MaterialApp(
      home: Column(children: [
        StatefulBuilder(builder: (_, s) { set = s; return MsgReveal(child: child); }),
        const Text('below'),
      ]),
    ));
    double y() => t.getTopLeft(find.text('below')).dy;
    expect(y(), 0);
    set(() => child = const SizedBox(key: ValueKey(1), height: 100, child: Text('one')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(y(), allOf(greaterThan(0), lessThan(100)));
    await t.pumpAndSettle();
    expect(y(), 100);
    set(() => child = const SizedBox(key: ValueKey(2), height: 40, child: Text('two')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 30));
    expect(find.text('one'), findsOneWidget);
    await t.pumpAndSettle();
    expect((y(), find.text('one').evaluate().length), (40, 0));
    set(() => child = null);
    await t.pumpAndSettle();
    expect((y(), find.text('two').evaluate().length), (0, 0));
  });
}
