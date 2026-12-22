import 'dart:convert';
import 'dart:typed_data';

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
    _net(path);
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

  /// While true, every request fails as if there was no internet.
  bool offline = false;

  void _net(String path) {
    if (offline) throw NetworkException('offline', path: path);
  }

  @override
  Future<String> getTextDirect(String path) async {
    _net(path);
    requests.add('GET $path');
    if (path == '') {
      return loadFixture(_user == 'anna' ? 'home_teacher.html' : 'home.html');
    }
    if (path == 'student/certificate') return loadFixture('certificate.html');
    return '';
  }

  /// Extra items for the upcoming dashboard, as if a teacher just entered
  /// them (date → items).
  final extraUpcoming = <String, List<Map<String, Object?>>>{};

  /// Extra unread notifications of the bell.
  final extraNotifications = <Map<String, Object?>>[];

  @override
  Future<Object?> post(
    String path, [
    Map<String, Object?> body = const {},
  ]) async {
    _net(path);
    requests.add(path);
    final data = await _data.post(path, body);
    if (path == 'api/student/dashboard/dashboard' &&
        body['viewFuture'] == true &&
        extraUpcoming.isNotEmpty) {
      return [
        for (final e in extraUpcoming.entries)
          {'date': e.key, 'items': e.value},
        ...data! as List,
      ];
    }
    if (path == 'api/notification/unread') {
      return [...extraNotifications, ...data! as List];
    }
    return data;
  }

  @override
  Future<String> postText(
    String path, [
    Map<String, Object?> body = const {},
  ]) async {
    _net(path);
    requests.add(path);
    return _data.postText(path, body);
  }

  @override
  Future<String> getText(String path) => getTextDirect(path);

  @override
  Future<Uint8List> download(String path, Map<String, Object?> query) async {
    _net(path);
    requests.add('GET $path');
    return _data.download(path, query);
  }

  @override
  Future<Object?> upload(
    String path, {
    required Uint8List bytes,
    required String fileName,
    Map<String, String> fields = const {},
  }) async {
    _net(path);
    requests.add('UPLOAD $path');
    return _data.upload(path, bytes: bytes, fileName: fileName, fields: fields);
  }

  @override
  void clearSession() {}
}
