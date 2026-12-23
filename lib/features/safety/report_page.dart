import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_chips.dart';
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
      bottom: [
        AppButton(
          label: 'Open email',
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
        Wrap(
          spacing: MsgSpace.sm,
          children: [
            for (final kind in reportKinds)
              MsgChip(
                label: kind,
                selected: kind == _kind,
                emphasis: true,
                showCheck: false,
                onTap: () => setState(() {
                  _kind = kind;
                  _edited = false;
                }),
              ),
          ],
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
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MsgSpace.sm,
          children: [
            Text('This is what gets sent. You can edit it.', style: tt.bodySmall!.copyWith(color: cs.onSurfaceVariant)),
            TextField(controller: _body, maxLines: null, style: tt.bodyMedium, onChanged: (_) => _edited = true),
          ],
        ),
        const MsgInfoLine(icon: Icons.mail_outline_rounded, text: 'Opens your email app. You send it yourself.'),
      ],
    );
  }
}
