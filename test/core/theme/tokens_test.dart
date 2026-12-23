import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/theme/app_theme.dart';

const _fixture = 'test/fixtures/messages-tokens.css';
const _design = 'specs/design/Messages-design/messages-tokens.css';

/// mode -> CSS variable (without `--`) -> 0xRRGGBB.
Map<String, Map<String, int>> _parse(String css) => {
      for (final block
          in RegExp(r'\[data-mode="(\w+)"\]\s*\{([^}]*)\}').allMatches(css))
        block[1]!: {
          for (final v in RegExp(r'--([\w-]+):\s*#([0-9A-Fa-f]{6})')
              .allMatches(block[2]!))
            v[1]!: int.parse(v[2]!, radix: 16),
        },
    };

Map<String, Color> _k(ColorScheme c) => {
      'primary': c.primary,
      'on-primary': c.onPrimary,
      'primary-container': c.primaryContainer,
      'on-primary-container': c.onPrimaryContainer,
      'inverse-primary': c.inversePrimary,
      'secondary': c.secondary,
      'on-secondary': c.onSecondary,
      'secondary-container': c.secondaryContainer,
      'on-secondary-container': c.onSecondaryContainer,
      'error': c.error,
      'on-error': c.onError,
      'error-container': c.errorContainer,
      'on-error-container': c.onErrorContainer,
      'surface': c.surface,
      'surface-container-lowest': c.surfaceContainerLowest,
      'surface-container-low': c.surfaceContainerLow,
      'surface-container': c.surfaceContainer,
      'surface-container-high': c.surfaceContainerHigh,
      'surface-container-highest': c.surfaceContainerHighest,
      'on-surface': c.onSurface,
      'on-surface-variant': c.onSurfaceVariant,
      'outline': c.outline,
      'outline-variant': c.outlineVariant,
      'inverse-surface': c.inverseSurface,
      'inverse-on-surface': c.onInverseSurface,
    };

void main() {
  final css = _parse(File(_fixture).readAsStringSync());
  final themes = {
    'light': AppTheme.light(),
    'dark': AppTheme.dark(),
    'black': AppTheme.dark(ThemeVariant.airmail, true),
  };

  test('the fixture is the design file, when that is here', () {
    final design = File(_design);
    if (!design.existsSync()) return;
    expect(File(_fixture).readAsStringSync(), design.readAsStringSync());
  });

  for (final MapEntry(key: mode, value: theme) in themes.entries) {
    test('all 64 roles, $mode', () {
      final want = css[mode]!;
      expect(want, hasLength(64));
      final got = {
        for (final e in _k(theme.colorScheme).entries) 'k-${e.key}': e.value,
        for (final e in theme.extension<MsgTokens>()!.roles.entries)
          'm-${e.key}': e.value,
      };
      expect(got.keys.toSet(), want.keys.toSet());
      final off = <String>[];
      for (final e in want.entries) {
        final a = got[e.key]!.toARGB32() & 0xFFFFFF;
        final diff = [16, 8, 0]
            .map((s) => (((a >> s) & 255) - ((e.value >> s) & 255)).abs())
            .reduce((x, y) => x > y ? x : y);
        final line = '${e.key}: css #${_hex(e.value)}, Dart #${_hex(a)}';
        if (diff == 1) printOnFailure('1 per channel: $line');
        if (diff == 1) debugPrint('$mode 1 per channel: $line');
        if (diff > 1) off.add(line);
      }
      expect(off, isEmpty);
    });
  }

  test('Airmail is the default and Kuber keeps its order', () {
    expect(ThemeVariant.values.map((v) => themeFamilyName(v)).toList(), [
      'Airmail', 'Kuber Signature', 'Mull', 'Vellum', 'Foxglove', 'Slate',
      'Clay', 'Perch', 'Ember', 'Fern', 'Azure', 'Tide', 'Meadow', 'Blush',
      'Iris', 'Coral', 'Citron', 'Neon', 'Saffron', 'Sky', 'Ruby', //
    ]);
  });

  test('inputs have no outline when focused', () {
    final border = AppTheme.light().inputDecorationTheme.focusedBorder!;
    expect(border.borderSide, BorderSide.none);
  });
}

String _hex(int v) => v.toRadixString(16).padLeft(6, '0').toUpperCase();
