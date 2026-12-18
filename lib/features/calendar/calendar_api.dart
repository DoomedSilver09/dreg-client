import '../../core/api/api_transport.dart';
import '../../core/api/date_shift.dart';
import 'calendar_models.dart';

class CalendarApi {
  const CalendarApi(this._t);

  final ApiTransport _t;

  /// The week starting on [monday].
  Future<CalendarWeek> week(DateTime monday) async => CalendarWeek.fromJson(
    await _t.post('api/calendar/student', {'startDate': isoDate(monday)}),
  );
}
