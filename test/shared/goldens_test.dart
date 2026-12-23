import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/shared/widgets/msg_extended_fab.dart';

import '../helpers/harness.dart';
import 'samples.dart';

/// Lets an entrance or a scroll finish without waiting on looping loaders.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  for (final MapEntry(:key, :value) in boxSamples.entries) {
    goldenBoth(key, value, before: _settle);
  }

  for (final MapEntry(:key, :value) in pageSamples.entries) {
    goldenScreenBoth(key, value, open: _settle);
  }

  for (final MapEntry(:key, :value) in overlaySamples.entries) {
    goldenScreenBoth(
      key,
      () => Builder(
        builder: (c) => Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.only(top: 40, right: 8),
            child: Builder(
              builder: (a) => IconButton(icon: const Icon(Icons.more_vert), onPressed: () => value(a)),
            ),
          ),
        ),
      ),
      open: (t) async {
        await t.tap(find.byType(IconButton));
        await _settle(t);
      },
      // Let the snackbar's timer run out before the test ends.
      after: key == 'snackbar' ? (t) => t.pump(const Duration(seconds: 8)) : null,
    );
  }

  // The header and the button, at rest and scrolled (boards Home, HomeNormal,
  // HomeScrolled, FabStates).
  goldenScreenBoth('home_tall', () => const HomeSample(), open: _settle);
  goldenScreenBoth('home_normal', () => const HomeSample(tall: false), open: _settle);
  goldenScreenBoth('home_shrunk', () => const HomeSample(), open: (t) async {
    await t.drag(find.byType(CustomScrollView), const Offset(0, -130));
    await _settle(t);
  });
  goldenScreenBoth('home_scrolled', () => const HomeSample(), open: (t) async {
    await t.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await _settle(t);
  });
  for (final p in ['left', 'center']) {
    goldenScreenBoth(
      'fab_$p',
      () => HomeSample(position: p == 'left' ? MsgFabPosition.left : MsgFabPosition.center),
      open: _settle,
    );
  }
}
