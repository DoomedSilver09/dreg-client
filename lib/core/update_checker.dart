import 'dart:convert';
import 'dart:io';

/// A newer release found on GitHub.
class UpdateInfo {
  const UpdateInfo({required this.version, required this.pageUrl, this.assetUrl});

  final String version;
  final String pageUrl;

  /// Download URL of the asset for the current platform, if one was found.
  final String? assetUrl;
}

/// Checks GitHub Releases for a newer version.
///
/// The release workflow passes both values with --dart-define:
///   APP_VERSION  e.g. 1.2.0   (from pubspec.yaml)
///   GITHUB_REPO  e.g. user/dreg-client
class UpdateChecker {
  static const currentVersion =
      String.fromEnvironment('APP_VERSION', defaultValue: '0.0.0-dev');
  static const repo = String.fromEnvironment('GITHUB_REPO', defaultValue: '');

  Future<UpdateInfo?> check() async {
    if (repo.isEmpty || currentVersion.endsWith('-dev')) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client
          .getUrl(Uri.parse('https://api.github.com/repos/$repo/releases/latest'));
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, 'dreg-client/$currentVersion');
      final res = await req.close();
      if (res.statusCode != 200) return null;
      final json =
          jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
      final latest = (json['tag_name'] as String? ?? '').replaceFirst('v', '');
      if (!isNewer(latest, currentVersion)) return null;
      final assets = (json['assets'] as List? ?? []).cast<Map<String, dynamic>>();
      return UpdateInfo(
        version: latest,
        pageUrl: json['html_url'] as String? ?? 'https://github.com/$repo/releases',
        assetUrl: _assetForPlatform(assets),
      );
    } catch (_) {
      return null; // offline or rate-limited: never bother the user
    } finally {
      client.close();
    }
  }

  static String? _assetForPlatform(List<Map<String, dynamic>> assets) {
    final String suffix;
    if (Platform.isAndroid) {
      suffix = '.apk';
    } else if (Platform.isWindows) {
      suffix = '-setup.exe';
    } else if (Platform.isLinux) {
      suffix = File('/etc/debian_version').existsSync() ? '.deb' : '.rpm';
    } else {
      return null;
    }
    for (final a in assets) {
      final name = a['name'] as String? ?? '';
      if (name.endsWith(suffix)) return a['browser_download_url'] as String?;
    }
    return null;
  }

  /// True if semantic version [a] is greater than [b] (ignores pre-release tags).
  static bool isNewer(String a, String b) {
    List<int> parse(String v) => v
        .split('-')
        .first
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();
    final pa = parse(a), pb = parse(b);
    for (var i = 0; i < 3; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }
}
