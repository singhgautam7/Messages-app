import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/money.g.dart';
import '../../core/data/apis.dart';
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/timed_snackbar.dart';
import 'money_data.dart';
import 'money_format.dart';

const _playUrl = 'https://play.google.com/store/apps/details?id=com.grs.kuber';
const _siteUrl = 'https://kuber.pages.dev';

/// Left out, but the user can say it counts.
const _countable = {MoneyReason.excluded, MoneyReason.cardBill, MoneyReason.ownTransfer, MoneyReason.failed};

/// "Left out of totals", with Undo, at the top.
void moneyDone(OverlayState overlay, BuildContext context, MoneyApi api, String message) =>
    showMsgSnackBar(context, message, actionLabel: 'Undo', onAction: () => api.undo(), overlay: overlay);

AppButton _button(String label, VoidCallback onPressed, {IconData? icon, AppButtonType type = AppButtonType.normal}) =>
    AppButton(label: label, icon: icon, type: type, fullWidth: true, height: 48, onPressed: onPressed);

/// A sheet with its buttons stacked, the main one lowest.
Widget _sheet({String? title, bool entrance = false, required List<Widget> children, required List<Widget> buttons}) => MsgBottomSheet(
  title: title,
  showClose: false,
  actions: Padding(
    padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.sm, MsgSpace.screenMargin, MsgSpace.xl),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: MsgSpace.sm, children: buttons),
  ),
  child: StaggeredEntrance(
    index: 0,
    animate: entrance,
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: MsgSpace.md, children: children),
  ),
);

/// "Status ... Paid", one fact to a line.
class MoneyFact extends StatelessWidget {
  const MoneyFact(this.name, this.value, {super.key});
  final String name, value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: MsgSpace.lg,
          children: [
            Text(name, style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            Expanded(
              child: MsgReveal(
                alignment: Alignment.topRight,
                child: SizedBox(
                  key: ValueKey(value),
                  width: double.infinity,
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w500, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showWhySmall(BuildContext context) => showMsgSheet<void>(
  context,
  builder: (context) {
    final theme = Theme.of(context);
    return _sheet(
      title: 'From bank SMS',
      children: [
        Text('These totals count only what your bank texts say.', style: theme.textTheme.bodyLarge),
        Text(
          'From 1 January 2027, Indian banks may skip SMS for payments of ₹500 or less, so small payments may be missing. '
          'Check your bank app for the full amount.',
          style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
      buttons: [AppButton(label: 'Got it', type: AppButtonType.primary, fullWidth: true, onPressed: () => Navigator.of(context).pop())],
    );
  },
);

Future<void> showGapWhy(BuildContext context) => showMsgSheet<void>(
  context,
  builder: (context) => _sheet(
    title: 'Money without an SMS',
    children: [
      Text(
        'Two texts from your bank state a balance, and the payments between them do not add up to the difference. '
        'It is not a transaction and is never in a total.',
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    ],
    buttons: [AppButton(label: 'Got it', type: AppButtonType.primary, fullWidth: true, onPressed: () => Navigator.of(context).pop())],
  ),
);

Future<void> showTxSheet(BuildContext context, int id) =>
    showMsgSheet<void>(context, builder: (_) => _TxSheet(id, page: context));

class _TxSheet extends ConsumerWidget {
  const _TxSheet(this.id, {required this.page});
  final int id;

  /// The page under the sheet, for what happens after it closes.
  final BuildContext page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(moneyDetailProvider(id)).valueOrNull;
    if (d == null) return const MsgBottomSheet(showClose: false, child: SizedBox(height: 160));
    final r = d.row;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final api = ref.read(moneyApiProvider);
    final overlay = Overlay.of(context, rootOverlay: true);
    final kuber = ref.watch(settingProvider('money.addToKuber')) != false && r.amount != null && r.currency == 'INR';
    final notTx = r.reason == MoneyReason.notTransaction;
    final why = whyNotCounted(r.reason);
    final account = [d.bank, if (r.ending != null) 'XX${r.ending}'].join(' ');

    void change(Future<bool> Function() run, String message, {bool close = false}) async {
      await run();
      if (close && context.mounted) Navigator.of(context).pop();
      if (page.mounted) moneyDone(overlay, page, api, message);
    }

    void go(String route) {
      Navigator.of(context).pop();
      page.push(route);
    }

    // A button under another that comes and goes, with the column's gap over it.
    Widget under(Widget? child) => MsgReveal(
      child: child == null ? null : Padding(key: child.key, padding: const EdgeInsets.only(top: MsgSpace.sm), child: child),
    );
    Widget keyed(String key, Widget child) => KeyedSubtree(key: ValueKey(key), child: child);

    return _sheet(
      entrance: true,
      children: [
        Row(
          spacing: MsgSpace.md,
          children: [
            MsgIconTile(
              icon: r.incoming ? Icons.south_west_rounded : Icons.north_east_rounded,
              tone: r.incoming ? MsgTone.moneyIn : MsgTone.moneyOut,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    signedMoney(r.amount, r.currency, r.incoming),
                    style: theme.textTheme.headlineMedium!.copyWith(fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                  Text(
                    r.incoming ? 'In, from ${rowTitle(r)}' : 'Out, to ${rowTitle(r)}',
                    style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                MoneyFact('Status', statusWord(r.status, r.incoming)),
                MoneyFact('Account', account),
                if (r.means != null) MoneyFact('Paid by', r.means!),
                MoneyFact('Date', dayTimeText(r.day, r.timeMs, year: true)),
                if (d.reference != null) MoneyFact('Reference', d.reference!),
                MoneyFact('Sender', d.simSlot == null ? d.sender : '${d.sender}, SIM ${d.simSlot}'),
              ],
            ),
            MsgReveal(
              child: why == null
                  ? null
                  : Padding(
                      key: ValueKey(why),
                      padding: const EdgeInsets.only(top: MsgSpace.md),
                      child: MsgInfoLine(text: why),
                    ),
            ),
          ],
        ),
        if (d.body != null) MsgCard(child: Text(d.body!)),
        if (d.links.isNotEmpty)
          MsgReveal(child: MsgGroup(
            key: ValueKey([for (final l in d.links) l.unlinked].join()),
            children: [
              for (final l in d.links)
                MsgListRow(
                  title: l.unlinked ? 'Unlinked message' : 'Linked message',
                  subtitle: l.text,
                  subtitleLines: 2,
                  trailing: TextButton(
                    onPressed: () => change(
                      () => api.setUnlinked(id, l.id, !l.unlinked),
                      l.unlinked ? 'Linked again' : 'Unlinked',
                    ),
                    child: Text(l.unlinked ? 'Link again' : 'Unlink'),
                  ),
                  onTap: l.chatId == 0 ? null : () => go(Routes.chat(l.chatId, messageId: l.messageId)),
                ),
            ],
          )),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppButton(
              label: 'Report a problem',
              icon: Icons.flag_outlined,
              type: AppButtonType.text,
              fullWidth: true,
              height: 40,
              onPressed: () => go(Routes.report),
            ),
            const SizedBox(height: MsgSpace.sm),
            _button('Edit', () => go('/money/edit/$id'), icon: Icons.edit_rounded),
            under(r.edited ? _button('Undo edits', () => change(() => api.undoEdits(id), 'Edits undone'), icon: Icons.undo_rounded) : null),
            under(
              r.reason == MoneyReason.counted
                  ? keyed('exclude', _button(
                      'Exclude',
                      () => change(() => api.setExcluded(id, true), 'Left out of totals', close: true),
                      icon: Icons.remove_circle_outline_rounded,
                    ))
                  : _countable.contains(r.reason)
                  ? keyed('count', _button('Count it', () => change(() => api.setExcluded(id, false), 'Counted'), icon: Icons.add_circle_outline_rounded))
                  : null,
            ),
            under(
              notTx
                  ? keyed('restore', _button('Restore', () => change(() => api.setNotTransaction(id, false), 'Restored'), icon: Icons.restore_rounded))
                  : keyed('notTx', _button('Not a transaction', () => change(() => api.setNotTransaction(id, true), 'Removed from transactions', close: true))),
            ),
            under(kuber ? _button('Add to Kuber', () => _toKuber(context, ref, d), icon: Icons.account_balance_wallet_outlined) : null),
          ],
        ),
      ],
      buttons: [
        d.chatId == 0
            ? _button('Restore message', () async {
                if (d.binId != null) await ref.read(chatsApiProvider).restore([d.binId!]);
              }, type: AppButtonType.primary, icon: Icons.restore_from_trash_rounded)
            : _button(
                'View original message',
                () => go(Routes.chat(d.chatId, messageId: id)),
                type: AppButtonType.primary,
                icon: Icons.chat_bubble_outline_rounded,
              ),
      ],
    );
  }

  Future<void> _toKuber(BuildContext context, WidgetRef ref, MoneyDetail d) async {
    final api = ref.read(moneyApiProvider);
    final installed = await api.kuberInstalled();
    if (!context.mounted) return;
    final system = ref.read(systemApiProvider);
    await showMsgSheet<void>(context, builder: (_) => installed ? _AddKuber(d, api) : _GetKuber(system.openLink));
  }
}

class _AddKuber extends StatelessWidget {
  const _AddKuber(this.d, this.api);
  final MoneyDetail d;
  final MoneyApi api;

  @override
  Widget build(BuildContext context) {
    final r = d.row;
    final theme = Theme.of(context);
    return _sheet(
      title: 'Add to Kuber?',
      children: [
        Text(
          'Kuber opens with these details filled in. Nothing is added until you save it there.',
          style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        MsgGroup(
          children: [
            MsgListRow(
              leading: MsgIconTile(
                icon: r.incoming ? Icons.south_west_rounded : Icons.north_east_rounded,
                tone: r.incoming ? MsgTone.moneyIn : MsgTone.moneyOut,
              ),
              title: '${signedMoney(r.amount, r.currency, r.incoming)}, ${rowTitle(r)}',
              titleLines: 2,
              subtitle: '${dayText(r.day, year: true)}, ${[d.bank, if (r.ending != null) 'XX${r.ending}'].join(' ')}',
              subtitleLines: 2,
            ),
          ],
        ),
      ],
      buttons: [
        _button('Cancel', () => Navigator.of(context).pop(), type: AppButtonType.text),
        AppButton(
          label: 'Open Kuber',
          icon: Icons.open_in_new_rounded,
          type: AppButtonType.primary,
          fullWidth: true,
          onPressed: () {
            api.addToKuber(r.incoming, moneyNumber(r.amount!, r.currency, grouped: false), rowTitle(r));
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}

class _GetKuber extends StatelessWidget {
  const _GetKuber(this.open);
  final Future<bool> Function(String) open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget point(IconData icon, String title, String sub) =>
        MsgListRow(leading: MsgIconTile(icon: icon, tone: MsgTone.primary), title: title, subtitle: sub, subtitleLines: 2);
    return _sheet(
      title: 'Kuber',
      children: [
        Text(
          'Money tracker, by the maker of Messages',
          style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        Text(
          "Kuber isn't on this phone yet. It keeps track of what you spend, earn and save. "
          'Once it is installed, Messages can send it this payment.',
          style: theme.textTheme.bodyLarge,
        ),
        MsgGroup(
          children: [
            point(Icons.pie_chart_outline_rounded, 'Accounts and loans', 'In one place, with charts'),
            point(Icons.phone_android_rounded, 'Stays on your phone', 'No cloud sync and no tracking'),
            point(Icons.check_circle_outline_rounded, 'You decide what goes in', 'Nothing is added until you save it'),
          ],
        ),
      ],
      buttons: [
        AppButton(label: 'kuber.pages.dev', icon: Icons.language_rounded, fullWidth: true, onPressed: () => open(_siteUrl)),
        AppButton(
          label: 'Get it on Google Play',
          icon: Icons.shop_outlined,
          type: AppButtonType.primary,
          fullWidth: true,
          onPressed: () => open(_playUrl),
        ),
      ],
    );
  }
}

Future<void> showDueSheet(BuildContext context, MoneyDue due) =>
    showMsgSheet<void>(context, builder: (_) => _DueSheet(due, page: context));

class _DueSheet extends ConsumerWidget {
  const _DueSheet(this.due, {required this.page});
  final MoneyDue due;
  final BuildContext page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(moneyApiProvider);
    final date = dayDate(due.dueDay);
    final overlay = Overlay.of(context, rootOverlay: true);
    void mark(int? state, String message) async {
      Navigator.of(context).pop();
      await api.markDue(due.id, state);
      if (page.mounted) moneyDone(overlay, page, api, message);
    }

    void go(String route) {
      Navigator.of(context).pop();
      page.push(route);
    }

    return _sheet(
      title: due.payee,
      children: [
        Column(
          children: [
            MoneyFact('Amount', moneyText(due.amount, due.currency)),
            if (due.minDue != null) MoneyFact('Minimum due', moneyText(due.minDue!, due.currency)),
            if (due.paid > 0) MoneyFact('Paid so far', moneyText(due.paid, due.currency)),
            MoneyFact('Due', '${weekdays[date.weekday - 1]} ${dayText(due.dueDay, year: true)}'),
            if (due.ending != null) MoneyFact(due.card ? 'Card' : 'Account', 'XX${due.ending}'),
            MoneyFact('From', due.sender),
          ],
        ),
        if (due.state == 1) _button('Dismiss', () => mark(4, 'Dismissed'), type: AppButtonType.text),
        _button('Report a problem', () => go(Routes.report), type: AppButtonType.text),
        _button('View original message', () => go(Routes.chat(due.chatId, messageId: due.messageId))),
        _button('Edit', () async {
          Navigator.of(context).pop();
          await showMsgSheet<void>(page, builder: (_) => _DueEdit(due, api));
        }),
      ],
      buttons: [
        due.state == 1
            ? _button('Mark as paid', () => mark(2, 'Marked as paid'), type: AppButtonType.primary)
            : _button('Open again', () => mark(null, 'Open again'), type: AppButtonType.primary),
      ],
    );
  }
}

class _DueEdit extends StatefulWidget {
  const _DueEdit(this.due, this.api);
  final MoneyDue due;
  final MoneyApi api;

  @override
  State<_DueEdit> createState() => _DueEditState();
}

class _DueEditState extends State<_DueEdit> {
  late final _amount = TextEditingController(text: moneyNumber(widget.due.amount, widget.due.currency, grouped: false));
  late var _day = widget.due.dueDay;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _sheet(
    title: 'Edit ${widget.due.payee}',
    children: [
      TextField(
        controller: _amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(labelText: 'Amount'),
      ),
      MsgReveal(child: KeyedSubtree(key: ValueKey(_day), child: _button('Due ${dayText(_day, year: true)}', () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: dayDate(_day),
          firstDate: dayDate(widget.due.dueDay - 366),
          lastDate: dayDate(widget.due.dueDay + 366),
        );
        if (picked != null) setState(() => _day = epochDay(picked));
      }, icon: Icons.event_rounded))),
    ],
    buttons: [
      _button('Save', () {
        final amount = parseMoney(_amount.text);
        if (amount != null) widget.api.editDue(widget.due.id, amount, _day);
        Navigator.of(context).pop();
      }, type: AppButtonType.primary),
    ],
  );
}

/// "1,240.50" to paise; null when it is not a positive amount. Two decimals.
int? parseMoney(String text) {
  final value = double.tryParse(text.replaceAll(',', '').trim());
  return value == null || value <= 0 ? null : (value * 100).round();
}

Future<void> showSetBank(BuildContext context, MoneyBank bank) async {
  final container = ProviderScope.containerOf(context);
  final api = container.read(moneyApiProvider);
  final names = [?bank.hint, ...(await api.bankNames()).where((n) => n != bank.hint)];
  if (!context.mounted) return;
  await showMsgSheet<void>(context, builder: (_) => _SetBank(bank, names, api));
}

class _SetBank extends StatefulWidget {
  const _SetBank(this.bank, this.names, this.api);
  final MoneyBank bank;
  final List<String> names;
  final MoneyApi api;

  @override
  State<_SetBank> createState() => _SetBankState();
}

class _SetBankState extends State<_SetBank> {
  /// Null: "Another bank".
  late String? _chosen = widget.names.firstOrNull;
  final _other = TextEditingController();

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget option(String title, String? value, {String? sub}) => Semantics(
      inMutuallyExclusiveGroup: true,
      checked: _chosen == value,
      child: MsgListRow(
        leading: MsgReveal(
          axis: Axis.horizontal,
          child: Icon(
            key: ValueKey(_chosen == value),
            _chosen == value ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
            color: _chosen == value ? cs.primary : cs.outline,
          ),
        ),
        title: title,
        subtitle: sub,
        onTap: () => setState(() => _chosen = value),
      ),
    );
    return _sheet(
      title: 'Which bank is ${widget.bank.header}?',
      children: [
        if (widget.bank.hint != null)
          Text('A message mentions ${widget.bank.hint}.', style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MsgGroup(
              children: [
                for (final n in widget.names) option(n, n, sub: n == widget.bank.hint ? 'Suggested' : null),
                option('Another bank', null),
              ],
            ),
            MsgReveal(
              child: _chosen != null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(top: MsgSpace.md),
                      child: TextField(controller: _other, decoration: const InputDecoration(labelText: 'Bank name')),
                    ),
            ),
          ],
        ),
      ],
      buttons: [
        AppButton(
          label: 'Set bank',
          type: AppButtonType.primary,
          fullWidth: true,
          onPressed: () {
            final name = (_chosen ?? _other.text).trim();
            if (name.isEmpty) return;
            widget.api.setBank(widget.bank.header!, name);
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}

/// A message that looks like money and could not be read.
Future<void> showUnread(BuildContext context, MoneyUnread u) => showMsgSheet<void>(
  context,
  builder: (sheet) => Consumer(
    builder: (sheet, ref, _) {
      final api = ref.read(moneyApiProvider);
      final overlay = Overlay.of(sheet, rootOverlay: true);
      void go(String route) {
        Navigator.of(sheet).pop();
        context.push(route);
      }

      return _sheet(
        title: u.sender,
        children: [
          Text(u.text, style: Theme.of(sheet).textTheme.bodyLarge),
          _button('View original message', () => go(Routes.chat(u.chatId, messageId: u.id))),
          _button('Not a transaction', () async {
            Navigator.of(sheet).pop();
            await api.setNotTransaction(u.id, true);
            if (context.mounted) moneyDone(overlay, context, api, 'Removed from transactions');
          }, type: AppButtonType.text),
          _button('Report a problem', () => go(Routes.report), type: AppButtonType.text),
        ],
        buttons: [_button('Add as transaction', () => go('/money/edit/${u.id}'), type: AppButtonType.primary)],
      );
    },
  ),
);
