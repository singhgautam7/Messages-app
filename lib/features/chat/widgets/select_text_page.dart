import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_icon_button.dart';
import 'chat_tokens.dart';

/// Board SelectText: characters of one message, chosen by dragging.
class SelectTextPage extends StatefulWidget {
  const SelectTextPage({required this.text, required this.onCopy, required this.onShare, super.key});
  final String text;
  final void Function(String part) onCopy;
  final void Function(String part) onShare;

  @override
  State<SelectTextPage> createState() => _SelectTextPageState();
}

class _SelectTextPageState extends State<SelectTextPage> {
  late final _field = _Marked(text: widget.text);
  final _focus = FocusNode();

  @override
  void dispose() {
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// What is chosen, or all of it.
  String get _part {
    final s = _field.selection;
    return s.isValid && !s.isCollapsed ? s.textInside(widget.text) : widget.text;
  }

  void _copy() {
    widget.onCopy(_part);
    Navigator.of(context).pop();
  }

  void _selectAll() {
    _focus.requestFocus();
    _field.selection = TextSelection(baseOffset: 0, extentOffset: widget.text.length);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final button = TextButton.styleFrom(foregroundColor: cs.onInverseSurface, minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget));
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MsgSpace.md, vertical: MsgSpace.sm),
              child: Row(
                spacing: MsgSpace.sm,
                children: [
                  AppIconButton(icon: Icons.close_rounded, semanticLabel: 'Done', onPressed: () => Navigator.of(context).pop()),
                  Expanded(child: Text('Copy a part', style: theme.textTheme.titleMedium!.copyWith(fontSize: 18))),
                ],
              ),
            ),
            Expanded(
              child: Align(
                alignment: const Alignment(-1, -0.3),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(MsgSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: MsgSpace.xl,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: ChatSize.padH),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHigh,
                          borderRadius: const BorderRadius.all(Radius.circular(ChatSize.radius)).copyWith(bottomLeft: const Radius.circular(ChatSize.tail)),
                        ),
                        child: IntrinsicWidth(
                          child: TextSelectionTheme(
                            data: TextSelectionThemeData(selectionColor: cs.primary, selectionHandleColor: cs.primary),
                            child: TextField(
                            controller: _field,
                            focusNode: _focus,
                            readOnly: true,
                            maxLines: null,
                            style: theme.textTheme.bodyLarge!.copyWith(fontSize: 18, height: 26 / 18),
                            decoration: const InputDecoration.collapsed(hintText: null, filled: false),
                            // The bar below does what the pop-up would, and marks a code as sensitive.
                            contextMenuBuilder: (_, _) => const SizedBox.shrink(),
                          ),
                          ),
                        ),
                      ),
                      Material(
                        color: cs.inverseSurface,
                        shape: const StadiumBorder(),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: ChatSize.tail),
                          child: Wrap(
                            children: [
                              TextButton(style: button, onPressed: _copy, child: const Text('Copy')),
                              TextButton(style: button, onPressed: () => widget.onShare(_part), child: const Text('Share')),
                              TextButton(style: button, onPressed: _selectAll, child: const Text('Select all')),
                            ],
                          ),
                        ),
                      ),
                    ],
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

/// The chosen characters in the colour that reads on the selection.
class _Marked extends TextEditingController {
  _Marked({super.text});

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final s = selection;
    if (!s.isValid || s.isCollapsed) return TextSpan(text: text, style: style);
    return TextSpan(
      style: style,
      children: [
        TextSpan(text: s.textBefore(text)),
        TextSpan(text: s.textInside(text), style: TextStyle(color: Theme.of(context).colorScheme.onPrimary)),
        TextSpan(text: s.textAfter(text)),
      ],
    );
  }
}
