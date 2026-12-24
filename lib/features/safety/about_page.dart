import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/data/apis.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/locale_font.dart';
import '../../shared/widgets/msg_list.dart';
import '../settings/setting_rows.dart';
import 'page_frame.dart';
import 'safety_providers.dart';

const whatsNewPath = '/about/new';
const privacyPath = '/about/privacy';
const termsPath = '/about/terms';

class AppIcon extends StatelessWidget {
  const AppIcon({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.27),
    // The boards show the middle 72 of the launcher icon's 108.
    child: Transform.scale(scale: 1.5, child: Image.asset('assets/legal/icon.png', width: size, height: size, excludeFromSemantics: true)),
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
    Widget away(IconData icon, String label, String line, String url) => RowShell(
      icon: icon,
      label: label,
      line: line,
      trailing: const Icon(Icons.open_in_new_rounded),
      onTap: () => ref.read(systemApiProvider).openLink(url),
    );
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
            link(Icons.campaign_outlined, 'What is new', 'Changes in this version', () => context.push(whatsNewPath)),
            link(Icons.shield_outlined, 'Privacy policy', 'What stays on this phone', () => context.push(privacyPath)),
            link(Icons.gavel_rounded, 'Terms of use', 'The rules for using the app', () => context.push(termsPath)),
            link(Icons.code_rounded, 'Licences', 'Open source parts we use', () => context.push(Routes.licences)),
            link(Icons.flag_outlined, 'Report a problem', 'Send a report by email', () => context.push(Routes.report)),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const MsgSectionHeader(title: 'More from Gautam'),
            MsgGroup(
              children: [
                away(Icons.account_balance_wallet_outlined, 'Kuber', 'Money tracker', 'https://kuber.pages.dev'),
                away(Icons.menu_book_outlined, 'Mull', 'Dictionary', 'https://play.google.com/store/apps/details?id=com.grs.dictionary'),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

const whatsNew = [
  'Sorts chats, bank alerts, codes, deliveries and offers on the phone.',
  'Delivery cards and transactions from your bank texts.',
  'Rules for notifications, and scheduled messages.',
  'Backup, restore, and import from SMS Backup & Restore.',
  'App lock.',
];

class WhatsNewPage extends StatelessWidget {
  const WhatsNewPage({super.key});

  @override
  Widget build(BuildContext context) => SafetyFrame(
    title: 'What is new',
    children: [
      Text('Version 1.0', style: Theme.of(context).textTheme.titleMedium),
      for (final line in whatsNew) Text('•  $line', style: Theme.of(context).textTheme.bodyLarge),
    ],
  );
}

final _textProvider = FutureProvider.family<String, String>((ref, asset) => rootBundle.loadString(asset));

/// A bundled text: privacy policy, terms, licences. Read from the app, as it has no internet.
class TextPage extends ConsumerWidget {
  const TextPage({super.key, required this.title, required this.asset});
  final String title;
  final String asset;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SafetyFrame(
    title: title,
    children: [
      if (ref.watch(_textProvider(asset)).valueOrNull case final text?) StaggeredEntrance(index: 0, child: MarkdownText(text)),
    ],
  );
}

/// The little Markdown our three texts use: headings, lists, tables and code blocks.
class MarkdownText extends StatelessWidget {
  const MarkdownText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final out = <Widget>[];
    var code = false;
    final block = StringBuffer();
    void flush() {
      if (block.isEmpty) return;
      out.add(Text(block.toString().trimRight(), style: tt.bodySmall));
      block.clear();
    }

    for (final line in text.split('\n')) {
      if (line.startsWith('```')) {
        code = !code;
        flush();
      } else if (code) {
        // A long licence is many texts, not one.
        if (line.trim().isEmpty) {
          flush();
        } else {
          block.writeln(line);
        }
      } else if (line.startsWith('## ')) {
        out.add(Semantics(header: true, child: Text(line.substring(3), style: tt.titleMedium)));
      } else if (line.startsWith('# ') || line.trim().isEmpty || line.startsWith('|--') || line.startsWith('|---')) {
        continue;
      } else {
        var plain = line.replaceAll('`', '');
        if (plain.startsWith('|')) plain = plain.split('|').map((c) => c.trim()).where((c) => c.isNotEmpty).join(' · ');
        if (plain.startsWith('- ')) plain = '•  ${plain.substring(2)}';
        out.add(Text(plain, style: tt.bodyMedium));
      }
    }
    flush();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final w in out) Padding(padding: const EdgeInsets.only(bottom: MsgSpace.sm), child: w)],
    );
  }
}
