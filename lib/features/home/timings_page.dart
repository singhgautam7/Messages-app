import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/msg_app_bar.dart';

/// Hidden: the milliseconds the owner reads out at the speed gate. Numbers only.
class TimingsPage extends ConsumerStatefulWidget {
  const TimingsPage({super.key});

  @override
  ConsumerState<TimingsPage> createState() => _TimingsPageState();
}

class _TimingsPageState extends ConsumerState<TimingsPage> {
  late final Future<List<Timing>> _timings = ref.read(systemApiProvider).timings();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final big = text.headlineMedium!.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    Widget figure(String label, int v) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text(label, style: text.bodySmall), Text('$v', style: big)],
    );
    return Scaffold(
      body: MsgHeaderPage(
        header: const MsgAppBar(title: 'Timings', showBack: true),
        body: FutureBuilder<List<Timing>>(
          future: _timings,
          builder: (context, snap) => ListView(
            padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
            children: [
              MsgHeaderPage.gap(),
              if (snap.data?.isEmpty ?? false) const Text('Nothing measured yet.'),
              for (final t in snap.data ?? const <Timing>[])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: MsgSpace.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.name, style: text.titleMedium),
                      Wrap(
                        spacing: MsgSpace.xxl,
                        children: [
                          figure('Last ms', t.lastMs),
                          figure('Median ms', t.medianMs),
                          figure('Count', t.count),
                        ],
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
