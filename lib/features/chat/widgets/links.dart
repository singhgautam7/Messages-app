/// Links, phone numbers and emails in a message, found in plain Dart. It would rather miss a
/// link than turn an amount, an account number, a code or a date into one.
library;

enum LinkKind { web, email, phone, upi }

class TextLink {
  const TextLink(this.start, this.end, this.kind, this.value);
  final int start;
  final int end;
  final LinkKind kind;

  /// What is opened or dialled: the address with a scheme, the email with `mailto:`, the digits.
  final String value;
}

/// ponytail: a bare domain needs a lower-case ending from this list; add endings as they show up.
const _tlds = 'com|in|net|org|co|io|gov|edu|info|biz|app|dev|xyz|online|site|shop|top|link|live|club|me|ly|gl|gd|at|to|uk|us|ai|bank';

final _pattern = RegExp(
  r'(?<email>[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,})'
  // A UPI ID has no dot after the @.
  r'|(?<upi>(?<![\w.@-])[A-Za-z0-9._-]{2,}@[A-Za-z]{2,}(?![\w-]|\.[A-Za-z]))'
  r'|(?<url>(?:[Hh][Tt][Tt][Pp][Ss]?://|[Ww][Ww][Ww]\.)[^\s<>"]+)'
  r'|(?<domain>(?<![\w@.-])(?:[A-Za-z0-9-]+\.)*[A-Za-z0-9-]*[A-Za-z][A-Za-z0-9-]+\.(?:' '$_tlds' r')(?![\w-])(?:[/?#][^\s<>"]*)?)'
  r'|(?<phone>(?<![\w.,/+*#₹$-])\+?\d(?:[ -]?\d){6,14}(?![\w/*#]|[.,:-]\d))',
);

/// Words that make the number after them something other than a phone number.
final _notPhone = RegExp(
  r'(?:\b(?:a/c|ac|acct|account|ref|reference|utr|txn|transaction|order|awb|tracking|pnr|otp|code|id|card|policy|consumer|bill|invoice|booking|rs|inr)'
  r'(?:\s*(?:no|number|num|id))?\b\.?|₹)\s*(?:is\b)?\s*[:#-]?\s*$',
  caseSensitive: false,
);

final _trailing = RegExp(r'''[.,;:!?'"\])}>]+$''');

List<TextLink> findLinks(String text) {
  final out = <TextLink>[];
  for (final m in _pattern.allMatches(text)) {
    var found = m[0]!;
    if (m.namedGroup('email') != null) {
      out.add(TextLink(m.start, m.end, LinkKind.email, 'mailto:$found'));
    } else if (m.namedGroup('upi') != null) {
      out.add(TextLink(m.start, m.end, LinkKind.upi, found));
    } else if (m.namedGroup('phone') != null) {
      final digits = found.replaceAll(RegExp(r'[^\d+]'), '');
      if (!_isPhone(digits) || _notPhone.hasMatch(text.substring(0, m.start))) continue;
      out.add(TextLink(m.start, m.end, LinkKind.phone, digits));
    } else {
      found = found.replaceFirst(_trailing, '');
      final scheme = found.toLowerCase().startsWith('http');
      out.add(TextLink(m.start, m.start + found.length, LinkKind.web, scheme ? found : 'https://$found'));
    }
  }
  return out;
}

/// `+` and 8 to 15 digits, an Indian mobile number (with or without a leading 0), a landline with
/// its 0, or a 1800 or 1860 number.
bool _isPhone(String d) {
  if (d.startsWith('+')) return d.length >= 9 && d.length <= 16;
  return RegExp(r'^(?:0?[6-9]\d{9}|0\d{10}|1[89]\d0\d{6,7})$').hasMatch(d);
}
