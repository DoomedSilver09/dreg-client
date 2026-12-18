import '../../core/api/api_transport.dart';
import '../../core/api/date_shift.dart';
import '../../core/api/json.dart';
import 'dashboard_models.dart';

/// Dashboard endpoints (docs/API.md → Dashboard / homework).
class DashboardApi {
  const DashboardApi(this._t);

  final ApiTransport _t;

  /// [future]: upcoming days, otherwise past days.
  Future<List<DashboardDay>> days({required bool future}) async =>
      DashboardDay.listFromJson(
        await _t.post('api/student/dashboard/dashboard', {
          'viewFuture': future,
        }),
      );

  /// Creates a reminder; returns it if the server sent it back.
  Future<DashboardItem?> addReminder(DateTime date, String text) async {
    final res = await _t.post('api/student/dashboard/save_reminder', {
      'date': isoDate(date),
      'text': text,
    });
    final map = asMap(res);
    return map == null ? null : DashboardItem.fromJson(map);
  }

  Future<void> deleteReminder(int id) =>
      _t.post('api/student/dashboard/delete_reminder', {'id': id});

  /// Marks an item done / not done.
  Future<void> setChecked(DashboardItem item, bool checked) => _t.post(
    'api/student/dashboard/toggle_reminder',
    {'id': item.id, 'type': item.type.wireName, 'value': checked},
  );
}
