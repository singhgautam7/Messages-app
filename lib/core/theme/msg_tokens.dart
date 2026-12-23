import 'package:flutter/material.dart';

/// The Messages content colours: every `--m-*` role of the design's
/// messages-tokens.css, in its order. They do not change with the theme family;
/// light, dark and pure black are the three sets.
///
/// Rules: sent bubbles use [sent]; received ones use `surfaceContainerHigh`.
/// Every content colour comes with a word or an icon.
@immutable
class MsgTokens extends ThemeExtension<MsgTokens> {
  const MsgTokens._(this._c);

  final List<Color> _c;

  /// The CSS names without `--m-`.
  static const names = <String>[
    'money-in',
    'money-in-container',
    'on-money-in-container',
    'money-out',
    'money-out-container',
    'on-money-out-container',
    'delivery',
    'delivery-container',
    'on-delivery-container',
    'problem',
    'problem-container',
    'on-problem-container',
    'otp',
    'otp-container',
    'on-otp-container',
    'scam',
    'scam-container',
    'on-scam-container',
    'sim1',
    'sim1-container',
    'on-sim1-container',
    'sim2',
    'sim2-container',
    'on-sim2-container',
    'av1',
    'on-av1',
    'av2',
    'on-av2',
    'av3',
    'on-av3',
    'av4',
    'on-av4',
    'av5',
    'on-av5',
    'sent',
    'on-sent',
    'on-sent-dim',
    'shade',
    'notif',
  ];

  Color get moneyIn => _c[0];
  Color get moneyInContainer => _c[1];
  Color get onMoneyInContainer => _c[2];
  Color get moneyOut => _c[3];
  Color get moneyOutContainer => _c[4];
  Color get onMoneyOutContainer => _c[5];
  Color get delivery => _c[6];
  Color get deliveryContainer => _c[7];
  Color get onDeliveryContainer => _c[8];
  Color get problem => _c[9];
  Color get problemContainer => _c[10];
  Color get onProblemContainer => _c[11];
  Color get otp => _c[12];
  Color get otpContainer => _c[13];
  Color get onOtpContainer => _c[14];
  Color get scam => _c[15];
  Color get scamContainer => _c[16];
  Color get onScamContainer => _c[17];
  Color get sim1 => _c[18];
  Color get sim1Container => _c[19];
  Color get onSim1Container => _c[20];
  Color get sim2 => _c[21];
  Color get sim2Container => _c[22];
  Color get onSim2Container => _c[23];
  Color get av1 => _c[24];
  Color get onAv1 => _c[25];
  Color get av2 => _c[26];
  Color get onAv2 => _c[27];
  Color get av3 => _c[28];
  Color get onAv3 => _c[29];
  Color get av4 => _c[30];
  Color get onAv4 => _c[31];
  Color get av5 => _c[32];
  Color get onAv5 => _c[33];
  Color get sent => _c[34];
  Color get onSent => _c[35];
  Color get onSentDim => _c[36];
  Color get shade => _c[37];
  Color get notif => _c[38];

  /// How many avatar pairs there are.
  static const avatarCount = 5;

  /// Fill and text of avatar pair [i] (0 to 4).
  (Color, Color) avatar(int i) => (_c[24 + 2 * i], _c[25 + 2 * i]);

  /// Every role by its CSS name.
  Map<String, Color> get roles =>
      {for (var i = 0; i < names.length; i++) names[i]: _c[i]};

  static const light = MsgTokens._([
    Color(0xFF27762F), // money-in
    Color(0xFFD3F2D3), // money-in-container
    Color(0xFF005307), // on-money-in-container
    Color(0xFFA83634), // money-out
    Color(0xFFFFD9D4), // money-out-container
    Color(0xFF800613), // on-money-out-container
    Color(0xFF007475), // delivery
    Color(0xFFCAF1F0), // delivery-container
    Color(0xFF005153), // on-delivery-container
    Color(0xFF8E5400), // problem
    Color(0xFFFDE3C6), // problem-container
    Color(0xFF693200), // on-problem-container
    Color(0xFF644FB1), // otp
    Color(0xFFE7E2FF), // otp-container
    Color(0xFF452B8A), // on-otp-container
    Color(0xFFAF2843), // scam
    Color(0xFFFFD6D9), // scam-container
    Color(0xFF850023), // on-scam-container
    Color(0xFF2863AB), // sim1
    Color(0xFFD1EAFF), // sim1-container
    Color(0xFF004085), // on-sim1-container
    Color(0xFF8A428E), // sim2
    Color(0xFFFCDCFD), // sim2-container
    Color(0xFF651E6A), // on-sim2-container
    Color(0xFFFFD5D4), // av1
    Color(0xFF742D31), // on-av1
    Color(0xFFF5DDBD), // av2
    Color(0xFF663E00), // on-av2
    Color(0xFFCBEBD0), // av3
    Color(0xFF115629), // on-av3
    Color(0xFFC0E8FD), // av4
    Color(0xFF005073), // on-av4
    Color(0xFFE6DAFE), // av5
    Color(0xFF503975), // on-av5
    Color(0xFF1F5DC2), // sent
    Color(0xFFFFFFFF), // on-sent
    Color(0xFFD7E9FF), // on-sent-dim
    Color(0xFFE1E8F4), // shade
    Color(0xFFFFFFFF), // notif
  ]);

  static const dark = MsgTokens._([
    Color(0xFF8ACA8B), // money-in
    Color(0xFF1E3B1F), // money-in-container
    Color(0xFFC7E9C7), // on-money-in-container
    Color(0xFFFF968E), // money-out
    Color(0xFF502321), // money-out-container
    Color(0xFFFFCDC8), // on-money-out-container
    Color(0xFF71C9C8), // delivery
    Color(0xFF113A3A), // delivery-container
    Color(0xFFBCE8E7), // on-delivery-container
    Color(0xFFE1AC6D), // problem
    Color(0xFF442E11), // problem-container
    Color(0xFFF6D9B8), // on-problem-container
    Color(0xFFB6A9FF), // otp
    Color(0xFF332C53), // otp-container
    Color(0xFFDDD7FF), // on-otp-container
    Color(0xFFFF8E99), // scam
    Color(0xFF532026), // scam-container
    Color(0xFFFFCACE), // on-scam-container
    Color(0xFF86BAFD), // sim1
    Color(0xFF1D3450), // sim1-container
    Color(0xFFC5E1FF), // on-sim1-container
    Color(0xFFDE9CE1), // sim2
    Color(0xFF432744), // sim2-container
    Color(0xFFF4D0F5), // on-sim2-container
    Color(0xFF512C2C), // av1
    Color(0xFFFED2D0), // on-av1
    Color(0xFF493314), // av2
    Color(0xFFF2DABA), // on-av2
    Color(0xFF224028), // av3
    Color(0xFFC8E8CD), // on-av3
    Color(0xFF133D4F), // av4
    Color(0xFFBDE5F9), // on-av4
    Color(0xFF3C3150), // av5
    Color(0xFFE3D7FB), // on-av5
    Color(0xFF18448C), // sent
    Color(0xFFFFFFFF), // on-sent
    Color(0xFFC3D9FD), // on-sent-dim
    Color(0xFF0D1014), // shade
    Color(0xFF292E36), // notif
  ]);

  static const black = MsgTokens._([
    Color(0xFF8ACA8B), // money-in
    Color(0xFF143016), // money-in-container
    Color(0xFFC7E9C7), // on-money-in-container
    Color(0xFFFF968E), // money-out
    Color(0xFF451917), // money-out-container
    Color(0xFFFFCDC8), // on-money-out-container
    Color(0xFF71C9C8), // delivery
    Color(0xFF043030), // delivery-container
    Color(0xFFBCE8E7), // on-delivery-container
    Color(0xFFE1AC6D), // problem
    Color(0xFF3A2306), // problem-container
    Color(0xFFF6D9B8), // on-problem-container
    Color(0xFFB6A9FF), // otp
    Color(0xFF292247), // otp-container
    Color(0xFFDDD7FF), // on-otp-container
    Color(0xFFFF8E99), // scam
    Color(0xFF47151C), // scam-container
    Color(0xFFFFCACE), // on-scam-container
    Color(0xFF86BAFD), // sim1
    Color(0xFF132945), // sim1-container
    Color(0xFFC5E1FF), // on-sim1-container
    Color(0xFFDE9CE1), // sim2
    Color(0xFF381D3A), // sim2-container
    Color(0xFFF4D0F5), // on-sim2-container
    Color(0xFF512C2C), // av1
    Color(0xFFFED2D0), // on-av1
    Color(0xFF493314), // av2
    Color(0xFFF2DABA), // on-av2
    Color(0xFF224028), // av3
    Color(0xFFC8E8CD), // on-av3
    Color(0xFF133D4F), // av4
    Color(0xFFBDE5F9), // on-av4
    Color(0xFF3C3150), // av5
    Color(0xFFE3D7FB), // on-av5
    Color(0xFF18448C), // sent
    Color(0xFFFFFFFF), // on-sent
    Color(0xFFC3D9FD), // on-sent-dim
    Color(0xFF000000), // shade
    Color(0xFF171A1E), // notif
  ]);

  @override
  MsgTokens copyWith() => this;

  @override
  MsgTokens lerp(ThemeExtension<MsgTokens>? other, double t) {
    if (other is! MsgTokens) return this;
    return MsgTokens._([
      for (var i = 0; i < _c.length; i++) Color.lerp(_c[i], other._c[i], t)!
    ]);
  }
}
