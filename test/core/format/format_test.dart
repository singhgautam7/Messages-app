import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/format/format.dart';

void main() {
  // Friday 8 Jan 2027, 6:40 PM.
  final now = DateTime(2027, 1, 8, 18, 40);
  int ms(int y, int m, int d, [int h = 16, int min = 15]) =>
      DateTime(y, m, d, h, min).millisecondsSinceEpoch;

  test('chat row time: today, this week, older', () {
    expect(formatRowDate(ms(2027, 1, 8), now: now), '4:15 PM');
    expect(formatRowDate(ms(2027, 1, 8), now: now, h24: true), '16:15');
    expect(formatRowDate(ms(2027, 1, 7, 23, 59), now: now), 'Thu');
    expect(formatRowDate(ms(2027, 1, 2), now: now), 'Sat');
    // Seven days back is the same weekday as today: show the date.
    expect(formatRowDate(ms(2027, 1, 1), now: now), '1 Jan');
    expect(formatRowDate(ms(2026, 12, 18), now: now), '18 Dec 2026');
    expect(formatRowDate(ms(2027, 1, 9), now: now), '9 Jan');
  });

  test('clock edges and full date', () {
    expect(formatMinutes(0), '12:00 AM');
    expect(formatMinutes(12 * 60 + 5), '12:05 PM');
    expect(formatMinutes(5, h24: true), '00:05');
    expect(formatDate(ms(2027, 1, 8), now: now), 'Today, 4:15 PM');
    expect(formatDay(ms(2027, 1, 8), now: now), 'today');
    expect(formatDay(ms(2022, 7, 29), now: now), '29 Jul 2022');
  });

  test('sizes and plural words', () {
    expect(formatBytes(-1), 'Unknown');
    expect(formatBytes(0), '0 B');
    expect(formatBytes(1023), '1023 B');
    expect(formatBytes(1024), '1 KB');
    expect(formatBytes(1468006), '1.4 MB');
    expect(formatBytes(300 * 1024), '300 KB');
    expect(countWord(1, 'message'), '1 message');
    expect(countWord(0, 'message'), '0 messages');
    expect(countWord(2, 'reply', plural: 'replies'), '2 replies');
  });
}
