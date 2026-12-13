import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Platform files that unit tests otherwise never see; a mistake here only shows on a real device.
void main() {
  test('android_release_manifest_requests_internet', () {
    // debug/ and profile/ manifests add INTERNET for development only; release merges just main/.
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('<uses-permission android:name="android.permission.INTERNET"/>'));
  });
}
