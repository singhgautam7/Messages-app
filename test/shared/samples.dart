// Every shared widget once, for the goldens and the large-font test.
import 'package:flutter/material.dart';
import 'package:messages/core/theme/app_theme.dart';
import 'package:messages/shared/widgets/animated_amount.dart';
import 'package:messages/shared/widgets/app_button.dart';
import 'package:messages/shared/widgets/app_icon_button.dart';
import 'package:messages/shared/widgets/category_icon.dart';
import 'package:messages/shared/widgets/error_banner.dart';
import 'package:messages/shared/widgets/horizontal_fade_wrapper.dart';
import 'package:messages/shared/widgets/msg_app_bar.dart';
import 'package:messages/shared/widgets/msg_bar_chart.dart';
import 'package:messages/shared/widgets/msg_bottom_sheet.dart';
import 'package:messages/shared/widgets/msg_button_group.dart';
import 'package:messages/shared/widgets/msg_chips.dart';
import 'package:messages/shared/widgets/msg_empty_state.dart';
import 'package:messages/shared/widgets/msg_extended_fab.dart';
import 'package:messages/shared/widgets/msg_form_widgets.dart';
import 'package:messages/shared/widgets/msg_list.dart';
import 'package:messages/shared/widgets/msg_menu.dart';
import 'package:messages/shared/widgets/msg_progress.dart';
import 'package:messages/shared/widgets/msg_search_filter_bar.dart';
import 'package:messages/shared/widgets/msg_search_pill.dart';
import 'package:messages/shared/widgets/msg_segmented_control.dart';
import 'package:messages/shared/widgets/msg_shape_loader.dart';
import 'package:messages/shared/widgets/msg_skeleton.dart';
import 'package:messages/shared/widgets/person_avatar.dart';
import 'package:messages/shared/widgets/select_field.dart';
import 'package:messages/shared/widgets/settings_anchor.dart';
import 'package:messages/shared/widgets/settings_choice_sheet.dart';
import 'package:messages/shared/widgets/settings_section.dart';
import 'package:messages/shared/widgets/settings_widgets.dart';
import 'package:messages/shared/widgets/sheet_button_section.dart';
import 'package:messages/shared/widgets/timed_snackbar.dart';

Widget _col(List<Widget> c, {double gap = 12}) =>
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: gap, children: c);

/// Widgets laid out inside a padded column.
final Map<String, Widget Function()> boxSamples = {
  'buttons': () => _col([
        for (final t in AppButtonType.values)
          AppButton(label: 'Button ${t.name}', type: t, onPressed: () {}),
        const AppButton(label: 'Disabled', type: AppButtonType.primary),
        AppButton(label: 'Copy code', icon: Icons.copy_rounded, height: 40, onPressed: () {}),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in AppIconButtonKind.values)
            AppIconButton(icon: Icons.share_rounded, semanticLabel: k.name, kind: k, onPressed: () {}),
          MsgFilterButton(onPressed: () {}, active: true),
          MsgViewModeButton<int>(
              value: 0, options: const [(0, Icons.view_list_rounded, 'List')], onChanged: (_) {}),
        ]),
      ]),
  'button_group_and_segmented': () => _col([
        MsgButtonGroup<int>(
          options: const [
            MsgButtonOption(value: 0, label: 'System'),
            MsgButtonOption(value: 1, label: 'Light'),
            MsgButtonOption(value: 2, label: 'Dark'),
          ],
          selected: 1,
          onChanged: (_) {},
        ),
        MsgSegmentedControl<int>(
            values: const [0, 1, 2], labels: const ['Day', 'Week', 'Month'], selected: 0, onSelected: (_) {}),
      ]),
  'chips': () => _col([
        Wrap(spacing: 8, children: [
          MsgChip(label: 'All', badge: '10', onTap: () {}),
          MsgChip(label: 'Personal', badge: '2', selected: true, emphasis: true, showCheck: false, onTap: () {}),
          MsgChip(label: 'Unread only', selected: true, onTap: () {}),
          MsgChip(label: 'Delivery', icon: Icons.local_shipping_rounded, onTap: () {}),
          MsgDropdownChip<int>(
              value: 0,
              options: const [MsgDropdownOption(0, 'Newest'), MsgDropdownOption(1, 'Oldest')],
              onChanged: (_) {}),
        ]),
        HorizontalFadeWrapper(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(spacing: 8, children: [
              for (final l in ['All', 'Personal', 'Transactions', 'OTP', 'Delivery', 'Promotional'])
                MsgChip(label: l, onTap: () {}),
            ]),
          ),
        ),
      ]),
  'list': () => _col([
        const MsgSectionHeader(title: 'Sorting', trailing: MsgSectionAction(label: 'Edit')),
        MsgGroup(children: [
          MsgListRow(
              title: 'Sender rules',
              subtitle: '4 rules',
              leading: const MsgIconTile(icon: Icons.rule_rounded),
              trailing: const MsgChevron(),
              onTap: () {}),
          MsgGroupRow(icon: Icons.shield_rounded, title: 'Privacy', subtitle: 'App lock, previews', onTap: () {}),
        ]),
        const MsgCard(child: Text('A card')),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in MsgTone.values) MsgPill(label: t.name, tone: t),
        ]),
        MsgStatusBanner(
            icon: Icons.sms_failed_rounded,
            title: 'Messages is not your SMS app',
            body: 'New texts go elsewhere.',
            actionLabel: 'Make default',
            onAction: () {}),
        const MsgInfoLine(text: 'From bank SMS.'),
      ]),
  'search_pill': () => MsgSearchPill(
      controller: TextEditingController(text: 'BlueKart'), hint: 'Search', onChanged: (_) {}, autofocus: false),
  'progress_loaders': () => _col([
        for (final s in MsgProgressState.values) MsgLinearProgress(value: .6, state: s),
        const Row(spacing: 16, children: [MsgRingProgress(value: .63, child: Text('63')), MsgShapeLoader()]),
        const MsgSkeleton(height: 16, width: 200),
        const MsgSkeleton(height: 56),
      ]),
  'rolling_text': () => const AnimatedValueText(
      value: 2450, text: '−₹2,450', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600)),
  'empty_state': () => MsgEmptyState(
      icon: Icons.forum_rounded,
      title: 'No personal chats yet',
      description: 'Messages from people and saved contacts land here.',
      actionLabel: 'New message',
      onAction: () {}),
  'forms': () => _col([
        MsgSelectCard(title: 'Merge', subtitle: 'Adds the backup to what is here', selected: true, onTap: () {}),
        MsgSelectCard(title: 'Replace', subtitle: 'Removes what is here first', selected: false, onTap: () {}),
        SelectField<int>(
          label: 'Restore',
          value: 0,
          options: const [SelectOption(0, 'Merge', 'Adds the backup to what is here')],
          onChanged: (_) {},
        ),
      ]),
  'settings_rows': () => _col([
        const SettingsSectionLabel(label: 'Appearance'),
        SettingsCard(children: [
          SettingsTile(icon: Icons.palette_rounded, label: 'Theme', subtitle: 'Airmail', onTap: () {}),
          SettingsTile(icon: Icons.delete_outline_rounded, label: 'Empty the bin', destructive: true, onTap: () {}),
        ]),
        SettingsBlock(title: 'Home', children: [
          SettingsAnchor('a', child: SettingsTile(icon: Icons.swipe_rounded, label: 'Swipe actions', onTap: () {})),
        ]),
        SettingsCardSelector<int>(
          options: const [
            SelectorOption(value: 0, label: 'Auto', icon: Icons.brightness_auto_rounded),
            SelectorOption(value: 1, label: 'Light', icon: Icons.light_mode_rounded),
          ],
          selectedValue: 0,
          onSelected: (_) {},
        ),
      ]),
  'bar_chart': () => Builder(
        builder: (c) => MsgBarChart(
          bars: [for (var i = 0; i < 7; i++) MsgBar('${i + 1}', [(i + 1) * 4.0])],
          colors: [Theme.of(c).colorScheme.primary],
          selected: 3,
          formatAxis: (v) => '${v.round()}',
        ),
      ),
  'error_banner': () => _col([
        ErrorBanner(
          tone: ErrorBannerTone.warning,
          message: 'Messages needs the SMS permission to show your texts.',
          actions: [ErrorBannerAction('Allow', () {}), ErrorBannerAction('Not now', () {})],
        ),
        ErrorBanner(
          title: 'Not sent.',
          message: 'No signal on SIM 1.',
          actions: [ErrorBannerAction('Retry', () {}, icon: Icons.refresh_rounded)],
        ),
      ]),
  'avatars_and_kinds': () => Builder(builder: (c) {
        final t = c.msg;
        return _col([
          const Wrap(spacing: 8, runSpacing: 8, children: [
            PersonAvatar(senderKey: '+919800000001', name: 'Meera'),
            PersonAvatar(senderKey: '+919800000002', name: 'Ravi Kumar'),
            PersonAvatar(senderKey: '+919800000003', name: 'Amma'),
            PersonAvatar(senderKey: '+919800000004', name: '+91 98000 00004'),
            PersonAvatar(senderKey: 'VM-SHOPZY', name: 'VM-SHOPZY', icon: Icons.storefront_rounded),
          ]),
          Wrap(spacing: 8, children: [
            CategoryIcon(icon: Icons.south_west_rounded, color: t.onMoneyInContainer, container: t.moneyInContainer),
            CategoryIcon(icon: Icons.north_east_rounded, color: t.onMoneyOutContainer, container: t.moneyOutContainer),
            CategoryIcon(icon: Icons.local_shipping_rounded, color: t.onDeliveryContainer, container: t.deliveryContainer),
            CategoryIcon(icon: Icons.password_rounded, color: t.onOtpContainer, container: t.otpContainer),
            CategoryIcon(icon: Icons.gpp_maybe_rounded, color: t.onScamContainer, container: t.scamContainer),
          ]),
        ]);
      }),
  'sheet_buttons': () => SheetButtonSection(
        padding: EdgeInsets.zero,
        actions: [
          SheetAction(label: 'Cancel', onPressed: () {}),
          SheetAction(label: 'The whole chat', destructive: true, onPressed: () {}),
        ],
        primary: SheetAction(label: 'Only the Promotional messages', onPressed: () {}),
      ),
};

/// A full page under a [MsgHeaderPage] with a folding button.
class HomeSample extends StatelessWidget {
  const HomeSample({
    super.key,
    this.tall = true,
    this.mode,
    this.position = MsgFabPosition.right,
    this.controller,
  });

  final bool tall;
  final FloatingHeaderMode? mode;
  final MsgFabPosition position;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => MsgFabScroll(
        child: Scaffold(
          floatingActionButtonLocation: msgFabLocation,
          floatingActionButton: MsgExtendedFab(
              icon: Icons.edit_square, label: 'New message', position: position, onPressed: () {}),
          body: MsgHeaderPage(
            mode: mode,
            header: MsgAppBar(
              title: 'Messages',
              tall: tall,
              search: MsgHeaderSearch(controller: TextEditingController(), onChanged: (_) {}),
              actions: [AppIconButton(icon: Icons.person_rounded, semanticLabel: 'Profile', onPressed: () {})],
            ),
            body: CustomScrollView(
              controller: controller,
              slivers: [
                MsgHeaderPage.sliverGap(),
                SliverList.builder(
                  itemCount: 30,
                  itemBuilder: (_, i) => MsgListRow(
                    title: 'Sender $i',
                    subtitle: 'Bring curd on the way home',
                    leading: PersonAvatar(senderKey: '$i', name: 'Sender $i'),
                    onTap: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Overlays: how to open each over an empty page.
final Map<String, Future<void> Function(BuildContext)> overlaySamples = {
  'sheet': (c) => showMsgSheet<void>(
        c,
        builder: (_) => MsgBottomSheet(
          title: 'Delete VM-SHOPZY-P?',
          actions: boxSamples['sheet_buttons']!(),
          child: const Text('Deleted messages stay in the recycle bin for 30 days.'),
        ),
      ),
  'choice_sheet': (c) => showMsgSheet<void>(
        c,
        builder: (_) => SettingsChoiceSheet<int>(
          title: 'Header',
          choices: const [
            SettingsChoice(value: 0, label: 'Tall', icon: Icons.vertical_align_top_rounded),
            SettingsChoice(value: 1, label: 'Normal', icon: Icons.remove_rounded, subtitle: 'One line'),
          ],
          selectedValue: 0,
          onSelected: (_) {},
        ),
      ),
  'menu': (c) => showMsgMenu<int>(context: c, entries: const [
        MsgMenuEntry(value: 0, label: 'Select', icon: Icons.checklist_rounded),
        MsgMenuEntry(value: 1, label: 'Mark all as read', icon: Icons.done_all_rounded, selected: true),
        MsgMenuEntry.divider(),
        MsgMenuEntry(value: 2, label: 'Delete', icon: Icons.delete_outline_rounded, destructive: true),
      ]),
  'snackbar': (c) async => showMsgSnackBar(c, 'Desk lamp marked as delivered',
      actionLabel: 'Undo', onAction: () {}),
};

/// Full pages that bring their own Scaffold.
final Map<String, Widget Function()> pageSamples = {
  'form_scaffold': () => MsgFormScaffold(
        appBar: const MsgAppBar(title: 'Add rule', showBack: true, closeIcon: true),
        body: const Text('When a message arrives'),
        bottomAction: AppButton(label: 'Save', type: AppButtonType.primary, fullWidth: true, onPressed: () {}),
      ),
  'settings_frame': () => SettingsPageFrame(title: 'Appearance', children: [boxSamples['settings_rows']!()]),
};
