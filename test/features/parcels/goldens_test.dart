import 'package:flutter/material.dart' hide Chip;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/channel/parcels.g.dart';
import 'package:messages/features/home/home_page.dart';
import 'package:messages/features/parcels/delivery_stack.dart';
import 'package:messages/features/parcels/parcel_card.dart';
import 'package:messages/features/parcels/parcels_data.dart';
import 'package:mocktail/mocktail.dart';

import '../home/support.dart';

class MockParcelsApi extends Mock implements ParcelsApi {}

ParcelsCard lamp() => ParcelsCard(
  id: 1,
  title: 'Desk lamp',
  subtitle: 'BlueKart by SwiftEx',
  state: ParcelsState.open,
  status: 5,
  statusText: 'Out for delivery',
  statusMs: at(14, 10),
  lastMs: at(14, 10),
  done: 5,
  steps: 6,
  expectedDay: DateTime.utc(2027, 1, 8).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay,
  code: '7314',
  cashMinor: 34900,
  currency: 'INR',
  tracking: 'SW00098811',
  order: 'OD00012398',
  shop: 'BlueKart',
  link: 'https://track.swiftex.example.com/SW00098811',
  senders: 'BlueKart and SwiftEx',
  texts: 4,
  senderCount: 2,
  chatId: 1,
  messageId: 1,
);

ParcelsCard kurta() => ParcelsCard(
  id: 2,
  title: 'Return pickup: Kurta',
  subtitle: 'BlueKart',
  state: ParcelsState.open,
  status: 14,
  statusText: 'Pickup booked',
  statusMs: at(11, 0, 7),
  lastMs: at(11, 0, 7),
  done: 1,
  steps: 3,
  expectedDay: DateTime.utc(2027, 1, 9).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay,
  order: 'OD00012207',
  shop: 'BlueKart',
);

ParcelsCard quiet() => ParcelsCard(
  id: 3,
  title: 'Parcel from Willow Crafts',
  subtitle: 'Willow Crafts',
  state: ParcelsState.asking,
  status: 3,
  statusText: 'Shipped',
  statusMs: at(10, 0, 0),
  lastMs: at(10, 0, 0),
  done: 3,
  steps: 6,
);

ParcelsCard maybe() => ParcelsCard(
  id: 4,
  title: 'Pressure cooker',
  subtitle: 'BlueKart',
  state: ParcelsState.open,
  status: 3,
  statusText: 'Shipped',
  statusMs: at(9, 5),
  lastMs: at(9, 5),
  done: 3,
  steps: 6,
  order: 'OD00012345',
  maybeId: 1,
  maybeText: 'SwiftEx also has a parcel for you, SW00098811.',
);

ParcelsCard closed(int id, String title, String status, int day, {ParcelsState state = ParcelsState.closed}) => ParcelsCard(
  id: id,
  title: title,
  subtitle: 'BlueKart',
  shop: 'BlueKart',
  state: state,
  status: status == 'Cancelled' ? 11 : 7,
  statusText: status,
  statusMs: at(10, 0, day),
  lastMs: at(10, 0, day),
  closedMs: at(10, 0, day),
  done: 6,
  steps: 6,
);

ParcelsCard state(int id, String title, int status, String text, {required int done, String? code, bool food = false}) => ParcelsCard(
  id: id,
  title: title,
  subtitle: 'BlueKart',
  shop: 'BlueKart',
  state: ParcelsState.open,
  status: status,
  statusText: text,
  statusMs: at(10, 0, 0),
  lastMs: at(10, 0, 0),
  done: done,
  steps: 6,
  code: code,
  food: food,
);

MockParcelsApi api(List<ParcelsCard> cards) {
  registerFallbackValue(ParcelsAction.delivered);
  final a = MockParcelsApi();
  when(a.open).thenAnswer((_) async => cards);
  when(() => a.closed(any(), any(), any())).thenAnswer(
    (_) async => [closed(9, 'Bedsheet set', 'Delivered', 2), closed(8, 'Phone case', 'Delivered', -2), closed(7, 'Water bottle', 'Cancelled', -4)],
  );
  when(() => a.details(any())).thenAnswer(
    (_) async => ParcelsDetails(
      card: lamp(),
      timeline: [
        ParcelsStep(statusText: 'Out for delivery', atMs: at(14, 10), body: 'Out for delivery today before 8 PM. Code 7314. Pay Rs.349', sender: 'VM-SWFTEX-S', chatId: 1, messageId: 3),
        ParcelsStep(statusText: 'In transit', atMs: at(6, 20), body: 'Your parcel SW00098811 reached the city hub', sender: 'VM-SWFTEX-S', chatId: 1, messageId: 2),
        ParcelsStep(statusText: 'Shipped', atMs: at(12, 0, 6), body: 'Your Desk lamp has shipped with SwiftEx', sender: 'JD-BLUKRT-S', chatId: 2, messageId: 1),
      ],
    ),
  );
  when(() => a.candidates(any())).thenAnswer((_) async => [kurta()]);
  return a;
}

Future<void> openApp(WidgetTester t, MockParcelsApi a, {String mode = 'light', double scale = 1, double height = 780, String? path, String motion = 'off'}) async {
  await pumpApp(
    t,
    sampleEngine(),
    prefs: {'ui.theme': mode, 'ui.header': 'normal', 'home.openChip': 'delivery', 'home.firstCardSeen': true, 'ui.motion': motion},
    height: height,
    textScale: scale,
    overrides: [parcelsApiProvider.overrideWithValue(a)],
  );
  if (path != null) {
    GoRouter.of(t.element(find.byType(HomePage))).push(path);
  }
  await settle(t);
}

void board(
  String name,
  List<ParcelsCard> Function() cards, {
  String? path,
  double scale = 1,
  double height = 780,
  String motion = 'off',
  Future<void> Function(WidgetTester)? open,
}) {
  for (final mode in ['light', 'dark']) {
    testWidgets('$name $mode', (t) async {
      await openApp(t, api(cards()), mode: mode, path: path, scale: scale, height: height, motion: motion);
      await open?.call(t);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.$mode.png'));
    });
  }
}

void main() {
  // The tracking and order numbers are set in the bundled mono font.
  setUpAll(() => (FontLoader('JetBrainsMono')..addFont(rootBundle.load('assets/fonts/JetBrainsMono-Regular.ttf'))).load());
  List<ParcelsCard> all() => [lamp(), kurta(), maybe(), quiet()];
  board('delivery', all);
  board('delivery_one', () => [lamp()]);
  board('delivery_list', all, height: 1472, open: (t) async {
    await t.tap(find.text('Show all'));
    await settle(t);
  });
  board('delivery_swipe', all, motion: 'expressive', open: (t) async {
    final g = await t.startGesture(t.getCenter(find.byType(DeliveryCard).last));
    await g.moveBy(const Offset(-20, 0));
    await g.moveBy(const Offset(-130, 0));
    await t.pump();
  });
  board('delivery_states', () => [maybe()]);
  board('delivery_statuses', () => [
    state(20, 'Kettle', 6, 'Ready for pickup', done: 5, code: '4821'),
    state(21, 'Notebook', 8, 'Delayed', done: 3),
    state(22, 'Headphones', 9, 'Delivery failed', done: 5),
    state(23, 'Return: Shoes', 12, 'Returning', done: 3),
    state(24, 'Dinner from Curry Corner', 4, 'On the way', done: 2, food: true),
    state(25, 'Charger', 7, 'Delivered', done: 6),
  ], height: 1900, open: (t) async {
    await t.tap(find.text('Show all'));
    await settle(t);
  });
  board('delivery_states_end', () => [
    state(30, 'Blender', 10, 'Held', done: 4),
    state(31, 'Pressure cooker', 11, 'Cancelled', done: 3),
    state(32, 'Desk lamp', 13, 'Returned', done: 5),
    kurta(),
  ], height: 1400, open: (t) async {
    await t.tap(find.text('Show all'));
    await settle(t);
  });
  for (final mode in ['light', 'dark']) {
    testWidgets('delivery_closed_states $mode', (t) async {
      final a = api(all());
      when(() => a.closed(any(), any(), any())).thenAnswer((_) async => [
        closed(9, 'Bedsheet set', 'Delivered', 2),
        closed(8, 'Blender', 'Shipped', -2, state: ParcelsState.history),
        closed(7, 'Water bottle', 'Cancelled', -4),
        closed(6, 'Desk lamp', 'Returned', -6),
      ]);
      await openApp(t, a, mode: mode, path: Routes.closedDeliveries);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/delivery_closed_states.$mode.png'));
    });
  }
  board('delivery_asking', () => [quiet()]);
  board('delivery_menu', all, open: (t) async {
    await t.tap(find.bySemanticsLabel('Card actions').first);
    await settle(t);
  });
  board('delivery_link', all, open: (t) async {
    await t.tap(find.bySemanticsLabel('Card actions').first);
    await settle(t);
    await t.tap(find.text('Open tracking link'));
    await settle(t);
  });
  board('delivery_same', all, open: (t) async {
    await t.tap(find.bySemanticsLabel('Card actions').first);
    await settle(t);
    await t.tap(find.text('Same parcel as…'));
    await settle(t);
  });
  board('delivery_details', all, path: '/deliveries/parcel/1', height: 864);
  board('delivery_closed', all, path: Routes.closedDeliveries);
  board('delivery_large', () => [lamp()], scale: 2);

  testWidgets('Show all spreads from the stack and Stack gathers again', (t) async {
    await openApp(t, api(all()), motion: 'expressive');
    Finder card(int id) => find.byWidgetPredicate((w) => w is DeliveryCard && w.card.id == id);
    double top(int id) => t.getTopLeft(card(id)).dy;
    final stacked = t.getTopLeft(find.byType(DeliveryCard).last).dy;
    await t.tap(find.text('Show all'));
    await t.pump();
    // The first card has not jumped to its place under the header.
    expect(top(1), moreOrLessEquals(stacked, epsilon: 1));
    await t.pump(const Duration(milliseconds: 16));
    final leaving = top(2);
    // The next one is solid, under the first: a travel, not a fade.
    expect(t.widget<Opacity>(find.ancestor(of: card(2), matching: find.byType(Opacity)).first).opacity, 1);
    await settle(t);
    expect(top(2), greaterThan(leaving));
    expect(leaving, lessThan(stacked + 100));
    expect(top(1), greaterThan(stacked));
    await t.tap(find.text('Stack'));
    await settle(t);
    expect(find.text('Show all'), findsOneWidget);
  });

  testWidgets('a swipe past 40% moves to the next card', (t) async {
    await openApp(t, api(all()));
    expect(find.text('1 of 4'), findsOneWidget);
    await t.drag(find.byType(DeliveryStack), const Offset(-60, 0));
    await settle(t);
    expect(find.text('1 of 4'), findsOneWidget);
    await t.drag(find.byType(DeliveryCard).last, const Offset(-250, 0));
    await settle(t);
    expect(find.text('2 of 4'), findsOneWidget);
    await t.drag(find.byType(DeliveryCard).last, const Offset(250, 0));
    await settle(t);
    expect(find.text('1 of 4'), findsOneWidget);
  });

  testWidgets('mark as delivered offers Undo', (t) async {
    final a = api(all());
    when(() => a.act(1, ParcelsAction.delivered)).thenAnswer((_) async => 5);
    when(() => a.undo(5)).thenAnswer((_) async {});
    await openApp(t, a);
    await t.tap(find.bySemanticsLabel('Card actions').first);
    await settle(t);
    await t.tap(find.text('Mark as delivered'));
    await settle(t);
    expect(find.text('Desk lamp marked as delivered'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await settle(t);
    verify(() => a.undo(5)).called(1);
    await drainSnack(t);
  });

  testWidgets('Same parcel as: nothing joins until Link them', (t) async {
    final a = api(all());
    when(() => a.same(1, 2)).thenAnswer((_) async => 0);
    await openApp(t, a);
    await t.tap(find.bySemanticsLabel('Card actions').first);
    await settle(t);
    await t.tap(find.text('Same parcel as…'));
    await settle(t);
    await t.tap(find.text('Return pickup: Kurta').last);
    await settle(t);
    verifyNever(() => a.same(1, 2));
    await t.tap(find.text('Link them'));
    await settle(t);
    verify(() => a.same(1, 2)).called(1);
  });

  test('expected and status times', () {
    final c = lamp();
    expect(expectedLine(c, now: now, h24: false), 'Arrives today');
    expect(expectedLine(kurta(), now: now, h24: false), 'Tomorrow, Sat 9 Jan');
    expect(statusTime(at(19, 42, 7), now: now, h24: false), 'yesterday, 7:42 PM');
    expect(cashText(34900, 'INR'), '₹349');
  });

  group('motion', () {
    late List<ParcelsCard> cards;
    late FakeEngine engine;

    Future<void> open(WidgetTester t, List<ParcelsCard> start, String motion) async {
      cards = start;
      final a = api(start);
      when(a.open).thenAnswer((_) async => cards);
      engine = sampleEngine();
      await pumpApp(
        t,
        engine,
        prefs: {'home.openChip': 'delivery', 'ui.header': 'normal', 'ui.motion': motion},
        overrides: [parcelsApiProvider.overrideWithValue(a)],
      );
    }

    Future<void> change(WidgetTester t, List<ParcelsCard> next, [int ms = 60]) async {
      cards = next;
      engine.emit(DataEvent(what: 'parcels'));
      await t.pump();
      await t.pump();
      // The tickers' first tick.
      await t.pump(const Duration(milliseconds: 1));
      await t.pump(Duration(milliseconds: ms));
    }

    Finder truck() => find.descendant(of: find.byType(StepLine), matching: find.byIcon(Icons.local_shipping_rounded));
    Finder card(int id) => find.byWidgetPredicate((w) => w is DeliveryCard && w.card.id == id);
    ParcelsCard moved() => lamp()
      ..done = 6
      ..statusText = 'Nearly there';

    testWidgets('a step forward is travelled and the status cross-fades', (t) async {
      await open(t, [lamp()..done = 2], 'expressive');
      final from = t.getCenter(truck()).dx;
      await change(t, [moved()]);
      final half = t.getCenter(truck()).dx;
      expect(find.text('Out for delivery'), findsOneWidget);
      expect(find.text('Nearly there'), findsOneWidget);
      await settle(t, 20);
      expect(half, inExclusiveRange(from + 5, t.getCenter(truck()).dx - 5));
      expect(find.text('Out for delivery'), findsNothing);
      expect(t.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('Mark as delivered fills the line, lands the check and lets the card go', (t) async {
      await open(t, [lamp(), kurta()], 'expressive');
      final a = ProviderScope.containerOf(t.element(find.byType(HomePage))).read(parcelsApiProvider) as MockParcelsApi;
      when(() => a.act(1, ParcelsAction.delivered)).thenAnswer((_) async {
        cards = [kurta()];
        return 5;
      });
      await t.tap(find.bySemanticsLabel('Card actions').first);
      await settle(t);
      await t.tap(find.text('Mark as delivered'));
      await settle(t, 9);
      expect(find.descendant(of: card(1), matching: find.byIcon(Icons.check_rounded)), findsOneWidget);
      await settle(t, 20);
      expect(card(1), findsNothing);
      expect(card(2), findsOneWidget);
      await drainSnack(t);
    });

    testWidgets('a card that goes from the spread list shrinks away', (t) async {
      await open(t, [lamp(), kurta()], 'expressive');
      await t.tap(find.text('Show all'));
      await settle(t, 20);
      final full = t.getTopLeft(find.text('Stack')).dy;
      final below = t.getTopLeft(find.text('Closed deliveries')).dy;
      await change(t, [lamp(), kurta(), maybe()], 40);
      expect(t.getTopLeft(find.text('Closed deliveries')).dy, lessThan(below + t.getSize(card(4)).height));
      await settle(t, 20);
      final three = t.getTopLeft(find.text('Closed deliveries')).dy;
      await change(t, [lamp(), kurta()]);
      expect(card(4), findsOneWidget);
      await settle(t, 20);
      expect(card(4), findsNothing);
      expect(three, greaterThan(t.getTopLeft(find.text('Closed deliveries')).dy));
      expect(t.getTopLeft(find.text('Stack')).dy, full);
    });

    testWidgets('the last card to leave fades, not vanishes', (t) async {
      await open(t, [kurta()], 'expressive');
      await change(t, [], 20);
      expect(card(2), findsOneWidget);
      await settle(t, 20);
      expect(card(2), findsNothing);
    });

    testWidgets('a card that arrives on the stack rises into place', (t) async {
      await open(t, [kurta()], 'expressive');
      await change(t, [lamp(), kurta()]);
      double shown() => t.widget<Opacity>(find.ancestor(of: card(1), matching: find.byType(Opacity)).first).opacity;
      expect(shown(), lessThan(1));
      await settle(t, 20);
      expect(shown(), 1);
    });

    testWidgets('Off: a step and a new status are there on the next frame', (t) async {
      await open(t, [lamp()..done = 2], 'off');
      await change(t, [moved()], 1);
      final at = t.getCenter(truck()).dx;
      expect(find.text('Out for delivery'), findsNothing);
      await settle(t);
      expect(t.getCenter(truck()).dx, at);
    });
  });
}
