import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/channel/api.g.dart';
import '../../../core/format/format.dart';
import '../../../core/motion/motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_icon_button.dart';
import 'chat_tokens.dart';
import 'compose_controller.dart';
import 'tray.dart' show clockOf;

/// What an attachment in a bubble can ask of the page.
abstract interface class AttachmentActions {
  void openAttachment(MessageRow row, Attachment part);
  void playAttachment(Attachment part);
  void addContactFrom(MessageRow row, Attachment part);
  Future<String?> videoFrame(int messageId, int partId, int maxPx);

  /// Says when the player moved.
  ComposeController get audio;
}

/// A picture from a file cross-fades from [blank] once decoded.
ImageFrameBuilder fadeInFrom(Widget blank) => (context, image, frame, sync) => sync
    ? image
    : AnimatedSwitcher(
        duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fxDefault,
        layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
        child: frame == null ? blank : image,
      );

bool isCard(String mime) => mime.toLowerCase().contains('vcard');

/// Video, audio, contact card or file. Pictures are drawn by the bubble itself.
class AttachmentTile extends StatelessWidget {
  const AttachmentTile({required this.row, required this.part, required this.actions, required this.color, super.key});
  final MessageRow row;
  final Attachment part;
  final AttachmentActions actions;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final mime = part.mime.toLowerCase();
    if (mime.startsWith('video/')) return _Video(row: row, part: part, actions: actions);
    if (mime.startsWith('audio/')) return _Audio(part: part, actions: actions, color: color);
    final theme = Theme.of(context);
    final card = isCard(mime);
    final name = part.name ?? (card ? 'Contact card' : 'File');
    return InkWell(
      onTap: () => actions.openAttachment(row, part),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(ChatSize.padH, ChatSize.padV, ChatSize.padH, ChatSize.padV),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: MsgSpace.sm,
            children: [
              Icon(card ? Icons.person_outline_rounded : Icons.insert_drive_file_outlined, color: color),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium!.copyWith(color: color)),
                    Text(formatBytes(part.bytes), style: theme.textTheme.bodySmall!.copyWith(color: color)),
                    if (card && row.incoming)
                      TextButton(
                        onPressed: () => actions.addContactFrom(row, part),
                        style: TextButton.styleFrom(minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget), padding: EdgeInsets.zero),
                        child: const Text('Add to contacts'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Video extends StatefulWidget {
  const _Video({required this.row, required this.part, required this.actions});
  final MessageRow row;
  final Attachment part;
  final AttachmentActions actions;

  @override
  State<_Video> createState() => _VideoState();
}

class _VideoState extends State<_Video> {
  Future<String?>? _frame;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final px = (ChatSize.bubble * MediaQuery.devicePixelRatioOf(context)).round();
    _frame ??= widget.actions.videoFrame(widget.row.id, widget.part.partId, px);
    return Semantics(
      button: true,
      label: 'Video, ${formatBytes(widget.part.bytes)}. Play',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => widget.actions.openAttachment(widget.row, widget.part),
        child: SizedBox(
          width: ChatSize.bubble,
          height: ChatSize.bubble * 0.62,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FutureBuilder<String?>(
                future: _frame,
                builder: (context, snap) => snap.data == null
                    ? ColoredBox(color: cs.surfaceContainerHighest)
                    : Image.file(File(snap.data!), cacheWidth: px, fit: BoxFit.cover, frameBuilder: fadeInFrom(ColoredBox(color: cs.surfaceContainerHighest)), errorBuilder: (_, _, _) => ColoredBox(color: cs.surfaceContainerHighest)),
              ),
              Center(child: CircleAvatar(radius: 24, backgroundColor: cs.inverseSurface, child: Icon(Icons.play_arrow_rounded, color: cs.onInverseSurface))),
            ],
          ),
        ),
      ),
    );
  }
}

class _Audio extends StatelessWidget {
  const _Audio({required this.part, required this.actions, required this.color});
  final Attachment part;
  final AttachmentActions actions;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final mine = 'part:${part.partId}';
    return ListenableBuilder(
      listenable: actions.audio,
      builder: (context, _) {
        final audio = actions.audio;
        final p = audio.current == mine ? audio.playing : null;
        return SizedBox(
          width: 220,
          child: Row(
            children: [
              AppIconButton(
                icon: p?.playing == true ? Icons.pause_rounded : Icons.play_arrow_rounded,
                semanticLabel: p?.playing == true ? 'Pause' : 'Play voice message',
                onPressed: () => actions.playAttachment(part),
              ),
              Expanded(
                child: LinearProgressIndicator(
                  value: p == null || p.durationMs == 0 ? 0 : p.positionMs / p.durationMs,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.25),
                  semanticsLabel: 'Position',
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: MsgSpace.sm),
                child: Text(
                  p == null ? formatBytes(part.bytes) : clockOf(p.playing ? p.positionMs : p.durationMs),
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(color: color),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A picture full screen, with what can be done with it.
class PictureViewer extends StatelessWidget {
  const PictureViewer({required this.path, required this.onSave, required this.onShare, super.key});
  final Future<String?> path;
  final VoidCallback onSave;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(MsgSpace.md),
              child: Row(
                spacing: MsgSpace.sm,
                children: [
                  AppIconButton(icon: Icons.close_rounded, semanticLabel: 'Close', onPressed: () => Navigator.of(context).pop()),
                  const Spacer(),
                  AppIconButton(icon: Icons.download_rounded, semanticLabel: 'Save to phone', onPressed: onSave),
                  AppIconButton(icon: Icons.share_outlined, semanticLabel: 'Share', onPressed: onShare),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<String?>(
                future: path,
                builder: (context, snap) {
                  if (snap.data == null) {
                    return Center(child: snap.connectionState == ConnectionState.done ? const Text("Couldn't open that file.") : const CircularProgressIndicator());
                  }
                  return InteractiveViewer(
                    maxScale: 6,
                    child: Center(
                      child: Image.file(File(snap.data!), semanticLabel: 'Picture', frameBuilder: fadeInFrom(const Center(child: CircularProgressIndicator()))),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
