import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Non-sensitive app preferences (theme, language, …).
///
/// Never store credentials, tokens or school data here: those belong in
/// secure storage or the local database.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('Overridden in main() and in tests'),
);
