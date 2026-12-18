import '../../core/api/api_transport.dart';
import 'grade_models.dart';

/// Grade endpoints (docs/API.md → Grades).
///
/// Server quirk: the semester is server-side session state, switched with
/// `?semesterWechsel=<n>` before fetching. Calls are therefore serialised so
/// a switch can never interleave with another semester's request.
class GradesApi {
  GradesApi(this._t, {required this.studentId});

  final ApiTransport _t;
  final int studentId;

  Future<void> _queue = Future.value();

  Future<T> _serial<T>(Future<T> Function() task) {
    final result = _queue.then((_) => task());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<GradesOverview> overview(int semester) => _serial(() async {
    await _t.postText('?semesterWechsel=$semester');
    return GradesOverview.fromJson(
      await _t.post('api/student/all_subjects', {'studentId': studentId}),
    );
  });

  Future<SubjectDetail> subject(int semester, int subjectId) =>
      _serial(() async {
        await _t.postText('?semesterWechsel=$semester');
        return SubjectDetail.fromJson(
          await _t.post('api/student/subject_detail', {
            'studentId': studentId,
            'subjectId': subjectId,
          }),
        );
      });
}
