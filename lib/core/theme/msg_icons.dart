import 'package:flutter/widgets.dart';

/// Icons of the boards that Flutter's set lacks, or has only filled or bolder (assets/fonts/MsgIcons.ttf, tool/icons/build.py).
abstract final class MsgIcons {
  static const IconData editSquare = IconData(0xe000, fontFamily: 'MsgIcons');

  // The chat menu.
  static const IconData pin = IconData(0xe001, fontFamily: 'MsgIcons');
  static const IconData unpin = IconData(0xe002, fontFamily: 'MsgIcons');
  static const IconData mute = IconData(0xe003, fontFamily: 'MsgIcons');
  static const IconData unmute = IconData(0xe004, fontFamily: 'MsgIcons');
  static const IconData archive = IconData(0xe005, fontFamily: 'MsgIcons');
  static const IconData move = IconData(0xe006, fontFamily: 'MsgIcons');
  static const IconData search = IconData(0xe007, fontFamily: 'MsgIcons');
  static const IconData star = IconData(0xe008, fontFamily: 'MsgIcons');
  static const IconData media = IconData(0xe009, fontFamily: 'MsgIcons');
  static const IconData info = IconData(0xe00a, fontFamily: 'MsgIcons');
  static const IconData addPerson = IconData(0xe00b, fontFamily: 'MsgIcons');
  static const IconData flag = IconData(0xe00c, fontFamily: 'MsgIcons');
  static const IconData block = IconData(0xe00d, fontFamily: 'MsgIcons');
  static const IconData delete = IconData(0xe00e, fontFamily: 'MsgIcons');
}
