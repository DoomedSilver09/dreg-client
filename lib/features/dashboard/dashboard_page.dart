import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets/async_body.dart';
import '../../core/widgets/entry_time.dart';
import '../../l10n/app_localizations.dart';
import '../grades/grade_math.dart';
import '../shell/page_scaffold.dart';
import '../sync/sync_controller.dart';
import 'dashboard_hero.dart';
import 'countdowns.dart';
import 'study_plan.dart';
import 'dashboard_models.dart';
import 'dashboard_providers.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  bool _upcoming = true;

  DashboardController get _controller =>
      ref.read(dashboardProvider(_upcoming).notifier);

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _refresh() async {
    try {
      await _controller.refresh();
    } on Object catch (e) {
      if (mounted) _snack(describeError(AppLocalizations.of(context), e));
    }
  }

  Future<void> _toggle(DashboardItem item, bool checked) async {
    try {
      await _controller.setChecked(item, checked);
    } on Object catch (e) {
      if (mounted) _snack(describeError(AppLocalizations.of(context), e));
    }
  }

  Future<void> _delete(DashboardItem item) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.reminderDeleteTitle),
        content: Text(item.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _controller.delete(item);
    } on Object catch (e) {
      if (mounted) _snack(describeError(l10n, e));
    }
  }

  Future<void> _add() async {
    final l10n = AppLocalizations.of(context);
    final result = await showDialog<({DateTime date, String text})>(
      context: context,
      builder: (_) => const _ReminderDialog(),
    );
    if (result == null) return;
    try {
      await addReminder(ref, result.date, result.text);
    } on Object catch (e) {
      if (mounted) _snack(describeError(l10n, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final days = ref.watch(dashboardProvider(_upcoming));
    return PageScaffold(
      title: l10n.navDashboard,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(l10n.reminderAdd),
      ),
      body: Column(
        children: [
          const DashboardHero(),
          if (_upcoming) const CountdownRow(),
          if (_upcoming) const StudyPlanCard(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: true, label: Text(l10n.dashboardUpcoming)),
                ButtonSegment(value: false, label: Text(l10n.dashboardPast)),
              ],
              selected: {_upcoming},
              onSelectionChanged: (s) => setState(() => _upcoming = s.first),
            ),
          ),
          Expanded(
            child: AsyncBody(
              value: days,
              onRetry: () => ref.invalidate(dashboardProvider(_upcoming)),
              data: (days) => RefreshIndicator(
                onRefresh: _refresh,
                child: _DayList(
                  days: days,
                  onToggle: _toggle,
                  onDelete: _delete,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayList extends StatelessWidget {
  const _DayList({
    required this.days,
    required this.onToggle,
    required this.onDelete,
  });

  final List<DashboardDay> days;
  final void Function(DashboardItem, bool) onToggle;
  final void Function(DashboardItem) onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final nonEmpty = days.where((d) => d.items.isNotEmpty).toList();
    if (nonEmpty.isEmpty) {
      // Still scrollable so pull-to-refresh works.
      return ListView(
        children: [
          SizedBox(
            height: 300,
            child: EmptyView(
              icon: Icons.event_available,
              text: l10n.dashboardEmpty,
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        for (final day in nonEmpty)
          MaxWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(
                    dayHeading(l10n, day.date),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                for (final item in day.items)
                  _ItemCard(
                    item: item,
                    onToggle: (v) => onToggle(item, v),
                    onDelete: () => onDelete(item),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ItemCard extends ConsumerWidget {
  const _ItemCard({
    required this.item,
    required this.onToggle,
    required this.onDelete,
  });

  final DashboardItem item;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final done = item.checked;
    // The server sends no entry time for homework and tests; show when the
    // app first noticed it (only for items that appeared after the first sync).
    final seen = ref.watch(
      firstSeenProvider.select((m) => m['d:${item.type.name}:${item.id}']),
    );
    final subtitle = [item.subject, item.subtitle].nonNulls.join(' · ');
    final hasTime = item.enteredAt != null || seen != null;

    final Widget leading = switch (item.type) {
      DashboardItemType.grade => CircleAvatar(
        backgroundColor: scheme.primaryContainer,
        child: Text(
          asGradeLabel(item.grade),
          style: TextStyle(color: scheme.onPrimaryContainer),
        ),
      ),
      _ when item.isTest || item.warning => CircleAvatar(
        backgroundColor: scheme.errorContainer,
        child: Icon(Icons.assignment_late, color: scheme.onErrorContainer),
      ),
      DashboardItemType.reminder => const CircleAvatar(
        child: Icon(Icons.push_pin_outlined),
      ),
      DashboardItemType.observation => const CircleAvatar(
        child: Icon(Icons.visibility_outlined),
      ),
      _ => const CircleAvatar(child: Icon(Icons.menu_book_outlined)),
    };

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: leading,
        title: Text(
          item.title,
          style: done
              ? TextStyle(
                  decoration: TextDecoration.lineThrough,
                  color: scheme.outline,
                )
              : null,
        ),
        subtitle: subtitle.isEmpty && !hasTime
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (subtitle.isNotEmpty) Text(subtitle),
                  if (hasTime) EntryTime(entered: item.enteredAt, seen: seen),
                ],
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (item.deletable)
              IconButton(
                tooltip: l10n.delete,
                icon: const Icon(Icons.delete_outline),
                onPressed: onDelete,
              ),
            if (item.checkable)
              Checkbox(
                value: done,
                semanticLabel: l10n.markDone,
                onChanged: (v) => onToggle(v ?? false),
              ),
          ],
        ),
      ),
    );
  }
}

/// "8.50" → "8½"; unknown formats are shown as sent.
String asGradeLabel(String? raw) {
  final value = double.tryParse(raw ?? '');
  return value == null ? (raw ?? '?') : formatGrade(value);
}

class _ReminderDialog extends StatefulWidget {
  const _ReminderDialog();

  @override
  State<_ReminderDialog> createState() => _ReminderDialogState();
}

class _ReminderDialogState extends State<_ReminderDialog> {
  final _text = TextEditingController();
  late DateTime _date = DateTime.now().add(const Duration(days: 1));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _submit() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    Navigator.pop(context, (date: _date, text: text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.reminderAdd),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _text,
            autofocus: true,
            maxLines: 3,
            minLines: 1,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(labelText: l10n.reminderText),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(dayHeading(l10n, _date)),
            onTap: _pickDate,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        ListenableBuilder(
          listenable: _text,
          builder: (context, _) => FilledButton(
            onPressed: _text.text.trim().isEmpty ? null : _submit,
            child: Text(l10n.save),
          ),
        ),
      ],
    );
  }
}
