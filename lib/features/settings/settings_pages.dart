import '../../core/format/format.dart';
import '../safety/safety_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/motion/motion.dart';
import '../../core/settings/setting_def.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/breakpoints.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/settings_anchor.dart';
import 'setting_rows.dart';
import 'setting_sheets.dart';
import 'settings_model.dart';
import 'swipe_picture.dart';

/// The shared header over a scrolling column. A column, not a lazy list: pages
/// are short, and a search hit has to be built to be scrolled to.
class SettingsFrame extends StatelessWidget {
  const SettingsFrame({super.key, required this.title, this.parent, this.highlight, required this.children});

  final String title;

  /// The page this one is inside, said under the title.
  final String? parent;
  final String? highlight;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SettingsHighlight(
      rowId: highlight,
      child: MsgHeaderPage(
        header: MsgAppBar(showBack: true, title: title, subtitle: parent),
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            MsgSpace.screenMargin,
            0,
            MsgSpace.screenMargin,
            MsgSpace.xxl + systemNavBarInset(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [MsgHeaderPage.gap(), const SizedBox(height: MsgSpace.xs), ...children],
          ),
        ),
      ),
    ),
  );
}

/// Board `Settings`, with its search in the header (boards `SettingsSearch`).
class SettingsIndexPage extends StatefulWidget {
  const SettingsIndexPage({super.key});

  @override
  State<SettingsIndexPage> createState() => _SettingsIndexPageState();
}

class _SettingsIndexPageState extends State<SettingsIndexPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: MsgHeaderPage(
        header: MsgAppBar(
          showBack: true,
          title: 'Settings',
          search: MsgHeaderSearch(controller: _search, hint: 'Search settings', onChanged: (_) {}),
        ),
        body: CustomScrollView(
          slivers: [
            MsgHeaderPage.sliverGap(),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.xs, MsgSpace.screenMargin, 0),
              // The pages and what was found turn into each other. Both are short, so no lazy list.
              sliver: SliverToBoxAdapter(
                // Typing rebuilds what is under the header, and nothing else.
                child: ListenableBuilder(
                  listenable: _search,
                  builder: (context, _) {
                    final query = _search.text.trim();
                    return MsgReveal(
                      child: query.isNotEmpty
                          ? _SearchHits(key: const ValueKey('hits'), query)
                          : const _Index(key: ValueKey('index')),
                    );
                  },
                ),
              ),
            ),
            SliverToBoxAdapter(child: SizedBox(height: MsgSpace.xxl + systemNavBarInset(context))),
          ],
        ),
      ),
    );
  }
}

/// The pages, in board order.
class _Index extends StatelessWidget {
  const _Index({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final MapEntry(key: group, value: pages) in settingsIndex.entries)
        _Block(
          title: group.startsWith('_') ? null : group,
          children: [
            for (final MapEntry(key: name, value: info) in pages.entries)
              RowShell(
                icon: info.icon,
                label: name,
                line: info.line,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push(info.route ?? Routes.settingsPage(name)),
              ),
          ],
        ),
    ],
  );
}

/// What the header search found: the row, its page, and a tap to go there.
class _SearchHits extends ConsumerWidget {
  const _SearchHits(this.query, {super.key});
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hiddenSettingsProvider);
    final hits = [
      for (final d in ref.watch(catalogProvider).search(query))
        if (!hidden.contains(d.key)) d,
    ];
    final pages = pagesFor(query);
    // As the words are typed, one list of rows turns into the next.
    return MsgReveal(
      child: hits.isEmpty && pages.isEmpty
          ? const MsgEmptyState(
              key: ValueKey('none'),
              icon: Icons.search_off_rounded,
              title: 'No matches',
              description: 'Try another word, like sound, SIM or backup.',
            )
          : MsgGroup(
              key: ValueKey([for (final p in pages) p.key, for (final d in hits) d.key].join()),
              children: [
                for (final MapEntry(key: name, value: info) in pages)
                  RowShell(
                    key: ValueKey(name),
                    icon: info.icon,
                    label: name,
                    line: info.line,
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push(info.route!),
                  ),
                for (final d in hits)
                  RowShell(
                    key: ValueKey(d.key),
                    icon: rowIcons[d.key],
                    label: d.label,
                    line: d.pagePath.join(', '),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push(Routes.settingsPage(d.page, highlight: d.key)),
                  ),
              ],
            ),
    );
  }
}

/// Any page of the table: its groups of rows.
class SettingsGenericPage extends ConsumerWidget {
  const SettingsGenericPage(this.page, {super.key, this.highlight});
  final String page;
  final String? highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = groupsOn(ref.watch(catalogProvider), page, ref.watch(hiddenSettingsProvider));
    return SettingsFrame(
      title: page,
      highlight: highlight,
      children: [
        for (final MapEntry(key: group, value: rows) in groups.entries)
          _Block(
            title: group.startsWith('_') ? null : group,
            children: [for (final d in rows) SettingsAnchor(d.key, child: SettingRow(d))],
          ),
        if (pageNotes[page] case final note?) MsgInfoLine(text: note),
        if (page == 'Backup') const _BackupNotes(),
      ],
    );
  }
}

/// Board `Backup`: what the two rows do, and when the last file was written.
class _BackupNotes extends ConsumerWidget {
  const _BackupNotes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ms = ref.watch(backupProvider.select((s) => s.valueOrNull?.lastExportMs ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MsgSpace.screenMargin,
      children: [
        const MsgInfoLine(
          icon: Icons.chat_outlined,
          text: 'Export saves every SMS and MMS on this phone, except OTP messages unless you add them.',
        ),
        const MsgInfoLine(text: 'Restore opens a Messages backup or an SMS Backup & Restore file. We detect which one it is.'),
        MsgReveal(
          child: MsgInfoLine(
            key: ValueKey(ms),
            icon: Icons.history_rounded,
            text: 'Last export: ${ms == 0 ? 'never' : formatDay(ms)}',
          ),
        ),
      ],
    );
  }
}

/// Board `SetChips`: drag to reorder, switch to hide, one always stays.
class ChipsPage extends ConsumerWidget {
  const ChipsPage({super.key, this.highlight});
  final String? highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final def = ref.watch(catalogProvider)['home.chips'];
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return SettingsFrame(
      title: def.label,
      highlight: highlight,
      children: [
        Text('Drag to reorder. At least one category stays on.', style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: MsgSpace.lg),
        _OrderCard(def, icons: chipIcons, free: folderChips),
        const SizedBox(height: MsgSpace.lg),
        const MsgInfoLine(text: 'Bills and Government stay hidden until their first message.'),
        const SizedBox(height: MsgSpace.md),
        const MsgInfoLine(
          icon: Icons.swipe_outlined,
          text: "Swipe actions don't work in Recycle bin, Archived, Drafts, Scheduled and Starred.",
        ),
      ],
    );
  }
}

/// Which buttons a notification gets, and in what order.
class ButtonsPage extends ConsumerWidget {
  const ButtonsPage({super.key, this.highlight});
  final String? highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final def = ref.watch(catalogProvider)['notify.buttons'];
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return SettingsFrame(
      title: def.label,
      highlight: highlight,
      children: [
        Text('Drag to reorder. At least one button stays on.', style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: MsgSpace.lg),
        _OrderCard(def, icons: buttonIcons),
        const SizedBox(height: MsgSpace.lg),
        const MsgInfoLine(text: 'Android shows up to 3 buttons. A notification gets the first ones here that fit the message.'),
        const SizedBox(height: MsgSpace.md),
        const MsgInfoLine(
          icon: Icons.delete_outlined,
          text: 'Delete can be undone from the notification for 10 seconds, also when the recycle bin is off.',
        ),
      ],
    );
  }
}

/// A card of the options of an `order` setting: drag to reorder, switch to hide, one always stays.
class _OrderCard extends ConsumerWidget {
  const _OrderCard(this.def, {required this.icons, this.free = const {}});
  final SettingDef def;
  final Map<String, IconData> icons;

  /// Ids that don't count towards the one that must stay on.
  final Set<String> free;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = (ref.watch(settingProvider(def.key)) as List).cast<String>();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final shown = values.where((c) => !c.startsWith('-') && !free.contains(c)).length;

    void save(List<String> next) => writeSetting(context, ref, def.key, next);

    return Material(
      color: cs.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: MsgShape.cardR,
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: ReorderableListView.builder(
        shrinkWrap: true,
        primary: false,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        itemCount: values.length,
        onReorderItem: (from, to) {
          MsgHaptics.tick();
          final next = [...values];
          next.insert(to, next.removeAt(from));
          save(next);
        },
        itemBuilder: (context, i) {
          final on = !values[i].startsWith('-');
          final id = on ? values[i] : values[i].substring(1);
          final option = def.options.firstWhere((o) => o.value == id);
          final label = option.label;
          return DecoratedBox(
            key: ValueKey(id),
            decoration: BoxDecoration(
              border: i == 0 ? null : Border(top: BorderSide(color: cs.outlineVariant)),
            ),
            child: Row(
              children: [
                ReorderableDragStartListener(
                  index: i,
                  child: Semantics(
                    label: 'Move $label',
                    child: const SizedBox.square(
                      dimension: MsgSpace.tapTarget,
                      child: Icon(Icons.drag_indicator_rounded),
                    ),
                  ),
                ),
                if (!wordsNeedRoom(context)) ...[Icon(icons[id]), const SizedBox(width: MsgSpace.md)],
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: option.sub == null ? 0 : MsgSpace.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(label, style: tt.titleMedium),
                        if (option.sub case final sub?) Text(
                            sub,
                            style: tt.bodyMedium!.copyWith(
                              color: option.all ? cs.primary : cs.onSurfaceVariant,
                              fontWeight: option.all ? FontWeight.w500 : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.sm),
                  child: Semantics(
                    label: 'Show $label',
                    child: Switch(
                      value: on,
                      onChanged: on && shown == 1 && !free.contains(id)
                          ? null
                          : (v) {
                              MsgHaptics.tick();
                              save([...values]..[i] = v ? id : '-$id');
                            },
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Board `SetSwipeActions`: a picture of each swipe, which follows the choice.
class SwipePage extends ConsumerWidget {
  const SwipePage({super.key, this.highlight});
  final String? highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cat = ref.watch(catalogProvider);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    Widget card(SettingDef d) {
      final value = ref.watch(settingProvider(d.key)) as String;
      return Padding(
        padding: const EdgeInsets.only(bottom: MsgSpace.xl),
        child: SettingsAnchor(
          d.key,
          child: MsgGroup(
            children: [
              Padding(
                padding: const EdgeInsets.all(MsgSpace.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: MsgSpace.md,
                  children: [
                    MsgReveal(child: SwipePicture(key: ValueKey(value), action: value, right: d.key == 'home.swipeRight')),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(d.label, style: tt.titleMedium!.copyWith(color: cs.onSurface)),
                              MsgReveal(
                                axis: Axis.horizontal,
                                alignment: Alignment.centerLeft,
                                child: Text(key: ValueKey(value), d.display(value), style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget),
                          ),
                          onPressed: () =>
                              chooseSetting(context, ref, d, (v) => writeSetting(context, ref, d.key, v)),
                          child: Text('Change', semanticsLabel: 'Change ${d.label.toLowerCase()}'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SettingsFrame(
      title: 'Swipe actions',
      highlight: highlight,
      children: [
        card(cat['home.swipeRight']),
        card(cat['home.swipeLeft']),
        const MsgInfoLine(text: 'Every swipe can be undone.'),
        const SizedBox(height: MsgSpace.md),
        const MsgInfoLine(
          icon: Icons.delete_outlined,
          text: 'In Recycle bin, Archived, Drafts, Scheduled and Starred, swiping does nothing.',
        ),
      ],
    );
  }
}

/// One card of rows with its heading, 20 dp above the next as on the boards.
class _Block extends StatelessWidget {
  const _Block({this.title, required this.children});
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: MsgSpace.screenMargin),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [if (title != null) MsgSectionHeader(title: title!), MsgGroup(children: children)],
    ),
  );
}
