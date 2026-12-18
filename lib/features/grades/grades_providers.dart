import 'package:flutter_riverpod/flutter_riverpod.dart';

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

final gradesOverviewProvider = FutureProvider.family<GradesOverview, int>(
  (ref, semester) => ref.watch(gradesApiProvider).overview(semester),
);

final subjectDetailProvider =
    FutureProvider.family<SubjectDetail, ({int semester, int subjectId})>(
      (ref, key) =>
          ref.watch(gradesApiProvider).subject(key.semester, key.subjectId),
    );
