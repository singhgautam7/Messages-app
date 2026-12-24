import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/motion/motion.dart';
import 'package:messages/core/theme/app_theme.dart';
import 'package:messages/shared/widgets/msg_app_bar.dart';
import 'package:messages/shared/widgets/msg_chips.dart';
import 'package:messages/shared/widgets/msg_extended_fab.dart';
import 'package:messages/shared/widgets/msg_menu.dart';
import 'package:messages/shared/widgets/msg_search_pill.dart';
import 'package:messages/shared/widgets/password_focus.dart';
import 'package:messages/shared/widgets/person_avatar.dart';
import 'package:messages/shared/widgets/timed_snackbar.dart';

import '../helpers/golden_fonts.dart';
import '../helpers/harness.dart';
import 'samples.dart';

const _status = 32.0;

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 30; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<ScrollController> _home(
  WidgetTester t, {
  MotionLevel level = MotionLevel.expressive,
  bool tall = true,
  FloatingHeaderMode? mode,
  double textScale = 1,
}) async {
  usePhone(t);
  final scroll = ScrollController();
  addTearDown(scroll.dispose);
  await t.pumpWidget(themed(HomeSample(controller: scroll, tall: tall, mode: mode),
      level: level, textScale: textScale, boundary: false));
  await _settle(t);
  return scroll;
}

Rect _title(WidgetTester t) => t.getRect(find.text('Messages'));
Rect _search(WidgetTester t) => t.getRect(find.bySemanticsLabel('Search'));
Size _fab(WidgetTester t) => t.getSize(
    find.ancestor(of: find.byIcon(Icons.edit_square), matching: find.byType(Material)).first);

/// The list starts right under the header at rest.
double _firstRowTop(WidgetTester t) => t.getTopLeft(find.byType(PersonAvatar).first).dy;

void main() {
  // Real glyph widths: the test font makes every letter a square.
  setUpAll(loadGoldenFonts);

  for (final tall in [true, false]) {
    for (final level in MotionLevel.values) {
      testWidgets('header round trip returns exactly to rest (tall $tall, ${level.name})', (t) async {
        final scroll = await _home(t, level: level, tall: tall);
        final title = _title(t), search = _search(t), row = _firstRowTop(t);
        expect(row, greaterThan(_status + (tall ? 184 : 74)));
        expect(find.bySemanticsLabel('Search').hitTestable(), findsOneWidget);

        scroll.jumpTo(600);
        await _settle(t);
        expect(_search(t).center.dy, _status + 8 + 28, reason: 'centred in the pill');
        expect(find.bySemanticsLabel('Search').hitTestable(), findsOneWidget);

        scroll.jumpTo(0);
        await _settle(t);
        expect(_title(t), title);
        expect(_search(t), search);
        expect(_firstRowTop(t), row);
      });
    }
  }

  testWidgets('tall header shrinks with the finger, then 32 more makes the pill', (t) async {
    final scroll = await _home(t);
    final rest = _search(t).center.dy;
    expect(rest, _status + 184 - 14 - 24);

    scroll.jumpTo(60);
    await t.pump();
    expect(_search(t).center.dy, closeTo(rest - 60, 1.5));

    scroll.jumpTo(110 + 31);
    await _settle(t);
    expect(_search(t).center.dy, _status + 74 - 12 - 24);

    scroll.jumpTo(110 + 32);
    await _settle(t);
    // Pill: 8 under the status bar, 56 high.
    expect(_search(t).center.dy, _status + 8 + 28);

    // Stays a pill until 8 from the top.
    scroll.jumpTo(9);
    await _settle(t);
    expect(_search(t).center.dy, _status + 8 + 28);
    scroll.jumpTo(8);
    await _settle(t);
    expect(_search(t).center.dy, closeTo(rest - 8, 1));
  });

  testWidgets('floating header: when scrolling up, when scrolling stops, off', (t) async {
    var scroll = await _home(t, mode: FloatingHeaderMode.scrollUp);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await _settle(t);
    expect(find.bySemanticsLabel('Search').hitTestable(), findsNothing);
    await t.drag(find.byType(CustomScrollView), const Offset(0, 100));
    await _settle(t);
    expect(find.bySemanticsLabel('Search').hitTestable(), findsOneWidget);

    scroll = await _home(t, mode: FloatingHeaderMode.scrollStop);
    scroll.jumpTo(600);
    await t.pump(const Duration(seconds: 1));
    await _settle(t);
    expect(find.bySemanticsLabel('Search').hitTestable(), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    scroll = await _home(t, mode: FloatingHeaderMode.off);
    scroll.jumpTo(600);
    await t.pump();
    expect(_search(t).bottom, lessThan(_status));
    scroll.jumpTo(0);
    await t.pump();
    expect(_search(t).center.dy, _status + 184 - 14 - 24);
  });

  testWidgets('button folds to its icon on the way down and unfolds on the way up', (t) async {
    await _home(t);
    final open = _fab(t);
    expect(open.height, 56);
    expect(open.width, greaterThan(150));
    await t.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await _settle(t);
    expect(_fab(t).width, closeTo(56, 0.5));
    expect(find.bySemanticsLabel('New message').hitTestable(), findsOneWidget);
    await t.drag(find.byType(CustomScrollView), const Offset(0, 80));
    await _settle(t);
    expect(_fab(t), open);
  });

  testWidgets('button at Subtle: the label fades, the width jumps', (t) async {
    await _home(t, level: MotionLevel.subtle);
    final open = _fab(t).width;
    await t.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await t.pump(const Duration(milliseconds: 60));
    expect(_fab(t).width, open);
    await _settle(t);
    expect(_fab(t).width, closeTo(56, 0.5));
    await t.drag(find.byType(CustomScrollView), const Offset(0, 80));
    await t.pump();
    expect(_fab(t).width, open);
  });

  testWidgets('folding belongs to its page', (t) async {
    usePhone(t);
    Widget page(String label) => Expanded(
          child: MsgFabScroll(
            child: Scaffold(
              floatingActionButton: MsgExtendedFab(icon: Icons.add, label: label, onPressed: () {}),
              floatingActionButtonLocation: msgFabLocation,
              body: ListView(key: Key(label), children: [const SizedBox(height: 2000, width: 10)]),
            ),
          ),
        );
    await t.pumpWidget(themed(Column(children: [page('One'), page('Two')]), boundary: false));
    double width(String l) =>
        t.getSize(find.ancestor(of: find.text(l), matching: find.byType(Material)).first).width;
    final two = width('Two');
    await t.drag(find.byKey(const Key('One')), const Offset(0, -100));
    await _settle(t);
    expect(width('One'), closeTo(56, 0.5));
    expect(width('Two'), two);
  });

  testWidgets('snackbar sits at the top and Undo works once', (t) async {
    usePhone(t);
    var undone = 0;
    await t.pumpWidget(themed(
      Builder(
        builder: (c) => TextButton(
          onPressed: () => showMsgSnackBar(c, 'Archived', actionLabel: 'Undo', onAction: () => undone++),
          child: const Text('go'),
        ),
      ),
      level: MotionLevel.expressive,
      boundary: false,
    ));
    await t.tap(find.text('go'));
    await _settle(t);
    final top = t.getRect(find.ancestor(of: find.text('Undo'), matching: find.byType(Material)).at(1)).top;
    expect(top, _status + 8);
    await t.tap(find.text('Undo'));
    await _settle(t);
    expect(undone, 1);
    expect(find.text('Archived'), findsNothing);
  });

  testWidgets('a held snackbar keeps its time', (t) async {
    usePhone(t);
    await t.pumpWidget(themed(
      Builder(builder: (c) => TextButton(onPressed: () => showMsgSnackBar(c, 'Archived'), child: const Text('go'))),
      boundary: false,
    ));
    await t.tap(find.text('go'));
    for (var i = 0; i < 4; i++) {
      await _settle(t);
    }
    final hold = await t.startGesture(t.getCenter(find.text('Archived')));
    await hold.moveBy(const Offset(30, 0));
    await t.pump(const Duration(seconds: 5));
    expect(find.text('Archived'), findsOneWidget);
    await hold.up();
    await t.pump(const Duration(seconds: 3));
    await _settle(t);
    expect(find.text('Archived'), findsNothing);
  });

  testWidgets('menu opens as one panel and returns the choice', (t) async {
    usePhone(t);
    int? picked;
    await t.pumpWidget(themed(
      Builder(
        builder: (c) => TextButton(
          onPressed: () async => picked = await showMsgMenu<int>(context: c, entries: [
            for (var i = 0; i < 30; i++) MsgMenuEntry(value: i, label: 'Row $i', icon: Icons.sms_rounded),
          ]),
          child: const Text('go'),
        ),
      ),
      level: MotionLevel.expressive,
      boundary: false,
    ));
    await t.tap(find.text('go'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 75));
    final panel = find.byKey(const ValueKey('msg-menu'));
    expect(panel, findsOneWidget);
    expect(find.byType(PopupMenuItem<int>), findsNothing);
    // One fade for the group and one for what is behind it, none per row.
    expect(find.descendant(of: panel, matching: find.byType(FadeTransition)), findsNWidgets(2));
    await _settle(t);
    final r = t.getRect(panel);
    expect(r.top, greaterThanOrEqualTo(_status));
    expect(r.bottom, lessThanOrEqualTo(780 - 24));
    expect(r.width, inInclusiveRange(200, 320));
    await t.scrollUntilVisible(find.text('Row 29'), 200,
        scrollable: find.descendant(of: panel, matching: find.byType(Scrollable)));
    await t.tap(find.text('Row 29'));
    await _settle(t);
    expect(picked, 29);
  });

  testWidgets('menu grows out of its button, and closing it does not bring the keyboard back', (t) async {
    usePhone(t);
    await t.pumpWidget(themed(
      Column(children: [
        const TextField(autofocus: true),
        Align(
          alignment: Alignment.topRight,
          child: Builder(
            builder: (c) => TextButton(
              onPressed: () => showMsgMenu<int>(context: c, entries: [
                for (var i = 0; i < 4; i++) MsgMenuEntry(value: i, label: 'Row $i'),
              ]),
              child: const Text('go'),
            ),
          ),
        ),
      ]),
      level: MotionLevel.expressive,
      boundary: false,
    ));
    t.view.viewInsets = const FakeViewPadding(bottom: 1200);
    await t.pump();
    expect(t.testTextInput.isVisible, isTrue);
    await t.tap(find.text('go'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    final panel = find.byKey(const ValueKey('msg-menu'));
    final early = t.getRect(find.text('Row 0'));
    await _settle(t);
    final full = t.getRect(panel);
    final row = t.getRect(find.text('Row 0'));
    expect(full.top, greaterThanOrEqualTo(t.getRect(find.text('go')).bottom), reason: 'it stays below its button');
    t.view.viewInsets = FakeViewPadding.zero;
    await t.pump();
    expect(t.getRect(panel), full, reason: 'the keyboard leaving does not move it');
    expect(early.width, lessThan(row.width), reason: 'the group grows');
    expect(full.right, 360 - 8, reason: 'lined up with its button, inside the margin');
    await t.tapAt(const Offset(10, 700));
    await _settle(t);
    expect(panel, findsNothing);
    expect(t.testTextInput.isVisible, isFalse);
  });

  testWidgets('destructive rows are a red group of their own, after the others, and dividers start groups', (t) async {
    usePhone(t);
    await t.pumpWidget(themed(
      Builder(
        builder: (c) => TextButton(
          onPressed: () => showMsgMenu<int>(context: c, entries: const [
            MsgMenuEntry(value: 0, label: 'Open'),
            MsgMenuEntry.divider(),
            MsgMenuEntry(value: 1, label: 'Copy'),
            MsgMenuEntry(value: 2, label: 'Delete', destructive: true),
          ]),
          child: const Text('go'),
        ),
      ),
      level: MotionLevel.off,
      boundary: false,
    ));
    await t.tap(find.text('go'));
    await _settle(t);
    Material group(String row) => t.widget<Material>(find.ancestor(of: find.text(row), matching: find.byWidgetPredicate((w) => w is Material && w.borderRadius != null && w.color != null)).first);
    final cs = Theme.of(t.element(find.text('Open'))).colorScheme;
    expect(group('Open').color, cs.surfaceContainerLow);
    expect(group('Copy').color, cs.surfaceContainerLow);
    expect(group('Delete').color, Color.alphaBlend(cs.error.withValues(alpha: 0.1), cs.surfaceContainerLow));
    double bottom(String a) => t.getRect(find.ancestor(of: find.text(a), matching: find.byWidgetPredicate((w) => w is Material && w.borderRadius != null && w.color != null)).first).bottom;
    double top(String a) => t.getRect(find.ancestor(of: find.text(a), matching: find.byWidgetPredicate((w) => w is Material && w.borderRadius != null && w.color != null)).first).top;
    expect(top('Copy') - bottom('Open'), 3);
    expect(top('Delete') - bottom('Copy'), 3);
    expect((group('Open').borderRadius! as BorderRadius).topLeft.x, 24);
    expect((group('Open').borderRadius! as BorderRadius).bottomLeft.x, 8);
    expect((group('Delete').borderRadius! as BorderRadius).bottomLeft.x, 24);
  });

  testWidgets('search pill takes the tap anywhere in it; chips are 48 to touch', (t) async {
    usePhone(t);
    var chipTaps = 0;
    await t.pumpWidget(themed(
      Column(children: [
        MsgSearchPill(controller: TextEditingController(), hint: 'Search', onChanged: (_) {}, autofocus: false),
        MsgChip(label: 'All', onTap: () => chipTaps++),
      ]),
      boundary: false,
    ));
    final field = t.getRect(find.byType(TextField));
    expect(field.height, 48);
    await t.tapAt(field.topCenter + const Offset(0, 3));
    await t.pump();
    expect(t.testTextInput.isVisible, isTrue);
    final chip = t.getRect(find.byType(MsgChip));
    expect(chip.height, 48);
    await t.tapAt(chip.topCenter + const Offset(0, 2));
    await t.tapAt(chip.center);
    expect(chipTaps, 2);
  });

  test('avatar colour is stable and initials skip numbers', () {
    expect(avatarIndex('VM-SHOPZY'), avatarIndex('VM-SHOPZY'));
    expect({for (var i = 0; i < 40; i++) avatarIndex('+9198000000$i')}, hasLength(MsgTokens.avatarCount));
    expect(avatarInitials('Ravi Kumar'), 'RK');
    expect(avatarInitials(' amma '), 'A');
    expect(avatarInitials('+91 98000 00004'), '');
    expect(avatarInitials(''), '');
  });

  group('largest font on 360 dp', () {
    for (final MapEntry(:key, :value) in boxSamples.entries) {
      testWidgets(key, (t) async {
        usePhone(t);
        await t.pumpWidget(themed(value(), textScale: 2));
        await t.pump(const Duration(milliseconds: 500));
        expect(t.takeException(), isNull);
      });
    }
    for (final MapEntry(:key, :value) in pageSamples.entries) {
      testWidgets(key, (t) async {
        usePhone(t);
        await t.pumpWidget(themed(value(), textScale: 2, boundary: false));
        await _settle(t);
        expect(t.takeException(), isNull);
      });
    }
    for (final MapEntry(:key, :value) in overlaySamples.entries) {
      testWidgets(key, (t) async {
        usePhone(t);
        await t.pumpWidget(themed(
          Builder(builder: (c) => TextButton(onPressed: () => value(c), child: const Text('go'))),
          textScale: 2,
          boundary: false,
        ));
        await t.tap(find.text('go'));
        await _settle(t);
        expect(t.takeException(), isNull);
        await t.pump(const Duration(seconds: 8));
      });
    }
    for (final tall in [true, false]) {
      testWidgets('header and button, tall $tall', (t) async {
        final scroll = await _home(t, tall: tall, textScale: 2);
        expect(t.takeException(), isNull);
        scroll.jumpTo(600);
        await _settle(t);
        expect(t.takeException(), isNull);
      });
    }
  });

  testWidgets('a password field asks for the keyboard to close once more after it is left, unless another field took it', (t) async {
    final first = FocusNode(), other = FocusNode();
    addTearDown(first.dispose);
    addTearDown(other.dispose);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          PasswordFocus(child: TextField(focusNode: first, obscureText: true)),
          TextField(focusNode: other),
        ]),
      ),
    ));
    int hides() => t.testTextInput.log.where((c) => c.method == 'TextInput.hide').length;
    first.requestFocus();
    await t.pump();
    other.requestFocus();
    await t.pump();
    await t.pump(PasswordFocus.settle);
    expect(hides(), 0);
    first.requestFocus();
    await t.pump();
    first.unfocus();
    await t.pump();
    final atOnce = hides();
    await t.pump(PasswordFocus.settle);
    expect(hides(), atOnce + 1);
  });
}
