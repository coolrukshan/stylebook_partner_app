import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../application/today_scope_provider.dart';

/// All staff / Me. The screen only builds it for owner / manager with a staff id.
class ScopeSwitch extends ConsumerWidget {
  const ScopeSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scope = ref.watch(todayScopeProvider);
    return SbSegmentedControl(
      labels: [l10n.scopeAllStaff, l10n.scopeMe],
      index: scope == TodayScope.allStaff ? 0 : 1,
      semanticLabel: l10n.semScopeSwitch,
      onChanged: (i) => ref.read(todayScopeProvider.notifier).select(i == 0 ? TodayScope.allStaff : TodayScope.me),
    );
  }
}
