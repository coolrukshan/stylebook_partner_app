import 'package:flutter/material.dart';
import 'package:sb_core/sb_core.dart';

import '../l10n/app_localizations.dart';
import 'routes.dart';

/// One bottom-nav / sidebar entry. Its position in [kNavDestinations] is the shell branch index.
class NavDestination {
  const NavDestination({required this.path, required this.icon, required this.label});
  final String path;
  final IconData icon;
  final String Function(AppLocalizations l10n) label;

  /// Same table the router guard uses, so the nav never offers a route the guard would bounce.
  bool allowedFor(Role? role) {
    final allowed = kRouteAllowedRoles[path];
    return allowed == null || (role != null && allowed.contains(role));
  }
}

final List<NavDestination> kNavDestinations = [
  NavDestination(path: kHomePath, icon: Icons.today_outlined, label: (l) => l.todayTitle),
  NavDestination(path: kCalendarPath, icon: Icons.calendar_month_outlined, label: (l) => l.navCalendar),
  NavDestination(path: kStaffPath, icon: Icons.groups_outlined, label: (l) => l.navStaff),
  NavDestination(path: kGalleryPath, icon: Icons.photo_library_outlined, label: (l) => l.navGallery),
  NavDestination(path: kMorePath, icon: Icons.more_horiz, label: (l) => l.navMore),
];

/// Branch indices of the destinations [role] may see, in nav order.
List<int> visibleBranches(Role? role) => [
  for (var i = 0; i < kNavDestinations.length; i++)
    if (kNavDestinations[i].allowedFor(role)) i,
];
