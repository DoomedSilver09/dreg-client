import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../l10n/app_localizations.dart';
import 'sync_settings.dart';
import 'whats_new.dart';

/// Shows "new grade" & co. Replaced by a fake in tests.
abstract interface class NotificationSink {
  /// Android 13+ asks the user; elsewhere always true.
  Future<bool> requestPermission();

  Future<void> show(
    List<NewsItem> items,
    SyncSettings settings,
    AppLocalizations l10n,
  );
}

/// Title and body of a notification. With [hideDetails] only the kind is
/// shown ("New grade"), nothing about subject or content (lock screen).
({String title, String? body}) notificationText(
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
    NewsKind.message => l10n.notifyMessage,
    NewsKind.absence => l10n.notifyAbsence,
    NewsKind.other => hideDetails ? l10n.notifyOther : item.text,
  };
  if (hideDetails) return (title: title, body: null);
  final body = switch (item.kind) {
    NewsKind.message || NewsKind.absence => item.detail ?? item.text,
    NewsKind.other => item.detail,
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
    AppLocalizations l10n,
  ) async {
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
        await _plugin.show(
          id: 1,
          title: l10n.notifySummary(items.length),
          notificationDetails: details,
          payload: '/notifications',
        );
        return;
      }
      for (final item in items) {
        final text = notificationText(
          item,
          l10n,
          hideDetails: settings.hideDetails,
        );
        await _plugin.show(
          id: item.key.hashCode & 0x7fffffff,
          title: text.title,
          body: text.body,
          notificationDetails: details,
          payload: item.route,
        );
      }
    } on Object catch (e) {
      debugPrint('dreg: showing a notification failed: ${e.runtimeType}');
    }
  }
}
