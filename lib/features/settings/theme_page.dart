import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app.dart' show wallpaperSeedProvider;
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_families.dart';
import '../../core/theme/theme_settings.dart';
import '../../shared/widgets/msg_choice.dart';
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
    // What the page shows now: the chosen mode, or the phone's.
    final brightness = Theme.of(context).brightness;
    final seed = ref.watch(wallpaperSeedProvider).valueOrNull;
    final dynamicOn = theme.dynamicColor && seed != null;

    Widget optionRow(String key, IconData icon, {required bool value, required ValueChanged<bool>? onChanged}) => SettingsAnchor(
      key,
      child: RowShell(
        icon: icon,
        label: cat[key].label,
        line: cat[key].sub,
        enabled: onChanged != null,
        onTap: onChanged == null ? null : () => onChanged(!value),
        trailing: Switch(value: value, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap, onChanged: onChanged),
      ),
    );

    ValueChanged<bool> flip(String key) => (v) {
      MsgHaptics.tick();
      _change(() => _write(key, v));
    };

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
            child: MsgChoice<ThemeMode>(
              options: [
                for (final m in const [ThemeMode.system, ThemeMode.light, ThemeMode.dark]) (m, cat['ui.theme'].display(m.name)),
              ],
              selected: theme.mode,
              onChanged: (m) => _change(() => _write('ui.theme', m.name)),
            ),
          ),
          const SizedBox(height: MsgSpace.lg),
          MsgGroup(
            children: [
              optionRow(
                'ui.black',
                Icons.dark_mode_outlined,
                value: theme.pureBlack && theme.mode != ThemeMode.light,
                onChanged: theme.mode == ThemeMode.light ? null : flip('ui.black'),
              ),
              optionRow('ui.expressive', Icons.palette_outlined, value: theme.expressive, onChanged: flip('ui.expressive')),
              // Below Android 12 there is no wallpaper colour to use.
              optionRow(
                'ui.dynamicColor',
                Icons.wallpaper_rounded,
                value: dynamicOn,
                onChanged: seed == null ? null : flip('ui.dynamicColor'),
              ),
            ],
          ),
          const SizedBox(height: MsgSpace.screenMargin),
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
        ],
      ),
    );
  }
}

class _ThemeDot extends StatelessWidget {
  const _ThemeDot(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: MsgSpace.xl + MsgSpace.xs,
    height: MsgSpace.xl + MsgSpace.xs,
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
          // With the border, the board's 14: "Kuber Signature" stays on one line.
          padding: const EdgeInsets.all(MsgSpace.md),
          decoration: BoxDecoration(
            color: cs.surfaceContainer,
            borderRadius: MsgShape.cardR,
            border: Border.all(color: selected ? cs.primary : cs.outlineVariant, width: selected ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: MsgSpace.sm - 2,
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
