import 'dart:convert';

import 'package:dreg_client/core/api/api_transport.dart';
import 'package:dreg_client/core/api/fixture_transport.dart';

import '../fixture_loader.dart';

/// A pretend school server for widget tests. Accounts (password "secret"):
/// `lena` (student), `tfa` (two-factor, code 123456), `anna` (teacher),
/// `old` (password expired). Everything after sign-in is served from the
/// demo fixtures.
class FakeSchool implements ApiTransport {
  FakeSchool({DateTime Function()? clock})
    : _data = FixtureTransport(loadFixture, clock: clock);

  final FixtureTransport _data;
  final requests = <String>[];
  String? _user;

  Future<Map<String, Object?>> _fixture(String name) async =>
      jsonDecode(await loadFixture(name)) as Map<String, Object?>;

  @override
  Future<Object?> postDirect(String path, Map<String, Object?> body) async {
    requests.add(path);
    switch (path) {
      case 'api/auth/login':
        final user = body['username'];
        if (body['password'] != 'secret') {
          return _fixture('auth_login_wrong.json');
        }
        if (user == 'tfa') {
          final code = body['two_factor'];
          if (code == null) {
            return _fixture('auth_login_two_factor_needed.json');
          }
          if (code != '123456') {
            return _fixture('auth_login_two_factor_wrong.json');
          }
        }
        if (user == 'old') return _fixture('auth_login_password_expired.json');
        _user = user as String?;
        return _fixture('auth_login_ok.json');
      default:
        return {'error': null, 'message': 'ok'};
    }
  }

  @override
  Future<String> getTextDirect(String path) async {
    requests.add('GET $path');
    if (path == '') {
      return loadFixture(_user == 'anna' ? 'home_teacher.html' : 'home.html');
    }
    return '';
  }

  @override
  Future<Object?> post(String path, [Map<String, Object?> body = const {}]) {
    requests.add(path);
    return _data.post(path, body);
  }

  @override
  Future<String> postText(String path, [Map<String, Object?> body = const {}]) {
    requests.add(path);
    return _data.postText(path, body);
  }

  @override
  Future<String> getText(String path) => getTextDirect(path);

  @override
  void clearSession() {}
}
