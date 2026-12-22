import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets/design_art.dart';
import '../../l10n/app_localizations.dart';
import '../auth/account_look.dart';
import '../auth/session.dart';
import 'dashboard_providers.dart';

/// The top of the dashboard in the Jordan and Zion designs: the painted
/// scene with a greeting, today's date and what is open this week.
class DashboardHero extends ConsumerWidget {
  const DashboardHero({super.key, this.now});

  /// For tests.
  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (DesignDecor.of(context) == AppDesign.classic) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = this.now ?? DateTime.now();
    final account = ref.watch(currentAccountProvider);
    final fullName = ref.watch(
      sessionProvider.select((s) => s?.config.fullName),
    );
    final name = account?.nickname ?? fullName ?? account?.username ?? '';
    final greeting = switch (now.hour) {
      < 11 => l10n.heroMorning(name),
      < 18 => l10n.heroDay(name),
      _ => l10n.heroEvening(name),
    };

    // Open homework, tests and reminders of the next 7 days.
    final week = now.add(const Duration(days: 7));
    final items = [
      for (final day in ref.watch(dashboardProvider(true)).value ?? const [])
        if (!day.date.isAfter(week))
          for (final i in day.items)
            if (!i.checked) i,
    ];
    final tests = items.where((i) => i.isTest).length;
    final wide = MediaQuery.sizeOf(context).width >= 700;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radius + 4),
        // At least this tall; grows with large text sizes.
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: wide ? 176 : 148),
          child: Stack(
            children: [
              const Positioned.fill(child: DesignArt()),
              // Keeps the text readable over the painting.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      stops: const [0, .55, .85],
                      colors: [
                        scheme.surface.withValues(alpha: .88),
                        scheme.surface.withValues(alpha: .55),
                        scheme.surface.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                // The right part stays free for the sun or moon.
                padding: EdgeInsetsDirectional.fromSTEB(
                  20,
                  16,
                  wide ? 140 : 72,
                  16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      greeting,
                      key: const Key('hero.greeting'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style:
                          (wide
                                  ? theme.textTheme.headlineMedium
                                  : theme.textTheme.titleLarge)
                              ?.copyWith(color: scheme.onSurface),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      DateFormat.MMMMEEEEd(l10n.localeName).format(now),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _Pill(
                          icon: Icons.checklist_rounded,
                          text: l10n.heroOpen(items.length),
                          color: scheme.primaryContainer,
                          onColor: scheme.onPrimaryContainer,
                        ),
                        if (tests > 0)
                          _Pill(
                            icon: Icons.assignment_late_outlined,
                            text: l10n.heroTests(tests),
                            color: scheme.tertiaryContainer,
                            onColor: scheme.onTertiaryContainer,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.text,
    required this.color,
    required this.onColor,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: .92),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: onColor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: onColor),
            ),
          ),
        ],
      ),
    ),
  );
}
