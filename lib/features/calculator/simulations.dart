import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import '../grades/grades_providers.dart';
import 'calculator_math.dart';

/// Simulated grades per subject and semester. Only in memory: never sent,
/// never cached, gone after a restart or when the account changes.
class Simulations extends Notifier<Map<SubjectKey, List<SimulatedGrade>>> {
  var _nextId = 0;

  @override
  Map<SubjectKey, List<SimulatedGrade>> build() {
    ref.watch(sessionProvider.select((s) => s?.account.id));
    return const {};
  }

  void add(SubjectKey key, {required double value, required int weight}) {
    state = {
      ...state,
      key: [
        ...?state[key],
        SimulatedGrade(id: _nextId++, value: value, weight: weight),
      ],
    };
  }

  void remove(SubjectKey key, int id) {
    final left = [...?state[key]]..removeWhere((s) => s.id == id);
    state = {...state, key: left}..removeWhere((_, v) => v.isEmpty);
  }

  void clear(SubjectKey key) => state = {...state}..remove(key);
}

final simulationsProvider =
    NotifierProvider<Simulations, Map<SubjectKey, List<SimulatedGrade>>>(
      Simulations.new,
    );
