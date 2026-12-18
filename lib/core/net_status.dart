import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the school server could be reached, and when it last answered.
class NetStatus {
  const NetStatus({this.offline = false, this.lastOnline});

  final bool offline;

  /// The last answer from the server ("last synced"); after an offline start
  /// the time of the newest saved data.
  final DateTime? lastOnline;
}

class NetStatusController extends Notifier<NetStatus> {
  @override
  NetStatus build() => const NetStatus();

  void reachable(bool ok, DateTime at) {
    if (ok) {
      state = NetStatus(lastOnline: at);
    } else if (!state.offline) {
      state = NetStatus(offline: true, lastOnline: state.lastOnline);
    }
  }

  /// For a new session (or none).
  void reset({bool offline = false, DateTime? lastOnline}) =>
      state = NetStatus(offline: offline, lastOnline: lastOnline);
}

final netStatusProvider = NotifierProvider<NetStatusController, NetStatus>(
  NetStatusController.new,
);
