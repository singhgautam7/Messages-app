import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/money.g.dart';
import '../../core/format/format.dart';
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/breakpoints.dart';
import '../../shared/widgets/animated_amount.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_chips.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../home/home_providers.dart';
import 'money_data.dart';
import 'money_format.dart';
import 'money_home.dart';
import 'money_sheets.dart';
import 'money_widgets.dart';

const _side = EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin);

/// The frame of every money page: the app's header over lazy slivers.
class MoneyPageFrame extends StatelessWidget {
  const MoneyPageFrame({super.key, required this.title, this.subtitle, this.overflow = const [], required this.slivers, this.bottom});

  /// The page's main button, under the list.
  final Widget? bottom;
  final String title;
  final String? subtitle;
  final List<MsgOverflowItem> overflow;
  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: MsgHeaderPage(
      header: MsgAppBar(showBack: true, title: title, subtitle: subtitle, overflow: overflow),
      body: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              slivers: [
                MsgHeaderPage.sliverGap(),
                ...slivers,
                SliverToBoxAdapter(child: SizedBox(height: MsgSpace.xxl + (bottom == null ? systemNavBarInset(context) : 0))),
              ],
            ),
          ),
          MsgReveal(
            alignment: Alignment.bottomCenter,
            child: bottom == null
                ? null
                : Padding(
                    padding: _side.copyWith(top: MsgSpace.sm, bottom: MsgSpace.md + systemNavBarInset(context)),
                    child: bottom,
                  ),
          ),
        ],
      ),
    ),
  );
}

Widget _box(Widget child, {Key? key, double top = 0, double bottom = MsgSpace.screenMargin}) => SliverPadding(
  key: key,
  padding: _side.copyWith(top: top, bottom: bottom),
  sliver: SliverToBoxAdapter(child: child),
);

/// What a page remembers between builds: the rows on screen while a filter reads, and whether they are new.
class _Memo {
  final entrance = EntranceOnce();
  MoneyRowsKey? key;
  MoneyPage? page;
}

final _memoProvider = Provider.autoDispose.family<_Memo, String>((ref, page) => _Memo());

/// The rows of one bank or account, a card per month, cut where money moved without an SMS.
List<Widget> _rowSlivers(BuildContext context, WidgetRef ref, MoneyRowsKey key, {Set<String> cards = const {}, Set<int>? picked}) {
  final memo = ref.watch(_memoProvider('${key.bank} ${key.ending} ${key.one}'));
  var page = ref.watch(moneyRowsProvider(key)).valueOrNull;
  if (page != null) {
    memo
      ..key = key
      ..page = page;
  } else if (memo.page != null) {
    // The old rows stay until the new filter's are read.
    page = memo.page;
    key = memo.key!;
  }
  if (page == null) return const [];
  final entrance = memo.entrance, filter = key.filter;
  if (page.rows.isEmpty) {
    return [
      SliverToBoxAdapter(
        child: StaggeredEntrance(
          index: 0,
          child: MsgEmptyState(
            icon: Icons.search_off_rounded,
            title: 'No matches',
            description: 'Nothing here with this filter.',
            actionLabel: 'Clear',
            onAction: () => ref.read(moneyFilterProvider.notifier).state = MoneyFilter.all,
          ),
        ),
      ),
    ];
  }
  final out = <Widget>[];
  var start = 0, segment = 0;
  final rows = page.rows;
  for (var i = 0; i < rows.length; i++) {
    final gap = rows[i].gap;
    final monthEnds = i == rows.length - 1 || rows[i + 1].month != rows[i].month;
    if (!monthEnds && gap == null) continue;
    final from = start;
    segment = from == 0 || rows[from - 1].month != rows[from].month ? 0 : segment + 1;
    final place = '$filter ${rows[from].month} $segment';
    if (rows[from].monthTotals.isNotEmpty || from == 0 || rows[from - 1].month != rows[from].month) {
      out.add(_box(
        key: ValueKey('head $place'),
        StaggeredEntrance(
          index: from,
          animate: entrance.fresh(filter),
          child: MoneyMonthHeader(rows[from].month, rows[from].monthTotals),
        ),
        bottom: 0,
      ));
    }
    final last = i == rows.length - 1;
    out.add(
      SliverPadding(
        key: ValueKey('card $place'),
        padding: _side.copyWith(bottom: gap == null ? MsgSpace.md : 0),
        sliver: MoneyCardSliver<MoneyRow>(
          rows: rows.sublist(from, i + 1),
          id: (row) => row.id,
          entrance: entrance,
          token: filter,
          row: (row, j) {
            if (last && from + j == rows.length - 1) Future.microtask(() => ref.read(moneyRowsProvider(key).notifier).more());
            return MoneyRowTile(
              row,
              key: ValueKey(row.id),
              cards: cards,
              picked: picked?.contains(row.id),
              onTap: picked == null
                  ? () => showTxSheet(context, row.id)
                  : () => ref.read(_pickedProvider.notifier).update((s) => s!.contains(row.id) ? s.difference({row.id}) : {...s, row.id}),
            );
          },
        ),
      ),
    );
    if (gap != null) out.add(_box(_GapLine(gap, rows[i].currency), key: ValueKey('gap $place'), bottom: 0));
    start = i + 1;
  }
  out.add(
    _box(
      key: const ValueKey('from sms'),
      Text(
        'From bank SMS',
        style: Theme.of(context).textTheme.labelMedium!.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ),
  );
  return out;
}

class _GapLine extends StatelessWidget {
  const _GapLine(this.gap, this.currency);
  final int gap;
  final String? currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.all(MsgSpace.xs),
      child: Row(
        spacing: 10,
        children: [
          Icon(Icons.horizontal_rule_rounded, size: 18, color: cs.onSurfaceVariant),
          Expanded(
            child: Text(
              '${moneyText(gap, currency)} ${gap > 0 ? 'left this account' : 'arrived'} without an SMS',
              style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
          AppIconButton(
            icon: Icons.info_outline_rounded,
            semanticLabel: 'Why this is shown',
            kind: AppIconButtonKind.tonal,
            size: 36,
            onPressed: () => showGapWhy(context),
          ),
        ],
      ),
    );
  }
}

/// The rows ticked under "Fix wrong items". Null when that is off.
final _pickedProvider = StateProvider.autoDispose<Set<int>?>((ref) => null);

/// The All, Out, In chips of the page on screen.
final moneyFilterProvider = StateProvider.autoDispose<MoneyFilter>((ref) => MoneyFilter.all);

class MoneyBankPage extends ConsumerWidget {
  const MoneyBankPage(this.name, {super.key});
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bank = ref.watch(moneyBankProvider(name)).valueOrNull;
    return MoneyPageFrame(
      title: name,
      overflow: [
        MsgOverflowItem(icon: Icons.visibility_off_outlined, label: 'Hidden and excluded', onTap: () => context.push(Routes.hiddenMoney)),
      ],
      slivers: [
        if (bank != null)
          _box(
            key: const ValueKey('accounts'),
            // An account merged, hidden or renamed: the cards turn into the new ones.
            StaggeredEntrance(index: 0, child: MsgReveal(child: _AccountTiles(
              key: ValueKey([for (final a in bank.accounts) '${a.ending}${a.name}${a.kind}'].join()),
              bank: name,
              accounts: bank.accounts,
            ))),
          ),
        ..._rowSlivers(context, ref, (bank: name, ending: null, one: false, filter: MoneyFilter.all), cards: {
          for (final a in bank?.accounts ?? const <MoneyAccount>[])
            if (a.ending != null && (a.kind == MoneyKind.creditCard || a.kind == MoneyKind.card)) a.ending!,
        }),
      ],
    );
  }
}

/// Board BankPage: two equal columns, one alone takes the width, and at large text one under the other.
class _AccountTiles extends StatelessWidget {
  const _AccountTiles({super.key, required this.bank, required this.accounts});
  final String bank;
  final List<MoneyAccount> accounts;

  @override
  Widget build(BuildContext context) {
    final columns = accounts.length < 2 || MediaQuery.textScalerOf(context).scale(14) >= 21 ? 1 : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MsgSpace.sm,
      children: [
        for (var i = 0; i < accounts.length; i += columns)
          if (columns == 1)
            _tile(context, accounts[i])
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: MsgSpace.sm,
                children: [
                  Expanded(child: _tile(context, accounts[i])),
                  Expanded(child: i + 1 < accounts.length ? _tile(context, accounts[i + 1]) : const SizedBox.shrink()),
                ],
              ),
            ),
      ],
    );
  }

  Widget _tile(BuildContext context, MoneyAccount a) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final small = theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant);
    return MsgCard(
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: 14),
      onTap: () => context.push(Uri(path: '/money/account', queryParameters: {'bank': bank, 'ending': ?a.ending}).toString()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            a.kind == MoneyKind.creditCard || a.kind == MoneyKind.card || a.kind == MoneyKind.debitCard
                ? Icons.credit_card_outlined
                : Icons.account_balance_outlined,
            color: cs.onSurfaceVariant,
          ),
          Padding(
            padding: const EdgeInsets.only(top: MsgSpace.sm),
            child: Text(a.name ?? accountTitle(a.kind, a.ending), style: theme.textTheme.titleSmall),
          ),
          AnimatedValueText(
            value: a.totals.fold<num>(0, (s, t) => s + t.out + t.inn).toDouble(),
            text: a.totals.isEmpty ? 'Nothing this month' : 'Out ${sideText(a.totals, false)}\nIn ${sideText(a.totals, true)}',
            style: small,
          ),
        ],
      ),
    );
  }
}

class MoneyAccountPage extends ConsumerWidget {
  const MoneyAccountPage(this.bank, this.ending, {super.key});
  final String bank;
  final String? ending;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(moneyBankProvider(bank)).valueOrNull;
    final a = data?.accounts.where((a) => a.ending == ending).firstOrNull;
    final filter = ref.watch(moneyFilterProvider);
    final balances = ref.watch(settingProvider('money.balances')) == true;
    final kind = a?.kind ?? MoneyKind.account;
    final card = kind == MoneyKind.creditCard;
    final stated = !balances ? null : (card ? a?.limit : a?.balance);
    final api = ref.read(moneyApiProvider);

    Future<T?> pick<T>(String title, List<(T, String)> options) => showMsgSheet<T>(
      context,
      builder: (sheet) => MsgBottomSheet(
        title: title,
        child: MsgGroup(
          children: [for (final (value, label) in options) MsgListRow(title: label, onTap: () => Navigator.of(sheet).pop(value))],
        ),
      ),
    );

    void done(String message) {
      if (context.mounted) moneyDone(Overlay.of(context, rootOverlay: true), context, api, message);
    }

    final others = data?.accounts.where((o) => o.ending != ending && o.ending != null).toList() ?? const [];
    final picked = ref.watch(_pickedProvider);
    void stopPicking() => ref.read(_pickedProvider.notifier).state = null;

    Future<void> move() async {
      var into = await pick('Move to account', [
        for (final o in others) (o.ending!, o.name ?? accountTitle(o.kind, o.ending)),
        ('', 'New account'),
      ]);
      if (into == '' && context.mounted) into = await showMsgSheet<String>(context, builder: (_) => const _NewAccount());
      if (into == null || into.isEmpty) return;
      await api.moveRows(picked!.toList(), into);
      stopPicking();
      done('Moved');
    }

    final page = MoneyPageFrame(
      title: picked != null ? '${picked.length} selected' : a?.name ?? accountTitle(kind, ending),
      subtitle: picked != null ? 'Fix wrong items' : bank,
      bottom: picked == null
          ? null
          : AppButton(
              label: 'Move to account',
              type: AppButtonType.primary,
              fullWidth: true,
              onPressed: picked.isEmpty ? null : move,
            ),
      overflow: a == null || picked != null
          ? const []
          : [
              // Home lists accounts, so the bank's page (all its rows together) is reached from here.
              if (data!.accounts.length > 1)
                MsgOverflowItem(
                  icon: Icons.account_balance_outlined,
                  label: 'All $bank accounts',
                  onTap: () => context.push(Uri(path: '/money/bank', queryParameters: {'name': bank}).toString()),
                ),
              MsgOverflowItem(
                icon: Icons.edit_rounded,
                label: 'Rename',
                onTap: () async {
                  final name = await showMsgSheet<String>(context, builder: (_) => _Rename(a.name ?? ''));
                  if (name == null) return;
                  await api.renameAccount(bank, ending, name);
                  done('Renamed');
                },
              ),
              MsgOverflowItem(
                icon: Icons.category_outlined,
                label: 'Change type',
                onTap: () async {
                  final kind = await pick('Change type', const [
                    (MoneyKind.account, 'Account'),
                    (MoneyKind.creditCard, 'Credit card'),
                    (MoneyKind.debitCard, 'Debit card'),
                    (MoneyKind.card, 'Card'),
                    (MoneyKind.wallet, 'Wallet'),
                  ]);
                  if (kind == null) return;
                  await api.setAccountKind(bank, ending, kind);
                  done('Type changed');
                },
              ),
              if (others.isNotEmpty)
                MsgOverflowItem(
                  icon: Icons.merge_rounded,
                  label: 'Merge into',
                  onTap: () async {
                    final into = await pick('Merge into', [for (final o in others) (o.ending!, o.name ?? accountTitle(o.kind, o.ending))]);
                    if (into == null) return;
                    await api.mergeAccounts(bank, ending, into);
                    done('Merged');
                    if (context.mounted) context.pop();
                  },
                ),
              if (a.merged.isNotEmpty)
                MsgOverflowItem(
                  icon: Icons.call_split_rounded,
                  label: 'Unmerge ${a.merged.map((m) => 'XX$m').join(', ')}',
                  onTap: () async {
                    await api.unmergeAccounts(bank, ending);
                    done('Unmerged');
                  },
                ),
              MsgOverflowItem(
                icon: Icons.checklist_rounded,
                label: 'Fix wrong items',
                onTap: () => ref.read(_pickedProvider.notifier).state = const {},
              ),
              MsgOverflowItem(
                icon: Icons.visibility_off_outlined,
                label: 'Hide',
                onTap: () async {
                  await api.hideAccount(bank, ending, true);
                  done('Account hidden');
                  if (context.mounted) context.pop();
                },
              ),
            ],
      slivers: [
        _box(
          key: const ValueKey('balance'),
          bottom: 0,
          MsgReveal(
            child: stated == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(bottom: MsgSpace.screenMargin),
                    child: _BalanceCard(stated, card ? 'Available limit' : 'Balance'),
                  ),
          ),
        ),
        _box(
          key: const ValueKey('filters'),
          Wrap(
            spacing: MsgSpace.sm,
            children: [
              for (final (value, label) in const [(MoneyFilter.all, 'All'), (MoneyFilter.out, 'Out'), (MoneyFilter.inn, 'In')])
                MsgChip(
                  label: label,
                  selected: filter == value,
                  showCheck: false,
                  onTap: () => ref.read(moneyFilterProvider.notifier).state = value,
                ),
            ],
          ),
        ),
        ..._rowSlivers(context, ref, (bank: bank, ending: ending, one: true, filter: filter), picked: picked),
      ],
    );
    // Back leaves the ticking first.
    return PopScope(canPop: picked == null, onPopInvokedWithResult: (popped, _) => popped ? null : stopPicking(), child: page);
  }
}

/// The ending of an account the texts never named apart.
class _NewAccount extends StatefulWidget {
  const _NewAccount();

  @override
  State<_NewAccount> createState() => _NewAccountState();
}

class _NewAccountState extends State<_NewAccount> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: 'New account',
    showClose: false,
    actions: Padding(
      padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, 0, MsgSpace.screenMargin, MsgSpace.xl),
      child: ListenableBuilder(
        listenable: _text,
        builder: (context, _) => AppButton(
          label: 'Move here',
          type: AppButtonType.primary,
          fullWidth: true,
          onPressed: _text.text.length < 3 ? null : () => Navigator.of(context).pop(_text.text),
        ),
      ),
    ),
    child: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
      decoration: const InputDecoration(labelText: 'Last digits of the account or card'),
    ),
  );
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard(this.stated, this.label);
  final MoneyStated stated;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final on = theme.textTheme.bodySmall!.copyWith(color: cs.onPrimaryContainer);
    final amount = moneyText(stated.amount, stated.currency);
    return Semantics(
      button: true,
      label: '$label $amount. Show the SMS',
      child: MsgCard(
        color: cs.primaryContainer,
        borderColor: cs.primaryContainer,
        onTap: () => context.push(Routes.chat(stated.chatId, messageId: stated.messageId)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.labelLarge!.copyWith(color: cs.onPrimaryContainer)),
                  AnimatedValueText(
                    value: stated.amount.toDouble(),
                    text: amount,
                    style: theme.textTheme.headlineLarge!.copyWith(
                      color: cs.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: MsgSpace.xs),
                  Text('From SMS on ${formatDate(stated.atMs).replaceFirst('Today', 'today')}', style: on),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: cs.onPrimaryContainer),
          ],
        ),
      ),
    );
  }
}

class _Rename extends StatefulWidget {
  const _Rename(this.name);
  final String name;

  @override
  State<_Rename> createState() => _RenameState();
}

class _RenameState extends State<_Rename> {
  late final _text = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: 'Rename',
    showClose: false,
    actions: Padding(
      padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, 0, MsgSpace.screenMargin, MsgSpace.xl),
      child: AppButton(label: 'Save', type: AppButtonType.primary, fullWidth: true, onPressed: () => Navigator.of(context).pop(_text.text)),
    ),
    child: TextField(controller: _text, autofocus: true, decoration: const InputDecoration(labelText: 'Name')),
  );
}

class MoneyUpcomingPage extends ConsumerWidget {
  const MoneyUpcomingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(moneyUpcomingProvider).valueOrNull;
    final today = epochDay(ref.watch(clockProvider)());
    final open = (all ?? const <MoneyDue>[]).where((d) => d.state == 1);
    final sections = [
      ('Overdue', open.where((d) => d.dueDay < today).toList()),
      ('Next 7 days', open.where((d) => d.dueDay >= today && d.dueDay <= today + 7).toList()),
      ('Later', open.where((d) => d.dueDay > today + 7).toList()),
      ('Past', (all ?? const <MoneyDue>[]).where((d) => d.state != 1).toList().reversed.toList()),
    ];
    final entrance = ref.watch(_memoProvider('upcoming')).entrance;
    return MoneyPageFrame(
      title: 'Upcoming',
      slivers: [
        if (all != null && all.isEmpty)
          const SliverToBoxAdapter(
            child: StaggeredEntrance(
              index: 0,
              child: MsgEmptyState(
                icon: Icons.event_available_rounded,
                title: 'Nothing upcoming',
                description: 'Bills and debits your bank texts about show here.',
              ),
            ),
          ),
        if (all != null)
          for (final (title, list) in sections)
            ..._section<MoneyDue>(
              title,
              list,
              entrance: entrance,
              id: (d) => d.id,
              row: (d, _) => DueRow(d, onTap: () => showDueSheet(context, d)),
            ),
        if (all != null && all.isNotEmpty)
          _box(const MsgInfoLine(text: 'A reminder comes the day before. Upcoming items are never in your totals.')),
      ],
    );
  }
}

/// A heading over a card of rows. Kept when empty, so that the last row can leave and take both with it.
List<Widget> _section<T>(
  String title,
  List<T> rows, {
  required EntranceOnce entrance,
  required Object Function(T) id,
  required Widget Function(T, int) row,
}) => [
  _box(
    key: ValueKey('head $title'),
    bottom: 0,
    MsgReveal(child: rows.isEmpty ? null : MsgSectionHeader(title: title)),
  ),
  SliverPadding(
    key: ValueKey('rows $title'),
    padding: _side,
    sliver: MoneyCardSliver<T>(rows: rows, id: id, row: row, entrance: entrance),
  ),
  _box(
    key: ValueKey('gap $title'),
    bottom: 0,
    MsgReveal(child: rows.isEmpty ? null : const SizedBox(width: double.infinity, height: MsgSpace.screenMargin)),
  ),
];

/// "Sun 3 Jan", with the year when it isn't this one.
String _fullDay(int timeMs, DateTime now) {
  final d = DateTime.fromMillisecondsSinceEpoch(timeMs);
  return '${weekdays[d.weekday - 1]} ${dayText(epochDay(d), year: d.year != now.year)}';
}

class MoneyUnreadPage extends ConsumerWidget {
  const MoneyUnreadPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(moneyUnreadProvider).valueOrNull;
    final now = ref.watch(clockProvider)();
    return MoneyPageFrame(
      title: 'Not understood',
      slivers: [
        if (list != null && list.isEmpty)
          const SliverToBoxAdapter(
            child: StaggeredEntrance(
              index: 0,
              child: MsgEmptyState(icon: Icons.check_circle_outline_rounded, title: 'All read', description: 'Every money message was understood.'),
            ),
          ),
        if (list != null && list.isNotEmpty) ...[
          _box(
            const MsgInfoLine(
              text: 'These look like money messages, but the amount or direction could not be read. They are not counted.',
            ),
          ),
          SliverPadding(
            padding: _side,
            sliver: MoneyCardSliver<MoneyUnread>(
              rows: list,
              id: (u) => u.id,
              entrance: ref.watch(_memoProvider('unread')).entrance,
              row: (u, _) => Material(
                type: MaterialType.transparency,
                child: MsgListRow(
                  leading: const MsgIconTile(icon: Icons.help_outline_rounded, tone: MsgTone.primary),
                  title: u.sender,
                  subtitle: u.text.replaceAll('\n', ' '),
                  subtitleLines: 2,
                  trailing: Text(_fullDay(u.timeMs, now)),
                  onTap: () => showUnread(context, u),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Settings, "Hidden and excluded": everything the user took out, and the way back.
class MoneyHiddenPage extends ConsumerWidget {
  const MoneyHiddenPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = ref.watch(moneyHiddenProvider).valueOrNull;
    final api = ref.read(moneyApiProvider);
    void back(Future<Object?> Function() run, String message) async {
      await run();
      if (context.mounted) moneyDone(Overlay.of(context, rootOverlay: true), context, api, message);
    }

    Widget action(String label, VoidCallback onTap) => TextButton(onPressed: onTap, child: Text(label));
    Widget row(MoneyRow r, String label, VoidCallback onTap) => MsgListRow(
      key: ValueKey(r.id),
      title: '${signedMoney(r.amount, r.currency, r.incoming)}, ${rowTitle(r)}',
      subtitle: dayText(r.day, year: true),
      trailing: action(label, onTap),
      onTap: () => showTxSheet(context, r.id),
    );
    final sections = h == null
        ? const <(String, List<Widget>)>[]
        : [
            (
              'Excluded from totals',
              [for (final r in h.excluded) row(r, 'Count it', () => back(() => api.setExcluded(r.id, false), 'Counted again'))],
            ),
            (
              'Not a transaction',
              [for (final r in h.notTransactions) row(r, 'Restore', () => back(() => api.setNotTransaction(r.id, false), 'Restored'))],
            ),
            ('Edited', [for (final r in h.edited) row(r, 'Undo edits', () => back(() => api.undoEdits(r.id), 'Edits undone'))]),
            (
              'Hidden accounts',
              [
                for (final a in h.accounts)
                  MsgListRow(
                    key: ValueKey('${a.bank} ${a.ending}'),
                    title: a.name ?? accountTitle(a.kind, a.ending),
                    subtitle: a.bank,
                    trailing: action('Unhide', () => back(() => api.hideAccount(a.bank, a.ending, false), 'Shown again')),
                  ),
              ],
            ),
            (
              'Renamed',
              [
                for (final m in h.renames)
                  MsgListRow(key: ValueKey(m.from), title: m.to, subtitle: 'Was ${m.from}', trailing: action('Remove', () => back(() => api.removeRename(m.from), 'Name removed'))),
              ],
            ),
          ];
    return MoneyPageFrame(
      title: 'Hidden and excluded',
      slivers: [
        if (h != null && sections.every((s) => s.$2.isEmpty))
          const SliverToBoxAdapter(
            child: StaggeredEntrance(
              index: 0,
              child: MsgEmptyState(icon: Icons.visibility_outlined, title: 'Nothing hidden', description: 'What you leave out shows here.'),
            ),
          ),
        for (final (title, rows) in sections)
          ..._section<Widget>(
            title,
            rows,
            entrance: ref.watch(_memoProvider('hidden')).entrance,
            id: (w) => w.key!,
            row: (w, _) => Material(type: MaterialType.transparency, child: w),
          ),
      ],
    );
  }
}
