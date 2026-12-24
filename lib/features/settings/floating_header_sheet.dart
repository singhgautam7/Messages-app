import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/settings/setting_def.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_ink_well.dart';
import '../../shared/widgets/msg_list.dart';
import 'setting_rows.dart';

/// Floating header, as Kuber's sheet: a switch, and a card for each choice with a small page that
/// scrolls by itself under the real header. A choice applies at once and the sheet stays open.
class FloatingHeaderSheet extends StatefulWidget {
  const FloatingHeaderSheet({super.key, required this.def, required this.now, required this.write});
  final SettingDef def;
  final String now;
  final void Function(Object) write;

  @override
  State<FloatingHeaderSheet> createState() => _FloatingHeaderSheetState();
}

class _FloatingHeaderSheetState extends State<FloatingHeaderSheet> with SingleTickerProviderStateMixin {
  static const _off = 'off';
  late final _loop = AnimationController(vsync: this, duration: _length);

  /// What the switch turns back on.
  late String _last = widget.now == _off ? widget.def.defaultValue as String : widget.now;
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void didUpdateWidget(FloatingHeaderSheet old) {
    super.didUpdateWidget(old);
    if (widget.now != _off) _last = widget.now;
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  void _choose(String v) {
    MsgHaptics.tick();
    widget.write(v);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.now != _off;
    void flip() => _choose(on ? _off : _last);
    return MsgBottomSheet(
      title: widget.def.label,
      description: widget.def.sub,
      showClose: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.sm,
        children: [
          MsgGroup(
            children: [
              RowShell(
                label: widget.def.label,
                line: on ? 'On' : 'Off. The header scrolls away with the page',
                onTap: flip,
                trailing: Switch(
                  value: on,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (_) => flip(),
                ),
              ),
            ],
          ),
          const SizedBox(height: MsgSpace.xs),
          const MsgSectionHeader(title: 'Show the pill', padding: EdgeInsets.zero),
          for (final o in widget.def.options)
            if (o.value != _off)
              _OptionCard(
                label: o.label,
                selected: o.value == widget.now,
                enabled: on,
                onTap: () => _choose(o.value as String),
                preview: _MiniPage(
                  mode: on ? FloatingHeaderMode.values.byName(o.value as String) : FloatingHeaderMode.off,
                  loop: _loop,
                  still: _still,
                ),
              ),
        ],
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
    required this.preview,
  });
  final String label;
  final bool selected, enabled;
  final VoidCallback onTap;
  final Widget preview;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      enabled: enabled,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      label: '$label, preview of the header',
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        opacity: enabled ? 1 : 0.38,
        duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
        child: MsgInkWell(
          material: true,
          borderRadius: MsgShape.cardR,
          onTap: enabled ? onTap : null,
          child: Ink(
            padding: const EdgeInsets.all(MsgSpace.md),
            decoration: BoxDecoration(
              color: selected ? cs.secondaryContainer : cs.surfaceContainer,
              borderRadius: MsgShape.cardR,
              border: Border.all(color: selected ? cs.primary : cs.outlineVariant, width: selected ? 2 : 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: MsgSpace.md,
              children: [
                Row(
                  spacing: MsgSpace.md,
                  children: [
                    Icon(
                      selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                      color: selected ? cs.primary : cs.outline,
                    ),
                    Expanded(
                      child: Text(
                        label,
                        style: tt.titleMedium!.copyWith(color: selected ? cs.onSecondaryContainer : cs.onSurface),
                      ),
                    ),
                  ],
                ),
                preview,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Where the small pages are scrolled to: (at ms, dp).
const _script = <(int, double)>[(500, 0), (1600, 300), (2500, 300), (2950, 220), (3850, 220), (4850, 0), (5550, 0)];
const _length = Duration(milliseconds: 5550);

double _offsetAt(double t) {
  final ms = t * _length.inMilliseconds;
  var (t0, y0) = (0, 0.0);
  for (final (t1, y1) in _script) {
    if (ms <= t1) return y0 + (y1 - y0) * Curves.easeInOutCubic.transform((ms - t0) / (t1 - t0));
    (t0, y0) = (t1, y1);
  }
  return 0;
}

/// The top of a page 360 wide with the real header, drawn as wide as the card. A picture: it takes no
/// touches, is not read out and does not grow with the font.
class _MiniPage extends StatefulWidget {
  const _MiniPage({required this.mode, required this.loop, required this.still});
  final FloatingHeaderMode mode;
  final Animation<double> loop;
  final bool still;

  @override
  State<_MiniPage> createState() => _MiniPageState();
}

class _MiniPageState extends State<_MiniPage> {
  static const _page = Size(360, 553);
  static const _shown = 86.0;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    widget.loop.addListener(_tick);
    if (widget.still) _settle();
  }

  @override
  void didUpdateWidget(_MiniPage old) {
    super.didUpdateWidget(old);
    if (widget.still && !old.still) _settle();
  }

  /// Remove animations: scrolled down once, and still.
  void _settle() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && widget.still && _scroll.hasClients) _scroll.jumpTo(300);
  });

  void _tick() {
    if (!widget.still && _scroll.hasClients) _scroll.jumpTo(_offsetAt(widget.loop.value));
  }

  @override
  void dispose() {
    widget.loop.removeListener(_tick);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const top = EdgeInsets.only(top: MsgSpace.lg);
    return ExcludeSemantics(
      child: ExcludeFocus(
        child: IgnorePointer(
          child: Container(
            foregroundDecoration: BoxDecoration(
              borderRadius: MsgShape.mediumR,
              border: Border.all(color: cs.outlineVariant),
            ),
            child: ClipRRect(
              borderRadius: MsgShape.mediumR,
              child: AspectRatio(
                aspectRatio: _page.width / _shown,
                child: FittedBox(
                  fit: BoxFit.fitWidth,
                  alignment: Alignment.topCenter,
                  child: SizedBox.fromSize(
                    size: _page,
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        size: _page,
                        padding: top,
                        viewPadding: top,
                        viewInsets: EdgeInsets.zero,
                        textScaler: TextScaler.noScaling,
                      ),
                      child: Material(
                        color: cs.surface,
                        child: MsgHeaderPage(
                          mode: widget.mode,
                          header: MsgAppBar(
                            title: 'Messages',
                            actions: [
                              AppIconButton(icon: Icons.search_rounded, semanticLabel: 'Search', onPressed: () {}),
                              AppIconButton(icon: Icons.more_vert_rounded, semanticLabel: 'More', onPressed: () {}),
                            ],
                          ),
                          body: ListView(
                            controller: _scroll,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [MsgHeaderPage.gap(), for (var i = 0; i < 12; i++) _row(context, i)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A chat, in the avatars' own colours.
  Widget _row(BuildContext context, int i) {
    final cs = Theme.of(context).colorScheme;
    final tone = [cs.primaryContainer, cs.tertiaryContainer, cs.secondaryContainer, context.msg.moneyInContainer][i % 4];
    Widget bar(double share, Color c) => FractionallySizedBox(
      widthFactor: share,
      child: Container(height: MsgSpace.sm, decoration: BoxDecoration(color: c, borderRadius: MsgShape.fullR)),
    );
    return SizedBox(
      height: MsgSpace.listItem2,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
        child: Row(
          spacing: MsgSpace.lg,
          children: [
            CircleAvatar(radius: 22, backgroundColor: tone),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: MsgSpace.md,
                children: [
                  bar((36 + (i * 17) % 28) / 100, cs.onSurface.withValues(alpha: 0.7)),
                  bar((60 + (i * 37) % 36) / 100, cs.outline.withValues(alpha: 0.6)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
