import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/date_shift.dart';
import '../../core/format.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../shell/app_shell.dart';
import '../shell/page_scaffold.dart';
import 'calendar_models.dart';
import 'calendar_providers.dart';
import 'tests_list.dart';

/// Week timetable. Swipe (or use the arrows) to change the week; weeks are
/// only fetched when shown and stay cached afterwards.
class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});

  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  // Page index _origin is the current school week (next week on weekends);
  // pages left/right are earlier or later weeks.
  static const _origin = 5000;
  final _pages = PageController(initialPage: _origin);
  final _thisMonday = currentSchoolWeek(DateTime.now());
  int _page = _origin;
  bool _tests = false;
  bool _grid = false;

  DateTime _mondayFor(int page) =>
      _thisMonday.add(Duration(days: 7 * (page - _origin)));

  void _go(int page) => _pages.animateToPage(
    page,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final monday = _mondayFor(_page);
    final friday = monday.add(const Duration(days: 4));
    final range =
        '${DateFormat.MMMd(l10n.localeName).format(monday)} – '
        '${DateFormat.yMMMd(l10n.localeName).format(friday)}';

    final wide = MediaQuery.sizeOf(context).width >= AppShell.wideBreakpoint;
    final mode = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: SegmentedButton<bool>(
        key: const Key('calendar.mode'),
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: false, label: Text(l10n.navCalendar)),
          ButtonSegment(value: true, label: Text(l10n.testsTab)),
        ],
        selected: {_tests},
        onSelectionChanged: (s) => setState(() => _tests = s.first),
      ),
    );
    if (_tests) {
      return PageScaffold(
        title: l10n.navCalendar,
        body: Column(
          children: [
            mode,
            const Expanded(child: TestsList()),
          ],
        ),
      );
    }
    return PageScaffold(
      title: l10n.navCalendar,
      actions: [
        if (!wide)
          IconButton(
            key: const Key('calendar.grid'),
            tooltip: _grid ? l10n.calendarListView : l10n.calendarWeekView,
            icon: Icon(
              _grid ? Icons.view_agenda_outlined : Icons.view_week_outlined,
            ),
            onPressed: () => setState(() => _grid = !_grid),
          ),
        if (_page != _origin)
          IconButton(
            tooltip: l10n.calendarThisWeek,
            icon: const Icon(Icons.today),
            onPressed: () => _go(_origin),
          ),
      ],
      body: Column(
        children: [
          mode,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                IconButton(
                  tooltip: l10n.calendarPreviousWeek,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _go(_page - 1),
                ),
                Expanded(
                  child: Text(
                    range,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: l10n.calendarNextWeek,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => _go(_page + 1),
                ),
              ],
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pages,
              onPageChanged: (p) => setState(() => _page = p),
              itemBuilder: (context, page) =>
                  _WeekView(monday: _mondayFor(page), grid: _grid),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekView extends ConsumerWidget {
  const _WeekView({required this.monday, this.grid = false});

  final DateTime monday;
  final bool grid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final week = ref.watch(calendarWeekProvider(monday));
    final wide = MediaQuery.sizeOf(context).width >= AppShell.wideBreakpoint;
    return AsyncBody(
      value: week,
      onRetry: () => ref.invalidate(calendarWeekProvider(monday)),
      data: (w) {
        final days = w.days.where((d) => d.lessons.isNotEmpty).toList();
        final body = days.isEmpty
            ? ListView(
                children: [
                  SizedBox(
                    height: 300,
                    child: EmptyView(
                      icon: Icons.beach_access_outlined,
                      text: l10n.calendarEmpty,
                    ),
                  ),
                ],
              )
            : wide || grid
            ? _WeekGrid(days: w.days)
            : _DayList(days: days);
        return RefreshIndicator(
          onRefresh: () => refreshWithSnack(
            context,
            ref.read(calendarWeekProvider(monday).notifier).refresh,
          ),
          child: body,
        );
      },
    );
  }
}

/// Phones: one section per day.
class _DayList extends StatelessWidget {
  const _DayList({required this.days});

  final List<CalendarDay> days;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        for (final day in days) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              dayHeading(l10n, day.date),
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          for (final lesson in day.lessons)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              child: ListTile(
                leading: _HourLabel(lesson: lesson),
                title: Text(lesson.subject),
                subtitle: Text(
                  [
                    lesson.teachers.join(', '),
                    lesson.rooms.join(', '),
                  ].where((s) => s.isNotEmpty).join(' · '),
                ),
                trailing: _Badges(lesson: lesson),
                onTap: () => _showLesson(context, day.date, lesson),
              ),
            ),
        ],
      ],
    );
  }
}

/// Wide windows: Monday–Friday (and Saturday if it has lessons) side by side.
class _WeekGrid extends StatelessWidget {
  const _WeekGrid({required this.days});

  final List<CalendarDay> days;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final shown = days
        .where((d) => d.date.weekday <= DateTime.friday || d.lessons.isNotEmpty)
        .toList();
    final today = DateTime.now();
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final day in shown)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: isSameDay(day.date, today)
                              ? theme.colorScheme.primaryContainer
                              : null,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          DateFormat.MMMEd(l10n.localeName).format(day.date),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (final lesson in day.lessons)
                        Card(
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _showLesson(context, day.date, lesson),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        _hours(lesson),
                                        style: theme.textTheme.labelSmall,
                                      ),
                                      const Spacer(),
                                      _Badges(lesson: lesson, small: true),
                                    ],
                                  ),
                                  Text(
                                    lesson.subject,
                                    style: theme.textTheme.titleSmall,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (lesson.rooms.isNotEmpty)
                                    Text(
                                      lesson.rooms.join(', '),
                                      style: theme.textTheme.bodySmall,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

String _hours(Lesson l) => [
  l.fromHour == l.toHour ? '${l.fromHour}.' : '${l.fromHour}.–${l.toHour}.',
  if (l.start != null) clockTime(l.start!),
].join('  ');

class _HourLabel extends StatelessWidget {
  const _HourLabel({required this.lesson});

  final Lesson lesson;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Shrinks instead of overflowing with large text sizes or "10.–11.".
    return SizedBox(
      width: 56,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              lesson.fromHour == lesson.toHour
                  ? '${lesson.fromHour}.'
                  : '${lesson.fromHour}.–${lesson.toHour}.',
              maxLines: 1,
              style: theme.textTheme.titleMedium,
            ),
            if (lesson.start != null)
              Text(
                clockTime(lesson.start!),
                maxLines: 1,
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }
}

class _Badges extends StatelessWidget {
  const _Badges({required this.lesson, this.small = false});

  final Lesson lesson;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final size = small ? 16.0 : 22.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (lesson.hasTest)
          Tooltip(
            message: l10n.calendarTest,
            child: Icon(Icons.assignment_late, size: size, color: scheme.error),
          ),
        if (lesson.homework.isNotEmpty || lesson.exams.any((e) => !e.isTest))
          Tooltip(
            message: l10n.calendarHomework,
            child: Icon(Icons.menu_book_outlined, size: size),
          ),
      ],
    );
  }
}

void _showLesson(BuildContext context, DateTime date, Lesson lesson) {
  final l10n = AppLocalizations.of(context);
  final theme = Theme.of(context);
  final time = [
    if (lesson.start != null) clockTime(lesson.start!),
    if (lesson.end != null) clockTime(lesson.end!),
  ].join(' – ');

  Widget section(String title, List<LessonTask> tasks, IconData icon) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 12),
      Text(title, style: theme.textTheme.titleSmall),
      for (final t in tasks)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon),
          title: Text(t.name),
          subtitle: t.typeName == null ? null : Text(t.typeName!),
        ),
    ],
  );

  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(lesson.subject, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              '${dayHeading(l10n, date)} · ${_hours(lesson)}'
              '${time.isEmpty ? '' : ' · $time'}',
            ),
            if (lesson.teachers.isNotEmpty)
              Text('${l10n.calendarTeachers}: ${lesson.teachers.join(', ')}'),
            if (lesson.rooms.isNotEmpty)
              Text('${l10n.calendarRooms}: ${lesson.rooms.join(', ')}'),
            if (lesson.note != null) ...[
              const SizedBox(height: 8),
              Text(lesson.note!),
            ],
            if (lesson.exams.isNotEmpty)
              section(
                l10n.calendarTestsAndHomework,
                lesson.exams,
                Icons.assignment_outlined,
              ),
            if (lesson.homework.isNotEmpty)
              section(
                l10n.calendarHomework,
                lesson.homework,
                Icons.menu_book_outlined,
              ),
            if (lesson.contents.isNotEmpty)
              section(
                l10n.calendarContents,
                lesson.contents,
                Icons.notes_outlined,
              ),
          ],
        ),
      ),
    ),
  );
}
