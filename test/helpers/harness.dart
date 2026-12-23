import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/motion/motion.dart';
import 'package:messages/core/theme/app_theme.dart';

import 'golden_fonts.dart';

/// Phone width of the design boards.
const kBoardWidth = 360.0;

final _boundary = GlobalKey();

/// [child] on a themed page, [width] dp wide, as `MaterialApp` would show it.
/// Motion is [level] (Off by default: no loops, so goldens are stable).
Widget themed(
  Widget child, {
  Brightness brightness = Brightness.light,
  MotionLevel level = MotionLevel.off,
  double textScale = 1,
  double width = kBoardWidth,
  EdgeInsets padding = const EdgeInsets.all(MsgSpace.screenMargin),
  bool boundary = true,
}) {
  final theme =
      brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light();
  Widget body = child;
  if (boundary) {
    body = SingleChildScrollView(
      child: RepaintBoundary(
        key: _boundary,
        child: ColoredBox(
          color: theme.colorScheme.surface,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
  return ProviderScope(
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: MotionScope(level: level, systemOff: false, child: c!),
      ),
      home: Scaffold(
        backgroundColor: theme.colorScheme.surface,
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            height: boundary ? null : double.infinity,
            child: Material(type: MaterialType.transparency, child: body),
          ),
        ),
      ),
    ),
  );
}

/// A 360 dp phone with a 32 dp status bar and a 24 dp gesture bar.
void usePhone(WidgetTester t, {double height = 780}) {
  t.view.physicalSize = Size(kBoardWidth * 2, height * 2);
  t.view.devicePixelRatio = 2;
  t.view.padding = const FakeViewPadding(top: 64, bottom: 48);
  t.view.viewPadding = const FakeViewPadding(top: 64, bottom: 48);
  addTearDown(t.view.reset);
}

/// Light and dark goldens of [build] at 360 dp. Files land in
/// `test/shared/goldens/<name>.light.png` and `.dark.png`.
void goldenBoth(
  String name,
  Widget Function() build, {
  double height = 900,
  MotionLevel level = MotionLevel.off,
  Future<void> Function(WidgetTester)? before,
}) {
  for (final b in Brightness.values) {
    testWidgets('$name ${b.name}', (t) async {
      await loadGoldenFonts();
      t.view.physicalSize = Size(kBoardWidth * 2, height * 2);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(themed(build(), brightness: b, level: level));
      await t.pump(const Duration(milliseconds: 50));
      await before?.call(t);
      await expectLater(find.byKey(_boundary),
          matchesGoldenFile('goldens/$name.${b.name}.png'));
    });
  }
}

/// A full-screen golden (sheets, menus, snackbars): the whole 360 dp view.
void goldenScreenBoth(
  String name,
  Widget Function() build, {
  double height = 780,
  MotionLevel level = MotionLevel.off,
  required Future<void> Function(WidgetTester) open,
  Future<void> Function(WidgetTester)? after,
}) {
  for (final b in Brightness.values) {
    testWidgets('$name ${b.name}', (t) async {
      await loadGoldenFonts();
      usePhone(t, height: height);
      await t.pumpWidget(themed(build(), brightness: b, level: level, boundary: false));
      await open(t);
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/$name.${b.name}.png'));
      await after?.call(t);
    });
  }
}
