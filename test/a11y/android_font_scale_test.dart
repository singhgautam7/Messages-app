import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/features/home/chat_tile.dart';
import 'package:messages/shared/widgets/msg_search_pill.dart';

/// Android 14 and later at "200%": small text doubles, large text hardly grows (FontScaleConverterFactory).
class _Android14 extends TextScaler {
  const _Android14();
  static const _from = [8.0, 10.0, 12.0, 14.0, 18.0, 20.0, 24.0, 30.0, 100.0];
  static const _to = [16.0, 20.0, 24.0, 26.0, 30.0, 34.0, 36.0, 38.0, 100.0];

  @override
  double scale(double size) {
    if (size <= 8) return size * 2;
    final i = _from.indexWhere((f) => f >= size);
    return _to[i - 1] + (_to[i] - _to[i - 1]) * (size - _from[i - 1]) / (_from[i] - _from[i - 1]);
  }

  @override
  double get textScaleFactor => 2;
}

void main() {
  Future<void> pump(WidgetTester t, Widget child) => t.pumpWidget(MaterialApp(
    home: MediaQuery(data: const MediaQueryData(textScaler: _Android14()), child: Scaffold(body: Center(child: child))),
  ));

  testWidgets('the largest font of Android 14 counts as large', (t) async {
    late bool large;
    await pump(t, Builder(builder: (c) { large = largeText(c); return const SizedBox(); }));
    expect(large, isTrue);
  });

  testWidgets('the search field stays inside its pill', (t) async {
    await pump(t, MsgSearchPill(controller: TextEditingController(text: 'Rent'), hint: 'Search', onChanged: (_) {}, interceptBack: false));
    final pill = t.getRect(find.byType(MsgSearchPill)), text = t.getRect(find.byType(EditableText));
    expect(text.top, greaterThanOrEqualTo(pill.top));
    expect(text.bottom, lessThanOrEqualTo(pill.bottom));
  });
}
