import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/data/contact_photo.dart';
import 'package:messages/core/theme/app_theme.dart';
import 'package:messages/shared/widgets/person_avatar.dart';
import 'package:mocktail/mocktail.dart';

class _Api extends Mock implements ThreadApi {}

final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

void main() {
  testWidgets('a contact picture is read through the engine, large only when it is drawn large', (t) async {
    final api = _Api();
    when(() => api.contactPhoto(any(), any())).thenAnswer((_) async => _png);
    await t.runAsync(() async {
      await t.pumpWidget(Image(image: ContactPhoto(api, 'content://a/1/photo', px: 144)));
      await precacheImage(ContactPhoto(api, 'content://a/1/photo', px: 144), t.element(find.byType(Image)));
      await precacheImage(ContactPhoto(api, 'content://a/1/photo', px: 276), t.element(find.byType(Image)));
    });
    await t.pump();
    expect(t.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    verify(() => api.contactPhoto('content://a/1/photo', false)).called(1);
    verify(() => api.contactPhoto('content://a/1/photo', true)).called(1);
  });

  testWidgets('without the picture the initials stay and nothing is thrown', (t) async {
    final api = _Api();
    when(() => api.contactPhoto(any(), any())).thenAnswer((_) async => null);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: PersonAvatar(senderKey: '1', name: 'Amma', photo: ContactPhoto(api, 'content://a/2/photo', px: 144)),
    ));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump();
    expect(find.text('A'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
