import 'dart:io';

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/contact_photo.dart';
import '../../core/format/format.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_choice.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/person_avatar.dart';
import '../compose/compose_api.dart';
import 'widgets/chat_tokens.dart';
import 'widgets/links.dart';
import 'widgets/sender_avatar.dart';
import 'widgets/sheets.dart' show chipNames;

/// What a row of Chat details asks for. The chat page carries it out.
enum DetailsChoice { call, contact, search, pin, notifications, sim, move, media, starred, block, delete }

/// Board ChatDetails.
class ChatDetailsPage extends ConsumerStatefulWidget {
  const ChatDetailsPage({required this.info, required this.category, super.key});
  final ChatInfo info;

  /// Of the newest received message. Null: nothing received.
  final Chip? category;

  @override
  ConsumerState<ChatDetailsPage> createState() => _ChatDetailsPageState();
}

class _ChatDetailsPageState extends ConsumerState<ChatDetailsPage> {
  late final _media = _count(starred: false);
  late final _starred = _count(starred: true);

  /// What the row leads to holds, or null when that is more than one read tells.
  Future<int?> _count({required bool starred}) async {
    Future<FoundPage> ask({bool links = false}) => ref.read(threadApiProvider).search(
      SearchQuery(text: '', chatId: widget.info.chatId, unread: false, starred: starred, hasLink: links, hasAttachment: !starred && !links),
      null,
      100,
    );
    try {
      if (starred) {
        final page = await ask();
        return page.total ?? (page.cursor == null ? page.rows.length : null);
      }
      var n = 0;
      for (final links in [false, true]) {
        final page = await ask(links: links);
        if (page.cursor != null) return null;
        for (final tab in MediaTab.values) {
          if ((tab == MediaTab.links) == links) n += page.rows.fold(0, (sum, f) => sum + mediaOf(f.message, tab).length);
        }
      }
      return n;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final info = widget.info;
    final category = widget.category;
    void pick(DetailsChoice c) => Navigator.of(context).pop(c);
    final number = info.kind == SenderKind.number;
    final group = info.kind == SenderKind.group;
    final quiet = theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant);
    Widget row(IconData icon, String title, DetailsChoice c, {String? sub, Widget? trailing}) => MsgListRow(
      leading: MsgIconTile(icon: icon, tone: MsgTone.primary),
      title: title,
      titleLines: 2,
      subtitle: sub,
      subtitleLines: 3,
      trailing: trailing,
      minHeight: 64,
      onTap: () => pick(c),
    );
    Widget counted(Future<int?> count) => FutureBuilder<int?>(
      future: count,
      builder: (context, snap) => Text(snap.data == null ? '' : formatCount(snap.data!), style: quiet.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
    );
    final tiles = [
      if (number) (Icons.call_outlined, 'Call', DetailsChoice.call),
      if (number) (Icons.contacts_outlined, 'Contact', DetailsChoice.contact),
      (Icons.search_rounded, 'Search', DetailsChoice.search),
      (Icons.push_pin_outlined, info.pinned ? 'Unpin' : 'Pin', DetailsChoice.pin),
    ];
    return Scaffold(
      backgroundColor: cs.surface,
      body: MsgHeaderPage(
        // The name under the avatar is the title.
        header: MsgAppBar(showBack: true, title: ''),
        body: ListView(
          padding: EdgeInsets.fromLTRB(MsgSpace.screenMargin, 0, MsgSpace.screenMargin, MsgSpace.xl + MediaQuery.paddingOf(context).bottom),
          children: [
            MsgHeaderPage.gap(),
            Center(child: senderAvatar(title: info.title, kind: info.kind, colorSeed: info.colorSeed, isContact: info.isContact, chip: category, size: 88, photo: contactPhoto(ref, info.photoUri, 88))),
            const SizedBox(height: MsgSpace.sm),
            Semantics(header: true, child: Text(info.title, textAlign: TextAlign.center, style: theme.textTheme.titleLarge!.copyWith(fontSize: 22, fontWeight: FontWeight.w700))),
            if (!group && info.title != info.address) Text(info.address, textAlign: TextAlign.center, style: quiet),
            const SizedBox(height: 20),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: MsgSpace.sm,
                children: [
                  for (final (icon, label, c) in tiles)
                    Expanded(
                      child: MsgCard(
                        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.xs, vertical: 10),
                        onTap: () => pick(c),
                        child: Column(
                          spacing: MsgSpace.xs,
                          children: [
                            Icon(icon, size: 22),
                            FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: theme.textTheme.labelMedium!.copyWith(fontWeight: FontWeight.w600))),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (group) ...[
              const SizedBox(height: 20),
              MsgGroup(
                children: [
                  for (final name in info.members)
                    MsgListRow(leading: PersonAvatar(senderKey: name, name: name, size: ChatSize.avatar), title: name, minHeight: 64),
                ],
              ),
            ],
            const SizedBox(height: 20),
            MsgGroup(
              children: [
                row(Icons.notifications_outlined, 'Notifications', DetailsChoice.notifications, sub: 'Sound, vibration, pop-up'),
                if (info.canReply)
                  row(Icons.sim_card_outlined, 'SIM for this chat', DetailsChoice.sim,
                      sub: 'Always send from one SIM', trailing: Text(info.sim.locked ? 'SIM ${info.sim.slot ?? ''}' : 'Not set', style: quiet)),
                if (!group)
                  row(Icons.category_outlined, 'Category', DetailsChoice.move,
                      sub: info.isContact && category == Chip.personal ? 'Saved contacts go to Personal' : null,
                      trailing: Text(chipNames[category] ?? 'Not set', style: quiet)),
              ],
            ),
            const SizedBox(height: 20),
            MsgGroup(
              children: [
                row(Icons.perm_media_outlined, 'Media and links', DetailsChoice.media, trailing: counted(_media)),
                row(Icons.star_border_rounded, 'Starred', DetailsChoice.starred, trailing: counted(_starred)),
              ],
            ),
            const SizedBox(height: 20),
            MsgGroup(
              children: [
                row(Icons.block_rounded, info.blocked ? 'Unblock' : 'Block', DetailsChoice.block,
                    sub: info.blocked ? null : 'No notifications from ${info.title}', trailing: const MsgChevron()),
                row(Icons.delete_outlined, 'Delete chat', DetailsChoice.delete, sub: 'Goes to the recycle bin', trailing: const MsgChevron()),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum MediaTab { pictures, audio, files, links }

const _monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

typedef MediaItem = ({int messageId, int timeMs, Attachment? part, String? link});

/// What one found message gives a tab.
List<MediaItem> mediaOf(MessageRow m, MediaTab tab) {
  if (tab == MediaTab.links) {
    return [
      for (final l in findLinks(m.text))
        if (l.kind == LinkKind.web) (messageId: m.id, timeMs: m.timeMs, part: null, link: l.value),
    ];
  }
  return [
    for (final a in m.attachments)
      if (a.mime != 'text/plain' && a.mime != 'application/smil')
        if (tab ==
            (a.mime.startsWith('image/') || a.mime.startsWith('video/')
                ? MediaTab.pictures
                : a.mime.startsWith('audio/')
                ? MediaTab.audio
                : MediaTab.files))
          (messageId: m.id, timeMs: m.timeMs, part: a, link: null),
  ];
}

/// Board MediaLinks. Pops the id of the message to show in the chat.
class MediaLinksPage extends ConsumerStatefulWidget {
  const MediaLinksPage({required this.chatId, required this.title, super.key});
  final int chatId;
  final String title;

  @override
  ConsumerState<MediaLinksPage> createState() => _MediaLinksPageState();
}

class _MediaLinksPageState extends ConsumerState<MediaLinksPage> {
  var _tab = MediaTab.pictures;
  final _rows = <MessageRow>[];
  String? _cursor;
  bool _loading = false, _done = false, _failed = false;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    _more();
  }

  void _choose(MediaTab tab) {
    setState(() {
      _tab = tab;
      _rows.clear();
      _cursor = null;
      _done = _loading = _failed = false;
    });
    _more();
  }

  Future<void> _more() async {
    if (_loading || _done) return;
    _loading = true;
    final asked = ++_asked;
    final links = _tab == MediaTab.links;
    try {
      final page = await ref.read(threadApiProvider).search(
        SearchQuery(text: '', chatId: widget.chatId, unread: false, starred: false, hasLink: links, hasAttachment: !links),
        _cursor,
        60,
      );
      if (!mounted || asked != _asked) return;
      setState(() {
        _rows.addAll(page.rows.map((f) => f.message));
        _cursor = page.cursor;
        _done = page.cursor == null;
        _loading = false;
      });
    } catch (_) {
      if (mounted && asked == _asked) setState(() => _failed = _done = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final items = [for (final r in _rows) ...mediaOf(r, _tab)];
    // A page with nothing for this tab: ask for the next one.
    if (items.isEmpty && !_done) _more();
    final months = <String, List<MediaItem>>{};
    for (final i in items) {
      final d = DateTime.fromMillisecondsSinceEpoch(i.timeMs);
      (months['${_monthNames[d.month - 1]} ${d.year}'] ??= []).add(i);
    }
    final px = (120 * MediaQuery.devicePixelRatioOf(context)).round();
    return Scaffold(
      backgroundColor: cs.surface,
      body: MsgHeaderPage(
        header: MsgAppBar(showBack: true, title: 'Media and links', subtitle: widget.title),
        body: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < n.metrics.viewportDimension) _more();
            return false;
          },
          child: CustomScrollView(
            slivers: [
              MsgHeaderPage.sliverGap(),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
                  child: MsgChoice<MediaTab>(
                    options: const [(MediaTab.pictures, 'Pictures'), (MediaTab.audio, 'Audio'), (MediaTab.files, 'Files'), (MediaTab.links, 'Links')],
                    selected: _tab,
                    onChanged: (tab) {
                      if (tab != _tab) _choose(tab);
                    },
                  ),
                ),
              ),
              if (_failed || (items.isEmpty && _done))
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: MsgEmptyState(
                    icon: _failed ? Icons.error_outline_rounded : Icons.perm_media_outlined,
                    title: _failed ? "Couldn't load" : 'Nothing here',
                    description: _failed ? 'Your messages are kept.' : 'What is sent and received shows here.',
                  ),
                ),
              for (final MapEntry(key: month, value: list) in months.entries) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.lg, MsgSpace.screenMargin, MsgSpace.sm),
                    child: Text(month, style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
                  ),
                ),
                if (_tab == MediaTab.pictures)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
                    sliver: SliverGrid.builder(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: MsgSpace.xs, crossAxisSpacing: MsgSpace.xs),
                      itemCount: list.length,
                      itemBuilder: (context, i) => _Thumb(key: ValueKey(list[i].part!.partId), item: list[i], px: px),
                    ),
                  )
                else
                  SliverList.builder(
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final it = list[i];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
                        leading: Icon(switch (_tab) { MediaTab.links => Icons.link_rounded, MediaTab.audio => Icons.mic_none_rounded, _ => Icons.insert_drive_file_outlined }),
                        title: Text(it.link ?? it.part!.name ?? 'File', maxLines: 2, overflow: TextOverflow.ellipsis),
                        onTap: () => Navigator.of(context).pop(it.messageId),
                      );
                    },
                  ),
              ],
              SliverToBoxAdapter(child: SizedBox(height: MsgSpace.xl + MediaQuery.paddingOf(context).bottom)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumb extends ConsumerStatefulWidget {
  const _Thumb({required this.item, required this.px, super.key});
  final MediaItem item;
  final int px;

  @override
  ConsumerState<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends ConsumerState<_Thumb> {
  late final bool _video = widget.item.part!.mime.startsWith('video/');
  late final Future<String?> _path = _video
      ? ref.read(composeApiProvider).videoFrame(widget.item.messageId, widget.item.part!.partId, widget.px)
      : ref.read(threadApiProvider).thumbnail(widget.item.messageId, widget.item.part!.partId, widget.px);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final blank = ColoredBox(color: cs.surfaceContainerHigh, child: Icon(_video ? Icons.videocam_outlined : Icons.image_outlined, color: cs.onSurfaceVariant));
    return Semantics(
      button: true,
      label: _video ? 'Video' : 'Picture',
      child: InkWell(
        onTap: () => Navigator.of(context).pop(widget.item.messageId),
        child: ClipRRect(
          borderRadius: MsgShape.smallR,
          child: FutureBuilder<String?>(
            future: _path,
            builder: (context, snap) => snap.data == null ? blank : Image.file(File(snap.data!), cacheWidth: widget.px, fit: BoxFit.cover, errorBuilder: (_, _, _) => blank),
          ),
        ),
      ),
    );
  }
}
