import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/school_host.dart';
import '../../core/theme.dart';
import '../../core/widgets/design_art.dart';
import '../../l10n/app_localizations.dart';
import '../home_widgets/home_widgets.dart';
import '../auth/account_look.dart';
import '../auth/account_switcher.dart';
import '../../core/widgets/offline_banner.dart';
import '../auth/session.dart';
import '../sync/sync_controller.dart';
import '../sync/system_notifications.dart';
import '../calendar/phone_calendar.dart';
import '../dashboard/dashboard_providers.dart';
import 'destinations.dart';

/// Navigation frame around the signed-in pages.
///
/// - Wide windows (desktop, tablets in landscape): permanent navigation drawer.
/// - Phones: bottom bar with the primary sections plus "More", which opens
///   the drawer with everything else.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  /// Window width from which the drawer stays open.
  static const wideBreakpoint = 840.0;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  StreamSubscription<String>? _widgetLaunches;

  @override
  void dispose() {
    _widgetLaunches?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Tapping a home-screen widget opens its page.
    _widgetLaunches = ref.read(homeWidgetsProvider).launches().listen((route) {
      if (mounted) GoRouter.of(context).go(route);
    });
    // Tapping a notification opens the matching page.
    final sink = ref.read(notificationSinkProvider);
    if (sink is SystemNotifications) {
      sink.onTap = (route) {
        if (mounted) unawaited(openRouteForAccount(context, ref, route));
      };
      sink.launchRoute().then((route) {
        if (route != null && mounted) {
          unawaited(openRouteForAccount(context, ref, route));
        }
      });
    }
  }

  StatefulNavigationShell get _shell => widget.navigationShell;

  void _go(int branch) => _shell.goBranch(
    branch,
    // Tapping the current section again returns to its first page.
    initialLocation: branch == _shell.currentIndex,
  );

  @override
  Widget build(BuildContext context) {
    // Watching keeps the automatic refresh running while signed in.
    final unseen = ref.watch(syncControllerProvider.select((s) => s.unseen));
    // Phone calendar (opt-in): follows the upcoming overview.
    if (ref.watch(phoneCalendarSyncProvider)) {
      ref.listen(dashboardProvider(true), (_, next) {
        if (next.value case final days?) {
          ref
              .read(phoneCalendarSyncProvider.notifier)
              .push(days, AppLocalizations.of(context).phoneCalendarName);
        }
      });
    }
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
            Expanded(
              child: Column(
                children: [
                  Expanded(child: _shell),
                  const OfflineBanner(),
                ],
              ),
            ),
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
    final more = moreBranch;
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
      body: Column(
        children: [
          Expanded(child: _shell),
          const OfflineBanner(),
        ],
      ),
      bottomNavigationBar: _DesignedBar(
        child: NavigationBar(
          // Sections outside the bar highlight "More".
          selectedIndex: barIndex >= 0 ? barIndex : primary.length,
          onDestinationSelected: (i) =>
              _go(i < primary.length ? primary[i] : more),
          destinations: [
            for (final i in primary)
              NavigationDestination(
                icon: Icon(appDestinations[i].icon),
                selectedIcon: Icon(appDestinations[i].selectedIcon),
                label: appDestinations[i].label(l10n),
              ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: unseen > 0,
                label: Text('$unseen'),
                child: const Icon(Icons.menu),
              ),
              label: l10n.navMore,
            ),
          ],
        ),
      ),
    );
  }
}

/// The phone's bottom bar; in the Jordan and Zion designs with a wavy (or
/// battlemented) top edge.
class _DesignedBar extends StatelessWidget {
  const _DesignedBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final design = DesignDecor.of(context);
    if (design == AppDesign.classic) return child;
    final color =
        Theme.of(context).navigationBarTheme.backgroundColor ??
        Theme.of(context).colorScheme.surfaceContainer;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: CustomPaint(
            size: const Size.fromHeight(12),
            painter: _BarTopPainter(design, color),
          ),
        ),
        child,
      ],
    );
  }
}

class _BarTopPainter extends CustomPainter {
  const _BarTopPainter(this.design, this.color);

  final AppDesign design;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()..moveTo(0, size.height);
    if (design == AppDesign.jordan) {
      for (var x = 0.0; x <= size.width; x += 4) {
        p.lineTo(x, size.height * .55 + math.sin(x / 38) * size.height * .4);
      }
    } else {
      for (var x = 0.0; x < size.width; x += 24) {
        p
          ..lineTo(x, size.height * .45)
          ..lineTo(x + 12, size.height * .45)
          ..lineTo(x + 12, 0)
          ..lineTo(math.min(x + 24, size.width), 0);
      }
    }
    p
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BarTopPainter old) =>
      old.design != design || old.color != color;
}

/// In the Jordan and Zion designs the drawer shows the landscape at its
/// foot (the river, or the city on its hill).
class _DrawerFrame extends StatelessWidget {
  const _DrawerFrame({required this.permanent, required this.child});

  final bool permanent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: AppTheme.drawerWidth,
      child: ClipRRect(
        borderRadius: permanent
            ? BorderRadius.zero
            : BorderRadiusDirectional.horizontal(end: const Radius.circular(24))
                  .resolve(Directionality.of(context)),
        child: Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(color: scheme.surfaceContainerLow),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 200,
              child: DesignArt(sky: false),
            ),
            child,
          ],
        ),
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
    final account = ref.watch(currentAccountProvider);
    final name =
        account?.nickname ??
        session?.config.fullName ??
        session?.account.username ??
        '';
    final unseen = ref.watch(syncControllerProvider.select((s) => s.unseen));

    void closeIfModal() {
      if (!permanent) Navigator.of(context).pop();
    }

    final designed = DesignDecor.of(context) != AppDesign.classic;
    // Only the main sections; the rest is on "More" (highlighted then).
    final shown = [
      for (var i = 0; i < appDestinations.length; i++)
        if (appDestinations[i].sidebar) i,
    ];
    final at = shown.indexOf(selected);
    final drawer = NavigationDrawer(
      selectedIndex: at >= 0 ? at : shown.indexOf(moreBranch),
      onDestinationSelected: (i) => onSelected(shown[i]),
      elevation: permanent || designed ? 0 : null,
      backgroundColor: designed ? Colors.transparent : null,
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
                AccountAvatar(account),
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
        for (final d in [for (final i in shown) appDestinations[i]])
          NavigationDrawerDestination(
            icon: _badged(d, Icon(d.icon), unseen),
            selectedIcon: _badged(d, Icon(d.selectedIcon), unseen),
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
        // Room for the landscape at the foot of the drawer.
        if (designed) const SizedBox(height: 120),
      ],
    );
    return designed
        ? _DrawerFrame(permanent: permanent, child: drawer)
        : drawer;
  }
}

/// The news section gets a badge with the number of new entries.
Widget _badged(AppDestination d, Widget icon, int unseen) =>
    d.path == '/notifications' && unseen > 0
    ? Badge(label: Text('$unseen'), child: icon)
    : icon;
