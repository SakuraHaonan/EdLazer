import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Windows and Linux release embeds enable Flutter GPU', () {
    final String linux = File('linux/runner/my_application.cc')
        .readAsStringSync();
    final String windows = File('windows/runner/main.cpp').readAsStringSync();
    final String android = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final String ios = File('ios/Runner/Info.plist').readAsStringSync();
    final String macos = File('macos/Runner/Info.plist').readAsStringSync();

    expect(
      linux,
      contains('fl_dart_project_set_enable_flutter_gpu(project, TRUE)'),
    );
    expect(windows, contains('project.set_enable_flutter_gpu(true)'));
    expect(android, contains('io.flutter.embedding.android.EnableFlutterGPU'));
    expect(ios, contains('FLTEnableFlutterGPU'));
    expect(macos, contains('FLTEnableFlutterGPU'));
  });
}
