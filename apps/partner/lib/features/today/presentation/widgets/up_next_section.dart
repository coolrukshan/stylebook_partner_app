import 'package:flutter/material.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/models/today_models.dart';
import '../today_labels.dart';

/// "Up next": time, client, service and status, with a Calendar link.
class UpNextSection extends StatelessWidget {
  const UpNextSection({super.key, required this.items, required this.timeZone, required this.onCalendar, this.onOpen});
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
        for (final item in items) ...[
          SbCard(
            onTap: onOpen == null ? null : () => onOpen!(item),
            child: isLargeText(context)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(SbFormat.time(item.startTimeUtc, timeZone: timeZone), style: context.text.labelLarge),
                      Text(item.clientName, style: context.text.titleMedium),
                      Text(serviceLine(l10n, item, withDuration: false), style: context.text.bodySmall),
                      const SizedBox(height: SbTokens.gap8),
                      SbStatusPill(sbStatusFromWire(item.status)),
                    ],
                  )
                : Row(
                    children: [
                      Text(SbFormat.time(item.startTimeUtc, timeZone: timeZone), style: context.text.labelLarge),
                      const SizedBox(width: SbTokens.gap16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.clientName, style: context.text.titleMedium),
                            Text(serviceLine(l10n, item, withDuration: false), style: context.text.bodySmall),
                          ],
                        ),
                      ),
                      const SizedBox(width: SbTokens.gap8),
                      SbStatusPill(sbStatusFromWire(item.status)),
                    ],
                  ),
          ),
          const SizedBox(height: SbTokens.gap12),
        ],
      ],
    );
  }
}
