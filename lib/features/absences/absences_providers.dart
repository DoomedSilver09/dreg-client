import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_transport.dart';
import '../../core/cached_notifier.dart';
import '../auth/session.dart';
import 'absences_models.dart';

/// `api/student/dashboard/absences` (read-only; justifying from the app is
/// not possible, the endpoint is unknown).
class AbsencesApi {
  const AbsencesApi(this._t);

  final ApiTransport _t;

  Future<Absences> load() async =>
      Absences.fromJson(await _t.post('api/student/dashboard/absences'));
}

final absencesProvider = AsyncNotifierProvider<AbsencesController, Absences>(
  AbsencesController.new,
);

class AbsencesController extends CachedNotifier<Absences> {
  @override
  Future<Absences> load(Session session, ApiTransport t) =>
      AbsencesApi(t).load();
}
