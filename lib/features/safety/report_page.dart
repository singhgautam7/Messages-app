import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../core/utils/locale_font.dart';
import '../../shared/widgets/msg_choice.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/timed_snackbar.dart';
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

/// Board `Report`, without the masked message: nothing from a message goes in. The preview is what is sent.
class ReportPage extends ConsumerStatefulWidget {
  const ReportPage({super.key});

  @override
  ConsumerState<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends ConsumerState<ReportPage> {
  final _what = TextEditingController();
  final _body = TextEditingController();
  String _kind = reportKinds.last;

  /// Once the user edits the preview it is theirs.
  bool _edited = false;

  @override
  void dispose() {
    _what.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(appInfoProvider).valueOrNull;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    if (!_edited && info != null) {
      final text = '$_kind\n${_what.text.trim()}\n\nMessages ${info.version}\n${info.model}\nAndroid ${info.android}';
      if (_body.text != text) _body.text = text;
    }
    return SafetyFrame(
      title: 'Report a problem',
      closeIcon: true,
      bottom: [
        AppButton(
          label: 'Open email',
          icon: Icons.open_in_new_rounded,
          type: AppButtonType.primary,
          fullWidth: true,
          onPressed: info == null
              ? null
              : () async {
                  final sent = await ref.read(safetyApiProvider).sendMail('Messages: $_kind', _body.text);
                  if (!sent && context.mounted) {
                    showMsgSnackBar(context, 'No email app found. Write to singhgautam.dev@gmail.com.', isError: true);
                  }
                },
        ),
      ],
      children: [
        MsgChoice<String>(
          options: [for (final kind in reportKinds) (kind, kind)],
          selected: _kind,
          onChanged: (kind) => setState(() {
            _kind = kind;
            _edited = false;
          }),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MsgSpace.sm,
          children: [
            const MsgSectionHeader(title: 'What went wrong'),
            TextField(
              controller: _what,
              minLines: 1,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() => _edited = false),
            ),
          ],
        ),
        MsgGroup(
          children: [
            Padding(
              padding: const EdgeInsets.all(MsgSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: MsgSpace.sm,
                children: [
                  Text('This is what gets sent. You can edit it.', style: tt.bodySmall!.copyWith(color: cs.onSurfaceVariant)),
                  TextField(
                    controller: _body,
                    maxLines: null,
                    style: monoFont(fontSize: tt.bodySmall!.fontSize! + 1, height: 20 / 13, color: cs.onSurface),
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
