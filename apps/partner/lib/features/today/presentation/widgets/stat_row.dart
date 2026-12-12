import 'package:flutter/material.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/models/today_models.dart';

/// Phone: 3 stats. Wide: 5. Counts come from the API or are simple list lengths; no money maths.
class StatRow extends StatelessWidget {
  const StatRow({super.key, required this.data, required this.needsCount, this.wide = false});
  final PartnerToday data;
  final int needsCount;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cards = [
      SbStatCard(label: l10n.statBookings, value: '${data.stats.totalBookingsToday}'),
      if (wide) SbStatCard(label: l10n.statNeedsOk, value: '$needsCount', highlight: needsCount > 0),
      SbStatCard(label: l10n.statStillToCome, value: '${data.upNext.length}'),
      if (wide) SbStatCard(label: l10n.statInChair, value: '${data.inChair.length}'),
      if (wide) SbStatCard(label: l10n.statCompleted, value: '${data.stats.completedToday}'),
      if (!wide) SbStatCard(label: l10n.statNeedsOk, value: '$needsCount', highlight: needsCount > 0),
    ];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: SbTokens.gap12),
            Expanded(child: cards[i]),
          ],
        ],
      ),
    );
  }
}
