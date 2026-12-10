import 'package:flutter/material.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/models/today_models.dart';

/// Wide layout right column, owner / manager only: earnings (salon-wide figure from the API).
/// Schedule and stock have no data source yet (plan Gap 7), so they are not built.
class TabletRightColumn extends StatelessWidget {
  const TabletRightColumn({super.key, required this.stats});
  final TodayStats stats;

  static const width = 320.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      width: width,
      child: SbStatCard(label: l10n.earningsToday, value: SbFormat.money(stats.revenueTodayCents)),
    );
  }
}
