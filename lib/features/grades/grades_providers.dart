import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_transport.dart';
import '../../core/cached_notifier.dart';
import '../auth/session.dart';
import 'grade_models.dart';
import 'grades_api.dart';

final gradesApiProvider = Provider<GradesApi>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null) throw StateError('Not signed in');
  return GradesApi(session.transport, studentId: session.config.userId);
});

/// The semester shown on the grades page (starts at the current one).
class SelectedSemester extends Notifier<int> {
  @override
  int build() => ref.watch(sessionProvider)?.config.currentSemester ?? 1;

  void select(int semester) => state = semester;
}

final selectedSemesterProvider = NotifierProvider<SelectedSemester, int>(
  SelectedSemester.new,
);

/// Server requests go through the one shared [GradesApi], whose queue keeps
/// semester switches apart; the offline copy gets its own.
GradesApi _apiFor(Ref ref, Session session, ApiTransport t) =>
    identical(t, session.transport)
    ? ref.read(gradesApiProvider)
    : GradesApi(t, studentId: session.config.userId);

final gradesOverviewProvider =
    AsyncNotifierProvider.family<GradesOverviewController, GradesOverview, int>(
      GradesOverviewController.new,
    );

class GradesOverviewController extends CachedNotifier<GradesOverview> {
  GradesOverviewController(this.semester);

  final int semester;

  @override
  Future<GradesOverview> load(Session session, ApiTransport t) =>
      _apiFor(ref, session, t).overview(semester);
}

typedef SubjectKey = ({int semester, int subjectId});

final subjectDetailProvider =
    AsyncNotifierProvider.family<
      SubjectDetailController,
      SubjectDetail,
      SubjectKey
    >(SubjectDetailController.new);

class SubjectDetailController extends CachedNotifier<SubjectDetail> {
  SubjectDetailController(this.key);

  final SubjectKey key;

  @override
  Future<SubjectDetail> load(Session session, ApiTransport t) =>
      _apiFor(ref, session, t).subject(key.semester, key.subjectId);
}
