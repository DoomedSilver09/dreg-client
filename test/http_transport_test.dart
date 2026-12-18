import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dreg_client/core/api/api_transport.dart';
import 'package:dreg_client/core/api/http_transport.dart';
import 'package:dreg_client/core/app_info.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixture_loader.dart';

typedef Handler = Future<ResponseBody> Function(RequestOptions o, String body);

/// Answers requests without network access and records them.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  Handler handler;
  final requests = <RequestOptions>[];
  final bodies = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = requestStream == null
        ? ''
        : utf8.decode(await requestStream.expand((c) => c).toList());
    requests.add(options);
    bodies.add(body);
    return handler(options, body);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody text(String s, {int status = 200, Map<String, String>? headers}) =>
    ResponseBody.fromString(
      s,
      status,
      headers: {
        for (final e in (headers ?? {}).entries) e.key: [e.value],
      },
    );

void main() {
  late FakeAdapter adapter;
  late HttpTransport transport;
  late String expired;

  setUpAll(() async => expired = await loadFixture('session_expired.html'));

  setUp(() {
    adapter = FakeAdapter((o, b) async => text('{"ok":true}'));
    transport = HttpTransport(
      'https://demo.digitalesregister.it',
      dio: Dio()..httpClientAdapter = adapter,
    );
  });

  test('builds URLs under /v2/ and at the root', () {
    expect(
      transport.urlFor('api/student/all_subjects').toString(),
      'https://demo.digitalesregister.it/v2/api/student/all_subjects',
    );
    expect(
      transport.urlFor('/api/auth/resetPassword').toString(),
      'https://demo.digitalesregister.it/api/auth/resetPassword',
    );
    expect(
      transport.urlFor('').toString(),
      'https://demo.digitalesregister.it/v2/',
    );
    expect(
      transport.urlFor('?semesterWechsel=2').toString(),
      'https://demo.digitalesregister.it/v2/?semesterWechsel=2',
    );
  });

  test('sends JSON with our User-Agent and decodes the answer', () async {
    final res = await transport.post('api/x', {'a': 1});
    expect(res, {'ok': true});
    final req = adapter.requests.single;
    expect(req.method, 'POST');
    expect(req.headers[HttpHeaders.userAgentHeader], AppInfo.userAgent);
    expect(jsonDecode(adapter.bodies.single), {'a': 1});
  });

  test('recognises the login redirect page', () {
    expect(HttpTransport.isLoginRedirect(expired), isTrue);
    expect(HttpTransport.isLoginRedirect('{"window.location": 1}'), isFalse);
    expect(HttpTransport.isLoginRedirect('<html>${'x' * 3000}'), isFalse);
  });

  test('signs in again once and repeats the request', () async {
    var loggedIn = false;
    var relogins = 0;
    adapter.handler = (o, b) async =>
        loggedIn ? text('{"data":1}') : text(expired);
    transport.relogin = () async {
      relogins++;
      loggedIn = true;
      return true;
    };
    expect(await transport.post('api/x'), {'data': 1});
    expect(relogins, 1);
    expect(adapter.requests, hasLength(2));
  });

  test('concurrent requests share one re-login', () async {
    var loggedIn = false;
    var relogins = 0;
    adapter.handler = (o, b) async =>
        loggedIn ? text('{"data":1}') : text(expired);
    transport.relogin = () async {
      relogins++;
      await Future<void>.delayed(const Duration(milliseconds: 10));
      loggedIn = true;
      return true;
    };
    await Future.wait([
      transport.post('api/a'),
      transport.post('api/b'),
      transport.post('api/c'),
    ]);
    expect(relogins, 1);
  });

  test('gives up when re-login fails and reports the lost session', () async {
    var lost = 0;
    adapter.handler = (o, b) async => text(expired);
    transport
      ..relogin = (() async => false)
      ..onSessionLost = () => lost++;
    await expectLater(
      transport.post('api/x'),
      throwsA(isA<SessionExpiredException>()),
    );
    expect(lost, 1);
  });

  test('does not re-login more than once a minute', () async {
    var relogins = 0;
    adapter.handler = (o, b) async => text(expired);
    transport.relogin = () async {
      relogins++;
      return true; // "succeeds" but the server still says logged out
    };
    await expectLater(
      transport.post('api/x'),
      throwsA(isA<SessionExpiredException>()),
    );
    await expectLater(
      transport.post('api/x'),
      throwsA(isA<SessionExpiredException>()),
    );
    expect(relogins, 1);
  });

  test('HTTP redirect to the login page counts as expired session', () async {
    adapter.handler = (o, b) async =>
        text('', status: 302, headers: {'location': '/v2/login'});
    await expectLater(
      transport.post('api/x'),
      throwsA(isA<SessionExpiredException>()),
    );
  });

  test('direct calls never re-login', () async {
    var relogins = 0;
    transport.relogin = () async {
      relogins++;
      return true;
    };
    adapter.handler = (o, b) async => text(expired);
    expect(await transport.getTextDirect(''), expired);
    expect(relogins, 0);
  });

  test('maps errors without leaking the request body', () async {
    adapter.handler = (o, b) async => throw DioException.connectionError(
      requestOptions: o,
      reason: 'offline',
    );
    await expectLater(
      transport.postDirect('api/auth/login', {'password': 'hunter2'}),
      throwsA(
        isA<NetworkException>().having(
          (e) => e.toString(),
          'message',
          isNot(contains('hunter2')),
        ),
      ),
    );

    adapter.handler = (o, b) async => text('nope', status: 500);
    await expectLater(transport.post('api/x'), throwsA(isA<ApiException>()));

    adapter.handler = (o, b) async => text('<html>not json</html>');
    await expectLater(transport.post('api/x'), throwsA(isA<ApiException>()));
  });
}
