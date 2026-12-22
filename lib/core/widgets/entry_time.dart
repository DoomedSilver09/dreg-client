import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../format.dart';

/// "🕑 Eingetragen Di., 16.12., 14:05" under an entry. Without the
/// teacher's time, [seen] (when the app first noticed it) is shown instead,
/// marked as such.
class EntryTime extends StatelessWidget {
  const EntryTime({super.key, this.entered, this.seen});

  final DateTime? entered;
  final DateTime? seen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final entered = this.entered;
    final seen = this.seen;
    if (entered == null && seen == null) return const SizedBox.shrink();
    final text = entered != null
        ? l10n.entryEntered(dayAndTime(l10n, entered))
        : l10n.entrySeen(dayAndTime(l10n, seen!));
    final color = entered != null
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    final row = Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            entered != null ? Icons.schedule : Icons.visibility_outlined,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: theme.textTheme.labelMedium?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
    return entered != null
        ? row
        : Tooltip(message: l10n.entrySeenExplained, child: row);
  }
}
