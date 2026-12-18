import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import 'dashboard_api.dart';
import 'dashboard_models.dart';

final dashboardApiProvider = Provider<DashboardApi>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null) throw StateError('Not signed in');
  return DashboardApi(session.transport);
});

/// Upcoming (`true`) or past (`false`) dashboard days.
final dashboardProvider =
    AsyncNotifierProvider.family<DashboardController, List<DashboardDay>, bool>(
      DashboardController.new,
    );

class DashboardController extends AsyncNotifier<List<DashboardDay>> {
  DashboardController(this.upcoming);

  /// Upcoming days, otherwise past days. (`future` is taken by Riverpod.)
  final bool upcoming;

  DashboardApi get _api => ref.read(dashboardApiProvider);

  @override
  Future<List<DashboardDay>> build() =>
      ref.watch(dashboardApiProvider).days(future: upcoming);

  /// Reloads. If data is already shown and loading fails, the old data stays
  /// and the error is rethrown for a snack bar.
  Future<void> refresh() async {
    try {
      state = AsyncData(await _api.days(future: upcoming));
    } on Object catch (e, st) {
      if (state.hasValue) rethrow;
      state = AsyncError(e, st);
    }
  }

  /// Ticks an item. Updates the UI at once and undoes it if the server
  /// refuses (then rethrows).
  Future<void> setChecked(DashboardItem item, bool checked) async {
    final before = state.value;
    _update((i) => i.id == item.id ? i.copyWith(checked: checked) : i);
    try {
      await _api.setChecked(item, checked);
    } on Object {
      if (before != null) state = AsyncData(before);
      rethrow;
    }
  }

  Future<void> delete(DashboardItem item) async {
    final before = state.value;
    if (before != null) {
      state = AsyncData([
        for (final d in before)
          d.copyWith(
            items: [
              for (final i in d.items)
                if (i.id != item.id) i,
            ],
          ),
      ]);
    }
    try {
      await _api.deleteReminder(item.id);
    } on Object {
      if (before != null) state = AsyncData(before);
      rethrow;
    }
  }

  void _update(DashboardItem Function(DashboardItem) f) {
    final days = state.value;
    if (days == null) return;
    state = AsyncData([
      for (final d in days) d.copyWith(items: d.items.map(f).toList()),
    ]);
  }
}

/// Adds a reminder, then reloads both dashboard views.
Future<void> addReminder(WidgetRef ref, DateTime date, String text) async {
  await ref.read(dashboardApiProvider).addReminder(date, text);
  ref.invalidate(dashboardProvider);
}
