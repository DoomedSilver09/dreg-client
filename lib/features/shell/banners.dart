import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../auth/session.dart';
import '../settings/update.dart';
import '../settings/update_flow.dart';

/// The non-blocking banners shown on top of every page.
class AppBanners extends StatelessWidget {
  const AppBanners({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [UpdateBanner(), DemoBanner()],
  );
}

/// "Version x is available" with a download button.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(updateProvider).value;
    final dismissed = ref.watch(updateDismissedProvider);
    if (info == null || dismissed) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return MaterialBanner(
      leading: const Icon(Icons.system_update),
      content: Text(l10n.updateAvailable(info.version)),
      actions: [
        TextButton(
          onPressed: () => ref.read(updateDismissedProvider.notifier).dismiss(),
          child: Text(l10n.updateLater),
        ),
        TextButton(
          onPressed: () => startUpdate(context, info),
          child: Text(updateLabel(l10n, info)),
        ),
      ],
    );
  }
}

/// Reminds the user that the demo shows made-up data.
class DemoBanner extends ConsumerWidget {
  const DemoBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDemo = ref.watch(sessionProvider.select((s) => s?.isDemo ?? false));
    if (!isDemo) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(
              Icons.science_outlined,
              size: 18,
              color: scheme.onTertiaryContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                AppLocalizations.of(context).demoBanner,
                style: TextStyle(color: scheme.onTertiaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
