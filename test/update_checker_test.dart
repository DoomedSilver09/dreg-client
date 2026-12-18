import 'package:dreg_client/core/update_checker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('isNewer compares semantic versions', () {
    expect(UpdateChecker.isNewer('1.2.0', '1.1.9'), isTrue);
    expect(UpdateChecker.isNewer('1.10.0', '1.9.0'), isTrue);
    expect(UpdateChecker.isNewer('1.0.0', '1.0.0'), isFalse);
    expect(UpdateChecker.isNewer('0.9.0', '1.0.0'), isFalse);
  });

  test('dev builds never check', () async {
    final checker = UpdateChecker(currentVersion: '0.0.0-dev', repo: 'a/b');
    expect(checker.canCheck, isFalse);
    expect(await checker.check(), isNull);
    expect(UpdateChecker(currentVersion: '1.0.0', repo: '').canCheck, isFalse);
  });

  group('parseRelease', () {
    final checker = UpdateChecker(
      currentVersion: '1.0.0',
      repo: 'o/dreg-client',
    );
    Map<String, dynamic> release(String tag) => {
      'tag_name': tag,
      'html_url': 'https://github.com/o/dreg-client/releases/tag/$tag',
      'assets': [
        for (final n in [
          'dreg-client-1.1.0.apk',
          'dreg-client-1.1.0-setup.exe',
          'dreg-client-1.1.0-windows-portable.zip',
          'dreg-client_1.1.0-1_amd64.deb',
          'dreg-client-1.1.0-1.x86_64.rpm',
          'dreg-client-1.1.0-linux-x64.tar.gz',
        ])
          {'name': n, 'browser_download_url': 'https://dl/$n'},
      ],
    };

    test('picks the asset for each platform', () {
      String? url(UpdatePlatform p) =>
          checker.parseRelease(release('v1.1.0'), platform: p)?.assetUrl;
      expect(url(UpdatePlatform.android), 'https://dl/dreg-client-1.1.0.apk');
      expect(
        url(UpdatePlatform.windows),
        'https://dl/dreg-client-1.1.0-setup.exe',
      );
      expect(
        url(UpdatePlatform.debian),
        'https://dl/dreg-client_1.1.0-1_amd64.deb',
      );
      expect(
        url(UpdatePlatform.fedora),
        'https://dl/dreg-client-1.1.0-1.x86_64.rpm',
      );
      expect(url(UpdatePlatform.other), isNull);
    });

    test('ignores releases that are not newer', () {
      expect(
        checker.parseRelease(
          release('v1.0.0'),
          platform: UpdatePlatform.android,
        ),
        isNull,
      );
    });

    test('survives odd responses', () {
      expect(
        checker.parseRelease({}, platform: UpdatePlatform.android),
        isNull,
      );
      final info = checker.parseRelease({
        'tag_name': 'v2.0.0',
        'assets': 'nope',
      }, platform: UpdatePlatform.android)!;
      expect(info.version, '2.0.0');
      expect(info.assetUrl, isNull);
      expect(info.pageUrl, 'https://github.com/o/dreg-client/releases');
    });
  });
}
