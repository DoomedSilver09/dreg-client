/// Facts about the signed-in user, scraped from the inline JavaScript of
/// `GET /v2/` (see docs/API.md → "Inline config").
class UserConfig {
  const UserConfig({
    required this.userId,
    this.fullName,
    this.pictureUrl,
    this.autoLogoutSeconds,
    this.isStudentOrParent = true,
    this.currentSemester,
  });

  final int userId;
  final String? fullName;

  /// Absolute URL of the profile picture, if the page had one.
  final String? pictureUrl;
  final int? autoLogoutSeconds;

  /// False for teachers and staff.
  final bool isStudentOrParent;

  /// 1 or 2, if it could be determined.
  final int? currentSemester;

  /// Parses the HTML of `GET /v2/`. [origin] (e.g.
  /// `https://tfobz.digitalesregister.it`) resolves relative picture URLs.
  ///
  /// Returns null when not even the user id can be found, which usually
  /// means the page is the login form (session expired).
  /// For the offline copy (an offline start needs the user id etc.).
  Map<String, Object?> toJson() => {
    'userId': userId,
    'fullName': fullName,
    'pictureUrl': pictureUrl,
    'autoLogoutSeconds': autoLogoutSeconds,
    'isStudentOrParent': isStudentOrParent,
    'currentSemester': currentSemester,
  };

  static UserConfig? fromJson(Object? json) {
    if (json is! Map) return null;
    final userId = json['userId'];
    if (userId is! int) return null;
    T? as<T>(Object? v) => v is T ? v : null;
    return UserConfig(
      userId: userId,
      fullName: as<String>(json['fullName']),
      pictureUrl: as<String>(json['pictureUrl']),
      autoLogoutSeconds: as<int>(json['autoLogoutSeconds']),
      isStudentOrParent: as<bool>(json['isStudentOrParent']) ?? true,
      currentSemester: as<int>(json['currentSemester']),
    );
  }

  static UserConfig? fromHomeHtml(String html, {String? origin}) {
    final userId = int.tryParse(
      RegExp(r'currentUserId\s*=\s*(\d+)').firstMatch(html)?[1] ?? '',
    );
    if (userId == null) return null;

    final logout = int.tryParse(
      RegExp(r'auto_logout_seconds\s*:\s*(\d+)').firstMatch(html)?[1] ?? '',
    );

    // Server quirk: the page links to the *other* semester.
    final int? semester;
    if (html.contains('semesterWechsel=1')) {
      semester = 2;
    } else if (html.contains('semesterWechsel=2')) {
      semester = 1;
    } else {
      semester = null;
    }

    String? name;
    String? picture;
    final pic = html.indexOf('navigationProfilePicture');
    if (pic >= 0) {
      final rest = html.substring(pic);
      final tagEnd = rest.indexOf('>');
      if (tagEnd >= 0) {
        final src = RegExp(r'''src\s*=\s*["']([^"']*)["']''')
            .firstMatch(rest.substring(0, tagEnd))?[1];
        if (src != null && src.isNotEmpty) {
          picture = origin == null
              ? src
              : Uri.parse(origin).resolve(src).toString();
        }
        final after = rest.substring(tagEnd + 1);
        final textEnd = after.indexOf('<');
        final text = (textEnd >= 0 ? after.substring(0, textEnd) : after)
            .trim();
        if (text.isNotEmpty) name = _decodeEntities(text);
      }
    }

    return UserConfig(
      userId: userId,
      fullName: name,
      pictureUrl: picture,
      autoLogoutSeconds: logout,
      isStudentOrParent: !RegExp(r'isStudentOrParent\s*=\s*0\s*;')
          .hasMatch(html),
      currentSemester: semester,
    );
  }

  static String _decodeEntities(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ');
}
