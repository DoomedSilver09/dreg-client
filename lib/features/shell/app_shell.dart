import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/school_host.dart';
import '../../core/theme.dart';
import '../../l10n/app_localizations.dart';
import '../auth/account_switcher.dart';
import '../auth/session.dart';
import 'destinations.dart';

/// Navigation frame around the signed-in pages.
///
/// - Wide windows (desktop, tablets in landscape): permanent navigation drawer.
/// - Phones: bottom bar with the primary sections plus "More", which opens
///   the drawer with everything else.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  /// Window width from which the drawer stays open.
  static const wideBreakpoint = 840.0;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  StatefulNavigationShell get _shell => widget.navigationShell;

  void _go(int branch) => _shell.goBranch(
    branch,
    // Tapping the current section again returns to its first page.
    initialLocation: branch == _shell.currentIndex,
  );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= AppShell.wideBreakpoint;
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            SizedBox(
              width: AppTheme.drawerWidth,
              // Square edges: it sits flush against the divider.
              child: Theme(
                data: Theme.of(context).copyWith(
                  drawerTheme: Theme.of(context).drawerTheme
                      .copyWith(shape: const RoundedRectangleBorder()),
                ),
                child: _Drawer(
                  selected: _shell.currentIndex,
                  onSelected: _go,
                  permanent: true,
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _shell),
          ],
        ),
      );
    }

    final l10n = AppLocalizations.of(context);
    final primary = [
      for (var i = 0; i < appDestinations.length; i++)
        if (appDestinations[i].primary) i,
    ];
    final barIndex = primary.indexOf(_shell.currentIndex);
    return Scaffold(
      key: _scaffoldKey,
      drawer: _Drawer(
        selected: _shell.currentIndex,
        onSelected: (i) {
          _scaffoldKey.currentState?.closeDrawer();
          _go(i);
        },
        permanent: false,
      ),
      body: _shell,
      bottomNavigationBar: NavigationBar(
        // Sections outside the bar highlight "More".
        selectedIndex: barIndex >= 0 ? barIndex : primary.length,
        onDestinationSelected: (i) => i < primary.length
            ? _go(primary[i])
            : _scaffoldKey.currentState?.openDrawer(),
        destinations: [
          for (final i in primary)
            NavigationDestination(
              icon: Icon(appDestinations[i].icon),
              selectedIcon: Icon(appDestinations[i].selectedIcon),
              label: appDestinations[i].label(l10n),
            ),
          NavigationDestination(
            icon: const Icon(Icons.menu),
            label: l10n.navMore,
          ),
        ],
      ),
    );
  }
}

class _Drawer extends ConsumerWidget {
  // Indicator width minus the 16 + 24 (icon) + 12 the drawer puts before the
  // label, minus 16 end padding.
  static const _labelWidth =
      AppTheme.drawerWidth - 2 * AppTheme.drawerTilePadding - 16 - 24 - 12 - 16;

  const _Drawer({
    required this.selected,
    required this.onSelected,
    required this.permanent,
  });

  final int selected;
  final ValueChanged<int> onSelected;
  final bool permanent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final theme = Theme.of(context);
    final name = session?.config.fullName ?? session?.account.username ?? '';

    void closeIfModal() {
      if (!permanent) Navigator.of(context).pop();
    }

    return NavigationDrawer(
      selectedIndex: selected,
      onDestinationSelected: onSelected,
      elevation: permanent ? 0 : null,
      children: [
        InkWell(
          key: const Key('drawer.accounts'),
          onTap: () {
            closeIfModal();
            showAccountSwitcher(context);
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 16, 16, 12),
            child: Row(
              children: [
                CircleAvatar(
                  child: Text(name.isEmpty ? '?' : name.characters.first),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: theme.textTheme.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (session != null)
                        Text(
                          SchoolHost.shortName(session.account.host),
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                Icon(
                  Icons.unfold_more,
                  semanticLabel: l10n.accounts,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        const Divider(indent: 28, endIndent: 28),
        for (final d in appDestinations)
          NavigationDrawerDestination(
            icon: Icon(d.icon),
            selectedIcon: Icon(d.selectedIcon),
            // The drawer lays labels out in a plain Row (no Flexible), so long
            // labels or large text sizes would overflow. Give them a fixed
            // width and ellipsize instead.
            label: SizedBox(
              width: _labelWidth,
              child: Text(
                d.label(l10n),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        const Divider(indent: 28, endIndent: 28),
        // Actions rather than destinations, styled to line up with them.
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.drawerTilePadding,
          ),
          child: ListTileTheme(
            data: ListTileThemeData(
              shape: const StadiumBorder(),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              horizontalTitleGap: 12,
              minLeadingWidth: 24,
              titleTextStyle: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              iconColor: theme.colorScheme.onSurfaceVariant,
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: Text(l10n.navSettings),
                  onTap: () {
                    closeIfModal();
                    context.push('/settings');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: Text(l10n.signOut),
                  onTap: () {
                    closeIfModal();
                    ref.read(sessionProvider.notifier).signOut();
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
