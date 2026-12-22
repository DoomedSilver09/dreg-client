import 'dart:typed_data';

/// Low-level access to a Digitales Register server.
///
/// Two implementations exist: [HttpTransport] (the real server) and
/// [FixtureTransport] (demo mode). Typed endpoint functions are written once
/// on top of this interface, so the demo exercises the same parsing code.
///
/// Paths are relative to `<school>/v2/` (e.g. `api/student/all_subjects`).
/// A path starting with `/` is relative to the school's root instead; a few
/// password endpoints live there.
abstract interface class ApiTransport {
  /// POSTs the JSON [body] and returns the decoded JSON response.
  Future<Object?> post(String path, [Map<String, Object?> body = const {}]);

  /// POSTs [body] and returns the raw response text (for endpoints that
  /// answer with HTML, such as switching the semester).
  Future<String> postText(String path, [Map<String, Object?> body = const {}]);

  /// GETs [path] and returns the response text (e.g. `GET /v2/` HTML).
  Future<String> getText(String path);

  /// Like [post], but never tries to sign in again when the session has
  /// expired. For the sign-in request itself and the password endpoints.
  Future<Object?> postDirect(String path, Map<String, Object?> body);

  /// Like [getText], without re-login.
  Future<String> getTextDirect(String path);

  /// GETs a file (attachment) with the query parameters [query] and
  /// returns its bytes.
  Future<Uint8List> download(String path, Map<String, Object?> query);

  /// Uploads a file as multipart form data (field `file`) with [fields];
  /// returns the JSON answer.
  Future<Object?> upload(
    String path, {
    required Uint8List bytes,
    required String fileName,
    Map<String, String> fields = const {},
  });

  /// Forgets the session cookies.
  void clearSession();
}

/// Not in the offline copy (never loaded, or deleted).
class NotCachedException extends ApiException {
  const NotCachedException({super.path}) : super('Not cached');
}

/// A request failed or the server answered with something unusable.
class ApiException implements Exception {
  const ApiException(this.message, {this.path});

  final String message;
  final String? path;

  @override
  String toString() =>
      path == null ? '$runtimeType: $message' : '$runtimeType($path): $message';
}

/// The server could not be reached (offline, DNS, timeout, TLS).
class NetworkException extends ApiException {
  const NetworkException(super.message, {super.path});
}

/// The server logged us out and signing in again did not help.
class SessionExpiredException extends ApiException {
  const SessionExpiredException({super.path}) : super('Session expired');
}
