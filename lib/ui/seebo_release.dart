import 'package:dio/dio.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../data/settings.dart';
import '../data/update.dart';

/// seebo 独立发布，沿用 Hobo 的版本比较、更新缓存和提醒偏好。
abstract final class SeeboRelease {
  static const version = '1.0.2';
  static const buildNumber = 3;
  static const versionLabel = '$version（build $buildNumber）';
  static const _repo = 'DDjian/hobo';
  static const _releases = 'https://github.com/$_repo/releases';
  static const _api = 'https://api.github.com/repos/$_repo/releases/latest';

  static String pageFor(UpdateInfo? info) => info == null
      ? '$_releases/latest'
      : '$_releases/tag/${Uri.encodeComponent(info.tag)}';

  static Future<UpdateCheckResult> checkForUpdate({
    required Settings settings,
    bool force = false,
  }) async {
    var current = version;
    try {
      current = (await PackageInfo.fromPlatform()).version;
    } on Object {
      // 测试和离线预览没有平台插件。
    }
    UpdateCheckResult cached() {
      final info = Updater.parseLatest(settings.updateCache, current);
      return UpdateCheckResult(
        currentVersion: current,
        update: info,
        skipped: info != null && info.version == settings.skippedUpdate,
      );
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final hasCache = settings.updateCache.isNotEmpty;
    if (!force) {
      if (!settings.autoCheckUpdate) {
        return UpdateCheckResult(currentVersion: current);
      }
      if (hasCache &&
          now - settings.updateCheckedAt <
              Updater.autoCheckInterval.inMilliseconds) {
        return cached();
      }
    }

    // 单独的 GitHub 请求，不使用微博会话和 Cookie。
    final client = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': 'seebo',
          if (hasCache && settings.updateEtag.isNotEmpty)
            'If-None-Match': settings.updateEtag,
        },
        validateStatus: (status) =>
            status == 200 || (status == 304 && hasCache),
      ),
    );
    try {
      final response = await client.get<String>(_api);
      if (response.statusCode == 200) {
        settings.applyUpdateCache(
          response.headers.value('etag') ?? '',
          response.data!,
        );
      }
      settings.applyUpdateCheckedAt(now);
      return cached();
    } on DioException {
      if (!force && hasCache) return cached();
      return UpdateCheckResult(
        currentVersion: current,
        error: '检查更新失败，请稍后重试或查看 GitHub 发布页',
      );
    } finally {
      client.close();
    }
  }
}
