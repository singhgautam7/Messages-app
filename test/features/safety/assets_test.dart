import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // The app shows copies of the two files at the root of the repository.
  test('bundled texts match the repository files', () {
    expect(File('assets/legal/licences.md').readAsStringSync(), File('LICENSES.md').readAsStringSync());
    expect(File('assets/legal/privacy.md').readAsStringSync(), File('PRIVACY_POLICY.md').readAsStringSync());
  });
}
