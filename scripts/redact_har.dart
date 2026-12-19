// Removes passwords, session cookies and (by default) people's names from a
// browser network capture (HAR) before it is shared. See docs/CAPTURE.md.
//
//   dart run scripts/redact_har.dart capture.har capture.redacted.har
//   dart run scripts/redact_har.dart --keep-names capture.har out.har
//
// Check the result before sending it: it still shows grades, timetables and
// texts. Never commit .har files.
import 'dart:convert';
import 'dart:io';

const redacted = '[redacted]';

/// Header names that carry the session or credentials.
final _secretHeader = RegExp(
  r'cookie|authori[sz]ation|token|csrf|xsrf|session|api-key',
  caseSensitive: false,
);

/// Body, query and form fields that carry credentials.
final _secretField = RegExp(
  r'pass|token|secret|otp|csrf|session|two_?factor|2fa|^code$|auth_?code',
  caseSensitive: false,
);

/// Fields that name or identify a person (anonymised unless --keep-names).
final _personField = RegExp(
  r'^(first_?name|last_?name|full_?name|sur_?name|given_?name|'
  r'user_?name|login|e_?mail|mail|phone|mobile|birth.*|address|street|'
  r'fiscal_?code|tax_?code|steuernummer|codice_?fiscale|picture|'
  r'profile_?picture|avatar|signature|signed_?by|created)$',
  caseSensitive: false,
);

/// Redacts a parsed HAR in place and returns it.
Map<String, Object?> redactHar(
  Map<String, Object?> har, {
  bool keepNames = false,
}) {
  final names = _Names();
  final log = har['log'];
  if (log is! Map) return har;
  for (final entry in log['entries'] as List? ?? const []) {
    if (entry is! Map) continue;
    final request = entry['request'];
    final response = entry['response'];
    if (request is Map) {
      _headers(request);
      request['cookies'] = <Object?>[];
      request['url'] = _url('${request['url'] ?? ''}');
      for (final q in request['queryString'] as List? ?? const []) {
        if (q is Map && _secretField.hasMatch('${q['name']}')) {
          q['value'] = redacted;
        }
      }
      final post = request['postData'];
      if (post is Map) {
        for (final p in post['params'] as List? ?? const []) {
          if (p is Map && _secretField.hasMatch('${p['name']}')) {
            p['value'] = redacted;
          }
        }
        if (post['text'] case final String text) {
          post['text'] = _body(text, '${request['url']}', keepNames, names);
        }
      }
    }
    if (response is Map) {
      _headers(response);
      response['cookies'] = <Object?>[];
      final content = response['content'];
      if (content is Map) {
        if (content['encoding'] == 'base64') {
          // Pictures, PDFs, fonts: not needed to learn the API.
          content
            ..remove('encoding')
            ..['text'] = '[binary removed]';
        } else if (content['text'] case final String text) {
          final json = _tryJson(text);
          if (json != null) {
            content['text'] = jsonEncode(
              keepNames ? json : _anonymise(json, names),
            );
          } else if (!keepNames) {
            // HTML pages show the signed-in user's name and more; the API
            // answers (JSON) are what matter.
            content['text'] = '[non-JSON body removed, ${text.length} chars]';
          }
        }
      }
    }
  }
  return har;
}

void _headers(Map<Object?, Object?> message) {
  for (final h in message['headers'] as List? ?? const []) {
    if (h is Map && _secretHeader.hasMatch('${h['name']}')) {
      h['value'] = redacted;
    }
  }
}

String _url(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.query.isEmpty) return url;
  return uri
      .replace(
        queryParameters: {
          for (final e in uri.queryParameters.entries)
            e.key: _secretField.hasMatch(e.key) ? redacted : e.value,
        },
      )
      .toString();
}

String _body(String text, String url, bool keepNames, _Names names) {
  final json = _tryJson(text);
  if (json != null) {
    final clean = _secrets(json);
    return jsonEncode(keepNames ? clean : _anonymise(clean, names));
  }
  // Form encoded (a=1&b=2)?
  if (text.contains('=') && !text.contains(' ')) {
    try {
      final fields = Uri.splitQueryString(text);
      return Uri(
        queryParameters: {
          for (final e in fields.entries)
            e.key: _secretField.hasMatch(e.key) ? redacted : e.value,
        },
      ).query;
    } on Object {
      // fall through
    }
  }
  // Unknown format: drop it rather than risk leaking a password.
  return '[body removed]';
}

Object? _tryJson(String text) {
  final t = text.trimLeft();
  if (!t.startsWith('{') && !t.startsWith('[')) return null;
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}

Object? _secrets(Object? json) => switch (json) {
  Map() => {
    for (final e in json.entries)
      '${e.key}': _secretField.hasMatch('${e.key}')
          ? redacted
          : _secrets(e.value),
  },
  List() => [for (final v in json) _secrets(v)],
  _ => json,
};

Object? _anonymise(Object? json, _Names names) => switch (json) {
  Map() => {
    for (final e in json.entries)
      '${e.key}': _personField.hasMatch('${e.key}') && e.value is String
          ? names.of('${e.key}', e.value as String)
          : _anonymise(e.value, names),
  },
  List() => [for (final v in json) _anonymise(v, names)],
  _ => json,
};

/// The same real value always gets the same placeholder, so references
/// between requests still line up.
class _Names {
  final _map = <String, String>{};
  String of(String field, String value) {
    if (value.isEmpty) return value;
    return _map.putIfAbsent(
      '$field\u0000$value',
      () => '<$field ${_map.length + 1}>',
    );
  }
}

void main(List<String> args) {
  final keepNames = args.contains('--keep-names');
  final files = args.where((a) => !a.startsWith('--')).toList();
  if (files.length != 2) {
    stderr.writeln(
      'usage: dart run scripts/redact_har.dart [--keep-names] in.har out.har',
    );
    exitCode = 64;
    return;
  }
  final har = jsonDecode(File(files[0]).readAsStringSync());
  if (har is! Map<String, Object?>) {
    stderr.writeln('not a HAR file');
    exitCode = 65;
    return;
  }
  File(files[1]).writeAsStringSync(
    const JsonEncoder.withIndent('  ')
        .convert(redactHar(har, keepNames: keepNames)),
  );
  stdout.writeln('wrote ${files[1]} — check it before sending.');
}
