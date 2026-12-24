import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import 'lock_screen.dart';
import 'safety_providers.dart';

/// Kept beside the screen settings, so the first frame of a cold start knows to stay covered.
const lockPref = 'safety.appLock';

/// The app lock over every screen. Kotlin decides when it is locked and shows Android's prompt; this hides
/// what is behind until the prompt is passed. Without app lock it asks nothing and costs nothing.
class LockGate extends ConsumerStatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate> with WidgetsBindingObserver {
  late bool _on = ref.read(prefsProvider).getBool(lockPref) ?? false;

  /// Covered until Kotlin has said otherwise.
  late bool _locked = _on;

  /// The prompt is shown by itself once each time the app comes to the front.
  bool _prompted = false;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_on) unawaited(_read());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_on) return;
    // Android 10's screen lock is a screen of its own, which also hides us.
    if (state == AppLifecycleState.hidden && !_asking) _prompted = false;
    if (state == AppLifecycleState.resumed) unawaited(_read());
  }

  Future<void> _set(bool on) async {
    _on = on;
    await ref.read(prefsProvider).setBool(lockPref, on);
  }

  Future<void> _read() async {
    final api = ref.read(safetyApiProvider);
    final lock = await api.lockState();
    if (!mounted) return;
    if (!lock.enabled) await _set(false);
    setState(() => _locked = lock.enabled && lock.locked);
    // Only now can Android's cover go: what is drawn next is right.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(api.coverDone()));
    if (_locked && !_prompted) await _unlock();
  }

  Future<void> _unlock() async {
    _prompted = true;
    _asking = true;
    final passed = await ref.read(safetyApiProvider).unlock();
    _asking = false;
    if (passed && mounted) setState(() => _locked = false);
  }

  /// Turning it on asks once. Not passed: it stays off.
  Future<void> _changed(bool on) async {
    final api = ref.read(safetyApiProvider);
    if (!on) {
      await api.lockOff();
      await _set(false);
      if (mounted) setState(() => _locked = false);
    } else if (await api.confirmLock()) {
      await _set(true);
    } else {
      await ref.read(settingsProvider.notifier).setSetting('privacy.appLock', false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(settingProvider('privacy.appLock'), (before, now) {
      if (before != null && before != now) unawaited(_changed(now == true));
    });
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: _locked,
          child: ExcludeSemantics(excluding: _locked, child: widget.child),
        ),
        // Locking covers at once, so that not one frame shows through. Only the way out fades.
        AnimatedSwitcher(
          duration: Duration.zero,
          reverseDuration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fxDefault,
          switchOutCurve: MsgMotion.curveEffects,
          layoutBuilder: (current, previous) => Stack(
            fit: StackFit.expand,
            children: [
              for (final p in previous) IgnorePointer(key: p.key, child: ExcludeSemantics(child: p)),
              ?current,
            ],
          ),
          child: _locked ? LockScreen(onUnlock: _unlock) : null,
        ),
      ],
    );
  }
}
