import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('project exposes Windows Web Android and iOS targets', () {
    for (final platform in ['windows', 'web', 'android', 'ios']) {
      expect(Directory(platform).existsSync(), isTrue, reason: platform);
    }
  });

  test('release identity and branding are consistent', () {
    final android = File('android/app/build.gradle.kts').readAsStringSync();
    final ios = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    final windows = File('windows/runner/Runner.rc').readAsStringSync();
    final web = File('web/index.html').readAsStringSync();

    expect(android, contains('applicationId = "io.muscleup.app"'));
    expect(android, isNot(contains('signingConfigs.getByName("debug")')));
    expect(ios, contains('PRODUCT_BUNDLE_IDENTIFIER = io.muscleup.app;'));
    expect(windows, contains('VALUE "ProductName", "MuscleUp"'));
    expect(web, contains('<title>MuscleUp</title>'));
    expect(web, isNot(contains('A new Flutter project.')));
  });

  test(
    'platform permissions and private media implementations are present',
    () {
      final androidManifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      final iosInfo = File('ios/Runner/Info.plist').readAsStringSync();
      final pubspec = File('pubspec.yaml').readAsStringSync();

      for (final permission in [
        'android.permission.INTERNET',
        'android.permission.CAMERA',
        'android.permission.RECORD_AUDIO',
        'android.permission.BLUETOOTH_SCAN',
        'android.permission.BLUETOOTH_CONNECT',
      ]) {
        expect(androidManifest, contains(permission), reason: permission);
      }
      for (final permission in [
        'NSCameraUsageDescription',
        'NSMicrophoneUsageDescription',
        'NSHealthShareUsageDescription',
        'NSBluetoothAlwaysUsageDescription',
      ]) {
        expect(iosInfo, contains(permission), reason: permission);
      }
      expect(pubspec, contains('camera_windows: ^0.3.1'));
      expect(pubspec, contains('media_kit_libs_windows_video: ^1.0.11'));
      expect(pubspec, contains('protocol_activation: io.muscleup.app'));
      expect(
        pubspec,
        contains('capabilities: internetClient,microphone,webcam,bluetooth'),
      );
    },
  );
}
