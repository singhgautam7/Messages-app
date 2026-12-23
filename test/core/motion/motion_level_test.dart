import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/motion/motion.dart';

void main() {
  test('auto follows the device class', () {
    expect(resolveMotionLevel(MotionPreference.auto, DeviceClass.normal), MotionLevel.expressive);
    expect(resolveMotionLevel(MotionPreference.auto, DeviceClass.unknown), MotionLevel.expressive);
    expect(resolveMotionLevel(MotionPreference.auto, DeviceClass.low), MotionLevel.subtle);
  });

  test('a choice beats the device, system Remove animations beats all', () {
    expect(resolveMotionLevel(MotionPreference.expressive, DeviceClass.low), MotionLevel.expressive);
    expect(resolveMotionLevel(MotionPreference.off, DeviceClass.normal), MotionLevel.off);
    expect(resolveMotionLevel(MotionPreference.expressive, DeviceClass.normal, systemOff: true), MotionLevel.off);
  });

  test('RAM under 3584 MB is low', () {
    expect(classifyDevice(ramMb: 3583), DeviceClass.low);
    expect(classifyDevice(ramMb: 3584), DeviceClass.normal);
    expect(classifyDevice(ramMb: 8000, lowRamFlag: true), DeviceClass.low);
  });
}
