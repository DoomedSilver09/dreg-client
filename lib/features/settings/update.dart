import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/update_checker.dart';
import 'settings.dart';

final updateCheckerProvider = Provider<UpdateChecker>((ref) => UpdateChecker());

/// The newer release, if the user allows update checks and one exists.
final updateProvider = FutureProvider<UpdateInfo?>((ref) async {
  final enabled = ref.watch(settingsProvider.select((s) => s.updateCheck));
  if (!enabled) return null;
  return ref.read(updateCheckerProvider).check();
});

/// "Later" on the update banner hides it until the next start.
class UpdateDismissed extends Notifier<bool> {
  @override
  bool build() => false;

  void dismiss() => state = true;
}

final updateDismissedProvider = NotifierProvider<UpdateDismissed, bool>(
  UpdateDismissed.new,
);
