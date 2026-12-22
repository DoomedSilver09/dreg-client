import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../auth/account_switcher.dart';
import '../auth/session.dart';
import 'app_shell.dart';
import 'destinations.dart';
import 'page_scaffold.dart';

/// Everything that is not in the sidebar (on phones: not in the bottom
/// bar), plus settings and accounts.
class MorePage extends ConsumerWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= AppShell.wideBreakpoint;
    final pages = [
      for (final d in appDestinations)
        if (d.path != '/more' && !(wide ? d.sidebar : d.primary)) d,
    ];
    return PageScaffold(
      title: l10n.navMore,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
        children: [
          MaxWidth(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: GridView.extent(
                maxCrossAxisExtent: 180,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.35,
                children: [
                  for (final d in pages)
                    Card(
                      key: Key('more.${d.path.substring(1)}'),
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => context.go(d.path),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              CircleAvatar(
                                backgroundColor:
                                    theme.colorScheme.primaryContainer,
                                foregroundColor:
                                    theme.colorScheme.onPrimaryContainer,
                                child: Icon(d.icon),
                              ),
                              Text(
                                d.label(l10n),
                                style: theme.textTheme.titleSmall,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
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
          const SizedBox(height: 12),
          MaxWidth(
            child: Card(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.settings_outlined),
                    title: Text(l10n.navSettings),
                    onTap: () => context.push('/settings'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.switch_account_outlined),
                    title: Text(l10n.accounts),
                    onTap: () => showAccountSwitcher(context),
                  ),
                  ListTile(
                    leading: const Icon(Icons.logout),
                    title: Text(l10n.signOut),
                    onTap: () => ref.read(sessionProvider.notifier).signOut(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
