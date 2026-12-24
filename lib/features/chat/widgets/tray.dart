import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/channel/compose.g.dart';
import '../../../core/errors/error_table.dart';
import '../../../core/format/format.dart';
import '../../../core/motion/motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_icon_button.dart';
import 'chat_tokens.dart';
import 'compose_controller.dart';
import 'grow.dart';

const double _thumb = 88;

/// Above the field: the error, then what is attached and its size (boards ComposeMms, ComposeTooBig).
class AttachTray extends StatefulWidget {
  const AttachTray({required this.compose, required this.onChooseAgain, super.key});
  final ComposeController compose;
  final VoidCallback onChooseAgain;

  @override
  State<AttachTray> createState() => _AttachTrayState();
}

class _AttachTrayState extends State<AttachTray> {
  /// What is drawn: the attached files, and those still shrinking away.
  late final _shown = <ComposeFile>[...widget.compose.files];

  /// Files that were here when the tray came: they arrive with it.
  late final _first = <ComposeFile>{...widget.compose.files};

  @override
  Widget build(BuildContext context) {
    final compose = widget.compose;
    final onChooseAgain = widget.onChooseAgain;
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    // The controller changes its list in place, so the difference is taken here.
    if (off) _shown.removeWhere((f) => !compose.files.contains(f));
    _shown.addAll(compose.files.where((f) => !_shown.contains(f)));
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final error = compose.error ?? (compose.tooBig ? errorFor('E-43', [formatBytes(compose.maxBytes)]) : null);
    final t = context.msg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MsgReveal(
          child: error == null
              ? null
              : Container(
            key: ValueKey(error.message),
            margin: const EdgeInsets.only(bottom: MsgSpace.xs),
            padding: const EdgeInsets.fromLTRB(MsgSpace.lg, ChatSize.padH, MsgSpace.xs, ChatSize.padH),
            decoration: BoxDecoration(color: t.scamContainer, borderRadius: MsgShape.cardR),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: ChatSize.padV,
              children: [
                Icon(Icons.error_outline_rounded, color: t.onScamContainer),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(error.message, style: theme.textTheme.bodyMedium!.copyWith(color: t.onScamContainer, fontWeight: FontWeight.w600)),
                      if (error.button != null)
                        TextButton(
                          onPressed: onChooseAgain,
                          style: TextButton.styleFrom(minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget), padding: EdgeInsets.zero),
                          child: Text(error.button!),
                        ),
                    ],
                  ),
                ),
                AppIconButton(icon: Icons.close_rounded, semanticLabel: 'Dismiss', onPressed: compose.dismissError),
              ],
            ),
          ),
        ),
        if (_shown.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(MsgSpace.xs, 0, MsgSpace.xs, MsgSpace.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: MsgSpace.md,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (i, f) in _shown.indexed)
                          Grow(
                            key: ObjectKey(f),
                            present: compose.files.contains(f),
                            animateIn: !_first.contains(f),
                            onGone: () => setState(() => _shown.remove(f)),
                            child: Padding(
                              padding: EdgeInsets.only(left: i == 0 ? 0 : MsgSpace.sm),
                              child: _Attached(file: f, onRemove: () => compose.remove(f)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: 120,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: ChatSize.tail,
                    children: [
                      Text(compose.sizeLine, style: theme.textTheme.labelMedium!.copyWith(color: cs.onSurfaceVariant)),
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: compose.maxBytes == 0 ? 0 : (compose.bytes / compose.maxBytes).clamp(0, 1).toDouble()),
                        duration: off ? Duration.zero : MsgMotion.fxDefault,
                        curve: MsgMotion.curveEffects,
                        builder: (context, v, _) => LinearProgressIndicator(
                          value: v,
                          color: compose.tooBig ? cs.error : cs.primary,
                          backgroundColor: cs.surfaceContainerHigh,
                          semanticsLabel: 'Size',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Attached extends StatelessWidget {
  const _Attached({required this.file, required this.onRemove});
  final ComposeFile file;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final image = file.mime.startsWith('image/');
    final icon = file.mime.startsWith('video/')
        ? Icons.videocam_outlined
        : file.mime.startsWith('audio/')
        ? Icons.mic_none_rounded
        : file.mime.contains('vcard')
        ? Icons.person_outline_rounded
        : Icons.insert_drive_file_outlined;
    final px = (_thumb * MediaQuery.devicePixelRatioOf(context)).round();
    final other = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: ChatSize.tail,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: MsgSpace.sm),
          child: Icon(icon, color: cs.onSurfaceVariant),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: MsgSpace.sm),
          child: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall),
        ),
        const SizedBox(height: MsgSpace.lg),
      ],
    );
    return SizedBox.square(
      dimension: _thumb,
      child: ClipRRect(
        borderRadius: MsgShape.cardR,
        child: ColoredBox(
          color: cs.surfaceContainerHigh,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (image) Image.file(File(file.path), cacheWidth: px, fit: BoxFit.cover, semanticLabel: 'Attached picture', errorBuilder: (_, _, _) => other) else other,
              Positioned(
                right: 0,
                top: 0,
                child: Semantics(
                  button: true,
                  label: 'Remove ${file.name}',
                  child: InkWell(
                    onTap: onRemove,
                    child: SizedBox.square(
                      dimension: MsgSpace.tapTarget,
                      child: Center(child: CircleAvatar(radius: 14, backgroundColor: cs.inverseSurface, child: Icon(Icons.close_rounded, size: 18, color: cs.onInverseSurface))),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: ChatSize.tail,
                bottom: ChatSize.tail,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: cs.inverseSurface, borderRadius: MsgShape.smallR),
                  child: Text('MMS', style: theme.textTheme.labelSmall!.copyWith(color: cs.onInverseSurface)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String clockOf(int ms) => '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}';

/// While the microphone is held (board Recording).
class RecordingBar extends StatelessWidget {
  const RecordingBar({required this.compose, super.key});
  final ComposeController compose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final ms = DateTime.now().difference(compose.recordingSince ?? DateTime.now()).inMilliseconds;
    return Semantics(
      liveRegion: true,
      child: Row(
        spacing: MsgSpace.sm,
        children: [
          MsgReveal(
            axis: Axis.horizontal,
            alignment: Alignment.center,
            child: Icon(
              compose.sliding ? Icons.delete_outline_rounded : Icons.fiber_manual_record_rounded,
              key: ValueKey(compose.sliding),
              color: cs.error,
            ),
          ),
          Text(clockOf(ms), style: theme.textTheme.titleMedium!.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
          Expanded(
            child: MsgReveal(
              alignment: Alignment.centerRight,
              child: SizedBox(
                key: ValueKey(compose.sliding),
                width: double.infinity,
                child: Text(
                  compose.sliding ? 'Let go to discard' : 'Let go to stop',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Listen, then send or discard (board RecordReview).
class ReviewBar extends StatelessWidget {
  const ReviewBar({required this.compose, required this.onSend, super.key});
  final ComposeController compose;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final voice = compose.voice!;
    final p = compose.playing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MsgSpace.sm,
      children: [
        Text(
          'Goes as MMS, ${formatBytes(voice.bytes)} of ${formatBytes(compose.maxBytes)}',
          style: theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant),
        ),
        Container(
          decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: MsgShape.fullR),
          child: Row(
            children: [
              AppIconButton(icon: p?.playing == true ? Icons.pause_rounded : Icons.play_arrow_rounded, semanticLabel: p?.playing == true ? 'Pause' : 'Play', onPressed: () => compose.play(voice.path)),
              Expanded(
                child: LinearProgressIndicator(
                  value: p == null || p.durationMs == 0 ? 0 : p.positionMs / p.durationMs,
                  semanticsLabel: 'Position',
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: MsgSpace.md),
                child: Text(clockOf(p?.durationMs ?? 0), style: theme.textTheme.labelLarge),
              ),
            ],
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: compose.discardVoice,
              style: TextButton.styleFrom(minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget)),
              child: const Text('Discard'),
            ),
            FilledButton.icon(
              onPressed: onSend,
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Send'),
              style: FilledButton.styleFrom(minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget)),
            ),
          ],
        ),
      ],
    );
  }
}

/// Board Dictating.
class DictatingBar extends StatelessWidget {
  const DictatingBar({required this.onDone, super.key});
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: MsgSpace.xs),
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.xs),
      decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: MsgShape.cardR),
      child: Row(
        spacing: MsgSpace.sm,
        children: [
          Icon(Icons.graphic_eq_rounded, color: cs.onSecondaryContainer),
          Expanded(child: Semantics(liveRegion: true, child: Text('Listening', style: theme.textTheme.titleMedium!.copyWith(color: cs.onSecondaryContainer)))),
          TextButton(
            onPressed: onDone,
            style: TextButton.styleFrom(minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget)),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

