import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/features/chat/widgets/chat_sheets.dart';
import 'package:messages/features/chat/widgets/sheets.dart';

import 'support.dart';

void main() {
  test("the scam card's line says only what the reasons say", () {
    List<ScamReason> of(List<String> ids) => [for (final id in ids) ScamReason(id: id)];
    expect(scamLine(of(['number', 'link'])), 'An unknown number sent a link.');
    expect(scamLine(of(['sender', 'link', 'pressure', 'secret'])), 'An unknown sender sent a link, pushes you to act and asks for something secret.');
    expect(scamLine(of(['number'])), '');
  });

  test('Message info says why only where the rule is known', () {
    expect(sortedWhy(msg(1, 'x', rule: 4)), 'Sender is a saved contact');
    expect(sortedWhy(msg(1, 'x', rule: 7, scam: true)), 'Unknown number, looks like a scam');
    expect(sortedWhy(msg(1, 'x', rule: 1)), isNull);
    expect(sortedWhy(msg(1, 'x')), isNull);
  });
}
