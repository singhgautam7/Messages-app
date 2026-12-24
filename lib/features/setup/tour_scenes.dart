import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../home/profile_sheet.dart';
import 'tour_beat.dart';

/// The seven pictures of the welcome tour, board `Welcome`: each drawn 360 x 412 and scaled by its page.
/// The sizes here are the picture's own, not the app's spacing.
const tourSceneSize = Size(360, 412);

/// (title, line, what the picture shows)
const tourPages = [
  ('Every SMS, in its place', 'Chats, codes, payments and parcels sort themselves.', 'A chat, a code, a payment and a parcel, each in its own card'),
  ('Your code, big and ready', 'Copy it right from the notification.', 'A notification with a large code and a Copy code button'),
  ('Bank texts you can read', 'Every payment, pulled out of the long text.', 'A bank text turned into a payment and a monthly total'),
  ('Two senders, one parcel', 'Texts about one parcel join into one card.', 'Two texts joining into one parcel card'),
  ('Choose what gets your attention', 'Write a rule for message notifications.', 'A rule that shows a large bank payment full screen'),
  ('Right SIM, right time', 'Pick the SIM for each chat, and send later.', 'A message scheduled from the second SIM'),
  ("Private.\nIt can't go online", 'Your texts are sorted on this phone and stay on it.', 'No internet permission, no account, app lock and scam warnings'),
];

class TourScene extends StatelessWidget {
  const TourScene({required this.page, required this.t, super.key});
  final int page;
  final Animation<double> t;

  @override
  Widget build(BuildContext context) {
    final p = _Paint.of(context);
    return SizedBox.fromSize(
      size: tourSceneSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: switch (page) {
          0 => _sorted(p, t),
          1 => _code(p, t),
          2 => _bank(p, t),
          3 => _parcel(p, t),
          4 => _rule(p, t),
          5 => _later(p, t),
          _ => _private(p, t),
        },
      ),
    );
  }
}

/// The colours and text of the pictures.
class _Paint {
  _Paint.of(BuildContext context) : cs = Theme.of(context).colorScheme, m = context.msg, _base = Theme.of(context).textTheme.bodyMedium!;
  final ColorScheme cs;
  final MsgTokens m;
  final TextStyle _base;

  TextStyle text(double size, {double? line, FontWeight weight = FontWeight.w400, Color? color, double spacing = 0}) => _base.copyWith(
    fontSize: size,
    height: line == null ? 1.25 : line / size,
    fontWeight: weight,
    fontVariations: [FontVariation('wght', weight.value.toDouble())],
    letterSpacing: spacing,
    color: color ?? cs.onSurface,
  );

  TextStyle get dim => text(12, line: 16, color: cs.onSurfaceVariant);

  BoxDecoration card([double radius = MsgShape.largeIncreased, Color? color]) => BoxDecoration(
    color: color ?? cs.surface,
    borderRadius: BorderRadius.circular(radius),
    boxShadow: [BoxShadow(color: cs.shadow.withValues(alpha: .14), offset: const Offset(0, 6), blurRadius: 20)],
  );
}

Widget _at(double left, double top, Widget child, {double? width, double? height}) =>
    Positioned(left: left, top: top, width: width, height: height, child: child);

/// A rounded square or circle with something in the middle.
Widget _tile(double size, Color color, Widget child, {double? radius, double? height}) => Container(
  width: size,
  height: height ?? size,
  alignment: Alignment.center,
  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius ?? size)),
  child: child,
);

/// The six digits of the invented code, each popping in from [from] percent, [step] apart.
Widget _digits(_Paint p, Animation<double> t, {required double from, required double step, required Size box, required double font, required double gap}) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    for (final (i, d) in '482913'.split('').indexed)
      Padding(
        padding: EdgeInsets.only(left: i == 0 ? 0 : gap + (i == 3 ? 6 : 0)),
        child: Beat(
          t,
          from + step * i,
          from + step * i + 5,
          scale: .3,
          child: _tile(box.width, p.m.otpContainer, Text(d, style: p.text(font, weight: FontWeight.w700, color: p.m.onOtpContainer)), radius: 9, height: box.height),
        ),
      ),
  ],
);

List<Widget> _sorted(_Paint p, Animation<double> t) {
  Widget line(double? width) => Container(
    width: width,
    height: 7,
    decoration: BoxDecoration(color: p.cs.onPrimary.withValues(alpha: .7), borderRadius: BorderRadius.circular(MsgShape.extraSmall)),
  );
  // A loose bubble that goes into the icon.
  Widget bubble(double left, double top, double from, Offset to, double degrees) => _at(
    left,
    top,
    width: 92,
    Beat.away(
      t,
      from,
      from + 10,
      offset: to,
      degrees: degrees,
      scale: .5,
      opacity: .9,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.cs.primary,
          borderRadius: const BorderRadius.all(Radius.circular(18)).copyWith(bottomLeft: const Radius.circular(5)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 7, children: [line(null), line(38.4)]),
      ),
    ),
  );
  Widget card(Widget child) => Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), decoration: p.card(), child: child);
  Widget small(Color color, Color on, IconData icon, String big, String under, {required double font, required double lineHeight}) => card(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _tile(40, color, Icon(icon, size: 24, color: on), radius: 14),
        const SizedBox(height: 8),
        Text(big, maxLines: 1, style: p.text(font, line: lineHeight, weight: FontWeight.w700)),
        Text(under, maxLines: 1, style: p.dim),
      ],
    ),
  );
  return [
    _at(148, 14, Beat(t, 0, 7.5, scale: .4, child: Container(width: 64, height: 64, alignment: Alignment.center, decoration: p.card(18), child: AppMark(size: 49.8, color: p.cs.primary, flap: AppMark.iconFlap)))),
    bubble(12, 60, 6.25, const Offset(120, 60), -14),
    bubble(250, 40, 8.75, const Offset(-60, 150), 12),
    bubble(20, 300, 11.25, const Offset(60, -60), 9),
    bubble(252, 290, 13.75, const Offset(-40, -10), -10),
    _at(
      24,
      98,
      width: 312,
      Beat(
        t,
        12.5,
        23.75,
        offset: const Offset(-90, -60),
        degrees: -12,
        scale: .8,
        child: card(
          Row(
            spacing: 12,
            children: [
              _tile(44, p.m.av1, Text('M', style: p.text(16, weight: FontWeight.w600, color: p.m.onAv1))),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Meera', style: p.text(16, line: 24, weight: FontWeight.w600)),
                    Text('Reached! Call you after dinner', maxLines: 1, style: p.text(14, line: 20, color: p.cs.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    _at(
      24,
      182,
      width: 312,
      Beat(
        t,
        15.62,
        26.88,
        offset: const Offset(110, 40),
        degrees: 10,
        scale: .8,
        child: card(
          Row(
            spacing: 12,
            children: [
              _tile(44, p.m.otpContainer, Icon(Icons.password_rounded, size: 24, color: p.m.onOtpContainer), radius: 14),
              _digits(p, t, from: 23.75, step: .75, box: const Size(27, 40), font: 21, gap: 4),
            ],
          ),
        ),
      ),
    ),
    _at(
      24,
      266,
      width: 150,
      Beat(
        t,
        18.75,
        30,
        offset: const Offset(-80, 90),
        degrees: -9,
        scale: .8,
        child: small(p.m.moneyOutContainer, p.m.onMoneyOutContainer, Icons.north_east_rounded, '−₹2,450', 'Blue Lotus Cafe', font: 22, lineHeight: 28),
      ),
    ),
    _at(
      186,
      266,
      width: 150,
      Beat(
        t,
        21.88,
        33.12,
        offset: const Offset(90, 80),
        degrees: 9,
        scale: .8,
        child: small(p.m.deliveryContainer, p.m.onDeliveryContainer, Icons.local_shipping_rounded, 'Desk lamp', 'Today before 8 PM', font: 18, lineHeight: 27.5),
      ),
    ),
  ];
}

List<Widget> _code(_Paint p, Animation<double> t) => [
  _at(
    16,
    56,
    width: 328,
    Beat(
      t,
      0,
      8.75,
      offset: const Offset(0, -120),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
        decoration: p.card(26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 24,
              child: Row(
                spacing: 8,
                children: [
                  _tile(20, p.cs.primary, Icon(Icons.chat_bubble_rounded, size: 12, color: p.cs.onPrimary)),
                  Expanded(child: Text('Messages · 6:38 PM', style: p.dim)),
                  _tile(24, p.cs.surfaceContainerHighest, Icon(Icons.keyboard_arrow_up_rounded, size: 16, color: p.cs.onSurfaceVariant), height: 20),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _digits(p, t, from: 11.25, step: 1.75, box: const Size(42, 58), font: 32, gap: 5),
            const SizedBox(height: 14),
            Text('To pay ₹1,299 at BlueKart', style: p.text(16, line: 24, weight: FontWeight.w600)),
            Text('Works until 6:48 PM', style: p.dim),
            const SizedBox(height: 14),
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: ShapeDecoration(color: p.cs.primary, shape: const StadiumBorder()),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Beat(t, 40, 45, scale: .6, fade: false, child: Icon(Icons.content_copy_rounded, size: 20, color: p.cs.onPrimary)),
                  Text('Copy code', style: p.text(15, weight: FontWeight.w600, color: p.cs.onPrimary)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  ),
  _at(
    112,
    322,
    width: 136,
    height: 48,
    Beat(
      t,
      46.25,
      53.75,
      scale: .5,
      child: Container(
        decoration: p.card(MsgShape.extraLarge, p.cs.inverseSurface),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 8,
          children: [
            Icon(Icons.check_circle_rounded, size: 22, color: p.cs.onInverseSurface),
            Text('Copied', style: p.text(15, weight: FontWeight.w600, color: p.cs.onInverseSurface)),
          ],
        ),
      ),
    ),
  ),
];

List<Widget> _bank(_Paint p, Animation<double> t) {
  Widget card(Widget child, [BoxDecoration? decoration]) =>
      Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), decoration: decoration ?? p.card(), child: child);
  Widget bar(String label, String amount, Color color, double share, double from) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      spacing: 10,
      children: [
        SizedBox(width: 24, child: Text(label, softWrap: false, overflow: TextOverflow.visible, style: p.text(14, weight: FontWeight.w600))),
        Expanded(
          child: Container(
            height: 12,
            alignment: Alignment.centerLeft,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: p.cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(6)),
            child: FractionallySizedBox(
              widthFactor: share,
              heightFactor: 1,
              child: Fill(
                t,
                from,
                from + 11.25,
                curve: const Cubic(.2, 0, 0, 1),
                child: DecoratedBox(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6))),
              ),
            ),
          ),
        ),
        SizedBox(width: 64, child: Text(amount, textAlign: TextAlign.right, style: p.text(14, weight: FontWeight.w600))),
      ],
    ),
  );
  return [
    _at(
      16,
      30,
      width: 328,
      Beat(
        t,
        0,
        7.5,
        offset: const Offset(0, -30),
        child: card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('VM-NRWYBK-S', style: p.dim.copyWith(fontWeight: FontWeight.w600, fontVariations: const [FontVariation('wght', 600)])),
              const SizedBox(height: 4),
              CustomPaint(size: const Size(296, 69), painter: _BankText(t, p)),
            ],
          ),
          p.card(22).copyWith(borderRadius: BorderRadius.circular(22).copyWith(bottomLeft: const Radius.circular(6))),
        ),
      ),
    ),
    _at(
      166,
      154,
      FadeTransition(
        opacity: t.drive(Timed((v) => part(v, 28.75, 36.25, Curves.ease) * (1 - part(v, 94, 98, Curves.ease)))),
        child: Icon(Icons.keyboard_arrow_down_rounded, size: 28, color: p.cs.onPrimaryContainer),
      ),
    ),
    _at(
      16,
      190,
      width: 328,
      Beat(
        t,
        30,
        37.5,
        scale: .8,
        child: card(
          Row(
            spacing: 14,
            children: [
              _tile(48, p.m.moneyOutContainer, Icon(Icons.north_east_rounded, size: 26, color: p.m.onMoneyOutContainer), radius: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('−₹2,450', style: p.text(26, line: 32, weight: FontWeight.w700)),
                    Text('to Blue Lotus Cafe', style: p.text(14, line: 20, color: p.cs.onSurfaceVariant)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Northway', style: p.text(14, line: 20, weight: FontWeight.w600)),
                  Text('XX4821', style: p.dim),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
    _at(
      16,
      284,
      width: 328,
      Beat(
        t,
        40,
        47.5,
        offset: const Offset(0, 28),
        child: card(
          Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Text('January 2027', style: p.text(14, line: 20, weight: FontWeight.w600)), Text('From bank SMS', style: p.dim)],
              ),
              bar('Out', '₹28,689', p.m.moneyOut, .33, 45),
              bar('In', '₹85,799', p.m.moneyIn, 1, 47.5),
            ],
          ),
        ),
      ),
    ),
  ];
}

/// The long bank text, with a highlight sweeping over the three things read out of it.
class _BankText extends CustomPainter {
  _BankText(this.t, this.p) : super(repaint: t);
  final Animation<double> t;
  final _Paint p;

  static const _text = 'Rs.2,450.00 debited from A/c XX4821 on 08/01/27 to Blue Lotus Cafe by UPI. Ref 700812450913.';

  @override
  void paint(Canvas canvas, Size size) {
    final painter = TextPainter(text: TextSpan(text: _text, style: p.text(15, line: 23, spacing: -.2)), textDirection: TextDirection.ltr)..layout(maxWidth: size.width);
    for (final (words, color, from) in [
      ('Rs.2,450.00 debited', p.m.moneyOutContainer, 12.5),
      ('XX4821', p.m.deliveryContainer, 17.5),
      ('Blue Lotus Cafe', p.m.otpContainer, 22.5),
    ]) {
      final share = part(t.value, from, from + 6.25, Curves.ease);
      if (share == 0) continue;
      final start = _text.indexOf(words);
      for (final box in painter.getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: start + words.length))) {
        final r = Rect.fromLTRB(box.left - 2, box.top - 1, box.right + 2, box.bottom + 1);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(r.left, r.top, r.width * share, r.height), const Radius.circular(5)), Paint()..color = color);
      }
    }
    painter
      ..paint(canvas, Offset.zero)
      ..dispose();
  }

  @override
  bool shouldRepaint(_BankText old) => old.t != t || old.p.cs != p.cs;
}

List<Widget> _parcel(_Paint p, Animation<double> t) {
  Widget sender(String name, String words) => Container(
    height: 94,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: p.card(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: p.text(12, line: 16, weight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(words, style: p.text(14, line: 20)),
      ],
    ),
  );
  return [
    _at(0, 0, CustomPaint(size: const Size(360, 400), painter: _Joins(t, p.cs.primary))),
    _at(14, 24, width: 160, Beat(t, 0, 10, offset: const Offset(-140, 0), degrees: -8, child: sender('JD-BLUKRT-S', 'Your Desk lamp has shipped'))),
    _at(186, 24, width: 160, Beat(t, 4.38, 14.37, offset: const Offset(140, 0), degrees: 8, child: sender('VM-SWFTEX-S', 'Out for delivery today'))),
    _at(
      20,
      178,
      width: 320,
      Beat(
        t,
        21.25,
        28.75,
        scale: .8,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: p.card(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Desk lamp', style: p.text(20, line: 28, weight: FontWeight.w700)),
              Text('BlueKart by SwiftEx', style: p.text(14, line: 20, color: p.cs.onSurfaceVariant)),
              const SizedBox(height: 14),
              SizedBox(
                height: 36,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(left: 0, right: 0, top: 16, height: 4, child: _rail(p.cs.surfaceContainerHighest)),
                    Positioned(
                      left: 0,
                      top: 16,
                      width: 236,
                      height: 4,
                      child: Fill(t, 33.75, 56.25, curve: const Cubic(.4, 0, .2, 1), child: _rail(p.m.delivery)),
                    ),
                    Positioned(
                      left: 218,
                      top: 0,
                      child: Beat(
                        t,
                        33.75,
                        56.25,
                        offset: const Offset(-218, 0),
                        curve: const Cubic(.4, 0, .2, 1),
                        fade: false,
                        child: _tile(36, p.m.delivery, Icon(Icons.local_shipping_rounded, size: 20, color: p.cs.surface)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('Out for delivery', style: p.text(16, line: 24, weight: FontWeight.w700, color: p.m.delivery)),
                  Text('Today before 8 PM', style: p.text(14, line: 20)),
                ],
              ),
              const SizedBox(height: 10),
              Beat(
                t,
                57.5,
                65,
                scale: .8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(color: p.cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(14)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Delivery code', style: p.text(14, line: 20, color: p.cs.onSurfaceVariant)),
                      Text('7314', style: p.text(20, line: 28, weight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  ];
}

Widget _rail(Color color) => DecoratedBox(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)));

/// The two lines that draw themselves from the texts to the parcel.
class _Joins extends CustomPainter {
  _Joins(this.t, this.color) : super(repaint: t);
  final Animation<double> t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final drawn = part(t.value, 13.75, 21.25, Curves.easeInOut);
    if (drawn == 0) return;
    final paint = Paint()
      // The board's lines do not fade: they are there until the loop starts again.
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    // The left line, and its mirror image.
    for (final x in [1.0, -1.0]) {
      double at(double v) => 180 + (v - 180) * x;
      final path = Path()
        ..moveTo(at(92), 118)
        ..lineTo(at(92), 136)
        ..quadraticBezierTo(at(92), 150, at(106), 150)
        ..lineTo(at(166), 150)
        ..quadraticBezierTo(at(180), 150, at(180), 164)
        ..lineTo(at(180), 178);
      final metric = path.computeMetrics().first;
      canvas.drawPath(metric.extractPath(0, metric.length * drawn), paint);
    }
  }

  @override
  bool shouldRepaint(_Joins old) => old.t != t || old.color != color;
}

List<Widget> _rule(_Paint p, Animation<double> t) {
  const bold = TextStyle(fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)]);
  return [
    _at(
      16,
      24,
      width: 328,
      Beat(
        t,
        0,
        7.5,
        offset: const Offset(0, 28),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: p.card(),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text.rich(
                  const TextSpan(
                    children: [
                      TextSpan(text: 'When '),
                      TextSpan(text: 'Northway Bank', style: bold),
                      TextSpan(text: ' sends an amount above '),
                      TextSpan(text: '₹10,000', style: bold),
                      TextSpan(text: ', show it '),
                      TextSpan(text: 'full screen', style: bold),
                      TextSpan(text: '.'),
                    ],
                  ),
                  style: p.text(16, line: 24),
                ),
              ),
              CustomPaint(size: const Size(52, 32), painter: _Switch(t, p.cs)),
            ],
          ),
        ),
      ),
    ),
    _at(
      36,
      142,
      width: 288,
      height: 246,
      Beat(
        t,
        21.25,
        30,
        offset: const Offset(0, 60),
        scale: .7,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: p.card(MsgShape.extraLarge, p.cs.primary),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                spacing: 10,
                children: [
                  Ring(t, child: Icon(Icons.notifications_active_rounded, size: 26, color: p.cs.onPrimary)),
                  Text('Your note', style: p.text(14, color: p.cs.onPrimary)),
                ],
              ),
              const SizedBox(height: 8),
              Text('Check this with\nAsha first', style: p.text(26, line: 31, weight: FontWeight.w700, spacing: -.6, color: p.cs.onPrimary)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: p.cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(18)),
                child: Row(
                  spacing: 12,
                  children: [
                    _tile(40, p.m.av3, Text('N', style: p.text(14, weight: FontWeight.w600, color: p.m.onAv3)), radius: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Northway Bank', style: p.text(14, line: 20, weight: FontWeight.w600)),
                        Text('−₹12,480', style: p.text(20, line: 28, weight: FontWeight.w700)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  ];
}

/// The rule's switch turning on.
class _Switch extends CustomPainter {
  _Switch(this.t, this.cs) : super(repaint: t);
  final Animation<double> t;
  final ColorScheme cs;

  @override
  void paint(Canvas canvas, Size size) {
    final track = Color.lerp(cs.outline, cs.primary, part(t.value, 12.5, 15.62, Curves.ease))!;
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2)), Paint()..color = track);
    final x = 40 - 20 * (1 - part(t.value, 12.5, 16.25, arrive));
    canvas.drawCircle(Offset(x, 16), 12, Paint()..color = cs.onPrimary);
  }

  @override
  bool shouldRepaint(_Switch old) => old.t != t || old.cs != cs;
}

List<Widget> _later(_Paint p, Animation<double> t) {
  Widget sim(String name, Color color, Color on) => Container(
    height: 28,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: ShapeDecoration(color: color, shape: const StadiumBorder()),
    child: Center(widthFactor: 1, child: Text(name, style: p.text(13, weight: FontWeight.w700, color: on))),
  );
  Widget date(String day, String big, String unit, double from) => Expanded(
    child: Beat(
      t,
      from,
      from + 8.75,
      tilt: -80,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: p.card(MsgShape.largeIncreased, p.cs.primary),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(day, style: p.text(12, line: 16, weight: FontWeight.w600, color: p.cs.onPrimary)),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: 6,
              children: [
                Text(big, style: p.text(44, line: 50, weight: FontWeight.w700, spacing: -1.5, color: p.cs.onPrimary)),
                Text(unit, style: p.text(18, weight: FontWeight.w600, color: p.cs.onPrimary)),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return [
    _at(
      16,
      34,
      width: 328,
      Beat(
        t,
        0,
        7.5,
        offset: const Offset(0, 28),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: p.card(26),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 8,
                children: [
                  Text('Sending from', style: p.text(14, color: p.cs.onSurfaceVariant)),
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Beat.away(t, 15, 19.37, offset: const Offset(0, -14), curve: Curves.ease, child: sim('SIM 1', p.m.sim1Container, p.m.onSim1Container)),
                      Beat(t, 16.25, 21.88, offset: const Offset(0, 14), stays: true, child: sim('SIM 2', p.m.sim2Container, p.m.onSim2Container)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      alignment: Alignment.centerLeft,
                      decoration: ShapeDecoration(color: p.cs.surfaceContainerHigh, shape: const StadiumBorder()),
                      child: Text('Happy birthday!', style: p.text(16)),
                    ),
                  ),
                  Beat(t, 28.75, 36.25, scale: .8, fade: false, child: _tile(56, p.cs.primary, Icon(Icons.send_rounded, size: 24, color: p.cs.onPrimary))),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
    _at(16, 188, width: 328, Row(spacing: 10, children: [date('Saturday', '9', 'Jan', 36.25), date('Tomorrow', '9:00', 'AM', 40)])),
    _at(
      60,
      322,
      width: 240,
      Beat(
        t,
        55,
        62.5,
        scale: .6,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: p.card(MsgShape.extraLarge),
          child: Row(
            spacing: 10,
            children: [
              Icon(Icons.schedule_rounded, size: 24, color: p.cs.primary),
              Text('Scheduled for you', style: p.text(16, line: 24, weight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    ),
  ];
}

List<Widget> _private(_Paint p, Animation<double> t) {
  Widget row(IconData icon, String words, double from) => Beat(
    t,
    from,
    from + 6.25,
    offset: const Offset(-30, 0),
    child: SizedBox(
      height: 58,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          spacing: 14,
          children: [
            Icon(icon, size: 24, color: p.cs.primary),
            Expanded(child: Text(words, style: p.text(16, weight: FontWeight.w600))),
            Beat(t, from + 4.37, from + 10, scale: .2, child: Icon(Icons.check_circle_rounded, size: 26, color: p.m.moneyIn)),
          ],
        ),
      ),
    ),
  );
  return [
    _at(
      130,
      18,
      Beat(
        t,
        0,
        7.5,
        scale: .3,
        child: Container(
          width: 100,
          height: 100,
          decoration: p.card(32, p.cs.primary),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(Icons.shield_rounded, size: 56, color: p.cs.onPrimary),
              Icon(Icons.lock_rounded, size: 24, color: p.cs.primary),
            ],
          ),
        ),
      ),
    ),
    _at(
      24,
      136,
      width: 312,
      Beat(
        t,
        3.75,
        11.25,
        offset: const Offset(0, 28),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: p.card(24),
          child: Column(
            children: [
              row(Icons.wifi_off_rounded, 'No internet permission', 10),
              row(Icons.person_off_outlined, 'No account', 18.75),
              row(Icons.fingerprint_rounded, 'App lock', 27.5),
            ],
          ),
        ),
      ),
    ),
    _at(
      24,
      330,
      width: 312,
      Beat(
        t,
        41.25,
        48.75,
        offset: const Offset(0, 40),
        scale: .9,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: p.card(MsgShape.largeIncreased, p.m.scamContainer),
          child: Row(
            spacing: 14,
            children: [
              Icon(Icons.gpp_maybe_rounded, size: 26, color: p.m.onScamContainer),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Looks like a scam', style: p.text(16, line: 24, weight: FontWeight.w700, color: p.m.onScamContainer)),
                  Text('Suspicious texts get a warning', style: p.text(14, line: 20, color: p.m.onScamContainer)),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  ];
}
