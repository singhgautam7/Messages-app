import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_choice.dart';
import '../../shared/widgets/msg_list.dart';
import 'page_frame.dart';
import 'report_page.dart';
import 'safety_providers.dart';

const _kinds = ['Bug report', 'Feature request', 'Other'];

/// Boards `Feedback` and `FeedbackEmpty`. Nothing about messages goes into the mail.
class FeedbackPage extends ConsumerStatefulWidget {
  const FeedbackPage({super.key});

  @override
  ConsumerState<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends ConsumerState<FeedbackPage> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  String _kind = _kinds.first;

  /// Send was pressed with nothing written.
  bool _empty = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(appInfoProvider).valueOrNull;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return SafetyFrame(
      title: 'Feedback',
      bottom: [
        AppButton(
          label: 'Send feedback',
          icon: Icons.send_outlined,
          type: AppButtonType.primary,
          fullWidth: true,
          onPressed: info == null
              ? null
              : () {
                  final text = _text.text.trim();
                  if (text.isEmpty) {
                    setState(() => _empty = true);
                    _focus.requestFocus();
                    return;
                  }
                  openMail(context, ref, 'Messages: $_kind', '$text\n\n${versionLines(info)}');
                },
        ),
      ],
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const MsgSectionHeader(title: 'Feedback type'),
            MsgChoice<String>(
              options: [for (final k in _kinds) (k, k)],
              selected: _kind,
              padding: MsgSpace.md,
              onChanged: (k) => setState(() => _kind = k),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const MsgSectionHeader(title: 'Your message'),
            TextField(
              controller: _text,
              focusNode: _focus,
              minLines: 6,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) {
                if (_empty) setState(() => _empty = false);
              },
              decoration: InputDecoration(
                hintText: 'What went wrong, or what would you like?',
                hintMaxLines: 3,
                fillColor: _empty ? cs.errorContainer : null,
                hintStyle: _empty ? tt.bodyLarge!.copyWith(color: cs.onErrorContainer) : null,
              ),
            ),
            MsgReveal(
              child: !_empty
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(top: MsgSpace.sm),
                      child: Semantics(
                        liveRegion: true,
                        child: Row(
                          spacing: MsgSpace.sm,
                          children: [
                            Icon(Icons.error_outline_rounded, size: 20, color: cs.error),
                            Expanded(child: Text('Write your message first.', style: tt.bodyMedium!.copyWith(color: cs.error))),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
        const MsgGroup(
          children: [
            Padding(
              padding: EdgeInsets.all(MsgSpace.lg),
              child: MsgInfoLine(
                padding: EdgeInsets.zero,
                text: 'Opens your email app. Your phone model, Android version and app version are added. Your messages are not.',
              ),
            ),
          ],
        ),
      ],
    );
  }
}
