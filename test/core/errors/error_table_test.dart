import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/errors/error_table.dart';

final _all = [for (var n = 1; n <= errorCount; n++) errorFor(errorId(n))];

void main() {
  test('every id from E-01 to E-62 is there', () {
    expect(errorCount, 62);
    expect(_all.map((e) => e.id), [for (var n = 1; n <= 62; n++) 'E-${n.toString().padLeft(2, '0')}']);
  });

  test('each has words, except E-62 which shows nothing', () {
    for (final e in _all) {
      expect(e.message.isEmpty, e.id == 'E-62', reason: e.id);
    }
  });

  test('no em dash', () {
    for (final e in _all) {
      expect('${e.message}${e.button}', isNot(contains('\u2014')), reason: e.id);
    }
  });

  test('args replace the example words, in order', () {
    expect(errorFor('E-17', ['SIM 1']).message, "This chat is set to use SIM 1, which isn't available.");
    expect(errorFor('E-57', ['12', '20']).message, 'Restored 12 of 20.');
    expect(errorFor('E-39', ["Couldn't download."]).message, "Couldn't download.");
    expect(errorFor('E-11').message, 'OTP notifications are off.');
  });

  test('an unknown id reads as "Not sent."', () {
    for (final id in [null, 'E-99', 'x']) {
      expect(errorFor(id).message, 'Not sent.');
    }
  });

  final file = File('../messages-study/specs/07_error_catalogue.md');
  test('words are the catalogue\'s, in its order', () {
    // The new boards call it Restore (D48).
    final text = file.readAsStringSync().replaceAll('Imported 9,980', 'Restored 9,980');
    var from = 0;
    for (final e in _all) {
      if (e.message.isEmpty) continue;
      expect(text, contains('"${e.message}"'), reason: e.id);
      if (e.button != null) expect(text.toLowerCase(), contains(e.button!.toLowerCase()), reason: e.id);
    }
    // Rows of the tables A to D, which carry their message in the row.
    for (final e in _all.take(47)) {
      // "Same", "see" rows and bullets have no place of their own in order.
      if (const {10, 24, 34, 35, 36, 39, 42}.contains(int.parse(e.id.substring(2)))) continue;
      final at = text.indexOf('"${e.message}"', from);
      expect(at, greaterThanOrEqualTo(0), reason: '${e.id} out of order');
      from = at;
    }
  }, skip: file.existsSync() ? false : 'no catalogue on this machine');
}
