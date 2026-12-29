import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../rules/rules_data.dart' show rulesProvider;
import '../../app/feature_ui.dart';
import '../../app/routes.dart';
import '../../core/data/events.dart';
import '../../core/motion/motion.dart';
import '../../core/settings/setting_def.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_settings.dart';
import '../../shared/widgets/msg_ink_well.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/timed_snackbar.dart';
import '../safety/safety_providers.dart';
import 'setting_sheets.dart';
import 'settings_model.dart';

/// How faded a row is while another setting turns it off.
const disabledOpacity = 0.45;

/// At the largest font sizes the decorative icons make way for the words.
bool wordsNeedRoom(BuildContext context) => MediaQuery.textScalerOf(context).scale(1) >= 1.5;

/// Writes, and says so when the engine refuses.
Future<void> writeSetting(BuildContext context, WidgetRef ref, String key, Object value) async {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  final ok = await ref.read(settingsProvider.notifier).setSetting(key, value);
  if (!ok && context.mounted) {
    showMsgSnackBar(context, 'That change could not be saved.', isError: true, overlay: overlay);
  }
}

/// One setting, whatever its type. Watches its own key and the one it depends on.
class SettingRow extends ConsumerWidget {
  const SettingRow(this.def, {super.key, this.apply, this.sub});

  final SettingDef def;

  /// Replaces the table's second line (the export page says how many).
  final String? sub;

  /// Replaces the plain write (the theme page reveals the change).
  final void Function(Object value)? apply;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = def.key;
    final value = def.hasValue ? ref.watch(settingProvider(key)) : null;
    var enabled = true;
    if (dependsOn[key] case (final other, final ok)) enabled = ok(ref.watch(settingProvider(other)));

    void write(Object v) => apply != null ? apply!(v) : writeSetting(context, ref, key, v);

    var line = sub ?? def.sub;
    var shown = switch (def.type) {
      SettingType.choice || SettingType.time || SettingType.slider || SettingType.text => def.display(value),
      _ => null,
    };
    if (key == 'appearance.theme') {
      final t = ref.watch(themeSettingsProvider);
      final name = t.dynamicColor ? 'Wallpaper' : themeFamilyName(t.variant);
      shown = '$name, ${switch (t.mode) {
        ThemeMode.system => 'follows the system',
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
      }}';
    }
    if (key == 'home.swipeActions') {
      final cat = ref.watch(catalogProvider);
      final right = ref.watch(settingProvider('home.swipeRight'));
      final left = ref.watch(settingProvider('home.swipeLeft'));
      // The board's words while the two are as they start.
      if (right != cat['home.swipeRight'].defaultValue || left != cat['home.swipeLeft'].defaultValue) {
        line = 'Right: ${cat['home.swipeRight'].display(right)}, left: ${cat['home.swipeLeft'].display(left)}';
      }
    }

    if (key == 'notify.rules') {
      // The board says how many there are first.
      final n = ref.watch(rulesProvider.select((d) => d.valueOrNull?.rules.length ?? 0));
      if (n > 0) line = '$n ${n == 1 ? 'rule' : 'rules'}. $line';
    }

    if (key == 'notify.lockScreen' && value != 'full' && ref.watch(statusProvider.select((s) => s.valueOrNull?.lockScreenShows ?? false))) {
      line = 'Android still shows the whole text. Open Check notifications to fix it.';
    }

    final toggle = def.type == SettingType.toggle;
    final VoidCallback? tap = !enabled
        ? null
        : toggle
        ? () async {
            MsgHaptics.tick();
            if (value != true && key == 'privacy.appLock') {
              final refused = (await ref.read(safetyApiProvider).lockState()).reason;
              if (!context.mounted) return;
              if (refused != null) return showMsgSnackBar(context, refused, isError: true);
            }
            if (value != true && key == 'otp.autoDelete') {
              if (!await confirmForGood(context, ProviderScope.containerOf(context))) return;
            }
            write(value != true);
          }
        : () => _open(context, ref, value, write);

    return RowShell(
      icon: rowIcons[key],
      label: def.label,
      line: line,
      value: shown,
      enabled: enabled,
      onTap: tap,
      trailing: toggle
          // The whole row is the target, so the switch is only as wide as it is drawn.
          ? Switch(
              value: value == true,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: enabled ? (_) => tap!() : null,
            )
          : switch (def.type) {
              // The board's Theme row has no chevron.
              _ when key == 'appearance.theme' => null,
              SettingType.screen || SettingType.order => const Icon(Icons.chevron_right_rounded),
              SettingType.action => Icon(
                key == 'notify.sound' ? Icons.open_in_new_rounded : Icons.chevron_right_rounded,
              ),
              _ => null,
            },
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref, Object? value, void Function(Object) write) async {
    switch (def.type) {
      case SettingType.choice:
        await chooseSetting(context, ref, def, write);
      case SettingType.slider:
        await editSlider(context, def, value as int, write);
      case SettingType.text:
        await editText(context, def, value as String? ?? '', write);
      case SettingType.time:
        final m = value as int? ?? 0;
        final t = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
        );
        if (t != null) write(t.hour * 60 + t.minute);
      case SettingType.order:
        context.push(Routes.settingsPage(builtScreens[def.key]!));
      case SettingType.screen || SettingType.action:
        final act = settingAction(def.key);
        if (act != null) return act(context, ref);
        final path = settingScreen(def.key);
        if (path != null) return context.push<void>(path);
        context.push(Routes.settingsPage(builtScreens[def.key]!));
      case SettingType.toggle:
        break;
    }
  }
}

/// Icon tile, label, line and the chosen value, then a control at the end.
/// Grows with the text.
class RowShell extends StatelessWidget {
  const RowShell({
    super.key,
    this.icon,
    required this.label,
    this.line,
    this.value,
    this.enabled = true,
    this.onTap,
    this.trailing,
  });

  final IconData? icon;
  final String label;
  final String? line;
  final String? value;
  final bool enabled;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.sm),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
        child: Row(
          spacing: MsgSpace.md,
          children: [
            if (icon case final i? when !wordsNeedRoom(context)) MsgIconTile(icon: i, tone: MsgTone.primary),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: tt.titleMedium!.copyWith(color: cs.onSurface)),
                  // Both turn into their new words when the setting behind them changes.
                  MsgReveal(
                    axis: Axis.horizontal,
                    alignment: Alignment.topLeft,
                    child: line == null
                        ? null
                        : Text(key: ValueKey(line), line!, style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                  ),
                  MsgReveal(
                    axis: Axis.horizontal,
                    alignment: Alignment.topLeft,
                    child: value == null
                        ? null
                        : Text(
                            key: ValueKey(value),
                            value!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: tt.bodyMedium!.copyWith(
                              color: cs.primary,
                              fontWeight: FontWeight.w500,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                  ),
                ],
              ),
            ),
            if (trailing case final t?) IconTheme.merge(data: IconThemeData(color: cs.onSurfaceVariant), child: t),
          ],
        ),
      ),
    );
    return MergeSemantics(
      child: Semantics(
        enabled: enabled,
        child: AnimatedOpacity(
          opacity: enabled ? 1 : disabledOpacity,
          duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
          child: onTap == null ? body : MsgInkWell.row(onTap: onTap, child: body),
        ),
      ),
    );
  }
}
