import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/sync/sync_controller.dart';
import '../../l10n/app_localizations.dart';
import '../format.dart';
import '../net_status.dart';

/// "Offline · last synced …" with a retry button, while the school server
/// cannot be reached. Pages keep showing their offline copy meanwhile.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(netStatusProvider);
    if (!status.offline) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final last = status.lastOnline;
    final running = ref.watch(syncControllerProvider.select((s) => s.running));
    return Material(
      key: const Key('offline.banner'),
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        child: Row(
          children: [
            Icon(Icons.cloud_off, size: 20, color: scheme.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                last == null
                    ? l10n.offlineBanner
                    : l10n.offlineBannerSince(dayAndTime(l10n, last)),
                style: TextStyle(color: scheme.onSecondaryContainer),
              ),
            ),
            TextButton(
              onPressed: running
                  ? null
                  : () => ref.read(syncControllerProvider.notifier).syncNow(),
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}
