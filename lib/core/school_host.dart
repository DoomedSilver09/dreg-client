/// Validation and normalisation of the school server address.
///
/// Users may type `tfobz`, `tfobz.digitalesregister.it` or paste a full URL
/// such as `https://tfobz.digitalesregister.it/v2/login`. All of these become
/// the origin `https://tfobz.digitalesregister.it`.
library;

/// Why an entered school address was rejected.
enum SchoolHostError {
  /// Nothing entered.
  empty,

  /// Not a usable address.
  invalid,

  /// `http://` (or another scheme) instead of `https://`.
  insecure,

  /// Not a `*.digitalesregister.it` host and custom hosts are not allowed.
  notDigitalesRegister,
}

/// Result of [parseSchoolHost]: either [origin] or [error] is set.
typedef SchoolHostResult = ({String? origin, SchoolHostError? error});

abstract final class SchoolHost {
  /// Pseudo host of the built-in demo school.
  static const demo = 'demo';

  /// The school the app was first built for.
  static const tfobz = 'https://tfobz.digitalesregister.it';

  static const _domain = 'digitalesregister.it';

  static bool isDemo(String host) => host == demo;

  /// Short name for display: `https://tfobz.digitalesregister.it` → `tfobz`.
  static String shortName(String origin) {
    if (isDemo(origin)) return 'Demo';
    final host = Uri.tryParse(origin)?.host ?? origin;
    return host.endsWith('.$_domain')
        ? host.substring(0, host.length - _domain.length - 1)
        : host;
  }
}

/// Turns user input into a school origin like `https://x.digitalesregister.it`.
///
/// Only HTTPS is accepted. Hosts outside `digitalesregister.it` are rejected
/// unless [allowCustom] is true (the user typed them into the "advanced" field).
/// `demo` (any case) selects the built-in demo school.
SchoolHostResult parseSchoolHost(String input, {bool allowCustom = false}) {
  final text = input.trim().toLowerCase();
  if (text.isEmpty) return (origin: null, error: SchoolHostError.empty);
  if (text == SchoolHost.demo) return (origin: SchoolHost.demo, error: null);

  // A bare school name such as "tfobz".
  if (RegExp(r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?$').hasMatch(text)) {
    return (origin: 'https://$text.${SchoolHost._domain}', error: null);
  }

  final withScheme = text.contains('://') ? text : 'https://$text';
  final uri = Uri.tryParse(withScheme);
  if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) {
    return (origin: null, error: SchoolHostError.invalid);
  }
  if (uri.scheme != 'https') {
    return (origin: null, error: SchoolHostError.insecure);
  }
  if (uri.userInfo.isNotEmpty) {
    return (origin: null, error: SchoolHostError.invalid);
  }
  final official =
      uri.host == SchoolHost._domain ||
      uri.host.endsWith('.${SchoolHost._domain}');
  if (!official && !allowCustom) {
    return (origin: null, error: SchoolHostError.notDigitalesRegister);
  }
  final port = uri.hasPort && uri.port != 443 ? ':${uri.port}' : '';
  return (origin: 'https://${uri.host}$port', error: null);
}
