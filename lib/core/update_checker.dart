import 'dart:convert';
import 'dart:io';

import 'app_info.dart';
import 'platform.dart';

/// A newer release found on GitHub.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.pageUrl,
    this.assetUrl,
    this.assetSha256,
  });

  final String version;
  final String pageUrl;

  /// Download URL of the asset for the current platform, if one was found.
  final String? assetUrl;

  /// SHA-256 (hex) of that asset as GitHub reports it, if it does.
  final String? assetSha256;

  /// What the "Download" button opens: the APK itself on Android (the system
  /// installer takes over), the release page on desktop (the user picks
  /// installer, zip, .deb or .rpm).
  String get openUrl => AppPlatform.isAndroid ? (assetUrl ?? pageUrl) : pageUrl;
}

/// Which release asset fits this device.
enum UpdatePlatform { android, windows, debian, fedora, other }

/// Checks GitHub Releases for a newer version.
///
/// Only CI builds check: local builds have version `0.0.0-dev` and no
/// `GITHUB_REPO` (see [AppInfo]). The app talks to `api.github.com` for
/// nothing else, and the user can turn the check off.
class UpdateChecker {
  UpdateChecker({
    this.currentVersion = AppInfo.version,
    this.repo = AppInfo.buildRepo,
  });

  final String currentVersion;
  final String repo;

  /// False for local development builds.
  bool get canCheck => repo.isNotEmpty && !currentVersion.endsWith('-dev');

  /// Never throws: offline, rate-limited or dev build → null.
  Future<UpdateInfo?> check() async {
    if (!canCheck) return null;
    try {
      return await fetchLatest();
    } on Object {
      return null; // never bother the user about a failed background check
    }
  }

  /// Like [check] but throws on network or server errors, for "Check now".
  Future<UpdateInfo?> fetchLatest() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(
        Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
      );
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, AppInfo.userAgent);
      final res = await req.close().timeout(const Duration(seconds: 20));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != 200) {
        throw HttpException('GitHub answered ${res.statusCode}');
      }
      return parseRelease(
        jsonDecode(body) as Map<String, dynamic>,
        platform: currentPlatform(),
      );
    } finally {
      client.close();
    }
  }

  /// Turns a GitHub "latest release" response into an [UpdateInfo], or null
  /// if it is not newer than [currentVersion].
  UpdateInfo? parseRelease(
    Map<String, dynamic> json, {
    required UpdatePlatform platform,
  }) {
    final tag = json['tag_name'];
    final latest = (tag is String ? tag : '').replaceFirst(RegExp('^v'), '');
    if (latest.isEmpty || !isNewer(latest, currentVersion)) return null;
    final rawAssets = json['assets'];
    final assets = [
      if (rawAssets is List)
        for (final a in rawAssets)
          if (a is Map<String, dynamic>) a,
    ];
    final page = json['html_url'];
    final asset = _assetFor(assets, platform);
    final digest = asset?['digest'];
    return UpdateInfo(
      version: latest,
      pageUrl: page is String ? page : 'https://github.com/$repo/releases',
      assetUrl: asset?['browser_download_url'] as String?,
      assetSha256: digest is String && digest.startsWith('sha256:')
          ? digest.substring(7).toLowerCase()
          : null,
    );
  }

  static UpdatePlatform currentPlatform() {
    if (AppPlatform.isAndroid) return UpdatePlatform.android;
    if (AppPlatform.isWindows) return UpdatePlatform.windows;
    if (AppPlatform.isLinux) {
      return File('/etc/debian_version').existsSync()
          ? UpdatePlatform.debian
          : UpdatePlatform.fedora;
    }
    return UpdatePlatform.other;
  }

  /// Picks the release asset matching the names `release.yml` produces.
  static String? assetFor(
    List<Map<String, dynamic>> assets,
    UpdatePlatform p,
  ) => _assetFor(assets, p)?['browser_download_url'] as String?;

  static Map<String, dynamic>? _assetFor(
    List<Map<String, dynamic>> assets,
    UpdatePlatform p,
  ) {
    final suffix = switch (p) {
      UpdatePlatform.android => '.apk',
      UpdatePlatform.windows => '-setup.exe',
      UpdatePlatform.debian => '_amd64.deb',
      UpdatePlatform.fedora => '.x86_64.rpm',
      UpdatePlatform.other => null,
    };
    if (suffix == null) return null;
    for (final a in assets) {
      final name = a['name'];
      final url = a['browser_download_url'];
      if (name is String && name.endsWith(suffix) && url is String) return a;
    }
    return null;
  }

  /// True if semantic version [a] is greater than [b] (ignores pre-release tags).
  static bool isNewer(String a, String b) {
    List<int> parse(String v) =>
        v.split('-').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final pa = parse(a), pb = parse(b);
    for (var i = 0; i < 3; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }
}
