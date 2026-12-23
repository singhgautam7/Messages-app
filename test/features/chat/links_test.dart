import 'package:flutter_test/flutter_test.dart';
import 'package:messages/features/chat/widgets/links.dart';

List<String> _found(String s) => [for (final l in findLinks(s)) s.substring(l.start, l.end)];

void main() {
  const links = {
    'Open http://swiftex-help.example.net': 'http://swiftex-help.example.net',
    'See https://kuber.pages.dev/a?b=1&c=2.': 'https://kuber.pages.dev/a?b=1&c=2',
    'Track at www.swiftex.in/t/SW00098811, today': 'www.swiftex.in/t/SW00098811',
    'Visit bluekart.com for more': 'bluekart.com',
    'Pay on city-power.co.in/bill': 'city-power.co.in/bill',
    'Short bit.ly/3xYz9Q now': 'bit.ly/3xYz9Q',
    '(see example.org)': 'example.org',
    'HTTPS://EXAMPLE.COM/A': 'HTTPS://EXAMPLE.COM/A',
    'Mail help@bluekart.com today': 'help@bluekart.com',
    'Write to a.b+c@mail.example.co.in.': 'a.b+c@mail.example.co.in',
    'Call 90000 00113 now': '90000 00113',
    'Call +91 90000 00113.': '+91 90000 00113',
    'Call +919000000113': '+919000000113',
    'Ring 09000000113': '09000000113',
    'Ring 9000000113': '9000000113',
    'Toll free 1800 123 4567': '1800 123 4567',
    'Care: 1860-500-1234': '1860-500-1234',
    'Office 080-12345678': '080-12345678',
    'Call us on +1 415 555 0100': '+1 415 555 0100',
    'no. 9000000113': '9000000113',
  };

  const plain = [
    'Rs.2,450.00 debited from A/c XX4821',
    'Avl Bal Rs.46,210.00',
    'INR 9000000000 credited',
    '₹9000000000 is your limit',
    'Rs 8000000000 sanctioned',
    'on 08/01/27 to Blue Lotus Cafe',
    'on 08-01-2027 at 10:30',
    'Date 2027-01-08',
    'Ref 700812450913.',
    'UPI Ref no 9812345678',
    'A/c no. 9812345678 is active',
    'Account number 9812345678',
    'Txn id 9876543210',
    'Order 9123456780 shipped',
    'AWB 9123456780',
    'PNR 8123456789',
    '482913 is your OTP',
    'Your OTP is 9812345678',
    'Code 7314. Pay Rs.349 in cash.',
    'Your parcel SW00098811 reached the city hub.',
    'Card XX9000000113',
    '2:20. Reaching by half past six',
    'Reached.In the morning',
    'e.g. this, i.e. that',
    'Amount 1,20,000.50 due',
    'Balance 9000000000.50',
    'Meet at St.Mary at 9',
    'file name.pdf attached',
    'Sent to 121',
  ];

  test('there are at least 40 strings', () => expect(links.length + plain.length, greaterThanOrEqualTo(40)));

  for (final e in links.entries) {
    test('links ${e.value}', () => expect(_found(e.key), [e.value]));
  }
  for (final s in plain) {
    test('leaves "$s" alone', () => expect(_found(s), isEmpty));
  }

  test('what each opens', () {
    expect(findLinks('bluekart.com').single.value, 'https://bluekart.com');
    expect(findLinks('http://x.in').single.value, 'http://x.in');
    expect(findLinks('a@b.in').single.value, 'mailto:a@b.in');
    expect(findLinks('+91 90000 00113').single.value, '+919000000113');
  });
}
