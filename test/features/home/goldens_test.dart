import 'dart:async';

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/features/home/chat_tile.dart';
import 'package:messages/features/home/chip_bar.dart' show chipLabels;
import 'package:messages/features/home/home_states.dart';
import 'package:messages/shared/widgets/msg_extended_fab.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/golden_fonts.dart';
import '../../helpers/harness.dart';
import 'support.dart';

/// Light and dark of the whole app after [open].
void board(
  String name, {
  FakeEngine Function()? engine,
  Map<String, Object> prefs = const {},
  double width = 360,
  double height = 780,
  double textScale = 1,
  bool settled = true,
  Future<void> Function(WidgetTester)? open,
  Future<void> Function(WidgetTester)? after,
  List<String> modes = const ['light', 'dark'],
}) {
  for (final mode in modes) {
    testWidgets('$name $mode', (t) async {
      await pumpApp(
        t,
        (engine ?? sampleEngine)(),
        prefs: {...prefs, 'ui.theme': mode == 'light' ? 'light' : 'dark', if (mode == 'black') 'ui.black': true},
        width: width,
        height: height,
        textScale: textScale,
        settled: settled,
      );
      await open?.call(t);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.$mode.png'));
      await after?.call(t);
    });
  }
}

Future<void> tapChip(WidgetTester t, String label) async {
  final chip = find.bySemanticsLabel(RegExp('^$label'));
  await t.ensureVisible(chip.first);
  await settle(t, 2);
  await t.tap(chip.first);
  await settle(t);
}

Future<void> select(WidgetTester t) async {
  await t.longPress(find.text('Meera'));
  await settle(t);
  await t.tap(find.text('Ravi Kumar'));
  await settle(t, 30); // The ripples fade out.
}

void main() {
  const tall = {'ui.header': 'tall'};
  board('home', prefs: tall);
  board('home_shrunk', prefs: tall, open: (t) async {
    await t.drag(find.byType(CustomScrollView), const Offset(0, -240));
    await settle(t);
  });
  board('home_select_tall', prefs: tall, open: select);
  // Enough rows to scroll.
  board('home_scrolled', engine: () => sampleEngine(rows: {
    Chip.personal: [...sample[Chip.personal]!, ...sample[Chip.all]!.skip(3), ...sample[Chip.others]!],
  }), prefs: tall, open: (t) async {
    await t.drag(find.byType(CustomScrollView), const Offset(0, -420));
    await settle(t);
  });
  board('home_normal', prefs: {'ui.header': 'normal'});
  board('home_bin', prefs: {'ui.header': 'normal'}, engine: () {
    final e = sampleEngine();
    when(() => e.chats.binPage(any(), any())).thenAnswer(
      (_) async => BinPage(
        rows: [
          for (final (i, r) in [shop, amma, bank].indexed)
            BinRow(
              binId: r.chatId,
              title: r.title,
              kind: r.kind,
              colorSeed: r.colorSeed,
              isContact: r.isContact,
              text: r.preview,
              otp: false,
              timeMs: r.timeMs,
              daysLeft: 30 - i * 12,
            ),
        ],
        total: 3,
      ),
    );
    return e;
  }, open: (t) async {
    await pickTab(t, 'Recycle bin');
    await settle(t);
  });
  board('home_all', prefs: {'home.openChip': 'all', 'ui.header': 'normal'});
  board('chip_otp', prefs: {'home.openChip': 'otp', 'ui.header': 'normal'});
  board('chip_promo', prefs: {'home.openChip': 'promotional', 'ui.header': 'normal'});
  board('chip_gov', prefs: {'home.openChip': 'government', 'ui.header': 'normal'});
  board('chip_bills', engine: () => sampleEngine(bills: true), prefs: {'home.openChip': 'bills', 'ui.header': 'normal'});
  board('chip_others', prefs: {'home.openChip': 'others', 'ui.header': 'normal'});
  board('home_unread', prefs: {'ui.header': 'normal'}, open: (t) async {
    await t.tap(find.text('Unread only'));
    await settle(t);
  });
  board(
    'home_loading',
    prefs: {'ui.header': 'normal'},
    engine: () {
      final e = sampleEngine();
      when(() => e.chats.page(any(), any(), any(), any())).thenAnswer((_) => Completer<ChatPage>().future);
      return e;
    },
  );
  board('home_compact', prefs: {'ui.header': 'normal', 'ui.density': 'compact'});
  board(
    'home_sorting',
    prefs: {'ui.header': 'normal'},
    engine: () => sampleEngine()
      ..status.importDone = 12000
      ..status.importTotal = 20000,
  );
  board('home_black', modes: ['black']);
  board('large_home', prefs: {'ui.header': 'normal'}, textScale: 2);
  board('large_home_320', prefs: {'ui.header': 'normal'}, textScale: 2, width: 320, modes: ['light']);
  board('chip_sheet', prefs: {'ui.header': 'normal'}, open: (t) async {
    await t.tap(find.bySemanticsLabel(RegExp('^All categories')));
    await settle(t);
  });
  board('home_swipe', prefs: {'ui.header': 'normal'}, open: (t) async {
    // Two fingers: the board shows both directions at once.
    final right = await t.startGesture(t.getCenter(find.text('Meera')));
    await right.moveBy(const Offset(20, 0));
    await right.moveBy(const Offset(128, 0));
    final left = await t.startGesture(t.getCenter(find.text('Amma')));
    await left.moveBy(const Offset(-20, 0));
    await left.moveBy(const Offset(-100, 0));
    await t.pump();
  });
  board('home_undo', prefs: {'ui.header': 'normal'}, engine: () {
    final data = [...sample[Chip.personal]!];
    final e = sampleEngine(rows: {Chip.personal: data});
    when(() => e.chats.setArchived(any(), any())).thenAnswer((_) async {
      data.remove(amma);
      return FakeEngine.ok;
    });
    return e;
  }, open: (t) async {
    await t.drag(find.text('Amma'), const Offset(-250, 0));
    await settle(t);
  }, after: drainSnack);
  board('home_select', prefs: {'ui.header': 'normal'}, open: select);
  board('home_select_small', prefs: {'ui.header': 'normal'}, width: 320, height: 640, open: select);
  board('home_select_menu', prefs: {'ui.header': 'normal'}, open: (t) async {
    await select(t);
    await t.tap(find.bySemanticsLabel('More'));
    await settle(t);
  });
  board('timings', engine: () {
    final e = sampleEngine();
    when(e.system.timings).thenAnswer((_) async => [
      Timing(name: 'start', lastMs: 512, medianMs: 498, count: 12),
      Timing(name: 'chip', lastMs: 41, medianMs: 38, count: 30),
    ]);
    return e;
  }, open: (t) async {
    await t.longPress(find.text('Messages'));
    await settle(t);
  });

  for (final b in Brightness.values) {
    Future<void> sheet(WidgetTester t, String name, Size size, Widget child) async {
      await loadGoldenFonts();
      t.view.physicalSize = size * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(themed(child, brightness: b, width: size.width, padding: const EdgeInsets.all(12), boundary: false));
      await settle(t);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.${b.name}.png'));
    }

    testWidgets('row_states ${b.name}', (t) async {
      final states = <(String, ChatRow)>[
        ('Read', amma),
        ('Unread', ravi),
        ('Draft', trek),
        ('Pinned', row(1, 'Meera', meera.preview, meera.timeMs, color: 0, isContact: true, pinned: true)),
        ('Muted', row(7, 'VM-SHOPZY-P', shop.preview, shop.timeMs, kind: SenderKind.letters, muted: true)),
        ('Failed message', row(3, 'Amma', 'x', at(16, 15), color: 1, isContact: true, sims: [2], errorId: 'E-24')),
        ('Scheduled', row(1, 'Meera', meera.preview, meera.timeMs, isContact: true, scheduledMs: at(9, 0, 9))),
        ('SIM 1 and SIM 2', gate),
        ('OTP with Copy', otp),
        ('Suspicious sender', scam),
        ('Unsaved number', gate),
        ('Group', row(5, 'Weekend trek', 'I will drive', at(13, 5),
            kind: SenderKind.group, color: 4, sender: 'Ravi Kumar')),
        ('Bank sender', bank),
        ('Contact with photo', row(17, 'Asha Verma', 'Rent received, thank you', at(9, 0, 7),
            color: 4, isContact: true, photo: 'content://photo/1')),
        ('Contact with initials', row(17, 'Asha Verma', 'Rent received, thank you', at(9, 0, 7), color: 4, isContact: true)),
      ];
      Widget cell((String, ChatRow) s) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text(s.$1)),
          ChatTile(row: s.$2, now: now, errorText: (_) => 'Not sent. No signal.', onTap: () {}, onCopy: (_) {}),
        ],
      );
      await sheet(t, 'row_states', const Size(800, 848), Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [for (final s in states) SizedBox(width: 380, child: cell(s))],
      ));
    });

    testWidgets('empty_states ${b.name}', (t) async {
      await sheet(t, 'empty_states', const Size(1240, 990), Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          for (final c in chipLabels.keys)
            SizedBox(width: 290, height: 310, child: HomeEmpty(chip: c, unreadOnly: false)),
        ],
      ));
    });

    testWidgets('fab_states ${b.name}', (t) async {
      await sheet(t, 'fab_states', const Size(736, 320), Column(
        spacing: 24,
        children: [
          for (final p in MsgFabPosition.values)
            Row(
              spacing: 24,
              children: [
                for (final collapsed in [false, true])
                  Expanded(
                    child: MediaQuery(
                      data: const MediaQueryData(size: Size(330, 80)),
                      child: SizedBox(
                        height: 56,
                        child: MsgExtendedFab(
                          icon: Icons.edit_square,
                          label: 'New message',
                          position: p,
                          collapsed: collapsed,
                          onPressed: () {},
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ));
    });
  }
}
