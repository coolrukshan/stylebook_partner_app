import 'package:flutter/material.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/models/today_models.dart';
import '../today_labels.dart';

/// "Up next": time, client, service and status, with a Calendar link.
class UpNextSection extends StatelessWidget {
  const UpNextSection({super.key, required this.items, required this.timeZone, required this.onCalendar, this.onOpen, this.nextId});
  final String? nextId;
  final List<UpNextItem> items;
  final String timeZone;
  final VoidCallback onCalendar;

  /// Opens the booking detail (P-04). Null until that screen exists.
  final ValueChanged<UpNextItem>? onOpen;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SbSectionHeader(
          title: l10n.upNextTitle,
          trailing: SbTextLink(text: l10n.calendarLink, onTap: onCalendar),
        ),
        SbDividedCard(
          highlightIndex: items.any((i) => i.bookingId == nextId)
              ? items.indexWhere((i) => i.bookingId == nextId)
              : null,
          children: [for (final item in items) _row(context, l10n, item)],
        ),
      ],
    );
  }

  Widget _row(BuildContext context, AppLocalizations l10n, UpNextItem item) {
    final time = Text(SbFormat.time(item.startTimeUtc, timeZone: timeZone), style: context.text.labelLarge);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(item.clientName, style: context.text.titleMedium),
        Text(serviceLine(l10n, item, withDuration: false), style: context.text.bodySmall),
        if (item.bookingId == nextId)
          Text(l10n.nextBookingLabel, style: context.text.labelSmall!.copyWith(color: SbColors.amberDark)),
      ],
    );
    final status = SbStatusPill(sbStatusFromWire(item.status));
    return InkWell(
      onTap: onOpen == null ? null : () => onOpen!(item),
      child: isLargeText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [time, info, const SizedBox(height: SbTokens.gap8), status],
            )
          : Row(
              children: [
                time,
                const SizedBox(width: SbTokens.gap16),
                Expanded(child: info),
                const SizedBox(width: SbTokens.gap8),
                status,
              ],
            ),
    );
  }
}
