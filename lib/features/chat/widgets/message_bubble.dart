import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../app/feature_ui.dart';
import '../../../core/channel/api.g.dart';
import '../../../core/errors/error_table.dart';
import '../../../core/format/format.dart';
import '../../../core/motion/motion.dart';
import '../../../core/theme/app_theme.dart';
import 'attachments.dart';
import '../../../shared/widgets/sim_badge.dart';
import 'chat_tokens.dart';
import 'links.dart';
import 'smart_header.dart';

/// What a bubble can ask of the page. One object for the life of the page.
abstract interface class BubbleActions implements AttachmentActions {
  /// Delete, for a picture that can't be fetched any more.
  Future<void> remove(MessageRow row);

  void hold(MessageRow row);
  void link(MessageRow row, TextLink link);
  void holdLink(MessageRow row, TextLink link);
  void errorButton(MessageRow row, AppError error);
  void cancelSend(MessageRow row);
  void copyCode(String code);
  void download(MessageRow row);
  Future<String?> thumbnail(int messageId, int partId, int maxPx);
  DateTime now();
}

/// What the neighbours decide about a bubble.
typedef BubbleLayout = ({bool joinsAbove, bool showMeta, String? sender, bool h24, bool scam});

/// One message: the bubble, then the time, SIM and state under it.
class MessageBubble extends StatelessWidget {
  const MessageBubble({required this.row, required this.layout, required this.actions, this.lifted = false, super.key});

  /// Just sent: its colour starts as the field's (HANDOFF section 9).
  final bool lifted;
  final MessageRow row;
  final BubbleLayout layout;
  final BubbleActions actions;

  bool get _scheduled =>
      row.state == MessageState.queued &&
      row.sendAtMs != null &&
      row.sendAtMs! - actions.now().millisecondsSinceEpoch > scheduledAfter.inMilliseconds;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final t = context.msg;
    final mine = !row.incoming;
    final scheduled = _scheduled;
    final fg = !mine || scheduled ? cs.onSurface : t.onSent;
    final fill = scheduled ? cs.surface.withValues(alpha: 0) : (mine ? t.sent : cs.surfaceContainerHigh);
    const big = Radius.circular(ChatSize.radius), small = Radius.circular(ChatSize.tail);
    final top = layout.joinsAbove ? small : big;
    final radius = mine
        ? BorderRadius.only(topLeft: big, topRight: top, bottomRight: small, bottomLeft: big)
        : BorderRadius.only(topLeft: top, topRight: big, bottomRight: big, bottomLeft: small);
    final header = smartHeaderFor(context, row, onCopy: actions.copyCode);
    final pictures = row.picture != PictureState.none && row.picture != PictureState.ready;
    final textStyle = theme.textTheme.bodyLarge!.copyWith(color: fg, height: 22 / 16);

    // Over the words of what was received: a transaction or parcel line, as wide
    // as the headed bubble (boards ChatBank and ChatDelivery).
    final extra = row.incoming ? messageExtra(row) : null;

    Widget? text;
    if (row.text.isNotEmpty) {
      text = Padding(
        // A little more under the words of a bubble with a line over them, as on the boards.
        padding: EdgeInsets.fromLTRB(ChatSize.padH, ChatSize.padV, ChatSize.padH, extra == null ? ChatSize.padV : MsgSpace.md),
        child: LinkText(
          text: row.text,
          style: textStyle,
          linkStyle: row.scam || layout.scam
              ? textStyle.copyWith(color: cs.onSurfaceVariant)
              : textStyle.copyWith(decoration: TextDecoration.underline, decorationColor: fg),
          onTap: (l) => actions.link(row, l),
          onHold: (l) => l == null ? actions.hold(row) : actions.holdLink(row, l),
        ),
      );
    }

    final attachments = [
      for (final a in row.attachments)
        if (a.mime.startsWith('image/'))
          GestureDetector(
            onTap: () => actions.openAttachment(row, a),
            child: _Picture(messageId: row.id, part: a, actions: actions),
          )
        else if (a.mime != 'text/plain' && a.mime != 'application/smil')
          AttachmentTile(row: row, part: a, actions: actions, color: fg),
    ];

    final maxWidth = header != null || extra != null ? ChatSize.headed : ChatSize.bubble;
    Widget? body;
    if (header != null || text != null || attachments.isNotEmpty || extra != null) {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: header != null ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
        children: [?header, ?extra, ...attachments, ?text],
      );
      body = header != null ? SizedBox(width: maxWidth, child: body) : body;
      Widget shaped(Color color, Widget? child) => Material(
        color: color,
        shape: RoundedRectangleBorder(borderRadius: radius),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
      body = lifted && MsgMotion.levelOf(context) != MotionLevel.off
          ? TweenAnimationBuilder<Color?>(
              tween: ColorTween(begin: cs.surfaceContainerHigh, end: fill),
              duration: MsgMotion.fast,
              curve: MsgMotion.curveEffects,
              child: body,
              builder: (context, color, child) => shaped(color!, child),
            )
          : shaped(fill, body);
      if (scheduled) body = CustomPaint(foregroundPainter: _Dashed(cs.outline, radius), child: body);
    }

    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (layout.sender != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(MsgSpace.xs, MsgSpace.xs, MsgSpace.xs, 2),
            child: Text(layout.sender!, style: theme.textTheme.labelMedium!.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
          ),
        // Waiting, downloading, failed and then gone: each turns into the next.
        if (row.mms)
          MsgReveal(
            alignment: Alignment.topLeft,
            child: pictures
                ? _PictureCard(key: ValueKey(row.picture), row: row, actions: actions)
                : const SizedBox.shrink(key: ValueKey('none')),
          ),
        ?body,
        // Sending, sent, failed and the undo countdown cross-fade; the line comes and goes with its group.
        MsgReveal(
          alignment: mine ? Alignment.topRight : Alignment.topLeft,
          child: layout.showMeta
              ? _Meta(
                  key: ValueKey((row.state, scheduled, row.sendAtMs == null, row.errorId)),
                  row: row,
                  layout: layout,
                  actions: actions,
                  scheduled: scheduled,
                )
              : const SizedBox.shrink(key: ValueKey('none')),
        ),
      ],
    );

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        // Read as one message; its buttons stay buttons of their own.
        child: Semantics(
          container: true,
          label: mine ? 'You' : (row.senderName ?? 'Received'),
          onLongPressHint: 'Message options',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: () {
              MsgHaptics.longPress();
              actions.hold(row);
            },
            child: column,
          ),
        ),
      ),
    );
  }
}

/// What a search in the chat is looking for, marked in the bubbles.
class SearchWords extends InheritedWidget {
  const SearchWords({required this.words, required super.child, super.key});
  final String words;

  @override
  bool updateShouldNotify(SearchWords old) => old.words != words;
}

/// The message text with its links tappable.
class LinkText extends StatefulWidget {
  const LinkText({required this.text, required this.style, required this.linkStyle, required this.onTap, required this.onHold, super.key});

  /// Held: the link under the finger, or null.
  final void Function(TextLink?) onHold;
  final String text;
  final TextStyle style;
  final TextStyle linkStyle;
  final void Function(TextLink) onTap;

  @override
  State<LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<LinkText> {
  late List<TextLink> _links = findLinks(widget.text);
  final _taps = <TapGestureRecognizer>[];
  final _paragraph = GlobalKey();

  void _held(LongPressStartDetails d) {
    final box = _paragraph.currentContext?.findRenderObject();
    TextLink? link;
    if (box is RenderParagraph) {
      final at = box.getPositionForOffset(box.globalToLocal(d.globalPosition)).offset;
      link = _links.where((l) => at >= l.start && at < l.end).firstOrNull;
    }
    MsgHaptics.longPress();
    widget.onHold(link);
  }

  @override
  void didUpdateWidget(LinkText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _links = findLinks(widget.text);
  }

  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final words = context.dependOnInheritedWidgetOfExactType<SearchWords>()?.words ?? '';
    final found = words.isEmpty ? const <Match>[] : RegExp(RegExp.escape(words), caseSensitive: false).allMatches(widget.text).toList();
    final t = context.msg;
    final spans = <InlineSpan>[];
    // [from] to [to] of the text, with what was searched for marked.
    void add(int from, int to, [TextStyle? style, GestureRecognizer? tap]) {
      var at = from;
      void piece(int end, [TextStyle? mark]) {
        if (end <= at) return;
        spans.add(TextSpan(text: widget.text.substring(at, end), style: mark == null ? style : (style ?? const TextStyle()).merge(mark), recognizer: tap));
        at = end;
      }

      for (final m in found) {
        if (m.end <= at || m.start >= to) continue;
        piece(m.start);
        piece(m.end < to ? m.end : to, TextStyle(backgroundColor: t.problemContainer, color: t.onProblemContainer));
      }
      piece(to);
    }

    var at = 0;
    for (final l in _links) {
      final tap = TapGestureRecognizer()..onTap = () => widget.onTap(l);
      _taps.add(tap);
      add(at, l.start);
      add(l.start, l.end, widget.linkStyle, tap);
      at = l.end;
    }
    add(at, widget.text.length);
    final text = Text.rich(key: _paragraph, TextSpan(children: spans), style: widget.style);
    // Only where there is a link: else the bubble's own long press does it.
    // A screen reader holds the bubble; this is only for the finger on a link.
    return _links.isEmpty ? text : GestureDetector(excludeFromSemantics: true, onLongPressStart: _held, child: text);
  }
}

class _Meta extends StatelessWidget {
  const _Meta({super.key, required this.row, required this.layout, required this.actions, required this.scheduled});
  final MessageRow row;
  final BubbleLayout layout;
  final BubbleActions actions;
  final bool scheduled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final style = theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant);
    final time = formatClock(row.timeMs, h24: layout.h24);
    final List<Widget> parts;

    List<Widget> timed([String? state]) => [
      Text(time, style: style),
      if (row.simSlot != null) SimBadge(row.simSlot!),
      if (state != null) Text(state, style: style),
    ];

    List<Widget> failed(AppError e, {bool alarm = true}) => [
      if (alarm) Icon(Icons.error_rounded, size: 14, color: cs.error),
      Text(e.message, style: alarm ? style.copyWith(color: cs.error, fontWeight: FontWeight.w600) : style),
      if (e.button != null) _MetaButton(e.button!, () => actions.errorButton(row, e)),
    ];

    switch (row.state) {
      case MessageState.received:
        parts = timed();
      case MessageState.queued when scheduled:
        parts = [
          Icon(Icons.schedule_rounded, size: 14, color: cs.onSurfaceVariant),
          Text('${shortDay(row.sendAtMs!)}, ${formatClock(row.sendAtMs!, h24: layout.h24)}', style: style),
        ];
      case MessageState.queued when row.sendAtMs != null:
        parts = [
          _Countdown(at: row.sendAtMs!, now: actions.now, style: style),
          _MetaButton('Cancel', () => actions.cancelSend(row)),
        ];
      case MessageState.queued || MessageState.sending:
        parts = [Text('Sending', style: style)];
      case MessageState.sent:
        parts = timed('Sent');
      case MessageState.delivered:
        parts = timed('Delivered');
      case MessageState.notDelivered:
        parts = timed('Not delivered');
      case MessageState.failed:
        parts = failed(errorFor(row.errorId));
      case MessageState.notConfirmed:
        parts = failed(errorFor(row.errorId ?? 'E-35'), alarm: false);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(MsgSpace.xs, MsgSpace.xs, MsgSpace.xs, 0),
      child: Wrap(
        alignment: row.incoming ? WrapAlignment.start : WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: MsgSpace.xs,
        children: parts,
      ),
    );
  }
}

class _MetaButton extends StatelessWidget {
  const _MetaButton(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      textStyle: Theme.of(context).textTheme.bodySmall!.copyWith(fontWeight: FontWeight.w700),
    ),
    child: Text(label),
  );
}

/// "Sending in 4 seconds", once a second.
class _Countdown extends StatefulWidget {
  const _Countdown({required this.at, required this.now, required this.style});
  final int at;
  final DateTime Function() now;
  final TextStyle style;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  late final Timer _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = ((widget.at - widget.now().millisecondsSinceEpoch) / 1000).ceil();
    return Text(
      left > 0 ? 'Sending in ${countWord(left, 'second')}' : 'Sending',
      style: widget.style,
    );
  }
}

/// A picture that is not here yet (board PictureStates).
class _PictureCard extends StatelessWidget {
  const _PictureCard({super.key, required this.row, required this.actions});
  final MessageRow row;
  final BubbleActions actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final size = row.pictureBytes == null ? 'Picture message' : 'Picture message, ${formatBytes(row.pictureBytes!)}';
    final expires = row.expiresMs == null ? null : 'Expires ${shortDay(row.expiresMs!)}';
    final expired = errorFor('E-45');
    final (title, detail, button) = switch (row.picture) {
      PictureState.failed => (errorFor('E-39', [_couldNotDownload]).message, null, 'Retry'),
      PictureState.expired => (expired.message, null, expired.button),
      PictureState.downloading => (size, expires, null),
      _ => (size, expires, 'Download'),
    };
    return Container(
      width: ChatSize.picture,
      margin: const EdgeInsets.only(bottom: MsgSpace.xs),
      padding: const EdgeInsets.fromLTRB(ChatSize.padH, MsgSpace.md, ChatSize.padH, MsgSpace.xs),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(ChatSize.radius)).copyWith(bottomLeft: const Radius.circular(ChatSize.tail)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: MsgSpace.sm,
            children: [
              Icon(Icons.image_outlined, size: 20, color: cs.onSurfaceVariant),
              Expanded(child: Text(title, style: theme.textTheme.labelLarge)),
            ],
          ),
          if (detail != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(detail, style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
            ),
          if (row.picture == PictureState.downloading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: MsgSpace.md),
              child: LinearProgressIndicator(semanticsLabel: 'Downloading'),
            )
          else if (button != null)
            TextButton(
              onPressed: () => row.picture == PictureState.expired ? actions.remove(row) : actions.download(row),
              style: TextButton.styleFrom(minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget), padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
              child: Text(button),
            )
          else
            const SizedBox(height: MsgSpace.sm),
        ],
      ),
    );
  }

  static const _couldNotDownload = "Couldn't download.";
}

class _Picture extends StatefulWidget {
  const _Picture({required this.messageId, required this.part, required this.actions});
  final int messageId;
  final Attachment part;
  final BubbleActions actions;

  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> {
  Future<String?>? _path;
  int _px = 0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final px = (ChatSize.bubble * MediaQuery.devicePixelRatioOf(context)).round();
    if (px != _px) {
      _px = px;
      _path = widget.actions.thumbnail(widget.messageId, widget.part.partId, px);
    }
    final w = widget.part.width, h = widget.part.height;
    // The size is known before the file, so the list does not jump.
    final ratio = w != null && h != null && w > 0 && h > 0 ? (w / h).clamp(0.5, 2.0) : 4 / 3;
    return Semantics(
      image: true,
      label: 'Picture',
      child: SizedBox(
        width: ChatSize.bubble,
        child: AspectRatio(
          aspectRatio: ratio,
          child: FutureBuilder<String?>(
            future: _path,
            builder: (context, snap) {
              final blank = ColoredBox(color: cs.surfaceContainerHighest, child: Icon(Icons.image_outlined, color: cs.onSurfaceVariant));
              final path = snap.data;
              if (path == null) return blank;
              return Image.file(File(path), cacheWidth: px, fit: BoxFit.cover, frameBuilder: fadeInFrom(blank), errorBuilder: (_, _, _) => blank);
            },
          ),
        ),
      ),
    );
  }
}

class _Dashed extends CustomPainter {
  _Dashed(this.color, this.radius);
  final Color color;
  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final path = Path()..addRRect(radius.toRRect((Offset.zero & size).deflate(0.75)));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashed old) => old.color != color || old.radius != radius;
}
