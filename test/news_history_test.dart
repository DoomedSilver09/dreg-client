import 'package:dreg_client/features/notifications/news_feed.dart';
import 'package:dreg_client/features/sync/seen_store.dart';
import 'package:dreg_client/features/sync/whats_new.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

NewsItem homework(int id) => NewsItem(
  key: 'd:lessonHomework:$id',
  kind: NewsKind.homework,
  text: 'Hausaufgabe',
  subject: 'Mathematik',
  detail: 'Seite 12',
  due: DateTime(2026, 12, 18),
  route: '/dashboard',
);

NewsItem grade(int id, DateTime entered) => NewsItem(
  key: 'g:$id',
  kind: NewsKind.grade,
  text: 'Schularbeit: 8',
  subject: 'Englisch',
  enteredAt: entered,
  route: '/grades',
);

void main() {
  late SeenStore seen;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    seen = SeenStore(await SharedPreferences.getInstance(), 'h|lena');
  });

  test('new items are saved with the time they were noticed', () async {
    final t0 = DateTime(2026, 12, 15, 10);
    // First sync: what already exists is the baseline, not news.
    await seen.update([homework(1)], checked: {'d'}, now: t0);
    expect(seen.history(), isEmpty);

    final t1 = DateTime(2026, 12, 15, 14, 5);
    await seen.update([homework(1), homework(2)], checked: {'d'}, now: t1);
    final h = seen.history().single;
    expect(h.noticed, t1);
    expect(h.item.key, 'd:lessonHomework:2');
    expect(h.item.subject, 'Mathematik');
    expect(h.item.detail, 'Seite 12');
    expect(h.item.due, DateTime(2026, 12, 18));
    expect(h.item.kind, NewsKind.homework);

    // Seen again later: not added twice.
    await seen.update([homework(2)], checked: {'d'}, now: t1.add(fiveMinutes));
    expect(seen.history(), hasLength(1));

    await seen.clear();
    expect(seen.history(), isEmpty);
  });

  test('the news list keeps entries the server no longer shows', () async {
    final t0 = DateTime(2026, 12, 15, 10);
    await seen.update([], checked: {'d', 'g'}, now: t0);
    final noticed = DateTime(2026, 12, 15, 14, 8);
    final entered = DateTime(2026, 12, 15, 14, 5);
    await seen.update(
      [homework(2), grade(9, entered)],
      checked: {'d', 'g'},
      now: noticed,
    );

    // Later the homework is past and gone from the dashboard.
    final feed = mergeFeed(
      [grade(9, entered)],
      seen.history(),
      seen.firstSeen(),
      now: DateTime(2026, 12, 20),
    );
    // Newest first: homework noticed 14:08, grade entered 14:05.
    expect(feed.map((e) => e.item.key), ['d:lessonHomework:2', 'g:9']);
    expect(feed[0].timeKind, FeedTime.firstSeen);
    expect(feed[0].time, noticed);
    expect(feed[1].timeKind, FeedTime.entered);
    expect(feed[1].time, entered);
    expect(feed[1].noticed, noticed);

    // Older than a year: dropped.
    expect(
      mergeFeed([], seen.history(), const {}, now: DateTime(2028, 1, 1)),
      isEmpty,
    );
  });
}

const fiveMinutes = Duration(minutes: 5);
