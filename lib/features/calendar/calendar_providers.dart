import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import 'calendar_api.dart';
import 'calendar_models.dart';

final calendarApiProvider = Provider<CalendarApi>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null) throw StateError('Not signed in');
  return CalendarApi(session.transport);
});

/// One week, keyed by its Monday (UTC date, see `mondayOf`). Weeks stay
/// cached for the session so swiping back and forth costs no requests.
final calendarWeekProvider = FutureProvider.family<CalendarWeek, DateTime>(
  (ref, monday) => ref.watch(calendarApiProvider).week(monday),
);
