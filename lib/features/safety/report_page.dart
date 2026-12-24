import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/safety.g.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/locale_font.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_ink_well.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/timed_snackbar.dart';
import '../settings/setting_rows.dart';
import 'page_frame.dart';
import 'safety_providers.dart';

const reportKinds = [
  'Wrong category',
  'Wrong amount or account',
  'Missed transaction',
  'Scam not flagged',
  'Sending or receiving',
  'Other',
];

/// What a mail to the developer says about the phone.
String versionLines(SafetyAppInfo info) => 'Messages ${info.version}\n${info.model}\nAndroid ${info.android}';

/// Opens the mail app, and says so where there is none.
Future<void> openMail(BuildContext context, WidgetRef ref, String subject, String body) async {
  if (!await ref.read(safetyApiProvider).sendMail(subject, body) && context.mounted) {
    showMsgSnackBar(context, 'No email app found. Write to singhgautam.dev@gmail.com.', isError: true);
  }
}

/// Boards `Report` and `ReportPick`. The preview is what is sent.
class ReportPage extends ConsumerStatefulWidget {
  const ReportPage({super.key, this.chatId});

  /// Where the masked message comes from. Null: none is offered.
  final int? chatId;

  @override
  ConsumerState<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends ConsumerState<ReportPage> {
  final _what = TextEditingController();
  final _body = TextEditingController();
  String _kind = reportKinds.last;
  bool _add = true;

  /// Once the user edits the preview it is theirs.
  bool _edited = false;

  @override
  void dispose() {
    _what.dispose();
    _body.dispose();
    super.dispose();
  }

  /// In an edited preview the switch only takes out or puts back the message as it was.
  void _setMasked(bool on, String masked) {
    if (_edited) {
      final text = _body.text;
      if (on) {
        if (!text.contains(masked)) _body.text = '$text\n\n$masked';
      } else if (text.contains(masked)) {
        _body.text = text.replaceFirst('$masked\n\n', '').replaceFirst(masked, '');
      } else {
        showMsgSnackBar(context, 'You changed that message. Delete it in the preview.', isError: true);
        return;
      }
    }
    setState(() => _add = on);
  }

  Future<void> _pickKind() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final kind = await showMsgSheet<String>(context, builder: (_) => _KindSheet(_kind));
    if (kind != null && mounted) setState(() => _kind = kind);
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(appInfoProvider).valueOrNull;
    final chat = widget.chatId;
    final masked = chat == null ? null : ref.watch(maskedProvider(chat)).valueOrNull;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    if (!_edited && info != null) {
      final what = _what.text.trim();
      final text = [if (what.isNotEmpty) what, if (_add) ?masked, versionLines(info)].join('\n\n');
      if (_body.text != text) _body.text = text;
    }
    Widget labelled(String label, Widget child) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MsgSpace.sm,
      children: [Text(label, style: tt.titleSmall!.copyWith(color: cs.onSurfaceVariant)), child],
    );
    return SafetyFrame(
      title: 'Report a problem',
      closeIcon: true,
      bottom: [
        AppButton(
          label: 'Open email',
          icon: Icons.open_in_new_rounded,
          type: AppButtonType.primary,
          fullWidth: true,
          onPressed: info == null ? null : () => openMail(context, ref, 'Messages: $_kind', _body.text),
        ),
      ],
      children: [
        labelled(
          'What is it about?',
          Semantics(
            button: true,
            child: Material(
              color: cs.surfaceContainerHigh,
              borderRadius: MsgShape.largeR,
              clipBehavior: Clip.antiAlias,
              child: MsgInkWell(
                onTap: _pickKind,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.sm),
                    child: Row(
                      children: [
                        Expanded(child: Text(_kind, style: tt.bodyLarge)),
                        Icon(Icons.expand_more_rounded, color: cs.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        labelled(
          'Describe the issue',
          TextField(
            controller: _what,
            minLines: 4,
            maxLines: null,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            buildCounter: (context, {required currentLength, required isFocused, maxLength}) => Text(
              '$currentLength of $maxLength',
              style: tt.bodySmall!.copyWith(color: cs.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (masked != null)
          MsgGroup(
            children: [
              RowShell(
                icon: Icons.visibility_off_outlined,
                label: 'Add masked message',
                line: 'Names, numbers and links are hidden',
                onTap: () => _setMasked(!_add, masked),
                trailing: Switch(value: _add, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap, onChanged: (on) => _setMasked(on, masked)),
              ),
            ],
          ),
        MsgGroup(
          children: [
            Padding(
              padding: const EdgeInsets.all(MsgSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: MsgSpace.md,
                children: [
                  Text('This is what gets sent. You can edit it.', style: tt.bodySmall!.copyWith(color: cs.onSurfaceVariant)),
                  TextField(
                    controller: _body,
                    maxLines: null,
                    style: monoFont(fontSize: tt.bodyMedium!.fontSize, height: 20 / 14, color: cs.onSurface),
                    decoration: const InputDecoration(
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                    onChanged: (_) => _edited = true,
                  ),
                ],
              ),
            ),
          ],
        ),
        const MsgInfoLine(icon: Icons.mail_outline_rounded, text: 'Opens your email app. You send it yourself.'),
      ],
    );
  }
}

/// Board `ReportPick`.
class _KindSheet extends StatelessWidget {
  const _KindSheet(this.selected);
  final String selected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return MsgBottomSheet(
      title: 'What is it about?',
      showClose: false,
      child: MsgGroup(
        children: [
          for (final kind in reportKinds)
            MergeSemantics(
              child: Semantics(
                inMutuallyExclusiveGroup: true,
                checked: kind == selected,
                button: true,
                child: MsgInkWell.row(
                  onTap: () => Navigator.pop(context, kind),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.sm),
                      child: Row(
                        spacing: MsgSpace.md,
                        children: [
                          Icon(
                            kind == selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                            color: kind == selected ? cs.primary : cs.outline,
                          ),
                          Expanded(child: Text(kind, style: kind == selected ? tt.titleMedium : tt.bodyLarge)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
