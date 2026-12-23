import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/setting_def.dart';

/// Page metadata the table has no room for: order, icons and the line under a
/// link. The rows themselves always come from assets/settings.json.
class PageInfo {
  const PageInfo(this.icon, this.line);
  final IconData icon;
  final String line;
}

/// The index, in board order. A group name starting with "_" has no heading.
const settingsIndex = <String, Map<String, PageInfo>>{
  '_app': {
    'Appearance': PageInfo(Icons.palette_outlined, 'Theme, header, text size, motion'),
    'Home and chats': PageInfo(Icons.chat_outlined, 'Chips, swipes, search history'),
    'Notifications': PageInfo(Icons.notifications_none_rounded, 'What notifies you, rules, lock screen'),
  },
  'What Messages sorts': {
    'Sorting': PageInfo(Icons.category_outlined, 'Sender rules, scam warnings'),
    'OTP': PageInfo(Icons.password_rounded, 'Copying and clearing codes'),
    'Delivery': PageInfo(Icons.local_shipping_outlined, 'Cards, food orders, closing'),
    'Transactions': PageInfo(Icons.account_balance_wallet_outlined, 'Balances, reminders, excluded'),
  },
  'Sending': {
    'Sending and SIM': PageInfo(Icons.sim_card_outlined, 'SIM, reports, delay, signature'),
    'Pictures, audio and groups': PageInfo(Icons.perm_media_outlined, 'Downloads, size, group sending'),
  },
  'Safety and data': {
    'Privacy and security': PageInfo(Icons.shield_outlined, 'App lock, screenshots, links'),
    'Blocked and clean-up': PageInfo(Icons.auto_delete_outlined, 'Blocked senders, recycle bin'),
    'Backup': PageInfo(Icons.save_outlined, 'Export, restore, import'),
  },
};

const themePage = 'Appearance › Theme';
const chipsPage = 'Home and chats › Chips';
const swipePage = 'Home and chats › Swipe actions';

/// Rows that open a page built by hand. Every other `screen` or `action` row
/// opens its "not built yet" page.
const builtScreens = {'appearance.theme': themePage, 'home.swipeActions': swipePage};

/// The words on the page of a row whose screen is not built, from its board
/// where one has them.
const emptyLines = <String, String>{
  'sorting.senderRules': 'Hold a chat and choose Move to, to add one.',
  'delivery.closed': 'Hold one to open it again.',
  'notify.rules': 'Rules only change notifications. Every message still appears in the app.',
  'cleanup.blocked': 'Messages from blocked senders arrive here without a notification. Nothing is reported to anyone.',
};

/// The note under a page's last card, from its board.
const pageNotes = <String, String>{
  'Privacy and security': 'Notifications still follow the lock screen setting when app lock is on.',
  'Backup': 'Last export: never',
};

const rowIcons = <String, IconData>{
  'appearance.theme': Icons.contrast_rounded,
  'ui.theme': Icons.brightness_auto_rounded,
  'ui.black': Icons.dark_mode_outlined,
  'ui.expressive': Icons.palette_outlined,
  'ui.dynamicColor': Icons.wallpaper_rounded,
  'ui.family': Icons.color_lens_outlined,
  'ui.header': Icons.vertical_align_bottom_rounded,
  'ui.floatingHeader': Icons.call_to_action_outlined,
  'ui.fabSide': Icons.edit_square,
  'ui.density': Icons.density_medium_rounded,
  'ui.previewLines': Icons.notes_rounded,
  'ui.contactPhotos': Icons.account_circle_outlined,
  'ui.textSize': Icons.format_size_rounded,
  'ui.pinchZoom': Icons.pinch_outlined,
  'ui.timeFormat': Icons.schedule_rounded,
  'ui.motion': Icons.animation_rounded,
  'ui.haptics': Icons.vibration_rounded,
  'home.chips': Icons.reorder_rounded,
  'home.openChip': Icons.home_outlined,
  'home.chipBadges': Icons.mark_chat_unread_outlined,
  'home.countLine': Icons.pin_outlined,
  'home.swipeActions': Icons.swipe_rounded,
  'home.swipeRight': Icons.swipe_right_outlined,
  'home.swipeLeft': Icons.swipe_left_outlined,
  'home.keepArchived': Icons.archive_outlined,
  'home.searchHistory': Icons.history_rounded,
  'notify.personal': Icons.person_outline_rounded,
  'notify.otp': Icons.password_rounded,
  'notify.transactions': Icons.account_balance_wallet_outlined,
  'notify.delivery': Icons.local_shipping_outlined,
  'notify.government': Icons.account_balance_outlined,
  'notify.promotional': Icons.sell_outlined,
  'notify.others': Icons.more_horiz_rounded,
  'notify.rules': Icons.rule_rounded,
  'notify.lockScreen': Icons.lock_outline_rounded,
  'notify.lockCode': Icons.password_rounded,
  'notify.sound': Icons.volume_up_outlined,
  'notify.check': Icons.fact_check_outlined,
  'sorting.senderRules': Icons.label_outline_rounded,
  'sorting.moved': Icons.drive_file_move_outline,
  'sorting.scamWarnings': Icons.gpp_maybe_outlined,
  'sorting.again': Icons.refresh_rounded,
  'otp.autoCopy': Icons.content_copy_rounded,
  'otp.autoDelete': Icons.auto_delete_outlined,
  'otp.rowCopy': Icons.touch_app_outlined,
  'otp.codeSize': Icons.text_fields_rounded,
  'delivery.cards': Icons.inventory_2_outlined,
  'delivery.askArrived': Icons.help_outline_rounded,
  'delivery.closeAfter': Icons.event_available_outlined,
  'delivery.hideFood': Icons.restaurant_outlined,
  'delivery.closed': Icons.inbox_outlined,
  'money.balances': Icons.account_balance_wallet_outlined,
  'money.upcomingReminder': Icons.event_outlined,
  'money.reminderTime': Icons.schedule_rounded,
  'money.travelReminders': Icons.flight_outlined,
  'money.addToKuber': Icons.add_card_outlined,
  'money.hidden': Icons.visibility_off_outlined,
  'send.simNewChats': Icons.sim_card_outlined,
  'send.warnSim': Icons.swap_horiz_rounded,
  'send.deliveryReports': Icons.done_all_rounded,
  'send.delay': Icons.timer_outlined,
  'send.enterSends': Icons.keyboard_return_rounded,
  'send.late': Icons.schedule_send_outlined,
  'send.counter': Icons.pin_outlined,
  'send.plainChars': Icons.text_fields_rounded,
  'send.signature': Icons.draw_outlined,
  'mms.autoDownload': Icons.download_rounded,
  'mms.roaming': Icons.public_rounded,
  'mms.pictureSize': Icons.photo_size_select_large_rounded,
  'mms.group': Icons.group_outlined,
  'privacy.appLock': Icons.fingerprint_rounded,
  'privacy.lockAfter': Icons.timer_outlined,
  'privacy.secure': Icons.visibility_off_outlined,
  'privacy.shareTargets': Icons.share_outlined,
  'privacy.confirmLinks': Icons.link_rounded,
  'cleanup.blocked': Icons.block_rounded,
  'cleanup.binDays': Icons.delete_outline_rounded,
  'cleanup.oldPromo': Icons.sell_outlined,
  'cleanup.oldBlocked': Icons.report_gmailerrorred_rounded,
  'backup.export': Icons.upload_rounded,
  'backup.restore': Icons.settings_backup_restore_rounded,
  'backup.import': Icons.download_rounded,
  'backup.otp': Icons.password_rounded,
  'backup.media': Icons.image_outlined,
  'backup.settings': Icons.tune_rounded,
};

/// The chips, their icons in the reorder list.
const chipIcons = <String, IconData>{
  'all': Icons.forum_outlined,
  'personal': Icons.person_outline_rounded,
  'transactions': Icons.account_balance_wallet_outlined,
  'otp': Icons.password_rounded,
  'delivery': Icons.local_shipping_outlined,
  'promotional': Icons.sell_outlined,
  'government': Icons.account_balance_outlined,
  'others': Icons.more_horiz_rounded,
};

/// A row that only works while another setting allows it: the other key and the test.
final dependsOn = <String, (String, bool Function(Object?))>{
  'money.reminderTime': ('money.upcomingReminder', (v) => v == true),
  'ui.black': ('ui.theme', (v) => v != 'light'),
};

/// The numbers of the phone's SIMs, "" where unknown. Null until something can
/// say how many there are.
// ponytail: nothing fills this yet; the SIM API will when it exists.
final simsProvider = StateProvider<List<String>?>((ref) => null);

/// Rows that cannot apply on this phone. Hidden on their page and in search.
final hiddenSettingsProvider = Provider<Set<String>>((ref) {
  final sims = ref.watch(simsProvider);
  return sims != null && sims.length < 2 ? const {'send.simNewChats', 'send.warnSim'} : const {};
});

/// The page's groups in order, each with its rows.
Map<String, List<SettingDef>> groupsOn(SettingsCatalog cat, String page, [Set<String> hidden = const {}]) {
  final out = <String, List<SettingDef>>{};
  for (final d in cat.defs) {
    if (d.page == page && !hidden.contains(d.key)) (out[d.group] ??= []).add(d);
  }
  return out;
}
