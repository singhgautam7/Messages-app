import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/motion/motion.dart';
import '../core/settings/settings_store.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/theme_settings.dart';
import '../features/safety/lock_gate.dart';
import '../shared/widgets/msg_app_bar.dart';
import 'router.dart';

/// The Floating header choice, right from the first frame.
final floatingHeaderProvider = Provider<FloatingHeaderMode>(
  (ref) => FloatingHeaderMode.values.asNameMap()[ref.watch(settingProvider('ui.floatingHeader'))] ??
      FloatingHeaderMode.always,
);

/// The Material You seed Android derives from the wallpaper (Android 12+).
/// Only the seed is taken; every role is derived like a bundled family's.
/// Null below Android 12.
final wallpaperSeedProvider = FutureProvider<Color?>((ref) async {
  try {
    // ignore: deprecated_member_use
    final palette = await DynamicColorPlugin.getCorePalette();
    return palette == null ? null : Color(palette.primary.get(40));
  } catch (_) {
    return null;
  }
});

class MsgApp extends ConsumerStatefulWidget {
  const MsgApp({super.key});

  @override
  ConsumerState<MsgApp> createState() => _MsgAppState();
}

class _MsgAppState extends ConsumerState<MsgApp> {
  // Stable light and dark ThemeData, rebuilt only when a theme value changes,
  // so a tab switch never rebuilds them.
  ThemeSettings? _cachedSettings;
  Color? _cachedSeed;
  ThemeData? _light;
  ThemeData? _dark;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(themeSettingsProvider);
    final seed = settings.dynamicColor
        ? ref.watch(wallpaperSeedProvider).valueOrNull
        : null;
    if (_light == null ||
        _cachedSettings?.familyId != settings.familyId ||
        _cachedSettings?.expressive != settings.expressive ||
        _cachedSettings?.pureBlack != settings.pureBlack ||
        _cachedSeed != seed) {
      _cachedSettings = settings;
      _cachedSeed = seed;
      _light = AppTheme.light(settings.variant, seed, settings.expressive);
      _dark = AppTheme.dark(
          settings.variant, settings.pureBlack, seed, settings.expressive);
    }
    final floating = ref.watch(floatingHeaderProvider);
    MsgHaptics.enabled = ref.watch(settingProvider('ui.haptics')) == true;
    return MaterialApp.router(
      title: 'Messages',
      debugShowCheckedModeBanner: false,
      theme: _light,
      darkTheme: _dark,
      themeMode: settings.mode,
      // The theme-change ripple reveals the new theme; no cross-fade under it.
      themeAnimationDuration: Duration.zero,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) {
        final systemOff = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
        final level = ref.watch(motionLevelProvider);
        return MotionScope(
          level: systemOff ? MotionLevel.off : level,
          systemOff: systemOff,
          child: HeaderSettings(
            mode: floating,
            child: ThemeRipple(
              // Haptics stay quiet while any list scrolls or flings.
              child: NotificationListener<ScrollNotification>(
                onNotification: _trackScrollForHaptics,
                // Edge-to-edge: only the icon brightness is set; the bars are
                // transparent in edge-to-edge mode.
                child: _SystemBars(child: LockGate(child: child!)),
              ),
            ),
          ),
        );
      },
    );
  }

  static bool _trackScrollForHaptics(ScrollNotification n) {
    if (n is ScrollStartNotification || n is ScrollUpdateNotification) {
      MsgHaptics.scrolling = true;
    } else if (n is ScrollEndNotification) {
      MsgHaptics.scrolling = false;
    }
    return false;
  }
}

/// Edge-to-edge: only the icon brightness is set; the bars are transparent. The
/// strip behind the status bar takes the theme's surface.
class _SystemBars extends StatelessWidget {
  const _SystemBars({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        // Android 15 and up draw both bars clear. Before that Flutter tints the top one and leaves the bottom one black.
        statusBarColor: scheme.surface.withValues(alpha: 0),
        systemNavigationBarColor: scheme.surface,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      ),
      child: ColoredBox(
        color: scheme.surface,
        child: SafeArea(bottom: false, left: false, right: false, child: child),
      ),
    );
  }
}
