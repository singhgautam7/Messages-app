import 'package:flutter/material.dart' hide Chip;

import '../../core/channel/api.g.dart';
import 'chip_bar.dart' show chipIcons, chipLabels;

/// What Home can show: every [Chip], then the folders. The names are those of the `home.chips` setting.
enum HomeTab {
  all('Every message from every sender'),
  personal('People you talk to'),
  transactions('Bank and wallet alerts'),
  bills('Bills, recharges and plans'),
  otp('One-time codes'),
  delivery('Parcels and food orders'),
  promotional('Offers and sales'),
  government('Official notices'),
  others('Travel, bookings and the rest'),
  archived('Chats you put away', 'Archived', Icons.archive_outlined),
  drafts('Messages you have not sent', 'Drafts', Icons.edit_note_rounded),
  scheduled('Messages that go out later', 'Scheduled', Icons.schedule_rounded),
  starred('Messages you starred', 'Starred', Icons.star_border_rounded),
  bin('Deleted messages', 'Recycle bin', Icons.delete_outlined);

  const HomeTab(this.about, [this._label, this._icon]);

  /// Its line in the category sheet.
  final String about;
  final String? _label;
  final IconData? _icon;

  static HomeTab of(Chip chip) => values.byName(chip.name);

  /// Null for a folder.
  Chip? get chip => Chip.values.asNameMap()[name];
  bool get isFolder => chip == null;
  String get label => _label ?? chipLabels[chip]!;
  IconData get icon => _icon ?? chipIcons[chip]!;
}
