import 'package:dreg_client/features/sync/sync_settings.dart';
import 'package:dreg_client/features/sync/system_notifications.dart';
import 'package:dreg_client/features/sync/whats_new.dart';
import 'package:dreg_client/l10n/app_localizations.dart';

/// Records notifications instead of showing them.
class FakeSink implements NotificationSink {
  FakeSink({this.allow = true});

  final bool allow;
  final shown = <({String title, String? body, String route})>[];
  int permissionRequests = 0;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return allow;
  }

  @override
  Future<void> show(
    List<NewsItem> items,
    SyncSettings settings,
    AppLocalizations l10n, {
    NotifyAccount? account,
  }) async {
    for (final i in items) {
      final t = notificationText(
        i,
        l10n,
        hideDetails: settings.hideDetails,
        account: account,
      );
      shown.add((
        title: t.title,
        body: t.body,
        route: notificationRoute(i.route, account),
      ));
    }
  }
}
