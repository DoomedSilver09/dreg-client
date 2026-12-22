import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../shell/page_scaffold.dart';
import '../sync/sync_controller.dart';
import '../sync/whats_new.dart';
import 'news_feed.dart';

/// What's new, and when teachers entered it.
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(syncControllerProvider.notifier).markSeen(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final feed = ref.watch(newsFeedProvider);
    // Keep the badge at zero while this page is open.
    ref.listen(syncControllerProvider.select((s) => s.unseen), (_, n) {
      if (n > 0) ref.read(syncControllerProvider.notifier).markSeen();
    });
    return PageScaffold(
      title: l10n.navNotifications,
      body: AsyncBody(
        value: feed,
        onRetry: () => ref.invalidate(newsFeedProvider),
        data: (entries) => RefreshIndicator(
          onRefresh: () async {
            await ref.read(syncControllerProvider.notifier).syncNow();
            ref.invalidate(newsFeedProvider);
            await ref.read(newsFeedProvider.future);
          },
          child: _Feed(entries: entries),
        ),
      ),
    );
  }
}

/// Filter chips of the news page.
enum NewsFilter { all, grades, school, messages, absences }

bool newsFilterMatches(NewsFilter f, NewsKind k) => switch (f) {
  NewsFilter.all => true,
  NewsFilter.grades => k == NewsKind.grade || k == NewsKind.observation,
  NewsFilter.school =>
    k == NewsKind.test ||
        k == NewsKind.homework ||
        k == NewsKind.reminder ||
        k == NewsKind.mensa,
  NewsFilter.messages => k == NewsKind.message || k == NewsKind.other,
  NewsFilter.absences => k == NewsKind.absence,
};

class _Feed extends StatefulWidget {
  const _Feed({required this.entries});

  final List<FeedEntry> entries;

  @override
  State<_Feed> createState() => _FeedState();
}

class _FeedState extends State<_Feed> {
  NewsFilter _filter = NewsFilter.all;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final entries = [
      for (final e in widget.entries)
        if (newsFilterMatches(_filter, e.item.kind)) e,
    ];
    final chips = MaxWidth(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(
          children: [
            for (final f in NewsFilter.values)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  key: Key('news.filter.${f.name}'),
                  label: Text(switch (f) {
                    NewsFilter.all => l10n.newsFilterAll,
                    NewsFilter.grades => l10n.newsFilterGrades,
                    NewsFilter.school => l10n.newsFilterSchool,
                    NewsFilter.messages => l10n.newsFilterMessages,
                    NewsFilter.absences => l10n.newsFilterAbsences,
                  }),
                  selected: _filter == f,
                  onSelected: (_) => setState(() => _filter = f),
                ),
              ),
          ],
        ),
      ),
    );
    final theme = Theme.of(context);
    final note = Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Text(
        l10n.newsExplain,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
    if (entries.isEmpty) {
      return ListView(
        children: [
          if (widget.entries.isNotEmpty) chips,
          SizedBox(
            height: 260,
            child: EmptyView(
              icon: Icons.notifications_none,
              text: l10n.newsEmpty,
            ),
          ),
          MaxWidth(child: note),
        ],
      );
    }
    final children = <Widget>[chips];
    DateTime? day;
    for (final e in entries) {
      if (day == null || !isSameDay(day, e.time)) {
        day = e.time;
        children.add(
          MaxWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                dayHeading(l10n, e.time),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),
        );
      }
      children.add(MaxWidth(child: _EntryTile(entry: e)));
    }
    children.add(MaxWidth(child: note));
    return ListView(children: children);
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry});

  final FeedEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final i = entry.item;
    final time = DateFormat.Hm(l10n.localeName).format(entry.time);
    final when = switch (entry.timeKind) {
      FeedTime.entered => l10n.newsEnteredAt(time),
      FeedTime.sent => l10n.newsSentAt(time),
      FeedTime.firstSeen => l10n.newsFirstSeenAt(time),
    };
    // Grades: also when the app noticed them, if that was later.
    final noticed = entry.noticed;
    final late =
        entry.timeKind == FeedTime.entered &&
        noticed != null &&
        noticed.difference(entry.time).inMinutes >= 1;
    final (icon, color) = switch (i.kind) {
      NewsKind.grade => (Icons.grade_outlined, scheme.primaryContainer),
      NewsKind.observation => (
        Icons.visibility_outlined,
        scheme.surfaceContainerHighest,
      ),
      NewsKind.test => (Icons.assignment_late_outlined, scheme.errorContainer),
      NewsKind.homework => (
        Icons.menu_book_outlined,
        scheme.secondaryContainer,
      ),
      NewsKind.message => (Icons.mail_outline, scheme.tertiaryContainer),
      NewsKind.absence => (
        Icons.event_busy_outlined,
        scheme.surfaceContainerHighest,
      ),
      NewsKind.reminder => (Icons.alarm, scheme.errorContainer),
      NewsKind.mensa => (Icons.restaurant, scheme.tertiaryContainer),
      NewsKind.other => (
        Icons.notifications_none,
        scheme.surfaceContainerHighest,
      ),
    };
    final lines = [
      if (i.subject != null) i.text,
      ?i.detail,
      if (i.due != null) l10n.newsDue(shortDate(l10n, i.due!)),
      if (late)
        '$when, ${l10n.newsNoticedAt(dayAndTime(l10n, noticed))}'
      else
        when,
    ];
    return ListTile(
      leading: CircleAvatar(backgroundColor: color, child: Icon(icon)),
      title: Text(i.subject ?? i.text),
      subtitle: Text(
        lines.join(' · '),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: lines.length > 2,
      onTap: () => context.go(i.route),
    );
  }
}
