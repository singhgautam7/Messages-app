import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/entitlements.dart';

void main() {
  test('every feature is on', () {
    expect(Feature.values.where(Entitlements.isEnabled), Feature.values);
  });
}
