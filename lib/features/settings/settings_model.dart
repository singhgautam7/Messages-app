import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/routes.dart';
import '../../core/theme/msg_icons.dart';
import '../../core/settings/setting_def.dart';
import '../safety/about_page.dart' show privacyPath;

/// Page metadata the table has no room for: order, icons and the line under a
/// link. The rows themselves always come from assets/settings.json.
class PageInfo {
  const PageInfo(this.icon, this.line, {this.route, this.keywords = ''});
  final IconData icon;
  final String line;

  /// A page of its own with no rows in the table. Search finds it by its name, [line] and [keywords].
  final String? route;
  final String keywords;
}

/// The index, in board order. A group name starting with "_" has no heading.
const settingsIndex = <String, Map<String, PageInfo>>{
  '_app': {
    'Appearance': PageInfo(Icons.palette_outlined, 'Theme, header, text size, motion'),
    'Home and chats': PageInfo(Icons.chat_outlined, 'Categories, swipes, search history'),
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
    'Blocked and clean-up': PageInfo(Icons.auto_delete_outlined, 'Blocked contacts, recycle bin'),
    'Backup': PageInfo(Icons.save_outlined, 'Export and restore'),
  },
  'Help': {
    tourPage: PageInfo(Icons.slideshow_outlined, 'Watch what Messages can do, again'),
    'About': PageInfo(Icons.info_outline_rounded, "Version and what's new", route: Routes.about, keywords: 'whats new changelog'),
    'Privacy policy': PageInfo(Icons.shield_outlined, 'What stays on this phone', route: privacyPath),
    'Licences': PageInfo(Icons.code_rounded, 'Open source parts we use', route: Routes.licences, keywords: 'license licence'),
    'Feedback': PageInfo(Icons.feedback_outlined, 'Send an idea by email', route: Routes.feedback, keywords: 'contact suggest'),
  },
};

const themePage = 'Appearance › Theme';
const chipsPage = 'Home and chats › Categories';
const buttonsPage = 'Notifications › Buttons';
const exportPage = 'Backup › Export';
const tourPage = 'Welcome tour';
const swipePage = 'Home and chats › Swipe actions';

/// The index's own pages (those with a route) that hold every word of [query].
List<MapEntry<String, PageInfo>> pagesFor(String query) {
  String plain(String s) => s.toLowerCase().replaceAll("'", '');
  final q = plain(query.trim());
  if (q.isEmpty) return const [];
  return [
    for (final pages in settingsIndex.values)
      for (final e in pages.entries)
        if (e.value.route != null &&
            (q.length == 1
                ? plain(e.key).startsWith(q)
                : q.split(RegExp(r'\s+')).every(plain('${e.key} ${e.value.line} ${e.value.keywords}').contains)))
          e,
  ];
}

/// Rows that open a settings page built by hand.
const builtScreens = {
  'home.chips': chipsPage,
  'notify.buttons': buttonsPage,
  'backup.export': exportPage, 'appearance.theme': themePage, 'home.swipeActions': swipePage, 'help.tour': tourPage,
};

/// The note under a page's last card, from its board.
const pageNotes = <String, String>{
  'Privacy and security': 'Notifications still follow the lock screen setting when app lock is on.',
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
  'ui.fabSide': MsgIcons.editSquare,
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
  'home.swipeActions': Icons.swipe_outlined,
  'home.swipeRight': Icons.swipe_right_outlined,
  'home.swipeLeft': Icons.swipe_left_outlined,
  'home.keepArchived': Icons.archive_outlined,
  'home.searchHistory': Icons.history_rounded,
  'notify.personal': Icons.person_outline_rounded,
  'notify.otp': Icons.password_rounded,
  'notify.transactions': Icons.account_balance_wallet_outlined,
  'notify.bills': Icons.receipt_long_outlined,
  'notify.delivery': Icons.local_shipping_outlined,
  'notify.government': Icons.account_balance_outlined,
  'notify.promotional': Icons.sell_outlined,
  'notify.others': Icons.more_horiz_rounded,
  'notify.rules': Icons.rule_rounded,
  'notify.buttons': Icons.smart_button_outlined,
  'notify.lockScreen': Icons.lock_outline_rounded,
  'notify.lockCode': Icons.password_rounded,
  'notify.sound': Icons.volume_up_outlined,
  'notify.check': Icons.fact_check_outlined,
  'sorting.senderRules': Icons.how_to_reg_outlined,
  'sorting.moved': Icons.drive_file_move_outlined,
  'sorting.scamWarnings': Icons.gpp_maybe_outlined,
  'sorting.again': Icons.refresh_rounded,
  'otp.autoCopy': Icons.content_copy_rounded,
  'otp.autoDelete': Icons.auto_delete_outlined,
  'otp.rowCopy': Icons.touch_app_outlined,
  'otp.codeSize': Icons.format_size_rounded,
  'delivery.cards': Icons.local_shipping_outlined,
  'delivery.askArrived': Icons.help_outline_rounded,
  'delivery.closeAfter': Icons.check_circle_outline_rounded,
  'delivery.hideFood': Icons.restaurant_outlined,
  'delivery.closed': Icons.history_rounded,
  'money.balances': Icons.account_balance_wallet_outlined,
  'money.upcomingReminder': Icons.event_outlined,
  'money.reminderTime': Icons.alarm_rounded,
  'money.travelReminders': Icons.directions_transit_outlined,
  'money.addToKuber': Icons.add_rounded,
  'money.hidden': Icons.remove_circle_outline_rounded,
  'send.simNewChats': Icons.sim_card_outlined,
  'send.warnSim': Icons.swap_horiz_rounded,
  'send.deliveryReports': Icons.done_all_rounded,
  'send.delay': Icons.timer_outlined,
  'send.enterSends': Icons.keyboard_return_rounded,
  'send.late': Icons.schedule_send_outlined,
  'send.counter': Icons.pin_outlined,
  'send.plainChars': Icons.text_fields_rounded,
  'send.signature': Icons.draw_outlined,
  'mms.autoDownload': Icons.save_alt_rounded,
  'mms.roaming': Icons.travel_explore_rounded,
  'mms.pictureSize': Icons.photo_size_select_large_rounded,
  'mms.group': Icons.group_outlined,
  'privacy.appLock': Icons.fingerprint_rounded,
  'privacy.lockAfter': Icons.timer_outlined,
  'privacy.secure': Icons.visibility_off_outlined,
  'privacy.shareTargets': Icons.share_outlined,
  'privacy.confirmLinks': Icons.link_rounded,
  'cleanup.blocked': Icons.block_rounded,
  'cleanup.binDays': Icons.delete_outlined,
  'cleanup.oldPromo': Icons.sell_outlined,
  'cleanup.oldBlocked': Icons.auto_delete_outlined,
  'backup.export': Icons.file_upload_outlined,
  'backup.restore': Icons.settings_backup_restore_rounded,
  'backup.otp': Icons.password_rounded,
  'backup.media': Icons.image_outlined,
  'backup.settings': Icons.tune_rounded,
  'help.tour': Icons.slideshow_outlined,
};

/// The chips, their icons in the reorder list.
const chipIcons = <String, IconData>{
  'all': Icons.forum_outlined,
  'personal': Icons.person_outline_rounded,
  'transactions': Icons.account_balance_wallet_outlined,
  'bills': Icons.receipt_long_outlined,
  'otp': Icons.password_rounded,
  'delivery': Icons.local_shipping_outlined,
  'promotional': Icons.sell_outlined,
  'government': Icons.account_balance_outlined,
  'others': Icons.more_horiz_rounded,
  'archived': Icons.archive_outlined,
  'drafts': Icons.edit_note_rounded,
  'scheduled': Icons.schedule_rounded,
  'starred': Icons.star_border_rounded,
  'bin': Icons.delete_outlined,
};

/// The notification buttons, their icons in the reorder list.
const buttonIcons = <String, IconData>{
  'copy': Icons.content_copy_rounded,
  'reply': Icons.reply_rounded,
  'details': Icons.open_in_new_rounded,
  'delivered': Icons.local_shipping_outlined,
  'read': Icons.done_all_rounded,
  'delete': Icons.delete_outlined,
  'block': Icons.block_rounded,
};

/// Entries of the category row that are places, not sorts of message.
const folderChips = {'archived', 'drafts', 'scheduled', 'starred', 'bin'};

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
