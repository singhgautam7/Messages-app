import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messages/features/safety/about_page.dart';

void main() {
  // The app shows copies of the two files at the root of the repository.
  test('bundled texts match the repository files', () {
    expect(File('assets/legal/licences.md').readAsStringSync(), File('LICENSES.md').readAsStringSync());
    expect(File('assets/legal/privacy.md').readAsStringSync(), File('PRIVACY_POLICY.md').readAsStringSync());
  });

  test('the first version in CHANGELOG.md is the one in pubspec.yaml', () {
    final version = RegExp(r'^version: ([\d.]+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())![1];
    final first = parseMarkdown(File('CHANGELOG.md').readAsStringSync()).whereType<MdTitle>().first;
    expect(first.text, version, reason: 'Add the new version to the top of CHANGELOG.md');
  });

  test('a repeated title is dropped and a table loses its header row', () {
    final doc = parseMarkdown('# Terms\nIntro\n| A | B |\n|---|---|\n| one | two |\n## Head\n- item', title: 'Terms');
    expect(doc.whereType<MdTitle>(), isEmpty);
    expect((doc[1] as MdCard).blocks.map((r) => (r as MdRow).cells), [
      ['one', 'two'],
    ]);
    expect((doc[2] as MdCard).title, 'Head');
  });

  test('licence texts lose their 80 column breaks and no words', () {
    final text = File('assets/legal/licences.md').readAsStringSync();
    final folded = [for (final c in parseMarkdown(text).whereType<MdCard>()) if (c.folds) (c.blocks.single as MdCode).text];
    final raw = text.split('```').indexed.where((e) => e.$1.isOdd).map((e) => e.$2).toList();
    String words(String s) => s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
    expect(folded.map(words), raw.map(words));
    expect(folded.first, contains('modification, are permitted'));
  });
}
