import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app.dart' show wallpaperSeedProvider;
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart' hide FileKind;
import '../../core/theme/theme_families.dart';
import '../../core/theme/theme_settings.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/download_bar.dart';
import '../../shared/widgets/file_type_tile.dart';
import '../../shared/widgets/settings_anchor.dart';
import '../../shared/widgets/settings_section.dart';
import '../../shared/widgets/msg_button_group.dart';
import '../../shared/widgets/msg_ink_well.dart';
import '../../shared/widgets/msg_list.dart';
import '../../core/theme/msg_tokens.dart' show FileKind;
import 'setting_actions.dart';
import 'setting_rows.dart';
import 'settings_pages.dart';

/// Appearance, Theme: Kuber's theme screen (D3, D4) with Msg's families and no
/// locks. Every change reveals from where the finger went down.
class ThemePage extends ConsumerStatefulWidget {
  const ThemePage({super.key, this.highlight});
  final String? highlight;

  @override
  ConsumerState<ThemePage> createState() => _ThemePageState();
}

class _ThemePageState extends ConsumerState<ThemePage> {
  var _down = Offset.zero;

  void _change(Future<void> Function() apply) => ThemeRipple.of(context).run(_down, apply);

  Future<void> _write(String key, Object value) => writeSetting(context, ref, key, value);

  void _wallpaper(bool on) {
    MsgHaptics.tick();
    _change(() => _write('ui.dynamicColor', on));
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(themeSettingsProvider);
    final cat = ref.watch(catalogProvider);
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final seed = ref.watch(wallpaperSeedProvider).valueOrNull;
    final dynamicOn = theme.dynamicColor && seed != null;

    Widget row(String key) => SettingsAnchor(key, child: SettingRow(cat[key], apply: (v) => _change(() => _write(key, v))));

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
              await _write('ui.accent', MsgFamily.of(v).id);
            });
          },
        ),
    ];

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _down = e.position,
      child: SettingsFrame(
        title: 'Theme',
        parent: 'Appearance',
        highlight: widget.highlight,
        children: [
          SettingsAnchor(
            'ui.theme',
            child: MsgButtonGroup<ThemeMode>(
              options: const [
                MsgButtonOption(value: ThemeMode.light, label: 'Light', icon: Icons.light_mode_rounded),
                MsgButtonOption(value: ThemeMode.dark, label: 'Dark', icon: Icons.dark_mode_rounded),
                MsgButtonOption(value: ThemeMode.system, label: 'System', icon: Icons.brightness_auto_rounded),
              ],
              selected: theme.mode,
              showCheck: false,
              height: MsgSpace.tapTarget,
              onChanged: (m) => _change(() => _write('ui.theme', m.name)),
            ),
          ),
          const SizedBox(height: MsgSpace.lg),
          SettingsBlock(
            title: 'Colour',
            children: [
              // First, as it decides whether the accents below matter.
              SettingsAnchor(
                'ui.dynamicColor',
                child: RowShell(
                  label: cat['ui.dynamicColor'].label,
                  line: cat['ui.dynamicColor'].sub,
                  // Below Android 12 there is no wallpaper colour to use.
                  enabled: seed != null,
                  leading: seed == null
                      ? Icon(Icons.wallpaper_rounded, color: cs.onSurfaceVariant)
                      : _WallpaperDots(AppTheme.schemeOf(theme.variant, brightness, seed: seed)),
                  onTap: seed == null ? null : () => _wallpaper(!dynamicOn),
                  trailing: Switch(value: dynamicOn, onChanged: seed == null ? null : _wallpaper),
                ),
              ),
              row('ui.expressive'),
              row('ui.black'),
            ],
          ),
          SettingsAnchor(
            'ui.accent',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MsgSectionHeader(title: 'Accent'),
                for (var i = 0; i < families.length; i += 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: MsgSpace.cardGap),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: MsgSpace.cardGap,
                        children: [
                          Expanded(child: families[i]),
                          Expanded(child: i + 1 < families.length ? families[i + 1] : const SizedBox.shrink()),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const MsgSectionHeader(title: 'Preview'),
          MsgGroup(
            children: [
              Padding(
                padding: const EdgeInsets.all(MsgSpace.lg),
                child: Row(
                  spacing: MsgSpace.md,
                  children: [
                    const FileTypeTile(kind: FileKind.programs),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ubuntu-24.04.2-desktop-amd64.iso',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const DownloadBar(mode: DownloadBarMode.down, value: 0.63),
                          Text(
                            '8.4 MB/s, 4 min left',
                            style: Theme.of(context).textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(MsgSpace.md),
                child: Row(
                  spacing: MsgSpace.sm,
                  children: [
                    for (final (label, type) in const [
                      ('Primary', AppButtonType.primary),
                      ('Tonal', AppButtonType.normal),
                      ('Outline', AppButtonType.outline),
                    ])
                      Expanded(
                        child: AppButton(
                          label: label,
                          type: type,
                          height: MsgSpace.tapTarget,
                          horizontalPadding: MsgSpace.sm,
                          onPressed: () {},
                        ),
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

/// The two colours the wallpaper gives, as Kuber shows them.
class _WallpaperDots extends StatelessWidget {
  const _WallpaperDots(this.scheme);
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: MsgSpace.xs,
    children: [
      for (final c in [scheme.primary, scheme.primaryContainer])
        Container(
          width: MsgSpace.xl,
          height: MsgSpace.xl,
          decoration: BoxDecoration(
            color: c,
            shape: BoxShape.circle,
            border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          ),
        ),
    ],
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
                  for (final c in [scheme.primary, scheme.primaryContainer, scheme.surfaceContainerHigh])
                    Container(
                      width: MsgSpace.xxl,
                      height: MsgSpace.xxl,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(color: cs.outlineVariant),
                      ),
                    ),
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
