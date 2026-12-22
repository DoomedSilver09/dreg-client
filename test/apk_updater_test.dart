import 'dart:io';

import 'package:dreg_client/core/apk_updater.dart';
import 'package:dreg_client/core/update_checker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const repo = 'DoomedSilver09/dreg-client';

  test('only this repository\'s release APKs are downloaded', () {
    bool ok(String url) => ApkUpdater.trustedUrl(url, repo);
    expect(
      ok(
        'https://github.com/$repo/releases/download/v1.2.0/dreg-client-1.2.0.apk',
      ),
      isTrue,
    );
    expect(ok('http://github.com/$repo/releases/download/v1/a.apk'), isFalse);
    expect(
      ok('https://github.com/evil/app/releases/download/v1/a.apk'),
      isFalse,
    );
    expect(ok('https://example.com/$repo/releases/download/v1/a.apk'), isFalse);
    expect(ok('https://github.com/$repo/releases/download/v1/a.exe'), isFalse);
    expect(
      ApkUpdater.trustedUrl('https://github.com/x/releases/download/a.apk', ''),
      isFalse,
    );
  });

  test('reads the checksum GitHub publishes for the asset', () {
    final info = UpdateChecker(currentVersion: '1.0.0', repo: repo).parseRelease({
      'tag_name': 'v1.1.0',
      'assets': [
        {
          'name': 'dreg-client-1.1.0.apk',
          'browser_download_url':
              'https://github.com/$repo/releases/download/v1.1.0/dreg-client-1.1.0.apk',
          'digest': 'sha256:ABCDEF',
        },
      ],
    }, platform: UpdatePlatform.android);
    expect(info?.assetSha256, 'abcdef');
  });

  test('checksum check', () async {
    final dir = await Directory.systemTemp.createTemp('apk');
    addTearDown(() => dir.delete(recursive: true));
    final f = File('${dir.path}/a.apk')..writeAsStringSync('abc');
    const abc =
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
    expect(await ApkUpdater.matchesSha256(f, abc), isTrue);
    expect(await ApkUpdater.matchesSha256(f, abc.toUpperCase()), isTrue);
    expect(await ApkUpdater.matchesSha256(f, '00$abc'), isFalse);
  });
}
