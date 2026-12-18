/// Build-time facts about this app.
///
/// The release workflow passes both values with --dart-define:
///   APP_VERSION  e.g. 1.2.0   (from pubspec.yaml)
///   GITHUB_REPO  e.g. user/dreg-client
/// Local builds report `0.0.0-dev` and never check for updates.
abstract final class AppInfo {
  static const version = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '0.0.0-dev',
  );

  /// Repository the build came from. Empty for local builds.
  static const buildRepo = String.fromEnvironment('GITHUB_REPO');

  /// Repository used for links (source code, releases).
  static const repo = buildRepo == ''
      ? 'DoomedSilver09/dreg-client'
      : buildRepo;

  static const repoUrl = 'https://github.com/$repo';

  /// Sent with every request so school admins can identify the client.
  static const userAgent = 'dreg-client/$version (+$repoUrl)';

  static bool get isDevBuild => version.endsWith('-dev');
}
