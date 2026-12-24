import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/breakpoints.dart';
import '../../shared/widgets/msg_app_bar.dart';

/// The frame of the settings pages, with buttons pinned at the bottom: the main one last.
class SafetyFrame extends StatelessWidget {
  const SafetyFrame({super.key, required this.title, required this.children, this.bottom = const [], this.closeIcon = false});
  final bool closeIcon;
  final String title;
  final List<Widget> children;
  final List<Widget> bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: MsgHeaderPage(
            header: MsgAppBar(showBack: true, closeIcon: closeIcon, title: title),
            body: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                MsgSpace.screenMargin,
                0,
                MsgSpace.screenMargin,
                bottom.isEmpty ? MsgSpace.xxl + systemNavBarInset(context) : MsgSpace.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MsgHeaderPage.gap(),
                  const SizedBox(height: MsgSpace.xs),
                  for (final (i, child) in children.indexed) ...[if (i > 0) const SizedBox(height: MsgSpace.screenMargin), child],
                ],
              ),
            ),
          ),
        ),
        if (bottom.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(
              MsgSpace.screenMargin,
              0,
              MsgSpace.screenMargin,
              MsgSpace.xl + MediaQuery.viewPaddingOf(context).bottom,
            ),
            child: Column(mainAxisSize: MainAxisSize.min, spacing: MsgSpace.sm, children: bottom),
          ),
      ],
    ),
  );
}
