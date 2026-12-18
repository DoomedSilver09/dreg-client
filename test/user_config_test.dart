import 'package:dreg_client/core/api/user_config.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixture_loader.dart';

void main() {
  test('parses the inline config of GET /v2/', () async {
    final html = await loadFixture('home.html');
    final c = UserConfig.fromHomeHtml(
      html,
      origin: 'https://tfobz.digitalesregister.it',
    )!;
    expect(c.userId, 4711);
    expect(c.fullName, 'Lena Muster');
    expect(
      c.pictureUrl,
      'https://tfobz.digitalesregister.it/v2/theme/icons/profile_empty.png',
    );
    expect(c.autoLogoutSeconds, 300);
    expect(c.isStudentOrParent, isTrue);
    expect(c.currentSemester, 1);
  });

  test('teacher flag and second semester', () {
    final c = UserConfig.fromHomeHtml(
      'var currentUserId=12; var isStudentOrParent=0; '
      '<a href="?semesterWechsel=1">',
    )!;
    expect(c.isStudentOrParent, isFalse);
    expect(c.currentSemester, 2);
    expect(c.fullName, isNull);
    expect(c.autoLogoutSeconds, isNull);
  });

  test('login page (no user id) gives null instead of crashing', () {
    expect(
      UserConfig.fromHomeHtml('<html><form id="login"></form></html>'),
      isNull,
    );
    expect(UserConfig.fromHomeHtml(''), isNull);
  });

  test('decodes HTML entities in the name', () {
    final c = UserConfig.fromHomeHtml(
      'currentUserId=1; <img id="navigationProfilePicture" src="">'
      'Anna M&amp;ller</div>',
    )!;
    expect(c.fullName, 'Anna M&ller');
    expect(c.pictureUrl, isNull);
  });
}
