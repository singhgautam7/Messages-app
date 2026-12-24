import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app.dart' show wallpaperSeedProvider;
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_families.dart';
import '../../core/theme/theme_settings.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_button_group.dart';
import '../../shared/widgets/msg_ink_well.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/settings_anchor.dart';
import 'setting_rows.dart';
import 'settings_model.dart';
import 'settings_pages.dart';

/// Appearance, Theme: Kuber's `theme_screen.dart` with Messages' families, the
/// board's words and no locks. Every change reveals from where the finger went down.
class ThemePage extends ConsumerStatefulWidget {
  const ThemePage({super.key, this.highlight});
  final String? highlight;

  @override
  ConsumerState<ThemePage> createState() => _ThemePageState();
}

class _ThemePageState extends ConsumerState<ThemePage> {
  var _down = Offset.zero;

  void _change(FutureOr<void> Function() apply) => ThemeRipple.of(context).run(_down, apply);

  Future<void> _write(String key, Object value) => writeSetting(context, ref, key, value);

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(themeSettingsProvider);
    final cat = ref.watch(catalogProvider);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    // What the page shows now: the chosen mode, or the phone's.
    final brightness = Theme.of(context).brightness;
    final seed = ref.watch(wallpaperSeedProvider).valueOrNull;
    final dynamicOn = theme.dynamicColor && seed != null;

    Widget optionRow(
      String key, {
      required Widget leading,
      required bool value,
      required ValueChanged<bool>? onChanged,
      bool highlighted = false,
    }) {
      final d = cat[key];
      return SettingsAnchor(
        key,
        child: MergeSemantics(
          child: Container(
            constraints: const BoxConstraints(minHeight: MsgSpace.listItem2),
            padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.md),
            decoration: BoxDecoration(
              color: cs.surfaceContainer,
              borderRadius: MsgShape.largeR,
              border: Border.all(color: highlighted ? cs.primary : cs.outlineVariant, width: highlighted ? 2 : 1),
            ),
            child: AnimatedOpacity(
              opacity: onChanged == null ? disabledOpacity : 1,
              duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
              child: Row(
                spacing: MsgSpace.md,
                children: [
                  if (!wordsNeedRoom(context)) leading,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.label, style: tt.titleMedium!.copyWith(color: cs.onSurface)),
                        Text(d.sub!, style: tt.bodySmall!.copyWith(color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  Switch(value: value, onChanged: onChanged),
                ],
              ),
            ),
          ),
        ),
      );
    }

    ValueChanged<bool> flip(String key) => (v) {
      MsgHaptics.tick();
      _change(() => _write(key, v));
    };

    Widget box(Widget? child, [Color? color]) => Container(
      width: MsgSpace.xxl,
      height: MsgSpace.xxl,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: color, borderRadius: MsgShape.smallR),
      foregroundDecoration: BoxDecoration(
        borderRadius: MsgShape.smallR,
        border: Border.all(color: cs.outlineVariant),
      ),
      child: child,
    );

    final families = [
      for (final v in kSelectableVariants)
        _FamilyCard(
          name: themeFamilyName(v),
          blurb: themeFamilyBlurb(v),
          // Each card previews its theme under the current switches.
          scheme: AppTheme.schemeOf(v, brightness, expressive: theme.expressive, pureBlack: theme.pureBlack),
          selected: !dynamicOn && v == theme.variant,
          onTap: () {
            MsgHaptics.tick();
            _change(() async {
              await _write('ui.dynamicColor', false);
              await _write('ui.family', themeFamilyId(v));
            });
          },
        ),
    ];

    final wallpaper = seed == null ? null : AppTheme.schemeOf(theme.variant, brightness, seed: seed);
    const gap = SizedBox(height: MsgSpace.md);

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _down = e.position,
      child: SettingsFrame(
        title: 'Theme',
        parent: themePage.split(' › ').first,
        highlight: widget.highlight,
        children: [
          SettingsAnchor(
            'ui.theme',
            child: MsgButtonGroup<ThemeMode>(
              options: [
                for (final m in const [ThemeMode.light, ThemeMode.dark, ThemeMode.system])
                  MsgButtonOption(value: m, label: cat['ui.theme'].display(m.name)),
              ],
              selected: theme.mode,
              showCheck: false,
              height: MsgSpace.tapTarget,
              onChanged: (m) => _change(() => _write('ui.theme', m.name)),
            ),
          ),
          gap,
          optionRow(
            'ui.expressive',
            leading: box(
              Row(
                children: [
                  for (final on in [true, false])
                    Expanded(
                      child: ColoredBox(
                        color: AppTheme.schemeOf(
                          theme.variant,
                          brightness,
                          expressive: on,
                          seed: dynamicOn ? seed : null,
                        ).surfaceContainerHigh,
                        child: const SizedBox.expand(),
                      ),
                    ),
                ],
              ),
            ),
            value: theme.expressive,
            onChanged: flip('ui.expressive'),
          ),
          gap,
          optionRow(
            'ui.black',
            leading: box(null, Colors.black),
            value: theme.pureBlack && theme.mode != ThemeMode.light,
            onChanged: theme.mode == ThemeMode.light ? null : flip('ui.black'),
          ),
          const SizedBox(height: MsgSpace.lg),
          SettingsAnchor(
            'ui.family',
            child: Column(
              spacing: MsgSpace.md,
              children: [
                for (var i = 0; i < families.length; i += 2)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: MsgSpace.md,
                      children: [
                        Expanded(child: families[i]),
                        Expanded(child: i + 1 < families.length ? families[i + 1] : const SizedBox.shrink()),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: MsgSpace.lg),
          // Below Android 12 there is no wallpaper colour to use.
          optionRow(
            'ui.dynamicColor',
            highlighted: dynamicOn,
            leading: wallpaper == null
                ? Icon(Icons.wallpaper_rounded, color: cs.onSurfaceVariant)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: MsgSpace.xs,
                    children: [
                      _ThemeDot(wallpaper.primary, size: MsgSpace.xl),
                      _ThemeDot(wallpaper.primaryContainer, size: MsgSpace.xl),
                    ],
                  ),
            value: dynamicOn,
            onChanged: seed == null ? null : flip('ui.dynamicColor'),
          ),
          const SizedBox(height: MsgSpace.sectionGap),
          const MsgSectionHeader(title: 'Preview'),
          MsgGroup(
            children: [
              Padding(
                padding: const EdgeInsets.all(MsgSpace.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: MsgSpace.sm,
                  children: [
                    Text('VM-NORTHW-S', style: tt.labelMedium!.copyWith(color: cs.onSurfaceVariant)),
                    Text(
                      '482913 is your code',
                      style: tt.headlineSmall!.copyWith(
                        color: cs.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text('Every message, sorted on this phone.', style: tt.bodyMedium!.copyWith(color: cs.onSurface)),
                    Wrap(
                      spacing: MsgSpace.sm,
                      runSpacing: MsgSpace.sm,
                      children: [
                        AppButton(label: 'Primary', type: AppButtonType.primary, height: MsgSpace.tapTarget, onPressed: () {}),
                        AppButton(label: 'Outlined', type: AppButtonType.outline, height: MsgSpace.tapTarget, onPressed: () {}),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ThemeDot extends StatelessWidget {
  const _ThemeDot(this.color, {this.size = MsgSpace.xxl});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
  );
}

/// Three swatches, the name and the blurb. Selected: a 2 dp primary border.
class _FamilyCard extends StatelessWidget {
  const _FamilyCard({
    required this.name,
    required this.blurb,
    required this.scheme,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final String blurb;
  final ColorScheme scheme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '$name theme',
      child: MsgInkWell(
        material: true,
        onTap: onTap,
        borderRadius: MsgShape.cardR,
        child: Ink(
          padding: const EdgeInsets.all(MsgSpace.lg),
          decoration: BoxDecoration(
            color: cs.surfaceContainer,
            borderRadius: MsgShape.cardR,
            border: Border.all(color: selected ? cs.primary : cs.outlineVariant, width: selected ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: MsgSpace.sm,
                children: [
                  _ThemeDot(scheme.primary),
                  _ThemeDot(scheme.primaryContainer),
                  _ThemeDot(scheme.surfaceContainerHigh),
                ],
              ),
              const SizedBox(height: MsgSpace.md),
              Text(name, style: tt.titleMedium!.copyWith(color: cs.onSurface)),
              Text(blurb, style: tt.bodySmall!.copyWith(color: cs.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}
