import 'package:flutter/material.dart';

import '../../core/motion/expand_collapse.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/msg_ink_well.dart';
import '../../shared/widgets/msg_list.dart';
import 'page_frame.dart';

/// Boards `Faq` and `FaqAnswers`.
const faq = [
  (
    'Why no chat features (RCS)?',
    "Messages sends and receives SMS and MMS only. Android gives apps like this one no public way to use RCS, so RCS chats stay with apps that carriers or Google support. If you had RCS on, turn it off so that people's messages reach you as SMS.",
  ),
  (
    'Why are small payments missing?',
    'From 1 January 2027, Indian banks may skip SMS for payments of ₹500 or less. Totals here count only what your bank texts say.',
  ),
  (
    "Why didn't a delivery update?",
    'A card is only as fresh as the last text from the shop or courier. The time under it says when that was.',
  ),
  (
    'Which SIM will be used?',
    'The SIM of the last message you received in that chat, unless you lock one. The line above the text field always says which.',
  ),
  (
    'Will a scheduled message always send on time?',
    'The phone must be on and have signal. Without the alarm permission it may be sent late.',
  ),
  ('Who can see my messages?', 'Only you. The app has no internet permission, no account and no ads.'),
];

class FaqPage extends StatelessWidget {
  const FaqPage({super.key});

  @override
  Widget build(BuildContext context) => SafetyFrame(
    title: 'FAQ',
    children: [MsgGroup(children: [for (final (q, a) in faq) _Question(q, a)])],
  );
}

class _Question extends StatefulWidget {
  const _Question(this.question, this.answer);
  final String question;
  final String answer;

  @override
  State<_Question> createState() => _QuestionState();
}

class _QuestionState extends State<_Question> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      expanded: _open,
      child: MsgInkWell.row(
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.sm + 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The board's row is 60 high.
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: MsgSpace.xxl + MsgSpace.sm),
                child: Row(
                  spacing: MsgSpace.md,
                  children: [
                    Expanded(child: Text(widget.question, style: tt.titleMedium)),
                    ChevronTurn(expanded: _open, openDegrees: 180, color: cs.onSurfaceVariant),
                  ],
                ),
              ),
              ExpandCollapse(
                expanded: _open,
                child: Padding(
                  padding: const EdgeInsets.only(top: MsgSpace.sm),
                  child: Text(widget.answer, style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
