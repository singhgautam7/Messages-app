import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/theme/app_theme.dart';
import 'package:messages/features/home/chat_tile.dart';

import 'support.dart';

void main() {
  testWidgets('a code that arrives fades its Copy button in', (t) async {
    Future<void> show(String? code) => t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ChatTile(
            row: row(6, 'VM-BLUKRT-S', 'Your code', at(18, 38), kind: SenderKind.letters, otp: code),
            now: DateTime(2027, 1, 8, 18, 40),
            errorText: (id) => id,
            onCopy: (_) {},
          ),
        ),
      ),
    );
    await show(null);
    await t.pumpAndSettle();
    await show('482913');
    await t.pump(const Duration(milliseconds: 16));
    // The line without the button is still on its way out.
    expect(find.text('Your code'), findsNWidgets(2));
    await t.pumpAndSettle();
    expect(find.text('Your code'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
  });
}
