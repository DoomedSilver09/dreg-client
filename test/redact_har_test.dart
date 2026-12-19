import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../scripts/redact_har.dart';

Map<String, Object?> har(List<Map<String, Object?>> entries) => {
  'log': {'version': '1.2', 'entries': entries},
};

Map<String, Object?> entry({
  required String url,
  String? body,
  String? response,
  List<Map<String, String>> requestHeaders = const [],
  List<Map<String, String>> responseHeaders = const [],
  String? encoding,
}) => {
  'request': {
    'method': 'POST',
    'url': url,
    'headers': requestHeaders,
    'cookies': [
      {'name': 'PHPSESSID', 'value': 'abc'},
    ],
    'queryString': [
      for (final e in Uri.parse(url).queryParameters.entries)
        {'name': e.key, 'value': e.value},
    ],
    if (body != null) 'postData': {'mimeType': 'x', 'text': body},
  },
  'response': {
    'status': 200,
    'headers': responseHeaders,
    'cookies': [
      {'name': 'PHPSESSID', 'value': 'abc'},
    ],
    'content': {'text': ?response, 'encoding': ?encoding},
  },
};

void main() {
  const host = 'https://tfobz.digitalesregister.it/v2/';

  test('passwords, codes and session cookies are removed', () {
    final out = redactHar(
      har([
        entry(
          url: '${host}api/auth/login',
          body: jsonEncode({
            'username': 'lena',
            'password': 'hunter2',
            'twoFactorCode': '123456',
          }),
          requestHeaders: [
            {'name': 'Cookie', 'value': 'PHPSESSID=abc'},
            {'name': 'Accept', 'value': 'application/json'},
          ],
          responseHeaders: [
            {'name': 'Set-Cookie', 'value': 'PHPSESSID=abc; path=/'},
          ],
          response: '{"loggedIn":true}',
        ),
      ]),
    );
    final text = jsonEncode(out);
    expect(text, isNot(contains('hunter2')));
    expect(text, isNot(contains('123456')));
    expect(text, isNot(contains('PHPSESSID=abc')));
    expect(text, isNot(contains('"value":"abc"')));
    expect(text, contains('application/json'));
    expect(text, contains('loggedIn'));
  });

  test('names are replaced consistently, the shape stays', () {
    final out = redactHar(
      har([
        entry(
          url: '${host}api/student/all_subjects',
          body: '{"studentId":42}',
          response: jsonEncode([
            {
              'firstName': 'Lena',
              'lastName': 'Muster',
              'subject': {'name': 'Mathematik'},
              'grade': '7.25',
            },
            {'firstName': 'Lena', 'lastName': 'Beispiel'},
          ]),
        ),
      ]),
    );
    final entries = (out['log']! as Map)['entries'] as List;
    final content = (entries.single as Map)['response']['content'] as Map;
    final body = jsonDecode(content['text'] as String) as List;
    expect(body[0]['firstName'], '<firstName 1>');
    expect(body[1]['firstName'], '<firstName 1>');
    expect(body[0]['lastName'], isNot(body[1]['lastName']));
    expect(body[0]['subject'], {'name': 'Mathematik'});
    expect(body[0]['grade'], '7.25');
    final request = (entries.single as Map)['request']['postData'] as Map;
    expect(request['text'], '{"studentId":42}');
  });

  test('HTML pages and binaries are dropped, form bodies redacted', () {
    final out = redactHar(
      har([
        entry(url: host, response: '<html>Lena Muster</html>'),
        entry(
          url: '${host}api/file?id=1&token=xyz',
          response: 'JVBERi0x',
          encoding: 'base64',
        ),
        entry(
          url: '${host}api/form',
          body: 'user=lena&password=hunter2',
          response: '',
        ),
        entry(url: '${host}api/odd', body: 'pass: hunter2'),
      ]),
    );
    final text = jsonEncode(out);
    expect(text, isNot(contains('Lena Muster')));
    expect(text, isNot(contains('JVBERi0x')));
    expect(text, isNot(contains('xyz')));
    expect(text, isNot(contains('hunter2')));
    expect(text, contains('user=lena'));
  });

  test('--keep-names keeps names and HTML, still removes secrets', () {
    final out = redactHar(
      har([
        entry(
          url: host,
          body: '{"password":"hunter2"}',
          response: '<html>Lena Muster</html>',
        ),
      ]),
      keepNames: true,
    );
    final text = jsonEncode(out);
    expect(text, contains('Lena Muster'));
    expect(text, isNot(contains('hunter2')));
  });
}
