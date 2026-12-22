import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart';

import '../app_info.dart';
import 'api_transport.dart';

/// Signs in again with the stored credentials. Returns false if that failed.
typedef Relogin = Future<bool> Function();

/// The real server, via HTTPS with session cookies.
///
/// When a response turns out to be the "go to the login page" redirect, the
/// session has expired on the server. Then [relogin] runs once (shared by all
/// requests waiting at that moment) and the request is repeated. If it fails
/// again, [SessionExpiredException] is thrown.
class HttpTransport implements ApiTransport {
  HttpTransport(this.origin, {Dio? dio, DateTime Function()? clock})
    : _dio = dio ?? Dio(),
      _clock = clock ?? DateTime.now {
    _dio.options
      ..connectTimeout = const Duration(seconds: 15)
      ..receiveTimeout = const Duration(seconds: 30)
      ..sendTimeout = const Duration(seconds: 30)
      ..responseType = ResponseType.plain
      // Never follow redirects to other hosts silently; the server does not
      // use HTTP redirects for its API.
      ..followRedirects = false
      ..validateStatus = ((s) => s != null && s < 400)
      ..headers = {
        HttpHeaders.userAgentHeader: AppInfo.userAgent,
        HttpHeaders.acceptHeader: 'application/json, text/html;q=0.9',
      };
    _dio.interceptors.add(CookieManager(_cookies));
  }

  /// e.g. `https://tfobz.digitalesregister.it`
  final String origin;
  final Dio _dio;
  final DateTime Function() _clock;

  // Session cookies only live in memory: they are as good as a password.
  final _cookies = CookieJar();

  /// Set by the session once credentials are known.
  Relogin? relogin;

  /// Called when the session is gone for good (re-login failed).
  void Function()? onSessionLost;

  Future<bool>? _reloginInFlight;
  DateTime? _lastRelogin;

  /// Builds the absolute URL for [path] (see [ApiTransport]).
  Uri urlFor(String path) =>
      Uri.parse(origin).resolve(path.startsWith('/') ? path : '/v2/$path');

  @override
  void clearSession() => _cookies.deleteAll();

  @override
  Future<Object?> post(
    String path, [
    Map<String, Object?> body = const {},
  ]) async {
    final text = await postText(path, body);
    try {
      return text.trim().isEmpty ? null : jsonDecode(text);
    } on FormatException {
      throw ApiException('Response is not JSON', path: path);
    }
  }

  @override
  Future<String> postText(
    String path, [
    Map<String, Object?> body = const {},
  ]) => _withRelogin(path, () => _send('POST', path, body));

  @override
  Future<String> getText(String path) =>
      _withRelogin(path, () => _send('GET', path, null));

  @override
  Future<Object?> postDirect(String path, Map<String, Object?> body) async {
    final text = await _send('POST', path, body);
    try {
      return jsonDecode(text);
    } on FormatException {
      throw ApiException('Response is not JSON', path: path);
    }
  }

  @override
  Future<String> getTextDirect(String path) => _send('GET', path, null);

  @override
  Future<Uint8List> download(String path, Map<String, Object?> query) async {
    // A file, or the login page if the session expired.
    Future<Uint8List?> once() async {
      final bytes = await _sendBytes(path, query);
      if (bytes.length < 2000 &&
          isLoginRedirect(utf8.decode(bytes, allowMalformed: true))) {
        return null;
      }
      return bytes;
    }

    final first = await once();
    if (first != null) return first;
    if (!await _reloginOnce()) _lost(path);
    return await once() ?? _lost(path);
  }

  @override
  Future<Object?> upload(
    String path, {
    required Uint8List bytes,
    required String fileName,
    Map<String, String> fields = const {},
  }) async {
    Future<String> once() async {
      try {
        final res = await _dio.postUri<String>(
          urlFor(path),
          data: FormData.fromMap({
            ...fields,
            'file': MultipartFile.fromBytes(bytes, filename: fileName),
          }),
          options: Options(responseType: ResponseType.plain),
        );
        return res.data ?? '';
      } on DioException catch (e) {
        throw _mapError(e, path);
      }
    }

    final text = await _withRelogin(path, once);
    try {
      return text.trim().isEmpty ? null : jsonDecode(text);
    } on FormatException {
      throw ApiException('Response is not JSON', path: path);
    }
  }

  Future<Uint8List> _sendBytes(String path, Map<String, Object?> query) async {
    try {
      final res = await _dio.requestUri<List<int>>(
        urlFor(path).replace(
          queryParameters: {for (final e in query.entries) e.key: '${e.value}'},
        ),
        options: Options(method: 'GET', responseType: ResponseType.bytes),
      );
      if (res.statusCode != null && res.statusCode! >= 300) {
        final location = res.headers.value(HttpHeaders.locationHeader) ?? '';
        if (location.contains('/login')) {
          return Uint8List.fromList(utf8.encode(_loginRedirectMarker));
        }
        throw ApiException(
          'Unexpected redirect (${res.statusCode})',
          path: path,
        );
      }
      final data = res.data ?? const <int>[];
      return data is Uint8List ? data : Uint8List.fromList(data);
    } on DioException catch (e) {
      throw _mapError(e, path);
    }
  }

  Future<String> _withRelogin(
    String path,
    Future<String> Function() send,
  ) async {
    final first = await send();
    if (!isLoginRedirect(first)) return first;
    debugPrint('dreg: session expired on $path, signing in again');
    if (!await _reloginOnce()) _lost(path);
    final second = await send();
    if (isLoginRedirect(second)) _lost(path);
    return second;
  }

  Never _lost(String path) {
    onSessionLost?.call();
    throw SessionExpiredException(path: path);
  }

  /// Runs [relogin] once for all concurrent callers, and at most once a
  /// minute (the old client saw endless loops otherwise).
  Future<bool> _reloginOnce() {
    final inFlight = _reloginInFlight;
    if (inFlight != null) return inFlight;
    final last = _lastRelogin;
    final now = _clock();
    if (relogin == null ||
        (last != null && now.difference(last) < const Duration(minutes: 1))) {
      return Future.value(false);
    }
    _lastRelogin = now;
    final future = relogin!().catchError((Object _) => false);
    _reloginInFlight = future;
    return future.whenComplete(() => _reloginInFlight = null);
  }

  Future<String> _send(
    String method,
    String path,
    Map<String, Object?>? body,
  ) async {
    try {
      final res = await _dio.requestUri<String>(
        urlFor(path),
        data: body == null ? null : jsonEncode(body),
        options: Options(
          method: method,
          contentType: body == null ? null : Headers.jsonContentType,
        ),
      );
      if (res.statusCode != null && res.statusCode! >= 300) {
        // A real HTTP redirect, most likely to the login page.
        final location = res.headers.value(HttpHeaders.locationHeader) ?? '';
        if (location.contains('/login')) return _loginRedirectMarker;
        throw ApiException(
          'Unexpected redirect (${res.statusCode})',
          path: path,
        );
      }
      return res.data ?? '';
    } on DioException catch (e) {
      throw _mapError(e, path);
    }
  }

  // Never include the request body in messages: it may hold a password.
  static ApiException _mapError(DioException e, String path) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
      case DioExceptionType.connectionError:
        return NetworkException(e.type.name, path: path);
      case DioExceptionType.badCertificate:
        return NetworkException('Bad certificate', path: path);
      case DioExceptionType.badResponse:
        return ApiException('HTTP ${e.response?.statusCode}', path: path);
      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
        if (e.error is SocketException || e.error is HandshakeException) {
          return NetworkException('${e.error.runtimeType}', path: path);
        }
        return ApiException(e.type.name, path: path);
    }
  }

  static const _loginRedirectMarker =
      '<script>window.location = "/v2/login";</script>';

  /// True for the tiny HTML page the server sends instead of JSON when the
  /// session is gone:
  /// `<script type="text/javascript">window.location = "https://x.digitalesregister.it/v2/login";</script>`
  @visibleForTesting
  static bool isLoginRedirect(String body) =>
      body.length < 2000 &&
      RegExp(r'''window\.location\s*=\s*["'][^"']*/v2/login["']''')
          .hasMatch(body);
}
