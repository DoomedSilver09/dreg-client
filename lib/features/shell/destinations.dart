import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../absences/absences_page.dart';
import '../calculator/calculator_page.dart';
import '../certificate/certificate.dart';
import '../classbook/classbook.dart';
import '../classbook/materials.dart';
import '../export/export_page.dart';
import '../calendar/calendar_page.dart';
import '../dashboard/dashboard_page.dart';
import '../grades/grades_page.dart';
import '../messages/messages_page.dart';
import '../notifications/notifications_page.dart';
import '../profile/profile_page.dart';
import 'more_page.dart';

/// A top-level section of the signed-in app.
class AppDestination {
  const AppDestination({
    required this.path,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.page,
    this.primary = false,
    this.sidebar = false,
  });

  final String path;
  final IconData icon;
  final IconData selectedIcon;
  final String Function(AppLocalizations l10n) label;
  final Widget page;

  /// Shown in the bottom bar on phones.
  final bool primary;

  /// Shown in the sidebar; the others are on the "More" page.
  final bool sidebar;
}

/// Order matters: it is the branch order of the shell route.
final appDestinations = <AppDestination>[
  AppDestination(
    path: '/dashboard',
    sidebar: true,
    icon: Icons.dashboard_outlined,
    selectedIcon: Icons.dashboard,
    label: (l) => l.navDashboard,
    page: const DashboardPage(),
    primary: true,
  ),
  AppDestination(
    path: '/grades',
    sidebar: true,
    icon: Icons.grade_outlined,
    selectedIcon: Icons.grade,
    label: (l) => l.navGrades,
    page: const GradesPage(),
    primary: true,
  ),
  AppDestination(
    path: '/calendar',
    sidebar: true,
    icon: Icons.calendar_month_outlined,
    selectedIcon: Icons.calendar_month,
    label: (l) => l.navCalendar,
    page: const CalendarPage(),
    primary: true,
  ),
  AppDestination(
    path: '/messages',
    sidebar: true,
    icon: Icons.mail_outline,
    selectedIcon: Icons.mail,
    label: (l) => l.navMessages,
    page: const MessagesPage(),
    primary: true,
  ),
  AppDestination(
    path: '/absences',
    sidebar: true,
    icon: Icons.event_busy_outlined,
    selectedIcon: Icons.event_busy,
    label: (l) => l.navAbsences,
    page: const AbsencesPage(),
  ),
  AppDestination(
    path: '/notifications',
    sidebar: true,
    icon: Icons.notifications_outlined,
    selectedIcon: Icons.notifications,
    label: (l) => l.navNotifications,
    page: const NotificationsPage(),
  ),
  AppDestination(
    path: '/more',
    sidebar: true,
    icon: Icons.apps_outlined,
    selectedIcon: Icons.apps,
    label: (l) => l.navMore,
    page: const MorePage(),
  ),
  AppDestination(
    path: '/classbook',
    icon: Icons.menu_book_outlined,
    selectedIcon: Icons.menu_book,
    label: (l) => l.navClassbook,
    page: const ClassbookPage(),
  ),
  AppDestination(
    path: '/materials',
    icon: Icons.folder_outlined,
    selectedIcon: Icons.folder,
    label: (l) => l.navMaterials,
    page: const MaterialsPage(),
  ),
  AppDestination(
    path: '/export',
    icon: Icons.ios_share_outlined,
    selectedIcon: Icons.ios_share,
    label: (l) => l.navExport,
    page: const ExportPage(),
  ),
  AppDestination(
    path: '/certificate',
    icon: Icons.workspace_premium_outlined,
    selectedIcon: Icons.workspace_premium,
    label: (l) => l.navCertificate,
    page: const CertificatePage(),
  ),
  AppDestination(
    path: '/calculator',
    icon: Icons.calculate_outlined,
    selectedIcon: Icons.calculate,
    label: (l) => l.navCalculator,
    page: const CalculatorPage(),
  ),
  AppDestination(
    path: '/profile',
    icon: Icons.person_outline,
    selectedIcon: Icons.person,
    label: (l) => l.navProfile,
    page: const ProfilePage(),
  ),
];

int get moreBranch => appDestinations.indexWhere((d) => d.path == '/more');
