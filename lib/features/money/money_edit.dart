import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/channel/money.g.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_chips.dart';
import '../../shared/widgets/msg_form_widgets.dart';
import '../../shared/widgets/msg_list.dart';
import 'money_data.dart';
import 'money_format.dart';
import 'money_sheets.dart';

const _statuses = [MoneyStatus.paid, MoneyStatus.failed, MoneyStatus.reversed, MoneyStatus.refund, MoneyStatus.ownTransfer];

/// Edit a transaction, or add one that could not be read.
class MoneyEditPage extends ConsumerWidget {
  const MoneyEditPage(this.id, {super.key});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(moneyDetailProvider(id)).valueOrNull;
    return d == null ? const Scaffold() : StaggeredEntrance(index: 0, child: _Form(d));
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form(this.d);
  final MoneyDetail d;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  late final _row = widget.d.row;
  late final _adding = _row.reason == MoneyReason.notUnderstood;
  late final _amount = TextEditingController(text: _row.amount == null ? '' : moneyNumber(_row.amount!, _row.currency, grouped: false));
  late final _name = TextEditingController(text: _row.merchant ?? '');
  late var _incoming = _row.incoming;
  late var _ending = _row.ending;
  late var _day = _row.day;
  late var _status = _adding ? MoneyStatus.paid : _row.status;
  var _everywhere = false;
  var _wrong = false;

  @override
  void dispose() {
    _amount.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<T?> _pick<T>(String title, List<(T, String)> options) => showMsgSheet<T>(
    context,
    builder: (sheet) => MsgBottomSheet(
      title: title,
      child: MsgGroup(
        children: [for (final (value, label) in options) MsgListRow(title: label, onTap: () => Navigator.of(sheet).pop(value))],
      ),
    ),
  );

  Future<void> _save() async {
    final amount = parseMoney(_amount.text);
    if (amount == null) return setState(() => _wrong = true);
    final api = ref.read(moneyApiProvider);
    final name = _name.text.trim();
    await api.edit(
      _row.id,
      MoneyEdit(
        amount: amount == _row.amount && !_adding ? null : amount,
        currency: _row.currency == null || _adding ? _row.currency ?? 'INR' : null,
        incoming: _incoming == _row.incoming && !_adding ? null : _incoming,
        merchant: name.isEmpty || name == _row.merchant ? null : name,
        renameAll: _everywhere,
        ending: _ending == _row.ending ? null : _ending,
        day: _day == _row.day ? null : _day,
        status: _status == _row.status && !_adding ? null : _status,
      ),
    );
    if (!mounted) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    moneyDone(overlay, context, api, _adding ? 'Added' : 'Saved');
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bank = widget.d.bank;
    final accounts = ref.watch(moneyBankProvider(bank)).valueOrNull?.accounts ?? const <MoneyAccount>[];
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: MsgSpace.sm),
      child: Text(text, style: theme.textTheme.labelMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
    );
    Widget field(String name, Widget child) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [label(name), child]);
    Widget choice(String name, String value, VoidCallback onTap) => field(
      name,
      Semantics(
        button: true,
        label: '$name, $value',
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: MsgShape.largeR,
          child: InkWell(
            borderRadius: MsgShape.largeR,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg),
                child: Row(
                  children: [
                    Expanded(
                      child: MsgReveal(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(key: ValueKey(value), width: double.infinity, child: Text(value, style: theme.textTheme.bodyLarge)),
                      ),
                    ),
                    const Icon(Icons.expand_more_rounded),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Widget chips(String name, List<(bool, String, VoidCallback)> list) => field(
      name,
      Wrap(
        spacing: MsgSpace.sm,
        children: [for (final (selected, text, onTap) in list) MsgChip(label: text, selected: selected, showCheck: false, onTap: onTap)],
      ),
    );

    return MsgFormScaffold(
      appBar: MsgAppBar(showBack: true, closeIcon: true, title: _adding ? 'Add transaction' : 'Edit transaction'),
      bottomAction: AppButton(label: 'Save', type: AppButtonType.primary, fullWidth: true, onPressed: _save),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.screenMargin,
        children: [
          field(
            'Amount',
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => _wrong ? setState(() => _wrong = false) : null,
              decoration: InputDecoration(prefixText: _row.currency == null || _row.currency == 'INR' ? '₹' : '${_row.currency} ', errorText: _wrong ? 'Enter an amount' : null),
            ),
          ),
          chips('Direction', [
            (!_incoming, 'Out', () => setState(() => _incoming = false)),
            (_incoming, 'In', () => setState(() => _incoming = true)),
          ]),
          field('Paid to', TextField(controller: _name, textCapitalization: TextCapitalization.words)),
          if (_row.merchant != null)
            chips('Change the name for', [
              (!_everywhere, 'Only this', () => setState(() => _everywhere = false)),
              (_everywhere, 'All from this name', () => setState(() => _everywhere = true)),
            ]),
          choice('Account', _ending == null ? bank : '$bank XX$_ending', () async {
            final picked = await _pick('Account', [
              for (final a in accounts)
                if (a.ending != null) (a.ending!, a.name ?? accountTitle(a.kind, a.ending)),
            ]);
            if (picked != null) setState(() => _ending = picked);
          }),
          choice('Date', dayText(_day, year: true), () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: dayDate(_day),
              firstDate: DateTime.utc(2000),
              lastDate: dayDate(_row.day + 366),
            );
            if (picked != null) setState(() => _day = epochDay(picked));
          }),
          choice('Status', statusWord(_status, _incoming), () async {
            final picked = await _pick('Status', [for (final s in _statuses) (s, statusWord(s, _incoming))]);
            if (picked != null) setState(() => _status = picked);
          }),
        ],
      ),
    );
  }
}
