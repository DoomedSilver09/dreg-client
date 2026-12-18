import 'api_transport.dart';
import 'json.dart';
import 'user_config.dart';

/// Outcome of [AuthApi.login].
sealed class LoginResult {
  const LoginResult();
}

class LoginSuccess extends LoginResult {
  const LoginSuccess(this.config);
  final UserConfig config;
}

/// The account uses two-factor authentication; ask for the code.
class LoginNeedsTwoFactor extends LoginResult {
  const LoginNeedsTwoFactor({this.wrongCode = false, this.message});

  /// True when a code was sent and the server rejected it.
  final bool wrongCode;
  final String? message;
}

/// The password must be changed before signing in.
class LoginPasswordExpired extends LoginResult {
  const LoginPasswordExpired(this.message);
  final String? message;
}

/// Wrong credentials, locked account, or anything else the server refused.
/// [message] is the server's own (localised) explanation, if any.
class LoginFailed extends LoginResult {
  const LoginFailed({this.code, this.message});
  final String? code;
  final String? message;
}

/// Result of the password endpoints: ok, or the server's message.
class PasswordResult {
  const PasswordResult({required this.ok, this.message});
  final bool ok;
  final String? message;
}

/// Sign-in, session and password endpoints (docs/API.md → Auth).
class AuthApi {
  const AuthApi(this.transport, {required this.origin});

  final ApiTransport transport;

  /// School origin, used to resolve relative URLs in the config.
  final String origin;

  /// Clears the cookies and signs in. On success also loads the user config
  /// from `GET /v2/`.
  Future<LoginResult> login(
    String username,
    String password, {
    String? twoFactorCode,
  }) async {
    transport.clearSession();
    final res = asMap(
      await transport.postDirect('api/auth/login', {
        'username': username,
        'password': password,
        'two_factor': ?twoFactorCode,
      }),
    );
    if (res == null) return const LoginFailed(code: 'invalid_response');

    final message = asText(res['message']);
    if (asBool(res['loggedIn']) ?? false) {
      final config = UserConfig.fromHomeHtml(
        await transport.getTextDirect(''),
        origin: origin,
      );
      return config == null
          ? const LoginFailed(code: 'no_config')
          : LoginSuccess(config);
    }
    return switch (asString(res['error'])) {
      'two_factor_needed' => LoginNeedsTwoFactor(message: message),
      'two_factor_wrong' => LoginNeedsTwoFactor(
        wrongCode: true,
        message: message,
      ),
      'password_expired' => LoginPasswordExpired(message),
      final code => LoginFailed(code: code, message: message),
    };
  }

  /// Tells the server the user is still active. Returns the new expiry, or
  /// throws [SessionExpiredException] if the server ended the session.
  Future<DateTime?> extendSession(DateTime lastAction) async {
    final res = asMap(
      await transport.post('api/auth/extendSession', {
        'lastAction': lastAction.millisecondsSinceEpoch ~/ 1000,
      }),
    );
    if (asBool(res?['forceLogout']) ?? false) {
      throw const SessionExpiredException(path: 'api/auth/extendSession');
    }
    final exp = asInt(res?['newExpiration']);
    return exp == null ? null : DateTime.fromMillisecondsSinceEpoch(exp * 1000);
  }

  /// Ends the session on the server. Errors are ignored: the cookies are
  /// dropped either way.
  Future<void> logout() async {
    try {
      await transport.getTextDirect('logout');
    } on Object {
      // offline or already logged out
    } finally {
      transport.clearSession();
    }
  }

  /// Changes the password (also used when the server reports it expired).
  Future<PasswordResult> changePassword({
    required String username,
    required String oldPassword,
    required String newPassword,
  }) async {
    final res = asMap(
      await transport.postDirect('api/auth/setNewPassword', {
        'username': username,
        'oldPassword': oldPassword,
        'newPassword': newPassword,
      }),
    );
    return _passwordResult(res);
  }

  /// Asks the server to e-mail a password reset link. Note: this endpoint is
  /// outside `/v2/`.
  Future<PasswordResult> requestPasswordReset({
    required String username,
    required String email,
  }) async {
    final res = asMap(
      await transport.postDirect('/api/auth/resetPassword', {
        'email': email,
        'username': username,
      }),
    );
    return _passwordResult(res);
  }

  static PasswordResult _passwordResult(Map<String, Object?>? res) {
    if (res == null) return const PasswordResult(ok: false);
    final error = asText(res['error']);
    return PasswordResult(ok: error == null, message: asText(res['message']));
  }
}
