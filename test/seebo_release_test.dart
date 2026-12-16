import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hobo/data/settings.dart';
import 'package:hobo/ui/seebo_release.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('seebo 版本与应用入口保持一致', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('version: ${SeeboRelease.version}+${SeeboRelease.buildNumber}'),
    );
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect('android:label="seebo"'.allMatches(manifest), hasLength(3));
    expect(manifest, contains('android.permission.ACCESS_COARSE_LOCATION'));
    expect(
      manifest,
      isNot(contains('android.permission.ACCESS_FINE_LOCATION')),
    );
    expect(
      manifest,
      isNot(contains('android.permission.ACCESS_BACKGROUND_LOCATION')),
    );
    expect(
      SeeboRelease.pageFor(null),
      'https://github.com/DDjian/hobo/releases/latest',
    );
  });

  test('seebo 从缓存检查更新，遵守忽略版本且只打开自己的发布页', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = Settings(await SharedPreferences.getInstance())
      ..applyAutoCheckUpdate(true)
      ..applyUpdateCache(
        'etag',
        '{"tag_name":"v1.1.0","html_url":"https://example.invalid/"}',
      )
      ..applyUpdateCheckedAt(DateTime.now().millisecondsSinceEpoch);
    final result = await SeeboRelease.checkForUpdate(settings: settings);
    expect(result.shouldPrompt, isTrue);
    expect(
      SeeboRelease.pageFor(result.update),
      'https://github.com/DDjian/hobo/releases/tag/v1.1.0',
    );
    settings.applySkippedUpdate('1.1.0');
    expect(
      (await SeeboRelease.checkForUpdate(settings: settings)).shouldPrompt,
      isFalse,
    );
    settings.applyAutoCheckUpdate(false);
    expect(
      (await SeeboRelease.checkForUpdate(settings: settings)).hasUpdate,
      isFalse,
    );
  });
}
