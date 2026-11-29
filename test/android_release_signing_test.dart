import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release keystore matches the pinned upgrade certificate', () {
    final Map<String, String> properties = _loadProperties(
      File('android/ci-signing.properties'),
    );
    final String? storeFile = properties['storeFile'];
    final String? alias = properties['keyAlias'];
    final String? storePassword = properties['storePassword'];
    final String? keyPassword = properties['keyPassword'];
    expect(storeFile, 'edlazer-release.jks');
    expect(alias, 'edlazer');
    expect(storePassword, isNotEmpty);
    expect(keyPassword, storePassword);

    final File keystore = File('android/app/$storeFile');
    expect(keystore.existsSync(), isTrue, reason: keystore.path);

    final String pinned = File(
      'android/release-cert.sha256',
    ).readAsStringSync().trim().toLowerCase();
    expect(pinned, matches(RegExp(r'^[0-9a-f]{64}$')));

    final String actual = _certificateSha256(keystore, storePassword!);
    expect(actual, pinned);
  });
}

Map<String, String> _loadProperties(File file) {
  expect(file.existsSync(), isTrue, reason: file.path);
  final Map<String, String> properties = <String, String>{};
  for (final String line in file.readAsLinesSync()) {
    final String trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    final int separator = trimmed.indexOf('=');
    expect(separator, greaterThan(0), reason: trimmed);
    properties[trimmed.substring(0, separator)] = trimmed.substring(
      separator + 1,
    );
  }
  return properties;
}

String _certificateSha256(File keystore, String password) {
  ProcessResult fingerprint = _fingerprint(keystore, password, legacy: false);
  if (fingerprint.exitCode != 0) {
    fingerprint = _fingerprint(keystore, password, legacy: true);
  }
  expect(fingerprint.exitCode, 0, reason: fingerprint.stderr.toString());
  final String line = fingerprint.stdout.toString().trim().toLowerCase();
  final int separator = line.indexOf('=');
  expect(separator, greaterThan(0), reason: line);
  return line.substring(separator + 1).replaceAll(':', '');
}

ProcessResult _fingerprint(
  File keystore,
  String password, {
  required bool legacy,
}) {
  final String legacyFlag = legacy ? '-legacy ' : '';
  return Process.runSync(
    'bash',
    <String>[
      '-c',
      'openssl pkcs12 -in "\$KEYSTORE" -nokeys $legacyFlag-passin "pass:\$STORE_PASS" | openssl x509 -inform PEM -fingerprint -sha256 -noout',
    ],
    environment: <String, String>{
      ...Platform.environment,
      'KEYSTORE': keystore.path,
      'STORE_PASS': password,
    },
  );
}
