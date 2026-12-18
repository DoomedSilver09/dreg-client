/// Low-level access to a Digitales Register server.
///
/// Two implementations exist: the real HTTP client and [FixtureTransport]
/// (demo mode). Typed endpoint methods are written once on top of this
/// interface, so the demo exercises exactly the same parsing code.
abstract interface class ApiTransport {
  /// POSTs the JSON [body] to [path] (relative to `<school>/v2/`) and returns
  /// the decoded JSON response.
  Future<Object?> post(String path, [Map<String, Object?> body = const {}]);

  /// GETs [path] (relative to `<school>/v2/`) and returns the response text.
  /// Used for HTML pages such as `GET /v2/` that carry inline config.
  Future<String> getText(String path);
}

/// A request failed or the server answered with something unusable.
class ApiException implements Exception {
  const ApiException(this.message, {this.path});

  final String message;
  final String? path;

  @override
  String toString() =>
      path == null ? 'ApiException: $message' : 'ApiException($path): $message';
}
