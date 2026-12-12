import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sb_ui/sb_ui.dart';

import '../features/auth/application/providers.dart';
import '../l10n/app_localizations.dart';
import 'nav_destinations.dart';

/// Adaptive shell: sidebar at >= 900 px, floating bottom nav below.
class PartnerShell extends ConsumerWidget {
  const PartnerShell({super.key, required this.navigationShell});
  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final role = ref.watch(currentRoleProvider);
    final branches = visibleBranches(role);
    final items = [
      for (final b in branches)
        SbNavItem(
          icon: kNavDestinations[b].icon,
          label: kNavDestinations[b].label(l10n),
        ),
    ];
    final selected = branches
        .indexOf(navigationShell.currentIndex)
        .clamp(0, items.length - 1);
    void onTap(int i) {
      final branch = branches[i];
      navigationShell.goBranch(
        branch,
        initialLocation: branch == navigationShell.currentIndex,
      );
    }

    return SbPageBackground(
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= SbTokens.wideBreakpoint;
          if (wide) {
            return Scaffold(
              body: Row(
                children: [
                  SbSidebar(
                    items: items,
                    index: selected,
                    onTap: onTap,
                    title: l10n.appTitle,
                  ),
                  Expanded(child: navigationShell),
                ],
              ),
            );
          }
          return Scaffold(
            body: navigationShell,
            bottomNavigationBar: SbFloatingNav(
              items: items,
              index: selected,
              onTap: onTap,
              showLabels: true,
            ),
          );
        },
      ),
    );
  }
}

/// Body of a destination that is built in a later screen (P-03 and up).
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({super.key, this.text});
  final String? text;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(SbTokens.screenPadding),
      child: Text(
        text ?? AppLocalizations.of(context).comingSoon,
        style: context.text.headlineMedium,
      ),
    ),
  );
}
