import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets/design_art.dart';
import '../../l10n/app_localizations.dart';
import '../auth/account_look.dart';
import '../auth/account_switcher.dart';
import 'banners.dart';

/// Scaffold for every top-level page: app bar, global banners (update
/// available, demo mode) right below it, then the page body. With several
/// saved accounts the app bar shows whose data this is, and switches.
class PageScaffold extends ConsumerWidget {
  const PageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.floatingActionButton,
  });

  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final multiple = ref.watch(multipleAccountsProvider);
    final account = multiple ? ref.watch(currentAccountProvider) : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        bottom: DesignDecor.of(context) == AppDesign.classic
            ? null
            : const DesignEdge(),
        actions: [
          ...?actions,
          if (account != null)
            IconButton(
              key: const Key('appbar.account'),
              tooltip: AppLocalizations.of(context)
                  .accountSwitchTooltip(account.label),
              icon: AccountAvatar(account, radius: 14),
              onPressed: () => showAccountSwitcher(context),
            ),
        ],
      ),
      floatingActionButton: floatingActionButton,
      body: Column(
        children: [
          const AppBanners(),
          Expanded(child: body),
        ],
      ),
    );
  }
}
