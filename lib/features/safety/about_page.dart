import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/data/apis.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/breakpoints.dart';
import '../../core/utils/locale_font.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_list.dart';
import '../home/profile_sheet.dart' show AppMark;
import '../settings/setting_rows.dart';
import 'page_frame.dart';
import 'safety_providers.dart';

const whatsNewPath = '/about/new';
const privacyPath = '/about/privacy';
const termsPath = '/about/terms';
const changelogAsset = 'CHANGELOG.md';

/// The launcher icon.
class AppIcon extends StatelessWidget {
  const AppIcon({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    // The launcher icon's own colours, the same in every theme (app-icon/icon.md).
    decoration: BoxDecoration(color: const Color(0xFFDCE9FF), borderRadius: BorderRadius.circular(size * 0.27)),
    // The boards show the middle 72 of its 108; the mark is the middle 60.
    child: AppMark(size: size * 60 / 72, color: const Color(0xFF0B3B8C), dot: const Color(0xFF2F7BEE)),
  );
}

/// Board `About`.
class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final version = ref.watch(appInfoProvider).valueOrNull?.version ?? '';
    Widget link(IconData icon, String label, String line, VoidCallback onTap) =>
        RowShell(icon: icon, label: label, line: line, trailing: const Icon(Icons.chevron_right_rounded), onTap: onTap);
    return SafetyFrame(
      title: 'About',
      children: [
        Column(
          spacing: MsgSpace.sm,
          children: [
            const AppIcon(size: 88),
            Text('Messages', style: tt.titleLarge!.copyWith(fontWeight: FontWeight.w700)),
            Text('Version $version', style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
            Text('Every text, in its place', style: serifFont(fontSize: 18, color: cs.onSurface)),
          ],
        ),
        MsgGroup(
          children: [
            link(Icons.campaign_outlined, "What's new", 'Changes in this version', () => context.push(whatsNewPath)),
            link(Icons.shield_outlined, 'Privacy policy', 'What stays on this phone', () => context.push(privacyPath)),
            link(Icons.gavel_rounded, 'Terms of use', 'The rules for using the app', () => context.push(termsPath)),
            link(Icons.code_rounded, 'Licences', 'Open source parts we use', () => context.push(Routes.licences)),
            link(Icons.flag_outlined, 'Report a problem', 'Send a masked report by email', () => context.push(Routes.report)),
            RowShell(
              icon: Icons.apps_rounded,
              label: 'More apps from me',
              line: 'Opens Google Play',
              trailing: const Icon(Icons.open_in_new_rounded),
              onTap: () => ref.read(systemApiProvider).openLink('https://play.google.com/store/apps/developer?id=Gautam+Rajeev+Singh'),
            ),
          ],
        ),
      ],
    );
  }
}

final _docProvider = FutureProvider.family<List<MdItem>, (String, String)>(
  (ref, page) async => parseMarkdown(await rootBundle.loadString(page.$1), title: page.$2),
);

/// A bundled text: what is new, privacy policy, terms, licences. Read from the app, as it has no internet.
class TextPage extends ConsumerWidget {
  const TextPage({super.key, required this.title, required this.asset});
  final String title;
  final String asset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doc = ref.watch(_docProvider((asset, title))).valueOrNull ?? const [];
    final version = ref.watch(appInfoProvider).valueOrNull?.version;
    return Scaffold(
      body: MsgHeaderPage(
        header: MsgAppBar(showBack: true, title: title),
        body: CustomScrollView(
          slivers: [
            MsgHeaderPage.sliverGap(),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                MsgSpace.screenMargin,
                MsgSpace.xs,
                MsgSpace.screenMargin,
                MsgSpace.xxl + systemNavBarInset(context),
              ),
              sliver: MarkdownText(doc, current: version),
            ),
          ],
        ),
      ),
    );
  }
}

/// The little Markdown our texts use, parsed once: two heading levels, paragraphs, bullets,
/// tables and code blocks.
sealed class MdItem {
  const MdItem();
}

/// `# `.
class MdTitle extends MdItem {
  const MdTitle(this.text);
  final String text;
}

/// A paragraph or a bullet. [date] is the quiet line under a title.
class MdText extends MdItem {
  const MdText(this.text, {this.bullet = false, this.date = false});
  final String text;
  final bool bullet;
  final bool date;
}

/// A table row, or a code block, only ever inside a card.
class MdRow extends MdItem {
  const MdRow(this.cells);
  final List<String> cells;
}

class MdCode extends MdItem {
  const MdCode(this.text);
  final String text;
}

/// `## ` and what is under it. A table above the first one has no [title].
class MdCard extends MdItem {
  MdCard(this.title);
  final String? title;
  final blocks = <MdItem>[];

  /// A card that is one long text, such as a licence: it opens on a tap.
  bool get folds => title != null && blocks.length == 1 && blocks.single is MdCode;
}

final _tableRule = RegExp(r'^\|[\s:|-]+$');
final _listStart = RegExp(r'^(\*|-|\d+\.|\([a-z0-9]+\))\s');

/// The licence texts are wrapped for 80 columns: joins those lines again, so they wrap once,
/// at the phone's width. A short line or a list marker keeps its break.
String reflow(List<String> lines) {
  final out = StringBuffer();
  var before = 0;
  for (final raw in lines) {
    final line = raw.trim();
    if (line.isEmpty) {
      if (before > 0) out.write('\n\n');
      before = 0;
      continue;
    }
    if (before > 0) out.write(before < 60 || _listStart.hasMatch(line) ? '\n' : ' ');
    out.write(line);
    before = line.length;
  }
  return out.toString().trim();
}

/// A first heading that only says [title] again is left out.
List<MdItem> parseMarkdown(String text, {String title = ''}) {
  final out = <MdItem>[];
  MdCard? card;
  List<String>? code;
  void add(MdItem item) => card == null ? out.add(item) : card.blocks.add(item);
  for (final line in text.split('\n')) {
    if (line.startsWith('```')) {
      if (code == null) {
        code = [];
      } else {
        add(MdCode(reflow(code)));
        code = null;
      }
    } else if (code != null) {
      code.add(line);
    } else if (line.startsWith('## ')) {
      out.add(card = MdCard(line.substring(3)));
    } else if (line.startsWith('# ')) {
      card = null;
      if (line.substring(2).toLowerCase() != title.toLowerCase()) out.add(MdTitle(line.substring(2)));
    } else if (_tableRule.hasMatch(line)) {
      // The row above was the header.
      (card?.blocks ?? (out.last as MdCard).blocks).removeLast();
    } else if (line.startsWith('|')) {
      final row = MdRow([for (final c in line.split('|')) if (c.trim().isNotEmpty) c.trim()]);
      if (card != null) {
        card.blocks.add(row);
      } else {
        if (out.lastOrNull is! MdCard) out.add(MdCard(null));
        (out.last as MdCard).blocks.add(row);
      }
    } else if (line.startsWith('- ')) {
      add(MdText(line.substring(2), bullet: true));
    } else if (line.trim().isNotEmpty) {
      add(MdText(line, date: card == null && out.lastOrNull is MdTitle));
    }
  }
  return out;
}

/// The parsed text as a lazy list: headings on the page, each section in a card.
class MarkdownText extends StatelessWidget {
  const MarkdownText(this.items, {super.key, this.current});
  final List<MdItem> items;

  /// The title that gets the "This version" pill.
  final String? current;

  double _gap(int i) {
    if (i == 0) return 0;
    return switch ((items[i - 1], items[i])) {
      (_, MdTitle()) => MsgSpace.xxxl,
      (MdTitle(), MdText()) => 2,
      (final MdCard a, final MdCard b) when a.folds && b.folds => MsgSpace.sm,
      (MdText(bullet: true), MdText(bullet: true)) => MsgSpace.sm,
      (MdText(), MdText()) => MsgSpace.md,
      _ => MsgSpace.screenMargin,
    };
  }

  @override
  Widget build(BuildContext context) => SliverList.builder(
    itemCount: items.length,
    itemBuilder: (context, i) {
      final theme = Theme.of(context);
      final item = items[i];
      final child = switch (item) {
        MdTitle(:final text) => Wrap(
          spacing: MsgSpace.md,
          runSpacing: MsgSpace.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(header: true, child: Text(text, style: theme.textTheme.headlineSmall)),
            if (text == current) const MsgPill(label: 'This version', tone: MsgTone.primary),
          ],
        ),
        MdText(date: true, :final text) => Text(
          text,
          style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        final MdText t => _MdLine(t, style: theme.textTheme.bodyLarge!),
        final MdCard c => c.folds ? _MdFold(c) : _MdSection(c),
        // Never outside a card.
        MdRow() || MdCode() => const SizedBox.shrink(),
      };
      final padded = Padding(padding: EdgeInsets.only(top: _gap(i)), child: child);
      return i < 6 ? StaggeredEntrance(index: i, child: padded) : padded;
    },
  );
}

/// Body text in the quiet colour, with `**bold**` and `code` in it.
class _MdLine extends StatelessWidget {
  const _MdLine(this.item, {required this.style});
  final MdText item;
  final TextStyle style;

  static final _mark = RegExp(r'\*\*(.+?)\*\*|`(.+?)`');

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final body = style.copyWith(color: cs.onSurfaceVariant, height: 1.5);
    final bold = TextStyle(color: cs.onSurface, fontWeight: FontWeight.w600, fontVariations: const [FontVariation('wght', 600)]);
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in _mark.allMatches(item.text)) {
      spans.add(TextSpan(text: item.text.substring(at, m.start)));
      spans.add(TextSpan(text: m[1] ?? m[2], style: m[1] != null ? bold : monoFont(color: cs.onSurface)));
      at = m.end;
    }
    spans.add(TextSpan(text: item.text.substring(at)));
    final text = Text.rich(TextSpan(children: spans), style: body);
    if (!item.bullet) return text;
    // The dot sits in the middle of the first line, at any text size.
    final line = MediaQuery.textScalerOf(context).scale(body.fontSize!) * body.height!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: EdgeInsets.only(top: (line - 6) / 2, left: 2, right: MsgSpace.md),
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
        ),
        Expanded(child: text),
      ],
    );
  }
}

/// A heading like the app's section headers, which may run to more lines, and its card.
class _MdSection extends StatelessWidget {
  const _MdSection(this.card);
  final MdCard card;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    var texts = <MdItem>[];
    void flush() {
      if (texts.isEmpty) return;
      final blocks = texts;
      texts = [];
      rows.add(
        Padding(
          padding: const EdgeInsets.all(MsgSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MsgSpace.md,
            children: [
              for (final b in blocks)
                switch (b) {
                  final MdText t => _MdLine(t, style: tt.bodyMedium!),
                  MdCode(:final text) => Text(text, style: tt.bodySmall),
                  _ => const SizedBox.shrink(),
                },
            ],
          ),
        ),
      );
    }

    for (final block in card.blocks) {
      if (block case MdRow(:final cells)) {
        flush();
        rows.add(
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 2,
                children: [
                  Text(cells.first, style: tt.titleSmall),
                  if (cells.length > 1) Text(cells[1], style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                  for (final more in cells.skip(2)) Text(more, style: tt.labelMedium!.copyWith(color: cs.primary)),
                ],
              ),
            ),
          ),
        );
      } else {
        texts.add(block);
      }
    }
    flush();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (card.title case final title?)
          Padding(
            padding: const EdgeInsets.only(bottom: MsgSpace.sectionHeaderGap),
            child: Semantics(
              container: true,
              header: true,
              child: Text(title.toUpperCase(), semanticsLabel: title, style: sectionHeaderStyle(context)),
            ),
          ),
        MsgGroup(children: rows),
      ],
    );
  }
}

/// A licence: its name on the card, the text under it once tapped.
class _MdFold extends StatefulWidget {
  const _MdFold(this.card);
  final MdCard card;

  @override
  State<_MdFold> createState() => _MdFoldState();
}

class _MdFoldState extends State<_MdFold> with AutomaticKeepAliveClientMixin {
  var _open = false;

  /// The long text is only laid out from the first time it is asked for.
  var _built = false;

  @override
  bool get wantKeepAlive => _built;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cs = Theme.of(context).colorScheme;
    // "Apache License 2.0: what it covers".
    final [name, ...rest] = widget.card.title!.split(': ');
    return MsgGroup(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              expanded: _open,
              child: MsgListRow(
                title: name,
                titleLines: 4,
                subtitle: rest.isEmpty ? null : rest.join(': '),
                subtitleLines: 12,
                trailing: ChevronTurn(expanded: _open, openDegrees: 180, color: cs.onSurfaceVariant),
                onTap: () {
                  setState(() {
                    _open = !_open;
                    _built = true;
                  });
                  updateKeepAlive();
                },
              ),
            ),
            ExpandCollapse(
              expanded: _open,
              child: !_built
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(MsgSpace.lg, MsgSpace.xs, MsgSpace.lg, MsgSpace.lg),
                      child: Text((widget.card.blocks.single as MdCode).text, style: Theme.of(context).textTheme.bodySmall),
                    ),
            ),
          ],
        ),
      ],
    );
  }
}
