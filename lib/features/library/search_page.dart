import '../../core/motion/motion.dart';
import '../../shared/widgets/msg_ink_well.dart';
import 'dart:async';

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/events.dart';
import '../../core/format/format.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_chips.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/msg_search_pill.dart';
import '../../shared/widgets/settings_section.dart';
import '../home/chip_bar.dart' show chipLabels;
import '../chat/widgets/grow.dart';
import '../home/home_providers.dart';
import 'lists.dart';

/// The filters of one search. A null or false one is off.
@immutable
class Filters {
  const Filters({
    this.sender,
    this.date,
    this.from,
    this.to,
    this.chip,
    this.incoming,
    this.sim,
    this.unread = false,
    this.starred = false,
    this.hasLink = false,
    this.hasAttachment = false,
    this.bank,
    this.tracking,
  });
  final SenderEntry? sender;
  final String? bank;
  final String? tracking;

  /// What the chip says, and the range in ms.
  final (String, int, int)? date;
  final double? from;
  final double? to;
  final Chip? chip;
  final bool? incoming;
  final int? sim;
  final bool unread;
  final bool starred;
  final bool hasLink;
  final bool hasAttachment;

  Filters copyWith({
    SenderEntry? Function()? sender,
    (String, int, int)? Function()? date,
    (double?, double?)? amount,
    Chip? Function()? chip,
    bool? Function()? incoming,
    int? Function()? sim,
    bool? unread,
    bool? starred,
    bool? hasLink,
    bool? hasAttachment,
    String? Function()? bank,
    String? Function()? tracking,
  }) => Filters(
    sender: sender == null ? this.sender : sender(),
    date: date == null ? this.date : date(),
    from: amount == null ? from : amount.$1,
    to: amount == null ? to : amount.$2,
    chip: chip == null ? this.chip : chip(),
    incoming: incoming == null ? this.incoming : incoming(),
    sim: sim == null ? this.sim : sim(),
    unread: unread ?? this.unread,
    starred: starred ?? this.starred,
    hasLink: hasLink ?? this.hasLink,
    hasAttachment: hasAttachment ?? this.hasAttachment,
    bank: bank == null ? this.bank : bank(),
    tracking: tracking == null ? this.tracking : tracking(),
  );

  bool get any =>
      sender != null || date != null || from != null || to != null || chip != null || incoming != null || sim != null ||
      unread || starred || hasLink || hasAttachment || bank != null || tracking != null;

  SearchQuery query(String text) => SearchQuery(
    text: text,
    chatId: sender?.chatId,
    fromMs: date?.$2,
    toMs: date?.$3,
    amountFrom: from,
    amountTo: to,
    chip: chip,
    incoming: incoming,
    simSlot: sim,
    unread: unread,
    starred: starred,
    hasLink: hasLink,
    hasAttachment: hasAttachment,
    bank: bank,
    tracking: tracking,
  );
}

class _Results {
  const _Results(this.senders, this.rows, this.cursor, this.total);
  final List<SenderEntry> senders;
  final List<Found> rows;
  final String? cursor;
  final int total;
}

/// Boards SearchStart, SearchResults, SearchFilter, SearchNone and SearchIndexing.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key, this.starred = false});

  /// Opened from Starred.
  final bool starred;

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

/// The wait after a keystroke. With the query it stays under 150 ms.
const kSearchDebounce = Duration(milliseconds: 60);

class _SearchPageState extends ConsumerState<SearchPage> {
  final _text = TextEditingController();
  late Filters _filters = Filters(starred: widget.starred);
  Timer? _wait;
  _Results? _found;
  List<String> _history = const [];

  /// Numbers the searches, so that a slow one can't replace a newer one.
  var _ask = 0;
  var _more = false;

  /// Results fade in when they come to an empty page, the start page when it comes back.
  bool _fresh = false, _left = false;

  /// History rows on their way out.
  final _gone = <String>{};

  /// The filters that were on at the last build of the chips.
  Set<IconData>? _on;

  bool get _keeps => ref.read(settingProvider('home.searchHistory')) == true;
  bool get _idle => _text.text.trim().isEmpty && !_filters.any;

  @override
  void initState() {
    super.initState();
    _readHistory();
    if (widget.starred) _search();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _readHistory() async {
    final api = ref.read(chatsApiProvider);
    if (!_keeps) return api.removeSearch(null);
    final history = await api.searchHistory();
    if (mounted) setState(() => _history = history);
  }

  void _typed(String _) {
    _wait?.cancel();
    // What is on its way is stale from this keystroke on.
    _ask++;
    if (_idle) {
      setState(() => _found = null);
      return;
    }
    _wait = Timer(kSearchDebounce, _search);
  }

  Future<void> _search() async {
    final ask = ++_ask;
    if (_idle) {
      setState(() => _found = null);
      return;
    }
    final text = _text.text.trim();
    final (messages, senders) = await (
      ref.read(threadApiProvider).search(_filters.query(text), null, 30),
      _filters.sender == null ? ref.read(chatsApiProvider).senders(text) : Future.value(<SenderEntry>[]),
    ).wait;
    if (!mounted || ask != _ask) return;
    _left = true;
    if (_found == null || _found!.rows.isEmpty) {
      _fresh = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _fresh = false);
    }
    setState(() => _found = _Results(senders, messages.rows, messages.cursor, messages.total ?? messages.rows.length));
  }

  Future<void> _next() async {
    final found = _found;
    if (_more || found?.cursor == null) return;
    _more = true;
    final ask = _ask;
    final page = await ref.read(threadApiProvider).search(_filters.query(_text.text.trim()), found!.cursor, 30);
    _more = false;
    if (!mounted || ask != _ask) return;
    setState(() => _found = _Results(found.senders, [...found.rows, ...page.rows], page.cursor, found.total));
  }

  /// A result was opened, or the keyboard's search was pressed.
  void _remember() {
    final text = _text.text.trim();
    if (text.isNotEmpty && _keeps) ref.read(chatsApiProvider).addSearch(text).then((_) => _readHistory());
  }

  void _set(Filters filters) {
    setState(() => _filters = filters);
    _search();
  }

  void _clear() {
    _text.clear();
    _set(const Filters());
  }

  Future<void> _open(int chatId, [int? messageId]) async {
    _remember();
    await context.push<void>(Routes.chat(chatId, messageId: messageId));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final found = _found;
    final sorting = importing(ref.watch(importProvider));
    final words = searchWords(_text.text);
    final showFilters = !_idle;
    final nothing = found != null && found.rows.isEmpty && found.senders.isEmpty;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(MsgSpace.lg, 10, MsgSpace.lg, MsgSpace.sm),
              child: Row(
                spacing: MsgSpace.xs,
                children: [
                  AppIconButton(
                    icon: Icons.arrow_back_rounded,
                    semanticLabel: 'Back',
                    onPressed: () => context.pop(),
                  ),
                  Expanded(
                    child: MsgSearchPill(
                      controller: _text,
                      hint: 'Search messages',
                      onChanged: _typed,
                      interceptBack: false,
                      onSubmitted: (_) => _remember(),
                    ),
                  ),
                ],
              ),
            ),
            MsgReveal(
              child: !showFilters
                  ? null
                  : SizedBox(
                      height: 48,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
                        children: _chips(),
                      ),
                    ),
            ),
            Expanded(
              child: CustomScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverToBoxAdapter(
                    child: MsgReveal(
                      child: !sorting
                          ? null
                          : const Padding(
                              padding: EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.sm, MsgSpace.screenMargin, 0),
                              child: MsgInfoLine(icon: Icons.hourglass_empty_rounded, text: 'Still indexing older messages.'),
                            ),
                    ),
                  ),
                  if (_idle)
                    SliverToBoxAdapter(
                      child: StaggeredEntrance(key: const ValueKey('start'), index: 0, animate: _left, child: _start(context)),
                    ),
                  if (nothing) SliverToBoxAdapter(child: _NoMatches(onClear: _clear)),
                  if (!_idle && found != null && found.senders.isNotEmpty) ...[
                    _title('Senders'),
                    SliverList.builder(
                      itemCount: found.senders.length,
                      itemBuilder: (context, i) {
                        final s = found.senders[i];
                        return StaggeredEntrance(
                          key: ValueKey(s.chatId),
                          index: i,
                          animate: _fresh,
                          child: _ResultRow(
                            sender: s,
                            title: s.title,
                            text: s.address,
                            words: words,
                            onTap: () => _open(s.chatId),
                          ),
                        );
                      },
                    ),
                  ],
                  if (!_idle && found != null && found.rows.isNotEmpty) ...[
                    _title('Messages', '${formatCount(found.total)} found'),
                    SliverList.builder(
                      itemCount: found.rows.length,
                      itemBuilder: (context, i) {
                        if (i >= found.rows.length - 10) Future.microtask(_next);
                        final f = found.rows[i];
                        return StaggeredEntrance(
                          key: ValueKey(f.message.id),
                          index: i,
                          // ponytail: only a screenful; a row further down arrives by scrolling.
                          animate: _fresh && i < 8,
                          child: _ResultRow(
                            sender: f.from,
                            title: f.from.title,
                            date: formatRowDate(f.message.timeMs, now: ref.watch(clockProvider)()),
                            text: f.message.text,
                            words: words,
                            onTap: () => _open(f.from.chatId, f.message.id),
                          ),
                        );
                      },
                    ),
                  ],
                  SliverToBoxAdapter(child: SizedBox(height: MsgSpace.xl + MediaQuery.paddingOf(context).bottom)),
                ],
              ),
            ),
          ],
        ),
      ),
      backgroundColor: cs.surface,
    );
  }

  Widget _title(String text, [String? right]) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.sm, MsgSpace.screenMargin, 0),
      child: Row(
        children: [
          Expanded(child: SettingsSectionLabel(label: text)),
          if (right != null)
            MsgReveal(
              alignment: Alignment.centerRight,
              child: Text(
                right,
                key: ValueKey(right),
                style: Theme.of(context).textTheme.bodySmall!
                    .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    ),
  );

  /// The filter chips and the recent searches (board SearchStart).
  Widget _start(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: MsgSpace.sm),
          const SettingsSectionLabel(label: 'Filters'),
          Wrap(spacing: MsgSpace.sm, children: _chips(start: true)),
          MsgReveal(
            child: _history.isEmpty || ref.watch(settingProvider('home.searchHistory')) != true
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: MsgSpace.md),
                      Row(
                        children: [
                          const Expanded(child: SettingsSectionLabel(label: 'Recent')),
                          AppButton(
                            label: 'Clear all',
                            type: AppButtonType.text,
                            height: 48,
                            onPressed: () async {
                              await ref.read(chatsApiProvider).removeSearch(null);
                              if (mounted) setState(() => _history = const []);
                            },
                          ),
                        ],
                      ),
                      SettingsCard(
                        children: [
                          for (final (i, q) in _history.indexed)
                            Grow(
                              key: ValueKey(q),
                              axis: Axis.vertical,
                              animateIn: false,
                              present: !_gone.contains(q),
                              onGone: () => _forget(q),
                              child: Column(
                                children: [
                                  if (i > 0) Divider(height: 1, thickness: 1, color: cs.outlineVariant),
                                  MsgListRow(
                                    leading: Icon(Icons.history_rounded, color: cs.onSurfaceVariant),
                                    title: q,
                                    minHeight: 52,
                                    onTap: () {
                                      _text.text = q;
                                      _search();
                                    },
                                    trailing: AppIconButton(
                                      icon: Icons.close_rounded,
                                      semanticLabel: 'Remove $q',
                                      size: 36,
                                      onPressed: () async {
                                        await ref.read(chatsApiProvider).removeSearch(q);
                                        if (!mounted) return;
                                        if (!context.mounted || MsgMotion.levelOf(context) == MotionLevel.off) return _forget(q);
                                        setState(() => _gone.add(q));
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  void _forget(String q) => setState(() {
    _gone.remove(q);
    _history = [..._history]..remove(q);
  });

  /// The start screen has each filter's icon before it; over results a filter shows
  /// that it opens a list, or that a tap takes it off (boards SearchStart, SearchResults).
  List<Widget> _chips({bool start = false}) {
    final f = _filters;
    final sims = ref.watch(statusProvider.select((s) => s.valueOrNull?.sims ?? 1));
    // On, label, tap, icon, whether a tap opens something to pick from.
    final chips = <(bool, String, VoidCallback, IconData, bool)>[
      (f.sender != null, f.sender?.title ?? 'Sender', _pickSender, Icons.person_outline_rounded, true),
      (f.date != null, f.date?.$1 ?? 'Date', _pickDate, Icons.event_outlined, true),
      (f.from != null || f.to != null, amountLabel(f.from, f.to), _pickAmount, Icons.payments_outlined, true),
      (f.chip != null, f.chip == null ? 'Category' : chipLabels[f.chip]!, _pickChip, Icons.category_outlined, true),
      (f.bank != null, f.bank ?? 'Bank', _pickBank, Icons.account_balance_outlined, true),
      (
        f.incoming != null,
        switch (f.incoming) { null => 'In or Out', true => 'In', false => 'Out' },
        () => _set(f.copyWith(incoming: () => switch (f.incoming) { null => true, true => false, false => null })),
        Icons.swap_vert_rounded,
        true,
      ),
      if (sims > 1)
        (
          f.sim != null,
          f.sim == null ? 'SIM' : 'SIM ${f.sim}',
          () => _set(f.copyWith(sim: () => switch (f.sim) { null => 1, 1 => 2, _ => null })),
          Icons.sim_card_outlined,
          true,
        ),
      (f.unread, 'Unread', () => _set(f.copyWith(unread: !f.unread)), Icons.mark_chat_unread_outlined, false),
      (f.starred, 'Starred', () => _set(f.copyWith(starred: !f.starred)), Icons.star_border_rounded, false),
      (f.hasLink, 'Has link', () => _set(f.copyWith(hasLink: !f.hasLink)), Icons.link_rounded, false),
      (f.hasAttachment, 'Has attachment', () => _set(f.copyWith(hasAttachment: !f.hasAttachment)), Icons.attach_file_rounded, false),
      (f.tracking != null, f.tracking ?? 'Tracking ID', _pickTracking, Icons.inventory_2_outlined, true),
    ];
    // A filter that was just turned on or off grows into its new place.
    final was = _on;
    if (!start) _on = {for (final c in chips) if (c.$1) c.$4};
    // The ones that are on come first.
    return [
      for (final on in const [true, false])
        for (final (selected, label, tap, icon, picks) in chips)
          if (selected == on)
            _chip(
              key: ValueKey((icon, selected)),
              start: start,
              moved: !start && was != null && was.contains(icon) != selected,
              MsgChip(
                label: label,
                selected: selected,
                showCheck: false,
                compact: true,
                icon: start ? icon : null,
                iconColor: selected ? null : Theme.of(context).colorScheme.onSurfaceVariant,
                trailing: start ? null : (selected ? Icons.close_rounded : (picks ? Icons.expand_more_rounded : null)),
                onTap: tap,
              ),
            ),
    ];
  }

  Widget _chip(Widget chip, {required Key key, required bool start, required bool moved}) => start
      ? chip
      : Grow(
          key: key,
          animateIn: moved,
          child: Padding(padding: const EdgeInsets.only(right: MsgSpace.sm), child: Center(widthFactor: 1, child: chip)),
        );

  Future<void> _pickSender() async {
    if (_filters.sender != null) return _set(_filters.copyWith(sender: () => null));
    final picked = await showMsgSheet<SenderEntry>(context, builder: (_) => const _SenderSheet());
    if (picked != null && mounted) _set(_filters.copyWith(sender: () => picked));
  }

  Future<void> _pickBank() async {
    if (_filters.bank != null) return _set(_filters.copyWith(bank: () => null));
    final banks = await ref.read(threadApiProvider).searchBanks();
    if (!mounted) return;
    final picked = await showMsgSheet<String>(
      context,
      builder: (sheet) => MsgBottomSheet(
        title: 'Bank',
        child: banks.isEmpty
            ? const MsgInfoLine(text: 'No bank messages yet.')
            : MsgGroup(children: [for (final b in banks) MsgListRow(title: b, onTap: () => Navigator.of(sheet).pop(b))]),
      ),
    );
    if (picked != null && mounted) _set(_filters.copyWith(bank: () => picked));
  }

  Future<void> _pickTracking() async {
    if (_filters.tracking != null) return _set(_filters.copyWith(tracking: () => null));
    final picked = await showMsgSheet<String>(
      context,
      builder: (_) => _TrackingSheet(
        count: (id) async => (await ref.read(threadApiProvider).search(
          _filters.copyWith(tracking: () => id).query(_text.text.trim()),
          null,
          1,
        )).total ?? 0,
      ),
    );
    if (picked != null && mounted) _set(_filters.copyWith(tracking: () => picked));
  }

  Future<void> _pickChip() async {
    if (_filters.chip != null) return _set(_filters.copyWith(chip: () => null));
    final picked = await showMsgSheet<Chip>(context, builder: (_) => const _PickSheet('Category'));
    if (picked != null && mounted) _set(_filters.copyWith(chip: () => picked));
  }

  Future<void> _pickDate() async {
    if (_filters.date != null) return _set(_filters.copyWith(date: () => null));
    final now = ref.read(clockProvider)();
    final today = DateTime(now.year, now.month, now.day);
    int ms(DateTime d) => d.millisecondsSinceEpoch;
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final month = DateTime(now.year, now.month);
    final ranges = [
      ('Today', ms(today), ms(tomorrow)),
      ('Last 7 days', ms(DateTime(now.year, now.month, now.day - 6)), ms(tomorrow)),
      ('This month', ms(month), ms(tomorrow)),
      ('Last month', ms(DateTime(now.year, now.month - 1)), ms(month)),
    ];
    final picked = await showMsgSheet<int>(
      context,
      builder: (sheet) => MsgBottomSheet(
        title: 'Date',
        showClose: false,
        actions: AppButton(
          label: 'Choose dates',
          type: AppButtonType.text,
          fullWidth: true,
          onPressed: () => Navigator.of(sheet).pop(-1),
        ),
        child: Wrap(
          spacing: MsgSpace.sm,
          children: [
            for (final (i, r) in ranges.indexed)
              MsgChip(label: r.$1, showCheck: false, onTap: () => Navigator.of(sheet).pop(i)),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    if (picked >= 0) return _set(_filters.copyWith(date: () => ranges[picked]));
    final range = await showDateRangePicker(context: context, firstDate: DateTime(2000), lastDate: today);
    if (range == null || !mounted) return;
    final label = '${formatDate(ms(range.start), now: now)} to ${formatDate(ms(range.end), now: now)}';
    final end = DateTime(range.end.year, range.end.month, range.end.day + 1);
    _set(_filters.copyWith(date: () => (label, ms(range.start), ms(end))));
  }

  Future<void> _pickAmount() async {
    if (_filters.from != null || _filters.to != null) return _set(_filters.copyWith(amount: (null, null)));
    final picked = await showMsgSheet<(double?, double?)>(
      context,
      builder: (_) => AmountSheet(
        count: (from, to) async => (await ref.read(threadApiProvider).search(
          _filters.copyWith(amount: (from, to)).query(_text.text.trim()),
          null,
          1,
        )).total ?? 0,
      ),
    );
    if (picked != null && mounted) _set(_filters.copyWith(amount: picked));
  }
}

/// Board `SearchNone`: high on the page, with Clear as a link.
class _NoMatches extends StatelessWidget {
  const _NoMatches({required this.onClear});
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return StaggeredEntrance(
      index: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(MsgSpace.xxl, MsgSpace.xxxl + MsgSpace.xl, MsgSpace.xxl, 0),
        child: Column(
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(color: cs.surfaceContainer, borderRadius: BorderRadius.circular(MsgShape.extraLarge)),
              child: Icon(Icons.search_off_rounded, size: 36, color: cs.primary),
            ),
            const SizedBox(height: MsgSpace.lg),
            Text('No matches', style: theme.textTheme.titleMedium!.copyWith(fontSize: 18)),
            const SizedBox(height: MsgSpace.xs),
            Text(
              'Check the spelling, or remove a filter.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: MsgSpace.sm),
            AppButton(label: 'Clear', type: AppButtonType.text, height: 48, onPressed: onClear),
          ],
        ),
      ),
    );
  }
}

String amountLabel(double? from, double? to) {
  String n(double v) => '₹${formatCount(v.round())}';
  if (from != null && to != null) return '${n(from)} to ${n(to)}';
  if (from != null) return 'Over ${n(from)}';
  if (to != null) return 'Under ${n(to)}';
  return 'Amount';
}

/// The words that are matched, lower case.
List<String> searchWords(String text) =>
    [for (final m in RegExp(r'[\p{L}\p{M}\p{N}]+', unicode: true).allMatches(text.toLowerCase())) m[0]!];

/// [text] from just before the first match, with every match marked (board SearchResults).
TextSpan marked(String text, List<String> words, Color bg, Color fg) {
  var line = text.replaceAll(RegExp(r'\s+'), ' ');
  final hits = words.isEmpty
      ? null
      : RegExp('(?<![\\p{L}\\p{N}])(${words.map(RegExp.escape).join('|')})', caseSensitive: false, unicode: true);
  final first = hits?.firstMatch(line)?.start ?? 0;
  if (first > 24) line = '…${line.substring(line.lastIndexOf(' ', first - 12) + 1)}';
  final spans = <TextSpan>[];
  var at = 0;
  for (final m in hits?.allMatches(line) ?? const <RegExpMatch>[]) {
    spans
      ..add(TextSpan(text: line.substring(at, m.start)))
      ..add(TextSpan(text: m[0], style: TextStyle(backgroundColor: bg, color: fg)));
    at = m.end;
  }
  return TextSpan(children: [...spans, TextSpan(text: line.substring(at))]);
}

class _ResultRow extends ConsumerWidget {
  const _ResultRow({
    required this.sender,
    required this.title,
    required this.text,
    required this.words,
    required this.onTap,
    this.date,
  });
  final SenderEntry sender;
  final String title;
  final String? date;
  final String text;
  final List<String> words;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final quiet = theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant);
    Widget mark(String s, TextStyle style) => Text.rich(
      marked(s, words, context.msg.problemContainer, context.msg.onProblemContainer),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    return MsgInkWell(
press: PressKind.row,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin, vertical: 10),
        child: Row(
          children: [
            senderAvatar(ref, sender, size: 48),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Row(
                    spacing: MsgSpace.sm,
                    children: [
                      Expanded(
                        child: mark(title, theme.textTheme.titleMedium!.copyWith(fontSize: 16, fontWeight: FontWeight.w500)),
                      ),
                      if (date != null) Text(date!, style: theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant)),
                    ],
                  ),
                  mark(text, quiet),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickSheet extends StatelessWidget {
  const _PickSheet(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: title,
    child: Wrap(
      spacing: MsgSpace.sm,
      children: [
        for (final c in chipLabels.keys)
          if (c != Chip.all) MsgChip(label: chipLabels[c]!, showCheck: false, onTap: () => Navigator.of(context).pop(c)),
      ],
    ),
  );
}

/// A tracking ID or part of one, and how many messages there are (laid out like board SearchFilter).
class _TrackingSheet extends StatefulWidget {
  const _TrackingSheet({required this.count});
  final Future<int> Function(String) count;

  @override
  State<_TrackingSheet> createState() => _TrackingSheetState();
}

class _TrackingSheetState extends State<_TrackingSheet> {
  final _text = TextEditingController();
  Timer? _wait;
  int? _n;

  String get _id => _text.text.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');

  void _changed(String _) {
    _wait?.cancel();
    setState(() => _n = null);
    if (_id.isEmpty) return;
    _wait = Timer(kSearchDebounce, () async {
      final id = _id;
      final n = await widget.count(id);
      if (mounted && id == _id) setState(() => _n = n);
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: 'Tracking ID',
    showClose: false,
    actions: AppButton(
      label: _n == null ? 'Show messages' : 'Show ${formatCount(_n!)} ${_n == 1 ? 'message' : 'messages'}',
      type: AppButtonType.primary,
      fullWidth: true,
      onPressed: _id.isEmpty ? null : () => Navigator.of(context).pop(_id),
    ),
    child: TextField(
      controller: _text,
      autofocus: true,
      autocorrect: false,
      textCapitalization: TextCapitalization.characters,
      onChanged: _changed,
      decoration: const InputDecoration(labelText: 'Tracking ID'),
    ),
  );
}

class _SenderSheet extends ConsumerStatefulWidget {
  const _SenderSheet();

  @override
  ConsumerState<_SenderSheet> createState() => _SenderSheetState();
}

class _SenderSheetState extends ConsumerState<_SenderSheet> {
  final _text = TextEditingController();
  List<SenderEntry> _rows = const [];
  var _ask = 0;

  Future<void> _find(String text) async {
    final ask = ++_ask;
    final rows = await ref.read(chatsApiProvider).senders(text);
    if (mounted && ask == _ask) setState(() => _rows = rows);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: 'Sender',
    pinned: MsgSearchPill(controller: _text, hint: 'Name or number', onChanged: _find, interceptBack: false),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 240),
      child: Column(
        children: [
          for (final s in _rows)
            MsgListRow(leading: senderAvatar(ref, s), title: s.title, onTap: () => Navigator.of(context).pop(s)),
        ],
      ),
    ),
  );
}

/// Board SearchFilter: from and to, three shortcuts, and how many there are.
class AmountSheet extends StatefulWidget {
  const AmountSheet({super.key, required this.count});
  final Future<int> Function(double? from, double? to) count;

  @override
  State<AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<AmountSheet> {
  final _from = TextEditingController();
  final _to = TextEditingController();
  Timer? _wait;
  int? _n;

  static double? _value(TextEditingController c) => double.tryParse(c.text.replaceAll(RegExp(r'[^0-9.]'), ''));

  void _changed([String? _]) {
    _wait?.cancel();
    setState(() => _n = null);
    if (_value(_from) == null && _value(_to) == null) return;
    _wait = Timer(kSearchDebounce, () async {
      final n = await widget.count(_value(_from), _value(_to));
      if (mounted) setState(() => _n = n);
    });
  }

  void _set(int? from, int? to) {
    _from.text = from == null ? '' : '₹${formatCount(from)}';
    _to.text = to == null ? '' : '₹${formatCount(to)}';
    _changed();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final set = _value(_from) != null || _value(_to) != null;
    Widget field(String label, TextEditingController c) => TextField(
      controller: c,
      keyboardType: TextInputType.number,
      onChanged: _changed,
      decoration: InputDecoration(labelText: label),
    );
    return MsgBottomSheet(
      title: 'Amount',
      showClose: false,
      actions: AppButton(
        label: _n == null ? 'Show messages' : 'Show ${formatCount(_n!)} ${_n == 1 ? 'message' : 'messages'}',
        type: AppButtonType.primary,
        fullWidth: true,
        onPressed: set ? () => Navigator.of(context).pop((_value(_from), _value(_to))) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.md,
        children: [
          Row(
            spacing: MsgSpace.md,
            children: [Expanded(child: field('From', _from)), Expanded(child: field('To', _to))],
          ),
          Wrap(
            spacing: MsgSpace.sm,
            children: [
              MsgChip(label: 'Under ₹500', showCheck: false, onTap: () => _set(null, 500)),
              MsgChip(label: '₹500 to ₹5,000', showCheck: false, onTap: () => _set(500, 5000)),
              MsgChip(label: 'Over ₹5,000', showCheck: false, onTap: () => _set(5000, null)),
            ],
          ),
        ],
      ),
    );
  }
}
