import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'app_info.dart';
import 'update_checker.dart';

/// What happened when the APK was handed to Android.
enum ApkInstallResult {
  /// Android's installer is open; the user confirms there.
  started,

  /// "Install unknown apps" is off for this app; its settings page is open.
  needsPermission,

  /// Signed with another key than the installed app: Android would refuse.
  signatureMismatch,
  failed,
}

/// Android: downloads the release APK into the app's cache, checks it and
/// opens the system installer, so updating is one tap. Only accepts this
/// repository's GitHub release downloads, and checks the SHA-256 GitHub
/// publishes for the file. Elsewhere [available] is false.
class ApkUpdater {
  ApkUpdater({Dio? dio, this.repo = AppInfo.buildRepo}) : _dio = dio ?? Dio();

  final Dio _dio;
  final String repo;

  static const _channel = MethodChannel('dreg/system');

  bool get available => !kIsWeb && Platform.isAndroid;

  bool canInstall(UpdateInfo info) =>
      available && info.assetUrl != null && trustedUrl(info.assetUrl!, repo);

  /// Only `https://github.com/<repo>/releases/download/…`.
  static bool trustedUrl(String url, String repo) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        repo.isNotEmpty &&
        uri.scheme == 'https' &&
        uri.host == 'github.com' &&
        uri.path.startsWith('/$repo/releases/download/') &&
        uri.path.endsWith('.apk');
  }

  /// Throws on network errors, a wrong checksum or a cancelled download.
  Future<File> download(
    UpdateInfo info, {
    void Function(double? progress)? onProgress,
    CancelToken? cancel,
  }) async {
    final url = info.assetUrl;
    if (url == null || !trustedUrl(url, repo)) {
      throw const FormatException('not a release download of this app');
    }
    final dir = Directory(
      '${(await getApplicationCacheDirectory()).path}/updates',
    );
    // Old downloads go first: only one APK is ever kept.
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final file = File('${dir.path}/dreg-client-${info.version}.apk');
    await _dio.download(
      url,
      file.path,
      cancelToken: cancel,
      options: Options(headers: {'User-Agent': AppInfo.userAgent}),
      onReceiveProgress: (got, total) =>
          onProgress?.call(total > 0 ? got / total : null),
    );
    if (info.assetSha256 case final expected?) {
      if (!await matchesSha256(file, expected)) {
        file.deleteSync();
        throw const FormatException('checksum mismatch');
      }
    }
    return file;
  }

  static Future<bool> matchesSha256(File file, String expectedHex) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString() == expectedHex.toLowerCase();
  }

  Future<ApkInstallResult> install(File apk) async {
    try {
      final r = await _channel.invokeMethod<String>('installApk', {
        'path': apk.path,
      });
      return ApkInstallResult.values.asNameMap()[r] ?? ApkInstallResult.failed;
    } on Object {
      return ApkInstallResult.failed;
    }
  }
}
