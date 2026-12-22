import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../l10n/app_localizations.dart';
import 'sync_settings.dart';
import 'whats_new.dart';

/// Which account a notification is about, when several are saved.
typedef NotifyAccount = ({String id, String label});

/// Shows "new grade" & co. Replaced by a fake in tests.
abstract interface class NotificationSink {
  /// Android 13+ asks the user; elsewhere always true.
  Future<bool> requestPermission();

  /// With [account] (several accounts saved), the title names it and a tap
  /// switches to it.
  Future<void> show(
    List<NewsItem> items,
    SyncSettings settings,
    AppLocalizations l10n, {
    NotifyAccount? account,
  });
}

/// The route a tap opens; with [account] it says which account to switch
/// to first (see `openRouteForAccount`).
String notificationRoute(String route, NotifyAccount? account) {
  if (account == null) return route;
  final uri = Uri.parse(route);
  return uri
      .replace(queryParameters: {...uri.queryParameters, 'account': account.id})
      .toString();
}

/// Title and body of a notification. With [hideDetails] only the kind is
/// shown ("New grade"), nothing about subject, content or account (lock
/// screen). With [account] the title starts with the account's name.
({String title, String? body}) notificationText(
  NewsItem item,
  AppLocalizations l10n, {
  required bool hideDetails,
  NotifyAccount? account,
}) {
  final text = _notificationText(item, l10n, hideDetails: hideDetails);
  if (account == null || hideDetails) return text;
  return (
    title: l10n.notifyForAccount(account.label, text.title),
    body: text.body,
  );
}

({String title, String? body}) _notificationText(
  NewsItem item,
  AppLocalizations l10n, {
  required bool hideDetails,
}) {
  final subject = hideDetails ? null : item.subject;
  final title = switch (item.kind) {
    NewsKind.grade =>
      subject == null ? l10n.notifyGrade : l10n.notifyGradeIn(subject),
    NewsKind.observation =>
      subject == null
          ? l10n.notifyObservation
          : l10n.notifyObservationIn(subject),
    NewsKind.test =>
      subject == null ? l10n.notifyTest : l10n.notifyTestIn(subject),
    NewsKind.homework =>
      subject == null ? l10n.notifyHomework : l10n.notifyHomeworkIn(subject),
    NewsKind.reminder =>
      subject == null
          ? l10n.notifyTestTomorrow
          : l10n.notifyTestTomorrowIn(subject),
    NewsKind.mensa => l10n.notifyMensa,
    NewsKind.message => l10n.notifyMessage,
    NewsKind.absence => l10n.notifyAbsence,
    NewsKind.other => hideDetails ? l10n.notifyOther : item.text,
  };
  if (hideDetails) return (title: title, body: null);
  final body = switch (item.kind) {
    NewsKind.message || NewsKind.absence => item.detail ?? item.text,
    NewsKind.other => item.detail,
    NewsKind.mensa => null,
    _ => item.text,
  };
  return (title: title, body: _short(body));
}

String? _short(String? s) {
  if (s == null) return null;
  final one = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return one.length <= 80 ? one : '${one.substring(0, 79)}…';
}

/// More than this many at once become one summary notification.
const maxSingleNotifications = 4;

class SystemNotifications implements NotificationSink {
  SystemNotifications({this.onTap});

  /// Called with the route when the user taps a notification. Set by the
  /// app shell once the router is available.
  void Function(String route)? onTap;

  final _plugin = FlutterLocalNotificationsPlugin();
  Future<bool>? _ready;

  static const _channel = 'news';
  static const _id = 0x7fffffff;

  Future<bool> _init() => _ready ??= () async {
    try {
      return await _plugin.initialize(
            settings: const InitializationSettings(
              android: AndroidInitializationSettings('@mipmap/ic_launcher'),
              linux: LinuxInitializationSettings(defaultActionName: 'Open'),
              windows: WindowsInitializationSettings(
                appName: 'Digitales Register',
                appUserModelId: 'DoomedSilver09.DregClient',
                guid: 'c9d347a5-0e53-43bc-8201-89f352f47431',
              ),
            ),
            onDidReceiveNotificationResponse: (r) =>
                onTap?.call(r.payload ?? '/notifications'),
          ) ??
          false;
    } on Object catch (e) {
      // e.g. no notification daemon on Linux: run without notifications.
      debugPrint('dreg: notifications unavailable: ${e.runtimeType}');
      return false;
    }
  }();

  /// The route of the notification that launched the app, if any.
  Future<String?> launchRoute() async {
    if (!await _init()) return null;
    final details = await _plugin.getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp ?? false
        ? details!.notificationResponse?.payload
        : null;
  }

  @override
  Future<bool> requestPermission() async {
    if (!await _init()) return false;
    if (!Platform.isAndroid) return true;
    return await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission() ??
        false;
  }

  @override
  Future<void> show(
    List<NewsItem> items,
    SyncSettings settings,
    AppLocalizations l10n, {
    NotifyAccount? account,
  }) async {
    if (items.isEmpty || !await _init()) return;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channel,
        l10n.notifyChannel,
        channelDescription: l10n.notifyChannelDescription,
        visibility: settings.hideDetails
            ? NotificationVisibility.secret
            : NotificationVisibility.private,
      ),
      linux: const LinuxNotificationDetails(),
      windows: const WindowsNotificationDetails(),
    );
    try {
      if (items.length > maxSingleNotifications) {
        final summary = l10n.notifySummary(items.length);
        await _plugin.show(
          id: account == null ? 1 : 'summary|${account.id}'.hashCode & _id,
          title: account == null || settings.hideDetails
              ? summary
              : l10n.notifyForAccount(account.label, summary),
          notificationDetails: details,
          payload: notificationRoute('/notifications', account),
        );
        return;
      }
      for (final item in items) {
        final text = notificationText(
          item,
          l10n,
          hideDetails: settings.hideDetails,
          account: account,
        );
        await _plugin.show(
          id: '${account?.id ?? ''}|${item.key}'.hashCode & _id,
          title: text.title,
          body: text.body,
          notificationDetails: details,
          payload: notificationRoute(item.route, account),
        );
      }
    } on Object catch (e) {
      debugPrint('dreg: showing a notification failed: ${e.runtimeType}');
    }
  }
}
