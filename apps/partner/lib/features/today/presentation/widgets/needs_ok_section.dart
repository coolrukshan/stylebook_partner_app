import 'package:flutter/material.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/models/today_models.dart';
import 'request_card.dart';

/// "Needs your OK": header with count, then the request cards (or the empty copy).
class NeedsOkSection extends StatelessWidget {
  const NeedsOkSection({
    super.key,
    required this.items,
    required this.timeZone,
    required this.now,
    required this.nextId,
    required this.actionsEnabled,
    required this.highlightToday,
    this.title,
    this.showCaption = true,
  });

  final List<NeedsActionItem> items;
  final String timeZone;
  final DateTime now;
  final String? nextId;
  final bool actionsEnabled;

  /// Salon view tints today's requests; own-bookings views tint only the next one.
  final bool highlightToday;
  final String? title;
  final bool showCaption;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SbSectionHeader(
          title: title ?? l10n.needsOkTitle,
          count: items.isEmpty ? null : items.length,
          caption: showCaption ? l10n.needsOkCaption : null,
        ),
        if (items.isEmpty)
          SbEmptyState(title: l10n.needsOkEmpty)
        else
          for (final item in items) ...[
            RequestCard(
              key: ValueKey(item.bookingId),
              item: item,
              timeZone: timeZone,
              now: now,
              isNext: item.bookingId == nextId,
              highlightToday: highlightToday,
              actionsEnabled: actionsEnabled,
            ),
            const SizedBox(height: SbTokens.gap12),
          ],
      ],
    );
  }
}
