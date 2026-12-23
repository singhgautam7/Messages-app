import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/data/apis.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import 'widgets/chat_tokens.dart';
import 'widgets/sheets.dart';

/// New message: pick people. Contact search needs a channel command that comes later.
class RecipientsPage extends ConsumerStatefulWidget {
  const RecipientsPage({this.text, super.key});

  /// From a share or a link: goes into the composer.
  final String? text;

  @override
  ConsumerState<RecipientsPage> createState() => _RecipientsPageState();
}

/// Digits with the usual marks, three digits or more: something a text can go to.
String? phoneNumberFrom(String typed) {
  final t = typed.trim();
  if (!RegExp(r'^\+?[\d ()-]+$').hasMatch(t)) return null;
  final digits = t.replaceAll(RegExp(r'[^\d+]'), '');
  return digits.replaceAll('+', '').length >= 3 ? digits : null;
}

class _RecipientsPageState extends ConsumerState<RecipientsPage> {
  final _field = TextEditingController();
  final _numbers = <String>[];
  bool _busy = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _add() {
    final n = phoneNumberFrom(_field.text);
    if (n == null) return;
    setState(() {
      if (!_numbers.contains(n)) _numbers.add(n);
      _field.clear();
    });
  }

  Future<void> _next() async {
    _add();
    if (_numbers.isEmpty || _busy) return;
    _busy = true;
    try {
      final id = await ref.read(threadApiProvider).chatFor(List.of(_numbers));
      if (mounted) context.pushReplacement(Routes.chat(id), extra: widget.text);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant);
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: 13),
              child: Row(
                spacing: MsgSpace.sm,
                children: [
                  AppIconButton(icon: Icons.close_rounded, semanticLabel: 'Close', onPressed: () => context.canPop() ? context.pop() : context.go(Routes.home)),
                  Expanded(child: Semantics(header: true, child: Text('New message', style: theme.textTheme.titleLarge))),
                ],
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: _field,
                builder: (context, _) {
                  final typed = _field.text.trim();
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, 0, MsgSpace.screenMargin, MsgSpace.xl),
                    children: [
                      Text('TO', style: theme.textTheme.labelMedium!.copyWith(color: cs.onSurfaceVariant, letterSpacing: 0.8, fontWeight: FontWeight.w600)),
                      const SizedBox(height: MsgSpace.sm),
                      TextField(
                        controller: _field,
                        autofocus: true,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.done,
                        onEditingComplete: _add,
                        decoration: const InputDecoration(hintText: 'Phone number'),
                      ),
                      if (_numbers.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: MsgSpace.md),
                          child: Wrap(
                            spacing: MsgSpace.sm,
                            children: [
                              for (final n in _numbers)
                                InputChip(
                                  label: Text(n),
                                  deleteButtonTooltipMessage: 'Remove $n',
                                  materialTapTargetSize: MaterialTapTargetSize.padded,
                                  onDeleted: () => setState(() => _numbers.remove(n)),
                                ),
                            ],
                          ),
                        ),
                      if (typed.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        SheetCard(
                          children: [
                            ListTile(
                              minTileHeight: 64,
                              leading: Container(
                                width: ChatSize.avatar,
                                height: ChatSize.avatar,
                                decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: MsgShape.mediumR),
                                child: Icon(Icons.dialpad_rounded, size: 20, color: cs.onPrimaryContainer),
                              ),
                              title: Text('Send to "$typed"', style: theme.textTheme.titleMedium),
                              subtitle: Text('Type a full number', style: muted),
                              onTap: phoneNumberFrom(typed) == null ? null : _add,
                            ),
                          ],
                        ),
                      ],
                      if (_numbers.length > 1) ...[
                        const SizedBox(height: 20),
                        SheetCard(
                          children: [
                            ListTile(
                              minTileHeight: 64,
                              leading: const Icon(Icons.group_outlined),
                              title: Text('Send as a group', style: theme.textTheme.titleMedium),
                              subtitle: Text('Everyone sees each other. Sent as MMS', style: muted),
                            ),
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, 0, MsgSpace.screenMargin, MsgSpace.xl),
              child: ListenableBuilder(
                listenable: _field,
                builder: (context, _) => AppButton(
                  label: 'Next',
                  type: AppButtonType.primary,
                  fullWidth: true,
                  onPressed: _numbers.isNotEmpty || phoneNumberFrom(_field.text) != null ? _next : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
