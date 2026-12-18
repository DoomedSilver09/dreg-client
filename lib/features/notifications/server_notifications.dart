import '../../core/api/api_transport.dart';
import '../../core/api/json.dart';

/// An entry of the website's notification bell (`api/notification/unread`),
/// e.g. "Neue Bewertung in Englisch". The server creates it when a teacher
/// enters something, so [timeSent] is that moment.
class ServerNotification {
  const ServerNotification({
    required this.id,
    required this.title,
    this.subtitle,
    this.type,
    this.objectId,
    this.timeSent,
  });

  final int id;
  final String title;
  final String? subtitle;

  /// e.g. `grade`, `message`. Other values are possible.
  final String? type;
  final int? objectId;
  final DateTime? timeSent;

  static List<ServerNotification> listFromJson(Object? json) => [
    for (final j in mapsIn(json))
      if (asInt(j['id']) case final id?)
        ServerNotification(
          id: id,
          title: asText(j['title']) ?? '',
          subtitle: asText(j['subTitle']),
          type: asText(j['type']),
          objectId: asInt(j['objectId']),
          timeSent: asDateTime(j['timeSent']),
        ),
  ];
}

class NotificationsApi {
  const NotificationsApi(this._t);

  final ApiTransport _t;

  /// Unread notifications, as the website's bell shows them. Read-only: the
  /// app does not mark anything as read on the server.
  Future<List<ServerNotification>> unread() async =>
      ServerNotification.listFromJson(await _t.post('api/notification/unread'));
}
